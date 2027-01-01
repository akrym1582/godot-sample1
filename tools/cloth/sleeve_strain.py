#!/usr/bin/env python3
"""Summarize the fixed material paths and skinned edge pairs in a sleeve trace."""

import argparse
import heapq
import json
import math
from pathlib import Path

WIDTH, HEIGHT = 6, 8
PHASES = (
    ("walk", 0.35, 1.70),
    ("sprint", 2.60, 3.80),
    ("reverse", 3.80, 4.17),
    ("double-jump", 4.17, 5.60),
)


def percentile95(values):
    ordered = sorted(values)
    index = 0.95 * (len(ordered) - 1)
    lower, upper = math.floor(index), math.ceil(index)
    return ordered[lower] + (ordered[upper] - ordered[lower]) * (index - lower)


def material_paths(profile):
    pocket = json.loads(profile.read_text())["regions"]["sleeve_pockets"]
    rest = [point[1:4] for point in pocket["points"]]
    edge_lengths = {}
    neighbors = [[] for _ in rest]
    for a, b, _ in pocket["links"]:
        if abs(a // WIDTH - b // WIDTH) + abs(a % WIDTH - b % WIDTH) != 1:
            continue
        edge = (min(a, b), max(a, b))
        length = math.dist(rest[a], rest[b])
        edge_lengths[edge] = length
        neighbors[a].append((b, edge, length))
        neighbors[b].append((a, edge, length))

    paths = []
    for first in (0, WIDTH * HEIGHT):
        queue = [(0.0, first, ())]
        visited = set()
        while queue:
            length, vertex, edges = heapq.heappop(queue)
            if vertex in visited:
                continue
            visited.add(vertex)
            if vertex // WIDTH % HEIGHT == HEIGHT - 1:
                paths.append((length, edges))
            for end, edge, increment in neighbors[vertex]:
                if end not in visited:
                    heapq.heappush(queue, (length + increment, end, edges + (edge,)))
    return edge_lengths, paths


def continuous_paths(asset):
    panels = json.loads(asset.read_text())["panels"]
    offset = 0
    all_edges, all_paths = {}, []
    for panel in panels:
        rest = panel["rest"]
        triangles = iter(panel["triangles"])
        edges = set()
        for a, b, c in zip(triangles, triangles, triangles):
            edges.update(tuple(sorted(pair)) for pair in ((a, b), (b, c), (c, a)))
        neighbors = [[] for _ in rest]
        for a, b in edges:
            length = math.dist(rest[a], rest[b])
            edge = (a + offset, b + offset)
            all_edges[edge] = length
            neighbors[a].append((b, edge, length))
            neighbors[b].append((a, edge, length))
        queue = [(0.0, node, ()) for node, pin in enumerate(panel["pin_sites"]) if pin >= 0]
        heapq.heapify(queue)
        visited = set()
        bottom = sorted(point[1] for point in rest)[int(len(rest) * 0.22)]
        while queue:
            length, vertex, path = heapq.heappop(queue)
            if vertex in visited:
                continue
            visited.add(vertex)
            if rest[vertex][1] < bottom:
                all_paths.append((length, path))
            for neighbor, edge, increment in neighbors[vertex]:
                if neighbor not in visited:
                    heapq.heappush(queue, (length + increment, neighbor, path + (edge,)))
        offset += len(rest)
    return all_edges, all_paths


def summarize(trace, rounded, surface):
    with trace.open() as file:
        settings = json.loads(next(file))
        frames = [json.loads(line) for line in file]
    print(f"{trace.name}  {len(frames)} frames  {settings}")
    continuous = settings.get("continuous", False)
    if continuous and surface is None:
        raise ValueError("a continuous trace requires the matching surface asset")
    edges, paths = surface if continuous else rounded
    for phase, start, end in PHASES:
        selected = [frame for frame in frames if start <= frame[0] < end]
        edge_ratios, path_ratios, cuff_gaps = [], [], []
        for frame in selected:
            points = frame[6 if continuous else 4]
            distances = {edge: math.dist(points[edge[0]], points[edge[1]]) for edge in edges}
            edge_ratios.extend(distances[edge] / rest_length for edge, rest_length in edges.items())
            path_ratios.extend(sum(distances[edge] for edge in path) / length for length, path in paths)
            cuff_gaps.extend(frame[5])
        if continuous:
            timings = [frame[7] for frame in selected]
            extra = f"surface CPU p95 {percentile95(timings):.0f} µs"
        else:
            extra = f"cuff gap max {1000 * max(cuff_gaps):.1f} mm"
        print(f"  {phase} ({len(selected)}): grid p95 / max {percentile95(edge_ratios):.3f} / "
              f"{max(edge_ratios):.3f}; path p95 {percentile95(path_ratios):.3f}; {extra}")
        for region in (0, 2):
            rows = [row for frame in selected for row in frame[3][1][region]]
            worst = max(rows, key=lambda row: row[3])
            low_area = sum(row[2] < 0.25 for row in rows)
            degenerate = sum(row[0] < 0.0 for row in rows)
            print(f"    {settings['regions'][region]} p95 {percentile95([row[3] for row in rows]):.3f}; "
                  f"max {worst[3]:.2f}× ({1000 * worst[5]:.2f} → {1000 * worst[5] * worst[3]:.1f} mm); "
                  f"low-area {low_area}/{len(rows)}; near-degenerate {degenerate}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("profile", type=Path)
    parser.add_argument("traces", nargs="+", type=Path)
    parser.add_argument("--surface", type=Path, default=Path("avatar/cloth/traveler-continuous-study.json"))
    args = parser.parse_args()
    rounded = material_paths(args.profile)
    surface = continuous_paths(args.surface) if args.surface.is_file() else None
    for trace in args.traces:
        summarize(trace, rounded, surface)


if __name__ == "__main__":
    main()
