# 0006. Leave the TTL connector unpopulated

Date: 2026-12-30

## Status

Accepted

## Context

[0002](0002-use-the-db9-rs232-port.md) selected the DB9 RS-232 (Recommended Standard 232) socket `J4` as the host connection. It left the 6-pin TTL (Transistor-Transistor Logic) socket `J2` on the assembled board, with the receive links `R40`, `R44`, and `R45` marked DNP (Do Not Populate).

With those three resistors open, a module on `J2` cannot drive the FPGA (Field Programmable Gate Array) receive inputs. `D5` and `D6` are the ESD (Electrostatic Discharge) arrays for the four `J2` signal lines. They do not protect the DB9 path. The owner asked to leave `J2`, `D5`, and `D6` unpopulated when they have no use without the missing resistors.

## Decision

Keep `J4` as the host port, as in 0002. Mark `J2`, `D5`, and `D6` DNP together with `R40`, `R44`, and `R45`. The footprints stay on the board so the TTL path can be restored later.

Restoring TTL requires fitting `J2`, `D5`, `D6`, `R40`, and either `R44` or `R45`, and removing `R42` and `R43`. Never fit `R40` together with `R42`, and never fit `R45` together with `R43`.

## Consequences

- The assembled adapter has no TTL socket. A host connects through the DB9.
- `D5` and `D6` are not placed, because they only clamp the unused `J2` lines.
- Series resistors `R10` to `R13`, pull-ups `R19` and `R32`, diode `D1`, and jumper `JP1` stay on the schematic and the fitted bill of materials. They belong to the TTL wiring that remains on the copper.
- This record supersedes the 0002 consequence that `J2` remains on the assembled board.
