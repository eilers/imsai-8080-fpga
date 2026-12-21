#!/usr/bin/env python3
"""After routing: connect isolated 0V pads, add stitching vias, place reference texts, fill zones."""
import json
import math
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(__file__))
import pcbnew  # noqa: E402
from pcblib import MM, ORG, mm, P  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
PCB = os.path.abspath(os.path.join(HERE, '..', 's100-j5-serial-adapter.kicad_pcb'))
W, H = 90.0, 60.0
VIA_D, VIA_DRILL, CLR = 0.8, 0.4, 0.25


def rel(v):
    return (v.x / MM - ORG[0], v.y / MM - ORG[1])


def all_items(board):
    for t in board.GetTracks():
        yield t
    for fp in board.GetFootprints():
        for p in fp.Pads():
            yield p


def point_ok(board, pt, net, radius, clearance=CLR, ignore=(), layer=None):
    """True if a copper disc of `radius` at pt keeps `clearance` to every item of another net."""
    for it in all_items(board):
        if it in ignore:
            continue
        if it.GetNetCode() == net and it.GetClass() != 'PAD':
            continue
        if it.GetNetCode() == net and it.GetClass() == 'PAD':
            continue
        if layer is not None and it.GetClass() in ('PCB_TRACK', 'PAD') and not it.IsOnLayer(layer):
            continue
        if it.HitTest(pt, mm(radius + clearance)):
            return False
    return True


def near_edge_ok(x, y, margin=1.0):
    if x < margin or x > W - margin or y < margin or y > H - margin:
        return False
    for cx, cy in ((3.0, 3.0), (W - 3.0, 3.0), (3.0, H - 3.0), (W - 3.0, H - 3.0)):
        if (x < 3.0 and y < 3.0 and math.hypot(x - cx, y - cy) > 3.0 - margin + 0.0):
            return False
    return True


def hole_ok(board, x, y, margin=1.0):
    """keep away from mounting holes and other drills"""
    for fp in board.GetFootprints():
        for p in fp.Pads():
            if p.GetDrillSizeX() > 0:
                px, py = rel(p.GetPosition())
                if math.hypot(px - x, py - y) < p.GetDrillSizeX() / MM / 2 + VIA_DRILL / 2 + 0.6:
                    return False
    return True


def seg_ok(board, a, b, net, width, clearance=CLR, ignore=(), layer=None):
    n = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.1))
    for i in range(n + 1):
        t = i / n
        pt = P(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
        if not point_ok(board, pt, net, width / 2, clearance, ignore, layer):
            return False
    return True


def add_via(board, x, y, net):
    v = pcbnew.PCB_VIA(board)
    v.SetPosition(P(x, y))
    v.SetViaType(pcbnew.VIATYPE_THROUGH)
    v.SetWidth(pcbnew.F_Cu, mm(VIA_D))
    v.SetWidth(pcbnew.B_Cu, mm(VIA_D))
    v.SetDrill(mm(VIA_DRILL))
    v.SetLayerPair(pcbnew.F_Cu, pcbnew.B_Cu)
    v.SetNet(net)
    board.Add(v)
    return v


def add_track(board, a, b, net, layer, width=0.25):
    t = pcbnew.PCB_TRACK(board)
    t.SetStart(P(*a))
    t.SetEnd(P(*b))
    t.SetWidth(mm(width))
    t.SetLayer(layer)
    t.SetNet(net)
    board.Add(t)
    return t


def fill(board):
    pcbnew.ZONE_FILLER(board).Fill(board.Zones())


def drc(tag):
    out = '/tmp/drc_%s.json' % tag
    subprocess.run(['kicad-cli', 'pcb', 'drc', '--all-track-errors', '--severity-all', '--format', 'json',
                    '--schematic-parity', '-o', out, PCB], capture_output=True, cwd=os.path.dirname(PCB))
    return json.load(open(out))


def pad_at(board, pos_mm):
    best = None
    for fp in board.GetFootprints():
        for p in fp.Pads():
            q = rel(p.GetPosition())
            d = math.hypot(q[0] - pos_mm[0], q[1] - pos_mm[1])
            if d < 0.05 and (best is None or d < best[0]):
                best = (d, p)
    return best[1] if best else None


def connect_gnd_pads(board, net, rounds=4):
    """Give 0V SMD pads that the pour does not reach a stub + via."""
    for r in range(rounds):
        board.Save(PCB)
        rep = drc('gnd%d' % r)
        todo = []
        for u in rep.get('unconnected_items', []):
            for it in u['items']:
                if '[0V]' in it['description'] and 'pad' in it['description'].lower():
                    todo.append((it['pos']['x'] - ORG[0], it['pos']['y'] - ORG[1]))
        if not todo:
            return
        seen = set()
        added = 0
        for pos in todo:
            key = (round(pos[0], 2), round(pos[1], 2))
            if key in seen:
                continue
            seen.add(key)
            pad = pad_at(board, pos)
            if pad is None:
                continue
            layers = [pcbnew.F_Cu, pcbnew.B_Cu] if pad.GetAttribute() != pcbnew.PAD_ATTRIB_SMD else [pad.GetLayer()]
            placed = False
            for layer in layers:
                for dist in (1.6, 1.9, 2.3, 2.8, 3.4, 4.2):
                    for ang in range(0, 360, 15):
                        x = pos[0] + dist * math.cos(math.radians(ang))
                        y = pos[1] + dist * math.sin(math.radians(ang))
                        if not near_edge_ok(x, y) or not hole_ok(board, x, y):
                            continue
                        if not point_ok(board, P(x, y), net.GetNetCode(), VIA_D / 2, CLR, ()):
                            continue
                        if not seg_ok(board, pos, (x, y), net.GetNetCode(), 0.25, CLR, (), layer):
                            continue
                        add_track(board, pos, (x, y), net, layer)
                        add_via(board, x, y, net)
                        placed = True
                        added += 1
                        break
                    if placed:
                        break
                if placed:
                    break
            if not placed:
                print('no room for a ground via at', pos)
        print('round', r, 'ground vias added', added)
        fill(board)


def island_graph(board, net):
    polys = {}
    for z in board.Zones():
        if z.GetNetCode() == net.GetNetCode():
            L = z.GetFirstLayer()
            polys[L] = z.GetFilledPolysList(L)
    nodes = [(L, i) for L, ps in polys.items() for i in range(ps.OutlineCount())]
    parent = {n: n for n in nodes}

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    def island_at(L, pt):
        ps = polys.get(L)
        if ps is None:
            return None
        for i in range(ps.OutlineCount()):
            if ps.Contains(pt, i):
                return (L, i)
        return None

    def touching(L, pos, r):
        hit = set()
        c = island_at(L, pos)
        if c:
            hit.add(c)
        for dr in (0.1, 0.3, 0.5):
            for k in range(24):
                a = math.radians(k * 15)
                q = pcbnew.VECTOR2I(int(pos.x + (r + dr) * MM * math.cos(a)), int(pos.y + (r + dr) * MM * math.sin(a)))
                c = island_at(L, q)
                if c:
                    hit.add(c)
        return hit

    links = []
    vias = []
    for t in board.GetTracks():
        if t.GetClass() == 'PCB_VIA' and t.GetNetCode() == net.GetNetCode():
            links.append((t.GetPosition(), VIA_D / 2, (pcbnew.F_Cu, pcbnew.B_Cu)))
            vias.append(t.GetPosition())
    for fp in board.GetFootprints():
        for p in fp.Pads():
            if p.GetNetCode() == net.GetNetCode():
                r = max(p.GetSizeX(), p.GetSizeY()) / MM / 2
                if p.GetAttribute() == pcbnew.PAD_ATTRIB_PTH:
                    links.append((p.GetPosition(), r, (pcbnew.F_Cu, pcbnew.B_Cu)))
                else:
                    links.append((p.GetPosition(), r, (p.GetLayer(),)))
    for k, pos in enumerate(vias):
        parent[('via', pos.x, pos.y)] = ('via', pos.x, pos.y)
    for pos, r, layers in links:
        group = set()
        for L in layers:
            group |= touching(L, pos, r)
        if ('via', pos.x, pos.y) in parent:
            group.add(('via', pos.x, pos.y))
        group = list(group)
        for g in group[1:]:
            parent[find(g)] = find(group[0])
    for t in board.GetTracks():
        if t.GetClass() == 'PCB_TRACK' and t.GetNetCode() == net.GetNetCode():
            group = set()
            for q in (t.GetStart(), t.GetEnd()):
                group |= touching(t.GetLayer(), q, t.GetWidth() / MM / 2)
                for v in vias:
                    if math.hypot(v.x - q.x, v.y - q.y) < 0.05 * MM:
                        group.add(('via', v.x, v.y))
            group = list(group)
            for g in group[1:]:
                parent[find(g)] = find(group[0])
    return polys, nodes, find, island_at


def has_ground_track(board, net, pos):
    for t in board.GetTracks():
        if t.GetClass() == 'PCB_TRACK' and t.GetNetCode() == net.GetNetCode():
            for q in (t.GetStart(), t.GetEnd()):
                if math.hypot(q.x - pos.x, q.y - pos.y) < 0.05 * MM:
                    return True
    return False


def bridge_islands(board, net, max_len=14.0, step=0.5):
    """Last resort for a pour island that no single via can reach (the other layer has no pour there):
    two vias, one inside the island and one in the main pour of the same layer, joined by a 0V track on the
    other layer. Only used when heal_islands reports an unresolved island."""
    total = 0
    for rnd in range(6):
        fill(board)
        polys, nodes, find, island_at = island_graph(board, net)
        size = {}
        for n in nodes:
            size[find(n)] = size.get(find(n), 0) + polys[n[0]].COutline(n[1]).Area()
        main = max(size, key=size.get)
        stray = [n for n in nodes if find(n) != main]
        if not stray:
            break
        done = set()
        added = 0
        for n in stray:
            if find(n) in done:
                continue
            L, i = n
            Lo = pcbnew.B_Cu if L == pcbnew.F_Cu else pcbnew.F_Cu
            ps = polys[L]

            def candidates(node_ok, bb):
                out = []
                y = bb.GetTop() / MM
                while y <= bb.GetBottom() / MM:
                    x = bb.GetLeft() / MM
                    while x <= bb.GetRight() / MM:
                        pt = pcbnew.VECTOR2I(mm(x), mm(y))
                        rx, ry = x - ORG[0], y - ORG[1]
                        if near_edge_ok(rx, ry, 1.0) and hole_ok(board, rx, ry):
                            c = island_at(L, pt)
                            if c is not None and node_ok(c) and ps.Contains(pt, c[1]) and \
                               point_ok(board, pt, net.GetNetCode(), VIA_D / 2, 0.3, ()):
                                out.append((rx, ry))
                        x += step
                    y += step
                return out

            bb = ps.COutline(i).BBox()
            inner = candidates(lambda c: c == n, bb)
            if not inner:
                continue
            bm = pcbnew.BOX2I(bb.GetPosition(), bb.GetSize())
            bm.Inflate(mm(max_len))
            outer = candidates(lambda c: find(c) == main, bm)
            pairs = sorted(((math.hypot(a[0] - b[0], a[1] - b[1]), a, b) for a in inner for b in outer))
            for d, a, b in pairs[:4000]:
                if d > max_len:
                    break
                if seg_ok(board, a, b, net.GetNetCode(), 0.25, 0.3, (), Lo):
                    add_via(board, a[0], a[1], net)
                    add_via(board, b[0], b[1], net)
                    add_track(board, a, b, net, Lo)
                    done.add(find(n))
                    added += 1
                    total += 1
                    break
        if not added:
            break
    print('bridged islands:', total)
    return total


def heal_islands(board, net, rounds=8):
    """Add vias so that all pour islands on both layers form one connected ground network."""
    for r in range(rounds):
        fill(board)
        polys, nodes, find, island_at = island_graph(board, net)
        size = {}
        for n in nodes:
            size[find(n)] = size.get(find(n), 0) + polys[n[0]].COutline(n[1]).Area()
        main = max(size, key=size.get)
        stray = [n for n in nodes if find(n) != main]
        stray_roots = {find(n) for n in stray}
        if not stray:
            print('ground pour: one connected network on both layers')
            return
        added = 0
        done = set()
        for n in stray:
            root = find(n)
            if root in done:
                continue
            L, i = n
            Lo = pcbnew.B_Cu if L == pcbnew.F_Cu else pcbnew.F_Cu
            ps = polys[L]
            bb = ps.COutline(i).BBox()
            x0, y0, x1, y1 = bb.GetLeft() / MM, bb.GetTop() / MM, bb.GetRight() / MM, bb.GetBottom() / MM
            found = None
            y = y0
            while y <= y1 and not found:
                x = x0
                while x <= x1 and not found:
                    pt = pcbnew.VECTOR2I(mm(x), mm(y))
                    rx, ry = x - ORG[0], y - ORG[1]
                    if ps.Contains(pt, i) and near_edge_ok(rx, ry, 1.0) and hole_ok(board, rx, ry):
                        o = island_at(Lo, pt)
                        if o is not None and find(o) == main and \
                           point_ok(board, pt, net.GetNetCode(), VIA_D / 2, 0.3, ()):
                            found = (rx, ry)
                    x += 0.25
                y += 0.25
            if found:
                add_via(board, found[0], found[1], net)
                added += 1
                done.add(root)
        print('heal round', r, 'strays', len(stray_roots), 'vias added', added)
        if not added:
            for n in stray:
                bb = polys[n[0]].COutline(n[1]).BBox()
                print('  unresolved island on %s at x %.1f..%.1f y %.1f..%.1f' % (
                    pcbnew.LayerName(n[0]), bb.GetLeft() / MM - ORG[0], bb.GetRight() / MM - ORG[0],
                    bb.GetTop() / MM - ORG[1], bb.GetBottom() / MM - ORG[1]))
            return


def prune_vias(board, net):
    """remove 0V vias that do not touch the pour on both layers"""
    polys, nodes, find, island_at = island_graph(board, net)
    n = 0
    for t in list(board.GetTracks()):
        if t.GetClass() == 'PCB_VIA' and t.GetNetCode() == net.GetNetCode():
            pos = t.GetPosition()
            if (island_at(pcbnew.F_Cu, pos) is None or island_at(pcbnew.B_Cu, pos) is None) and \
                    not has_ground_track(board, net, pos):
                board.Remove(t)
                n += 1
    print('dangling ground vias removed:', n)
    return n


def stitch(board, net, pitch=5.0):
    n = 0
    y = 2.5
    row = 0
    while y < H - 1.5:
        x = 2.5 + (pitch / 2 if row % 2 else 0)
        while x < W - 1.5:
            if near_edge_ok(x, y, 1.4) and hole_ok(board, x, y) and \
               point_ok(board, P(x, y), net.GetNetCode(), VIA_D / 2, 0.3, ()):
                add_via(board, x, y, net)
                n += 1
            x += pitch
        y += pitch * 0.9
        row += 1
    print('stitching vias', n)


def rect_of(item):
    b = item.GetBoundingBox()
    return (b.GetLeft(), b.GetTop(), b.GetRight(), b.GetBottom())


def overlap(a, b, m=0):
    return a[0] < b[2] + m and b[0] < a[2] + m and a[1] < b[3] + m and b[1] < a[3] + m


def place_refs(board):
    """Move silkscreen reference designators to the nearest free spot (or to F.Fab when crowded)."""
    occ = []
    for fp in board.GetFootprints():
        for p in fp.Pads():
            occ.append(rect_of(p))
        for g in fp.GraphicalItems():
            if g.GetLayer() == pcbnew.F_SilkS:
                occ.append(rect_of(g))
    for t in board.Drawings():
        if t.GetLayer() == pcbnew.F_SilkS:
            occ.append(rect_of(t))
    for v in [t for t in board.GetTracks() if t.GetClass() == 'PCB_VIA']:
        occ.append(rect_of(v))
    m = mm(0.15)
    moved = fab = 0
    order = sorted(board.GetFootprints(), key=lambda f: f.GetReference())
    for fp in order:
        ref = fp.Reference()
        c = fp.GetCourtyard(pcbnew.F_CrtYd).BBox() if fp.GetCourtyard(pcbnew.F_CrtYd).OutlineCount() else fp.GetBoundingBox(False)
        big = c.GetWidth() > mm(8) or c.GetHeight() > mm(8)
        size = 1.0 if big else 0.8
        ref.SetTextSize(pcbnew.VECTOR2I(mm(size), mm(size)))
        ref.SetTextThickness(mm(0.15))
        ref.SetLayer(pcbnew.F_SilkS)
        ref.SetVisible(True)
        ref.SetTextAngleDegrees(0)
        ref.SetHorizJustify(pcbnew.GR_TEXT_H_ALIGN_CENTER)
        ref.SetVertJustify(pcbnew.GR_TEXT_V_ALIGN_CENTER)
        cx, cy = c.GetCenter().x, c.GetCenter().y
        hw, hh = c.GetWidth() / 2, c.GetHeight() / 2
        cands = []
        step = mm(0.5)
        for gap in (mm(0.2), mm(0.7), mm(1.3), mm(2.0)):
            for dx in range(-4, 5):
                cands.append((cx + dx * step, cy - hh - gap - mm(size) / 2))
                cands.append((cx + dx * step, cy + hh + gap + mm(size) / 2))
            for dy in range(-3, 4):
                cands.append((cx - hw - gap - mm(len(fp.GetReference()) * size * 0.45), cy + dy * step))
                cands.append((cx + hw + gap + mm(len(fp.GetReference()) * size * 0.45), cy + dy * step))
        placed = False
        for angle in (0, 90):
            ref.SetTextAngleDegrees(angle)
            for (x, y) in cands:
                ref.SetPosition(pcbnew.VECTOR2I(int(x), int(y)))
                r = rect_of(ref)
                px, py = (r[0] / MM - ORG[0], r[1] / MM - ORG[1])
                qx, qy = (r[2] / MM - ORG[0], r[3] / MM - ORG[1])
                if px < 0.8 or py < 0.8 or qx > W - 0.8 or qy > H - 0.8:
                    continue
                if any(overlap(r, o, m) for o in occ):
                    continue
                occ.append(r)
                placed = True
                moved += 1
                break
            if placed:
                break
        if not placed:
            ref.SetTextAngleDegrees(0)
            ref.SetLayer(pcbnew.F_Fab)
            ref.SetPosition(pcbnew.VECTOR2I(int(cx), int(cy)))
            fab += 1
    print('reference texts placed on silk: %d, moved to fab: %d' % (moved, fab))


def relax_thermals(board):
    """pads whose thermal relief is starved get a solid connection"""
    board.Save(PCB)
    rep = drc('thermal')
    n = 0
    for v in rep.get('violations', []):
        if v['type'] != 'starved_thermal':
            continue
        for it in v['items']:
            if 'pad' in it['description'].lower():
                pad = pad_at(board, (it['pos']['x'] - ORG[0], it['pos']['y'] - ORG[1]))
                if pad is not None:
                    pad.SetLocalZoneConnection(pcbnew.ZONE_CONNECTION_FULL)
                    n += 1
    print('starved thermals relaxed:', n)
    fill(board)


def main():
    board = pcbnew.LoadBoard(PCB)
    net0 = board.FindNet('0V')
    fill(board)
    stitch(board, net0)
    heal_islands(board, net0)
    connect_gnd_pads(board, net0)
    heal_islands(board, net0)
    if bridge_islands(board, net0):
        heal_islands(board, net0)
    fill(board)
    if prune_vias(board, net0):
        heal_islands(board, net0)
    place_refs(board)
    fill(board)
    relax_thermals(board)
    board.Save(PCB)
    print('saved')


if __name__ == '__main__':
    main()
