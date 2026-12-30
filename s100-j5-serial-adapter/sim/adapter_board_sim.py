#!/usr/bin/env python3
"""Board-level functional simulation of the J5 serial adapter.

The model reads DNP (Do Not Populate) flags from the schematic and the PCB,
then walks the schematic netlist. Digital behaviour follows the checked
datasheet notes in datasheet-verification.md:

- SN74LVC245A: OE low and DIR low transfers B to A; OE high is high-impedance.
- MAX3232: drivers and receivers invert; an open receiver input gives a high
  logic output.
- A fitted resistor passes the driven logic level. A DNP resistor is open.
- Pull-ups set a high idle level when no driver is active.

This is a logic simulation of the fitted population. It is not a transistor
model of the MAX3232 charge pump and it does not replace the hardware tests
in test-plan.md.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

import pcbnew

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
NAME = 's100-j5-serial-adapter'
SCH = os.path.join(PROJ, NAME + '.kicad_sch')
PCB = os.path.join(PROJ, NAME + '.kicad_pcb')

# 74LVC245A pairs used on this board (B pin, A pin), DIR tied to 0 V so B -> A.
U1_PAIRS = [(18, 2), (17, 3), (16, 4), (15, 5)]  # FPGA B -> host A
U2_PAIRS = [(18, 2), (17, 3), (16, 4), (15, 5), (14, 6)]  # host B -> FPGA A


class Fail(Exception):
    pass


def parse_dnp_schematic(path):
    text = open(path, encoding='utf-8').read()
    dnp = {}
    for part in re.split(r'\n\t\(symbol\n', text)[1:]:
        head = part.split('(property', 1)[0]
        ref_m = re.search(r'\(property "Reference" "([^"]+)"', part)
        on_board = re.search(r'\(on_board (yes|no)\)', head)
        if not ref_m or not on_board or on_board.group(1) != 'yes':
            continue
        ref = ref_m.group(1)
        if ref.startswith('#'):
            continue
        dnp[ref] = re.search(r'\(dnp (yes|no)\)', head).group(1) == 'yes'
    return dnp


def load_netlist():
    tmp_dir = os.path.join(PROJ, 'sim', 'results')
    os.makedirs(tmp_dir, exist_ok=True)
    fd, xml_path = tempfile.mkstemp(prefix='adapter_board_sim_', suffix='.xml', dir=tmp_dir)
    os.close(fd)
    try:
        subprocess.run(
            ['kicad-cli', 'sch', 'export', 'netlist', '--format', 'kicadxml', '-o', xml_path, SCH],
            check=True, capture_output=True)
        root = ET.parse(xml_path).getroot()
    finally:
        if os.path.exists(xml_path):
            os.remove(xml_path)
    pin_net = {}
    net_pins = {}
    for net in root.find('nets'):
        name = net.get('name')
        pins = []
        for node in net.findall('node'):
            key = (node.get('ref'), node.get('pin'))
            pin_net[key] = name
            pins.append(key)
        net_pins[name] = pins
    comps = {}
    for comp in root.find('components'):
        comps[comp.get('ref')] = {
            'value': comp.findtext('value'),
            'footprint': comp.findtext('footprint'),
        }
    return pin_net, net_pins, comps


class Board:
    def __init__(self, dnp, pin_net, net_pins):
        self.dnp = dnp
        self.pin_net = pin_net
        self.net_pins = net_pins
        self.drive = {}  # net -> list of (source, level 0/1, strength 'strong'|'weak')
        self.base_fpga = {}
        self.base_ttl = {}
        self.base_host = {}

    def fitted(self, ref):
        return not self.dnp.get(ref, False)

    def net_of(self, ref, pin):
        return self.pin_net.get((ref, str(pin)))

    def add_drive(self, net, source, level, strength='strong'):
        if net is None or net.startswith('unconnected-'):
            return
        self.drive.setdefault(net, []).append((source, level, strength))

    def resolve(self, net):
        if net is None or (isinstance(net, str) and net.startswith('unconnected-')):
            return None
        drives = self.drive.get(net, [])
        strong = {lvl for _, lvl, strength in drives if strength == 'strong'}
        if strong == {0, 1}:
            return 'X'
        if strong:
            return '1' if 1 in strong else '0'
        weak = {lvl for _, lvl, strength in drives if strength == 'weak'}
        if weak == {0, 1}:
            return 'X'
        if weak:
            return '1' if 1 in weak else '0'
        return 'Z'

    def strength_of(self, net):
        drives = self.drive.get(net, [])
        if any(strength == 'strong' for _, _, strength in drives):
            return 'strong'
        if any(strength == 'weak' for _, _, strength in drives):
            return 'weak'
        return None

    def is_pullup(self, ref):
        n1 = self.net_of(ref, 1)
        n2 = self.net_of(ref, 2)
        return n1 == '+3V3_J5' or n2 == '+3V3_J5'

    def apply_pullups(self):
        for ref in self.dnp:
            if not ref.startswith('R') or not self.fitted(ref) or not self.is_pullup(ref):
                continue
            n1 = self.net_of(ref, 1)
            n2 = self.net_of(ref, 2)
            signal = n2 if n1 == '+3V3_J5' else n1
            self.add_drive(signal, ref, 1, 'weak')

    def apply_jumpers(self, closed):
        """A closed 2-pin jumper joins its two nets like a 0 ohm link."""
        for ref in closed:
            n1 = self.net_of(ref, 1)
            n2 = self.net_of(ref, 2)
            if not n1 or not n2:
                continue
            for src, dst in ((n1, n2), (n2, n1)):
                level = self.resolve(src)
                strength = self.strength_of(src)
                if level in ('0', '1') and strength:
                    self.add_drive(dst, ref, int(level), strength)

    def apply_resistors(self):
        """Propagate strong levels through fitted series and link resistors."""
        resistors = [ref for ref in self.dnp if ref.startswith('R') and not self.is_pullup(ref)]
        changed = True
        guard = 0
        while changed and guard < 40:
            guard += 1
            changed = False
            for ref in resistors:
                if not self.fitted(ref):
                    continue
                n1 = self.net_of(ref, 1)
                n2 = self.net_of(ref, 2)
                if not n1 or not n2:
                    continue
                for src, dst in ((n1, n2), (n2, n1)):
                    level = self.resolve(src)
                    strength = self.strength_of(src)
                    if level in ('0', '1') and strength:
                        before = self.resolve(dst)
                        self.add_drive(dst, ref, int(level), strength)
                        if self.resolve(dst) != before:
                            changed = True

    def apply_245(self, ref, pairs):
        oe = self.resolve(self.net_of(ref, 19))
        direction = self.resolve(self.net_of(ref, 1))
        if oe != '0':
            return
        if direction != '0':
            raise Fail('%s DIR is %s, expected 0 V (B to A)' % (ref, direction))
        for b_pin, a_pin in pairs:
            level = self.resolve(self.net_of(ref, b_pin))
            if level in ('0', '1'):
                self.add_drive(self.net_of(ref, a_pin), '%s.%d' % (ref, a_pin), int(level), 'strong')

    def apply_max3232(self):
        if not self.fitted('U4'):
            return
        # Drivers invert TTL to RS-232. Connector nets use M = mark, S = space.
        for din, dout in ((11, 14), (10, 7)):
            level = self.resolve(self.net_of('U4', din))
            out = self.net_of('U4', dout)
            if level == '1':
                self.rs232[out] = 'M'
            elif level == '0':
                self.rs232[out] = 'S'
            else:
                self.rs232[out] = 'Z'
        if self.fitted('J4'):
            self.rs232[self.net_of('J4', 2)] = self.rs232.get(self.net_of('U4', 14), 'Z')
            self.rs232[self.net_of('J4', 8)] = self.rs232.get(self.net_of('U4', 7), 'Z')
            if 'TXD' in self.base_host:
                self.rs232[self.net_of('U4', 13)] = self.base_host['TXD']
            if 'RTS' in self.base_host:
                self.rs232[self.net_of('U4', 8)] = self.base_host['RTS']
        for rin, rout in ((13, 12), (8, 9)):
            line = self.rs232.get(self.net_of('U4', rin), 'Z')
            if line == 'M':
                self.add_drive(self.net_of('U4', rout), 'U4.rx', 1, 'strong')
            elif line == 'S':
                self.add_drive(self.net_of('U4', rout), 'U4.rx', 0, 'strong')
            else:
                # Open receiver input: ROUT high (datasheet Tables 8-1 and 8-2).
                self.add_drive(self.net_of('U4', rout), 'U4.rx-open', 1, 'strong')

    def rebuild_base(self):
        self.drive = {}
        self.rs232 = {}
        self.add_drive('0V', 'rail', 0, 'strong')
        self.add_drive('+3V3_J5', 'rail', 1, 'strong')
        j1 = {
            'TXD1': 5, 'RXD1': 7, 'RTS1*': 9, 'CTS1*': 11, 'DSR1*': 15,
            'ADP_OE*': 17, 'LED_TX': 25, 'LED_RX': 27,
        }
        for name, pin in j1.items():
            if name in self.base_fpga:
                self.add_drive(self.net_of('J1', pin), 'FPGA.' + name, self.base_fpga[name], 'strong')
        if self.base_ttl and self.fitted('J2'):
            if 'TXD' in self.base_ttl:
                self.add_drive(self.net_of('J2', 4), 'J2.TXD', self.base_ttl['TXD'], 'strong')
            if 'P6' in self.base_ttl:
                self.add_drive(self.net_of('J2', 6), 'J2.P6', self.base_ttl['P6'], 'strong')

    def settle(self, host_rs232=None, ttl_j2=None, fpga=None, closed_jumpers=()):
        self.base_fpga = fpga or {}
        self.base_ttl = ttl_j2 or {}
        self.base_host = host_rs232 or {}
        self.closed_jumpers = tuple(closed_jumpers)
        for _ in range(10):
            self.rebuild_base()
            self.apply_pullups()
            self.apply_jumpers(self.closed_jumpers)
            self.apply_resistors()
            self.apply_245('U1', U1_PAIRS)
            self.apply_max3232()
            self.apply_resistors()
            self.apply_jumpers(self.closed_jumpers)
            self.apply_245('U2', U2_PAIRS)
            self.apply_resistors()
            self.apply_jumpers(self.closed_jumpers)
        return self

    def fpga_in(self, name):
        pins = {'RXD1': 7, 'CTS1*': 11, 'DSR1*': 15}
        return self.resolve(self.net_of('J1', pins[name]))

    def db9(self, pin):
        return self.rs232.get(self.net_of('J4', pin), 'Z')

    def j2_out(self, pin):
        return self.resolve(self.net_of('J2', pin))

    def led_on(self, ref, anode_net):
        # Cathode to 0 V. LED lights when the anode net is driven high through its resistor.
        return self.resolve(anode_net) == '1'


def uart_bits(byte):
    bits = [0]  # start
    for i in range(8):
        bits.append((byte >> i) & 1)
    bits.append(1)  # stop
    return bits


def expect(cond, message, failures):
    if cond:
        print('  PASS  ' + message)
    else:
        print('  FAIL  ' + message)
        failures.append(message)


def main():
    dnp_sch = parse_dnp_schematic(SCH)
    board_pcb = pcbnew.LoadBoard(PCB)
    dnp_pcb = {fp.GetReference(): fp.IsDNP() for fp in board_pcb.GetFootprints()}
    failures = []

    print('Populate flags')
    if dnp_sch != dnp_pcb:
        for ref in sorted(set(dnp_sch) | set(dnp_pcb)):
            if dnp_sch.get(ref) != dnp_pcb.get(ref):
                failures.append('DNP mismatch %s sch=%s pcb=%s' % (ref, dnp_sch.get(ref), dnp_pcb.get(ref)))
                print('  FAIL  DNP mismatch', ref)
    else:
        print('  PASS  schematic and PCB DNP flags agree for %d references' % len(dnp_sch))

    fitted_expect = {
        'R42': False, 'R43': False, 'R53': False, 'U4': False, 'J4': False,
        'R40': True, 'R44': True, 'R45': True,
        'J2': True, 'D5': True, 'D6': True,
        'J3': True, 'D7': True, 'D8': True, 'R48': True, 'R49': True, 'R50': True, 'R51': True,
    }
    for ref, want_dnp in fitted_expect.items():
        expect(dnp_sch.get(ref) is want_dnp,
               '%s DNP=%s (design populate)' % (ref, dnp_sch.get(ref)), failures)

    pin_net, net_pins, comps = load_netlist()
    board = Board(dnp_sch, pin_net, net_pins)

    print('\nFitted board, buffers enabled, idle')
    board.settle(
        fpga={'TXD1': 1, 'RTS1*': 1, 'ADP_OE*': 0, 'LED_TX': 0, 'LED_RX': 0},
        host_rs232={'TXD': 'M', 'RTS': 'S'},  # host idle mark; host RTS asserted = space
    )
    # MAX3232 receiver: positive RS-232 input -> logic low. Host RTS asserted -> CTS1* low.
    expect(board.fpga_in('RXD1') == '1', 'idle host mark reaches FPGA RXD1 as high', failures)
    expect(board.fpga_in('CTS1*') == '0', 'host RTS asserted reaches FPGA CTS1* as low', failures)
    expect(board.fpga_in('DSR1*') == '1', 'DSR1* stays high because R44 is DNP and R35 pulls up', failures)
    expect(board.db9(2) == 'M', 'FPGA TXD1 idle high becomes DB9 pin 2 mark', failures)
    expect(board.db9(8) == 'M', 'FPGA RTS1* inactive high becomes DB9 pin 8 mark (host CTS inactive)', failures)

    print('\nFitted board, UART bytes FPGA -> host and host -> FPGA')
    for byte in (0x00, 0x55, 0xA3, 0xFF):
        ok = True
        for bit in uart_bits(byte):
            board.settle(
                fpga={'TXD1': bit, 'RTS1*': 0, 'ADP_OE*': 0, 'LED_TX': 1, 'LED_RX': 0},
                host_rs232={'TXD': 'M', 'RTS': 'M'},
            )
            want = 'M' if bit == 1 else 'S'
            if board.db9(2) != want:
                ok = False
        expect(ok, 'FPGA TX byte 0x%02X appears on DB9 pin 2 with RS-232 polarity' % byte, failures)

        recovered = 0
        ok = True
        bits = uart_bits(byte)
        sampled = []
        for bit in bits:
            board.settle(
                fpga={'TXD1': 1, 'RTS1*': 1, 'ADP_OE*': 0, 'LED_TX': 0, 'LED_RX': 1},
                host_rs232={'TXD': 'M' if bit == 1 else 'S', 'RTS': 'M'},
            )
            sampled.append(board.fpga_in('RXD1'))
            if board.fpga_in('RXD1') != str(bit):
                ok = False
        expect(ok, 'host TX byte 0x%02X recovered on FPGA RXD1 as %s' % (byte, ''.join(sampled)), failures)

    print('\nHandshake FPGA RTS to host CTS, host RTS to FPGA CTS')
    board.settle(
        fpga={'TXD1': 1, 'RTS1*': 0, 'ADP_OE*': 0, 'LED_TX': 0, 'LED_RX': 0},
        host_rs232={'TXD': 'M', 'RTS': 'M'},
    )
    expect(board.db9(8) == 'S', 'FPGA RTS1* asserted low becomes DB9 pin 8 space (host CTS active)', failures)
    expect(board.fpga_in('CTS1*') == '1', 'host RTS inactive mark leaves FPGA CTS1* high', failures)

    print('\nBuffers disabled (ADP_OE* high, default pull-up)')
    board.settle(
        fpga={'TXD1': 0, 'RTS1*': 0, 'ADP_OE*': 1, 'LED_TX': 0, 'LED_RX': 0},
        host_rs232={'TXD': 'S', 'RTS': 'S'},
    )
    expect(board.fpga_in('RXD1') == '1', 'with buffers off, FPGA RXD1 stays at the pull-up high', failures)
    expect(board.db9(2) == 'M', 'with buffers off, DB9 TXD stays at mark from the host-side pull-up', failures)
    expect(board.resolve('HOST_RXD') == '1', 'with buffers off, HOST_RXD stays high from R19', failures)

    print('\nFitted board leaves J2, D5 and D6 unpopulated')
    board.settle(
        fpga={'TXD1': 1, 'RTS1*': 1, 'ADP_OE*': 0, 'LED_TX': 0, 'LED_RX': 0},
        host_rs232={'TXD': 'M', 'RTS': 'M'},
        ttl_j2={'TXD': 0, 'P6': 0},
    )
    expect(not board.fitted('J2'), 'J2 is DNP', failures)
    expect(not board.fitted('D5'), 'D5 is DNP', failures)
    expect(not board.fitted('D6'), 'D6 is DNP', failures)
    expect(board.fpga_in('RXD1') == '1', 'unpopulated J2 does not pull FPGA RXD1 low', failures)
    expect(board.fpga_in('DSR1*') == '1', 'unpopulated J2 does not pull DSR1* low', failures)
    expect(board.fpga_in('CTS1*') == '1', 'unpopulated J2 does not pull CTS1* low', failures)
    expect(board.resolve('HOST_RXD') == '1', 'FPGA TXD1 idle still reaches HOST_RXD through fitted U1/R10', failures)

    print('\nEEPROM write-protect')
    board.settle(fpga={'ADP_OE*': 1, 'TXD1': 1, 'RTS1*': 1, 'LED_TX': 0, 'LED_RX': 0})
    expect(board.resolve(board.net_of('U3', 7)) == '1', 'R53 pull-up and open JP2 hold EEPROM WP high', failures)
    board.settle(fpga={'ADP_OE*': 1, 'TXD1': 1, 'RTS1*': 1, 'LED_TX': 0, 'LED_RX': 0}, closed_jumpers=('JP2',))
    expect(board.resolve(board.net_of('U3', 7)) == '0', 'closed JP2 pulls EEPROM WP low for programming', failures)

    print('\nChannel 2 remains unpopulated')
    board.settle(
        fpga={'TXD1': 1, 'RTS1*': 1, 'ADP_OE*': 0, 'LED_TX': 0, 'LED_RX': 0},
        host_rs232={'TXD': 'M', 'RTS': 'M'},
    )
    expect(not board.fitted('J3'), 'J3 is DNP', failures)
    expect(board.resolve(board.net_of('U2', 17)) == '1', 'RXD2_H stays high on R36 while R50 is DNP', failures)

    print('\nLEDs')
    board.settle(fpga={'ADP_OE*': 1, 'TXD1': 1, 'RTS1*': 1, 'LED_TX': 1, 'LED_RX': 0})
    expect(board.resolve('LED_TX_A') == '1', 'LED_TX high lights D2 anode net', failures)
    expect(board.resolve('LED_RX_A') == '0', 'LED_RX low leaves D3 anode net low', failures)
    expect(board.resolve('LED_PWR_A') == '1', 'power LED anode follows +3V3_J5 through R22', failures)

    print('\nIllegal population: R40 and R42 fitted together')
    both = dict(dnp_sch)
    both['J2'] = False
    both['R40'] = False
    conflict = Board(both, pin_net, net_pins)
    conflict.settle(
        fpga={'TXD1': 1, 'RTS1*': 1, 'ADP_OE*': 0, 'LED_TX': 0, 'LED_RX': 0},
        host_rs232={'TXD': 'M', 'RTS': 'M'},
        ttl_j2={'TXD': 0, 'P6': 1},
    )
    expect(conflict.resolve('RS_R1OUT') == 'X' or conflict.fpga_in('RXD1') != '1',
           'R40 and R42 together let a TTL low fight the MAX3232 idle high', failures)

    print('\nAlternate legal population: TTL path, RS-232 links open')
    ttl = dict(dnp_sch)
    ttl['J2'] = False
    ttl['D5'] = False
    ttl['D6'] = False
    ttl['R40'] = False
    ttl['R44'] = False
    ttl['R42'] = True
    ttl['R43'] = True
    ttl_board = Board(ttl, pin_net, net_pins)
    ttl_board.settle(
        fpga={'TXD1': 1, 'RTS1*': 1, 'ADP_OE*': 0, 'LED_TX': 0, 'LED_RX': 0},
        host_rs232={'TXD': 'S', 'RTS': 'S'},
        ttl_j2={'TXD': 0, 'P6': 0},
    )
    expect(ttl_board.fpga_in('RXD1') == '0', 'with R42 open and R40 fitted, J2 TXD low reaches FPGA RXD1', failures)
    expect(ttl_board.fpga_in('DSR1*') == '0', 'with R44 fitted, J2 pin 6 low reaches FPGA DSR1*', failures)

    print('\nSummary')
    if failures:
        print('FAILED %d checks' % len(failures))
        for item in failures:
            print('  - ' + item)
        return 1
    print('All adapter board simulation checks passed')
    return 0


if __name__ == '__main__':
    sys.exit(main())
