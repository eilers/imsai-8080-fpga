#!/usr/bin/env python3
"""Compare every on-board schematic symbol with the matching PCB footprint.

Checks reference, value, footprint, DNP (Do Not Populate), exclude-from-BOM
(bill of materials) and exclude-from-position-file. Also checks that each
connected pad net on the board matches the schematic netlist.

Run from the adapter folder:
    python3 tools/compare_sch_pcb.py
"""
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


def parse_schematic(path):
    text = open(path, encoding='utf-8').read()
    symbols = {}
    for part in re.split(r'\n\t\(symbol\n', text)[1:]:
        head = part.split('(property', 1)[0]
        if '(lib_id' not in head:
            continue
        ref_m = re.search(r'\(property "Reference" "([^"]+)"', part)
        if not ref_m:
            continue
        ref = ref_m.group(1)
        on_board = re.search(r'\(on_board (yes|no)\)', head)
        if not on_board or on_board.group(1) != 'yes' or ref.startswith('#'):
            continue
        val = re.search(r'\(property "Value" "([^"]*)"', part)
        fp = re.search(r'\(property "Footprint" "([^"]*)"', part)
        symbols[ref] = {
            'value': val.group(1) if val else '',
            'footprint': fp.group(1) if fp else '',
            'dnp': re.search(r'\(dnp (yes|no)\)', head).group(1) == 'yes',
            'exclude_from_bom': re.search(r'\(in_bom (yes|no)\)', head).group(1) == 'no',
            'exclude_from_pos': re.search(r'\(in_pos_files (yes|no)\)', head).group(1) == 'no',
        }
    return symbols


def export_xml(sch, out):
    subprocess.run(
        ['kicad-cli', 'sch', 'export', 'netlist', '--format', 'kicadxml', '-o', out, sch],
        check=True, capture_output=True)
    return ET.parse(out).getroot()


def main():
    sch = parse_schematic(SCH)
    board = pcbnew.LoadBoard(PCB)
    pcb = {}
    for fp in board.GetFootprints():
        pcb[fp.GetReference()] = fp

    mismatches = []
    for ref in sorted(set(sch) | set(pcb), key=lambda r: (re.sub(r'\d', '', r), int(re.sub(r'\D', '', r) or 0))):
        if ref not in sch:
            mismatches.append('%s: present on the PCB only' % ref)
            continue
        if ref not in pcb:
            mismatches.append('%s: present on the schematic only' % ref)
            continue
        s = sch[ref]
        fp = pcb[ref]
        checks = [
            ('value', s['value'], fp.GetValue()),
            ('footprint', s['footprint'], fp.GetFPIDAsString()),
            ('dnp', s['dnp'], fp.IsDNP()),
            ('exclude_from_bom', s['exclude_from_bom'], fp.IsExcludedFromBOM()),
            ('exclude_from_pos', s['exclude_from_pos'], fp.IsExcludedFromPosFiles()),
        ]
        for name, a, b in checks:
            if a != b:
                mismatches.append('%s: %s schematic=%r pcb=%r' % (ref, name, a, b))

    tmp_dir = os.path.join(PROJ, 'sim', 'results')
    os.makedirs(tmp_dir, exist_ok=True)
    fd, xml_path = tempfile.mkstemp(prefix='adapter_compare_', suffix='.xml', dir=tmp_dir)
    os.close(fd)
    try:
        root = export_xml(SCH, xml_path)
    finally:
        if os.path.exists(xml_path):
            os.remove(xml_path)
    sch_pin = {}
    for net in root.find('nets'):
        for node in net.findall('node'):
            sch_pin[(node.get('ref'), node.get('pin'))] = net.get('name')

    net_mismatches = 0
    pins_checked = 0
    for fp in board.GetFootprints():
        ref = fp.GetReference()
        for pad in fp.Pads():
            pin = pad.GetNumber()
            if not pin:
                continue
            sch_net = sch_pin.get((ref, pin))
            pcb_net = pad.GetNetname()
            if sch_net is None:
                continue
            pins_checked += 1
            if sch_net.startswith('unconnected-'):
                if pcb_net and not pcb_net.startswith('unconnected-'):
                    mismatches.append('%s.%s: schematic unconnected, PCB net %s' % (ref, pin, pcb_net))
                    net_mismatches += 1
                continue
            if pcb_net != sch_net:
                mismatches.append('%s.%s: net schematic=%s pcb=%s' % (ref, pin, sch_net, pcb_net))
                net_mismatches += 1

    print('symbols on board: schematic %d, PCB %d' % (len(sch), len(pcb)))
    print('connected pads checked: %d' % pins_checked)
    dnp_sch = sorted(r for r, s in sch.items() if s['dnp'])
    dnp_pcb = sorted(r for r, fp in pcb.items() if fp.IsDNP())
    print('DNP schematic: %s' % ', '.join(dnp_sch))
    print('DNP PCB:       %s' % ', '.join(dnp_pcb))
    if mismatches:
        print('mismatches: %d' % len(mismatches))
        for line in mismatches:
            print('  ' + line)
        return 1
    print('mismatches: 0')
    return 0


if __name__ == '__main__':
    sys.exit(main())
