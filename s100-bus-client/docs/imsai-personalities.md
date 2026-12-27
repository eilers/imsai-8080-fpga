# IMSAI cards: port assignment and behaviour

Source: `IMSAI 8080 Manual`, scanned PDF file (Portable Document Format) with 621 pages. The page references
refer to the PDF page number. The text comes from optical
character recognition (OCR). The bit tables of the RAM 4A-4 were cross-checked against the scan
(PDF pages 198 and 199). Other text passages may contain recognition errors.

Bit notation: `D7 … D0` denotes the data bits of the byte transferred by
`OUT` or `INP`. `D0` is the least significant bit.

---

## 1. IMSAI RAM 4A-4 (PDF pages 181 to 200)

### Function

- Up to 4 blocks of 1 KiB each (kibibyte, 1024 bytes) per card, switchable to write-protect.
- Up to 16 cards per bus, each card with its own card address.
- Each block has a red LED (protect state) and a green LED (access).

### Card address

- Address bits `A12` to `A15` are decoded by jumpers on pin header
  `C5`. The jumpers determine which polarity each bit must have
  (PDF pages 196 to 197, Table 1).
- On port `FEh` the same card addressing applies, only on data bits
  `D7` to `D4` instead of on the address bits.

### Port `FEh`, OUT (set protect, unprotect, clear interrupt)

Data bits (PDF page 198, Table 2):

| Data bits | Meaning |
|-----------|-----------|
| `D7` to `D4` | Card address (corresponds to `A15` to `A12`) |
| `D3` to `D2` | Block within the card (corresponds to `A11` to `A10`) |
| `D1` `D0` | Function |

Functions (`D1 D0`):

- `00`: Clear interrupt
- `01`: Unprotect the addressed block (Unprotect)
- `10`: Protect the addressed block (Protect)
- `11`: Select the card for the next status read

Notes from the manual:

- Address `FEh` is fixed. It can be changed by rewiring the inverters at
  `C7` (pins 1 to 4) (PDF page 198, footnote).

### Port `FEh`, INP (read status)

Sequence: First `OUT FEh` with function `11` and the card address. Then
the selected card answers the next `INP FEh` and deselects itself
afterwards (PDF page 198).

Data bits (PDF page 199, Table 3):

- `D0` to `D3`: Protect state of blocks 0 to 3. `1` = unprotected, `0` = protected.
- `D4` to `D7`: Card address.

Warning from the manual: If the interrupt flip-flop is set, the
card answers the next status read even if an interrupt request lies
between card selection and the read. The manual recommends combining card selection,
the read, and interrupt enable in a subroutine without interrupts
(PDF page 199).

### Write-protect violation

- A write cycle into a protected block is not executed. The
  memory contents remain unchanged.
- The interrupt flip-flop is set (PDF pages 186 and 199).
- The interrupt output is an open-collector output (an output with an open collector that can only pull to ground). It is placed by jumper
  on `PINT` (interrupt request, pin 73) or on one of the vector lines (`VI`, Vectored Interrupt) `VI0*` to `VI7*`
  (pins 4 to 11) (PDF page 199, Figure 2).
- The manual names the direct connection to `PINT` expressly only for
  systems without a PIC-8 (PDF page 200).
- The interrupt is cleared by `OUT FEh` with function `00`. The manual
  does not name `SLAVE_CLR*` for this purpose.

### Reset

- A system reset removes the protect of all blocks (PDF pages 197 and 185).
  The manual does not name the signal.

### Hardware protect switch

- The front switch `PROTECT/UNPROTECT` is connected via pin 20 (`UNPROT`) of the input/output bus (`I/O`, Input/Output)
  (PDF page 197).
- On front panel `CP-A` Rev. 4 this pin is permanently high. Then the
  circuit input of the card must be tied to ground (PDF page 197).

### Wait cycles

- A jumper selects 0 or 1 wait cycle (PDF page 195, points A and B).

### Validity of the revisions

- The chapter applies to RAM 4A-4 Rev. 2 and Rev. 3 (PDF page 209). The
  differences between the two revisions are not checked.

---

## 2. IMSAI PIC-8 (PDF pages 344 to 364)

### Function

- Priority interrupt controller with the Intel 8214 device. Monitors the
  eight priority lines on the backplane (`VI0*` to `VI7*`).
- Software status register for the current priority. Requests of
  lower priority are suppressed until the register is reset.
  Value `0` allows all levels (PDF page 346).
- A programmable timer (Programmable Clock) with intervals from 0.1 ms
  to 1 s.

### Control port

- A single `OUT` port controls the card. Its address is set via
  socket positions `E4` and `E5` (PDF page 347).
- The data bits (PDF pages 347 to 348):
  - `D0` to `D3`: go to the 8214 (priority status)
  - `D4` to `D6`: select one of three timer intervals set by jumper
    (or the shutdown)
  - `D7`: user output via a transistor with a series resistor

### Timer

- The clock is the Phase-II clock at 2 MHz (megahertz, PDF page 347). It is divided by 200
  and yields 0.1 ms.
- The intervals are set by jumper to one of the steps 0.1 ms, 0.2 ms, 1 ms,
  2 ms, 10 ms, 20 ms, 100 ms, 200 ms, or 1000 ms (PDF page 346).
- The timer generates an interrupt request. It is withdrawn again by the
  acknowledge `sINTA` (PDF pages 347 to 348).
- The request is placed by jumper on one of the vector lines
  and is treated by the 8214 like any other request.

### Interrupt acknowledge

- On `sINTA` (interrupt acknowledge) the PIC-8 issues a restart instruction (`RST`) on the data bus.
  The level is in bits 3 to 5 (instruction form `11AAA111`, that is
  `RST n = C7h + 8·n`).

### Open

- The detailed pin assignment of the 8214 is in the Intel datasheet and not in the
  manual.

---

## 3. IMSAI MIO (PDF pages 403 to about 474; end not unambiguously checked)

### Scope

According to the manual the MIO offers four ports (PDF pages 405 and 411):

- two parallel ports `PIO` (Parallel Input/Output)
- one control port `CTL` (Control)
- one serial port `SIO` (Serial Input/Output)
- one cassette interface `CRI` (Cassette Recorder Interface)

### Addressing

- The group address is selected by jumper from 64 groups of four ports each.
  The order of the four ports within the group is likewise
  freely selectable by jumper (PDF page 405).

### Parallel ports `PIO`

- Output port: 8 data lines and 3 control and handshake lines. This
  includes `ODR` (Output Data Ready) (PDF page 408).
- Input port: 8 data lines and 2 control and handshake lines. This
  includes `IDA` (Input Data Accepted) (PDF page 408).
- Strobe types: positive edge, negative edge, positive level, negative
  level. In addition, a permanent pass-through of the input is possible
  (PDF pages 407 to 408).
- The status signals of the PIO ports can be queried via `CTL` or used for
  interrupts.

### Serial port `SIO`

- UART (Universal Asynchronous Receiver/Transmitter).
- Baud rate by jumper 45.5 to 9600 baud.
- Word length, parity (on/off, even/odd) by jumper.
- Output and input each as `TTL` (Transistor-Transistor Logic), `EIA` (level standard of the Electronic Industries Alliance), or current loop.
- Status signals: `TRDY` (Transmit Ready), `RRDY` (Receive Ready), `PE` (Parity Error), `OE` (Overrun),
  `FE` (Framing Error) and their negations. `SIOS` is the OR combination
  of the three errors (PDF pages 407 and 411).

### Control port `CTL`

- Input bits: status signals and serial input data.
- Output bits: serial output data and control functions.
- The exact bit assignment is in the chapters from PDF page 413 and has
  not yet been evaluated here.

### Cassette interface `CRI`

- Recording rate 500 to 62,500 bit/s.
- Phase of the signal adjustable by jumper (PDF page 408).

### Interrupts

- Each status signal can be placed on a vector line of the PIC-8 or directly on the
  CPU interrupt line (PDF pages 406 and 411).

### Open

- Bit assignment of `CTL` and detailed sequence of the strobes (PDF pages 413 to 473).

---

## Open points from the manual

- MIO: Bit assignment of `CTL` and detailed sequence (see above).
- PIC-8: Check the 8214 assignment in the Intel datasheet.
- RAM 4A-4: Check the differences between Rev. 2 and Rev. 3.
- System reset: Which S-100 signal is meant in the manual is not
  unambiguous.
