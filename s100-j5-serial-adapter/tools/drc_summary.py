#!/usr/bin/env python3
import json, sys, collections, subprocess, os
os.chdir(os.path.join(os.path.dirname(__file__), '..'))
out = '/tmp/drc_main.json'
subprocess.run(['kicad-cli','pcb','drc','--all-track-errors','--severity-all','--format','json','--schematic-parity','-o',out,'s100-j5-serial-adapter.kicad_pcb'],capture_output=True)
d = json.load(open(out))
c = collections.Counter()
for sec in ('violations','unconnected_items','schematic_parity'):
    for v in d.get(sec, []):
        c[(sec, v['severity'], v['type'])] += 1
for k, n in sorted(c.items()): print(n, k)
lim = int(sys.argv[1]) if len(sys.argv) > 1 else 0
shown = collections.Counter()
for sec in ('violations','unconnected_items','schematic_parity'):
    for v in d.get(sec, []):
        if shown[v['type']] < lim:
            shown[v['type']] += 1
            print(v['severity'], v['type'], v['description'], '|', '; '.join('%s @%.1f,%.1f' % (i['description'][:50], i['pos']['x']-100, i['pos']['y']-80) for i in v['items']))
