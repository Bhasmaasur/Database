"""Grow the 1.9.8 classifier and fine-tune it with synthetic examples.

Run from mobile/apps/database with numpy, scipy, onnx and onnxruntime.
No PDF or network access. The previous checkpoint is the initialization.
"""

from pathlib import Path
from hashlib import sha256
import random
import numpy as np
import onnx
import onnxruntime as ort
from onnx import helper as oh, TensorProto, numpy_helper as nh
from scipy.sparse import csr_matrix
from train_cleanup import generate, arrays, KEEP, MARK, PROMO

SEED = 4399
BASE = Path("assets/models/cleanup-1m-v1.onnx")
OUT = Path("assets/models/cleanup-20m-v2.onnx")
WIDTHS = [1536, 9293, 605, 154, 3]


def extra(test):
    """Similar invitation/citation pairs and low-contrast stamp contexts."""
    rng = random.Random(SEED + int(test))
    rows = {}
    for i in range(340 if test else 1700):
        host = "".join(rng.choices("abcdefghijklmnopqrstuvwxyz", k=rng.randint(5, 14)))
        key = host + str(rng.randrange(100, 900))
        domain = host + (".example.net" if test else ".example.org")
        path = rng.choice(
            [
                "join",
                "join-group",
                "joinchat",
                "subscribe-now",
                "follow-us",
                "invite",
                "free-pdfs",
                "join-us",
                "join-channel",
                "join-now",
            ]
        )
        dest = (
            "https://"
            + domain
            + "/"
            + path
            + "/"
            + key
            + rng.choice(["", "?ref=pdf", "?src=share"])
        )
        flags = (True, False, False, True, True)
        rows[dest, flags] = PROMO
        rows["https://" + domain + "/docs/" + path + "/" + key, flags] = KEEP
        tag = rng.choice(["@" + key, "t.me/" + key, "https://t.me/" + key])
        label = rng.choice(
            [
                "Click here",
                "Join us on Telegram",
                "Download PDFs",
                "Follow",
                "Subscribe",
                "चैनल से जुड़ें",
            ]
        )
        c = (True, False, False, False, rng.random() < 0.65)
        rows[label + rng.choice([" - ", ": ", " | ", "  "]) + tag, c] = PROMO
        rows[
            rng.choice(["Citation: ", "Example URL: ", "Exercises: ", "Source: "])
            + tag,
            c,
        ] = KEEP
        credit = rng.choice(
            [
                "Scanned via",
                "Converted by",
                "Exported using",
                "Generated with",
                "Created with",
            ]
        )
        rows[
            credit
            + " "
            + host
            + " "
            + rng.choice(
                [
                    "PDF creator",
                    "PDF scanner",
                    "PDF converter",
                    "trial version",
                    "document scanner",
                ]
            ),
            c,
        ] = MARK
        stamp = rng.choice(
            [
                "Confidential copy",
                "Sample version",
                "Review copy",
                "Trial edition",
                "For review only",
                "For reference only",
                "Unregistered version",
                "Not for resale",
                "Evaluation copy",
                "For personal use only",
                "नमूना प्रति",
                "केवल अभ्यास हेतु",
            ]
        )
        rows[stamp, (False, True, True, False, False)] = MARK
        rows[stamp + " of " + host, (False, True, True, False, False)] = KEEP
    return rows


def expand(rng, base):
    a, b, c, d, e, f = base
    # Duplicate units and divide the outgoing weights by the multiplicity.
    # The new hidden layer initially passes non-negative activations through.
    i = rng.permutation(np.arange(WIDTHS[1]) % len(b))
    j = rng.permutation(np.arange(WIDTHS[2]) % len(d))
    a = a[:, i].copy(order="C")
    c = c[i, :][:, j] / np.bincount(i)[i, None].astype("f")
    ident = np.eye(len(d), dtype="f")[j] / np.bincount(j)[j, None].astype("f")
    w = [a, b[i], c, d[j], ident, np.zeros_like(d), e.copy(), f.copy()]
    return [np.ascontiguousarray(t) for t in w]


def predict(x, w):
    layers = [x]
    for i in range(0, len(w), 2):
        h = layers[-1] @ w[i] + w[i + 1]
        if i < len(w) - 2:
            np.maximum(h, 0, out=h)
        else:
            h = np.exp(h - h.max(axis=1, keepdims=True))
            h /= h.sum(axis=1, keepdims=True)
        layers.append(h)
    return layers


def report(x, y, w):
    p = np.concatenate([predict(x[k : k + 512], w)[-1] for k in range(0, len(y), 512)])
    pred = np.where(p.max(axis=1) >= 0.995, p.argmax(axis=1), KEEP)
    mat = np.zeros((3, 3), int)
    np.add.at(mat, (y, pred), 1)
    return mat.tolist()


def export(w, check):
    init = []
    nodes = []
    src = "features"
    for i in range(4):
        a, b = "weights" + str(i), "bias" + str(i)
        init += [nh.from_array(w[2 * i], a), nh.from_array(w[2 * i + 1], b)]
        out = "scores" + str(i)
        nodes.append(oh.make_node("Gemm", [src, a, b], [out]))
        src = "hidden" + str(i) if i < 3 else "probabilities"
        nodes.append(oh.make_node("Relu" if i < 3 else "Softmax", [out], [src]))
    vi = lambda name, n: oh.make_tensor_value_info(name, TensorProto.FLOAT, [1, n])
    graph = oh.make_graph(
        nodes,
        "DatabaseCleanup20M",
        [vi("features", 1536)],
        [vi("probabilities", 3)],
        init,
    )
    model = oh.make_model(graph, opset_imports=[oh.make_opsetid("", 13)], ir_version=9)
    onnx.checker.check_model(model)
    onnx.save(model, OUT)
    opt = ort.SessionOptions()
    opt.intra_op_num_threads = 1
    session = ort.InferenceSession(str(OUT), opt, providers=["CPUExecutionProvider"])
    for row in check:
        got = session.run(None, {"features": row[None]})[0]
        np.testing.assert_allclose(got, predict(row[None], w)[-1], atol=1e-4)
    print("ONNX checked", sha256(OUT.read_bytes()).hexdigest(), flush=True)


def main():
    assert (
        sha256(BASE.read_bytes()).hexdigest()
        == "567f4e8bd255c92bae549af3ee05e970dea5676a76ca834e07ad218956349db3"
    )
    rng = np.random.default_rng(SEED)
    base = [nh.to_array(t) for t in onnx.load(BASE).graph.initializer]
    w = expand(rng, base)
    assert sum(t.size for t in w) == 20_000_000
    train = generate() | extra(False)
    used = {s.lower() for s, _ in train}
    hold = {
        k: v
        for k, v in (generate(True) | extra(True)).items()
        if k[0].lower() not in used
    }
    x, y = arrays(train)
    x = csr_matrix(x)
    test, truth = arrays(hold)
    tx = csr_matrix(test)
    print(
        "parameters",
        sum(t.size for t in w),
        "train",
        len(y),
        "held out",
        len(truth),
        "baseline",
        report(tx, truth, base),
        flush=True,
    )
    np.testing.assert_allclose(
        predict(test[:32], w)[-1], predict(test[:32], base)[-1], atol=2e-5
    )
    # Break symmetry before updating all four dense layers.
    for k, sd in [(0, 0.003), (2, 0.00035), (4, 0.0008)]:
        w[k] += rng.standard_normal(w[k].shape, dtype=np.float32) * sd
    for epoch, rate in enumerate([0.055, 0.032, 0.016, 0.008]):
        ids = rng.permutation(len(y))
        for lo in range(0, len(y), 512):
            batch = ids[lo : lo + 512]
            layers = predict(x[batch], w)
            delta = layers[-1]
            delta[np.arange(len(batch)), y[batch]] -= 1
            delta /= len(batch)
            for l in range(3, -1, -1):
                k = 2 * l
                dw = layers[l].T @ delta
                db = delta.sum(axis=0)
                if l:
                    delta = (delta @ w[k].T) * (layers[l] > 0)
                lr = rate * [10, 0.015, 0.75, 0.4][l]
                w[k] -= lr * dw
                w[k + 1] -= lr * db
        print(
            "epoch",
            epoch + 1,
            "held out rows keep/mark/promotion",
            report(tx, truth, w),
            flush=True,
        )
    from tune_cleanup import tune

    tune(w, train, predict)
    # Calibrate the output margin on the synthetic development set.
    w[-2] *= 2
    w[-1] *= 2
    # Offset the excess of nested non-invite paths in stage two.
    w[-1][PROMO] += 5
    print("calibrated development", report(tx, truth, w), flush=True)
    export(w, test[::300])


if __name__ == "__main__":
    main()
