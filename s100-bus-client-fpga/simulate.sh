#!/bin/sh
# Revision 2 client simulation. The revision 1 RAM bench
# (s100_client_ram.vhdl, tb_s100_client_ram.vhdl) is not the client image.
# This script runs the bus-control and DMA (direct memory access) bench.
set -eu
cd "$(dirname "$0")"
exec ./simulate_bus_control.sh
