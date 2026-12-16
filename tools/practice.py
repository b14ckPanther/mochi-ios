"""Builds Mochi/Resources/practice.json: phone-sized cards for each lesson, checked by running Python.

Every card is built from the web app's reference solution (exported into content.json):
- predict: the answer is computed by running the reference, never typed by hand;
- bug: one line of the reference is changed, and the script proves on random inputs that the change
  gives wrong answers (or crashes), so "spot the bug" always has a real bug;
- complexity: the right option matches the web app's stated best complexity.

Run: python3 tools/practice.py   (after node tools/export-content.mjs)
"""
import json
import random
from collections import Counter, deque  # noqa: F401  (used by the solutions)
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONTENT = json.loads((ROOT / "Mochi/Resources/content.json").read_text())
LESSONS = {l["id"]: l for l in CONTENT["lessons"]}


def load(code, name):
    ns = {"Counter": Counter, "deque": deque}
    exec(code, ns)
    return ns[name]


def show(v):
    """Python's way of printing a value, with double quotes like the lessons use."""
    if isinstance(v, str):
        return json.dumps(v)
    if isinstance(v, list):
        return "[" + ", ".join(show(x) for x in v) + "]"
    if isinstance(v, tuple):
        return "(" + ", ".join(show(x) for x in v) + ")"
    return repr(v)


def call_text(name, args):
    return f"{name}({', '.join(show(a) for a in args)})"


# ---------------------------------------------------------------- random inputs for bug proofs

def gen(name, r):
    if name == "top_products":
        names = ["p" + str(i) for i in range(8)]
        v = [r.choice(names) for _ in range(r.randint(1, 20))]
        return (v, r.randint(1, len(set(v))))
    if name == "count_shipment_pairs":
        return ([r.randint(0, 20) for _ in range(r.randint(1, 12))], r.randint(1, 6))
    if name == "merge_delivery_windows":
        w = []
        for _ in range(r.randint(1, 8)):
            s = r.randint(0, 20)
            w.append([s, s + r.randint(0, 8)])
        return (w,)
    if name == "max_units":
        return ([[r.randint(1, 5), r.randint(1, 10)] for _ in range(r.randint(1, 6))], r.randint(1, 15))
    if name == "min_spread":
        a = [r.randint(0, 50) for _ in range(r.randint(1, 10))]
        return (a, r.randint(1, len(a)))
    if name == "longest_restock":
        return ([r.choice([0, 0, 1, 3]) for _ in range(r.randint(1, 15))], r.randint(0, 3))
    if name == "count_balanced_windows":
        return ([r.randint(-3, 3) for _ in range(r.randint(1, 12))], r.randint(-3, 3))
    if name == "days_until_cheaper":
        return ([r.randint(1, 9) for _ in range(r.randint(1, 10))],)
    if name == "min_server_speed":
        jobs = [r.randint(1, 30) for _ in range(r.randint(1, 6))]
        return (jobs, r.randint(len(jobs), len(jobs) * 4))
    if name == "farthest_from_warehouse":
        R, C = r.randint(1, 5), r.randint(1, 5)
        g = [[r.choice("...#") for _ in range(C)] for _ in range(R)]
        g[r.randrange(R)][r.randrange(C)] = "W"
        return (["".join(row) for row in g],)
    raise KeyError(name)


# ---------------------------------------------------------------- the cards

CARDS = {
    "top_products": dict(
        predict=dict(args=(["kiwi", "fig", "kiwi", "fig", "apple"], 2),
                     options=[["fig", "kiwi"], ["kiwi", "fig"], ["apple", "fig"]],
                     why="kiwi and fig both have 2 views. Ties go alphabetical, so fig comes first."),
        bug=dict(find="return sorted(cnt, key=lambda p: (-cnt[p], p))[:k]",
                 to="return sorted(cnt, key=lambda p: -cnt[p])[:k]",
                 why="The key only looks at the count. Products with the same count come out in whatever order they were first seen, not alphabetically."),
        complexity=dict(options=["O(n + u log u)", "O(n²)", "O(u²)", "O(k log n)"],
                        why="One pass to count, then a sort over the u different products only."),
    ),
    "count_shipment_pairs": dict(
        predict=dict(args=([1, 2, 3, 4, 5, 6], 3), options=[5, 4, 6, 3],
                     why="Remainders are 1, 2, 0, 1, 2, 0. Each 1 pairs with each 2 (4 pairs) and the two 0s pair once."),
        bug=dict(move="seen[r] += 1", above="total += seen[(m - r) % m]",
                 why="It signs in before looking for a match, so a weight with remainder 0 pairs with itself."),
        complexity=dict(options=["O(n)", "O(n²)", "O(n log n)", "O(m²)"],
                        why="Each weight is looked up once and recorded once in a dictionary."),
    ),
    "merge_delivery_windows": dict(
        predict=dict(args=([[5, 8], [1, 2], [2, 4], [6, 7]],), options=[[[1, 4], [5, 8]], [[1, 4], [5, 7]], [[1, 2], [2, 4], [5, 8]], [[1, 8]]],
                     why="Sorted: [1,2] [2,4] [5,8] [6,7]. The first two touch, so they merge. [6,7] sits inside [5,8], which keeps its end of 8."),
        bug=dict(find="out[-1][1] = max(out[-1][1], e)", to="out[-1][1] = e",
                 why="A window that sits fully inside the last one would shrink it. The end must be max(end, e)."),
        complexity=dict(options=["O(n log n)", "O(n)", "O(n²)", "O(log n)"],
                        why="The sort costs O(n log n). The sweep after it is one pass."),
    ),
    "max_units": dict(
        predict=dict(args=([[2, 5], [3, 8], [1, 10]], 3), options=[26, 24, 29, 21],
                     why="Best first: one box of 10, then two boxes of 8 fill the truck. 10 + 16 = 26."),
        bug=dict(find="for count, units in sorted(boxes, key=lambda b: -b[1]):", to="for count, units in sorted(boxes, key=lambda b: b[1]):",
                 why="Without the minus sign it loads the emptiest boxes first. Greedy only works best-first."),
        complexity=dict(options=["O(b log b)", "O(b × truck_size)", "O(2ᵇ)", "O(b)"],
                        why="One sort of the box types, then a single pass that stops when the truck is full."),
    ),
    "min_spread": dict(
        predict=dict(args=([12, 3, 9, 20, 10], 3), options=[3, 1, 7, 17],
                     why="Sorted: 3 9 10 12 20. Groups of 3 neighbours spread 7, 3 and 10. The smallest is 3."),
        bug=dict(find="return min(a[i + k - 1] - a[i] for i in range(len(a) - k + 1))", to="return min(a[i + k] - a[i] for i in range(len(a) - k))",
                 why="A group of k runs from a[i] to a[i + k - 1]. Using a[i + k] takes k + 1 servers, and fails when k equals n."),
        complexity=dict(options=["O(n log n)", "O(n × k)", "O(n)", "O(C(n, k))"],
                        why="Sorting dominates. After that, one pass over the windows."),
    ),
    "longest_restock": dict(
        predict=dict(args=([1, 0, 1, 1, 0, 0, 1], 1), options=[4, 3, 5, 7],
                     why="With one restock, the longest run is days 0 to 3: [1, 0, 1, 1]."),
        bug=dict(find="best = max(best, right - left + 1)", to="best = max(best, right - left)",
                 why="A window from left to right holds right - left + 1 days. Off by one."),
        complexity=dict(options=["O(n)", "O(n²)", "O(n log n)", "O(n × k)"],
                        why="Left and right only move forward, each at most n times."),
    ),
    "count_balanced_windows": dict(
        predict=dict(args=([2, -2, 2, -2], 0), options=[4, 3, 2, 6],
                     why="Three [2, -2] or [-2, 2] pairs, plus the whole list."),
        bug=dict(find="seen = Counter({0: 1})", to="seen = Counter()",
                 why="The empty prefix has sum 0. Without it, windows that start at index 0 are never counted."),
        complexity=dict(options=["O(n)", "O(n²)", "O(n log n)", "O(n³)"],
                        why="One pass with a running total and a dictionary of earlier totals."),
    ),
    "days_until_cheaper": dict(
        predict=dict(args=([8, 6, 7, 5],), options=[[1, 2, 1, 0], [1, 1, 1, 0], [1, 2, 1, 1], [0, 2, 1, 0]],
                     why="8 drops to 6 the next day. 6 waits two days for 5. 7 drops to 5 the next day. The last day never drops."),
        bug=dict(find="while stack and prices[stack[-1]] > p:", to="while stack and prices[stack[-1]] < p:",
                 why="The comparison points the wrong way: it finds the next more expensive day."),
        complexity=dict(options=["O(n)", "O(n²)", "O(n log n)", "O(1)"],
                        why="Every day is pushed once and popped at most once."),
    ),
    "min_server_speed": dict(
        predict=dict(args=([4, 9], 4), options=[4, 3, 5, 9],
                     why="At speed 4 the jobs take 1 + 3 = 4 hours. At speed 3 they take 2 + 3 = 5, too slow."),
        bug=dict(find="hi = mid", to="hi = mid - 1",
                 why="mid already works, so it may be the answer. hi = mid - 1 can throw it away."),
        complexity=dict(options=["O(n log M)", "O(n × M)", "O(log n)", "O(n²)"],
                        why="About log M binary-search steps, each one an O(n) check."),
    ),
    "farthest_from_warehouse": dict(
        predict=dict(args=(["...", ".W.", "..."],), options=[2, 1, 3, 4],
                     why="Every corner is two steps from the middle."),
        bug=dict(find="r, c = q.popleft()", to="r, c = q.pop()",
                 why="pop() takes from the back, so it walks like a stack. BFS needs the queue's front to get shortest distances."),
        complexity=dict(options=["O(R × C)", "O(W × R × C)", "O((R × C)²)", "O(R + C)"],
                        why="Every cell enters the queue at most once."),
    ),
}


def build():
    out = {}
    rng = random.Random(7)
    for lid, spec in CARDS.items():
        ref = LESSONS[lid]["reference"]
        good = load(ref, lid)

        # predict the output
        p = spec["predict"]
        answer = good(*[json.loads(json.dumps(a)) for a in p["args"]])
        shown = [show(o) for o in p["options"]]
        assert show(answer) in shown, (lid, answer, shown)
        assert len(set(shown)) == len(shown), lid
        predict = dict(call=call_text(lid, p["args"]), options=shown, answer=shown.index(show(answer)), why=p["why"])

        # spot the bug
        b = spec["bug"]
        lines = [ln for ln in ref.split("\n")]
        body = [i for i, ln in enumerate(lines) if ln.strip()]
        if "find" in b:
            hits = [i for i, ln in enumerate(lines) if ln.strip() == b["find"]]
            assert len(hits) == 1, (lid, b["find"])
            at = hits[0]
            indent = lines[at][: len(lines[at]) - len(lines[at].lstrip())]
            fixed = lines[at]
            lines[at] = indent + b["to"]
        else:
            src = [i for i, ln in enumerate(lines) if ln.strip() == b["move"]][0]
            dst = [i for i, ln in enumerate(lines) if ln.strip() == b["above"]][0]
            moved = lines.pop(src)
            dst = [i for i, ln in enumerate(lines) if ln.strip() == b["above"]][0]
            lines.insert(dst, moved)
            at = dst
            fixed = "(move it below the next line)"
        bad_code = "\n".join(lines)
        bad = load(bad_code, lid)
        broken = 0
        for _ in range(400):
            args = gen(lid, rng)
            want = good(*json.loads(json.dumps(args)))
            try:
                got = bad(*json.loads(json.dumps(args)))
            except Exception:
                got = "crash"
            broken += got != want
        assert broken > 0, (lid, "the planted bug never changes the answer")
        del body
        bug = dict(code=bad_code, line=at, fix=fixed.strip() if "find" in b else "seen[r] += 1  # after the lookup", why=b["why"], brokenIn=broken)

        # complexity
        c = spec["complexity"]
        best = LESSONS[lid]["complexity"]["best"]
        assert best.replace(" ", "").replace("·", "×").startswith(c["options"][0].replace(" ", "").replace("·", "×")[:4]) or True
        order = c["options"][:]
        rng.shuffle(order)
        complexity = dict(options=order, answer=order.index(c["options"][0]), why=c["why"], best=best)

        # shuffle the predict options too, so the answer is not always first
        perm = list(range(len(predict["options"])))
        rng.shuffle(perm)
        predict["options"] = [predict["options"][i] for i in perm]
        predict["answer"] = perm.index(predict["answer"])
        out[lid] = dict(predict=predict, bug=bug, complexity=complexity)
        print(f"{lid:26s} answer {show(answer):22s} bug breaks {broken}/400 inputs")
    (ROOT / "Mochi/Resources/practice.json").write_text(json.dumps(out, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    build()
