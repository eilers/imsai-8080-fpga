# 0001. Record architecture decisions in git

Date: 2026-12-21

## Status

Accepted

## Context

This repository recreates an IMSAI 8080 with Field Programmable Gate Array (FPGA) boards. Design choices for the S-100 boards, the client card, and the J5 serial adapter currently live in README files, datasheet notes, and chat. Those sources can disagree with each other and with the schematic.

A numbered, reviewable log is needed so a decision can be cited from a merge request and later superseded instead of being rewritten in place.

## Decision

Keep an architecture decision log under [`design/`](README.md). Use one decision per markdown file, numbered from 0001, with the sections Status, Context, Decision, and Consequences.

Board README files and test plans stay. They describe how the current hardware is built and checked. These records describe why a choice was made, and they remain the source of truth when a README drifts.

## Consequences

- New architecturally significant work should add or supersede a record in the same change.
- A README section that only restates a choice should point at the matching record.
- The first hardware record in this log is [0002](0002-use-the-db9-rs232-port.md), which selects the DB9 RS-232 port as the host connection of the J5 serial adapter.
- [0006](0006-leave-the-ttl-connector-unpopulated.md) leaves the unused TTL connector `J2` and its ESD arrays unpopulated.
- [0003](0003-write-markdown-documents-in-english.md) requires every markdown document in this repository to be written in English.
