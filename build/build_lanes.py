"""Builds GR's lane map (r6/tweaks/GangRetaliation/lanes.yaml) from the game's own traffic lane network.

2026-12-11 (RedFalcon: "lets build a car spawn test then using the lane info"). Source, verified that day (see NOTES):
base\\worlds\\03_night_city\\sectors\\_generated\\traffic\\all.traffic_persistent (lanes: flags, width, speed...),
all.lane_polygons (each lane's 3D centre line, stored in its direction of travel) and all.lane_connections (which lane
leads into which, with the exit / entry distance along each), from the Phantom Liberty archives (archive/pc/ep1,
includes Dogtown). Flags: 16 = car lane (speed ~15). Every other lane is walkable: sidewalks / crossings (speed 1)
and the off-road paths (flags 40970 etc., speed 10, mostly > 10 m from any road).

2026-12-11 (RedFalcon: "if someone tries to follow them ... i'd like it to be somewhat realistic"): walk graph added,
so a Nemesis can walk home along sidewalks and crossings instead of straight across.

Output (TweakXL, read with TweakDBInterface). Records are split into blocks of <= 20000 floats; the game joins a
group's blocks back to back, and a record may run across a block boundary.
  GRLanes.version          Int32
  GRLanes.carBlocks        Int32, GRLanes.car_<k> array:Float: car lanes back to back: flags, pointCount, x, y, z...
                           (points thinned to within 0.5 m of the real line, kept in travel direction)
  GRLanes.walkNodeCount    Int32, GRLanes.walkNodeBlocks, GRLanes.walkNode_<k>: x, y, z per node
  GRLanes.walkAdjBlocks    Int32, GRLanes.walkAdj_<k>: per node in order: degree, then (neighbour, edge) pairs
  GRLanes.walkEdgeCount    Int32, GRLanes.walkEdgeBlocks, GRLanes.walkEdge_<k>: per edge: a, b, length,
                           interiorCount, then x, y, z per interior point (from a towards b, thinned to 1 m)

2026-12-30 (profiler: one lookup read every lane in the city, ~80 ms; a car raid froze the game 6 s): 50 m squares.
  GRLanes.gridCols / gridRows / gridCell / gridMinX / gridMinY   Int32, the squares, row by row from (minX, minY)
  GRLanes.carOff_<k>       per car lane: where it starts in the joined car_<k> data
  GRLanes.carCell_<k>      per square (+1): where its list starts in carCellLane
  GRLanes.carCellLane_<k>  lane numbers, ascending in each square; a lane is in every square it touches
  GRLanes.walkCell_<k>, GRLanes.walkCellNode_<k>   the same for the walk nodes
  GRLanes.walkComp_<k>     per node: which connected piece it belongs to

Never touches the game folder. WolvenKit.CLI is only given documented options (extract -o -r, convert serialize -o).
Run: python -I build/build_lanes.py            (extracts from the game archives)
     python -I build/build_lanes.py --json DIR (reuse an earlier convert-serialize output folder)
"""
import json
import math
import subprocess
import sys
import tempfile
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
MOD = HERE.parent
ROOT = MOD.parent.parent
CLI = ROOT / "Tools" / "WolvenKit.Console-10.0.0-beta.1" / "WolvenKit.CLI.exe"
GAME = Path(r"H:\SteamLibrary\steamapps\common\Cyberpunk 2077")
EP1 = GAME / "archive" / "pc" / "ep1"
OUT = MOD / "r6" / "tweaks" / "GangRetaliation" / "lanes.yaml"
REGEX = r"03_night_city.sectors._generated.traffic.all\.(traffic_persistent|lane_polygons|lane_connections)$"
CAR = 16
TOLERANCE = 0.5
WALK_TOLERANCE = 1.0
CUT_MERGE = 2.0      # cuts on one lane closer than this become one node
GAP_JOIN = 1.0       # unconnected walk-lane ends closer than this (3D) are joined
LINK_MAX = 10.0      # a recorded lane-to-lane link longer than this is ignored
BLOCK_FLOATS = 20000
GRID_CELL = 50
GRID_PAD = 0.5       # a lane this close to a square's border is listed in both squares


def run(args):
    print(">", " ".join(str(a) for a in args))
    res = subprocess.run([str(a) for a in args], capture_output=True, text=True)
    if res.returncode != 0:
        print(res.stdout[-2000:], res.stderr[-2000:])
        sys.exit(f"WolvenKit.CLI failed ({res.returncode})")


def thin(points, tol):
    """Douglas-Peucker on the 2D line (z kept), always keeping both ends."""
    if len(points) <= 2:
        return points
    keep = [False] * len(points)
    keep[0] = keep[-1] = True
    stack = [(0, len(points) - 1)]
    while stack:
        a, b = stack.pop()
        ax, ay = points[a][0], points[a][1]
        bx, by = points[b][0], points[b][1]
        dx, dy = bx - ax, by - ay
        seg = math.hypot(dx, dy)
        worst, idx = -1.0, -1
        for i in range(a + 1, b):
            px, py = points[i][0], points[i][1]
            d = abs(dy * (px - ax) - dx * (py - ay)) / seg if seg > 1e-6 else math.hypot(px - ax, py - ay)
            if d > worst:
                worst, idx = d, i
        if worst > tol:
            keep[idx] = True
            stack.append((a, idx))
            stack.append((idx, b))
    return [p for p, k in zip(points, keep) if k]


def dist3(a, b):
    return math.sqrt((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2)


def cumulative(pts):
    acc = [0.0]
    for a, b in zip(pts, pts[1:]):
        acc.append(acc[-1] + dist3(a, b))
    return acc


def point_at(pts, acc, s):
    if s <= 0:
        return pts[0]
    if s >= acc[-1]:
        return pts[-1]
    for k in range(1, len(acc)):
        if acc[k] >= s:
            seg = acc[k] - acc[k - 1]
            t = (s - acc[k - 1]) / seg if seg > 1e-6 else 0.0
            a, b = pts[k - 1], pts[k]
            return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)
    return pts[-1]


def sub_line(pts, acc, s0, s1):
    """The polyline between distances s0 < s1 along it, ends interpolated."""
    out = [point_at(pts, acc, s0)]
    for k in range(len(pts)):
        if s0 < acc[k] < s1:
            out.append(pts[k])
    out.append(point_at(pts, acc, s1))
    return out


class UnionFind:
    def __init__(self, n):
        self.p = list(range(n))

    def find(self, x):
        while self.p[x] != x:
            self.p[x] = self.p[self.p[x]]
            x = self.p[x]
        return x

    def union(self, a, b):
        a, b = self.find(a), self.find(b)
        if a != b:
            self.p[b] = a


def build_walk_graph(lanes, polys, conns):
    walk = {}
    for i, lane in enumerate(lanes):
        if lane["flags"] & CAR:
            continue
        pts = [(p["X"], p["Y"], p["Z"]) for p in polys[i]["value"]["outline"]]
        if len(pts) >= 2:
            acc = cumulative(pts)
            if acc[-1] > 0.3:
                walk[i] = (pts, acc)

    def scaled(i, pos):
        # connection positions are along the lane's stated length; map onto our polyline's length
        pts, acc = walk[i]
        stated = lanes[i]["length"] or acc[-1]
        return max(0.0, min(acc[-1], pos * acc[-1] / stated))

    cuts = defaultdict(list)
    links = []
    for i in walk:
        cuts[i] += [0.0, walk[i][1][-1]]
    for i, c in enumerate(conns):
        if i not in walk:
            continue
        for o in c["value"]["outlanes"]:
            j = o["laneIndex"]
            if j not in walk:
                continue
            si, sj = scaled(i, o["thisLaneExitPosition"]), scaled(j, o["nextLaneEntryPosition"])
            cuts[i].append(si)
            cuts[j].append(sj)
            links.append((i, si, j, sj))

    # one node per merged cut
    node_pos, lane_cuts = [], {}
    for i, cs in cuts.items():
        cs = sorted(cs)
        merged = []
        for s in cs:
            if merged and s - merged[-1][-1] < CUT_MERGE:
                merged[-1].append(s)
            else:
                merged.append([s])
        pts, acc = walk[i]
        entries = []
        for group in merged:
            s = group[0] if group[0] == 0.0 else (acc[-1] if group[-1] == acc[-1] else sum(group) / len(group))
            entries.append((s, len(node_pos)))
            node_pos.append(point_at(pts, acc, s))
        lane_cuts[i] = entries

    def node_for(i, s):
        best = min(lane_cuts[i], key=lambda e: abs(e[0] - s))
        return best[1]

    # a link whose two ends sit together merges them; one across the sidewalk's width (lanes are 3-6 m wide, most
    # such links are 3-4 m) becomes a short straight edge instead
    uf = UnionFind(len(node_pos))
    link_edges = []
    for i, si, j, sj in links:
        a, b = node_for(i, si), node_for(j, sj)
        d = dist3(node_pos[a], node_pos[b])
        if d < 1.0:
            uf.union(a, b)
        elif d < LINK_MAX:
            link_edges.append((a, b, d))
    # join loose lane ends that sit on top of each other without a recorded connection
    grid = defaultdict(list)
    ends = [e[1] for i in lane_cuts for e in (lane_cuts[i][0], lane_cuts[i][-1])]
    for n in ends:
        p = node_pos[n]
        grid[(int(p[0] // 2), int(p[1] // 2))].append(n)
    for n in ends:
        p = node_pos[n]
        gx, gy = int(p[0] // 2), int(p[1] // 2)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for m in grid.get((gx + dx, gy + dy), ()):
                    if m != n and dist3(p, node_pos[m]) < GAP_JOIN:
                        uf.union(n, m)

    # compact node ids, averaged positions
    root_id, sums = {}, []
    for n in range(len(node_pos)):
        r = uf.find(n)
        if r not in root_id:
            root_id[r] = len(sums)
            sums.append([0.0, 0.0, 0.0, 0])
        s = sums[root_id[r]]
        p = node_pos[n]
        s[0] += p[0]; s[1] += p[1]; s[2] += p[2]; s[3] += 1
    nodes = [(s[0] / s[3], s[1] / s[3], s[2] / s[3]) for s in sums]

    best_edge = {}
    for i, entries in lane_cuts.items():
        pts, acc = walk[i]
        for (s0, n0), (s1, n1) in zip(entries, entries[1:]):
            a, b = root_id[uf.find(n0)], root_id[uf.find(n1)]
            if a == b:
                continue
            line = thin(sub_line(pts, acc, s0, s1), WALK_TOLERANCE)
            length = s1 - s0
            key = (min(a, b), max(a, b))
            if key not in best_edge or length < best_edge[key][2]:
                inner = line[1:-1]
                if a > b:
                    inner = inner[::-1]
                best_edge[key] = (key[0], key[1], length, inner)

    for n0, n1, d in link_edges:
        a, b = root_id[uf.find(n0)], root_id[uf.find(n1)]
        if a == b:
            continue
        key = (min(a, b), max(a, b))
        if key not in best_edge or d < best_edge[key][2]:
            best_edge[key] = (key[0], key[1], d, [])
    edges = list(best_edge.values())
    adj = defaultdict(list)
    for e, (a, b, _, _) in enumerate(edges):
        adj[a].append((b, e))
        adj[b].append((a, e))
    # drop nodes no edge uses
    used = sorted(adj)
    remap = {old: new for new, old in enumerate(used)}
    nodes = [nodes[old] for old in used]
    edges = [(remap[a], remap[b], ln, inner) for a, b, ln, inner in edges]
    adj = {remap[k]: [(remap[n], e) for n, e in v] for k, v in adj.items()}

    # components, for the report
    uf2 = UnionFind(len(nodes))
    for a, b, _, _ in edges:
        uf2.union(a, b)
    comp = defaultdict(int)
    for n in range(len(nodes)):
        comp[uf2.find(n)] += 1
    sizes = sorted(comp.values(), reverse=True)
    print(f"walk lanes {len(walk)}, links {len(links)}, nodes {len(nodes)}, edges {len(edges)}, "
          f"components {len(sizes)} (largest {sizes[:5]})")
    return nodes, adj, edges


def segment_cells(a, b, min_x, min_y):
    """Squares a 2D segment touches (GRID_PAD wide)."""
    out = set()
    lo, hi = min(a[0], b[0]) - GRID_PAD, max(a[0], b[0]) + GRID_PAD
    dx = b[0] - a[0]
    for cx in range(int((lo - min_x) // GRID_CELL), int((hi - min_x) // GRID_CELL) + 1):
        left, right = min_x + cx * GRID_CELL - GRID_PAD, min_x + (cx + 1) * GRID_CELL + GRID_PAD
        if abs(dx) < 1e-6:
            t0, t1 = 0.0, 1.0
        else:
            t0, t1 = sorted(((left - a[0]) / dx, (right - a[0]) / dx))
            t0, t1 = max(0.0, min(1.0, t0)), max(0.0, min(1.0, t1))
        y0, y1 = sorted((a[1] + (b[1] - a[1]) * t0, a[1] + (b[1] - a[1]) * t1))
        for cy in range(int((y0 - GRID_PAD - min_y) // GRID_CELL), int((y1 + GRID_PAD - min_y) // GRID_CELL) + 1):
            out.add((cx, cy))
    return out


def build_grid(car, nodes):
    """Lane starts and, per 50 m square, the lanes and walk nodes in it."""
    offs, lanes = [], []
    k = 0
    while k < len(car):
        n = int(car[k + 1])
        offs.append(k)
        lanes.append([(car[k + 2 + 3 * j], car[k + 3 + 3 * j]) for j in range(n)])
        k += 2 + n * 3
    xs = [p[0] for ln in lanes for p in ln] + [p[0] for p in nodes]
    ys = [p[1] for ln in lanes for p in ln] + [p[1] for p in nodes]
    min_x, min_y = math.floor(min(xs)) - 2, math.floor(min(ys)) - 2
    cols = int((max(xs) + 2 - min_x) // GRID_CELL) + 1
    rows = int((max(ys) + 2 - min_y) // GRID_CELL) + 1
    lane_cells, node_cells = defaultdict(set), defaultdict(list)
    for i, ln in enumerate(lanes):
        for a, b in zip(ln, ln[1:]):
            for cx, cy in segment_cells(a, b, min_x, min_y):
                lane_cells[cy * cols + cx].add(i)
    for i, p in enumerate(nodes):
        node_cells[int((p[1] - min_y) // GRID_CELL) * cols + int((p[0] - min_x) // GRID_CELL)].append(i)

    def flatten(cells):
        starts, items = [], []
        for c in range(cols * rows):
            starts.append(len(items))
            items += sorted(cells.get(c, ()))
        starts.append(len(items))
        return starts, items

    return (cols, rows, min_x, min_y), offs, flatten(lane_cells), flatten(node_cells)


def components(count, adj):
    """Connected piece per node, numbered in node order."""
    comp = [-1] * count
    pieces = 0
    for s in range(count):
        if comp[s] >= 0:
            continue
        comp[s] = pieces
        queue = [s]
        for u in queue:
            for v, _ in adj.get(u, ()):
                if comp[v] < 0:
                    comp[v] = pieces
                    queue.append(v)
        pieces += 1
    return comp


def blocks_of(flat):
    blocks = []
    for k in range(0, len(flat), BLOCK_FLOATS):
        blocks.append(flat[k:k + BLOCK_FLOATS])
    return blocks


def main():
    json_dir = None
    if len(sys.argv) == 3 and sys.argv[1] == "--json":
        json_dir = Path(sys.argv[2])

    def load(d):
        lanes = json.load(open(d / "all.traffic_persistent.json", encoding="utf-8"))["Data"]["RootChunk"]["data"]["lanes"]
        polys = json.load(open(d / "all.lane_polygons.json", encoding="utf-8"))["Data"]["RootChunk"]["data"]
        conns = json.load(open(d / "all.lane_connections.json", encoding="utf-8"))["Data"]["RootChunk"]["data"]
        return lanes, polys, conns

    if json_dir:
        lanes, polys, conns = load(json_dir)
    else:
        with tempfile.TemporaryDirectory(prefix="gr_lanes_") as tmp:
            tmp = Path(tmp)
            run([CLI, "extract", EP1, "-o", tmp / "raw", "-r", REGEX])
            src = tmp / "raw" / "base" / "worlds" / "03_night_city" / "sectors" / "_generated" / "traffic"
            for name in ("all.traffic_persistent", "all.lane_polygons", "all.lane_connections"):
                if not (src / name).exists():
                    sys.exit(f"{name} not found in the ep1 archives")
            (tmp / "json").mkdir()
            run([CLI, "convert", "serialize", src, "-o", tmp / "json"])
            lanes, polys, conns = load(tmp / "json")

    if len(polys) != len(lanes) or any(p["index"] != i for i, p in enumerate(polys)):
        sys.exit("lane_polygons does not line up with traffic_persistent")
    if len(conns) != len(lanes) or any(c["index"] != i for i, c in enumerate(conns)):
        sys.exit("lane_connections does not line up with traffic_persistent")

    car = []
    lane_count = raw_points = kept_points = 0
    for i, lane in enumerate(lanes):
        if not lane["flags"] & CAR:
            continue
        pts = [(p["X"], p["Y"], p["Z"]) for p in polys[i]["value"]["outline"]]
        if len(pts) < 2:
            continue
        raw_points += len(pts)
        pts = thin(pts, TOLERANCE)
        kept_points += len(pts)
        lane_count += 1
        car += [float(lane["flags"]), float(len(pts))] + [round(c, 2) for p in pts for c in p]
    # car lanes are whole records per block (the car loader predates block-spanning records)
    car_blocks, cur = [], []
    k = 0
    while k < len(car):
        n = int(car[k + 1])
        entry = car[k:k + 2 + n * 3]
        if cur and len(cur) + len(entry) > BLOCK_FLOATS:
            car_blocks.append(cur)
            cur = []
        cur = cur + entry
        k += 2 + n * 3
    if cur:
        car_blocks.append(cur)

    nodes, adj, edges = build_walk_graph(lanes, polys, conns)
    node_flat = [round(c, 2) for p in nodes for c in p]
    adj_flat = []
    for n in range(len(nodes)):
        nb = adj.get(n, [])
        adj_flat.append(len(nb))
        for m, e in nb:
            adj_flat += [m, e]
    edge_flat = []
    inner_points = 0
    for a, b, length, inner in edges:
        edge_flat += [a, b, round(length, 1), len(inner)] + [round(c, 2) for p in inner for c in p]
        inner_points += len(inner)

    def num(v):
        return str(int(v)) if float(v).is_integer() else f"{v:.2f}".rstrip("0")

    lines = ["# Generated by build/build_lanes.py from the game's traffic lanes - do not edit.",
             "GRLanes.version:", "  $type: Int32", "  $value: 3"]

    def group(name, flat_blocks):
        lines.extend([f"GRLanes.{name}Blocks:", "  $type: Int32", f"  $value: {len(flat_blocks)}"])
        for k, block in enumerate(flat_blocks):
            lines.extend([f"GRLanes.{name}_{k}:", "  $type: array:Float", "  $value: [" + ", ".join(num(v) for v in block) + "]"])

    group("car", car_blocks)
    lines.extend(["GRLanes.walkNodeCount:", "  $type: Int32", f"  $value: {len(nodes)}",
                  "GRLanes.walkEdgeCount:", "  $type: Int32", f"  $value: {len(edges)}"])
    group("walkNode", blocks_of(node_flat))
    group("walkAdj", blocks_of(adj_flat))
    group("walkEdge", blocks_of(edge_flat))
    car_flat = [round(v, 2) for block in car_blocks for v in block]
    (cols, rows, min_x, min_y), offs, (car_cell, car_lane), (walk_cell, walk_node) = build_grid(
        car_flat, [tuple(node_flat[k:k + 3]) for k in range(0, len(node_flat), 3)])
    for name, value in (("gridCols", cols), ("gridRows", rows), ("gridCell", GRID_CELL), ("gridMinX", min_x), ("gridMinY", min_y)):
        lines.extend([f"GRLanes.{name}:", "  $type: Int32", f"  $value: {value}"])
    group("carOff", blocks_of(offs))
    group("carCell", blocks_of(car_cell))
    group("carCellLane", blocks_of(car_lane))
    group("walkCell", blocks_of(walk_cell))
    group("walkCellNode", blocks_of(walk_node))
    group("walkComp", blocks_of(components(len(nodes), adj)))
    busiest = max(b - a for a, b in zip(car_cell, car_cell[1:]))
    print(f"grid {cols} x {rows}, lane entries {len(car_lane)} (busiest square {busiest}), node entries {len(walk_node)}")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"car lanes {lane_count}, points {raw_points} -> {kept_points}, blocks {len(car_blocks)}")
    print(f"walk: {len(nodes)} nodes, {len(edges)} edges, {inner_points} inner points, "
          f"floats node/adj/edge {len(node_flat)}/{len(adj_flat)}/{len(edge_flat)}")
    print(f"{OUT.stat().st_size / 1024 / 1024:.2f} MB -> {OUT}")


if __name__ == "__main__":
    main()
