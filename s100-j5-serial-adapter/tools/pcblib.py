"""Helpers for building the adapter board with the pcbnew Python module."""
import os
import subprocess
import xml.etree.ElementTree as ET

import pcbnew

FPDIR = next((p for p in (
    '/usr/share/kicad/footprints',
    '/app/extensions/Library/footprints',
    '/app/extensions/Library/Footprints/footprints',
) if os.path.isdir(p)), '/usr/share/kicad/footprints')
MM = 1000000
ORG = (100.0, 80.0)   # board origin on the drawing sheet (mm)


def mm(v):
    return int(round(v * MM))


def P(x, y):
    """board-relative mm -> absolute VECTOR2I"""
    return pcbnew.VECTOR2I(mm(ORG[0] + x), mm(ORG[1] + y))


def export_netlist(sch, out):
    subprocess.run(['kicad-cli', 'sch', 'export', 'netlist', '--format', 'kicadxml', '-o', out, sch],
                   check=True, capture_output=True)
    root = ET.parse(out).getroot()
    comps = {}
    for c in root.find('components'):
        ref = c.get('ref')
        props = {p.get('name'): p.get('value') for p in c.findall('property')}
        comps[ref] = dict(value=c.findtext('value'), footprint=c.findtext('footprint'),
                          uuid=c.findtext('tstamps'), props=props,
                          fields={f.get('name'): (f.text or '') for f in c.findall('fields/field')})
    nets = {}
    for n in root.find('nets'):
        nets[n.get('name')] = [(x.get('ref'), x.get('pin')) for x in n.findall('node')]
    return comps, nets


def load_fp(libid):
    lib, name = libid.split(':')
    proj = os.path.join(os.path.dirname(__file__), '..', 'libraries', lib + '.pretty')
    fp = None
    if os.path.isdir(proj):
        fp = pcbnew.FootprintLoad(proj, name)
    if fp is None:
        fp = pcbnew.FootprintLoad(os.path.join(FPDIR, lib + '.pretty'), name)
    if fp is None:
        raise RuntimeError('footprint not found: ' + libid)
    fp.SetFPID(pcbnew.LIB_ID(lib, name))
    return fp


def _fix_text(t, min_w, text_h):
    sz = t.GetTextSize()
    if sz.y < mm(0.8):
        t.SetTextSize(pcbnew.VECTOR2I(mm(text_h), mm(text_h)))
    if t.GetTextThickness() < mm(min_w):
        t.SetTextThickness(mm(min_w))


def harden_silk(fp, min_w=0.15, text_h=1.0):
    """PCBWay: silk strokes >= 0.15 mm, text >= 0.8 mm high with >= 0.15 mm stroke."""
    silk = (pcbnew.F_SilkS, pcbnew.B_SilkS)
    for g in fp.GraphicalItems():
        if g.GetLayer() not in silk:
            continue
        if g.GetClass() == 'PCB_SHAPE':
            if g.GetWidth() < mm(min_w):
                g.SetWidth(mm(min_w))
        elif hasattr(g, 'GetTextSize'):
            _fix_text(g, min_w, text_h)
    for t in fp.GetFields():
        if t.GetLayer() in silk:
            _fix_text(t, min_w, text_h)
