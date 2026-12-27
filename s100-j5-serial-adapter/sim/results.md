# Adapter simulation results

Date: 22.12.2026. Command, from `s100-j5-serial-adapter/`:

```
bash sim/run_adapter_sim.sh
```

Full log: [results/run.log](results/run.log). Tools: KiCad 10.0.9, ngspice 42, Python 3.

Abbreviations: **DNP** = Do Not Populate; **FPGA** = Field Programmable Gate Array; **UART** = Universal Asynchronous Receiver/Transmitter; **RS-232** = serial interface with positive and negative voltages; **TTL** = Transistor-Transistor Logic levels; **DB9** = 9-pin D-sub connector; **LED** = light-emitting diode.

## Schematic and PCB

`python3 tools/compare_sch_pcb.py` reported 88 symbols on both sides, 280 connected pads checked, and 0 mismatches. DNP on both sides: `D7`, `D8`, `J3`, `R40`, `R44`, `R45`, `R48`, `R49`, `R50`, `R51`, `R52`. `R42` is fitted on both sides.

## Logic simulation

`python3 sim/adapter_board_sim.py` passed every check.

Fitted board, buffers enabled:

- Host idle mark reaches FPGA `RXD1` as high.
- Host RTS (Request To Send) asserted reaches FPGA `CTS1*` as low.
- `DSR1*` stays high because `R44` is DNP and `R35` pulls up.
- FPGA `TXD1` idle high becomes DB9 pin 2 mark.
- FPGA `RTS1*` inactive high becomes DB9 pin 8 mark.
- UART bytes `0x00`, `0x55`, `0xA3`, and `0xFF` keep RS-232 polarity from FPGA to DB9 pin 2.
- The same bytes from the host are recovered on FPGA `RXD1` as 8N1 frames (8 data bits, no parity, 1 stop bit).
- FPGA `RTS1*` asserted low becomes DB9 pin 8 space.

Other fitted-board cases:

- Buffers disabled: FPGA `RXD1` stays high, DB9 TXD stays mark, `J2` RXD stays high.
- TTL module on `J2` with `R40`/`R44`/`R45` DNP does not move `RXD1`, `DSR1*`, or `CTS1*`.
- `R53` fitted and `R52` DNP holds EEPROM WP (write protect) high.
- Channel 2: `J3` DNP, `RXD2_H` held high by `R36`.
- LED anode nets follow `LED_TX`, `LED_RX`, and the power rail.

Populate variants:

- `R40` and `R42` fitted together: a TTL low fights the MAX3232 idle high.
- `R42`/`R43` open and `R40`/`R44` fitted: `J2` TXD low reaches FPGA `RXD1`, and `J2` pin 6 low reaches `DSR1*`.

## ngspice

LED deck, 330 ohm at 3.3 V, generic diode model, not a chosen LED: red and yellow 4.87 mA, green 4.43 mA. These currents follow the diode model used in the deck. They are not a measurement of the LEDs named in the bill of materials.

Receive path:

- Fitted `R42`, MAX3232 idle high: `RXD1_H` = 3.300 V.
- Fitted `R42`, MAX3232 low: `RXD1_H` = 0.000 V.
- `R42` and `R40` open, `J2` TXD low: `RXD1_H` stays 3.300 V.
- Illegal `R40` and `R42` both fitted, MAX3232 high, `J2` TXD low: `RXD1_H` = 3.083 V. The TTL path includes `R12` = 330 ohm, so the MAX3232 still dominates the node. The two drivers still share the net, which is why the design forbids that population.

`BUF_OE*` with `R14` = 10 kohm and the FPGA not driving: 3.300 V.

## What this run does not prove

- MAX3232 charge-pump voltages and RS-232 edge rates.
- The VHDL serial personality and the repository co-simulation.
- Hardware levels on a built board.
