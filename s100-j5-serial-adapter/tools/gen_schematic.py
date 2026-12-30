#!/usr/bin/env python3
"""Generate s100-j5-serial-adapter.kicad_sch (KiCad 10) from a compact circuit description.

Run from the project folder:  python3 tools/gen_schematic.py
Follow with:  kicad-cli sch upgrade s100-j5-serial-adapter.kicad_sch   (normalises formatting)
              kicad-cli sch erc ...
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from schgen import Schematic  # noqa: E402

PROJECT = 's100-j5-serial-adapter'
OUT = os.path.join(os.path.dirname(__file__), '..', PROJECT + '.kicad_sch')

G = 2.54
R_FP = 'Resistor_SMD:R_0805_2012Metric'
C_FP = 'Capacitor_SMD:C_0805_2012Metric'
SOIC20 = 'Package_SO:SOIC-20W_7.5x12.8mm_P1.27mm'
SOIC16 = 'Package_SO:SOIC-16_3.9x9.9mm_P1.27mm'
DIP8 = 'Package_DIP:DIP-8_W7.62mm'
SOT143 = 'Package_TO_SOT_SMD:SOT-143'
LED_FP = 'LED_THT:LED_D3.0mm'
TP_FP = 'TestPoint:TestPoint_THTPad_D2.0mm_Drill1.0mm'

DS_LVC245 = 'https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf'
DS_MAX3232 = 'https://www.ti.com/lit/ds/symlink/max3232.pdf'
DS_24LC02 = 'https://ww1.microchip.com/downloads/en/DeviceDoc/21709c.pdf'
DS_PRTR = 'https://assets.nexperia.com/documents/data-sheet/PRTR5V0U2X.pdf'
DS_PRTR_CAND = ('PRTR5V0U2X (Nexperia, SOT143B; pin 1 GND, 2 I/O1, 3 I/O2, 4 VCC) - datasheet of 1 April 2023 checked, '
                'VCC pin left open on purpose')

S = Schematic(PROJECT, 'S-100 J5 Serial Adapter (profile serial v1)', '2026-12-21', '1', paper='A1',
              comments=('Rev. 1: RS-232 DB9 adapter for the J5 expansion header of the S-100 bus client; TTL connector J2 and ESD arrays D5/D6 left unpopulated',
                        'Buffered protection (2 x 74LVC245), +5V of J1 pin 1 is deliberately not connected',
                        'Net names: * = active low, 0V = ground, +3V3_J5 = 3.3 V from J1 pin 3 only'))

BOM_CAND = {}   # ref -> candidate text (also written to the Candidate field)


def cand(ref, text):
    BOM_CAND[ref] = text
    return {'Candidate': text}


def res(ref, value, netl, netr, x, y, dnp=False, c='Chip resistor 0805, 1 %, thick film'):
    """Horizontal resistor, pin 1 left, pin 2 right."""
    S.place('Device:R', ref, value, R_FP, x, y, rot=90, dnp=dnp, fields=cand(ref, c),
            ref_at=(x - 2.54, y - 2.54), val_at=(x - 2.54, y + 3.81))
    S.connect(ref, 1, netl)
    S.connect(ref, 2, netr)


def resv(ref, value, nettop, netbot, x, y, dnp=False, c='Chip resistor 0805, 1 %, thick film'):
    """Vertical resistor, pin 1 top, pin 2 bottom."""
    S.place('Device:R', ref, value, R_FP, x, y, rot=0, dnp=dnp, fields=cand(ref, c),
            ref_at=(x + 1.9, y - 1.27), val_at=(x + 1.9, y + 1.27))
    S.connect(ref, 1, nettop)
    S.connect(ref, 2, netbot)


def cap(ref, value, nettop, netbot, x, y, dnp=False, c='Ceramic capacitor 0805, X7R, 16 V'):
    S.place('Device:C', ref, value, C_FP, x, y, rot=0, dnp=dnp, fields=cand(ref, c),
            ref_at=(x + 1.9, y - 1.27), val_at=(x + 1.9, y + 1.27))
    S.connect(ref, 1, nettop)
    S.connect(ref, 2, netbot)


def block(title, x1, y1, x2, y2, note=None):
    S.box(x1, y1, x2, y2)
    S.text(title, x1 + 2.54, y1 + 5.08, size=2.0, bold=True)
    if note:
        for i, line in enumerate(note.split('\n')):
            S.text(line, x1 + 2.54, y1 + 9.4 + i * 2.2, size=1.27)


# =============================================================================== J1
J1x, J1y = G * 28, G * 36
block('J1: to client board J5 (flat ribbon cable 1:1)', G * 4, G * 8, G * 44, G * 66,
      'Profile "serial v1" exactly as j5-profile-serial-v1.csv.\nPin 1 (+5V) deliberately NOT connected.\nPin 13 AUX_RSV not connected (reserve).')
S.place('Connector_Generic:Conn_02x20_Odd_Even', 'J1', 'TO CLIENT J5 (IDC 2x20)',
        'Connector_IDC:IDC-Header_2x20_P2.54mm_Vertical', J1x, J1y,
        fields=cand('J1', 'Box header 2x20, 2.54 mm, vertical, with polarising notch (any maker)'),
        ref_at=(J1x - 2.54, J1y - 31.75), val_at=(J1x + 10.16, J1y - 31.75),
        datasheet='')
J1_ODD = {1: None, 3: '+3V3_J5', 5: 'TXD1', 7: 'RXD1', 9: 'RTS1*', 11: 'CTS1*', 13: None, 15: 'DSR1*',
          17: 'ADP_OE*', 19: 'ADP_INT*', 21: 'SCL', 23: 'SDA', 25: 'LED_TX', 27: 'LED_RX',
          29: 'TXD2', 31: 'RXD2', 33: 'RTS2*', 35: 'CTS2*', 37: '0V', 39: '0V'}
for pin, net in J1_ODD.items():
    S.connect('J1', pin, net, stub=5.08)
# even pins: common ground bus
xe, _, _ = S.parts['J1'].pin(2)
ys = [S.parts['J1'].pin(p)[1] for p in range(2, 41, 2)]
busx = xe + 5.08
for p in range(2, 41, 2):
    x, y, _ = S.parts['J1'].pin(p)
    S.wire(x, y, busx, y)
    if p != 2:
        S.junction(busx, y)
S.wire(busx, ys[0], busx, ys[-1] + 2.54)
S._power('0V', busx, ys[-1] + 2.54, (0, 1))

# power input of the adapter: bulk and local decoupling, flags, power LED, test points
px = G * 12
py = G * 62
S.pwr_flag(G * 8, G * 52, '+3V3_J5')
S.pwr_flag(G * 12, G * 52, '0V')
S.text('PWR_FLAG: +3V3_J5 and 0V arrive from J1', G * 6, G * 49.5, size=1.27)
S.place('Device:C_Polarized', 'C1', '10u/10V', 'Capacitor_THT:CP_Radial_D5.0mm_P2.00mm', G * 18, G * 54,
        fields=cand('C1', 'Radial electrolytic 10 uF / 10 V, 5 mm diameter (bulk, limit inrush on plug-in)'),
        ref_at=(G * 18 + 1.9, G * 54 - 1.27), val_at=(G * 18 + 1.9, G * 54 + 1.27))
S.connect('C1', 1, '+3V3_J5')
S.connect('C1', 2, '0V')
cap('C2', '100n', '+3V3_J5', '0V', G * 24, G * 54)

# =============================================================================== series resistors J1 <-> buffers
block('FPGA-side series resistors', G * 48, G * 8, G * 78, G * 66,
      '220 R damp edges and limit fault current into the\nclient FPGA pins (client board has no series resistors).')
rows = [('R1', 'TXD1', 'TXD1_F'), ('R2', 'RTS1*', 'RTS1_F*'), ('R3', 'TXD2', 'TXD2_F'), ('R4', 'RTS2*', 'RTS2_F*'),
        ('R5', 'RXD1_F', 'RXD1'), ('R6', 'CTS1_F*', 'CTS1*'), ('R7', 'DSR1_F*', 'DSR1*'), ('R8', 'RXD2_F', 'RXD2'),
        ('R9', 'CTS2_F*', 'CTS2*')]
yy = G * 17
for ref, a, b in rows:
    res(ref, '220', a, b, G * 63, yy)
    yy += G * 3
res('R27', '220', 'ADP_OE*', 'BUF_OE*', G * 63, yy)
S.text('R27: output-enable of U1/U2; R14 pull-up keeps both buffers disabled', G * 50, yy + 6.5, size=1.27)
S.text('_F = FPGA side of the buffers, _H = host side', G * 50, yy + 9.0, size=1.27)

# pull-up of the open-drain attention input (v1 unused); the other pull-ups sit at the buffer pins (see U1/U2)
block('Pull-up on J1 side (10k to +3V3_J5)', G * 48, G * 68, G * 100, G * 96,
      'Electrically the same as a pull-up at the connector side of the 220 R:\nthe FPGA pins are inputs here, so no DC current flows in R1..R9.')
resv('R18', '10k', '+3V3_J5', 'ADP_INT*', G * 56, G * 83)
resv('R14', '10k', '+3V3_J5', 'BUF_OE*', G * 62, G * 83)
S.text('R14: BUF_OE* high = both buffers disabled', G * 50, G * 90, size=1.27)

# =============================================================================== U1 / U2
U1x, U1y = G * 122, G * 28
U2x, U2y = G * 122, G * 76
block('U1: FPGA to host (DIR = 0: B to A, B = FPGA side)', G * 100, G * 8, G * 150, G * 52,
      'SN74LVC245A (SOIC-20W). OE# shared with U2. Unused inputs tied to 0V.')
S.place('74xx:74HC245', 'U1', '74LVC245A', SOIC20, U1x, U1y, datasheet=DS_LVC245,
        fields=cand('U1', 'SN74LVC245ADWR (TI, SOIC-20W) - datasheet checked; other makers 74LVC245A'),
        ref_at=(U1x - 5.08, U1y - 24.13), val_at=(U1x - 5.08, U1y + 25.4))
u1b = {18: 'TXD1_F', 17: 'RTS1_F*', 16: 'TXD2_F', 15: 'RTS2_F*', 14: '0V', 13: '0V', 12: '0V', 11: '0V', 1: '0V', 19: 'BUF_OE*'}
u1a = {2: 'TXD1_H', 3: 'RTS1_H*', 4: 'TXD2_H', 5: 'RTS2_H*', 6: None, 7: None, 8: None, 9: None}
for p, n in {**u1a, **u1b}.items():
    S.connect('U1', p, n)
S.connect('U1', 20, '+3V3_J5')
S.connect('U1', 10, '0V')
cap('C3', '100n', '+3V3_J5', '0V', U1x + G * 12, U1y - G * 4)

block('U2: host to FPGA (DIR = 0: B to A, A = FPGA side)', G * 100, G * 54, G * 150, G * 98,
      'SN74LVC245A (SOIC-20W). Unused inputs tied to 0V.')
S.place('74xx:74HC245', 'U2', '74LVC245A', SOIC20, U2x, U2y, datasheet=DS_LVC245,
        fields=cand('U2', 'SN74LVC245ADWR (TI, SOIC-20W) - datasheet checked; other makers 74LVC245A'),
        ref_at=(U2x - 5.08, U2y - 24.13), val_at=(U2x - 5.08, U2y + 25.4))
u2a = {2: 'CTS2_F*', 3: 'RXD2_F', 4: 'DSR1_F*', 5: 'CTS1_F*', 6: 'RXD1_F', 7: None, 8: None, 9: None, 1: '0V', 19: 'BUF_OE*'}
u2b = {18: 'CTS2_H*', 17: 'RXD2_H', 16: 'DSR1_H*', 15: 'CTS1_H*', 14: 'RXD1_H', 13: '0V', 12: '0V', 11: '0V'}
for p, n in {**u2a, **u2b}.items():
    S.connect('U2', p, n)
S.connect('U2', 20, '+3V3_J5')
S.connect('U2', 10, '0V')
cap('C4', '100n', '+3V3_J5', '0V', U2x + G * 12, U2y - G * 4)

# pull-ups at the FPGA-side buffer pins: inputs must never float, outputs idle at a defined level
block('Pull-ups at the FPGA-side buffer pins (10k)', G * 100, G * 100, G * 150, G * 130)
xx = G * 104
for ref, net in (('R38', 'TXD1_F'), ('R39', 'RTS1_F*'), ('R46', 'TXD2_F'), ('R47', 'RTS2_F*'),
                 ('R15', 'RXD1_F'), ('R16', 'CTS1_F*'), ('R17', 'DSR1_F*'), ('R30', 'RXD2_F'), ('R31', 'CTS2_F*')):
    resv(ref, '10k', '+3V3_J5', net, xx, G * 114)
    xx += G * 5

# =============================================================================== host side
HX = G * 156
block('Host side: series resistors, selection links, pull-ups', HX, G * 8, G * 215, G * 98,
      '1k at module inputs, 330 R at module outputs (limits back-feed current).\n'
      'RS-232 build: R42 and R43 populated. TTL links R40, R44 and R45 stay open.\n'
      'Never fit R40 together with R42, and never fit R45 together with R43.')
res('R10', '1k', 'TXD1_H', 'HOST_RXD', HX + G * 14, G * 22)
res('R11', '1k', 'RTS1_H*', 'HOST_CTS*', HX + G * 14, G * 25)
res('R12', '330', 'HOST_TXD', 'HOST_TXD_S', HX + G * 14, G * 28)
res('R13', '330', 'HOST_P6', 'HOST_P6_S', HX + G * 14, G * 31)
res('R40', '0R', 'HOST_TXD_S', 'RXD1_H', HX + G * 14, G * 36, dnp=True)
res('R42', '0R', 'RS_R1OUT', 'RXD1_H', HX + G * 14, G * 39)
res('R43', '0R', 'RS_R2OUT', 'CTS1_H*', HX + G * 14, G * 42)
res('R44', '0R', 'HOST_P6_S', 'DSR1_H*', HX + G * 14, G * 45, dnp=True)
res('R45', '0R', 'HOST_P6_S', 'CTS1_H*', HX + G * 14, G * 48, dnp=True)
S.text('TTL links R40/R44/R45 open. RS-232 links R42/R43 fitted.', HX + G * 2, G * 52, size=1.27)

xx = HX + G * 3
pulls = [('R19', '10k', '+3V3_J5', 'HOST_RXD'), ('R32', '10k', '+3V3_J5', 'HOST_CTS*'),
         ('R33', '47k', '+3V3_J5', 'RXD1_H'), ('R34', '47k', '+3V3_J5', 'CTS1_H*'), ('R35', '47k', '+3V3_J5', 'DSR1_H*'),
         ('R36', '47k', '+3V3_J5', 'RXD2_H'), ('R37', '47k', '+3V3_J5', 'CTS2_H*')]
for ref, v, t, b in pulls:
    resv(ref, v, t, b, xx, G * 70)
    xx += G * 8
S.text('R19/R32 10k: idle level of the module inputs while U1 is disabled.', HX + G * 2, G * 62, size=1.27)
S.text('R33..R37 47k: idle level of the U2 inputs without module (inputs must not float); 47k limits back-feed.', HX + G * 2, G * 64.5, size=1.27)

# channel 2 (J3 option)
block('Channel 2 (J3, do not populate in v1)', HX, G * 100, G * 215, G * 130, 'Same pin order as J2; pin 3 and pin 6 differ (pin 3 NC, pin 6 = host RTS#).')
res('R48', '1k', 'TXD2_H', 'HOST2_RXD', HX + G * 14, G * 114, dnp=True)
res('R49', '1k', 'RTS2_H*', 'HOST2_CTS*', HX + G * 14, G * 117, dnp=True)
res('R50', '330', 'HOST2_TXD', 'RXD2_H', HX + G * 14, G * 120, dnp=True)
res('R51', '330', 'HOST2_RTS*', 'CTS2_H*', HX + G * 14, G * 123, dnp=True)

# ---- J2 + ESD + VCC_HOST option
JX = G * 232
block('J2: USB-UART module socket (FTDI pin order) and ESD protection (DNP)', G * 220, G * 8, G * 296, G * 98,
      'Pin 1 = GND (square pad). J2, D5 and D6 stay DNP: without R40/R44/R45 the TTL socket has no receive path.\n'
      'The host connection is the DB9. Restore TTL only by fitting J2, D5, D6, R40 and R44 or R45, and removing R42/R43.\n'
      'D5/D6 are rail-to-rail ESD arrays, VCC pin 4 intentionally open (README 6.5).')
S.place('Connector:Conn_01x06_Socket', 'J2', 'USB-UART MODULE (FTDI 6-pin)',
        'Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical', JX + G * 30, G * 32, dnp=True,
        fields=cand('J2', 'Socket strip 1x6, 2.54 mm, THT, vertical (TTL option, not fitted)'),
        ref_at=(JX + G * 28, G * 25), val_at=(JX + G * 28, G * 40))
for p, n in {1: '0V', 2: 'HOST_CTS*', 3: 'VCC_HOST', 4: 'HOST_TXD', 5: 'HOST_RXD', 6: 'HOST_P6'}.items():
    S.connect('J2', p, n)
S.text('1 GND  2 CTS#  3 VCC  4 TXD  5 RXD  6 RTS#/DTR#', JX + G * 8, G * 44, size=1.27)
S.text('(names from the PC/cable point of view)', JX + G * 8, G * 46, size=1.27)
S.place('Power_Protection:PRTR5V0U2X', 'D5', 'PRTR5V0U2X', SOT143, JX + G * 8, G * 66, dnp=True, datasheet=DS_PRTR,
        fields=cand('D5', DS_PRTR_CAND + ' - not fitted'),
        ref_at=(JX + G * 8 + 5.08, G * 66 - 14), val_at=(JX + G * 8 + 5.08, G * 66 + 15))
S.place('Power_Protection:PRTR5V0U2X', 'D6', 'PRTR5V0U2X', SOT143, JX + G * 24, G * 66, dnp=True, datasheet=DS_PRTR,
        fields=cand('D6', DS_PRTR_CAND + ' - not fitted'),
        ref_at=(JX + G * 24 + 5.08, G * 66 - 14), val_at=(JX + G * 24 + 5.08, G * 66 + 15))
for ref, a, b in (('D5', 'HOST_CTS*', 'HOST_TXD'), ('D6', 'HOST_RXD', 'HOST_P6')):
    S.connect(ref, 1, '0V')
    S.connect(ref, 2, a)
    S.connect(ref, 3, b)
    S.connect(ref, 4, None)

# VCC_HOST only through diode and jumper (default open)
block('VCC_HOST (J2 pin 3): only via D1 and JP1, default OPEN', G * 220, G * 100, G * 296, G * 130,
      'Never connected to +5V (J1 pin 1 is not connected on this board).')
S.place('Device:D_Schottky', 'D1', '1N5819', 'Diode_THT:D_DO-41_SOD81_P7.62mm_Horizontal', JX + G * 8, G * 118,
        fields=cand('D1', '1N5819 (DO-41) or any 1 A Schottky'), ref_at=(JX + G * 6, G * 114), val_at=(JX + G * 6, G * 122))
S.connect('D1', 2, '+3V3_J5')
S.connect('D1', 1, 'VCC_D')
S.place('Jumper:Jumper_2_Open', 'JP1', 'VCC_HOST', 'Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical', JX + G * 28, G * 118,
        fields=cand('JP1', 'Pin header 1x2 + jumper shunt (not fitted by default)'), ref_at=(JX + G * 26, G * 114), val_at=(JX + G * 26, G * 122))
S.connect('JP1', 1, 'VCC_D')
S.connect('JP1', 2, 'VCC_HOST')

# ---- J3 option
S.place('Connector:Conn_01x06_Socket', 'J3', 'CH2 UART (DNP)',
        'Connector_PinSocket_2.54mm:PinSocket_1x06_P2.54mm_Vertical', JX + G * 30, G * 148, dnp=True,
        fields=cand('J3', 'Socket strip 1x6, 2.54 mm, THT (channel 2 option, not fitted)'),
        ref_at=(JX + G * 28, G * 141), val_at=(JX + G * 28, G * 156))
for p, n in {1: '0V', 2: 'HOST2_CTS*', 3: None, 4: 'HOST2_TXD', 5: 'HOST2_RXD', 6: 'HOST2_RTS*'}.items():
    S.connect('J3', p, n)
block('Channel 2 ESD (DNP)', G * 220, G * 132, G * 296, G * 165)
for ref, a, b, x in (('D7', 'HOST2_CTS*', 'HOST2_TXD', JX + G * 8), ('D8', 'HOST2_RXD', 'HOST2_RTS*', JX + G * 24)):
    S.place('Power_Protection:PRTR5V0U2X', ref, 'PRTR5V0U2X', SOT143, x, G * 150, dnp=True, datasheet=DS_PRTR,
            fields=cand(ref, DS_PRTR_CAND + ' - not fitted'), ref_at=(x + 5.08, G * 150 - 14), val_at=(x + 5.08, G * 150 + 15))
    S.connect(ref, 1, '0V')
    S.connect(ref, 2, a)
    S.connect(ref, 3, b)
    S.connect(ref, 4, None)

# =============================================================================== ID EEPROM
EX, EY = G * 28, G * 104
block('ID EEPROM and I2C (address 0x50, fixed)', G * 4, G * 68, G * 44, G * 128,
      'WP: R53 10k pull-up to +3V3_J5 = write protected (default).\n'
      'JP2 closed (WP to 0V) = writable. Leave JP2 open in normal use.')
S.place('Memory_EEPROM:24LC02', 'U3', '24LC02B', DIP8, EX, EY, datasheet=DS_24LC02,
        fields=cand('U3', '24LC02B-I/P (Microchip, DIP-8) - datasheet checked; DIP availability not checked'),
        ref_at=(EX - 5.08, EY - 12.7), val_at=(EX - 5.08, EY + 12.7))
for p, n in {1: '0V', 2: '0V', 3: '0V', 5: 'SDA_U', 6: 'SCL_U', 7: 'WP'}.items():
    S.connect('U3', p, n)
S.connect('U3', 8, '+3V3_J5')
S.connect('U3', 4, '0V')
cap('C5', '100n', '+3V3_J5', '0V', EX + G * 12, EY - G * 4)
res('R25', '100', 'SCL', 'SCL_U', G * 8, G * 112)
res('R26', '100', 'SDA', 'SDA_U', G * 8, G * 115)
resv('R23', '4k7', '+3V3_J5', 'SCL_U', G * 8, G * 124)
resv('R24', '4k7', '+3V3_J5', 'SDA_U', G * 14, G * 124)
res('R53', '10k', '+3V3_J5', 'WP', EX + G * 14, EY + G * 7)
S.place('Jumper:Jumper_2_Open', 'JP2', 'WP', 'Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical',
        EX + G * 14, EY + G * 11,
        fields=cand('JP2', 'Pin header 1x2 + jumper shunt (not fitted by default)'),
        ref_at=(EX + G * 12, EY + G * 11 - 5.08), val_at=(EX + G * 12, EY + G * 11 + 6.35))
S.connect('JP2', 1, '0V')
S.connect('JP2', 2, 'WP')

# =============================================================================== LEDs
block('Indicators (330 R: about 4.2 mA red, 0.9 mA green at 3.3 V)', G * 48, G * 120, G * 100, G * 150)
for i, (dref, rref, net, col, ctext) in enumerate((('D2', 'R20', 'LED_TX', 'green', 'LED 3 mm green, low current'),
                                                   ('D3', 'R21', 'LED_RX', 'yellow', 'LED 3 mm yellow, low current'))):
    x = G * (56 + 14 * i)
    resv(rref, '330', net, net + '_A', x, G * 130)
    S.place('Device:LED', dref, 'LED ' + col, LED_FP, x, G * 140, rot=90, fields=cand(dref, ctext),
            ref_at=(x + 3.2, G * 140 - 1.5), val_at=(x + 3.2, G * 140 + 1.5))
    S.connect(dref, 2, net + '_A')
    S.connect(dref, 1, '0V')
x = G * 84
resv('R22', '330', '+3V3_J5', 'LED_PWR_A', x, G * 130)
S.place('Device:LED', 'D4', 'LED red', LED_FP, x, G * 140, rot=90, fields=cand('D4', 'LED 3 mm red, low current'),
        ref_at=(x + 3.2, G * 140 - 1.5), val_at=(x + 3.2, G * 140 + 1.5))
S.connect('D4', 2, 'LED_PWR_A')
S.connect('D4', 1, '0V')

# =============================================================================== RS-232 option
RX, RY = G * 130, G * 168
block('RS-232 host port (fitted; TTL receive links R40/R44/R45 left open)', G * 100, G * 134, G * 215, G * 206,
      'U4 3.3 V MAX3232, DB9 socket as DCE (modem side, IMSAI SIO-2 computer end, crossed): a straight cable reaches a PC.\n'
      'Pin 2 TXD out (to PC RXD), 3 RXD in (from PC TXD), 7 CTS in (from PC RTS), 8 RTS out (to PC CTS), 5 GND.\n'
      'Pins 1, 4, 6, 9 (DCD, DTR, DSR, RI) not connected: the MAX3232 has only 2 drivers and 2 receivers.')
S.place('Interface_UART:MAX3232', 'U4', 'MAX3232', SOIC16, RX + G * 30, RY + G * 6, datasheet=DS_MAX3232,
        fields=cand('U4', 'MAX3232 (TI MAX3232DR, SOIC-16) - datasheet checked'),
        ref_at=(RX + G * 30 - 5.08, RY + G * 6 - 40), val_at=(RX + G * 30 - 5.08, RY + G * 6 + 36))
U4 = {1: 'CP_C1P', 3: 'CP_C1N', 4: 'CP_C2P', 5: 'CP_C2N', 2: 'CP_VP', 6: 'CP_VN', 11: 'TXD1_H', 10: 'RTS1_H*',
      12: 'RS_R1OUT', 9: 'RS_R2OUT', 14: 'RS_TXD', 7: 'RS_RTS', 13: 'RS_RXD', 8: 'RS_CTS'}
for p, n in U4.items():
    S.connect('U4', p, n)
S.connect('U4', 16, '+3V3_J5')
S.connect('U4', 15, '0V')
cx = G * 104
for ref, a, b in (('C6', 'CP_C1P', 'CP_C1N'), ('C7', 'CP_C2P', 'CP_C2N')):
    cap(ref, '100n', a, b, cx, G * 168)
    cx += G * 6
cap('C8', '100n', 'CP_VP', '0V', cx, G * 168)
cap('C9', '100n', 'CP_VN', '0V', cx + G * 6, G * 168)
cap('C10', '100n', '+3V3_J5', '0V', cx + G * 12, G * 168)
S.text('C6..C9: charge pump, C10: VCC bypass (all 100 nF at 3.3 V per datasheet)', G * 102, G * 178, size=1.27)
S.place('s100-j5:DE9_Receptacle_MountingHoles', 'J4', 'DB9 FEMALE (RS-232 DCE)',
        's100-j5:DSUB-9_Female_Horizontal_P2.77x2.84mm_EdgePinOffset4.94mm_Housed_MountingHolesOffset7.48mm',
        RX + G * 76, RY + G * 8, rot=180,
        fields=cand('J4', 'D-Sub 9 female socket, right angle, housed, with M3 mounting holes'),
        ref_at=(RX + G * 76 + 5, RY + G * 8 - 18), val_at=(RX + G * 76 + 5, RY + G * 8 + 18))
for p, n in {1: None, 2: 'RS_TXD', 3: 'RS_RXD', 4: None, 5: '0V', 6: None, 7: 'RS_CTS', 8: 'RS_RTS', 9: None, 0: '0V'}.items():
    S.connect('J4', p, n)

# =============================================================================== test points, mounting holes
block('Test points and mounting holes', G * 4, G * 130, G * 44, G * 175)
tps = [('TP1', '0V'), ('TP2', '+3V3_J5'), ('TP3', 'TXD1'), ('TP4', 'RXD1'), ('TP5', 'SCL'), ('TP6', 'SDA'), ('TP7', 'BUF_OE*')]
for i, (ref, net) in enumerate(tps):
    x = G * (8 + 4 * (i % 4))
    y = G * (140 + 8 * (i // 4))
    S.place('Connector:TestPoint', ref, 'TP ' + net, TP_FP, x, y, rot=0, fields=cand(ref, 'Test pad / hook'),
            ref_at=(x + 1.5, y + 1.0), val_at=(x + 1.5, y + 3.0), hide_val=True, in_pos_files=False)
    S.connect(ref, 1, net)
for i in range(4):
    x = G * (8 + 8 * i)
    S.place('Mechanical:MountingHole', 'H%d' % (i + 1), 'M3', 'MountingHole:MountingHole_3.2mm_M3', x, G * 164,
            fields=cand('H%d' % (i + 1), 'M3 screw / spacer'), ref_at=(x - 2, G * 164 - 5.5), val_at=(x - 2, G * 164 + 5.5),
            in_pos_files=False)

text = S.render()

with open(OUT, 'w') as f:
    f.write(text)
json.dump({'symbol_uuids': S.symbol_uuids(), 'root': S.root}, open(os.path.join(os.path.dirname(__file__), 'sch_uuids.json'), 'w'), indent=1)
print('wrote', OUT, len(S.parts), 'parts')
