# CP-A support brace

This directory holds the printable parts for the support behind the IMSAI CP-A front panel. CP-A is the IMSAI 8080 front panel. STL is a triangle-mesh print file. All dimensions are in millimetres.

The motherboard is screwed to two rails under the board, on spacers. A printed plate behind the CP-A takes the eight panel screws. Two brackets rise from the rails and bolt to the rear face of that plate. Nothing of the support stands in front of the plate.

## Print these files

| File | Quantity | Size |
| --- | --- | --- |
| `front-panel-support-panel-left.stl` | 1 | 215.900 × 137.288 × 5.000 |
| `front-panel-support-panel-right.stl` | 1 | 215.900 × 137.288 × 5.000 |
| `front-panel-support-rail-low.stl` | 1 | 190.246 × 18.000 × 6.000 |
| `front-panel-support-rail-high.stl` | 1 | 190.246 × 18.000 × 6.000 |
| `front-panel-support-bracket-left.stl` | 1 | 20.000 × 43.500 × 136.188 |
| `front-panel-support-bracket-right.stl` | 1 | 20.000 × 151.816 × 136.188 |
| `front-panel-support-splice.stl` | 2 | 40.000 × 16.000 × 4.000 |
| `front-panel-support-spacer.stl` | 10 | outside diameter 7.000, height 5.000, hole 3.400 |

The two plate halves together are 431.800 × 137.288 × 5.000. The rails are not interchangeable. The brackets are not interchangeable. Looking at the front of the machine, the left bracket belongs on the high-Y rail and the right bracket belongs on the low-Y rail. KiCad is the board design tool. Machine left is the high KiCad Y side.

## Essential dimensions

These are the values this design is based on.

| Item | Value |
| --- | --- |
| Motherboard outline | 190.246 × 229.743 |
| Motherboard thickness | 1.600 |
| Motherboard mounting-hole drill | 3.5052 |
| Spacer height | 5.000 |
| Spacer outside diameter | 7.000 |
| Spacer hole | 3.400 |
| Panel plane, inward from the motherboard front edge | 17.000 |
| Plate thickness | 5.000 |
| Plate rear face, behind the motherboard front edge | 22.000 |
| Lower panel screws, above the board top | 65.000 |
| Upper panel screws, above the lower screws | 54.388 |
| Panel-screw hole diameter | 5.500 |
| Nut pocket depth | 4.000 |
| Plate remaining in front of each nut pocket | 1.000 |
| Nut pocket, across flats | 8.400 |
| Rail hole diameter | 4.000 |
| Bracket and splice hole diameter | 3.400 |
| Bracket depth behind the plate | 20.000 |
| Board slot in the plate | 231.743 wide, 8.100 high |
| Left overhang, looking at the front | 12.000 |
| Right overhang, looking at the front | 190.057 |

The eight panel-hole positions come from the CP-A reproduction drawing. From the left edge of the full plate they are at 7.144, 156.369, 305.594, and 423.862. From the plate bottom they are at 72.700 and 127.088. The plate holes are 5.500 so a 6-32 screw, diameter 3.505, has play if the holes are not exactly in position. 6-32 is a number 6 screw with 32 threads per inch.

The documented panel screws are 31.750 long, which is 6-32 by 1¼ inch. The printed plate adds 5.000, and the paper thickness and the CP-A board thickness are not known. Check the screw length on the real stack. A 6-32 hex nut about 2.800 high fits the 4.000 pocket. A cap nut does not.

The rails use all ten IMSAI mounting holes, so ten spacers are needed. Each bracket foot has an 8.000 clearance at the second mounting hole, so the 7.000 spacer can stand there.

## Screws and nuts

M3 is a metric screw with a 3 mm thread. UNC is Unified National Coarse, the coarse inch thread used by 6-32.

| Joint | Size | Quantity |
| --- | --- | --- |
| Panel to plate | 6-32 UNC, documented length 31.750 | 8 screws and 8 hex nuts |
| Board to rail, through the spacer | M3 | 10 screws and 10 nuts |
| Bracket to rail | M3 | 4 screws and 4 nuts |
| Plate to bracket | M3 | 3 screws and 3 nuts |
| Plate halves, through the splices | M3 | 4 screws and 4 nuts |

The board, spacer, and rail stack is 1.600 + 5.000 + 6.000 = 12.600, so an M3 screw 16.000 long clears that stack and the nut. The same 16.000 length also clears the bracket foot and rail (10.000), the plate and bracket arm (11.000), and the plate and splice (9.000). An M3 screw 12.000 long is shorter than the 12.600 board stack.

The amazon.de pages below were opened and the listed size was checked. Stock and price can change.

- 6-32 UNC screws, 1¼ inch (31.750), 100 pieces: [https://www.amazon.de/dp/B0BSVBR3J7](https://www.amazon.de/dp/B0BSVBR3J7). The page title says pan head. The same page also says flat round head and flat head screws. The documented panel screw is a button head. Check the head style on the listing before ordering.
- 6-32 UNC screws, 1½ inch (38.100), 100 pieces, if the 31.750 screw is too short on the real stack: [https://www.amazon.de/dp/B0BSV9ST37](https://www.amazon.de/dp/B0BSV9ST37). This page lists a button head.
- 6-32 UNC hex nuts, 10 pieces, 8.000 across flats, 2.800 high: [https://www.amazon.de/dp/B0C2HTBRV8](https://www.amazon.de/dp/B0C2HTBRV8). Eight nuts are needed. The 8.000 width fits the 8.400 pocket.
- M3 × 16 socket-head screws, 100 pieces: [https://www.amazon.de/dp/B01IMHIE96](https://www.amazon.de/dp/B01IMHIE96). Twenty-one screws are needed.
- M3 hex nuts, 50 pieces, 5.500 across flats, 2.150 high: [https://www.amazon.de/dp/B07JN4RT16](https://www.amazon.de/dp/B07JN4RT16). Twenty-one nuts are needed.

## Assembly

1. Put the ten spacers under the IMSAI mounting holes.
2. Screw the two rails under the board, through the spacers and the mounting holes.
3. Screw the left bracket to the high-Y rail and the right bracket to the low-Y rail, behind the plate.
4. Join the plate halves with the two splice plates.
5. Bolt the plate to the bracket arms. The left plate has one bracket bolt. The right plate has two.
6. Pass the eight panel screws through the front panel and into the nuts in the pockets on the back of the plate.
