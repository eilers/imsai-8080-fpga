#!/usr/bin/env python3
"""Print footprint boxes (board mm) and courtyard overlaps; with refs given, print pad positions."""
import sys, os
sys.path.insert(0, os.path.dirname(__file__))
import pcbnew
from pcblib import ORG, MM
b = pcbnew.LoadBoard(os.path.join(os.path.dirname(__file__), '..', 's100-j5-serial-adapter.kicad_pcb'))
def box(fp):
    r = fp.GetCourtyard(pcbnew.F_CrtYd).BBox() if fp.GetCourtyard(pcbnew.F_CrtYd).OutlineCount() else fp.GetBoundingBox(False)
    return [(r.GetLeft()/MM-ORG[0]), (r.GetTop()/MM-ORG[1]), (r.GetRight()/MM-ORG[0]), (r.GetBottom()/MM-ORG[1])]
fps = {f.GetReference(): f for f in b.GetFootprints()}
if len(sys.argv) > 1:
    for ref in sys.argv[1:]:
        f = fps[ref]
        print(ref, 'box', [round(v,2) for v in box(f)])
        for p in f.Pads():
            q = p.GetPosition()
            print('  pad', p.GetNumber(), round(q.x/MM-ORG[0],2), round(q.y/MM-ORG[1],2), p.GetNetname())
else:
    bx = {r: box(f) for r, f in fps.items()}
    for r, v in sorted(bx.items()):
        o = [v[0] < 0.5 or v[1] < 0.5 or v[2] > 89.5 or v[3] > 59.5]
        if o[0]: print('EDGE', r, [round(x,1) for x in v])
    rs = sorted(bx)
    for i, a in enumerate(rs):
        for c in rs[i+1:]:
            A, B = bx[a], bx[c]
            if A[0] < B[2] and B[0] < A[2] and A[1] < B[3] and B[1] < A[3]:
                print('OVERLAP', a, c)
