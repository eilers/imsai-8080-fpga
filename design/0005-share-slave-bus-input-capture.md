# 0005. Share slave-side bus input capture across client personalities

Date: 2026-12-29

## Status

Accepted

## Context

The revision 2 client FPGA (Field Programmable Gate Array) presents several
personalities on one card: RAM 4A-4 style memory, SIO-2 style serial, and a
boot ROM overlay. Each personality must bring asynchronous S-100 inputs into
the 100 MHz clock, and must ignore the short interval in which the level
translators are off.

[`s100-bus-client-fpga/s100_slave_sync.vhdl`](../s100-bus-client-fpga/s100_slave_sync.vhdl)
already does that capture for the serial and boot ROM personalities. The RAM
personality kept a private copy of the same two-flop chains so that the
working RAM file would stay untouched while the later personalities were
added. A later clock-domain fix then had to be applied in both places.

RAM writes also need pin 68 MWRT (Memory Write). That strobe was not part of
the shared block, because only the RAM personality uses it.

## Decision

Every client personality instantiates `s100_slave_sync` for slave-side bus
input capture. The RAM personality no longer keeps a private copy of the
address, data, status, strobe, or PHANTOM chains.

`s100_slave_sync` gains an optional MWRT chain, selected by generic
`SYNC_MWRT` and off by default. The RAM personality enables that chain.
Serial and boot ROM instantiations leave it disabled.

A later change to the capture rules belongs in `s100_slave_sync` only.

## Consequences

- Compile order lists `s100_slave_sync.vhdl` before `personality_ram4a4.vhdl`.
- The RAM personality still owns RAM behaviour: MWRT write timing, port `FEh`,
write protection, and the boot-overlay mask.
- Clock-domain reports will show the RAM synchronizers under the shared  
instance. A Vivado rebuild is needed before those reports can be compared  
with the previous RAM chain names.
