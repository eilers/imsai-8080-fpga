#!/bin/bash
# ERC, DRC, netlist, BOM, Gerber and drill files -> output/ (no ZIP archives are written)
set -e
cd "$(dirname "$0")/.."
P=s100-j5-serial-adapter
mkdir -p output/gerber
kicad-cli sch erc --severity-all --exit-code-violations -o output/erc_report.txt $P.kicad_sch
kicad-cli pcb drc --all-track-errors --severity-all --schematic-parity --exit-code-violations -o output/drc_report.txt $P.kicad_pcb
kicad-cli sch export netlist --format kicadsexpr -o output/$P.net $P.kicad_sch
kicad-cli sch export bom --fields 'Reference,Value,Footprint,${QUANTITY},${DNP},Candidate' \
  --labels 'Reference,Value,Footprint,Quantity,DNP,Candidate part' \
  --group-by 'Value,Footprint,${DNP},Candidate' --ref-range-delimiter '' \
  -o output/$P-bom.csv $P.kicad_sch
rm -f output/gerber/*
kicad-cli pcb export gerbers --layers 'F.Cu,B.Cu,F.Paste,F.Mask,B.Mask,F.SilkS,B.SilkS,Edge.Cuts' \
  --subtract-soldermask -o output/gerber/ $P.kicad_pcb
kicad-cli pcb export drill --format excellon --excellon-separate-th --generate-map --map-format gerberx2 \
  -o output/gerber/ $P.kicad_pcb
