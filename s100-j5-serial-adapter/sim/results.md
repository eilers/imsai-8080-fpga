# Adapter simulation results

Date: 30.12.2026. Tools: KiCad 10.0.7, ngspice 47, Python 3.

Abbreviations: **DNP** = Do Not Populate; **FPGA** = Field Programmable Gate Array; **UART** = Universal Asynchronous Receiver/Transmitter; **RS-232** = serial interface with positive and negative voltages; **TTL** = Transistor-Transistor Logic levels; **DB9** = 9-pin D-sub connector; **LED** = light-emitting diode; **WP** = write protect; **ILI** = Input Leakage current; **VIH** = input high voltage.

## Schematic and PCB

`bash sim/run_adapter_sim.sh` ran the compare, the logic checks, and the ngspice decks after `J2`, `D5`, and `D6` were marked DNP. The full transcript is in [results/run.log](results/run.log).

`tools/compare_sch_pcb.py` reported 88 symbols on both sides, 280 connected pads checked, and 0 mismatches. DNP on both sides: `D5`, `D6`, `D7`, `D8`, `J2`, `J3`, `R40`, `R44`, `R45`, `R48`, `R49`, `R50`, `R51`. `R42` is fitted on both sides.

The earlier `HOST_RXD`/`HOST_TXD` join came from schematic wiring at the ESD (electrostatic discharge) arrays: `D5` pin 3 sat on both nets, and `D6` pins 2 and 3 were both on `HOST_P6`. Those stubs now match the PCB (printed circuit board): `D5.3` = `HOST_TXD`, `D6.2` = `HOST_RXD`, `D6.3` = `HOST_P6`.

## Logic simulation

`sim/adapter_board_sim.py` passed every fitted-board check.

Fitted board, buffers enabled:

- Host idle mark reaches FPGA `RXD1` as high.
- Host RTS (Request To Send) asserted reaches FPGA `CTS1*` as low.
- `DSR1*` stays high because `R44` is DNP and `R35` pulls up.
- FPGA `TXD1` idle high becomes DB9 pin 2 mark.
- FPGA `RTS1*` inactive high becomes DB9 pin 8 mark.
- UART bytes `0x00`, `0x55`, `0xA3`, and `0xFF` keep RS-232 polarity from FPGA to DB9 pin 2.
- The same bytes from the host are recovered on FPGA `RXD1` as 8N1 frames (8 data bits, no parity, 1 stop bit).
- FPGA `RTS1*` asserted low becomes DB9 pin 8 space.
- FPGA `TXD1` idle still reaches `HOST_RXD` through `U1` and `R10`.

Other fitted-board cases:

- Buffers disabled: FPGA `RXD1` stays high, DB9 TXD stays mark, `HOST_RXD` stays high.
- `J2`, `D5`, and `D6` are DNP. A TTL drive on the `J2` nets is ignored, and `RXD1`, `DSR1*`, and `CTS1*` stay high.
- `R53` pull-up and open `JP2` hold EEPROM WP high.
- Closed `JP2` pulls EEPROM WP low.
- Channel 2: `J3` DNP, `RXD2_H` held high by `R36`.
- LED anode nets follow `LED_TX`, `LED_RX`, and the power rail.

Populate variants:

- `J2` and `R40` fitted together with `R42`: a TTL low fights the MAX3232 idle high.
- `J2`, `D5`, `D6`, `R40`, and `R44` fitted, `R42`/`R43` open: `J2` TXD low reaches FPGA `RXD1`, and `J2` pin 6 low reaches `DSR1*`.

## ngspice

LED deck, 330 ohm at 3.3 V, generic diode model, not a chosen LED: red and yellow 4.87 mA, green 4.43 mA. These currents follow the diode model used in the deck. They are not a measurement of the LEDs named in the bill of materials.

Receive path:

- Fitted `R42`, MAX3232 idle high: `RXD1_H` = 3.300 V.
- Fitted `R42`, MAX3232 low: `RXD1_H` = 0.000 V.
- `R42` and `R40` open, `J2` TXD low: `RXD1_H` stays 3.300 V.
- Illegal `R40` and `R42` both fitted, MAX3232 high, `J2` TXD low: `RXD1_H` = 3.083 V. The TTL path includes `R12` = 330 ohm, so the MAX3232 still dominates the node. The two drivers still share the net, which is why the design forbids that population.

`BUF_OE*` with `R14` = 10 kohm and the FPGA not driving: 3.300 V.

EEPROM `WP` with `R53` = 10 kohm:

- `JP2` open: `WP` = 3.290 V. The deck pulls 1 µA from `WP` to 0 V, the maximum input leakage ILI (Input Leakage current) of the 24LC02B in Microchip DS21709C, Table 1-1, D6. 3.290 V is above VIH 2.31 V at 3.3 V.
- `JP2` closed, shunt modelled as 20 mohm: `WP` = 6.6 µV. Current through `R53` = 0.330 mA.

## What this run does not prove

- MAX3232 charge-pump voltages and RS-232 edge rates.
- Hardware levels on a built board.
- EEPROM programming with `JP2` closed.
