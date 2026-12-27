#!/usr/bin/env python3
"""
gen_board.py - KiCad XML netlist & XDC verifier and structural VHDL generator
for Stage b (structural netlist) and Stage c (datasheet timing placeholders).

What this script checks (failing loudly on any mismatch):
  1. Exports fresh KiCad XML netlists (read-only on schematics) via kicad-cli
     ($KICAD_CLI, else `kicad-cli` on PATH, else the macOS app bundle), or reuses
     existing sim/board_gen/*_netlist.xml files with --no-export.
  2. Parses te0725_s100.xdc (master) and te0725_s100_client_rev2.xdc (client),
     verifying that the Trenz TE0725 FPGA ball <-> (J3/J4 header pin) table is
     100% consistent across both XDC files and free of duplicates.
  3. Parses VHDL top-level entities (main.vhdl and s100_client_main.vhdl) and
     checks exact 1-to-1 port/width correspondence against the XDC constraints.
  4. Cross-checks schematic J3/J4 nets vs XDC ports, schematic J3/J4 power pins
     (+3.3V / 0V), level-shifter DIR straps (74ACT245 must be +5V, 74LVC245*
     must be 0V), VHDL port directions vs permanent drivers, and P1 S-100 edge
     connector pinout (pins 1..100).
  5. Emits structural VHDL board wrappers directly from the KiCad netlist graph:
       - sim/board_gen/master_board_struct.vhdl
       - sim/board_gen/client_board_struct.vhdl
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple

sys.path.insert(0, str(Path(__file__).resolve().parent))
from netlist_rules import (  # noqa: E402
    check_adapter, check_client, check_master, check_xdc_pullups,
)

KICAD_CLI_MACOS = Path("/Applications/KiCad/KiCad.app/Contents/MacOS/kicad-cli")
REPO_ROOT = Path(__file__).resolve().parents[2]
GEN_DIR = Path(__file__).resolve().parent

MASTER_SCH = REPO_ROOT / "s100-bus-master" / "s100-template.kicad_sch"
CLIENT_SCH = REPO_ROOT / "s100-bus-client" / "s100-bus-client.kicad_sch"
MASTER_XDC = REPO_ROOT / "s100-bus-master-fpga" / "te0725_s100.xdc"
CLIENT_XDC = REPO_ROOT / "s100-bus-client-fpga" / "te0725_s100_client_rev2.xdc"
MASTER_VHD = REPO_ROOT / "s100-bus-master-fpga" / "main.vhdl"
CLIENT_VHD = REPO_ROOT / "s100-bus-client-fpga" / "s100_client_main.vhdl"

MASTER_XML = GEN_DIR / "master_netlist.xml"
CLIENT_XML = GEN_DIR / "client_netlist.xml"
ADAPTER_SCH = REPO_ROOT / "s100-j5-serial-adapter" / "s100-j5-serial-adapter.kicad_sch"
ADAPTER_XML = GEN_DIR / "adapter_netlist.xml"

# Bus wires and FPGA ports that carry strobes; the TIMING stage treats their
# delay path separately from address/data (see s100_timing_pkg corners).
STROBE_BUS_PORTS = {"psync", "pstval_n", "pdbin", "pwr_n", "mwrt"}
STROBE_FPGA_PORTS = {"f_" + p for p in STROBE_BUS_PORTS}

# Canonical Trenz TE0725 header power pins on J3 and J4
HEADER_POWER_PINS = {
    1: "0V",
    2: "0V",
    5: "+3.3V",
    6: "+3.3V",
    45: "+3.3V",
    46: "+3.3V",
    49: "0V",
    50: "0V",
}

# Canonical S-100 (IEEE-696 / IMSAI) P1 pinout -> (vhdl_port, accepted_sch_nets)
S100_PIN_TABLE: Dict[int, Tuple[Optional[str], Tuple[str, ...]]] = {
    1: (None, ("+8V",)),
    2: (None, ("+16V",)),
    3: ("xrdy", ("XRDY",)),
    4: ("vi_n(0)", ("VI0*",)),
    5: ("vi_n(1)", ("VI1*",)),
    6: ("vi_n(2)", ("VI2*",)),
    7: ("vi_n(3)", ("VI3*",)),
    8: ("vi_n(4)", ("VI4*",)),
    9: ("vi_n(5)", ("VI5*",)),
    10: ("vi_n(6)", ("VI6*",)),
    11: ("vi_n(7)", ("VI7*",)),
    12: ("nmi_n", ("NMI*",)),
    13: ("pwrfail_n", ("PWRFAIL*",)),
    14: ("tma_n(3)", ("TMA3*",)),
    15: ("a(18)", ("A18",)),
    16: ("a(16)", ("A16",)),
    17: ("a(17)", ("A17",)),
    18: ("sdsb_n", ("SDSB*",)),
    19: ("cdsb_n", ("CDSB*",)),
    20: (None, ("UNPROT", "0V")),
    21: (None, ("SS", "NDEF1")),
    22: ("adsb_n", ("ADSB*",)),
    23: ("dodsb_n", ("DODSB*",)),
    24: ("phi", ("PHI",)),
    25: ("pstval_n", ("pSTVAL*",)),
    26: ("phlda", ("pHLDA",)),
    27: ("pwait", ("PWAIT",)),
    28: ("pinte", ("PINTE",)),
    29: ("a(5)", ("A5",)),
    30: ("a(4)", ("A4",)),
    31: ("a(3)", ("A3",)),
    32: ("a(15)", ("A15",)),
    33: ("a(12)", ("A12",)),
    34: ("a(9)", ("A9",)),
    35: ("do_bus(1)", ("DO1",)),
    36: ("do_bus(0)", ("DO0",)),
    37: ("a(10)", ("A10",)),
    38: ("do_bus(4)", ("DO4",)),
    39: ("do_bus(5)", ("DO5",)),
    40: ("do_bus(6)", ("DO6",)),
    41: ("di_bus(2)", ("DI2",)),
    42: ("di_bus(3)", ("DI3",)),
    43: ("di_bus(7)", ("DI7",)),
    44: ("sm1", ("sM1",)),
    45: ("sout", ("sOUT",)),
    46: ("sinp", ("sINP",)),
    47: ("smemr", ("sMEMR",)),
    48: ("shlta", ("sHLTA",)),
    49: ("clock", ("CLOCK",)),
    50: (None, ("0V",)),
    51: (None, ("+8V",)),
    52: (None, ("-16V",)),
    53: ("ssw_dsb_n", ("SSW_DSB*",)),
    54: ("slave_clr_n", ("SLAVE_CLR*",)),
    55: ("tma_n(0)", ("TMA0*",)),
    56: ("tma_n(1)", ("TMA1*",)),
    57: ("tma_n(2)", ("TMA2*",)),
    58: (None, ("sXTRQ*",)),
    59: ("a(19)", ("A19",)),
    60: (None, ("SIXTN*",)),
    61: ("a(20)", ("A20",)),
    62: ("a(21)", ("A21",)),
    63: ("a(22)", ("A22",)),
    64: ("a(23)", ("A23",)),
    65: (None, ("NDEF2",)),
    66: (None, ("NDEF3",)),
    67: ("phantom_n", ("PHANTOM*",)),
    68: ("mwrt", ("MWRT",)),
    69: (None, ("PS",)),
    70: (None, ("PROT",)),
    71: (None, ("RUN",)),
    72: ("rdy", ("RDY",)),
    73: ("int_n", ("INT*",)),
    74: ("hold_n", ("HOLD*",)),
    75: ("reset_n", ("RESET*",)),
    76: ("psync", ("pSYNC",)),
    77: ("pwr_n", ("pWR*",)),
    78: ("pdbin", ("pDBIN",)),
    79: ("a(0)", ("A0",)),
    80: ("a(1)", ("A1",)),
    81: ("a(2)", ("A2",)),
    82: ("a(6)", ("A6",)),
    83: ("a(7)", ("A7",)),
    84: ("a(8)", ("A8",)),
    85: ("a(13)", ("A13",)),
    86: ("a(14)", ("A14",)),
    87: ("a(11)", ("A11",)),
    88: ("do_bus(2)", ("DO2",)),
    89: ("do_bus(3)", ("DO3",)),
    90: ("do_bus(7)", ("DO7",)),
    91: ("di_bus(4)", ("DI4",)),
    92: ("di_bus(5)", ("DI5",)),
    93: ("di_bus(6)", ("DI6",)),
    94: ("di_bus(1)", ("DI1",)),
    95: ("di_bus(0)", ("DI0",)),
    96: ("sinta", ("sINTA",)),
    97: ("swo_n", ("sWO*",)),
    98: ("sstack", ("sSTACK",)),
    99: ("poc_n", ("POC*",)),
    100: (None, ("0V",)),
}


@dataclass
class XdcPin:
    ball: str
    port_raw: str
    base: str
    index: Optional[int]
    header: Optional[str]
    hpin: Optional[int]
    comment_net: Optional[str]


@dataclass
class VhdlPort:
    name: str
    direction: str
    is_vec: bool
    high: int
    low: int

    def bits(self) -> List[str]:
        if not self.is_vec:
            return [self.name]
        return [f"{self.name}[{i}]" for i in range(self.low, self.high + 1)]


class Netlist:
    def __init__(self, xml_path: Path):
        self.tree = ET.parse(xml_path)
        self.root = self.tree.getroot()
        self.comps: Dict[str, str] = {}
        self.nets: Dict[str, List[Tuple[str, int, str]]] = {}
        self.comp_pins: Dict[str, Dict[int, str]] = {}

        for comp in self.root.find("components").findall("comp"):
            ref = comp.attrib["ref"]
            val = comp.findtext("value") or ""
            self.comps[ref] = val
            self.comp_pins[ref] = {}

        for net in self.root.find("nets").findall("net"):
            nname = net.attrib["name"]
            nodes = []
            for nd in net.findall("node"):
                ref = nd.attrib["ref"]
                pin = int(nd.attrib["pin"])
                fn = nd.attrib.get("pinfunction", "")
                nodes.append((ref, pin, fn))
                self.comp_pins.setdefault(ref, {})[pin] = nname
            self.nets[nname] = nodes


def fail(msg: str) -> None:
    print(f"STATIC CHECK ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def find_kicad_cli() -> str:
    """Resolve kicad-cli: $KICAD_CLI, then `kicad-cli` on PATH, then the macOS app bundle."""
    env = os.environ.get("KICAD_CLI")
    if env:
        resolved = shutil.which(env)
        if resolved is None:
            fail(f"KICAD_CLI is set to '{env}' but no such executable was found")
        return resolved
    on_path = shutil.which("kicad-cli")
    if on_path:
        return on_path
    if KICAD_CLI_MACOS.exists():
        return str(KICAD_CLI_MACOS)
    fail(
        "kicad-cli not found. Set KICAD_CLI=/path/to/kicad-cli, put kicad-cli on PATH, "
        "or reuse existing netlists with --no-export (see sim/README.md)."
    )
    raise AssertionError("unreachable")


def export_netlist(sch: Path, xml_out: Path) -> None:
    cmd = [
        find_kicad_cli(),
        "sch",
        "export",
        "netlist",
        "--format",
        "kicadxml",
        "-o",
        str(xml_out),
        str(sch),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        fail(f"kicad-cli netlist export failed for {sch}:\n{res.stderr}")


def parse_xdc(path: Path) -> List[XdcPin]:
    pat = re.compile(
        r"PACKAGE_PIN\s+(\S+).*?\[get_ports\s+(?:\{([^\}]+)\}|([^\s\]]+))\]"
        r"(?:\s*;#\s*(.*))?"
    )
    pins: List[XdcPin] = []
    seen_balls: Set[str] = set()
    seen_ports: Set[str] = set()

    for lineno, line in enumerate(path.read_text().splitlines(), 1):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        m = pat.search(line)
        if not m:
            if "PACKAGE_PIN" in stripped:
                fail(f"{path}:{lineno}: unparseable PACKAGE_PIN line: {stripped}")
            continue
        ball = m.group(1)
        port_raw = (m.group(2) or m.group(3)).strip()
        comment = (m.group(4) or "").strip()

        if ball in seen_balls:
            fail(f"{path}:{lineno}: duplicate PACKAGE_PIN {ball}")
        if port_raw in seen_ports:
            fail(f"{path}:{lineno}: duplicate XDC port {port_raw}")
        seen_balls.add(ball)
        seen_ports.add(port_raw)

        vm = re.match(r"^([a-zA-Z0-9_]+)\[(\d+)\]$", port_raw)
        if vm:
            base, idx = vm.group(1), int(vm.group(2))
        else:
            base, idx = port_raw, None

        header, hpin, cnet = None, None, None
        jm = re.search(r"(J[34])-(\d+)", comment)
        if jm:
            header, hpin = jm.group(1), int(jm.group(2))
        nm = re.match(r"^(\S+)\s*=\s*J[34]-\d+", comment)
        if nm:
            cnet = nm.group(1)

        pins.append(XdcPin(ball, port_raw, base, idx, header, hpin, cnet))

    return pins


def parse_vhdl_entity(path: Path, entity_name: str) -> Dict[str, VhdlPort]:
    raw = path.read_text()
    # Strip VHDL comments
    no_comments = "\n".join(line.split("--")[0] for line in raw.splitlines())
    m = re.search(
        rf"\bentity\s+{re.escape(entity_name)}\s+is\b.*?\bport\s*\((.*?)\);\s*end\s+(?:entity\s+)?{re.escape(entity_name)}\s*;",
        no_comments,
        re.IGNORECASE | re.DOTALL,
    )
    if not m:
        fail(f"Could not find entity {entity_name} port block in {path}")
    port_block = m.group(1)
    ports: Dict[str, VhdlPort] = {}

    for decl in port_block.split(";"):
        decl = decl.strip()
        if not decl:
            continue
        pm = re.match(
            r"^(.+?)\s*:\s*(in|out|inout)\s+(std_logic_vector\s*\(\s*(\d+)\s+downto\s+(\d+)\s*\)|std_logic)\s*$",
            decl,
            re.IGNORECASE | re.DOTALL,
        )
        if not pm:
            fail(f"{path}: unparseable port declaration: {decl!r}")
        names_str, direction, typ, hi_s, lo_s = pm.groups()
        direction = direction.lower()
        is_vec = typ.lower().startswith("std_logic_vector")
        hi = int(hi_s) if hi_s else 0
        lo = int(lo_s) if lo_s else 0
        for name in names_str.split(","):
            pname = name.strip().lower()
            if pname in ports:
                fail(f"{path}: duplicate port {pname}")
            ports[pname] = VhdlPort(pname, direction, is_vec, hi, lo)
    return ports


def sanitize_net(name: str) -> str:
    s = name
    if s.startswith("/Level Shifter/"):
        s = "ls_" + s[len("/Level Shifter/") :]
    s = s.replace("*", "_n").replace("+", "pos_").replace("-", "neg_")
    s = re.sub(r"[^A-Za-z0-9_]", "_", s)
    s = re.sub(r"_+", "_", s).strip("_").lower()
    if s and s[0].isdigit():
        s = "n_" + s
    return "net_" + s


def verify_board(
    board_name: str,
    nl: Netlist,
    xdc_pins: List[XdcPin],
    vhdl_ports: Dict[str, VhdlPort],
    ball_to_hdr: Dict[str, Tuple[str, int]],
) -> Tuple[Dict[str, str], Dict[int, str], Dict[str, str]]:
    """
    Runs strict static checks and returns:
      - net_to_vhdl_expr: schematic net name -> VHDL expression (e.g. 'fpga_f_a(0)')
      - p1_pin_to_bus_port: P1 pin -> S-100 entity port (e.g. 'a(0)')
      - fpga_net_map: port_bit ('f_a[0]') -> schematic net ('F_A0')
    """
    # 1. XDC vs VHDL entity port parity check
    xdc_port_bits = {p.port_raw.lower(): p for p in xdc_pins}
    vhdl_port_bits: Dict[str, VhdlPort] = {}
    for vp in vhdl_ports.values():
        for b in vp.bits():
            vhdl_port_bits[b] = vp

    missing_in_xdc = sorted(set(vhdl_port_bits) - set(xdc_port_bits))
    missing_in_vhd = sorted(set(xdc_port_bits) - set(vhdl_port_bits))
    if missing_in_xdc:
        fail(f"[{board_name}] VHDL ports missing from XDC: {missing_in_xdc}")
    if missing_in_vhd:
        fail(f"[{board_name}] XDC ports missing from VHDL entity: {missing_in_vhd}")

    # 2. XDC ball <-> header pin mapping vs schematic J3/J4 nets
    hdr_to_xdc: Dict[Tuple[str, int], XdcPin] = {}
    fpga_net_map: Dict[str, str] = {}
    net_to_vhdl_expr: Dict[str, str] = {}

    for p in xdc_pins:
        if p.port_raw in ("clk_100mhz", "led"):
            continue
        if p.ball not in ball_to_hdr:
            fail(f"[{board_name}] XDC ball {p.ball} ({p.port_raw}) has no J3/J4 mapping")
        hdr, hpin = ball_to_hdr[p.ball]
        if p.header and (p.header, p.hpin) != (hdr, hpin):
            fail(
                f"[{board_name}] XDC comment {(p.header, p.hpin)} != canonical {(hdr, hpin)} for ball {p.ball}"
            )
        if hpin in HEADER_POWER_PINS:
            fail(f"[{board_name}] XDC assigns signal {p.port_raw} to power/GND pin {hdr}-{hpin}")
        hdr_to_xdc[(hdr, hpin)] = p

        sch_net = nl.comp_pins.get(hdr, {}).get(hpin)
        if not sch_net or sch_net.startswith("unconnected-"):
            fail(
                f"[{board_name}] XDC port {p.port_raw} ({hdr}-{hpin}, ball {p.ball}) is unconnected in schematic!"
            )
        if p.comment_net and p.comment_net != sch_net:
            fail(
                f"[{board_name}] XDC comment net '{p.comment_net}' != schematic net '{sch_net}' at {hdr}-{hpin}"
            )

        fpga_net_map[p.port_raw.lower()] = sch_net
        if p.index is not None:
            net_to_vhdl_expr[sch_net] = f"fpga_{p.base.lower()}({p.index})"
        else:
            net_to_vhdl_expr[sch_net] = f"fpga_{p.base.lower()}"

    # 3. Verify J3/J4 power pins and ensure no unexpected connected J3/J4 signal is missing from XDC
    for hdr in ("J3", "J4"):
        for hpin, net in nl.comp_pins.get(hdr, {}).items():
            if hpin in HEADER_POWER_PINS:
                exp_rail = HEADER_POWER_PINS[hpin]
                if net != exp_rail:
                    fail(f"[{board_name}] {hdr}-{hpin} expected {exp_rail}, got '{net}'")
            else:
                if not net.startswith("unconnected-") and (hdr, hpin) not in hdr_to_xdc:
                    fail(
                        f"[{board_name}] Schematic {hdr}-{hpin} carries net '{net}' with NO XDC constraint!"
                    )

    # 4. Verify level-shifter DIR pins and power rails (critical 5V safety check!)
    for ref, val in sorted(nl.comps.items()):
        pins = nl.comp_pins[ref]
        if val == "74ACT245":
            if pins.get(1) != "+5V":
                fail(f"[{board_name}] {ref} (74ACT245) DIR pin 1 must be +5V, got '{pins.get(1)}'")
            if pins.get(20) != "+5V" or pins.get(10) != "0V":
                fail(f"[{board_name}] {ref} (74ACT245) invalid power pins 20={pins.get(20)} 10={pins.get(10)}")
        elif val in ("74LVC245", "74LVC245A"):
            if pins.get(1) != "0V":
                fail(f"[{board_name}] {ref} ({val}) DIR pin 1 must be 0V, got '{pins.get(1)}'")
            if pins.get(20) != "+3.3V" or pins.get(10) != "0V":
                fail(f"[{board_name}] {ref} ({val}) invalid power pins 20={pins.get(20)} 10={pins.get(10)}")
        elif val == "TN0702N3-G":
            pin1, pin2, pin3 = pins.get(1, ""), pins.get(2, ""), pins.get(3, "")
            if pin2 == "+3.3V":
                if not pin1 or not pin3:
                    fail(f"[{board_name}] {ref} (TN0702N3-G pass-FET) missing S/D connection")
            elif pin1 == "0V":
                if not pin2 or not pin3:
                    fail(f"[{board_name}] {ref} (TN0702N3-G low-side) missing G/D connection")
            else:
                fail(
                    f"[{board_name}] {ref} (TN0702N3-G) unexpected topology S={pin1} G={pin2} D={pin3}"
                )

    # 5. Verify VHDL port directions against schematic drivers (cannot drive 'out'/'inout' into always-on RX!)
    fpga_net_to_port: Dict[str, VhdlPort] = {}
    for p in xdc_pins:
        if p.port_raw.lower() in vhdl_port_bits:
            if p.port_raw in ("clk_100mhz", "led"):
                continue
            fpga_net_to_port[fpga_net_map[p.port_raw.lower()]] = vhdl_port_bits[p.port_raw.lower()]

    for ref, val in sorted(nl.comps.items()):
        pins = nl.comp_pins[ref]
        if val in ("74LVC245", "74LVC245A"):
            oe_net = pins.get(19, "")
            for a_pin in range(2, 10):
                anet = pins.get(a_pin, "")
                if anet in fpga_net_to_port:
                    vp = fpga_net_to_port[anet]
                    if oe_net == "0V" and vp.direction != "in":
                        fail(
                            f"[{board_name}] Always-enabled RX {ref} pin {a_pin} drives '{anet}', "
                            f"but VHDL port {vp.name} has direction '{vp.direction}' (must be 'in'!)"
                        )
                    if vp.direction == "out":
                        fail(
                            f"[{board_name}] RX {ref} pin {a_pin} drives '{anet}', "
                            f"but VHDL port {vp.name} has direction 'out'!"
                        )
        elif val == "74ACT245":
            for a_pin in range(2, 10):
                anet = pins.get(a_pin, "")
                if anet in fpga_net_to_port:
                    vp = fpga_net_to_port[anet]
                    if vp.direction == "in":
                        fail(
                            f"[{board_name}] TX {ref} pin {a_pin} expects FPGA output on '{anet}', "
                            f"but VHDL port {vp.name} has direction 'in'!"
                        )

    # 6. Verify P1 S-100 edge connector pinout (pins 1..100)
    p1_pins = nl.comp_pins.get("P1", {})
    p1_pin_to_bus_port: Dict[int, str] = {}
    for pin in range(1, 101):
        net = p1_pins.get(pin, "")
        if not net or net.startswith("unconnected-"):
            continue
        if pin not in S100_PIN_TABLE:
            fail(f"[{board_name}] Unknown P1 pin {pin}")
        bus_port, accepted = S100_PIN_TABLE[pin]
        if net not in accepted:
            fail(
                f"[{board_name}] P1.{pin} net '{net}' does not match canonical S-100 signal {accepted}"
            )
        if bus_port is not None:
            p1_pin_to_bus_port[pin] = bus_port

    print(
        f"[OK] {board_name}: {len(xdc_pins)} XDC pins, {len(vhdl_ports)} VHDL entities ports, "
        f"{len(p1_pin_to_bus_port)} wired S-100 bus pins verified against schematic."
    )
    return net_to_vhdl_expr, p1_pin_to_bus_port, fpga_net_map


# Personality generics of s100_client_main that the client board wrappers forward
# (name, VHDL type, default). The defaults reproduce the RAM 4A-4 only board.
CLIENT_PERSONALITY_GENERICS = [
    ("ENABLE_RAM", "boolean", "true"),
    ("ENABLE_SIO2", "boolean", "false"),
    ("ENABLE_BOOTROM", "boolean", "false"),
    ("SIO_BASE_PORT", "std_logic_vector(7 downto 0)", 'x"02"'),
    ("SIO_BAUD_DIV", "positive", "651"),
    ("SIO_FIFO_DEPTH", "positive", "16"),
    ("SIO_CTS_ENABLE", "boolean", "false"),
    ("SIO_INT_LINE", "natural range 0 to 7", "0"),
    ("SIO_INT_ON_RX", "boolean", "false"),
    ("SIO_INT_ON_TX", "boolean", "false"),
    ("SIO_LED_STRETCH", "positive", "5_000_000"),
    ("ADP_FORCE_ENABLE", "boolean", "false"),
    ("BOOTROM_DRIVE_PHANTOM", "boolean", "true"),
]


def emit_board_vhdl(
    out_path: Path,
    board_kind: str,
    entity_name: str,
    fpga_entity: str,
    nl: Netlist,
    vhdl_ports: Dict[str, VhdlPort],
    net_to_vhdl_expr: Dict[str, str],
    p1_pin_to_bus_port: Dict[int, str],
) -> None:
    lines: List[str] = []
    w = lines.append

    w("--" + "-" * 77)
    w(f"-- {out_path.name} - AUTO-GENERATED from KiCad schematic netlist by gen_board.py")
    w("-- DO NOT EDIT BY HAND. Re-run sim/board_gen/gen_board.py instead.")
    w("--")
    w("-- Stage b: TIMING_EN = false (0 ns functional netlist structural model).")
    w("-- Stage c: TIMING_EN = true  (datasheet delay placeholders, NOT verified")
    w("--          against physical hardware measurements).")
    w("--" + "-" * 77)
    w("library ieee;")
    w("use ieee.std_logic_1164.all;")
    w("use work.s100_timing_pkg.all;")
    w("use work.fpga_pad_delays_pkg.all;")
    w("use work.s100_own_pkg.all;")
    if board_kind == "client":
        w("use work.j5_pkg.all;")
    w("")

    # Build map from schematic net -> S-100 port expression (or external J5 net)
    p1_net_to_port: Dict[str, str] = {}
    p1_pins = nl.comp_pins.get("P1", {})
    for pin, bport in sorted(p1_pin_to_bus_port.items()):
        net = p1_pins[pin]
        if net in p1_net_to_port and p1_net_to_port[net] != bport:
            fail(f"[{board_kind}] Conflicting P1 port mapping on net {net}: {p1_net_to_port[net]} vs {bport}")
        p1_net_to_port[net] = bport

    # External cable / LED ports
    j5_cd_nets: Dict[str, str] = {}
    if board_kind == "master":
        for i in range(8):
            j5_cd_nets[f"/Level Shifter/CD{i}"] = f"cpa_cd({i})"
    led_q_nets: Dict[str, str] = {}
    if board_kind == "client":
        for i in range(8):
            led_q_nets[f"LED_Q{i}"] = f"ui_leds({i})"

    # Entity declaration (matching *_board_behav interfaces cleanly)
    w(f"entity {entity_name} is")
    w("  generic (")
    if board_kind == "master":
        w("    POC_CLKS   : positive := 200;")
        w("    JP1_CLOSED : boolean  := false;")
    else:
        w("    DMA_CTRL_EN    : boolean := true;")
        w("    ENABLE_PORT_FE : boolean := true;")
        w("    ENABLE_WP_INT  : boolean := true;")
        for gname, gtype, gdef in CLIENT_PERSONALITY_GENERICS:
            w(f"    {gname} : {gtype} := {gdef};")
    w("    TIMING_EN  : boolean  := false;")
    w("    CORNER     : corner_t := C_TYP;")
    if board_kind == "client":
        w("    FPGA_UNCONFIGURED : boolean := false;")
        w("    J5_FPGA_FIGHT : boolean := false;")
        w("    J5_FPGA_PORT_FIGHT : boolean := false")
    else:
        w("    FPGA_UNCONFIGURED : boolean := false")
    w("  );")
    w("  port (")
    w("    clk_100mhz  : in    std_logic;")
    w("    led         : out   std_logic;")
    if board_kind == "client":
        w("    ui_leds     : out   std_logic_vector(7 downto 0);")

    if board_kind == "master":
        bus_ports = [
            "a           : inout std_logic_vector(23 downto 0)",
            "do_bus      : inout std_logic_vector(7 downto 0)",
            "di_bus      : inout std_logic_vector(7 downto 0)",
            "psync       : inout std_logic",
            "pstval_n    : inout std_logic",
            "pdbin       : inout std_logic",
            "pwr_n       : inout std_logic",
            "mwrt        : inout std_logic",
            "sm1         : inout std_logic",
            "sout        : inout std_logic",
            "sinp        : inout std_logic",
            "smemr       : inout std_logic",
            "shlta       : inout std_logic",
            "sinta       : inout std_logic",
            "swo_n       : inout std_logic",
            "sstack      : inout std_logic",
            "phi         : inout std_logic",
            "clock       : inout std_logic",
            "phlda       : inout std_logic",
            "pwait       : inout std_logic",
            "pinte       : inout std_logic",
            "rdy         : inout std_logic",
            "xrdy        : inout std_logic",
            "int_n       : inout std_logic",
            "nmi_n       : inout std_logic",
            "hold_n      : inout std_logic",
            "pwrfail_n   : inout std_logic",
            "vi_n        : inout std_logic_vector(7 downto 0)",
            "tma_n       : inout std_logic_vector(3 downto 0)",
            "adsb_n      : inout std_logic",
            "sdsb_n      : inout std_logic",
            "dodsb_n     : inout std_logic",
            "cdsb_n      : inout std_logic",
            "reset_n     : inout std_logic",
            "slave_clr_n : inout std_logic",
            "poc_n       : inout std_logic",
            "phantom_n   : inout std_logic",
            "ssw_dsb_n   : inout std_logic",
            "cpa_cd      : inout std_logic_vector(7 downto 0)",
        ]
    else:
        bus_ports = [
            "a           : inout std_logic_vector(15 downto 0)",
            "do_bus      : inout std_logic_vector(7 downto 0)",
            "di_bus      : inout std_logic_vector(7 downto 0)",
            "psync       : inout std_logic",
            "pdbin       : inout std_logic",
            "pwr_n       : inout std_logic",
            "mwrt        : inout std_logic",
            "sm1         : inout std_logic",
            "sout        : inout std_logic",
            "sinp        : inout std_logic",
            "smemr       : inout std_logic",
            "shlta       : inout std_logic",
            "sinta       : inout std_logic",
            "swo_n       : inout std_logic",
            "sstack      : inout std_logic",
            "phi         : inout std_logic",
            "clock       : inout std_logic",
            "phlda       : inout std_logic",
            "pinte       : inout std_logic",
            "rdy         : inout std_logic",
            "xrdy        : inout std_logic",
            "int_n       : inout std_logic",
            "hold_n      : inout std_logic",
            "vi_n        : inout std_logic_vector(7 downto 0)",
            "adsb_n      : inout std_logic",
            "sdsb_n      : inout std_logic",
            "dodsb_n     : inout std_logic",
            "cdsb_n      : inout std_logic",
            "reset_n     : inout std_logic",
            "slave_clr_n : inout std_logic",
            "poc_n       : inout std_logic",
            "phantom_n   : inout std_logic",
            "exp         : inout j5_logic_vector(15 downto 0)"
            if board_kind == "client"
            else "exp         : inout std_logic_vector(15 downto 0)",
        ]

    for i, bp in enumerate(bus_ports):
        w(f"    {bp};")
    w("    bus_drv     : out   push_drv_t := PUSH_DRV_NONE")
    w("  );")
    w(f"end entity {entity_name};")
    w("")
    w(f"architecture struct of {entity_name} is")
    w("  function sel_time(en : boolean; dly : time) return time is")
    w("  begin")
    w("    if en then return dly; else return 0 ns; end if;")
    w("  end function;")
    w("")
    pad_pfx = "MASTER" if board_kind == "master" else "CLIENT"
    w("  -- Stage c delays: min/typ/max values live in s100_timing_pkg and")
    w("  -- fpga_pad_delays_pkg (data sheet values, assumptions and placeholders are")
    w("  -- labelled there); CORNER selects the value. All zero unless TIMING_EN.")
    w("  constant T_ACT_PD   : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    ACT245_TPD));")
    w("  constant T_ACT_PD_S : time := sel_time(TIMING_EN, pick(CORNER, R_STROBE,  ACT245_TPD));")
    w("  constant T_ACT_EN   : time := sel_time(TIMING_EN, pick(CORNER, R_ENABLE,  ACT245_TEN));")
    w("  constant T_ACT_DIS  : time := sel_time(TIMING_EN, pick(CORNER, R_DISABLE, ACT245_TDIS));")
    w("  constant T_LVC_PD   : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    LVC245A_TPD));")
    w("  constant T_LVC_PD_S : time := sel_time(TIMING_EN, pick(CORNER, R_STROBE,  LVC245A_TPD));")
    w("  constant T_LVC_EN   : time := sel_time(TIMING_EN, pick(CORNER, R_ENABLE,  LVC245A_TEN));")
    w("  constant T_LVC_DIS  : time := sel_time(TIMING_EN, pick(CORNER, R_DISABLE, LVC245A_TDIS));")
    w("  constant T_FET_PD   : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    FET_TPD));")
    w("  constant T_HCT04_PD : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    HCT04_TPD));")
    w("  constant T_HCT32_PD : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    HCT32_TPD));")
    w("  constant T_HCT02_PD : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    HCT02_TPD));")
    w(f"  constant T_IBUF     : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    {pad_pfx}_IBUF));")
    w(f"  constant T_OBUF     : time := sel_time(TIMING_EN, pick(CORNER, R_DATA,    {pad_pfx}_OBUF));")
    w(f"  constant T_IBUF_S   : time := sel_time(TIMING_EN, pick(CORNER, R_STROBE,  {pad_pfx}_IBUF));")
    w(f"  constant T_OBUF_S   : time := sel_time(TIMING_EN, pick(CORNER, R_STROBE,  {pad_pfx}_OBUF));")
    w("")

    # Declare FPGA port signals
    w("  -- FPGA 3.3 V header signals (J3 / J4)")
    for pname, vp in sorted(vhdl_ports.items()):
        if pname in ("clk_100mhz", "led"):
            continue
        if board_kind == "client" and pname == "exp":
            # FPGA side of the J5 series resistors. The board port exp is the
            # connector side (EXPn_J5).
            w(f"  signal fpga_port : j5_logic_vector({vp.high} downto {vp.low});")
            w(f"  signal fpga_pin : j5_logic_vector({vp.high} downto {vp.low});")
            w(f"  signal fpga_{pname} : j5_logic_vector({vp.high} downto {vp.low});")
        elif vp.is_vec:
            w(f"  signal fpga_{pname} : std_logic_vector({vp.high} downto {vp.low});")
        else:
            w(f"  signal fpga_{pname} : std_logic;")
    w("  -- Disconnected FPGA pins used only while FPGA_UNCONFIGURED is true")
    w("  signal cfg_led : std_logic;")
    for pname, vp in sorted(vhdl_ports.items()):
        if pname in ("clk_100mhz", "led"):
            continue
        if vp.is_vec:
            w(f"  signal cfg_{pname} : std_logic_vector({vp.high} downto {vp.low});")
        else:
            w(f"  signal cfg_{pname} : std_logic;")
    w("")

    # FPGA-side copies of the in/out ports: the pad buffer delay sits between
    # the board net (fpga_<port>) and the FPGA pin (core_<port>). inout ports
    # cannot be split this way; their pad delay is applied inside the board
    # elements that connect to them (see pad_terms below).
    padded_ports = sorted(
        pn for pn, vp in vhdl_ports.items() if pn not in ("clk_100mhz", "led") and vp.direction in ("in", "out")
    )
    if padded_ports:
        w("  -- FPGA pin side of the in/out pad buffers")
        for pname in padded_ports:
            vp = vhdl_ports[pname]
            if vp.is_vec:
                w(f"  signal core_{pname} : std_logic_vector({vp.high} downto {vp.low});")
            else:
                w(f"  signal core_{pname} : std_logic;")
        w("")

    # Power rails
    w("  -- Power rails")
    w("  signal rail_0v  : std_logic := '0';")
    w("  signal rail_3v3 : std_logic := '1';")
    w("  signal rail_5v  : std_logic := '1';")
    w("")

    # Collect internal nets referenced by U*, Q*, R*, RN*, JP*
    used_nets: Set[str] = set()
    active_refs = [
        ref
        for ref, val in nl.comps.items()
        if val in ("74ACT245", "74LVC245", "74LVC245A", "74HCT04", "74HCT32", "74HCT02", "74HC595", "TN0702N3-G")
        or ref.startswith(("R", "RN", "JP"))
    ]
    for ref in active_refs:
        for pin, net in nl.comp_pins[ref].items():
            used_nets.add(net)

    internal_sigs: Dict[str, str] = {}
    nc_sigs: Dict[str, str] = {}

    def resolve_net(net: str) -> str:
        if net in ("0V",):
            return "rail_0v"
        if net in ("+3.3V",):
            return "rail_3v3"
        if net in ("+5V",):
            return "rail_5v"
        if net in net_to_vhdl_expr:
            return net_to_vhdl_expr[net]
        if net in p1_net_to_port:
            return p1_net_to_port[net]
        if net in j5_cd_nets:
            return j5_cd_nets[net]
        if board_kind == "client" and net.endswith("_J5") and net.startswith("EXP"):
            idx = net[3:-3]
            if idx.isdigit():
                return f"exp({idx})"
        if net in led_q_nets:
            return led_q_nets[net]
        if net.startswith("unconnected-"):
            if net not in nc_sigs:
                nc_sigs[net] = "nc_" + sanitize_net(net[len("unconnected-") :])
            return nc_sigs[net]
        if net not in internal_sigs:
            internal_sigs[net] = sanitize_net(net)
        return internal_sigs[net]

    # Pre-resolve all used nets so signal declarations are complete
    for ref in active_refs:
        if ref.startswith("R") and not ref.startswith("RN") and any(
            n.startswith("LED_") for n in nl.comp_pins[ref].values()
        ):
            continue
        for pin, net in nl.comp_pins[ref].items():
            resolve_net(net)

    if internal_sigs:
        w("  -- Internal schematic nets")
        for nname, sname in sorted(internal_sigs.items(), key=lambda x: x[1]):
            w(f"  signal {sname} : std_logic;")
        w("")
    if nc_sigs:
        w("  -- Unconnected IC pins (strict VHDL-2008 placeholder signals)")
        for nname, sname in sorted(nc_sigs.items(), key=lambda x: x[1]):
            w(f"  signal {sname} : std_logic;")
        w("")
    w("  -- Strong-drive flags from each translator (filled by the instances below)")
    for ref, val in sorted(nl.comps.items()):
        if val in ("74ACT245", "74LVC245", "74LVC245A"):
            w(f"  signal {ref.lower()}_a_drv : std_logic_vector(7 downto 0);")
            w(f"  signal {ref.lower()}_b_drv : std_logic_vector(7 downto 0);")
    w("  signal clk_fpga : std_logic;")
    w("  -- Concurrent external names. nvc 1.23.1 crashes if these sit inside process(all).")
    w("  signal sim_fd_strong : std_logic;")
    if board_kind == "client":
        w("  signal sim_as_strong : std_logic;")
        w("  signal ctl_giveback_ok : boolean := false;")
    w("")

    w("begin")
    w("  rail_0v  <= '0';")
    w("  rail_3v3 <= '1';")
    w("  rail_5v  <= '1';")
    w("  clk_fpga <= '0' when FPGA_UNCONFIGURED else clk_100mhz;")
    w("")

    def emit_fpga(prefix_mode: str, led_name: str) -> None:
        w(f"    u_fpga : entity work.{fpga_entity}")
        w("      generic map (")
        if board_kind == "master":
            w("        POC_CLKS => POC_CLKS")
        else:
            w("        ENABLE_PORT_FE => ENABLE_PORT_FE,")
            w("        ENABLE_WP_INT  => ENABLE_WP_INT,")
            for gname, _gtype, _gdef in CLIENT_PERSONALITY_GENERICS:
                w(f"        {gname} => {gname},")
            w("        DMA_CTRL_EN    => DMA_CTRL_EN")
        w("      )")
        w("      port map (")
        fpga_maps = ["clk_100mhz => clk_fpga", f"led => {led_name}"]
        for pname in sorted(vhdl_ports):
            if pname in ("clk_100mhz", "led"):
                continue
            if prefix_mode == "cfg":
                dest = f"cfg_{pname}"
            elif board_kind == "client" and pname == "exp":
                # Element association keeps the FPGA std_logic pins on
                # j5_logic nets, so a same-level second driver is 'X'.
                for bit in range(16):
                    fpga_maps.append(f"exp({bit}) => fpga_port({bit})")
                continue
            else:
                dest = ("core_" if pname in padded_ports else "fpga_") + pname
            fpga_maps.append(f"{pname} => {dest}")
        for i, fm in enumerate(fpga_maps):
            sep = "," if i < len(fpga_maps) - 1 else ""
            w(f"        {fm}{sep}")
        w("      );")

    w("  -- Configured FPGA: pins follow the board nets.")
    w("  gen_fpga_run : if not FPGA_UNCONFIGURED generate")
    emit_fpga("run", "led")
    w("    sim_fd_strong <= <<signal u_fpga.sim_fd_strong : std_logic>>;")
    if board_kind == "client":
        w("    sim_as_strong <= <<signal u_fpga.sim_as_strong : std_logic>>;")
    if padded_ports:
        w("    -- FPGA pad buffers on in/out ports (zero unless TIMING_EN)")
        for pname in padded_ports:
            sfx = "_S" if re.sub(r"_o$", "", pname) in STROBE_FPGA_PORTS else ""
            if vhdl_ports[pname].direction == "in":
                w(f"    core_{pname} <= transport fpga_{pname} after T_IBUF{sfx};")
            else:
                w(f"    fpga_{pname} <= transport core_{pname} after T_OBUF{sfx};")
    w("  end generate;")
    w("")
    w("  -- Unconfigured FPGA: the image is present, the pins are not wired to")
    w("  -- the board nets, and the clock is held low. Translators stay off only")
    w("  -- through the schematic pull-ups.")
    w("  gen_fpga_cfg : if FPGA_UNCONFIGURED generate")
    emit_fpga("cfg", "cfg_led")
    w("    sim_fd_strong <= '0';")
    if board_kind == "client":
        w("    sim_as_strong <= '0';")
    w("    led <= '0';")
    w("  end generate;")
    w("")

    if board_kind == "client":
        w("  -- FPGA expansion port net. j5_logic makes a same-level second driver X.")
        w("  -- Negative run: two same-level drivers on the FPGA expansion port.")
        w("  fpga_port(12) <= '1' when J5_FPGA_PORT_FIGHT else 'Z';")
        w("  fpga_port(12) <= '1' when J5_FPGA_PORT_FIGHT else 'Z';")
        w("  u_j5_pin : entity work.j5_pin_adapt")
        w("    port map (fpga => fpga_port, pin => fpga_pin);")
        w("  -- Negative run: two same-level drivers on the FPGA expansion pin.")
        w("  fpga_pin(12) <= '1' when J5_FPGA_FIGHT else 'Z';")
        w("  fpga_pin(12) <= '1' when J5_FPGA_FIGHT else 'Z';")
        w("  u_j5_bridge : entity work.j5_fpga_bridge")
        w("    port map (fpga => fpga_pin, board => fpga_exp);")
        w("  -- J5 220 ohm series resistors. Board port exp is the connector side.")
        for i in range(16):
            w(f"  u_j5_r{i} : entity work.series_220")
            w(f"    port map (a => fpga_exp({i}), b => exp({i}));")
        w("  -- XDC PULLUP on the FPGA-side J5 inputs.")
        for i in (1, 3, 5, 7, 8, 9):
            w(f"  fpga_exp({i}) <= 'H';")
        w("")

    inout_ports = {pn for pn, vp in vhdl_ports.items() if vp.direction == "inout"}

    def on_inout_pad(expr: str) -> bool:
        m = re.match(r"^fpga_(\w+?)(?:\(\d+\))?$", expr)
        return bool(m) and m.group(1) in inout_ports

    def pad_terms(*terms: Tuple[bool, str]) -> str:
        parts = [t for cond, t in terms if cond]
        return " + ".join(parts) if parts else "0 ns"

    # Emit 74ACT245 / 74LVC245* transceivers directly from netlist pins
    w("  -- Level-shifter transceivers (pin-accurate from KiCad netlist)")
    drive_refs: List[str] = []
    for ref in sorted(nl.comps, key=lambda x: (x.rstrip("0123456789"), int("0" + "".join(c for c in x if c.isdigit())))):
        val = nl.comps[ref]
        pins = nl.comp_pins[ref]
        if val in ("74ACT245", "74LVC245", "74LVC245A"):
            ent = "ttl_74act245" if val == "74ACT245" else "ttl_74lvc245a"
            is_strobe = any(
                re.sub(r"\(\d+\)$", "", resolve_net(pins[pn])) in STROBE_BUS_PORTS
                for pn in list(range(2, 10)) + list(range(11, 19))
            )
            t_pd = ("T_ACT_PD" if val == "74ACT245" else "T_LVC_PD") + ("_S" if is_strobe else "")
            t_en = "T_ACT_EN" if val == "74ACT245" else "T_LVC_EN"
            t_dis = "T_ACT_DIS" if val == "74ACT245" else "T_LVC_DIS"
            dir_sig = resolve_net(pins[1])
            oe_sig = resolve_net(pins[19])
            a_exprs = [resolve_net(pins[2 + idx]) for idx in range(8)]
            b_exprs = [resolve_net(pins[18 - idx]) for idx in range(8)]
            def bit_is_strobe(i: int) -> bool:
                for e in (a_exprs[i], b_exprs[i]):
                    base = re.sub(r"\(\d+\)$", "", e)
                    if base in STROBE_BUS_PORTS or base.removeprefix("fpga_") in STROBE_FPGA_PORTS:
                        return True
                return False

            def tb(i: int, kind: str) -> str:
                return f"T_{kind}_S" if bit_is_strobe(i) else f"T_{kind}"

            ext_ab = ", ".join(
                f"{i} => {pad_terms((on_inout_pad(a_exprs[i]), tb(i, 'OBUF')), (on_inout_pad(b_exprs[i]), tb(i, 'IBUF')))}"
                for i in range(8)
            )
            ext_ba = ", ".join(
                f"{i} => {pad_terms((on_inout_pad(b_exprs[i]), tb(i, 'OBUF')), (on_inout_pad(a_exprs[i]), tb(i, 'IBUF')))}"
                for i in range(8)
            )
            mixed = {bit_is_strobe(i) for i in range(8) if not (a_exprs[i].startswith("nc_") and b_exprs[i].startswith("nc_"))}
            if len(mixed) > 1:
                w(f"  -- {ref}: strobe and non-strobe bits share this chip; its delay uses the strobe role")
            w(f"  {ref.lower()} : entity work.{ent}")
            w(f"    generic map (T_PD => {t_pd}, T_EN => {t_en}, T_DIS => {t_dis},")
            w(f"                 T_EXT_AB => ({ext_ab}),")
            w(f"                 T_EXT_BA => ({ext_ba}))")
            w("    port map (")
            w(f"      dir => {dir_sig}, oe_n => {oe_sig},")
            # A0..A7 = pins 2..9, B0..B7 = pins 18..11
            a_assocs = [f"a({idx}) => {resolve_net(pins[2 + idx])}" for idx in range(8)]
            b_assocs = [f"b({idx}) => {resolve_net(pins[18 - idx])}" for idx in range(8)]
            w("      " + ", ".join(a_assocs[:4]) + ",")
            w("      " + ", ".join(a_assocs[4:]) + ",")
            w("      " + ", ".join(b_assocs[:4]) + ",")
            w("      " + ", ".join(b_assocs[4:]) + ",")
            w(f"      a_drv => {ref.lower()}_a_drv, b_drv => {ref.lower()}_b_drv")
            w("    );")
            drive_refs.append(ref.lower())
        elif val == "74HC595":
            w(f"  {ref.lower()} : entity work.ttl_74hc595")
            w("    port map (")
            w(f"      ser     => {resolve_net(pins[14])},")
            w(f"      srclk   => {resolve_net(pins[11])},")
            w(f"      srclr_n => {resolve_net(pins[10])},")
            w(f"      rclk    => {resolve_net(pins[12])},")
            w(f"      oe_n    => {resolve_net(pins[13])},")
            q_pins = [15, 1, 2, 3, 4, 5, 6, 7]
            q_assocs = [f"q({idx}) => {resolve_net(pins[q_pins[idx]])}" for idx in range(8)]
            w("      " + ", ".join(q_assocs[:4]) + ",")
            w("      " + ", ".join(q_assocs[4:]) + ",")
            w(f"      qh_p    => {resolve_net(pins[9])}")
            w("    );")
        elif val == "74HCT04":
            w(f"  -- {ref} (74HCT04 hex inverter)")
            for in_p, out_p in ((1, 2), (3, 4), (5, 6), (9, 8), (11, 10), (13, 12)):
                on = pins.get(out_p, "")
                if on and not on.startswith("unconnected-"):
                    w(f"  {resolve_net(on)} <= transport not to_x01({resolve_net(pins[in_p])}) after T_HCT04_PD;")
        elif val == "74HCT32":
            w(f"  -- {ref} (74HCT32 quad OR)")
            for a_p, b_p, y_p in ((1, 2, 3), (4, 5, 6), (9, 10, 8), (12, 13, 11)):
                yn = pins.get(y_p, "")
                if yn and not yn.startswith("unconnected-"):
                    w(
                        f"  {resolve_net(yn)} <= transport (to_x01({resolve_net(pins[a_p])}) or "
                        f"to_x01({resolve_net(pins[b_p])})) after T_HCT32_PD;"
                    )
        elif val == "74HCT02":
            w(f"  -- {ref} (74HCT02 quad NOR)")
            for a_p, b_p, y_p in ((2, 3, 1), (5, 6, 4), (8, 9, 10), (11, 12, 13)):
                yn = pins.get(y_p, "")
                if yn and not yn.startswith("unconnected-"):
                    w(
                        f"  {resolve_net(yn)} <= transport not (to_x01({resolve_net(pins[a_p])}) or "
                        f"to_x01({resolve_net(pins[b_p])})) after T_HCT02_PD;"
                    )
    w("")

    # Emit JP1 jumper if present
    if "JP1" in nl.comps:
        p1n = resolve_net(nl.comp_pins["JP1"][1])
        p2n = resolve_net(nl.comp_pins["JP1"][2])
        w("  -- JP1 on-board MWRT jumper (default open per schematic value 'open')")
        w(f"  {p2n} <= {p1n} when JP1_CLOSED else 'Z';")
        w("")

    # Emit TN0702N3-G transistors directly from netlist
    w("  -- TN0702N3-G open-collector stages & low-side disable switches")
    for ref in sorted(nl.comps, key=lambda x: (x.rstrip("0123456789"), int("0" + "".join(c for c in x if c.isdigit())))):
        if nl.comps[ref] != "TN0702N3-G":
            continue
        pins = nl.comp_pins[ref]
        if pins[2] == "+3.3V":
            f_expr = resolve_net(pins[1])
            f2b = pad_terms((on_inout_pad(f_expr), "T_OBUF"))
            b2f = pad_terms((on_inout_pad(f_expr), "T_IBUF"))
            w(
                f"  {ref.lower()} : entity work.oc_mosfet_stage "
                f"generic map (T_PD => T_FET_PD, HAS_PULLUP => false, T_EXT_F2B => {f2b}, T_EXT_B2F => {b2f}) "
                f"port map (f_sig => {f_expr}, bus_sig => {resolve_net(pins[3])});"
            )
        else:
            w(
                f"  {ref.lower()} : entity work.oc_lowside_switch "
                f"generic map (T_PD => T_FET_PD) "
                f"port map (gate => {resolve_net(pins[2])}, bus_sig => {resolve_net(pins[3])});"
            )
    w("")

    # Emit pull-ups and pull-downs from R* and RN*
    w("  -- Pull-up and pull-down resistors (R* / RN*)")
    for ref in sorted(nl.comps, key=lambda x: (x.rstrip("0123456789"), int("0" + "".join(c for c in x if c.isdigit())))):
        if ref.startswith("R") and not ref.startswith("RN"):
            pins = nl.comp_pins[ref]
            if len(pins) != 2:
                continue
            n1, n2 = pins[1], pins[2]
            if n1 in ("+3.3V", "+5V") and n2 not in ("0V", "+3.3V", "+5V"):
                w(f"  {resolve_net(n2)} <= 'H';  -- {ref} pull-up to {n1}")
            elif n2 in ("+3.3V", "+5V") and n1 not in ("0V", "+3.3V", "+5V"):
                w(f"  {resolve_net(n1)} <= 'H';  -- {ref} pull-up to {n2}")
            elif n1 == "0V" and n2 not in ("0V", "+3.3V", "+5V"):
                w(f"  {resolve_net(n2)} <= 'L';  -- {ref} pull-down to 0V")
            elif n2 == "0V" and n1 not in ("0V", "+3.3V", "+5V"):
                w(f"  {resolve_net(n1)} <= 'L';  -- {ref} pull-down to 0V")
        elif ref.startswith("RN"):
            pins = nl.comp_pins[ref]
            common = pins.get(1, "")
            if common not in ("+3.3V", "+5V"):
                fail(f"[{board_kind}] {ref} common pin 1 expected +3.3V/+5V, got '{common}'")
            for pno, nname in sorted(pins.items()):
                if pno == 1 or nname.startswith("unconnected-"):
                    continue
                w(f"  {resolve_net(nname)} <= 'H';  -- {ref}.{pno} pull-up to {common}")

    w("")
    w("  -- Push-pull driver flags for the ownership monitor")
    if board_kind == "master":
        w("  bus_drv.a(7 downto 0)   <= u5_b_drv;")
        w("  bus_drv.a(15 downto 8)  <= u6_b_drv;")
        w("  bus_drv.a(23 downto 16) <= u7_b_drv;")
        w("  bus_drv.do_bus  <= u11_b_drv;")
        w("  bus_drv.di_bus  <= (others => '0');")
        w("  bus_drv.sm1     <= u8_b_drv(0);")
        w("  bus_drv.sout    <= u8_b_drv(1);")
        w("  bus_drv.sinp    <= u8_b_drv(2);")
        w("  bus_drv.smemr   <= u8_b_drv(3);")
        w("  bus_drv.shlta   <= u8_b_drv(4);")
        w("  bus_drv.sinta   <= u8_b_drv(5);")
        w("  bus_drv.swo_n   <= u8_b_drv(6);")
        w("  bus_drv.psync   <= u9_b_drv(0);")
        w("  bus_drv.pstval_n <= u9_b_drv(1);")
        w("  bus_drv.pdbin   <= u9_b_drv(2);")
        w("  bus_drv.pwr_n   <= u9_b_drv(3);")
        w("  bus_drv.sstack  <= u9_b_drv(4);")
        w("  bus_drv.phi     <= u10_b_drv(0);")
        w("  bus_drv.phlda   <= u10_b_drv(1);")
        w("  bus_drv.pwait   <= u10_b_drv(2);")
        w("  bus_drv.clock   <= u10_b_drv(3);")
        w("  bus_drv.pinte   <= u10_b_drv(4);")
        w("  bus_drv.mwrt    <= '1' when JP1_CLOSED else '0';")
    else:
        w("  bus_drv.a(7 downto 0)   <= u8_b_drv;")
        w("  bus_drv.a(15 downto 8)  <= u9_b_drv;")
        w("  bus_drv.a(23 downto 16) <= (others => '0');")
        w("  bus_drv.do_bus  <= u14_b_drv;")
        w("  bus_drv.di_bus  <= u16_b_drv;")
        w("  bus_drv.swo_n   <= u10_b_drv(0);")
        w("  bus_drv.smemr   <= u10_b_drv(1);")
        w("  bus_drv.sinp    <= u10_b_drv(2);")
        w("  bus_drv.sout    <= u10_b_drv(3);")
        w("  bus_drv.sm1     <= u10_b_drv(4);")
        w("  bus_drv.shlta   <= u10_b_drv(5);")
        w("  bus_drv.sinta   <= u10_b_drv(6);")
        w("  bus_drv.sstack  <= u10_b_drv(7);")
        w("  bus_drv.psync   <= u12_b_drv(0);")
        w("  bus_drv.pdbin   <= u12_b_drv(1);")
        w("  bus_drv.pwr_n   <= u12_b_drv(2);")
        w("  bus_drv.pstval_n <= '0';")
        w("  bus_drv.mwrt    <= '0';")
        w("  bus_drv.phi     <= '0';")
        w("  bus_drv.clock   <= '0';")
        w("  bus_drv.phlda   <= '0';")
        w("  bus_drv.pwait   <= '0';")
        w("  bus_drv.pinte   <= '0';")

    # FPGA-net driver counts and enable windows. External names read the
    # simulation drive flags inside the FPGA instance.
    w("")
    if board_kind == "client":
        w("  ctl_giveback : process")
        w("    variable prev : std_logic := '0';")
        w("    variable t0   : time := 0 ns;")
        w("  begin")
        w("    wait on core_f_phlda, core_ls_ctl_tx_oe_n;")
        w("    if to_x01(prev) = '1' and to_x01(core_f_phlda) = '0' and")
        w("       to_x01(core_ls_ctl_tx_oe_n) = '0' then")
        w("      ctl_giveback_ok <= true;")
        w("      t0 := now;")
        w("      loop")
        w("        wait on core_f_phlda, core_ls_ctl_tx_oe_n for 340 ns - (now - t0);")
        w("        if to_x01(core_f_phlda) = '1' then")
        w("          exit;")
        w("        elsif core_f_phlda'event and to_x01(core_f_phlda) = '0' then")
        w("          if to_x01(core_ls_ctl_tx_oe_n) = '0' then")
        w("            t0 := now;")
        w("            ctl_giveback_ok <= true;")
        w("          else")
        w("            exit;")
        w("          end if;")
        w("        elsif to_x01(core_ls_ctl_tx_oe_n) /= '0' then")
        w("          exit;")
        w("        elsif (now - t0) >= 340 ns then")
        w("          exit;")
        w("        end if;")
        w("      end loop;")
        w("      ctl_giveback_ok <= false;")
        w("    end if;")
        w("    prev := core_f_phlda;")
        w("  end process;")
        w("")
    w("  own_mon : postponed process (all)")
    w("    variable n : natural;")
    w("  begin")
    w("    if not FPGA_UNCONFIGURED then")
    if board_kind == "master":
        w("      for i in 0 to 7 loop")
        w("        n := 0;")
        w("        if sim_fd_strong = '1' then n := n + 1; end if;")
        w("        if u13_a_drv(i) = '1' then n := n + 1; end if;")
        w("        if u14_a_drv(i) = '1' then n := n + 1; end if;")
        w("        assert n <= 1 report \"master F_D has two strong drivers\" severity error;")
        w("      end loop;")
        w("      -- pHLDA high with the disable lines still high is the tOV overlap.")
        w("      if to_x01(core_ls_bus_oe_n) = '0' and")
        w("         (to_x01(fpga_f_adsb_n) = '0' or")
        w("          to_x01(fpga_f_cdsb_n) = '0' or to_x01(fpga_f_sdsb_n) = '0') then")
        w("        assert false report \"master bus transmit enable is on outside the ownership window\" severity error;")
        w("      end if;")
        w("      if to_x01(core_ls_do_oe_n) = '0' and (to_x01(fpga_f_phlda) = '1' or to_x01(fpga_f_dodsb_n) = '0') then")
        w("        assert false report \"master DO transmit enable is on outside the ownership window\" severity error;")
        w("      end if;")
        w("      if oc_pin_bad(fpga_f_rdy) or oc_pin_bad(fpga_f_xrdy) or oc_pin_bad(fpga_f_int_n) or")
        w("         oc_pin_bad(fpga_f_nmi_n) or oc_pin_bad(fpga_f_hold_n) or oc_pin_bad(fpga_f_mwrt) or")
        w("         oc_pin_bad(fpga_f_pwrfail_n) or oc_pin_bad(fpga_f_vi_n) or oc_pin_bad(fpga_f_tma_n) or")
        w("         oc_pin_bad(fpga_f_sdsb_n) or oc_pin_bad(fpga_f_cdsb_n) or oc_pin_bad(fpga_f_adsb_n) or")
        w("         oc_pin_bad(fpga_f_dodsb_n) or oc_pin_bad(fpga_f_reset_n) or oc_pin_bad(fpga_f_slave_clr_n) or")
        w("         oc_pin_bad(fpga_f_poc_n) or oc_pin_bad(fpga_f_phantom_n) or oc_pin_bad(fpga_f_ssw_dsb_n) then")
        w("        assert false report \"master open-collector FPGA pin is not 0 or released\" severity error;")
        w("      end if;")
    else:
        w("      for i in 0 to 7 loop")
        w("        n := 0;")
        w("        if sim_fd_strong = '1' then n := n + 1; end if;")
        w("        if u13_a_drv(i) = '1' then n := n + 1; end if;")
        w("        if u15_a_drv(i) = '1' then n := n + 1; end if;")
        w("        assert n <= 1 report \"client F_D has two strong drivers\" severity error;")
        w("      end loop;")
        w("      for i in 0 to 15 loop")
        w("        n := 0;")
        w("        if sim_as_strong = '1' then n := n + 1; end if;")
        w("        if i < 8 then")
        w("          if u5_a_drv(i) = '1' then n := n + 1; end if;")
        w("        else")
        w("          if u6_a_drv(i-8) = '1' then n := n + 1; end if;")
        w("        end if;")
        w("        assert n <= 1 report \"client F_A has two strong drivers\" severity error;")
        w("      end loop;")
        w("      if to_x01(core_ls_di_tx_oe_n) = '0' and (to_x01(core_f_phlda) = '1' or to_x01(core_f_pdbin) = '0') then")
        w("        assert false report \"client DI transmit enable is on outside the slave-read window\" severity error;")
        w("      end if;")
        w("      if to_x01(core_ls_dma_tx_oe_n) = '0' and to_x01(core_f_phlda) = '0' then")
        w("        assert false report \"client address transmit enable is on while pHLDA is low\" severity error;")
        w("      end if;")
        w("      if to_x01(core_ls_do_tx_oe_n) = '0' and to_x01(core_f_phlda) = '0' then")
        w("        assert false report \"client DO transmit enable is on while pHLDA is low\" severity error;")
        w("      end if;")
        w("      if to_x01(core_ls_ctl_tx_oe_n) = '0' and to_x01(core_f_phlda) = '0' and not ctl_giveback_ok then")
        w("        assert false report \"client control transmit enable is on while pHLDA is low\" severity error;")
        w("      end if;")
        w("      if oc_pin_bad(fpga_f_rdy) or oc_pin_bad(fpga_f_xrdy) or oc_pin_bad(fpga_f_int_n) or")
        w("         oc_pin_bad(fpga_f_hold_n) or oc_pin_bad(fpga_f_reset_n) or oc_pin_bad(fpga_f_slave_clr_n) or")
        w("         oc_pin_bad(fpga_f_poc_n) or oc_pin_bad(fpga_f_phantom_n) or oc_pin_bad(fpga_f_vi_n) then")
        w("        assert false report \"client open-collector FPGA pin is not 0 or released\" severity error;")
        w("      end if;")
        w("      if sim_fd_strong = '1' and")
        w("         (to_x01(core_ls_do_rx_oe_n) = '0' or to_x01(core_ls_di_rx_oe_n) = '0') then")
        w("        assert false report \"client F_D receive enable overlaps FPGA drive\" severity error;")
        w("      end if;")
        w("      if to_x01(core_ls_do_rx_oe_n) = '0' and to_x01(core_ls_di_tx_oe_n) = '0' then")
        w("        assert false report \"client DO receive and DI transmit enables overlap\" severity error;")
        w("      end if;")
        w("      if to_x01(core_ls_di_rx_oe_n) = '0' and to_x01(core_ls_do_tx_oe_n) = '0' then")
        w("        assert false report \"client DI receive and DO transmit enables overlap\" severity error;")
        w("      end if;")
    w("    end if;")
    w("  end process;")

    w("end architecture struct;")
    out_path.write_text("\n".join(lines) + "\n")
    print(f"[GEN] Wrote {out_path.relative_to(REPO_ROOT)}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Verify KiCad netlists vs XDC vs VHDL and generate Stage b/c wrappers.")
    parser.add_argument("--no-export", action="store_true", help="Reuse existing XML netlists in sim/board_gen/")
    args = parser.parse_args()

    if not args.no_export:
        export_netlist(MASTER_SCH, MASTER_XML)
        export_netlist(CLIENT_SCH, CLIENT_XML)
        export_netlist(ADAPTER_SCH, ADAPTER_XML)
    else:
        for xml in (MASTER_XML, CLIENT_XML, ADAPTER_XML):
            if not xml.exists():
                fail(f"--no-export given but {xml} does not exist")
        print("[WARN] --no-export: using existing netlist XML files; they may be stale vs. the schematics")

    m_nl = Netlist(MASTER_XML)
    c_nl = Netlist(CLIENT_XML)
    a_nl = Netlist(ADAPTER_XML)

    safety = check_master(m_nl) + check_client(c_nl) + check_adapter(a_nl)
    if safety:
        for msg in safety:
            print(f"STATIC CHECK ERROR: {msg}", file=sys.stderr)
        sys.exit(1)
    print("[OK] netlist safety rules: OE pull-ups, U10 pull-downs, J5 protection, adapter OE, client MWRT, OC topology")

    m_xdc = parse_xdc(MASTER_XDC)
    c_xdc = parse_xdc(CLIENT_XDC)
    xdc_err = check_xdc_pullups(MASTER_XDC.read_text(), CLIENT_XDC.read_text())
    if xdc_err:
        for msg in xdc_err:
            print(f"STATIC CHECK ERROR: {msg}", file=sys.stderr)
        sys.exit(1)
    print("[OK] XDC PULLUP on open-collector inputs and unused J5 inputs")

    # Build and cross-verify canonical TE0725 ball <-> (J3/J4, pin) table across both XDC files
    ball_to_hdr: Dict[str, Tuple[str, int]] = {}
    for label, xdc in (("master_xdc", m_xdc), ("client_xdc", c_xdc)):
        for p in xdc:
            if p.port_raw in ("clk_100mhz", "led"):
                continue
            if not p.header or p.hpin is None:
                fail(f"[{label}] Missing J3/J4 header comment on {p.ball} ({p.port_raw})")
            hp = (p.header, p.hpin)
            if p.ball in ball_to_hdr and ball_to_hdr[p.ball] != hp:
                fail(f"TE0725 ball {p.ball} inconsistent: {ball_to_hdr[p.ball]} vs {hp}")
            ball_to_hdr[p.ball] = hp

    # Ensure reverse uniqueness (header pin -> single ball)
    hdr_to_ball: Dict[Tuple[str, int], str] = {}
    for b, hp in ball_to_hdr.items():
        if hp in hdr_to_ball:
            fail(f"TE0725 header pin {hp} mapped to multiple balls: {hdr_to_ball[hp]} and {b}")
        hdr_to_ball[hp] = b

    m_vhdl = parse_vhdl_entity(MASTER_VHD, "main")
    c_vhdl = parse_vhdl_entity(CLIENT_VHD, "s100_client_main")

    m_net2expr, m_p1, _ = verify_board("master", m_nl, m_xdc, m_vhdl, ball_to_hdr)
    c_net2expr, c_p1, _ = verify_board("client", c_nl, c_xdc, c_vhdl, ball_to_hdr)

    emit_board_vhdl(
        GEN_DIR / "master_board_struct.vhdl",
        "master",
        "master_board_struct",
        "main",
        m_nl,
        m_vhdl,
        m_net2expr,
        m_p1,
    )
    emit_board_vhdl(
        GEN_DIR / "client_board_struct.vhdl",
        "client",
        "client_board_struct",
        "s100_client_main",
        c_nl,
        c_vhdl,
        c_net2expr,
        c_p1,
    )


if __name__ == "__main__":
    main()
