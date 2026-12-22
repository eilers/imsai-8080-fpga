#!/usr/bin/env python3
"""Static netlist safety rules for the master, client and J5 adapter boards.

These checks fail the generator when a safety part is missing. They do not
change the printed-circuit boards. Abbreviations: OE = output enable of a
level translator; FPGA = Field Programmable Gate Array; OC = open collector;
TVS = transient-voltage suppressor; PTC = positive-temperature-coefficient
fuse; J5 = client expansion header; MWRT = memory-write strobe.
"""

from __future__ import annotations

from typing import Callable, Dict, List, Tuple

# OC S-100 nets that must stay on TN0702 translators, never on a 74x245.
OC_BUS_NETS = {
    "RDY", "XRDY", "INT*", "NMI*", "HOLD*", "PWRFAIL*",
    "VI0*", "VI1*", "VI2*", "VI3*", "VI4*", "VI5*", "VI6*", "VI7*",
    "TMA0*", "TMA1*", "TMA2*", "TMA3*",
    "ADSB*", "SDSB*", "DODSB*", "CDSB*",
    "RESET*", "SLAVE_CLR*", "POC*", "PHANTOM*", "SSW_DSB*",
}

MASTER_U10_PULLDOWNS = {
    "F_PHI": "R9",
    "F_pHLDA": "R10",
    "F_PWAIT": "R11",
    "F_CLOCK": "R12",
    "F_PINTE": "R13",
}


def _nodes(nl, net: str) -> List[Tuple[str, int, str]]:
    return nl.nets.get(net, [])


def _has_pullup_to_3v3(nl, net: str) -> bool:
    for ref, pin, _fn in _nodes(nl, net):
        if not (ref.startswith("R") or ref.startswith("RN")):
            continue
        pins = nl.comp_pins.get(ref, {})
        others = [n for p, n in pins.items() if not (ref == ref and p == pin)]
        # A pull-up has the other end on +3.3V (or +3V3_J5 on the adapter).
        ends = set(pins.values())
        if net in ends and (("+3.3V" in ends) or ("+3V3_J5" in ends)):
            val = (nl.comps.get(ref) or "").lower().replace(" ", "")
            if val in ("10k", "10k0", "10000") or (
                ref.startswith("RN") and ("103" in val or "10k" in val)
            ):
                return True
            # A resistor to 3.3 V of any other value is not the required pull-up.
    return False


def _resistor_between(nl, net_a: str, net_b: str, value: str) -> bool:
    want = value.lower().replace(" ", "").replace("ohm", "").replace("r", "")
    for ref, val in nl.comps.items():
        if not ref.startswith("R") or ref.startswith("RN"):
            continue
        pins = set(nl.comp_pins.get(ref, {}).values())
        got = (val or "").lower().replace(" ", "").replace("ohm", "")
        if pins == {net_a, net_b} and (got == value.lower() or got.replace("r", "") == want or got == value.lower()):
            return True
        if pins == {net_a, net_b} and value.lower() in (val or "").lower():
            return True
    return False


def check_master(nl) -> List[str]:
    err: List[str] = []
    # Every translator OE that is not tied to a rail must have a pull-up to 3.3 V
    # on the net that actually enables the part, or on the FPGA net that feeds it.
    for ref, val in sorted(nl.comps.items()):
        if val not in ("74ACT245", "74LVC245", "74LVC245A"):
            continue
        oe = nl.comp_pins.get(ref, {}).get(19, "")
        if oe in ("0V", "+5V", "+3.3V", ""):
            # Only U10 is always enabled. Any other translator tied on would
            # drive while the FPGA is unconfigured.
            if ref == "U10":
                if oe != "0V":
                    err.append(f"[master] U10 OE must stay tied to 0V (always enabled), got '{oe}'")
            else:
                err.append(f"[master] {ref} OE is tied to '{oe}', not held off by a pull-up")
            continue
        if not _oe_held_off_by_pullup(nl, oe):
            err.append(f"[master] {ref} OE net '{oe}' has no pull-up that holds the translator off")

    u10_oe = nl.comp_pins.get("U10", {}).get(19, "")
    if u10_oe != "0V":
        err.append(f"[master] U10 must stay always enabled (OE=0V), got '{u10_oe}'")

    for net, ref in MASTER_U10_PULLDOWNS.items():
        pins = nl.comp_pins.get(ref, {})
        ends = set(pins.values())
        if ends != {net, "0V"}:
            err.append(f"[master] {ref} must pull {net} down to 0V, got {pins}")
        if (nl.comps.get(ref) or "").lower() != "10k":
            err.append(f"[master] {ref} pull-down must be 10k, got '{nl.comps.get(ref)}'")

    err.extend(_check_oc_topology(nl, "master"))
    return err


# Master FPGA enable nets. A gated translator OE is held off only when the
# FPGA net that feeds that gate still has its own pull-up. A pull-up on an
# unrelated pin of the same gate does not count.
MASTER_FPGA_OE_NETS = ("LS_BUS_OE*", "LS_DO_OE*", "LS_DI_OE*")


# Gate channels: output pin -> input pins. Used so a gated OE is traced only
# through the channel that actually drives that OE.
_GATE_CHANNELS = {
    "74HCT32": {3: (1, 2), 6: (4, 5), 8: (9, 10), 11: (12, 13)},
    "74HCT02": {1: (2, 3), 4: (5, 6), 10: (8, 9), 13: (11, 12)},
    "74HCT04": {2: (1,), 4: (3,), 6: (5,), 8: (9,), 10: (11,), 12: (13,)},
}


def _oe_held_off_by_pullup(nl, oe_net: str, seen: set | None = None) -> bool:
    if seen is None:
        seen = set()
    if oe_net in seen:
        return False
    seen.add(oe_net)
    if _has_pullup_to_3v3(nl, oe_net):
        return True
    # Follow only the gate channel that drives this OE, back to an FPGA
    # enable net that still has its pull-up.
    for ref, pin, _fn in _nodes(nl, oe_net):
        val = nl.comps.get(ref, "")
        channels = _GATE_CHANNELS.get(val)
        if not channels or pin not in channels:
            continue
        pins = nl.comp_pins.get(ref, {})
        for inp in channels[pin]:
            n = pins.get(inp, "")
            if n in MASTER_FPGA_OE_NETS and _has_pullup_to_3v3(nl, n):
                return True
            if n.startswith("LS_") and _oe_held_off_by_pullup(nl, n, seen):
                return True
    return False


def check_client(nl) -> List[str]:
    err: List[str] = []
    for ref, val in sorted(nl.comps.items()):
        if val not in ("74ACT245", "74LVC245", "74LVC245A"):
            continue
        oe = nl.comp_pins.get(ref, {}).get(19, "")
        if oe in ("0V", "+5V", "+3.3V", ""):
            # Only U11 is the always-enabled monitor receiver.
            if ref != "U11" or oe != "0V":
                err.append(f"[client] {ref} OE is tied to '{oe}', not held off by a pull-up")
            continue
        if not _has_pullup_to_3v3(nl, oe):
            err.append(f"[client] {ref} OE net '{oe}' has no 3.3 V pull-up")

    # J5: 220 ohm series resistor from EXPn to EXPn_J5, TVS on the connector net.
    for i in range(16):
        fpga_net = f"EXP{i}"
        j5_net = f"EXP{i}_J5"
        if not _series_220(nl, fpga_net, j5_net):
            err.append(f"[client] J5 {fpga_net} is missing its 220 ohm series resistor to {j5_net}")
        if not _tvs_on(nl, j5_net):
            err.append(f"[client] J5 {j5_net} is missing its TVS diode to 0V")

    if not _fuse_between(nl, "+5V", "J5_5V"):
        err.append("[client] J5_5V is missing its PTC fuse from +5V")
    if not _fuse_between(nl, "+3.3V", "J5_3V3"):
        err.append("[client] J5_3V3 is missing its PTC fuse from +3.3V")

    # Client must not drive MWRT (pin 68). U11 may only receive it.
    for ref, pin, _fn in _nodes(nl, "MWRT"):
        val = nl.comps.get(ref, "")
        if val in ("74ACT245",):
            err.append(f"[client] MWRT is connected to transmit translator {ref}")
        if val in ("74LVC245", "74LVC245A"):
            # DIR strapped to 0 V means B is the input side. Pin 11..18 are B.
            if nl.comp_pins.get(ref, {}).get(1) != "0V":
                err.append(f"[client] MWRT receiver {ref} DIR is not strapped to 0V")
            if pin < 11 or pin > 18:
                err.append(f"[client] MWRT reaches {ref} pin {pin}, which is not the receive side")
        if val == "TN0702N3-G":
            err.append(f"[client] MWRT is connected to FET {ref}; the client must not drive pin 68")

    err.extend(_check_oc_topology(nl, "client"))
    return err


def check_adapter(nl) -> List[str]:
    err: List[str] = []
    pins = nl.comp_pins.get("R14", {})
    ends = set(pins.values())
    if "BUF_OE*" not in ends or "+3V3_J5" not in ends:
        err.append(f"[adapter] R14 must pull BUF_OE* up to +3V3_J5, got {pins}")
    if (nl.comps.get("R14") or "").lower() != "10k":
        err.append(f"[adapter] R14 must be 10k, got '{nl.comps.get('R14')}'")
    for ref in ("U1", "U2"):
        oe = nl.comp_pins.get(ref, {}).get(19, "")
        if oe != "BUF_OE*":
            err.append(f"[adapter] {ref} OE must be BUF_OE*, got '{oe}'")
    return err


def _series_220(nl, a: str, b: str) -> bool:
    for ref, val in nl.comps.items():
        if not ref.startswith("R") or ref.startswith("RN"):
            continue
        ends = set(nl.comp_pins.get(ref, {}).values())
        if ends == {a, b} and (val or "").strip() in ("220", "220R", "220 ohm"):
            return True
    return False


def _tvs_on(nl, net: str) -> bool:
    for ref, pin, _fn in _nodes(nl, net):
        val = nl.comps.get(ref, "")
        if "TPD1E" in val or val.startswith("TPD"):
            ends = set(nl.comp_pins.get(ref, {}).values())
            if net in ends and "0V" in ends:
                return True
    return False


def _fuse_between(nl, a: str, b: str) -> bool:
    for ref, val in nl.comps.items():
        if not ref.startswith("F"):
            continue
        ends = set(nl.comp_pins.get(ref, {}).values())
        if ends == {a, b} and ("MF-NSMF" in (val or "") or "PTC" in (val or "").upper()):
            return True
    return False


def _check_oc_topology(nl, board: str) -> List[str]:
    err: List[str] = []
    for net in sorted(OC_BUS_NETS):
        if net not in nl.nets:
            continue
        for ref, pin, _fn in nl.nets[net]:
            val = nl.comps.get(ref, "")
            if val in ("74ACT245", "74LVC245", "74LVC245A"):
                err.append(f"[{board}] OC net {net} is connected to push-pull translator {ref}")
    # Every TN0702 must still match one of the two allowed topologies.
    for ref, val in nl.comps.items():
        if val != "TN0702N3-G":
            continue
        pins = nl.comp_pins.get(ref, {})
        pin1, pin2, pin3 = pins.get(1, ""), pins.get(2, ""), pins.get(3, "")
        pass_fet = pin2 == "+3.3V" and pin1 and pin3
        low_side = pin1 == "0V" and pin2 and pin3
        if not (pass_fet or low_side):
            err.append(f"[{board}] {ref} OC topology changed: S={pin1} G={pin2} D={pin3}")
    return err


# FPGA pins that the constraints must keep pulled up. A missing PULLUP leaves
# an open-collector or unused J5 input floating.
MASTER_XDC_PULLUPS = (
    "f_rdy", "f_xrdy", "f_int_n", "f_nmi_n", "f_hold_n", "f_mwrt", "f_pwrfail_n",
    "f_sdsb_n", "f_cdsb_n", "f_adsb_n", "f_dodsb_n",
    "f_reset_n", "f_slave_clr_n", "f_poc_n", "f_phantom_n", "f_ssw_dsb_n",
)
CLIENT_XDC_PULLUPS = (
    "f_rdy", "f_xrdy", "f_int_n", "f_hold_n",
    "f_reset_n", "f_slave_clr_n", "f_poc_n", "f_phantom_n",
    "exp[1]", "exp[3]", "exp[5]", "exp[7]", "exp[8]", "exp[9]",
)
MASTER_OE_PORTS = ("ls_bus_oe_n", "ls_do_oe_n", "ls_di_oe_n")
CLIENT_OE_PORTS = (
    "ls_dma_tx_oe_n", "ls_do_tx_oe_n", "ls_bus_rx_oe_n",
    "ls_di_rx_oe_n", "ls_do_rx_oe_n", "ls_di_tx_oe_n", "ls_ctl_tx_oe_n",
)


def _xdc_has_pullup(text: str, port: str) -> bool:
    for line in text.splitlines():
        if "PULLUP" not in line or "PACKAGE_PIN" not in line:
            continue
        if f"{{{port}}}" in line or f"get_ports {port}" in line:
            return True
    return False


def check_xdc_pullups(master_xdc: str, client_xdc: str) -> List[str]:
    err: List[str] = []
    for port in MASTER_XDC_PULLUPS:
        if not _xdc_has_pullup(master_xdc, port):
            err.append(f"[master] XDC is missing PULLUP on {port}")
    for i in range(8):
        if not _xdc_has_pullup(master_xdc, f"f_vi_n[{i}]"):
            err.append(f"[master] XDC is missing PULLUP on f_vi_n[{i}]")
    for i in range(4):
        if not _xdc_has_pullup(master_xdc, f"f_tma_n[{i}]"):
            err.append(f"[master] XDC is missing PULLUP on f_tma_n[{i}]")
    for port in CLIENT_XDC_PULLUPS:
        if not _xdc_has_pullup(client_xdc, port):
            err.append(f"[client] XDC is missing PULLUP on {port}")
    for i in range(8):
        if not _xdc_has_pullup(client_xdc, f"f_vi_n[{i}]"):
            err.append(f"[client] XDC is missing PULLUP on f_vi_n[{i}]")
    for port in MASTER_OE_PORTS:
        if f"get_ports {{{port}}}" not in master_xdc and f"get_ports {port}" not in master_xdc:
            err.append(f"[master] XDC has no port {port} for the translator enable")
    for port in CLIENT_OE_PORTS:
        if f"get_ports {{{port}}}" not in client_xdc and f"get_ports {port}" not in client_xdc:
            err.append(f"[client] XDC has no port {port} for the translator enable")
    return err


def check_all(master, client, adapter) -> List[str]:
    return check_master(master) + check_client(client) + check_adapter(adapter)
