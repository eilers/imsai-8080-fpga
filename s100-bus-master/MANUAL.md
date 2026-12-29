# S-100 processor board — manual

This board takes the place of the processor card in an IMSAI 8080. A small plug-in module (a Trenz TE0725, which carries a Xilinx Artix-7 field-programmable gate array) generates the bus signals that the original 8080 processor card generated. The rest of the machine — the front panel, the memory cards, the disk controller, the backplane — stays as it is.

The gate array is a chip whose wiring is loaded from a file at power-up. That file is written in a hardware-description language called VHDL. You do not need to read VHDL to build, set up, or test this board. The chapters below describe what the wires do, what the lights should show, and what to check.

The program that is loaded today is a **demo**, not a computer. It walks through memory addresses so the front-panel lamps have something to display, and it lets the front panel stop, step, and deposit. It does not run programs. A later program will put an 8085 processor into the same chip. The electrical design of the board is already made for that processor, at a clock of up to 6 MHz. The demo itself runs at 2 MHz, which is the speed of a standard IMSAI.

## Board revisions

The board exists in two revisions. This manual describes **revision 1** and says where revision 0 differs. Revision 0 is the board that has already been built.

| What                       | Revision 0                                                                                       | Revision 1                                                                                                                          |
|----------------------------|--------------------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------|
| Pin 98 (sSTACK)            | Wired as a listen-only open-collector wire named ERROR*: translator Q8 and pull-up R22. Not driven. | Driven like the other seven status lines, through a free channel of U9 (input pin 6, output pin 14), from FPGA pin E2 (J4-20, net F_sSTACK). Q8 and R22 are gone. |
| Open-collector translators | 29 (Q1 to Q29)                                                                                   | 28 (Q1 to Q7 and Q9 to Q29)                                                                                                         |
| FPGA program               | Pin `f_error_n`, open collector, no stack output.                                                | Pin `f_sstack`, push-pull. The core marks a stack cycle with the input `cyc_stack` of `s100_master`.                                |
| Schematic title block      | Revision 0                                                                                       | Revision 1                                                                                                                          |

What a revision 0 board does with pin 98, and whether it can run the revision 1 FPGA program, is described under "Open items" at the end.

## What the words mean

These names appear on the schematics, on the front panel, and in this manual. An asterisk `*` after a name means the wire is **active low**: it does its job when it is near 0 V, and it is idle when it is near 5 V.

| Word               | Meaning                                                                                                                                                                                                                                                                  |
|--------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| S-100              | The 100-pin connector and the shared wires behind it. Every card in the machine plugs into the same set of wires. Also published later as IEEE-696.                                                                                                                      |
| Backplane          | The board those connectors are soldered to. This machine uses the S-100 Motherboard V5, a nine-slot board with the terminator and the power supply on it (`S100MotherboardV5/`).                                                                                                                                                            |
| IMSAI              | The computer this board is built for: an IMSAI 8080, with its original front panel.                                                                                                                                                                                      |
| CP-A               | The printed-circuit board behind the IMSAI front panel. It owns the switches and the lamps.                                                                                                                                                                              |
| MPU-A              | The original IMSAI processor card. This project replaces that card.                                                                                                                                                                                                      |
| FPGA               | The programmable chip on the Trenz module. It plays the role of the 8080.                                                                                                                                                                                                |
| Bus master         | The one card that is allowed to put an address on the bus and to decide whether this moment is a read or a write. This board is the permanent bus master.                                                                                                                |
| DO and DI          | Data Out and Data In. DO is the byte the processor sends. DI is the byte a memory or a peripheral sends back. They are two separate 8-bit groups on the S-100 connector. On this board they share one set of wires at the FPGA.                                          |
| Open collector     | A shared wire that any card may pull down to 0 V, and that no card ever drives up. A resistor (here, the backplane terminator) lets it rise when everybody has let go. Interrupt requests and "ready" lines work this way, so several cards can share them.              |
| Terminator         | The circuit on the backplane that holds idle signal wires at about 2.7 V through 270 ohm resistors, and that absorbs reflections when the machine runs fast.                                                                                                             |
| Level shifter      | A chip that translates between the 5 V of the S-100 bus and the 3.3 V of the FPGA. Outbound signals use 74ACT245 (5 V supply, dual in-line package, order code SN74ACT245N). Inbound signals use 74LVC245 (3.3 V supply, same package).                                  |
| T-state            | One tick of the processor clock. At 2 MHz a tick lasts 500 ns (half a millionth of a second). A memory read takes three ticks, plus extra ticks if a card asks the processor to wait.                                                                                    |
| pSYNC, pDBIN, pWR* | The three timing strobes. pSYNC says "a new cycle is starting." pDBIN says "I am reading, please put a byte on DI." pWR* says "I am writing, the byte on DO is valid."                                                                                                   |
| Status word        | Eight bits that say what kind of cycle this is: instruction fetch, memory read, memory write, input, output, interrupt acknowledge, or halt. The processor puts them on the data wires during pSYNC. The front panel latches them and lights the status lamps from them. |
| MWRT               | Memory write. A pulse that means "store the byte now." On an IMSAI the front panel creates this pulse, not the processor card.                                                                                                                                           |
| XRDY and PRDY      | Two "ready" wires. Both must be high for the processor to finish a cycle. The front panel uses XRDY as its RUN / STOP line. Memory boards use PRDY (pin 72, called RDY on the schematic) when they need extra time.                                                      |
| SSW DSB*           | Sense-switch disable, pin 53. The CP-A pulls it low during an input cycle from port FF hex, which is how a program reads the front-panel sense switches. While it is low the panel puts the switch byte on the ribbon cable (see "The ribbon cable").                                                                                                               |
| POC*               | Power-on clear, pin 99. A long low pulse after power-up, and again after the front-panel RESET switch. Memory boards, peripherals, and the CP-A reset from it.                                                                                                                      |
| DMA, HOLD*, pHLDA  | Direct memory access. Another card pulls HOLD*low to borrow the bus. This board answers with pHLDA and lets go of the address and data wires until HOLD* is released.                                                                                                    |
| JP1 (this board)   | A two-pin header on this processor board. A shunt on it connects the on-board memory-write gate to bus pin 68 (MWRT). Leave the shunt off in an IMSAI. The backplane has a different header that is also printed JP1.                                                     |
| JP1, JP2, JP3 (backplane) | Three-pin headers on the S-100 Motherboard V5. Each one selects how bus pin 20, 53, or 70 is treated. The board prints TER (terminator), COM (the slots), and GND (ground) beside the pins. See "The jumpers".                                      |
| JP4 (backplane)    | A two-pin header on the backplane, printed "Active Termination Enable". Fit the shunt so the terminator circuit receives +8 V.                                                                                                                                          |

## How the S-100 bus works in an IMSAI 8080

### One set of wires, many cards

The chassis holds a row of 100-pin sockets. Pin 1 of every socket is the same wire, pin 2 of every socket is the next wire, and so on. A card never has a private path to the processor. It watches the shared wires and, when the address matches it, it answers.

Six of the pins are the supplies and the main grounds:

| Pins       | What they carry                                                            |
|------------|----------------------------------------------------------------------------|
| 1 and 51   | Unregulated +8 V. Each card makes its own +5 V from this.                  |
| 2          | Unregulated +16 V, for cards that need a positive analog or serial supply. |
| 52         | Unregulated −16 V.                                                         |
| 50 and 100 | Ground.                                                                    |

The other pins are signals. They fall into a few jobs.

**Address, A0 to A23 (16 of these on a stock IMSAI, 24 in the later standard).** The processor puts out the address of the byte it wants. Lamps on the front panel follow A0 to A15.

**Data out, DO0 to DO7.** The byte the processor is sending. During the first tick of every cycle this byte is not data at all: it is the status word, described below.

**Data in, DI0 to DI7.** The byte a memory or a peripheral is sending back.

**Clocks.** Pin 24, called Φ2 on an IMSAI and PHI on this board, is the processor clock. Pin 49, CLOCK, is a separate 2 MHz square wave that other cards may use as a timebase. Pin 25 was Φ1 on the original IMSAI; the later standard redefined it as pSTVAL* ("status valid"). This board can drive either one. The choice is described under "Pin 25" below.

**Strobes.** pSYNC (pin 76) rises at the start of a cycle and stays high for one tick. pDBIN (pin 78) rises when the processor wants to read. pWR*(pin 77) falls when the processor wants to write. MWRT (pin 68) is the memory-write pulse the front panel makes out of pWR*.

**Status, one wire per flag.** sM1, sOUT, sINP, sMEMR, sHLTA, sINTA, sWO*, and sSTACK. These stay valid for the whole cycle. On the CP-A revision 4 schematic the status lamps are wired to these pins directly: pin 44 is sM1, 45 is sOUT, 46 is sINP, 47 is sMEMR, 48 is sHLTA, 96 is sINTA, and 97 is sWO*. The stack lamp is pin 98, called sSTACK. On the 8080 this status wire says that the cycle is a stack access; on the Altair and the IMSAI it exists so that a front panel can show it. The CP-A revision 4 only listens: pin 98 goes through a 220 ohm resistor (R42) to the lamp LS2 ("status SSTACK") and to nothing else. The processor card is therefore the one that has to drive it, from bit DO2 of the status word. Revision 1 of this card drives all eight status pins, pin 98 included, from bit DO2 of the status word. Revision 0 does not (see "Board revisions"). The demo makes no stack cycles, so the lamp stays dark with the demo. The CP-A stop circuit does look at the data-out bus: it waits for pSYNC with data-out bit 5 high (the M1 bit of the status word) and then uses the clock on pin 24.

**Ready, interrupt, and borrow-the-bus wires.** These are open-collector wires. XRDY (pin 3) and RDY (pin 72) hold the processor in a wait. INT*(pin 73) and NMI* (pin 12) ask for an interrupt. VI0*to VI7* (pins 4 to 11) carry the eight old-style vectored interrupt requests. HOLD*(pin 74) asks to borrow the bus, and pHLDA (pin 26) is the answer. TMA0* to TMA3* (pins 55, 56, 57, and 14) are priority lines used when several cards want the bus.

**Disable wires.** ADSB*, CDSB*, SDSB*, and DODSB* tell the processor to let go of the address, the strobes, the status, or the data-out wires. A card that has borrowed the bus uses them.

**Reset wires.** RESET*(pin 75) comes from the front-panel reset switch. POC* (pin 99) is the long reset this card sends out. SLAVE CLR*(pin 54) is the IMSAI EXT CLR line. PHANTOM* (pin 67) lets a boot memory hide the normal memory for a moment.

### What one cycle looks like

Everything the processor does to memory or to a peripheral is one cycle, and every cycle has the same shape. At 2 MHz each step below is 500 ns.

1. **Tick T1.** The address is put on A0–A23 and stays there until the cycle ends. pSYNC goes high. The status word is put on DO0–DO7. In the second half of T1, pSTVAL* goes low to say "the status word is stable." The front panel uses this moment to capture the status lamps, and it looks at bit 5 (the M1 bit) to recognise an instruction fetch.
2. **Tick T2.** pSYNC goes low. The status word stays on DO0–DO7 for two 10 ns clocks after pSYNC falls. On a read, pDBIN goes high, which tells the selected card to drive DI, and the master then releases DO. On a write, the status word is then replaced by the byte being written. At the falling edge of the clock the processor looks at RDY and XRDY. On a write, pWR* goes low at that same edge (the second half of T2), whether or not both are high.
3. **Wait ticks, if needed.** If either ready wire is low, the processor inserts wait ticks and raises PWAIT (pin 27); a write strobe that has already gone low stays low through every wait tick, as the original IMSAI processor card (MPU-A) does and as IEEE 696-1983 section 2.7.5.2 (printed page 26) asks ("held true during any inserted wait states"). The CP-A uses pWR* only as a level to form MWRT, so with a wait tick only the start of MWRT comes earlier; this was derived from the documents and the simulation, not measured on a real CP-A. The front-panel WAIT lamp lights. It samples the ready wires again at every falling clock edge, and it moves on at the next rising edge after both have been seen high.
4. **Tick T3.** On a read, the processor takes the byte from DI at the falling clock edge, and pDBIN falls at the end of the tick. On a write, pWR* is already low (since the second half of T2, 630 ns in total without a wait tick, 500 ns more for each wait tick) and rises 120 ns before the address and the data change, so the address and the data stay valid for 120 ns after the write strobe ends (IEEE 696 asks for at least 100 ns). MWRT has the same shape, but only for memory writes; an output to a peripheral pulses pWR* and does not pulse MWRT.

Then the next cycle starts immediately, or the processor sits idle if it has nothing to do.

A memory read of an instruction sets the M1 bit. A plain memory read sets sMEMR and does not set M1. A memory write sets neither. An input sets sINP. An output sets sOUT. An interrupt acknowledge sets sINTA and M1. A halted processor sets sHLTA and holds PWAIT high so the WAIT lamp stays on. A memory read or write that is a stack access (push or pop) also sets sSTACK, and the status word then shows DO2 as well.

The status word, as it appears on DO0–DO7 during pSYNC, is:

| Kind of cycle         | DO7 MEMR | DO6 INP | DO5 M1 | DO4 OUT | DO3 HLTA | DO2 STACK | DO1 WO* | DO0 INTA | Byte   |
|-----------------------|----------|---------|--------|---------|----------|-----------|---------|----------|--------|
| Instruction fetch     | on       |         | on     |         |          |           | on      |          | A2 hex |
| Memory read           | on       |         |        |         |          |           | on      |          | 82 hex |
| Stack read (pop)      | on       |         |        |         |          | on        | on      |          | 86 hex |
| Memory write          |          |         |        |         |          |           |         |          | 00 hex |
| Stack write (push)    |          |         |        |         |          | on        |         |          | 04 hex |
| Input from a port     |          | on      |        |         |          |           | on      |          | 42 hex |
| Output to a port      |          |         |        | on      |          |           |         |          | 10 hex |
| Interrupt acknowledge |          |         | on     |         |          |           | on      | on       | 23 hex |
| Halt                  | on       |         |        |         | on       |           | on      |          | 8A hex |

The stack bit DO2 is set only when the core marks a memory cycle as a stack access (the input `cyc_stack` of `s100_master.vhdl`). The demo never does. WO* (DO1) is high whenever the cycle is not a write. On the front panel the WO lamp therefore lights for reads and stays dark for writes.

### The lines an IMSAI uses differently from the later standard

The IEEE-696 document, written years after the IMSAI, says that pins 20, 53, and 70 are extra grounds. An IMSAI uses pins 20 and 53 as signals, and grounding either of those two breaks the front panel. Pin 70 is already tied to ground on the CP-A.

| Pin | IEEE-696                    | IMSAI                                                                                                                     |
|-----|-----------------------------|---------------------------------------------------------------------------------------------------------------------------|
| 20  | ground                      | UNPROT. The front panel also uses it as a timing point called T5, and the CP-A drives it. Grounding it disables the EXAMINE and DEPOSIT circuits. |
| 21  | not defined                 | SS, a front-panel sense line. The CP-A drives it. |
| 25  | pSTVAL*                     | Φ1, the first phase of the 8080 clock.                                                                                    |
| 27  | reserved                    | PWAIT, the wait lamp.                                                                                                     |
| 28  | reserved                    | PINTE, the interrupt-enabled lamp.                                                                                        |
| 53  | ground                      | SSW DSB*. The CP-A pulls this low in an input cycle from port FF hex (the sense switches). |
| 68  | MWRT, made by the processor | MWRT, made by the front panel.                                                                                            |
| 69  | reserved                    | PS. The CP-A revision 4 leaves pin 69 unconnected. |
| 70  | ground                      | PROT. The front panel itself ties this pin to ground.                                                                     |
| 71  | reserved                    | RUN. The CP-A drives it. |
| 98  | ERROR* (later standard)     | sSTACK, the 8080 stack status. The CP-A only listens to it (stack lamp).                                                  |

This board follows the IMSAI column. Pins 20, 21, 69, 70, and 71 are labelled on the schematic and are not driven. Pin 53 is an input. Pin 68 is driven only if a shunt is fitted on this board's JP1, which it must not be in this machine. Pin 98 is driven by this board as sSTACK (revision 1; revision 0 treats it differently, see "Board revisions").

## The front panel (CP-A)

The switches and lamps are not wired straight to the S-100 bus. They go to the CP-A board, and that board uses two paths into the processor card.

### The bus

The CP-A watches pSYNC and the clock on pin 24. Its status lamps are tied to the status pins listed above, and its data lamps follow the eight wires of the ribbon cable. It drives XRDY for RUN, STOP, and SINGLE STEP. It drives RESET* from the reset switch. It drives MWRT when a deposit has to be written. It reads PWAIT and PINTE to light those two lamps. The table lists everything the CP-A does on the connector, taken from the revision 4 schematic.

| Pins | What the CP-A revision 4 does there |
|------|-------------------------------------|
| 3 (XRDY), 20 (UNPROT / T5), 21 (SS), 53 (SSW DSB*) | Drives them from gate and flip-flop outputs. It also reads pin 20 back for its own timing. |
| 54 (EXT CLR*), 75 (RESET*) | The RESET / EXT CLR switch S4 pulls them low, through the diode CR1. |
| 68 (MWRT), 71 (RUN) | Drives them from the tri-state outputs of the 8T97 buffer U24. |
| 70 (PROT) | Ties it to ground. |
| 24 (PHI2), 76 (pSYNC), 77 (pWR*), 78 (pDBIN), 45 (sOUT), 46 (sINP), 39 (DO5), 99 (POC*) | Reads them for its own logic. POC* clears the panel's flip-flops and its latch U5. A8 to A15 are also decoded: all eight high means port FF. |
| A0 to A15, 26 (pHLDA), 27 (PWAIT), 28 (PINTE), 44 to 48 (status), 96 (sINTA), 97 (sWO*), 98 (sSTACK) | Lamps only, each through a 220 ohm resistor. |
| All other pins | Not connected. In particular the CP-A does not use pin 25, CLOCK (pin 49), RDY (pin 72), DI0 to DI7, or any data-out bit except DO5. |

STOP works like this. The panel waits until an instruction fetch is under way (pSYNC high and DO5 high) and then pulls XRDY low at the falling edge of the clock. The processor finishes tick T1, enters tick T2, sees XRDY low, and stays in wait ticks with PWAIT high. The address lamps freeze on the instruction that was about to run, and the data lamps show the byte on the data wires. RUN lets XRDY go high, and the processor continues. SINGLE STEP lets XRDY go high for one instruction and then pulls it low again.

### The ribbon cable

The second path is a 16-wire ribbon cable between the front panel and the processor card. On the original MPU-A this cable lands on the processor's own data pins, the pins that sit between the processor and the bus transceivers. The panel can put a byte on that cable. When a program reads port FF hex (the sense switches), the CP-A pulls SSW DSB* low during that input cycle and puts the switch byte on the cable. The processor then reads the panel's byte instead of the byte from memory. EXAMINE and DEPOSIT use the cable too, but the revision 4 schematic shows no bus signal for them: the panel enables its cable drivers from an internal signal there, not from SSW DSB* (see "Open items").

The eight data wires of the cable are pulled up to 5 V by 1 kΩ resistors on the processor card. The panel pulls a wire low with an open-collector driver (a 7405) when that bit should be 0.

On the CP-A the cable socket is U2, a 16-pin dual-in-line socket, not an insulation-displacement plug. The schematic ties the pins in pairs: pin 1 with pin 16, pin 2 with pin 15, and so on down to pin 8 with pin 9. Pair 1 is data bit 0 and pair 8 is data bit 7. On the original processor card only pins 1 to 8 of that socket are connected. Pins 9 to 16 are open there, because they are already joined to the data bits on the CP-A. Grounding them would short the data bits to ground. The cable does not carry a separate ground. The return is the ground both cards already share through the backplane.

J5 on this board is a different connector. It is a 16-pin insulation-displacement header with data on the odd pins and ground on the even pins:

| J5 pin | Signal |
|--------|--------|
| 1      | D0     |
| 3      | D1     |
| 5      | D2     |
| 7      | D3     |
| 9      | D4     |
| 11     | D5     |
| 13     | D6     |
| 15     | D7     |
| even   | ground |

The CP-A cable will not seat on J5, and a plain pin-number adapter would connect data bits to those grounds. The small board in `cpa-cable-adapter/` sits on J5 and gives the cable a 16-pin dual-in-line socket wired as on the original processor card: socket pins 1 to 8 go to J5 pins 1, 3, 5, 7, 9, 11, 13, and 15. Socket pins 9 to 16 are left open. Pin 1 of the cable must meet pin 1 of that socket. The stripe on a ribbon is not a reliable mark; one documented IMSAI cable has the stripe on the other edge.

### Examine and deposit, on a real processor

EXAMINE forces the processor to read three bytes that did not come from memory: the instruction `C3` (JMP), then the low half of the address switches, then the high half. A real 8080 executes that JMP, so the next instruction fetch happens at the address in the switches, and the panel stops it there. You see that address and that memory byte on the lamps.

DEPOSIT, while the processor is stopped, puts the data switches on the cable and pulses MWRT. The address is whatever the processor is still holding. The byte has to reach the DO wires, because memory cards listen to DO, not to the private cable. The original processor card's data-out transceiver is pointed at the bus and simply repeats whatever is on the processor's pins, so the deposited byte shows up on DO.

EXAMINE NEXT and DEPOSIT NEXT do the same thing one address further on, by making the processor execute a NOP, which adds one to the address.

### What the panel does to this board

This board reproduces the electrical half of that arrangement.

- SSW DSB* low turns the data-in transceiver off, so the S-100 data-in wires and the panel cannot both drive the FPGA.
- The same signal turns the cable receiver on, so the cable drives the FPGA data pins. The FPGA itself lets go of those pins while SSW DSB* is low, and it waits one clock after a synchronizer has seen the signal high again before it drives them. That is what keeps the cable and the FPGA from fighting.
- The data-out transceiver stays pointed at the bus and repeats those pins, so a deposited byte reaches the data-out wires and the memory cards.

The demo program behind this wiring does not execute `C3` or NOP. What that means for the lamps is in the testing chapter.

If the ribbon cable is unplugged, the CP-A still drives SSW DSB* high except in input cycles from port FF hex, so the DI transceiver works normally and the card keeps running. With no CP-A in the machine, pin 53 is held high only by the terminator, and only if backplane JP2 has its shunt on TER–COM. The panel switches that depend on the cable do nothing. There is no lamp that says the cable is missing.

## The backplane

The backplane is the S-100 Motherboard V5 (`S100MotherboardV5/`, printed "N8VEM S-100 Backplane Version 5" on the board). It has nine slots, an active terminator, and its own power supply. Slot 1 is spaced about one inch (26.4 mm) from slot 2 so that an IMSAI front panel fits; the other slots are at 0.75 inch (19.05 mm). Mounting holes suit an IMSAI or Altair chassis. The board was ordered ready-made and has not been tested in this project yet.

### Power on the backplane

The backplane takes 24 V direct current from a barrel jack (J1) through the power switch SW2. Any input from 15 V to 29 V works. Three plug-in switching regulator modules turn it into the three S-100 supplies. The values are a little off the nominal ones, which the cards tolerate because each card makes its own regulated voltages.

| S-100 rail | Pins  | Module                              | Output | Current limit               |
|------------|-------|-------------------------------------|--------|-----------------------------|
| +8 V       | 1, 51 | Pololu D36V50F7 (IC5)               | +7.5 V | 5 A                         |
| +16 V      | 2     | Pololu D30V30F15 (IC4)              | +15 V  | 2.7 A                       |
| −16 V      | 52    | Texas Instruments PTN78000AAH (IC3) | −15 V  | see the module's data sheet |

Three LEDs (D1 to D3) show the rails. Connector P1 (a six-pin screw terminal) takes the three rails from a bench supply instead, each through a resettable fuse: F2 (2.5 A hold) on +8 V, and F3 and F1 (0.5 A hold) on +16 V and −16 V. To use it, take the module of that rail out of its socket. The backplane is meant for three or four cards; the +8 V module has to supply all of them.

Two things follow for this board. The +8 V rail is 7.5 V, not 8 V or more, and the 7805 on this board (U1) needs about 2 V of headroom, so it runs close to its limit. Measure the +8 V at this board's slot with the machine running (see "Backplane checks"). And every card shares the 5 A of the +8 V module.

### The terminator

For a machine at 4 MHz or slower the backplane works without its terminator. This board does not: it has no pull-up of its own on the open-collector wires (see the end of this chapter), so it needs the terminator at any speed. At the 6 MHz this board is designed for, the terminator is needed for the signal quality as well. Fit it, also for the demo.

The terminator is an active circuit: an LM4250 amplifier and a pair of power transistors hold a rail called `Vacc` at 2.7 V. Adjust trimmer R1 until a meter on that rail reads 2.7 V. The board prints "ADJUST R1 TO GET 2.65 TO 2.70V HERE" at the test point; aim for 2.7 V. The two-pin header JP4 ("Active Termination Enable" on the board) connects the +8 V rail to this circuit when its shunt is fitted, and the LED D4 lights while the circuit runs.

Eleven resistor networks, RR1 to RR11, connect the signal pins to Vacc through 270 ohm. RR1 to RR10 are 10-pin single-in-line packs with pin 1 as the common pin and nine 270 ohm resistors (for example Bourns 4610X-101-271). RR11 is a 5-pin pack with the common pin and four resistors; it terminates pin 48 (sHLTA), pin 49 (CLOCK), pin 98 (sSTACK), and pin 99 (POC*). Together the networks terminate 94 wires. Only the power and ground pins (1, 2, 50, 51, 52, and 100) are never terminated. Pins 20, 53, and 70 reach a 270 ohm resistor as well, but only after their jumper joins that resistor to the slot pin (next section). Fit all networks in sockets so that they can be removed.

**Do not remove the JP4 shunt and leave the networks in.** Without that shunt the terminator circuit has no supply, and in the schematic Vacc is then held at about 0 V by the 1 kΩ resistor R8. The networks pull every terminated wire towards 0 V through 270 ohm, so every open-collector wire, RESET* and POC* included, looks asserted. If you want no termination, take out all eleven networks and remove the JP4 shunt. This board then has no pull-up on the bus at all and will not work.

The four 2×13 headers P2 to P5 bring the bus out for a logic analyser or an expansion cable. They carry no terminators of their own.

### The jumpers

The backplane has four jumper headers. JP1, JP2, and JP3 are three-pin headers. JP4 is a two-pin header. A shunt is the small plastic cap that joins two neighbouring pins. This processor board has its own two-pin header, also printed JP1; that one is described under "Level shifters" and is a different jumper.

On each three-pin header the board prints the three pin names:

| Silk | Which pin                         | What that pin is                                                                 |
|------|-----------------------------------|----------------------------------------------------------------------------------|
| TER  | one outer pin, the square pad     | A 270 ohm resistor to the 2.7 V terminator rail                                  |
| COM  | the middle pin                    | The S-100 pin itself, common to every slot                                       |
| GND  | the other outer pin               | Ground                                                                           |

JP1 is printed "JP1" and "PIN 20". JP3 is printed "JP3" and "PIN 70". Those two headers share one "TER COM GND" legend. JP2 is printed "JP2" and "PIN 53", with its own "TER COM GND" legend. Read the silk beside each header: the square pad is TER, the middle pad is COM, and the remaining pad is GND.

A shunt on a three-pin header covers two neighbouring pins:

- **TER–COM.** The bus pin is terminated. When nothing drives it, it sits near 2.7 V through 270 ohm.
- **COM–GND.** The bus pin is tied to ground. That is the IEEE-696 setting.
- **No shunt.** The bus pin is joined neither to the terminator nor to ground. It floats unless a card drives it. It does not sit at 2.7 V.

For this IMSAI, fit the shunts as follows.

| Jumper | Bus pin          | Shunt        | Why                                                                                                                                                                      |
|--------|------------------|--------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| JP1    | 20, UNPROT / T5  | TER–COM      | A shunt on COM–GND grounds pin 20 and disables EXAMINE and DEPOSIT. The CP-A drives pin 20 while it is fitted. The terminator gives the pin a defined level when it is not. |
| JP2    | 53, SSW DSB*     | TER–COM      | A shunt on COM–GND holds SSW DSB* low, and this board then never reads the bus data. The CP-A drives pin 53 while it is fitted. The terminator holds it high when the CP-A is missing. |
| JP3    | 70, PROT         | COM–GND      | The CP-A already ties pin 70 to ground, and IEEE-696 makes pin 70 a ground. A shunt on TER–COM would pull against that ground and waste about 10 mA. No shunt is also safe while the CP-A is fitted, because the CP-A still grounds pin 70. |
| JP4    | terminator power | shunt fitted | The two-pin header printed "JP4" and "Active Termination Enable". The shunt feeds +8 V to the terminator. LED D4 lights while that circuit runs.                          |

### What this means for the pull-ups on our board

The terminator holds the open-collector wires at 2.7 V, so this board does not add its own pull-up to 5 V on them. It relies on the backplane for all 28 open-collector translators on this board (29 on revision 0): 26 wires it can pull low, plus MWRT and SSW DSB*, which it only reads. On the V5 backplane every one of them is on a resistor network, SSW DSB* only if JP2 has its shunt on TER–COM.

One resistor on this board pulls to 5 V anyway: R42 on POC* (2.2 kΩ). The older N8VEM backplane did not terminate that pin, which is why it is there. On the V5 backplane RR11 terminates it, so R42 is redundant. Fitting it is harmless: the idle level of that wire rises from 2.7 V to about 2.95 V. Leave it off unless you also want the wire to work with the terminator removed. Revision 0 had a second resistor of this kind, R22 on pin 98. Revision 1 has none there: pin 98 is now a driven status line, and RR11 terminates it like the other status lines.

## This board

The KiCad project is `s100-bus-master/s100-template.kicad_sch`. It has four sheets.

| Sheet          | File                      | What is on it                                                                        |
|----------------|---------------------------|--------------------------------------------------------------------------------------|
| Root           | `s100-template.kicad_sch` | The S-100 edge connector and the names of every bus wire.                            |
| FPGA           | `fpga.kicad_sch`          | The two 50-pin sockets J3 and J4 for the Trenz module, and the FPGA pin names.       |
| Level Shifter  | `level_shifter.kicad_sch` | The 5 V ↔ 3.3 V translation, the front-panel connector, and the memory-write jumper. |
| Power Delivery | `power.kicad_sch`         | The two regulators that make 5 V and 3.3 V from the bus +8 V.                        |

### Power

The S-100 +8 V rail is fused on this board (a Bourns MF-RHT300 polyfuse, which holds 3 A) and then fed to a 7805 regulator, U1, in a TO-220 package. That makes +5 V for the level shifters' bus side, the cable pull-ups, and the memory-write gate. A second regulator, U2, an LM1117T-3.3 in the same package, takes that 5 V and makes +3.3 V for the FPGA side of the level shifters and for the Trenz module. The Trenz module must be ordered or jumpered for 3.3 V input/output. Fit a small heatsink on U1: it drops about 3 V, and that difference turns into heat. The unregulated +8 V rail must stay above about 7.5 V, because a 7805 needs roughly 2 V of headroom. The V5 backplane makes 7.5 V on that rail, so this board runs right at the limit: measure the +8 V at this board's slot with the machine running. The ±16 V rails are not used by this card; they pass through the backplane to other cards.

### The Trenz module and the FPGA sockets

J3 (bank 34 of the FPGA) carries the address, the clocks, the strobes, the status lines, and two control signals for the level shifters. J4 (bank 35) carries the eight data wires, the open-collector lines, the front-panel SSW DSB* input, and the remaining level-shifter controls. Two pins, SPARE0 and SPARE1, are unused.

The module's own 100 MHz oscillator is the timebase everything else is divided down from. The green user light-emitting diode on the module is wired but the demo does not blink it.

A JTAG (Joint Test Action Group) load of the FPGA program lasts until the module power is removed. To store that program in the TE0725 flash, follow [`../vivado/PERMANENT_BITSTREAM.md`](../vivado/PERMANENT_BITSTREAM.md).

Until the FPGA has finished loading its program, pull-up resistors hold the output-enable pins high. Those enables are active low, so a high switches the transceiver off. The one exception is U10, the clock chip, whose enable is tied on. Its inputs have resistors to ground, so PHI and CLOCK stay low until the FPGA starts driving them. During power-up the card therefore does not put an address or data on the bus, and the clocks sit low.

### Level shifters

There is no through-hole version of a single chip that translates both ways between 5 V and 3.3 V, so each direction is its own chip. All of them are the ordinary 20-pin dual in-line package.

A 74ACT245 is powered from 5 V. A 3.3 V high from the FPGA is a valid high for it, and its outputs are 5 V, which is what the S-100 bus expects. Each pin is specified to sink 24 mA, and the ground pin is rated for 200 mA, so a byte of all zeros (about 70 mA through the backplane terminator) stays inside the rating. The part to order is SN74ACT245N. Its direction pin is tied to 5 V, so it always drives from the FPGA side toward the bus. A 74LVC245 is powered from 3.3 V. Its inputs accept 5 V from the bus, and its outputs are 3.3 V, which is what the FPGA accepts. Its direction pin is tied to ground, so it always drives from the bus toward the FPGA.

The direction is strapped with a wire and cannot be turned around. Turning a 74ACT245 around would drive 5 V into an FPGA pin. The two FPGA pins `LS_BUS_DIR` and `LS_DATA_DIR` are still on the connector but unused after the board was redesigned. But I decided to keep them for a possible revision later.

| Chip | Part     | What it carries                                 | Output enable                                                     |
|------|----------|-------------------------------------------------|-------------------------------------------------------------------|
| U5   | 74ACT245 | Address A0–A7, toward the bus                   | `LS_BUS_OE*`                                                      |
| U6   | 74ACT245 | Address A8–A15, toward the bus                  | `LS_BUS_OE*`                                                      |
| U7   | 74ACT245 | Address A16–A23, toward the bus                 | `LS_BUS_OE*`                                                      |
| U8   | 74ACT245 | The seven status lines, toward the bus          | `LS_BUS_OE*`                                                      |
| U9   | 74ACT245 | pSYNC, pSTVAL*, pDBIN, pWR*, and sSTACK (pin 98), toward the bus | `LS_BUS_OE`*                                                      |
| U10  | 74ACT245 | PHI, pHLDA, PWAIT, CLOCK, PINTE, toward the bus | Tied on. Inputs pulled down.                                      |
| U11  | 74ACT245 | Data out, DO0–DO7, toward the bus               | `LS_DO_OE*`                                                       |
| U12  | 74ACT245 | FPGA toward the front-panel cable               | Off while the panel is active, and until the FPGA enables the bus |
| U13  | 74LVC245 | Data in, DI0–DI7, toward the FPGA               | Off while the panel is active                                     |
| U14  | 74LVC245 | Front-panel cable toward the FPGA               | On while SSW DSB* is low                                          |

U5 through U9 share one enable, `LS_BUS_OE*`. In normal running they are enabled. They switch off together when another card borrows the bus (HOLD* / pHLDA, or one of the disable lines ADSB*, CDSB*, SDSB*).

U10 stays enabled while the bus is borrowed. PHI, CLOCK, pHLDA, PWAIT, and PINTE have to keep running so the front panel and the borrowing card still have a clock and can see that the processor has let go. The five inputs of U10 each have 10 kΩ to ground, so those lines rest at 0 V until the FPGA is configured and drives them.

U11, U13, and the two cable chips are all wired, on the FPGA side, to the same eight pins. That is safe because only one of them drives those pins at a time. U11 points at the bus, so on the FPGA side it only listens. U13 listens to DI and drives the FPGA pins only during a read. U14 drives the FPGA pins only while the front panel is forcing a byte onto the cable.

U15, U16, and U17 make the front-panel steering and the memory-write pulse. They are ordinary 14-pin gates. Unused gates in the same package have their inputs tied to ground.

- U15 is a 74HCT04 inverter. One gate turns SSW DSB* into the opposite sense. A 3.3 V high is a valid high for this gate.
- U16 is a 74HCT32, two OR gates. While the front panel pulls SSW DSB* low, one gate forces the DI chip off and the other forces the cable driver off, even if the FPGA is asking to read. The cable driver is also held off until the FPGA enables the bus, so it stays quiet during configuration.
- U17 is a 74HCT02 NOR gate. Its output is high only when pWR* is low and sOUT is low, which is exactly a memory write. The two-pin header **JP1** on this board connects that output to MWRT. **Leave the shunt off.** In an IMSAI the CP-A drives MWRT, and two drivers on that wire would fight. Fit the shunt only in a chassis *that has no front panel* and whose memory cards expect the processor card to create MWRT. U17 is a small gate (about 4 mA). That is enough for a short bus; a chassis with many memory cards may want a stronger driver later.

### The open-collector translators

Twenty-eight TN0702 transistors, Q1 to Q7 and Q9 to Q29 (Q8 existed only on revision 0), translate the shared open-collector lines. The order code is TN0702N3-G, a small transistor in the TO-92 package. The gate is tied to 3.3 V. A low on the FPGA side pulls the bus side low, and a low on the bus side pulls the FPGA side low. The FPGA either pulls its side low or lets go; it never drives a high. The 10 kΩ resistor on the FPGA side is the bias for that transistor. The bus side has no pull-up resistor of its own, except R42 on POC*. On the V5 backplane it is redundant; see the backplane chapter. (On revision 0, Q8 and R22 sat on pin 98, which the schematic called ERROR*.)

This part is specified to start conducting by 1.0 V, and its on-resistance is guaranteed at 3 V of gate drive (2.5 Ω at most). With the gate at 3.3 V it is fully on, and the bus wire is pulled to a solid low. Fit it with the flat face toward you and the pins pointing down: source, gate, drain, from left to right. That matches the footprint on the board.

MWRT and SSW DSB* pass through these transistors as inputs only. The FPGA listens to them and does not pull them.

### Pins this board drives, and pins it only listens to

Driven as a normal output: A0–A23, the eight status lines (sSTACK on pin 98 included), pSYNC, pSTVAL*(or Φ1), pDBIN, pWR*, PHI, CLOCK, pHLDA, PWAIT, PINTE, and DO0–DO7.

Driven as an open collector, and only pulled low when needed: POC*. The demo never pulls the interrupt, hold, or disable lines; the wiring is there for the later processor program.

Listened to: DI0–DI7, RDY, XRDY, INT*, NMI*, HOLD*, the eight VI* lines, the four TMA*lines, the four disable lines, RESET*, SLAVE CLR*, PHANTOM*, PWRFAIL*, MWRT, and SSW DSB*.

Pin 98 was the exception on revision 0, where it was a listen-only open-collector wire named ERROR*. On revision 1 it is a normal status output.

Not connected to the FPGA: SIXTN*and sXTRQ* (the 16-bit request pair; this card is 8-bit only), UNPROT, SS, PS, PROT, RUN, and the ±16 V rails.

## What the demo does

The VHDL in `s100-bus-master-fpga/` is three layers.

`main.vhdl` is the only file that knows about pins and level shifters. It turns the wires into named bus signals and keeps the transceivers from driving into each other.

`s100_master.vhdl` produces the bus cycles described in the S-100 chapter: the clock, pSYNC, the status word, pDBIN, pWR*, the wait states, the hold handshake, and POC*. A processor core talks to it with a request and an acknowledge, not with bus timing.

`s100_application.vhdl` is the demo that stands in for that processor. Replacing the demo with an 8085 is a change inside this one file. The other two stay.

At power-up, and whenever RESET*is low, the master holds POC* low. After RESET*is released it waits 20 ms (2 000 000 ticks of the 100 MHz clock) and then lets POC* rise. The same 20 ms follows configuration of the FPGA. While POC* is low, the demo is held reset and no cycle runs.

After that the demo asks for cycles one at a time:

1. It reads an instruction byte from address 0000, then 0001, then 0002, and so on, each one marked as an instruction fetch (status byte A2 hex). The address lamps count. The byte it reads is kept only so it can be written out later; it is not executed.
2. When the low half of the address rolls from FF to 00 (every 256 reads), it writes that saved byte to output port F0 hex, then reads port F0 hex back, then goes on with instruction fetches. The address lamps show 00F0 for those two cycles, and the status lamps show OUT and then INP.

The clock on pin 24 is 2 MHz. Pin 49 is a separate 2 MHz square wave. PWAIT goes high only while XRDY or RDY holds a cycle. PINTE stays dark, because the demo reports interrupts as disabled. The demo never halts and never asks for the bus itself.

Because the demo does not execute instructions:

- STOP freezes the lamps, and RUN continues the count. SINGLE STEP advances one cycle, which is usually one address.
- EXAMINE does **not** move the lamps to the address in the switches. The panel still jams `C3` and the address bytes onto the data wires, and the card will read them, but the demo then adds one to its own address instead of jumping.
- DEPOSIT can still write. While the card is stopped it holds the current address, the panel places the switch data on DO through the cable, and the panel pulses MWRT. A memory card at that address stores the byte. The address is the demo's address, not an address chosen with EXAMINE.
- No program will run, and an interrupt from another card is ignored.

## Testing the demo

Do these with the terminator fitted and set to 2.7 V, no shunt on this board's JP1, backplane JP1 and JP2 shunted TER–COM, backplane JP3 shunted COM–GND, backplane JP4 shunted, and the ribbon cable plugged into J5 only after its pin order has been checked. A memory card is needed for the deposit test. It is not needed to see the lamps count: with no memory, the terminator holds DI at a high level, so a read returns FF hex and the data lamps are all on.

Watch the bus with the front panel first. A logic analyser on pSYNC, PHI, pDBIN, pWR*, XRDY, PWAIT, and DO0–DO7 is useful for the timing checks, and it is not required to see that the lamps behave.

### Backplane checks (no cards fitted)

Do these once, on the backplane alone: no cards, not even the CP-A, and this board not yet plugged in. A meter on a 20 V direct-current range is enough. Measure against ground (pin 50 or 100).

1. Switch on the 24 V supply. The LEDs D1 to D3 light, and so does D4 (JP4 shunt fitted).
2. Measure the rails at any slot: pins 1 and 51 should read about +7.5 V, pin 2 about +15 V, and pin 52 about −15 V.
3. Measure Vacc at pin 1 of any resistor-network socket (RR1 to RR11; pin 1 is the common pin, with the network fitted or not). Adjust R1 until it reads 2.7 V.
4. With the networks fitted, measure the idle level of some terminated wires: RDY (pin 72), INT* (73), RESET* (75), POC* (99), pin 98, and CLOCK (49). Each should read about 2.7 V. A wire that reads near 0 V is held low by something: a short, or a missing JP4 shunt.
5. Measure pin 53 with JP2 shunted TER–COM: it should read the same 2.7 V as the other wires. This is the check that the terminator really reaches pin 53, which this board reads. With no shunt on JP2 the pin floats and the reading means nothing. Do the same for pin 20 with JP1 shunted TER–COM. Do it with the CP-A removed; with the CP-A fitted the panel drives both pins itself. Pin 70 with JP3 shunted COM–GND should read 0 V.
6. Later, with the cards fitted and the demo running, measure the +8 V at this board's slot. It should stay above about 7.5 V; if it sags below that, the 5 V on this board will sag with it.

### Power-up and reset

1. Switch the machine on and confirm +8 V at the backplane, then +5 V and +3.3 V on this board, before you rely on the lamps.
2. For the first 20 ms after the FPGA has loaded, POC*(pin 99) should be low, and the address and data transceivers should be off. After that POC* rises and the address lamps start at 0000 and count.
3. Press the front-panel RESET switch. RESET*(pin 75) goes low, this board answers by pulling POC* low, the count stops, and about 20 ms after you release RESET the count starts again at 0000.
4. While the FPGA is loading, no address or data wire should be driven by this card. The pull-ups on the level-shifter controls are what guarantee that. If the bus is being fought during power-up, those pull-ups or the enable wiring are the place to look.

### The running count

1. With RUN on and nothing pulling XRDY low, the address lamps count in binary. They will look blurred. That is expected at 2 MHz.
2. The status lamps show MEMR, M1, and WO for these fetches (status byte A2 hex). WO lights because the cycle is not a write. The STACK lamp stays dark: the demo makes no stack cycles. (A revision 0 board with the revision 0 FPGA program may show it faintly lit; see "Open items".)
3. Every 256 addresses the pattern breaks for two cycles: the address lamps show 00F0, first with OUT lit, then with INP lit. If no board answers port F0, the byte read back is FF because of the terminator.
4. Pin 24 is a 2 MHz square wave. Pin 49 is a 2 MHz square wave too, and it is not the same signal: it does not have to line up with pin 24. Pin 49 is driven by this board and terminated by RR11 on the backplane. If it looks rounded or rings, check first that RR11 is fitted and seated.

### The stack status line (pin 98)

Pin 98 is sSTACK, the 8080 stack status. The CP-A shows it on its STACK lamp. The demo makes no stack cycles, so this part has a wiring check and an idle-level check with the demo as it is, and a function check with the test aid `STACK_DEMO` described below. Use a meter or a logic analyser; the STACK lamp alone only shows a rough average.

1. Unpowered, with a continuity tester on a revision 1 board: pin 6 of U9 goes to pin 3 of RN2 and to pin 20 of J4 (the FPGA side, net F_sSTACK) and not to 0 V. Pin 14 of U9 goes to pin 98 of P1. Pin 13 of U9 goes nowhere. Q8 and R22 are not fitted. (Pin 98 of P1 is the bus side, see the backplane chapter.)
2. Powered, FPGA loaded, `POC*` released, demo running: pin 98 reads 0 V (below 0.4 V) and does not move, and the STACK lamp on the CP-A is dark. At the same time the other status wires move: pin 47 (sMEMR) and pin 44 (sM1) are high during the fetches, and pin 97 (sWO*) is high too. This shows that pin 98 is driven and not merely floating: with the board unplugged, or before `POC*` is released while the status buffers are still off, the same pin reads the terminator level of 2.7 V instead. A steady 2.7 V with the demo running means that U9 is not driving the channel: check pin 14 of U9, `LS_BUS_OE*`, and the wire from pin 6.
3. Function check with the test aid. In `s100_application.vhdl` set the generic `STACK_DEMO` to `true`, build the FPGA program again, and load it. The demo then marks every fetch with address bit 4 high as a stack access. Expected: pin 98 is high (a clear high level, well above the 2.7 V of the terminator) during exactly those fetches, and low during the others, so it follows address bit A4 (read A4 on the address lamps or on the analyser). The status byte on DO0 to DO7 during pSYNC is A6 hex in the marked fetches and A2 hex in the others, so DO2 (bit 2) is what drives pin 98. Pin 98 changes together with the other status wires at the start of the cycle; it does not change in the middle of the cycle. The STACK lamp is lit part of the time and looks dimmer than a lamp that is on all the time.
4. In the same run, look at the two I/O cycles at address 00F0 (output, then input; once every 256 fetches). Pin 98 must be low in both, because an I/O cycle can never be a stack cycle. The status bytes are 10 hex and 42 hex.
5. Pin 98 keeps the value of the last cycle until the next pSYNC. Do not read a high level between cycles as a fault.
6. Set `STACK_DEMO` back to `false` before you load the program that you want to keep. The demo in the FPGA image does not use the stack.

### Stop, run, and single step

1. STOP pulls XRDY low on the next instruction fetch. PWAIT goes high, the WAIT lamp lights, and the address freezes. The data lamps settle on the byte of that cycle instead of blurring.
2. RUN lets the count continue from that address. The address must not restart at 0000.
3. SINGLE STEP advances one fetch per press, so the address increases by one. Once every 256 steps the step lands on the port-F0 output, and the next step on the port-F0 input, with address 00F0 and the OUT or INP lamp. The step after that returns to instruction fetches.
4. On a fetch that is stopped in a wait tick, pDBIN stays high, pSYNC stays low, and the address does not change. pWR* stays high.

### The cable and deposit

1. Unplug the ribbon cable, leave RUN on, and confirm the count still runs. Plug it back.
2. STOP the machine. Set the data switches to a recognisable pattern such as A5 hex (1010 0101). Press DEPOSIT, with a memory card in the machine at the address shown on the lamps. MWRT (pin 68) must pulse once, and it must come from the front panel: this board's JP1 has no shunt, so this board is not driving it. EXAMINE will not bring that address back (see above), so check the stored byte by reading that memory another way, or by stopping at the same address again and looking at the data lamps.
3. During that deposit, the byte on DO must match the data switches. This is the check that U9, U12, and the data-out repeater are wired the right way. SSW DSB* is not expected to go low here: on the CP-A revision 4 it goes low only in an input cycle from port FF hex. Watch it anyway. If it stays high while the cable carries the byte, the steering of the DI transceiver and the cable receiver does not follow the jam (see "Open items").
4. Press EXAMINE. The address lamps will step, not jump to the address switches. On a logic analyser you should still see the panel place `C3`, then the low address byte, then the high address byte, on the cable. Seeing those bytes proves the cable and the transceiver. Whether SSW DSB* is low while they are there is the open question in "Open items". The lamps not jumping proves only that the demo is not a processor, which is expected.

### Wait from a memory card, and bus borrowing

1. If you have a card that pulls RDY (pin 72) low to ask for wait states, confirm that PWAIT lights for those cycles and that the cycle completes once RDY is released. The demo treats RDY and XRDY the same way.
2. If you have a direct-memory-access card, confirm that HOLD*low makes this board raise pHLDA, release the address, status, strobe, and data-out wires, and keep PHI, CLOCK, PWAIT, and PINTE running. When HOLD* is released, the count resumes. This is optional; the demo itself never generates a hold. The FPGA also grants HOLD* while halted, after the halt cycle, and stays halted when HOLD* is released. The demo never executes HLT, so this board check needs a later processor program.

### Things the demo will not show

1. PINTE stays off. INT*and NMI* can be asserted by another card and this board will see them, but the demo does not act on them.
2. The halt lamp stays off. The demo never executes HLT.
3. EXAMINE, EXAMINE NEXT, and DEPOSIT NEXT do not move the address to the switches or to the next address. That behaviour arrives with the processor core.
4. No instruction, no CP/M, and no front-panel program switch will execute.

### After the demo looks right

1. Pin 25 can stay as pSTVAL*. The CP-A revision 4 stop circuit uses pin 24 and data-out bit 5, not pin 25. The pin-25 option in the FPGA program drives Φ1 instead, for a chassis whose front panel was built around that older clock. It is not required for this CP-A.
2. Only when this list is green does it make sense to replace the demo with the 8085 and raise the clock. The board is laid out for up to 6 MHz. The backplane terminator is required at that speed. The 8085 program has to use the same request-and-acknowledge handshake as the demo: keep the request stable until the acknowledge, and present the next request within half a tick if cycles should run back to back.

## Before you order the board

- Fit the cable adapter in `cpa-cable-adapter/` between the CP-A ribbon and J5. Do not plug the dual-in-line cable straight onto J5, and do not ground adapter socket pins 9 to 16.
- Order ten 10-pin, 9-resistor, 270 ohm networks (RR1 to RR10) and one 5-pin, 4-resistor, 270 ohm network (RR11) for the backplane, and fit them in sockets.
- Fit the terminator, fit the shunt on backplane JP4, and set R1 to 2.7 V.
- Leave this board's JP1 with no shunt. Shunt backplane JP1 and JP2 TER–COM, and shunt backplane JP3 COM–GND.
- R42 (2.2 kΩ to 5 V on POC*) is redundant on the V5 backplane. Leave it off, or accept an idle level of about 2.95 V on that wire.
- The layout file `s100-bus-master/s100-template.kicad_pcb` is updated to revision 1: Q8 and R22 are gone, U9 pin 6 (F_sSTACK) and U9 pin 14 (sSTACK, to pin 98 of P1) are routed, and the design rule check reports no clearance error and no unconnected item. The production files in `s100-bus-master/pcbway_production/` were made from revision 0 and still contain Q8 and R22. Export new ones before you order.
- The data-out transceiver repeats the FPGA data pins onto DO even during a read, so that deposit works. A card that samples DO while pDBIN is high will see the byte being read. That is how an original processor card behaved.

## Open items

These are the places where the hardware or the VHDL does not yet match what this manual says the machine needs.

1. **Revision 0 boards and pin 98 (sSTACK).** On an Altair and an IMSAI pin 98 is the 8080 stack status, and the CP-A lights its STACK lamp from it. Revision 1 drives it. A revision 0 board cannot drive it as a status line, because its translator Q8 can only pull pin 98 low. The effects, worked out from the schematics and **not yet tried on hardware**:
   - With the revision 0 FPGA program nothing ever pulls pin 98 low, so it idles at the terminator level: 2.7 V, or 2.95 V with R22 fitted. That is a logic high for TTL inputs (2.0 V), but not for plain CMOS inputs at 5 V. The STACK lamp on the CP-A is an LED with a 220 ohm resistor to ground, so it glows faintly instead of staying dark (roughly 2 mA at an assumed LED voltage of 1.9 V). A card that reads pin 98 as sSTACK sees a permanent stack access. The demo, the other lamps, and every other signal are not affected, and no cycle of this board depends on pin 98.
   - The revision 1 FPGA program runs on a revision 0 board without any change. Pin E2 is the same FPGA pin that revision 0 uses for ERROR*, and it ends at the source of Q8. The program drives it low when there is no stack cycle, so Q8 pulls pin 98 to 0 V and the lamp is dark. In a stack cycle it drives it high, Q8 switches off, and the terminator lifts pin 98 to 2.7 V (2.95 V with R22). The lamp then glows faintly and a TTL card sees a stack access. A card that needs a full 5 V level on pin 98 needs revision 1.
   - The demo works without any rework. Rework is only needed for a full 5 V level on pin 98.
   - **Rework of a revision 0 board to revision 1.** The result is the circuit of the revision 1 schematic: sSTACK comes from a free channel of the status buffer U9, which has the same enable (`LS_BUS_OE*`) and the same direction as the other status lines. Work on the unpowered board:
     1. Desolder Q8. Desolder R22 as well if it is fitted (leaving it in does no harm; it only adds about 2 mA when pin 98 is low).
     2. Take U9 out of its socket and bend its pin 6 outward so that it no longer touches the socket. On the board pin 6 is tied to 0 V. If U9 is soldered in, cut the two copper tracks that lead to pad 6 on the component side instead.
     3. Solder a wire from the bent pin 6 of U9 to the square pad of Q8 (pad 1, the FPGA side, called F_ERROR* on the revision 0 board). It is about 23 mm long.
     4. Solder a wire from the pad of U9 pin 14 on the underside of the board (it is not connected) to pad 3 of Q8, the one that joins pin 98. With the flat face of Q8 toward you and the pins down, that is the right-hand pad. It is about 31 mm long.
     5. Leave Q8 pad 2 (the middle one, +3.3 V) empty.
     6. Before switching on, check with a continuity tester: pin 6 of U9 is not connected to 0 V, pin 6 of U9 is connected to pin 3 of RN2, and pin 14 of U9 is connected to pin 98 of the connector.
     7. Load the revision 1 FPGA program. The demo makes no stack cycles, so pin 98 stays low and the STACK lamp stays dark. To see the lamp work, set the generic `STACK_DEMO` in `s100_application.vhdl` to `true` (see "The stack status line" in the testing chapter).
2. **SSW DSB* and the EXAMINE / DEPOSIT jam.** This board turns the DI transceiver off and the cable receiver on only while SSW DSB* is low. On the CP-A revision 4, SSW DSB* is the NAND of sINP, pDBIN, and "A8 to A15 all high", so it is low only in input cycles from port FF hex. The panel's cable drivers are enabled either by that signal or by an internal EXAMINE / DEPOSIT signal, and the schematic does not show the internal one on the bus. If that is right, the bytes the panel jams onto the cable during EXAMINE and DEPOSIT do not reach the FPGA, and the DI transceiver is not switched off while they are there. This has not been checked on hardware. The demo never reads port FF, so it does not exercise the sense-switch case either. Check with a logic analyser on pin 53, pDBIN, and the cable during EXAMINE and DEPOSIT before relying on the front panel for anything but the lamps.

## Where the files are

| Path                                         | Contents                                                                                  |
|----------------------------------------------|-------------------------------------------------------------------------------------------|
| `s100-bus-master/`                           | KiCad schematic of this card.                                                             |
| `cpa-cable-adapter/`                         | Small board that plugs the CP-A data cable onto J5.                                      |
| `s100-bus-master-fpga/main.vhdl`             | Pins and level-shifter control.                                                           |
| `s100-bus-master-fpga/s100_master.vhdl`      | Bus cycles, clocks, wait, hold, POC*.                                                     |
| `s100-bus-master-fpga/s100_application.vhdl` | The demo. This is the file a processor core replaces.                                     |
| `s100-bus-master-fpga/s100_pkg.vhdl`         | The names of the bus signals shared by those files.                                       |
| `s100-bus-master-fpga/tb_s100_*.vhdl`        | Simulation testbenches: status word and status lines, and the demo. `simulate.sh` runs them with GHDL. |
| `s100-bus-master-fpga/te0725_s100.xdc`       | The FPGA pin assignment for the Trenz module.                                             |
| `S100MotherboardV5/`                         | KiCad design of the V5 backplane: slots, terminator, power supply.                        |
| `imsai_cp-a/`                                | Transcription of the CP-A revision 4 front-panel schematic.                               |
| `simulator/`                                 | A software IMSAI that runs on a PC. It is not this board and it does not test the wiring. |
