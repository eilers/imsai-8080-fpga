#!/usr/bin/env python3
"""Copy value, DNP, Datasheet and the hidden Candidate field from the schematic into the existing board.

Use this after a schematic change that does not move parts (gen_schematic.py) instead of regenerating and re-routing the board.
Run from the project folder:  python3 tools/sync_pcb_fields.py
"""
import os
import sys
import tempfile

sys.path.insert(0, os.path.dirname(__file__))
import pcbnew  # noqa: E402
from pcblib import export_netlist  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
NAME = 's100-j5-serial-adapter'
SCH = os.path.join(PROJ, NAME + '.kicad_sch')
PCB = os.path.join(PROJ, NAME + '.kicad_pcb')


def main():
    tmp_dir = os.path.join(PROJ, 'sim', 'results')
    os.makedirs(tmp_dir, exist_ok=True)
    fd, xml_path = tempfile.mkstemp(prefix='adapter_sync_', suffix='.xml', dir=tmp_dir)
    os.close(fd)
    try:
        comps, _ = export_netlist(SCH, xml_path)
    finally:
        if os.path.exists(xml_path):
            os.remove(xml_path)
    board = pcbnew.LoadBoard(PCB)
    changed = 0
    for fp in board.GetFootprints():
        c = comps[fp.GetReference()]
        if fp.GetValue() != c['value']:
            fp.SetValue(c['value'])
            changed += 1
        want_dnp = 'dnp' in c['props']
        if fp.IsDNP() != want_dnp:
            fp.SetDNP(want_dnp)
            changed += 1
        ds = c['fields'].get('Datasheet', '')
        if ds and fp.GetField('Datasheet').GetText() != ds:
            fp.GetField('Datasheet').SetText(ds)
            changed += 1
        cand = c['props'].get('Candidate')
        if cand is not None and fp.HasField('Candidate') and fp.GetField('Candidate').GetText() != cand:
            fp.GetField('Candidate').SetText(cand)
            changed += 1
    board.Save(PCB)
    print('fields updated:', changed)


if __name__ == '__main__':
    main()
