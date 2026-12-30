"""Synthetic stress test of the classifier. Does not run the PDF engine."""

import random
from time import perf_counter
from statistics import median
import numpy as np
import onnxruntime as ort
from train_cleanup import arrays, KEEP, MARK, PROMO
from train_cleanup_20m import BASE, OUT


def examples():
    rng = random.Random(209123)
    pick = rng.choice

    def word():
        return "".join(rng.choices("abcdefghijklmnpqrstuvwxyz", k=rng.randint(6, 12)))

    rows = {}
    margin = (True, False, False, False, False)
    url = (True, False, False, True, True)
    for _ in range(300):
        host, handle = word(), word()
        product = pick(
            ["PDF scanner", "PDF creator", "PDF reader and editor", "PDF converter"]
        )
        line = pick(["Scanned using", "Produced with", "Printed via", "Created using"])
        rows[f"{line} {host} {product}", margin] = MARK
        rows[f"Appendix on {product} software by {host}", margin] = KEEP
        rows[f"Join our study group — @{handle}", margin] = PROMO
        rows[f"See the references compiled by @{handle}", margin] = KEEP
        base = "https://" + host + ".example/"
        path = pick(["join-us/", "subscribe-now/", "invite/", "follow-us/"]) + handle
        rows[base + path, url] = PROMO
        rows[base + "research/" + path, url] = KEEP
    for stem in [
        "Internal",
        "Private",
        "Trial",
        "Sample",
        "Personal",
        "Draft",
        "Reference",
    ]:
        for suffix in ["review copy", "preview edition", "evaluation version"]:
            rows[f"{stem} {suffix}", (False, True, True, False, False)] = MARK
    return rows


def validation():
    # A separate group of previously unseen labels and destinations.
    rows = {}
    rng = random.Random(31904487)
    edge = (True, False, False, False, False)
    url = (True, False, False, True, True)
    for i in range(180):
        brand = "".join(rng.choices("abcdefhijklmnpqrstvwxyz", k=rng.randint(4, 12)))
        domain = "https://files." + brand + ".example.edu/"
        path = (
            rng.choice(["join-group/", "join-now/", "free-pdfs/", "joinchat/"])
            + brand
            + str(i)
        )
        rows[domain + path, url] = PROMO
        rows[domain + "handbook/" + path, url] = KEEP
        rows["Follow our reading circle: @" + brand, edge] = PROMO
        rows["Recommended reading from @" + brand, edge] = KEEP
        rows["Generated using " + brand + " document scanner", edge] = MARK
    return rows


if __name__ == "__main__":
    import sys
    if "--tsv" in sys.argv:
        for (value, flags), label in validation().items():
            print(label, "url" if flags[3] else "line", value, sep="\t")
        sys.exit(0)
    x, y = arrays(validation())
    options = ort.SessionOptions()
    options.intra_op_num_threads = 1
    for path in (BASE, OUT):
        model = ort.InferenceSession(
            str(path), options, providers=["CPUExecutionProvider"]
        )
        matrix = np.zeros((3, 3), dtype=int)
        times = []
        for row, label in zip(x, y):
            t = perf_counter()
            p = model.run(None, {"features": row[None]})[0][0]
            times.append(perf_counter() - t)
            matrix[label, p.argmax() if p.max() >= 0.995 else KEEP] += 1
        print(
            path,
            matrix.tolist(),
            round(median(times) * 1000, 3),
            "ms median",
            flush=True,
        )
