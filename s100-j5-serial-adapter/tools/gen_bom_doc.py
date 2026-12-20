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
    rows = ['| Referenz | Wert | Footprint | Anzahl | Bestückung | Kandidat / Hinweis |', '|---|---|---|---|---|---|']
    with open(BOM, newline='') as f:
        for r in csv.DictReader(f):
            fit = 'DNP (nicht bestückt)' if r['DNP'] else 'bestückt'
            cand = r['Candidate part'].replace('|', '/')
            rows.append('| %s | %s | `%s` | %s | %s | %s |' % (
                r['Reference'].replace(',', ', '), r['Value'].replace('|', '/'), r['Footprint'], r['Quantity'], fit, cand))
    return '\n'.join(rows)


def net_table():
    text = open(NET).read()
    text = text[text.index('(nets'):]
    rows = ['| Netz | Anschlüsse (Bauteil.Pin) |', '|---|---|']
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
        '## 2. Stückliste (erzeugt aus `output/s100-j5-serial-adapter-bom.csv`)\n\n'
        'Maßgeblich ist der Schaltplan. Die Spalte "Kandidat" nennt Typ und Gehäuse; Datenblattprüfung siehe '
        '[datasheet-verification.md](datasheet-verification.md). Alle Widerstände und Kondensatoren 0805 (außer `C1`). '
        'Herstellernummern (MPN) und Lieferbarkeit sind **nicht geprüft**.\n\n'
        + bom_table() + '\n\n'
        '## 3. Netzliste (erzeugt aus `output/s100-j5-serial-adapter.net`)\n\n'
        'Nicht verbundene Anschlüsse (je ein Pin, "nicht verbunden"-Markierung) sind nicht aufgeführt. '
        'Namen: Masse `0V`, aktiv-tiefe Signale mit `*`; Endung `_F` = FPGA-Seite der Puffer, `_H` = Host-Seite.\n\n'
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
