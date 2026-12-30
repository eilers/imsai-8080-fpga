#!/usr/bin/env python3
"""Compare J1 of the schematic netlist with j5-profile-serial-v1.csv (profile pin map)."""
import csv
import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

here = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
tmp_dir = os.path.join(here, 'sim', 'results')
os.makedirs(tmp_dir, exist_ok=True)
fd, xml_path = tempfile.mkstemp(prefix='check_profile_', suffix='.xml', dir=tmp_dir)
os.close(fd)
try:
    subprocess.run(['kicad-cli', 'sch', 'export', 'netlist', '--format', 'kicadxml', '-o', xml_path,
                    os.path.join(here, 's100-j5-serial-adapter.kicad_sch')], check=True, capture_output=True)
    root = ET.parse(xml_path).getroot()
finally:
    if os.path.exists(xml_path):
        os.remove(xml_path)
j1 = {}
for n in root.find('nets'):
    for x in n.findall('node'):
        if x.get('ref') == 'J1':
            j1[int(x.get('pin'))] = n.get('name')
expect = {1: None, 3: '+3V3_J5', 13: None}
for p in list(range(2, 41, 2)) + [37, 39]:
    expect[p] = '0V'
for row in csv.DictReader(open(os.path.join(here, 'j5-profile-serial-v1.csv'))):
    if row['signal'] == 'AUX_RSV':
        continue
    expect[int(row['j5_pin'])] = row['signal'].replace('_N', '*')
bad = 0
for pin in range(1, 41):
    got = j1.get(pin)
    if got is not None and got.startswith('unconnected-'):
        got = None
    if got != expect.get(pin):
        print('MISMATCH pin', pin, 'netlist:', got, 'profile:', expect.get(pin))
        bad += 1
print('J1 pins checked: 40, mismatches: %d' % bad)
sys.exit(1 if bad else 0)
