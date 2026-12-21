#!/usr/bin/env python3
"""Autoroute the signal and power nets with Freerouting (Specctra DSN/SES round trip).

The ground net (0V) is removed from the DSN: it is completed by the copper pours on both layers,
single vias for isolated SMD pads and stitching vias (tools/finish_pcb.py).
Freerouting CLI binary: $FREEROUTING (default /tmp/frcli/freerouting-cli).
"""
import os
import re
import subprocess
import sys

import pcbnew

HERE = os.path.dirname(os.path.abspath(__file__))
PCB = os.path.join(HERE, '..', 's100-j5-serial-adapter.kicad_pcb')
FR = os.environ.get('FREEROUTING', '/tmp/frcli/freerouting-cli')


def strip_net(dsn, net):
    out = []
    skip = 0
    lines = dsn.split('\n')
    i = 0
    while i < len(lines):
        ln = lines[i]
        if re.match(r'\s+\(net %s$' % re.escape(net), ln):
            depth = ln.count('(') - ln.count(')')
            i += 1
            while depth > 0:
                depth += lines[i].count('(') - lines[i].count(')')
                i += 1
            continue
        if re.match(r'\s+\(class GND', ln):
            depth = ln.count('(') - ln.count(')')
            i += 1
            while depth > 0:
                depth += lines[i].count('(') - lines[i].count(')')
                i += 1
            continue
        out.append(ln)
        i += 1
    return '\n'.join(out)


def main(passes=40):
    b = pcbnew.LoadBoard(PCB)
    for t in list(b.GetTracks()):
        b.Remove(t)
    pcbnew.ExportSpecctraDSN(b, '/tmp/j5.dsn')
    dsn = open('/tmp/j5.dsn').read()
    dsn = strip_net(dsn, '0V')
    dsn = dsn.replace('(clearance 50 (type smd_smd))', '(clearance 127 (type smd_smd))')
    open('/tmp/j5_nognd.dsn', 'w').write(dsn)
    if os.path.exists('/tmp/j5.ses'):
        os.remove('/tmp/j5.ses')
    cmd = [FR, '-de', '/tmp/j5_nognd.dsn', '-do', '/tmp/j5.ses', '-mp', str(passes), '-l', 'en']
    print(' '.join(cmd))
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=1500)
    open('/tmp/freerouting.log', 'w').write(r.stdout + r.stderr)
    print(r.stdout[-1500:], r.stderr[-500:])
    if not os.path.exists('/tmp/j5.ses'):
        raise SystemExit('no SES produced, see /tmp/freerouting.log')
    ok = pcbnew.ImportSpecctraSES(b, '/tmp/j5.ses')
    print('import SES:', ok)
    b.Save(PCB)


if __name__ == '__main__':
    main(*(int(a) for a in sys.argv[1:]))
