#!/bin/bash
# usage: tools/render.sh <out.png> [layers]  -- SVG via kicad-cli, PNG via cairosvg
cd "$(dirname "$0")/.."
L=${2:-F.Cu,B.Cu,F.SilkS,Edge.Cuts,F.Fab}
rm -f /tmp/render.svg; kicad-cli pcb export svg --layers "$L" --page-size-mode 2 --exclude-drawing-sheet -o /tmp/render.svg s100-j5-serial-adapter.kicad_pcb >/dev/null; test -s /tmp/render.svg
python3 -c "import cairosvg;cairosvg.svg2png(url='/tmp/render.svg',write_to='$1',scale=${3:-6},background_color='white')"
