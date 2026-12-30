#!/usr/bin/env python3
"""Build s100-j5-serial-adapter.kicad_pcb (phase 1: footprints, nets, outline, zones, silkscreen).

Usage (from the project folder):
    python3 tools/gen_pcb.py build      # place parts, write board without routing
Routing and finishing are done by tools/route_pcb.py.
"""
import json
import math
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(__file__))
import pcbnew  # noqa: E402
from pcblib import P, mm, export_netlist, load_fp, harden_silk, ORG  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
NAME = 's100-j5-serial-adapter'
SCH = os.path.join(PROJ, NAME + '.kicad_sch')
PCB = os.path.join(PROJ, NAME + '.kicad_pcb')

W, H = 90.0, 60.0           # board size
CORNER = 2.0                # corner radius
HOLES = [(3.5, 3.5), (W - 3.5, 3.5), (3.5, H - 3.5), (W - 3.5, H - 3.5)]

# J1 odd-row y and pin-1 x: lanes below the connector are aligned with the J1 pins
J1X1, J1Y = 20.87, 11.0


def lane(pin):
    return round(J1X1 + (pin - 1) * 1.27, 2)


# ref -> (x, y, rot); for connectors / DIP the origin is pin 1
PLACE = {
    'J1': (J1X1, J1Y, 90),
    'U1': (62.0, 36.0, 90),
    'U2': (33.0, 36.0, 270),
    'U3': (44.0, 47.0, 90),
    'U4': (18.0, 46.0, 0),
    'J2': (84.5, 20.0, 0),
    'J3': (5.5, 20.0, 0),
    'J4': (71.08, 52.2, 0),   # female footprint is mirrored: pin 1 at the right, same body outline as the male one at x = 60.0
    'JP1': (80.0, 40.0, 0),
    'JP2': (47.0, 52.6, 270),
    'D1': (70.5, 47.0, 0),
    'D2': (50.1, 23.5, 0), 'D3': (50.1, 28.5, 0), 'D4': (50.1, 33.5, 0),
    'D5': (76.2, 23.0, 0), 'D6': (76.2, 29.0, 0),
    'D7': (13.6, 23.0, 0), 'D8': (13.6, 29.0, 0),
    'C1': (9.5, 12.0, 0),
}

# vertical passives: ref -> (x, y, net that must sit on the top pad)
VPASS = {
    'R1': (lane(5), 17.6, 'TXD1'), 'R5': (lane(7), 17.6, 'RXD1'), 'R2': (lane(9), 17.6, 'RTS1*'),
    'R6': (lane(11), 17.6, 'CTS1*'), 'R7': (lane(15), 17.6, 'DSR1*'), 'R27': (lane(17), 17.6, 'ADP_OE*'),
    'R18': (lane(19), 17.6, 'ADP_INT*'),
    'R25': (lane(21), 17.6, 'SCL'), 'R26': (lane(23), 17.6, 'SDA'),
    'R20': (lane(25), 17.6, 'LED_TX'), 'R21': (lane(27), 17.6, 'LED_RX'),
    'R3': (lane(29), 17.6, 'TXD2'), 'R8': (lane(31), 17.6, 'RXD2'), 'R4': (lane(33), 17.6, 'RTS2*'),
    'R9': (lane(35), 17.6, 'CTS2*'),
}
# free passives: ref -> (x, y, rot)
FREE = {
    'R15': (30.0, 25.0, 90), 'R16': (32.5, 25.0, 90), 'R17': (35.0, 25.0, 90), 'R30': (37.5, 25.0, 90), 'R31': (40.0, 25.0, 90),
    'R38': (56.0, 25.0, 90), 'R39': (58.5, 25.0, 90), 'R46': (61.0, 25.0, 90), 'R47': (63.5, 25.0, 90),
    'R14': (44.5, 23.0, 90),
    'R23': (42.2, 34.0, 90), 'R24': (44.4, 34.0, 90),
    'R22': (47.6, 36.0, 90),
    'C2': (11.5, 16.6, 0), 'C3': (56.0, 28.2, 0), 'C4': (41.0, 41.5, 90), 'C5': (44.0, 37.0, 0),
    'R10': (58.0, 45.0, 90), 'R11': (60.5, 45.0, 90), 'R48': (63.0, 45.0, 90), 'R49': (65.5, 45.0, 90),
    'R12': (70.0, 32.0, 90), 'R13': (70.0, 36.0, 90),
    'R19': (74.0, 42.0, 90), 'R32': (76.5, 42.0, 90),
    'R33': (27.5, 44.5, 90), 'R34': (30.0, 44.5, 90), 'R35': (32.5, 44.5, 90), 'R36': (35.0, 44.5, 90), 'R37': (37.5, 44.5, 90),
    'R40': (28.5, 49.5, 90), 'R44': (31.0, 49.5, 90), 'R42': (33.5, 49.5, 90), 'R43': (36.0, 49.5, 90), 'R45': (38.5, 49.5, 90),
    'R50': (19.0, 36.0, 90), 'R51': (22.0, 36.0, 90),
    'R53': (39.0, 54.0, 0),
    'C6': (10.0, 42.0, 0), 'C7': (10.0, 44.5, 0), 'C8': (10.0, 47.0, 0), 'C9': (10.0, 49.5, 0), 'C10': (24.5, 43.0, 90),
    'TP1': (10.5, 3.0, 0), 'TP2': (13.7, 3.0, 0), 'TP3': (77.5, 8.0, 0), 'TP4': (81.0, 8.0, 0),
    'TP5': (77.5, 12.0, 0), 'TP6': (81.0, 12.0, 0), 'TP7': (44.5, 27.0, 0),
    'H1': (HOLES[0][0], HOLES[0][1], 0), 'H2': (HOLES[1][0], HOLES[1][1], 0),
    'H3': (HOLES[2][0], HOLES[2][1], 0), 'H4': (HOLES[3][0], HOLES[3][1], 0),
}


def board_outline(board):
    lw = mm(0.1)

    def line(a, b):
        s = pcbnew.PCB_SHAPE(board)
        s.SetShape(pcbnew.SHAPE_T_SEGMENT)
        s.SetLayer(pcbnew.Edge_Cuts)
        s.SetWidth(lw)
        s.SetStart(a)
        s.SetEnd(b)
        board.Add(s)

    def arc(c, start, end, mid):
        s = pcbnew.PCB_SHAPE(board)
        s.SetShape(pcbnew.SHAPE_T_ARC)
        s.SetLayer(pcbnew.Edge_Cuts)
        s.SetWidth(lw)
        s.SetArcGeometry(start, mid, end)
        board.Add(s)

    r = CORNER
    k = r * (1 - math.sqrt(0.5))
    line(P(r, 0), P(W - r, 0))
    line(P(W, r), P(W, H - r))
    line(P(W - r, H), P(r, H))
    line(P(0, H - r), P(0, r))
    arc(None, P(W - r, 0), P(W, r), P(W - k, k))
    arc(None, P(W, H - r), P(W - r, H), P(W - k, H - k))
    arc(None, P(r, H), P(0, H - r), P(k, H - k))
    arc(None, P(0, r), P(r, 0), P(k, k))


def add_text(board, txt, x, y, size=0.9, thick=0.18, layer=None, just='left', rot=0):
    t = pcbnew.PCB_TEXT(board)
    t.SetText(txt)
    t.SetLayer(layer if layer is not None else pcbnew.F_SilkS)
    t.SetPosition(P(x, y))
    t.SetTextSize(pcbnew.VECTOR2I(mm(size), mm(size)))
    t.SetTextThickness(mm(thick))
    t.SetHorizJustify({'left': pcbnew.GR_TEXT_H_ALIGN_LEFT, 'right': pcbnew.GR_TEXT_H_ALIGN_RIGHT,
                       'center': pcbnew.GR_TEXT_H_ALIGN_CENTER}[just])
    t.SetVertJustify(pcbnew.GR_TEXT_V_ALIGN_CENTER)
    if rot:
        t.SetTextAngleDegrees(rot)
    board.Add(t)
    return t


def add_silk(board):
    add_text(board, 'S-100 J5 Serial Adapter (profile serial v1)', 45.0, 1.8, 1.2, 0.2, just='center')
    add_text(board, 'Rev. 1   2026-12-21   RS-232 DB9, J1 = client J5', 45.0, 3.55, 0.8, 0.15, just='center')
    add_text(board, '1', 18.0, 11.0, 1.0, 0.18, just='center')
    names2 = ['GND', 'CTS#', 'VCC', 'TXD', 'RXD', 'DTR#']
    for i, n in enumerate(names2):
        add_text(board, n, 82.2, 20.0 + 2.54 * i, 0.9, 0.18, just='right')
    names3 = ['GND', 'CTS#', 'NC', 'TXD', 'RXD', 'RTS#']
    for i, n in enumerate(names3):
        add_text(board, n, 8.0, 20.0 + 2.54 * i, 0.9, 0.18, just='left')
    add_text(board, 'USB-UART module (FTDI order)', 86.0, 17.0, 0.8, 0.15, just='right')
    add_text(board, 'CH2 (DNP)', 3.0, 17.0, 0.8, 0.15, just='left')
    add_text(board, 'VCC_HOST', 82.2, 40.0, 0.9, 0.18, just='left')
    add_text(board, 'open=off', 82.2, 42.5, 0.8, 0.15, just='left')
    add_text(board, 'WP', 42.15, 49.55, 0.9, 0.18, just='center')
    add_text(board, 'open=protect', 45.73, 57.35, 0.8, 0.15, just='center')
    add_text(board, 'RS-232 DB9', 18.0, 39.0, 0.8, 0.15, just='center')
    add_text(board, 'TX', 48.5, 23.5, 0.9, 0.18, just='right')
    add_text(board, 'RX', 48.5, 28.5, 0.9, 0.18, just='right')
    add_text(board, 'PWR', 48.5, 33.5, 0.9, 0.18, just='right')


def add_zones(board, nets_by_name):
    for layer in (pcbnew.F_Cu, pcbnew.B_Cu):
        z = pcbnew.ZONE(board)
        z.SetLayer(layer)
        z.SetNet(nets_by_name['0V'])
        z.SetAssignedPriority(0)
        o = z.Outline()
        o.NewOutline()
        for (x, y) in ((0.3, 0.3), (W - 0.3, 0.3), (W - 0.3, H - 0.3), (0.3, H - 0.3)):
            o.Append(mm(ORG[0] + x), mm(ORG[1] + y))
        z.SetMinThickness(mm(0.25))
        z.SetLocalClearance(mm(0.25))
        z.SetPadConnection(pcbnew.ZONE_CONNECTION_THERMAL)
        z.SetThermalReliefGap(mm(0.3))
        z.SetThermalReliefSpokeWidth(mm(0.4))
        z.SetIslandRemovalMode(pcbnew.ISLAND_REMOVAL_MODE_ALWAYS)
        board.Add(z)


def set_rot(fp, rot):
    fp.SetOrientationDegrees(rot)


def pad_xy(fp, num):
    for p in fp.Pads():
        if p.GetNumber() == str(num):
            return p.GetPosition()
    return None


def build():
    tmp_dir = os.path.join(PROJ, 'sim', 'results')
    os.makedirs(tmp_dir, exist_ok=True)
    fd, xml_path = tempfile.mkstemp(prefix='adapter_build_', suffix='.xml', dir=tmp_dir)
    os.close(fd)
    try:
        comps, nets = export_netlist(SCH, xml_path)
    finally:
        if os.path.exists(xml_path):
            os.remove(xml_path)
    pin_net = {}
    for n, nodes in nets.items():
        for ref, pin in nodes:
            pin_net[(ref, pin)] = n

    board = pcbnew.NewBoard(PCB)
    board.SetCopperLayerCount(2)
    tb = board.GetTitleBlock()
    tb.SetTitle('S-100 J5 Serial Adapter (profile serial v1)')
    tb.SetDate('2026-12-21')
    tb.SetRevision('1')
    tb.SetComment(0, 'Adapter for the J5 expansion header of the S-100 bus client; RS-232 DB9, TTL receive links open')
    tb.SetComment(1, '90 x 60 mm, 2 layers, 1.6 mm; silk >= 0.15 mm stroke, text >= 0.8 mm')

    nets_by_name = {}

    def getnet(name):
        if name not in nets_by_name:
            ni = pcbnew.NETINFO_ITEM(board, name)
            board.Add(ni)
            nets_by_name[name] = ni
        return nets_by_name[name]

    for n in nets:
        getnet(n)

    placed = {}
    for ref, c in sorted(comps.items()):
        fp = load_fp(c['footprint'])
        fp.SetReference(ref)
        fp.SetValue(c['value'])
        harden_silk(fp)
        if ref in PLACE:
            x, y, rot = PLACE[ref]
        elif ref in FREE:
            x, y, rot = FREE[ref]
        elif ref in VPASS:
            x, y, topnet = VPASS[ref]
            rot = 90
        else:
            raise SystemExit('no placement for ' + ref)
        fp.SetPosition(P(x, y))
        set_rot(fp, rot)
        if ref in VPASS:
            # pad 1 is at +y after a 90 degree turn: flip if the requested net is on the other pad
            n1 = pin_net.get((ref, '1'))
            if n1 == topnet:
                set_rot(fp, 270)
        fp.SetPath(pcbnew.KIID_PATH('/' + c['uuid']))
        if 'dnp' in c['props']:
            fp.SetDNP(True)
        # Keep mounting holes and test pads in the bill of materials, matching the schematic.
        # Leave the library exclude-from-position-file flag: those footprints are not pick-and-place parts.
        fp.SetAttributes(fp.GetAttributes() & ~pcbnew.FP_EXCLUDE_FROM_BOM)
        if c['fields'].get('Datasheet'):
            fp.GetField('Datasheet').SetText(c['fields']['Datasheet'])
        if 'Candidate' in c['props']:
            f = pcbnew.PCB_FIELD(fp, fp.GetNextFieldOrdinal(), 'Candidate')
            f.SetText(c['props']['Candidate'])
            f.SetVisible(False)
            f.SetLayer(pcbnew.F_Fab)
            fp.Add(f)
        board.Add(fp)
        for pad in fp.Pads():
            nn = pin_net.get((ref, pad.GetNumber()))
            if nn:
                pad.SetNet(nets_by_name[nn])
                if nn == '0V' and pad.GetAttribute() == pcbnew.PAD_ATTRIB_SMD:
                    pad.SetLocalZoneConnection(pcbnew.ZONE_CONNECTION_FULL)
        placed[ref] = fp

    # Keep the JP2 designator below the header, clear of the DB9 mounting hole.
    jp2_ref = placed['JP2'].Reference()
    jp2_ref.SetPosition(P(45.73, 55.55))
    jp2_ref.SetTextAngleDegrees(0)
    jp2_ref.SetHorizJustify(pcbnew.GR_TEXT_H_ALIGN_CENTER)

    board_outline(board)
    add_silk(board)
    add_zones(board, nets_by_name)
    board.Save(PCB)
    print('saved', PCB, len(placed), 'footprints')


if __name__ == '__main__':
    if sys.argv[1:] == ['build']:
        build()
    else:
        print(__doc__)
