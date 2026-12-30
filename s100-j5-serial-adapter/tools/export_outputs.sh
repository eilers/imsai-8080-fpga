#!/bin/bash
# ERC, DRC, netlist, BOM, Gerber and drill files -> output/ (no ZIP archives are written)
set -e
cd "$(dirname "$0")/.."
P=s100-j5-serial-adapter
mkdir -p output/gerber sim/bin

# Cursor AppImage libraries break the KiCad Flatpak binaries.
unset LD_LIBRARY_PATH APPDIR APPIMAGE

if command -v flatpak >/dev/null 2>&1 && flatpak info org.kicad.KiCad >/dev/null 2>&1; then
  cat > sim/bin/kicad-cli <<'EOF'
#!/bin/sh
unset LD_LIBRARY_PATH APPDIR APPIMAGE
exec flatpak run --command=kicad-cli org.kicad.KiCad "$@"
EOF
  chmod +x sim/bin/kicad-cli
  PATH="$PWD/sim/bin:$PATH"
  export PATH
fi

kicad-cli sch erc --severity-all --exit-code-violations -o output/erc_report.txt $P.kicad_sch
# Fail the export only if DRC reports an error.
kicad-cli pcb drc --all-track-errors --severity-all --schematic-parity -o output/drc_report.txt $P.kicad_pcb
set +e
kicad-cli pcb drc --severity-error --schematic-parity --exit-code-violations --format json \
  -o output/drc_errors.json $P.kicad_pcb
drc_errors=$?
set -e
rm -f output/drc_errors.json
if [ "$drc_errors" -ne 0 ]; then
  echo "DRC reported errors; see output/drc_report.txt" >&2
  exit "$drc_errors"
fi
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
