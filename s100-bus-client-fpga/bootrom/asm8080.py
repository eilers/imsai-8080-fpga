#!/usr/bin/env python3
"""Tiny two-pass assembler for the Intel 8080 instruction subset that the boot ROM
loader and the simulation 8080 model (sim/models/cpu8080_model.vhdl) support.

Own implementation (standard library only, no third-party code). The opcode
values come from the public 8080 instruction set; the image is additionally
cross-checked with an independent disassembler (see bootrom/README.md).

Source syntax: one statement per line, ';' starts a comment.
    [label:] MNEMONIC [operand[,operand]]
    NAME EQU expression
    ORG expression
    DB expr[,expr|"string"...]      DW expr[,expr...]
Numbers: 123, 0FDh, 0xFD, 0b101, 'c', $ (current address). Operators: + - only.
Registers: A B C D E H L M, pairs: B D H SP PSW.
"""
import argparse
import re
import sys

REG = {"B": 0, "C": 1, "D": 2, "E": 3, "H": 4, "L": 5, "M": 6, "A": 7}
RP = {"B": 0, "D": 1, "H": 2, "SP": 3}
RP_STACK = {"B": 0, "D": 1, "H": 2, "PSW": 3}

IMPLIED = {
    "NOP": 0x00, "HLT": 0x76, "XCHG": 0xEB, "PCHL": 0xE9, "RET": 0xC9,
    "RLC": 0x07, "RRC": 0x0F,
}
ALU_REG = {"ADD": 0x80, "SUB": 0x90, "ANA": 0xA0, "XRA": 0xA8, "ORA": 0xB0, "CMP": 0xB8}
ALU_IMM = {"ADI": 0xC6, "SUI": 0xD6, "ANI": 0xE6, "XRI": 0xEE, "ORI": 0xF6, "CPI": 0xFE}
JUMPS = {
    "JMP": 0xC3, "JNZ": 0xC2, "JZ": 0xCA, "JNC": 0xD2, "JC": 0xDA,
    "JPO": 0xE2, "JPE": 0xEA, "JP": 0xF2, "JM": 0xFA, "CALL": 0xCD,
}
DIRECT16 = {"LDA": 0x3A, "STA": 0x32}
IO = {"IN": 0xDB, "OUT": 0xD3}


class AsmError(Exception):
    pass


def split_operands(text):
    out, cur, quote = [], "", None
    for ch in text:
        if quote:
            cur += ch
            if ch == quote:
                quote = None
        elif ch in "'\"":
            quote = ch
            cur += ch
        elif ch == ",":
            out.append(cur.strip())
            cur = ""
        else:
            cur += ch
    if cur.strip():
        out.append(cur.strip())
    return out


class Assembler:
    def __init__(self, defines=None):
        self.symbols = dict(defines or {})
        self.fixed = set(self.symbols)
        self.mem = {}
        self.listing = []

    def number(self, tok, pc):
        t = tok.strip()
        if t == "$":
            return pc
        if len(t) >= 3 and t[0] == "'" and t[-1] == "'":
            return ord(t[1:-1])
        if re.fullmatch(r"[0-9][0-9A-Fa-f]*[hH]", t):
            return int(t[:-1], 16)
        if re.fullmatch(r"0[xX][0-9A-Fa-f]+", t):
            return int(t, 16)
        if re.fullmatch(r"0[bB][01]+", t):
            return int(t, 2)
        if re.fullmatch(r"[0-9]+", t):
            return int(t)
        if t.upper() in self.symbols:
            return self.symbols[t.upper()]
        raise KeyError(t)

    def expr(self, text, pc, final):
        toks = re.findall(r"'[^']*'|[+-]|[^+\-\s]+", text.strip())
        if not toks:
            raise AsmError("empty expression")
        total, sign, want_value = 0, 1, True
        for tk in toks:
            if tk in ("+", "-"):
                if tk == "-":
                    sign = -sign
                want_value = True
                continue
            try:
                v = self.number(tk, pc)
            except KeyError:
                if final:
                    raise AsmError(f"undefined symbol '{tk}'")
                v = 0
            total += sign * v
            sign, want_value = 1, False
        if want_value:
            raise AsmError("expression ends with an operator")
        return total

    def reg(self, tok):
        r = tok.strip().upper()
        if r not in REG:
            raise AsmError(f"bad register '{tok}'")
        return REG[r]

    def encode(self, mnem, ops, pc, final):
        m = mnem.upper()
        if m in IMPLIED:
            self.need(m, ops, 0)
            return [IMPLIED[m]]
        if m == "MOV":
            self.need(m, ops, 2)
            d, s = self.reg(ops[0]), self.reg(ops[1])
            if d == 6 and s == 6:
                raise AsmError("MOV M,M is HLT; write HLT")
            return [0x40 | d << 3 | s]
        if m == "MVI":
            self.need(m, ops, 2)
            return [0x06 | self.reg(ops[0]) << 3, self.byte(ops[1], pc, final)]
        if m == "LXI":
            self.need(m, ops, 2)
            v = self.word(ops[1], pc, final)
            return [0x01 | self.rp(ops[0], RP) << 4, v & 0xFF, v >> 8]
        if m in ("INX", "DCX", "DAD"):
            self.need(m, ops, 1)
            base = {"INX": 0x03, "DCX": 0x0B, "DAD": 0x09}[m]
            return [base | self.rp(ops[0], RP) << 4]
        if m in ("INR", "DCR"):
            self.need(m, ops, 1)
            return [(0x04 if m == "INR" else 0x05) | self.reg(ops[0]) << 3]
        if m in ALU_REG:
            self.need(m, ops, 1)
            return [ALU_REG[m] | self.reg(ops[0])]
        if m in ALU_IMM:
            self.need(m, ops, 1)
            return [ALU_IMM[m], self.byte(ops[0], pc, final)]
        if m in JUMPS:
            self.need(m, ops, 1)
            v = self.word(ops[0], pc, final)
            return [JUMPS[m], v & 0xFF, v >> 8]
        if m in DIRECT16:
            self.need(m, ops, 1)
            v = self.word(ops[0], pc, final)
            return [DIRECT16[m], v & 0xFF, v >> 8]
        if m in IO:
            self.need(m, ops, 1)
            return [IO[m], self.byte(ops[0], pc, final)]
        if m in ("LDAX", "STAX"):
            self.need(m, ops, 1)
            rp = ops[0].strip().upper()
            if rp not in ("B", "D"):
                raise AsmError(f"{m} needs B or D")
            return [(0x0A if m == "LDAX" else 0x02) | RP[rp] << 4]
        if m in ("PUSH", "POP"):
            self.need(m, ops, 1)
            return [(0xC5 if m == "PUSH" else 0xC1) | self.rp(ops[0], RP_STACK) << 4]
        raise AsmError(f"unknown mnemonic '{mnem}'")

    @staticmethod
    def need(m, ops, n):
        if len(ops) != n:
            raise AsmError(f"{m} needs {n} operand(s)")

    def rp(self, tok, table):
        t = tok.strip().upper()
        if t not in table:
            raise AsmError(f"bad register pair '{tok}'")
        return table[t]

    def byte(self, tok, pc, final):
        v = self.expr(tok, pc, final)
        if final and not -128 <= v <= 255:
            raise AsmError(f"byte value out of range: {tok} = {v}")
        return v & 0xFF

    def word(self, tok, pc, final):
        v = self.expr(tok, pc, final)
        if final and not 0 <= v <= 0xFFFF:
            raise AsmError(f"word value out of range: {tok} = {v}")
        return v & 0xFFFF

    def run(self, source):
        for final in (False, True):
            pc = 0
            self.mem = {}
            self.listing = []
            for lineno, raw in enumerate(source.splitlines(), 1):
                try:
                    pc = self.line(raw, pc, final)
                except AsmError as e:
                    raise AsmError(f"line {lineno}: {e}: {raw.strip()}")
        return self.mem

    def line(self, raw, pc, final):
        text = self.strip_comment(raw).strip()
        if not text:
            if final:
                self.listing.append(("", [], raw))
            return pc
        label = None
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*):\s*(.*)$", text)
        if m:
            label, text = m.group(1).upper(), m.group(2).strip()
            if label in self.fixed:
                raise AsmError(f"label '{label}' collides with a -D define")
            self.symbols[label] = pc
        m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)\s+EQU\s+(.*)$", text, re.I)
        if m:
            name = m.group(1).upper()
            if name not in self.fixed:
                self.symbols[name] = self.expr(m.group(2), pc, final)
            if final:
                self.listing.append((f"{self.symbols[name]:04X}", [], raw))
            return pc
        if not text:
            if final:
                self.listing.append((f"{pc:04X}", [], raw))
            return pc
        parts = text.split(None, 1)
        mnem = parts[0]
        ops = split_operands(parts[1]) if len(parts) > 1 else []
        mu = mnem.upper()
        if mu == "ORG":
            pc = self.expr(ops[0], pc, True)
            if final:
                self.listing.append((f"{pc:04X}", [], raw))
            return pc
        if mu in ("DB", "DW"):
            data = []
            for op in ops:
                if len(op) >= 2 and op[0] == '"' and op[-1] == '"':
                    data += [ord(c) for c in op[1:-1]]
                elif mu == "DB":
                    data.append(self.byte(op, pc, final))
                else:
                    v = self.word(op, pc, final)
                    data += [v & 0xFF, v >> 8]
        else:
            data = self.encode(mnem, ops, pc, final)
        if final:
            for i, b in enumerate(data):
                if pc + i in self.mem:
                    raise AsmError(f"address {pc + i:04X} written twice")
                self.mem[pc + i] = b
            self.listing.append((f"{pc:04X}", data, raw))
        return pc + len(data)

    @staticmethod
    def strip_comment(raw):
        quote = None
        for i, ch in enumerate(raw):
            if quote:
                if ch == quote:
                    quote = None
            elif ch in "'\"":
                quote = ch
            elif ch == ";":
                return raw[:i]
        return raw

    def listing_text(self):
        out = []
        for addr, data, raw in self.listing:
            hexs = " ".join(f"{b:02X}" for b in data[:4])
            more = " ..." if len(data) > 4 else ""
            out.append(f"{addr:4s}  {hexs + more:<16s}  {raw.rstrip()}")
        return "\n".join(out) + "\n"


def image_bytes(mem, size, fill):
    if not mem:
        raise AsmError("empty program")
    if max(mem) >= size:
        raise AsmError(f"image needs {max(mem) + 1} bytes, ROM size is {size}")
    return [mem.get(i, fill) for i in range(size)]


def intel_hex(mem, rec_len=16, entry=0):
    lines = []
    addrs = sorted(mem)
    i = 0
    while i < len(addrs):
        start = addrs[i]
        chunk = [mem[start]]
        j = i + 1
        while j < len(addrs) and addrs[j] == addrs[j - 1] + 1 and len(chunk) < rec_len:
            chunk.append(mem[addrs[j]])
            j += 1
        lines.append(hex_record(start, 0, chunk))
        i = j
    lines.append(hex_record(entry, 1, []))
    return lines


def hex_record(addr, rtype, data):
    body = [len(data), addr >> 8, addr & 0xFF, rtype] + list(data)
    csum = (-sum(body)) & 0xFF
    return ":" + "".join(f"{b:02X}" for b in body) + f"{csum:02X}"


def vhdl_image_package(pkg, image, source_name, fill):
    size = len(image)
    lines = [
        "-------------------------------------------------------------------------------",
        f"-- {pkg}.vhdl - GENERATED by s100-bus-client-fpga/bootrom/build_bootrom.py from",
        f"-- {source_name}. Do not edit by hand.",
        "-------------------------------------------------------------------------------",
        "library ieee;",
        "use ieee.std_logic_1164.all;",
        "",
        f"package {pkg} is",
        f"  constant BOOTROM_SIZE   : natural := {size};",
        f"  constant BOOTROM_LENGTH : natural := {len(image) - trailing_fill(image, fill)};",
        f"  constant BOOTROM_SUM    : natural := {sum(image)};  -- sum of all {size} bytes",
        f"  constant BOOTROM_XOR    : natural := {xor_all(image)};",
        "  type bootrom_t is array (0 to BOOTROM_SIZE - 1) of std_logic_vector(7 downto 0);",
        "  constant BOOTROM_IMAGE : bootrom_t := (",
    ]
    for i in range(0, size, 8):
        row = ", ".join(f'x"{b:02X}"' for b in image[i:i + 8])
        end = "," if i + 8 < size else ""
        lines.append(f"    {row}{end}")
    lines += ["  );", f"end package {pkg};", ""]
    return "\n".join(lines)


def trailing_fill(image, fill):
    n = 0
    while n < len(image) and image[-1 - n] == fill:
        n += 1
    return n


def xor_all(image):
    r = 0
    for b in image:
        r ^= b
    return r


def vhdl_hex_package(pkg, const, hex_lines, source_name):
    lines = [
        "-------------------------------------------------------------------------------",
        f"-- {pkg}.vhdl - GENERATED from {source_name} by asm8080.py. Do not edit by hand.",
        "-------------------------------------------------------------------------------",
        f"package {pkg} is",
        f"  constant {const} : string :=",
    ]
    for i, l in enumerate(hex_lines):
        lines.append(f'    "{l}" & LF' + (" &" if i + 1 < len(hex_lines) else ";"))
    lines += [f"end package {pkg};", ""]
    return "\n".join(lines)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("source")
    ap.add_argument("-D", "--define", action="append", default=[], metavar="NAME=VALUE")
    ap.add_argument("--lst", help="write a listing file")
    ap.add_argument("--hex", help="write an Intel hex file")
    ap.add_argument("--entry", default="0", help="start address for the Intel hex EOF record")
    ap.add_argument("--image-vhdl", help="write a VHDL package with a fixed-size ROM image")
    ap.add_argument("--pkg", default="bootrom_image_pkg")
    ap.add_argument("--size", type=lambda s: int(s, 0), default=256)
    ap.add_argument("--fill", type=lambda s: int(s, 0), default=0x76, help="fill byte (76h = HLT)")
    ap.add_argument("--hex-vhdl", help="write a VHDL package with the Intel hex text as a string constant")
    ap.add_argument("--const", default="HEX_TEXT")
    args = ap.parse_args(argv)

    defines = {}
    for d in args.define:
        k, v = d.split("=", 1)
        defines[k.upper()] = int(v, 0)
    asm = Assembler(defines)
    try:
        with open(args.source, encoding="utf-8") as f:
            mem = asm.run(f.read())
    except AsmError as e:
        print(f"asm8080: {args.source}: {e}", file=sys.stderr)
        return 1
    name = args.source.replace("\\", "/").split("/")[-1]
    if args.lst:
        with open(args.lst, "w", encoding="utf-8") as f:
            f.write(asm.listing_text())
    entry = int(args.entry, 0) if args.entry.lower() != "0" else 0
    if args.hex or args.hex_vhdl:
        hex_lines = intel_hex(mem, entry=entry)
        if args.hex:
            with open(args.hex, "w", encoding="ascii") as f:
                f.write("\n".join(hex_lines) + "\n")
        if args.hex_vhdl:
            with open(args.hex_vhdl, "w", encoding="ascii") as f:
                f.write(vhdl_hex_package(args.pkg, args.const, hex_lines, name))
    if args.image_vhdl:
        try:
            img = image_bytes(mem, args.size, args.fill)
        except AsmError as e:
            print(f"asm8080: {e}", file=sys.stderr)
            return 1
        with open(args.image_vhdl, "w", encoding="ascii") as f:
            f.write(vhdl_image_package(args.pkg, img, name, args.fill))
    return 0


if __name__ == "__main__":
    sys.exit(main())
