"""Second-stage training with a frozen feature extractor and varied URL paths."""

import random
import numpy as np
from scipy.sparse import csr_matrix
from train_cleanup import arrays, KEEP, MARK, PROMO


def variations():
    r = random.Random(1429)
    pick = r.choice

    def word():
        return "".join(r.choices("abcdefghijklmnopqrstuvwxyz", k=r.randint(4, 15)))

    url = (True, False, False, True, True)
    rows = {}
    for _ in range(1800):
        site = (
            pick(["http://", "https://"])
            + word()
            + pick([".example.com/", ".org/", ".test/", ".example/", ".in/"])
        )
        dest = (
            pick(
                [
                    "join/",
                    "invite/",
                    "joinchat/",
                    "join-channel/",
                    "follow-us/",
                    "subscribe-now/",
                    "join-us/",
                ]
            )
            + word()
        )
        rows[site + dest, url] = PROMO
        rows[
            site
            + pick(
                [
                    "library/",
                    "guide/",
                    "articles/",
                    "learn/",
                    "archive/",
                    "books/",
                    "research/",
                    "notes/",
                ]
            )
            + dest,
            url,
        ] = KEEP
        rows[site + word() + "/" + dest, url] = KEEP
        edge = (True, False, False, False, r.random() < 0.5)
        prefix = pick(
            ["Join us", "Click here", "Follow us", "Download", "Get free", "Subscribe"]
        )
        stem = pick(
            [
                "the discussion",
                "our group",
                "study notes",
                "updates",
                "for news",
                "free books",
                "the study channel",
            ]
        )
        tag = pick(["@", "https://t.me/", "t.me/"]) + word()
        rows[
            prefix + " " + stem + pick([" - ", " — ", " ", " | ", ": "]) + tag, edge
        ] = PROMO
        rows[
            pick(["Discuss ", "Notes by ", "Source ", "Example ", "Question "])
            + stem
            + " "
            + tag,
            edge,
        ] = KEEP
    return rows


def tune(w, train, predict):
    # Retain a random cross-section of the original distribution.
    items = random.Random(19).sample(list(train.items()), 13000)
    x, y = arrays(dict(items) | variations())
    x = csr_matrix(x)
    # Train a low-rank correction of the second layer. The indices track
    # the replicated input neurons in the original Net2Wider expansion.
    groups = np.random.default_rng(4399).permutation(np.arange(w[0].shape[1]) % 591)
    projection = csr_matrix(
        (1 / np.bincount(groups)[groups], (np.arange(len(groups)), groups)), dtype="f"
    )
    hx = []
    for start in range(0, len(y), 512):
        a = np.maximum(x[start : start + 512] @ w[0] + w[1], 0)
        hx.append((a @ projection, a @ w[2] + w[3]))
    z, base = [np.concatenate(t) for t in zip(*hx)]
    rng = np.random.default_rng(19)
    correction = np.zeros((591, 605), dtype="f")
    params = [correction, w[4], w[5], w[6], w[7]]
    m, v = [[np.zeros_like(p) for p in params] for _ in range(2)]
    t = 0
    for epoch in range(12):
        ids = rng.permutation(len(y))
        for k in range(0, len(y), 384):
            batch = ids[k : k + 384]
            h = np.maximum(base[batch] + z[batch] @ correction, 0)
            a, b, delta = predict(h, w[4:])
            delta[np.arange(len(batch)), y[batch]] -= 1
            delta /= len(batch)
            grad = (delta @ w[6].T) * (b > 0)
            dh = (grad @ w[4].T) * (a > 0)
            grads = [
                z[batch].T @ dh,
                a.T @ grad,
                grad.sum(0),
                b.T @ delta,
                delta.sum(0),
            ]
            t += 1
            for i, (p, g) in enumerate(zip(params, grads)):
                m[i] = 0.9 * m[i] + 0.1 * g
                v[i] = 0.999 * v[i] + 0.001 * g * g
                rate = (0.001 if i == 0 else 0.0005) / (1 + epoch * 0.08)
                p -= (
                    rate
                    * (m[i] / (1 - 0.9**t))
                    / (np.sqrt(v[i] / (1 - 0.999**t)) + 1e-8)
                )
    w[2] += projection @ correction
    print("second-stage rows", len(y))
