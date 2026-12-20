# Local reference documents (`docs/references/`)

The PDFs in this directory are **not** part of the repository: they are
copyrighted third-party documents, and `.gitignore` excludes everything here except
this `README.md`. Download them once; the timing model in `sim/` quotes them by
file name (`sim/docs/timing-sources.md` has the table and page numbers).

Download with, for example, `curl -L -o <file> '<url>'` (some servers reject
`curl`; open the URL in a browser then).

| Local file name | Document | URL |
|---|---|---|
| `IEEE_696_1983.pdf` | ANSI/IEEE Std 696-1983, S-100 bus. Table 8 (read and write cycle timing, tAST, tAphi, tSTDB, tWR, tWRASD, tWRMR) is on printed page 36, Table 9 (bus transfer, tDH) on the same page | <https://www.parastream.com/downloads/support3rd/IEEE%20696-1983.pdf> (mirror: <https://www.s100computers.com/General%20Images/IEEE_696_1983.pdf>) |
| `ieee696spec.pdf` | IEEE 696 draft of July 1979 (older values, for comparison only) | <https://www.s100computers.com/General%20Images/ieee696spec.pdf> |
| `sn74lvc245a.pdf` | TI SN74LVC245A, SCAS218 (level shifter) | <https://www.ti.com/lit/ds/symlink/sn74lvc245a.pdf> |
| `sn74act245.pdf` | TI SN74ACT245 (the repository model also uses onsemi 74ACT245/D, same limits) | <https://www.ti.com/lit/ds/symlink/sn74act245.pdf> |
| `onsemi_74act245-d.pdf` | onsemi 74ACT245/D | <https://www.onsemi.com/download/data-sheet/pdf/74act245-d.pdf> |
| `sn74hct02.pdf`, `sn74hct04.pdf`, `sn74hct32.pdf` | TI SN74HCT02 / 04 / 32 | `https://www.ti.com/lit/ds/symlink/sn74hct02.pdf` (and `04`, `32`) |
| `sn7400.pdf`, `sn74ls00.pdf` | TI SN7400 / SN74LS00 (CP-A gates U25) | `https://www.ti.com/lit/ds/symlink/sn7400.pdf`, `https://www.ti.com/lit/ds/symlink/sn74ls00.pdf` |
| `TN0702.pdf` | Microchip TN0702 / DS20005941A (open-collector FET stage) | <https://ww1.microchip.com/downloads/en/DeviceDoc/TN0702-N-Channel-Enhancement-Mode-Vertical-DMOS-FET-Data-Sheet-20005941A.pdf> |
| `DS181_artix7_dc_ac.pdf` | AMD/Xilinx DS181, Artix-7 DC and AC switching characteristics (Table 17 IOB delays, Tables 32/36/39/40 clock) | <https://docs.amd.com/api/khub/documents/iAkxxTOk96ANLJqYf2hgrQ/content?Ft-Calling-App=ft%2Fturnkey-portal&Ft-Calling-App-Version=5.1.56&download=true&locationValue=viewer> (v1.27.1, the version quoted in `sim/docs/timing-sources.md`) |
| `IMSAI_CP-A_Reference_Manual.pdf` | IMSAI CP-A Rev 4 Reference Manual (MWRT chain, pages 4-16/4-17) | <https://www.parastream.com/downloads/support3rd/IMSAI%20CP-A%20Reference%20Manual.pdf> |
| `ECO_24-0001.pdf` | Parastream ECO 24-0001 (74LS00 instead of 7400 in the CP-A) | <https://www.parastream.com/imsai/library/eco/pdf/ECO%2024-0001.pdf> |

The `.gitignore` rule is `docs/references/*` followed by `!docs/references/README.md`;
`git status` therefore shows only changes to this file. Do not use `git add -f`
for a PDF.
