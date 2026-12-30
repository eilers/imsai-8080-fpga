# Architecture decision log

This folder holds the architecture decision records for the IMSAI 8080 recreation. Each record is one decision, numbered, and versioned with the code.

| Record | Title | Status |
|---|---|---|
| [0001](0001-record-architecture-decisions.md) | Record architecture decisions in git | Accepted |
| [0002](0002-use-the-db9-rs232-port.md) | Use the DB9 RS-232 port as the host connection | Accepted |
| [0003](0003-write-markdown-documents-in-english.md) | Write markdown documents in English | Accepted |
| [0004](0004-keep-the-original-cpa-rev4-front-panel.md) | Keep the original CP-A front panel, revision 4 | Accepted |
| [0005](0005-share-slave-bus-input-capture.md) | Share slave-side bus input capture across client personalities | Accepted |
| [0006](0006-leave-the-ttl-connector-unpopulated.md) | Leave the TTL connector unpopulated | Accepted |

New architecturally significant work should add or supersede a record in the same change. A later decision supersedes an earlier one by marking the earlier record `Superseded by` and linking the new record. Do not silently rewrite an accepted decision.
