#!/usr/bin/env python3
"""Rewrite sections 2 and 3 of bom-candidates.md from output/ (BOM CSV and netlist)."""
import csv
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOC = os.path.join(ROOT, 'bom-candidates.md')
BOM = os.path.join(ROOT, 'output', 's100-j5-serial-adapter-bom.csv')
NET = os.path.join(ROOT, 'output', 's100-j5-serial-adapter.net')

START = '<!-- generated:begin -->'
END = '<!-- generated:end -->'


def bom_table():
    rows = ['| Reference | Value | Footprint | Quantity | Population | Candidate / note |', '|---|---|---|---|---|---|']
    with open(BOM, newline='') as f:
        for r in csv.DictReader(f):
            fit = 'DNP (do not populate)' if r['DNP'] else 'fitted'
            cand = r['Candidate part'].replace('|', '/')
            rows.append('| %s | %s | `%s` | %s | %s | %s |' % (
                r['Reference'].replace(',', ', '), r['Value'].replace('|', '/'), r['Footprint'], r['Quantity'], fit, cand))
    return '\n'.join(rows)


def net_table():
    text = open(NET).read()
    text = text[text.index('(nets'):]
    rows = ['| Net | Connections (part.pin) |', '|---|---|']
    nets = []
    for m in re.finditer(r'\(net\s+\(code "\d+"\)\s+\(name "([^"]*)"\)(.*?)(?=\n\t\t\(net|\Z)', text, flags=re.S):
        nodes = re.findall(r'\(ref "([^"]+)"\)\s+\(pin "([^"]+)"\)', m.group(2))
        nets.append((m.group(1), nodes))

    def key(item):
        name = item[0]
        return (name.startswith('unconnected'), name.lstrip('+').upper())

    for name, nodes in sorted(nets, key=key):
        if name.startswith('unconnected'):
            continue
        pins = ', '.join('%s.%s' % n for n in sorted(nodes, key=lambda n: (re.sub(r'\d+', '', n[0]), int(re.sub(r'\D', '', n[0]) or 0), n[1])))
        rows.append('| `%s` | %s |' % (name, pins))
    return '\n'.join(rows)


def main():
    body = (
        START + '\n\n'
        '## 2. Bill of materials (generated from `output/s100-j5-serial-adapter-bom.csv`)\n\n'
        'The schematic is authoritative. The Candidate column names the type and package; datasheet checks are in '
        '[datasheet-verification.md](datasheet-verification.md). All resistors and capacitors are 0805 (except `C1`). '
        'Manufacturer part numbers (MPN) and availability are **not checked**.\n\n'
        + bom_table() + '\n\n'
        '## 3. Netlist (generated from `output/s100-j5-serial-adapter.net`)\n\n'
        'Unconnected pins (one pin each, marked unconnected) are omitted. '
        'Names: ground is `0V`, active-low signals end in `*`; suffix `_F` is the FPGA side of the buffers, `_H` is the host side.\n\n'
        + net_table() + '\n\n' + END + '\n')
    doc = open(DOC).read()
    if START in doc:
        pre = doc[:doc.index(START)]
        post = doc[doc.index(END) + len(END) + 1:]
    else:
        pre = doc[:doc.index('## 2. Bauteilliste mit Kandidaten')]
        post = ''
    open(DOC, 'w').write(pre + body + post)


if __name__ == '__main__':
    main()
