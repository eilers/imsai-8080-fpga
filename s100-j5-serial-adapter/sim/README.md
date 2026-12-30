# Adapter board simulation

This folder holds the board-level simulation of the J5 serial adapter. It is separate from the repository co-simulation in `sim/`, which models the FPGA pins and does not load this board.

Abbreviations: **DNP** = Do Not Populate; **FPGA** = Field Programmable Gate Array; **UART** = Universal Asynchronous Receiver/Transmitter; **RS-232** = serial interface with positive and negative voltages; **TTL** = Transistor-Transistor Logic levels; **DB9** = 9-pin D-sub connector; **LED** = light-emitting diode; **OE** = output enable.

## What is simulated

- Schematic versus PCB flags: DNP, bill of materials, position file, value, footprint, reference, and pad nets (`tools/compare_sch_pcb.py`).
- Logic of the fitted population: `R42`/`R43` fitted, `R40`/`R44`/`R45` DNP, MAX3232 and DB9 fitted, buffers enabled by `ADP_OE*`.
- UART bytes in both directions, RTS/CTS handshake, buffers disabled, TTL module isolated by the DNP links, EEPROM write-protect with `JP2` open and closed, channel-2 DNP parts, and LEDs.
- One illegal population (`R40` and `R42` both fitted) and one alternate legal TTL population.
- ngspice direct-current checks for LED current, the receive path, the `BUF_OE*` pull-up, and the EEPROM `WP` jumper.

The logic model follows the datasheet notes in [datasheet-verification.md](../datasheet-verification.md). It is not a transistor model of the MAX3232 charge pump, and the LED diode model is not a purchased LED.

## Run

From the adapter folder:

```
bash sim/run_adapter_sim.sh
```

The script writes [results/run.log](results/run.log). The interpreted result is in [results.md](results.md). The compare and the logic simulation write a temporary netlist XML into `sim/results/` and delete it when the stage ends.
