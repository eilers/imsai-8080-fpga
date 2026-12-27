"""Tiny KiCad 10 schematic writer: embeds library symbols, places parts, emits wire stubs + labels.

Only used by gen_schematic.py. All geometry is computed from the standard KiCad symbol
libraries, so pin positions are never typed by hand.
"""
import math
import uuid as _uuid

from sexpr import dumps, find, find_all, Str
from symlib import flat_symbol, pins


_NS = _uuid.UUID('6f1d2b0c-5a1e-4c0e-9d55-0a8a5c8d4f01')
_counter = [0]


def uid():
    """deterministic UUIDs so that regenerating the schematic gives a stable git diff"""
    _counter[0] += 1
    return str(_uuid.uuid5(_NS, str(_counter[0])))


def fmt(v):
    s = ('%.4f' % v).rstrip('0').rstrip('.')
    return '0' if s in ('-0', '') else s


def q(s):
    return '"' + str(s).replace('\\', '\\\\').replace('"', '\\"') + '"'


class Placed:
    def __init__(self, ref, libid, x, y, rot, pinpos):
        self.ref, self.libid, self.x, self.y, self.rot = ref, libid, x, y, rot
        self.pinpos = pinpos  # number -> (x, y, outward_dir)

    def pin(self, num):
        return self.pinpos[str(num)]


class Schematic:
    def __init__(self, project, title, date, rev, paper='A2', comments=()):
        self.project = project
        self.root = uid()
        self.title, self.date, self.rev, self.paper = title, date, rev, paper
        self.comments = comments
        self.libsyms = {}   # libid -> node
        self.items = []     # text chunks
        self.parts = {}     # ref -> Placed
        self.meta = {}      # ref -> dict
        self.conns = {}     # (round x, round y) -> list of labels (for debugging)

    # ---------------------------------------------------------------- library
    def _embed(self, libid):
        if libid in self.libsyms:
            return
        lib, name = libid.split(':')
        node = flat_symbol(lib, name)
        node[1] = Str(libid)
        self.libsyms[libid] = node

    def _pinmap(self, libid):
        lib, name = libid.split(':')
        return pins(flat_symbol(lib, name))

    # ---------------------------------------------------------------- geometry
    @staticmethod
    def _xf(px, py, rot):
        a = math.radians(rot)
        c, s = round(math.cos(a)), round(math.sin(a))
        return px * c - py * s, px * s + py * c

    # ---------------------------------------------------------------- parts
    def place(self, libid, ref, value, footprint, x, y, rot=0, dnp=False, fields=None,
              ref_at=None, val_at=None, hide_ref=False, hide_val=False, datasheet='',
              in_bom=True, on_board=True, in_pos_files=True, unit=1):
        self._embed(libid)
        pm = self._pinmap(libid)
        pinpos = {}
        for num, lst in pm.items():
            p = lst[0]
            rx, ry = self._xf(p['x'], p['y'], rot)
            ox, oy = self._xf(math.cos(math.radians(p['angle'] + 180)), math.sin(math.radians(p['angle'] + 180)), rot)
            dx, dy = round(ox), -round(oy)
            pinpos[num] = (round(x + rx, 4), round(y - ry, 4), (dx, dy))
        pl = Placed(ref, libid, x, y, rot, pinpos)
        self.parts[ref] = pl
        self.meta[ref] = dict(value=value, footprint=footprint, dnp=dnp, fields=fields or {})
        ref_at = ref_at or (x + 2.54, y - 2.54)
        val_at = val_at or (x + 2.54, y + 2.54)

        def prop(name, val, at, hide=False, just='left'):
            h = '\n\t\t\t(hide yes)' if hide else ''
            return ('\t\t(property %s %s\n\t\t\t(at %s %s 0)%s\n\t\t\t(show_name no)\n\t\t\t(do_not_autoplace no)\n'
                    '\t\t\t(effects\n\t\t\t\t(font\n\t\t\t\t\t(size 1.27 1.27)\n\t\t\t\t)\n\t\t\t\t(justify %s)\n\t\t\t)\n\t\t)\n'
                    % (q(name), q(val), fmt(at[0]), fmt(at[1]), h, just))

        txt = '\t(symbol\n\t\t(lib_id %s)\n\t\t(at %s %s %d)\n\t\t(unit %d)\n\t\t(body_style 1)\n' % (
            q(libid), fmt(x), fmt(y), rot, unit)
        txt += '\t\t(exclude_from_sim no)\n\t\t(in_bom %s)\n\t\t(on_board %s)\n\t\t(in_pos_files %s)\n\t\t(dnp %s)\n\t\t(uuid %s)\n' % (
            'yes' if in_bom else 'no', 'yes' if on_board else 'no',
            'yes' if in_pos_files else 'no', 'yes' if dnp else 'no', q(self._symuuid(ref)))
        txt += prop('Reference', ref, ref_at, hide_ref)
        txt += prop('Value', value, val_at, hide_val)
        txt += prop('Footprint', footprint, (x, y), True)
        txt += prop('Datasheet', datasheet, (x, y), True)
        txt += prop('Description', '', (x, y), True)
        for k, v in (fields or {}).items():
            txt += prop(k, v, (x, y), True)
        for num in sorted(pm.keys(), key=lambda n: (len(n), n)):
            txt += '\t\t(pin %s\n\t\t\t(uuid %s)\n\t\t)\n' % (q(num), q(uid()))
        txt += '\t\t(instances\n\t\t\t(project %s\n\t\t\t\t(path %s\n\t\t\t\t\t(reference %s)\n\t\t\t\t\t(unit %d)\n\t\t\t\t)\n\t\t\t)\n\t\t)\n\t)\n' % (
            q(self.project), q('/' + self.root), q(ref), unit)
        self.items.append(txt)
        return pl

    _uuids = {}

    def _symuuid(self, ref):
        return self._uuids.setdefault(ref, uid())

    def symbol_uuids(self):
        return dict(self._uuids)

    # ---------------------------------------------------------------- wires, labels
    def wire(self, x1, y1, x2, y2):
        self.items.append('\t(wire\n\t\t(pts\n\t\t\t(xy %s %s)\n\t\t\t(xy %s %s)\n\t\t)\n\t\t(stroke\n\t\t\t(width 0)\n\t\t\t(type default)\n\t\t)\n\t\t(uuid %s)\n\t)\n'
                          % (fmt(x1), fmt(y1), fmt(x2), fmt(y2), q(uid())))

    def junction(self, x, y):
        self.items.append('\t(junction\n\t\t(at %s %s)\n\t\t(diameter 0)\n\t\t(color 0 0 0 0)\n\t\t(uuid %s)\n\t)\n' % (fmt(x), fmt(y), q(uid())))

    def no_connect(self, x, y):
        self.items.append('\t(no_connect\n\t\t(at %s %s)\n\t\t(uuid %s)\n\t)\n' % (fmt(x), fmt(y), q(uid())))

    def label(self, net, x, y, direction):
        """Global label (net names stay free of the sheet-path prefix, like on the other boards)."""
        ang = {(1, 0): 0, (0, -1): 90, (-1, 0): 180, (0, 1): 270}[direction]
        just = 'left' if ang in (0, 90) else 'right'
        self.items.append(
            '\t(global_label %s\n\t\t(shape bidirectional)\n\t\t(at %s %s %d)\n\t\t(fields_autoplaced yes)\n'
            '\t\t(effects\n\t\t\t(font\n\t\t\t\t(size 1.27 1.27)\n\t\t\t)\n\t\t\t(justify %s)\n\t\t)\n\t\t(uuid %s)\n'
            '\t\t(property "Intersheetrefs" "${INTERSHEET_REFS}"\n\t\t\t(at %s %s 0)\n\t\t\t(hide yes)\n\t\t\t(show_name no)\n'
            '\t\t\t(do_not_autoplace no)\n\t\t\t(effects\n\t\t\t\t(font\n\t\t\t\t\t(size 1.27 1.27)\n\t\t\t\t)\n\t\t\t\t(justify %s)\n\t\t\t)\n\t\t)\n\t)\n'
            % (q(net), fmt(x), fmt(y), ang, just, q(uid()), fmt(x), fmt(y), just))

    def text(self, s, x, y, size=1.27, bold=False, just='left bottom'):
        b = '\n\t\t\t\t(bold yes)' if bold else ''
        self.items.append('\t(text %s\n\t\t(exclude_from_sim no)\n\t\t(at %s %s 0)\n\t\t(effects\n\t\t\t(font\n\t\t\t\t(size %s %s)%s\n\t\t\t)\n\t\t\t(justify %s)\n\t\t)\n\t\t(uuid %s)\n\t)\n'
                          % (q(s), fmt(x), fmt(y), fmt(size), fmt(size), b, just, q(uid())))

    def box(self, x1, y1, x2, y2):
        self.items.append('\t(rectangle\n\t\t(start %s %s)\n\t\t(end %s %s)\n\t\t(stroke\n\t\t\t(width 0.1524)\n\t\t\t(type dash)\n\t\t)\n\t\t(fill\n\t\t\t(type none)\n\t\t)\n\t\t(uuid %s)\n\t)\n'
                          % (fmt(x1), fmt(y1), fmt(x2), fmt(y2), q(uid())))

    # ---------------------------------------------------------------- connections
    def connect(self, ref, pinnum, net, stub=2.54, power=None):
        """Wire stub from the pin end plus a net label (or power symbol / no-connect)."""
        x, y, (dx, dy) = self.parts[ref].pin(pinnum)
        if net is None:
            self.no_connect(x, y)
            return
        ex, ey = x + dx * stub, y + dy * stub
        if net in ('0V', '+3V3_J5'):
            self.wire(x, y, ex, ey)
            self._power(net, ex, ey, (dx, dy))
            return
        self.wire(x, y, ex, ey)
        self.label(net, ex, ey, (dx, dy))

    def _power(self, net, x, y, outward):
        self._powercount = getattr(self, '_powercount', 0) + 1
        ref = '#PWR%03d' % self._powercount
        if net == '0V':
            libid, rot = 'power:GND', 0
            at = (x, y)
        else:
            libid, rot = 'power:+3V3', 0
            at = (x, y)
        self._embed(libid)
        # GND symbol hangs down from its pin, +3V3 rises up from its pin.
        txt = '\t(symbol\n\t\t(lib_id %s)\n\t\t(at %s %s 0)\n\t\t(unit 1)\n\t\t(body_style 1)\n\t\t(exclude_from_sim no)\n\t\t(in_bom no)\n\t\t(on_board no)\n\t\t(in_pos_files no)\n\t\t(dnp no)\n\t\t(uuid %s)\n' % (
            q(libid), fmt(at[0]), fmt(at[1]), q(uid()))
        vy = at[1] + (3.81 if net == '0V' else -3.81)
        for name, val, pos, hide in (('Reference', ref, (at[0], at[1] + (-1.27 if net != '0V' else 1.27)), True),
                                     ('Value', net, (at[0], vy), False),
                                     ('Footprint', '', at, True), ('Datasheet', '', at, True), ('Description', '', at, True)):
            h = '\n\t\t\t(hide yes)' if hide else ''
            txt += ('\t\t(property %s %s\n\t\t\t(at %s %s 0)%s\n\t\t\t(show_name no)\n\t\t\t(do_not_autoplace no)\n'
                    '\t\t\t(effects\n\t\t\t\t(font\n\t\t\t\t\t(size 1.27 1.27)\n\t\t\t\t)\n\t\t\t)\n\t\t)\n'
                    % (q(name), q(val), fmt(pos[0]), fmt(pos[1]), h))
        txt += '\t\t(pin "1"\n\t\t\t(uuid %s)\n\t\t)\n' % q(uid())
        txt += '\t\t(instances\n\t\t\t(project %s\n\t\t\t\t(path %s\n\t\t\t\t\t(reference %s)\n\t\t\t\t\t(unit 1)\n\t\t\t\t)\n\t\t\t)\n\t\t)\n\t)\n' % (
            q(self.project), q('/' + self.root), q(ref))
        self.items.append(txt)

    def pwr_flag(self, x, y, net):
        """PWR_FLAG whose pin sits at (x, y); net label placed on a short stub."""
        self._powercount = getattr(self, '_powercount', 0) + 1
        ref = '#FLG%03d' % self._powercount
        self._embed('power:PWR_FLAG')
        txt = '\t(symbol\n\t\t(lib_id "power:PWR_FLAG")\n\t\t(at %s %s 0)\n\t\t(unit 1)\n\t\t(body_style 1)\n\t\t(exclude_from_sim no)\n\t\t(in_bom no)\n\t\t(on_board no)\n\t\t(in_pos_files no)\n\t\t(dnp no)\n\t\t(uuid %s)\n' % (
            fmt(x), fmt(y), q(uid()))
        for name, val, pos, hide in (('Reference', ref, (x, y - 3.81), True), ('Value', 'PWR_FLAG', (x, y + 2.54), False),
                                     ('Footprint', '', (x, y), True), ('Datasheet', '~', (x, y), True), ('Description', '', (x, y), True)):
            h = '\n\t\t\t(hide yes)' if hide else ''
            txt += ('\t\t(property %s %s\n\t\t\t(at %s %s 0)%s\n\t\t\t(show_name no)\n\t\t\t(do_not_autoplace no)\n'
                    '\t\t\t(effects\n\t\t\t\t(font\n\t\t\t\t\t(size 1.27 1.27)\n\t\t\t\t)\n\t\t\t)\n\t\t)\n'
                    % (q(name), q(val), fmt(pos[0]), fmt(pos[1]), h))
        txt += '\t\t(pin "1"\n\t\t\t(uuid %s)\n\t\t)\n' % q(uid())
        txt += '\t\t(instances\n\t\t\t(project %s\n\t\t\t\t(path %s\n\t\t\t\t\t(reference %s)\n\t\t\t\t\t(unit 1)\n\t\t\t\t)\n\t\t\t)\n\t\t)\n\t)\n' % (
            q(self.project), q('/' + self.root), q(ref))
        self.items.append(txt)
        # PWR_FLAG pin points up (body above the pin at its origin): attach net below it.
        self.wire(x, y, x, y + 2.54)
        if net in ('0V', '+3V3_J5'):
            self._power(net, x, y + 2.54, (0, 1))
        else:
            self.label(net, x, y + 2.54, (0, 1))

    # ---------------------------------------------------------------- output
    def render(self):
        out = '(kicad_sch\n\t(version 20260306)\n\t(generator "eeschema")\n\t(generator_version "10.0")\n'
        out += '\t(uuid %s)\n\t(paper %s)\n' % (q(self.root), q(self.paper))
        out += '\t(title_block\n\t\t(title %s)\n\t\t(date %s)\n\t\t(rev %s)\n' % (q(self.title), q(self.date), q(self.rev))
        for i, c in enumerate(self.comments, 1):
            out += '\t\t(comment %d %s)\n' % (i, q(c))
        out += '\t)\n\t(lib_symbols\n'
        for libid in sorted(self.libsyms):
            out += '\t\t' + dumps(self.libsyms[libid], 2) + '\n'
        out += '\t)\n'
        out += ''.join(self.items)
        out += '\t(sheet_instances\n\t\t(path "/"\n\t\t\t(page "1")\n\t\t)\n\t)\n\t(embedded_fonts no)\n)\n'
        return out
