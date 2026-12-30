# 0002. Use the DB9 RS-232 port as the host connection

Date: 2026-12-21

## Status

Accepted for the DB9 host port. The consequence that `J2` remains fitted is superseded by [0006](0006-leave-the-ttl-connector-unpopulated.md).

## Context

The J5 serial adapter connects the client card expansion header J5 to a host computer. The board has two host connectors:

- `J2`, a 6-pin socket for 3.3 V TTL (Transistor-Transistor Logic) levels.
- `J4`, a female DB9 socket driven by the MAX3232 `U4` at RS-232 (Recommended Standard 232) levels.

Until this decision, the fitted path was TTL. `R40` and `R44` were populated, and the MAX3232, its charge-pump capacitors `C6` to `C10`, the DB9 socket, and the select resistors `R42` and `R43` were marked DNP (Do Not Populate). The two receive paths cannot be fitted together: `R40` and `R42` both drive `RXD1_H`, and `R45` and `R43` both drive `CTS1_H*`.

The owner asked to use the DB9 port instead of the TTL port, and allowed the TTL path to be disabled.

A Mac, or any host without a built-in serial port, then needs a USB-RS-232 adapter that produces real RS-232 voltages.

## Decision

Use `J4` as the host port. Populate `U4`, `C6` to `C10`, `J4`, `R42`, and `R43`. Leave the TTL receive links `R40`, `R44`, and `R45` unpopulated, so a module on `J2` cannot drive the same FPGA inputs. [0006](0006-leave-the-ttl-connector-unpopulated.md) later leaves `J2`, `D5`, and `D6` unpopulated as well.

`J4` stays a female socket wired as DCE (Data Circuit-terminating Equipment), the same crossing as the computer end of the IMSAI SIO-2:

- Pin 2 TXD, output from the adapter.
- Pin 3 RXD, input to the adapter.
- Pin 5 ground.
- Pin 7, input from the host RTS (Request To Send), read by the adapter as `CTS1*`.
- Pin 8, output to the host CTS (Clear To Send), driven from adapter `RTS1*`.

A straight cable connects a host DTE (Data Terminal Equipment) to this socket. Pins 1, 4, 6, and 9 stay open because the MAX3232 has only two drivers and two receivers.

The client bitstream for this adapter must set `ENABLE_SIO2=true` and `ADP_FORCE_ENABLE=true`. Without `ADP_FORCE_ENABLE`, the protection buffers `U1` and `U2` stay disabled and the DB9 port transfers nothing. Both generics still default to false in the VHDL.

## Consequences

- A host connects through a USB-RS-232 adapter with a male DB9 plug, or through a straight DB9 cable. A TTL cable on `J2` does not reach the FPGA while `R40` is open.
- `J2` remains on the board. Restoring the TTL path means fitting `R40` and either `R44` or `R45`, and removing `R42` and `R43`. The later population of `J2` is superseded by [0006](0006-leave-the-ttl-connector-unpopulated.md).
- With `R44` open, pull-up `R35` holds `DSR1*` high. The 8251 status bit DSR (Data Set Ready) therefore reads not ready. The FPGA serial model does not block transfer on DSR. A program that waits for DSR hangs.
- `SIO_CTS_ENABLE` still defaults to false, so a missing CTS does not block transmit.
- The schematic, board populate flags, and bill of materials live under [`s100-j5-serial-adapter/`](../s100-j5-serial-adapter/). The connection procedure stays in [`s100-j5-serial-adapter/README.md`](../s100-j5-serial-adapter/README.md), section 3.4.
