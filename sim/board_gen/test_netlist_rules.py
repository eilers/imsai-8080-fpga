#!/usr/bin/env python3
"""Negative tests for the static netlist safety rules.

Each case copies a netlist, removes or rewires one safety part, and expects
the checker to report that fault. A case that stays silent is a blind rule.
"""

from __future__ import annotations

import copy
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from gen_board import Netlist  # noqa: E402
from netlist_rules import (  # noqa: E402
    check_adapter, check_client, check_master, check_xdc_pullups,
)


def load_tree(path: Path) -> ET.ElementTree:
    return ET.parse(path)


def drop_comp(tree: ET.ElementTree, ref: str) -> None:
    root = tree.getroot()
    comps = root.find("components")
    for comp in list(comps.findall("comp")):
        if comp.attrib.get("ref") == ref:
            comps.remove(comp)
    for net in root.find("nets").findall("net"):
        for node in list(net.findall("node")):
            if node.attrib.get("ref") == ref:
                net.remove(node)


def rename_net_node(tree: ET.ElementTree, ref: str, pin: str, new_net: str) -> None:
    root = tree.getroot()
    moved = None
    for net in root.find("nets").findall("net"):
        for node in list(net.findall("node")):
            if node.attrib.get("ref") == ref and node.attrib.get("pin") == pin:
                net.remove(node)
                moved = node
    if moved is None:
        raise SystemExit(f"node {ref}.{pin} not found")
    target = None
    for net in root.find("nets").findall("net"):
        if net.attrib.get("name") == new_net:
            target = net
            break
    if target is None:
        target = ET.SubElement(root.find("nets"), "net")
        target.attrib["name"] = new_net
        target.attrib["code"] = "9999"
    target.append(moved)


def set_comp_value(tree: ET.ElementTree, ref: str, value: str) -> None:
    for comp in tree.getroot().find("components").findall("comp"):
        if comp.attrib.get("ref") == ref:
            node = comp.find("value")
            if node is None:
                raise SystemExit(f"component {ref} has no value")
            node.text = value
            return
    raise SystemExit(f"component {ref} not found")


def as_netlist(tree: ET.ElementTree, tmp: Path) -> Netlist:
    tree.write(tmp)
    return Netlist(tmp)


def expect_fail(label: str, errors: list, needle: str) -> None:
    text = "\n".join(errors)
    if needle not in text:
        print(f"NEGATIVE FAIL: {label} did not report '{needle}'")
        print(text or "(no errors)")
        raise SystemExit(1)
    print(f"NEGATIVE OK: {label} -> {needle}")


def main() -> None:
    master = HERE / "master_netlist.xml"
    client = HERE / "client_netlist.xml"
    adapter = HERE / "adapter_netlist.xml"
    for p in (master, client, adapter):
        if not p.exists():
            raise SystemExit(f"missing {p}; run gen_board.py first")

    # Positive: the real boards must pass.
    if check_master(Netlist(master)) or check_client(Netlist(client)) or check_adapter(Netlist(adapter)):
        raise SystemExit("positive netlist check failed on the real boards")
    print("POSITIVE OK: real master, client and adapter netlists pass")

    tmp = Path("/tmp/netlist_rule_mut.xml")

    tree = load_tree(client)
    drop_comp(tree, "R1")
    expect_fail("client OE pull-up R1 removed", check_client(as_netlist(tree, tmp)), "no 3.3 V pull-up")

    tree = load_tree(master)
    drop_comp(tree, "R47")
    expect_fail("master OE pull-up R47 removed", check_master(as_netlist(tree, tmp)), "no pull-up")

    tree = load_tree(master)
    drop_comp(tree, "R49")
    expect_fail("master gated DI OE pull-up R49 removed", check_master(as_netlist(tree, tmp)), "no pull-up")

    tree = load_tree(master)
    drop_comp(tree, "R9")
    expect_fail("master U10 pull-down R9 removed", check_master(as_netlist(tree, tmp)), "R9")

    tree = load_tree(client)
    drop_comp(tree, "R21")
    expect_fail("J5 series resistor R21 removed", check_client(as_netlist(tree, tmp)), "220 ohm")

    tree = load_tree(client)
    drop_comp(tree, "D9")
    expect_fail("J5 TVS D9 removed", check_client(as_netlist(tree, tmp)), "TVS")

    tree = load_tree(client)
    drop_comp(tree, "F2")
    expect_fail("J5 PTC fuse F2 removed", check_client(as_netlist(tree, tmp)), "PTC fuse")

    tree = load_tree(adapter)
    drop_comp(tree, "R14")
    expect_fail("adapter OE pull-up R14 removed", check_adapter(as_netlist(tree, tmp)), "R14")

    tree = load_tree(client)
    rename_net_node(tree, "U8", "11", "MWRT")
    expect_fail("client transmit pin tied to MWRT", check_client(as_netlist(tree, tmp)), "MWRT")

    tree = load_tree(client)
    rename_net_node(tree, "U8", "11", "HOLD*")
    expect_fail("OC HOLD* tied to a push-pull translator", check_client(as_netlist(tree, tmp)), "OC net HOLD*")

    tree = load_tree(client)
    rename_net_node(tree, "U16", "19", "0V")
    expect_fail("client DI transmit OE tied to 0V", check_client(as_netlist(tree, tmp)), "tied to")

    tree = load_tree(master)
    rename_net_node(tree, "U5", "19", "0V")
    expect_fail("master address OE tied to 0V", check_master(as_netlist(tree, tmp)), "tied to")

    tree = load_tree(client)
    set_comp_value(tree, "R1", "4k7")
    expect_fail("client OE pull-up R1 changed to 4k7", check_client(as_netlist(tree, tmp)), "no 3.3 V pull-up")

    tree = load_tree(master)
    set_comp_value(tree, "R47", "1k")
    expect_fail("master OE pull-up R47 changed to 1k", check_master(as_netlist(tree, tmp)), "no pull-up")

    repo = HERE.parents[1]
    master_xdc = (repo / "s100-bus-master-fpga" / "te0725_s100.xdc").read_text()
    client_xdc = (repo / "s100-bus-client-fpga" / "te0725_s100_client_rev2.xdc").read_text()
    if check_xdc_pullups(master_xdc, client_xdc):
        raise SystemExit("positive XDC pull-up check failed on the real constraints")
    dropped = client_xdc.replace(
        "PULLUP true} [get_ports {exp[7]}]",
        "} [get_ports {exp[7]}]",
    )
    expect_fail(
        "client XDC PULLUP dropped on exp[7]",
        check_xdc_pullups(master_xdc, dropped),
        "missing PULLUP on exp[7]",
    )

    print("NETLIST RULE NEGATIVE RESULT: PASS")


if __name__ == "__main__":
    main()
