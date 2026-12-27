# 0003. Write markdown documents in English

Date: 2026-12-21

## Status

Accepted

## Context

The repository README and several board notes are in English. Other markdown documents, including the J5 serial adapter notes, the client port plan, the SIO-2 personality notes, the simulation timing notes, and the Vivado run checklist, are in German. A reader who uses one language cannot follow the whole set.

The owner asked that every markdown document be written in English, and that the existing German documents be translated.

## Decision

Write every markdown file in this repository in English. This includes README files, design records, plans, checklists, and generated markdown such as [`s100-j5-serial-adapter/bom-candidates.md`](../s100-j5-serial-adapter/bom-candidates.md).

Keep part names, net names, and file names unchanged. Translate the surrounding prose, headings, table text, and the English citation of a manual title.

[`s100-j5-serial-adapter/tools/gen_bom_doc.py`](../s100-j5-serial-adapter/tools/gen_bom_doc.py) writes the generated sections of the bill-of-materials note, so that script writes English as well.

## Consequences

- New markdown documents are written in English.
- A later edit to a markdown document stays in English.
- Source manuals cited by these notes remain in their original language. The notes that cite them are in English.
- 2026-12-21: The German markdown files present on this date were translated in the same change as this record.
