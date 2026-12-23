"""Bake the sliding-crate door puzzles (src/data/crate_puzzles.json): random 6 x 6 yards, solved by a full search, kept when the
fewest slides needed is in the level's range.   python3 tools/dungeon/bake_crates.py   (about 5 minutes, once)"""
import json
import os
import random
from collections import deque
N = 6
RANGES = [(3, 5), (7, 9), (11, 16)]
WANT = 14


def solve(ps):
    """ps: (x, y, length, horizontal); piece 0 is the power cell, out at the right. Fewest slides, or None"""
    start = tuple(p[0] if p[3] else p[1] for p in ps)
    seen = {start: 0}
    q = deque([start])
    best = None
    while q:
        s = q.popleft()
        occ = set()
        for (x, y, l, h), o in zip(ps, s):
            for k in range(l):
                occ.add((o + k, y) if h else (x, o + k))
        if s[0] + ps[0][2] == N:
            best = seen[s] if best is None else best
            continue
        for i, (x, y, l, h) in enumerate(ps):
            for d in (-1, 1):
                o = s[i]
                while True:
                    e = o - 1 if d < 0 else o + l
                    if not 0 <= e < N or ((e, y) if h else (x, e)) in occ:
                        break
                    o += d
                    n = s[:i] + (o,) + s[i + 1:]
                    if n not in seen:
                        seen[n] = seen[s] + 1
                        q.append(n)
        if len(seen) > 2500:
            return None
    return best


rng = random.Random(23)
out = [[], [], []]
while any(len(o) < WANT for o in out):
    row = rng.randint(1, 4)
    ps = [(rng.randint(0, 1), row, 2, True)]
    occ = {(ps[0][0] + k, row) for k in range(2)}
    for _ in range(rng.randint(5, 13)):
        l, h = rng.choice([2, 2, 2, 3]), rng.random() < 0.45
        x, y = rng.randint(0, N - (l if h else 1)), rng.randint(0, N - (1 if h else l))
        c = {(x + k, y) if h else (x, y + k) for k in range(l)}
        if c & occ or (h and y == row):
            continue
        occ |= c
        ps.append((x, y, l, h))
    b = solve(ps)
    for k, (a, z) in enumerate(RANGES):
        if b is not None and a <= b <= z and len(out[k]) < WANT:
            out[k].append({"slides": b, "pieces": [[x, y, l, int(h)] for x, y, l, h in ps]})
p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../src/data/crate_puzzles.json")
json.dump(out, open(p, "w"), separators=(",", ":"))
print([[q["slides"] for q in o] for o in out])
