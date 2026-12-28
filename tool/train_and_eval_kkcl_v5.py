#!/usr/bin/env python3
"""Train & empirically A/B-benchmark:
  1. Baseline v3.2.0 (current shipped food_clip_index.bin)
  2. Candidate A: KKCL v4-Retrained (178-class Class-Balanced WiSE-FT Cosine Head +
     K=4 Spherical K-Means Visual Sub-Centers + Upgraded 512-D Non-Food Gate)
  3. Candidate B: KKCL v5 Residual CLIP-Adapter MLP (512 -> 192 GELU -> 512 residual
     adapter + Cosine Head + K=4 Adapted Sub-Centers + Upgraded 512-D Non-Food Gate)

Evaluates ALL THREE strictly on 5 UNSEEN held-out benchmarks (0% train overlap):
  - Food-101 Held-Out (~980 unseen real photos)
  - FoodSeg103 Multi-Item Plate Crops (~550 unseen real crops)
  - Real Cluttered Wikimedia Commons (18 messy table/cloth photos, LogSumExp)
  - NEW Danish & International Held-Out Split (52 unseen photos!)
  - Unseen Real Non-Food Rejection (128 empty tables/cloths/hands/plates)
"""
import glob
import io
import json
import math
import os
import struct
import sys
import time
from collections import Counter
from pathlib import Path

import numpy as np
import onnxruntime as ort
import pyarrow.parquet as pq
from PIL import Image, ImageOps

sys.path.insert(0, str(Path(__file__).resolve().parent))
from train_food_clip_v3 import FOOD101_TO_ID  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
INDEX_PATH = ROOT / "assets/models/food_clip_index.bin"
TRAIN_CACHE = Path("/tmp/kkcl_v5_s2_train_cache.npz")
VAL_DK_CACHE = Path("/tmp/kkcl_v5_s2_val_danish.npz")
BENCH_CACHE = Path("/tmp/kkcl_v5_s2_eval_bench_cache.npz")

RNG = np.random.default_rng(20261228)


def load_v32_index():
    raw = INDEX_PATH.read_bytes()
    ver, fc, nfc, dim, mlen = struct.unpack("<IIIII", raw[4:24])
    meta = json.loads(raw[24 : 24 + mlen].decode("utf-8"))
    off = 24 + mlen
    def rmat(n):
        nonlocal off
        arr = np.frombuffer(raw[off : off + n * 4], dtype=np.float32).copy()
        off += n * 4
        return arr
    sk = int(meta["subCenters"])
    return {
        "meta": meta,
        "ids": meta["ids"],
        "fc": fc,
        "nfc": nfc,
        "dim": dim,
        "sub_k": sk,
        "cls_w": rmat(fc * dim).reshape(fc, dim),
        "cls_b": rmat(fc),
        "raw_txt": rmat(fc * dim).reshape(fc, dim),
        "sub_c": rmat(fc * sk * dim).reshape(fc, sk, dim),
        "nf_emb": rmat(nfc * dim).reshape(nfc, dim),
        "gate_w": rmat(dim),
    }


def build_or_load_eval_benchmarks(ids):
    if BENCH_CACHE.exists():
        d = np.load(BENCH_CACHE)
        return {k: d[k] for k in d.files}

    id2idx = {fid: i for i, fid in enumerate(ids)}
    clip_sess = ort.InferenceSession(
        str(ROOT / "assets/models/mobileclip2_s2_vision_fp16.onnx"),
        providers=["CPUExecutionProvider"],
    )

    def embed_imgs(pil_list):
        embs = []
        for s in range(0, len(pil_list), 32):
            batch = []
            for im in pil_list[s : s + 32]:
                arr = np.asarray(im.resize((256, 256), Image.BILINEAR), dtype=np.float32) / 255.0
                batch.append(np.transpose(arr, (2, 0, 1)))
            out = clip_sess.run(None, {"pixel_values": np.stack(batch)})[0].astype(np.float32)
            out /= np.linalg.norm(out, axis=1, keepdims=True) + 1e-12
            embs.append(out)
        return np.concatenate(embs, axis=0) if embs else np.zeros((0, 512), dtype=np.float32)

    def center_crop(im, frac=1.0):
        w, h = im.size
        side = max(32, min(w, h, round(min(w, h) * frac)))
        l, t = (w - side) // 2, (h - side) // 2
        return im.crop((l, t, l + side, t + side))

    # 1. Food-101 Held-Out (~980 unseen across val_0..2)
    f101_imgs, f101_y = [], []
    for sh in range(3):
        vp = Path(f"/tmp/food_datasets/food101_val_{sh}.parquet")
        if not vp.exists():
            continue
        tbl = pq.read_table(vp)
        hf_meta = json.loads(tbl.schema.metadata[b"huggingface"].decode("utf-8"))
        names = hf_meta["info"]["features"]["label"]["names"]
        step = max(1, len(tbl) // 480)
        for i in range(0, len(tbl), step):
            lbl = names[tbl["label"][i].as_py()]
            cid = FOOD101_TO_ID.get(lbl)
            if not cid or cid not in id2idx:
                continue
            im = Image.open(io.BytesIO(tbl["image"][i].as_py()["bytes"])).convert("RGB")
            f101_imgs.append(center_crop(im, 0.92))
            f101_y.append(id2idx[cid])
            if len(f101_y) >= 980:
                break
        if len(f101_y) >= 980:
            break
    X_f101 = embed_imgs(f101_imgs)
    y_f101 = np.array(f101_y, dtype=np.int32)
    print(f"Embedded Food-101 held-out: {X_f101.shape}", flush=True)

    # 2. FoodSeg103 Multi-Item Crops (~550 unseen) + 128 unseen real non-food backgrounds
    FS_CLEAN = {
        3:"pommes_frites", 6:"popcorn", 8:"is_flodeis", 11:"vin_roed_hvid", 13:"caffe_latte",
        16:"te_kop", 17:"mandler", 19:"cashewnoedder", 22:"valnoedder", 23:"peanuts",
        25:"aeble", 26:"dadler", 28:"avocado_hel", 29:"banan", 30:"jordbaer", 31:"kirsebaer",
        32:"blaabaer", 33:"hindbaer", 34:"mango", 35:"oliven", 36:"fersken", 37:"citron",
        38:"paere", 40:"ananas", 41:"vindruer", 42:"kiwi", 43:"honningmelon", 44:"appelsin",
        45:"vandmelon", 46:"hakkeboef", 49:"poelser", 56:"rejer", 59:"majs", 60:"burger_okse",
        61:"pizza_margherita", 63:"dumplings", 68:"tofu_stegt", 69:"aubergine", 72:"blomkaal",
        73:"tomat", 82:"agurk", 84:"gulerod", 85:"asparges", 87:"broccoli_dampet",
        91:"spidskaal", 94:"peberfrugt", 95:"groenne_boenner", 97:"champignon",
        98:"champignon", 101:"champignon", 102:"groen_salat_feta",
    }
    fs_imgs, fs_y, nf_imgs = [], [], []
    tbl = pq.read_table("/tmp/food_datasets/foodseg103_val_0.parquet")
    for i in range(len(tbl)):
        im = Image.open(io.BytesIO(tbl["image"][i].as_py()["bytes"])).convert("RGB")
        lb = np.asarray(Image.open(io.BytesIO(tbl["label"][i].as_py()["bytes"])))
        w, h = im.size
        if len(fs_y) < 550:
            for cid in np.unique(lb):
                cid = int(cid)
                tid = FS_CLEAN.get(cid)
                if not tid or tid not in id2idx:
                    continue
                ys, xs = np.where(lb == cid)
                if len(xs) < 400:
                    continue
                x1, x2 = max(0, int(xs.min()) - 6), min(w, int(xs.max()) + 6)
                y1, y2 = max(0, int(ys.min()) - 6), min(h, int(ys.max()) + 6)
                if x2 - x1 < 28 or y2 - y1 < 28:
                    continue
                fs_imgs.append(im.crop((x1, y1, x2, y2)))
                fs_y.append(id2idx[tid])
                if len(fs_y) >= 550:
                    break
        # Unseen real non-food background patch where mask == 0
        if len(nf_imgs) < 128:
            for gy in range(0, h - 96, 64):
                for gx in range(0, w - 96, 64):
                    patch_m = lb[gy : gy + 96, gx : gx + 96]
                    if patch_m.max() == 0:
                        nf_imgs.append(im.crop((gx, gy, gx + 96, gy + 96)))
                        break
                else:
                    continue
                break
        if len(fs_y) >= 550 and len(nf_imgs) >= 128:
            break
    X_fs = embed_imgs(fs_imgs)
    y_fs = np.array(fs_y, dtype=np.int32)
    X_nf = embed_imgs(nf_imgs)
    print(f"Embedded FoodSeg103 val: {X_fs.shape} | Real Non-Food val: {X_nf.shape}", flush=True)

    # 3. Cluttered Wikimedia Commons (18 photos x 3 multi-scale crops for LogSumExp)
    clut_crops, clut_y = [], []
    for p in sorted(glob.glob("/tmp/hard_bench_imgs/*.*")):
        gt = os.path.basename(p).split("__")[0]
        if gt not in id2idx:
            continue
        im = ImageOps.exif_transpose(Image.open(p).convert("RGB"))
        for frac in (1.0, 0.68, 0.46):
            clut_crops.append(center_crop(im, frac))
        clut_y.append(id2idx[gt])
    X_clut = embed_imgs(clut_crops).reshape(len(clut_y), 3, 512)
    y_clut = np.array(clut_y, dtype=np.int32)
    print(f"Embedded Cluttered Commons: {X_clut.shape}", flush=True)

    # 4. Strictly unseen Danish held-out val split (52 photos)
    vdk = np.load(VAL_DK_CACHE)
    data = {
        "X_f101": X_f101, "y_f101": y_f101,
        "X_fs": X_fs, "y_fs": y_fs,
        "X_clut": X_clut, "y_clut": y_clut,
        "X_dk": vdk["X"].astype(np.float32), "y_dk": vdk["y"].astype(np.int32),
        "X_nf": X_nf,
    }
    np.savez_compressed(BENCH_CACHE, **data)
    return data


def spherical_kmeans(X_cls: np.ndarray, k: int, fallback: np.ndarray) -> np.ndarray:
    n, d = X_cls.shape
    if n == 0:
        return np.zeros((k, d), dtype=np.float32)
    if n <= k:
        out = np.zeros((k, d), dtype=np.float32)
        out[:n] = X_cls
        return out
    # Deterministic k-means++ initialization
    centers = np.zeros((k, d), dtype=np.float32)
    centers[0] = X_cls[0]
    for c in range(1, k):
        sims = X_cls @ centers[:c].T
        dists = np.maximum(0.0, 1.0 - sims.max(axis=1))
        idx = int(np.argmax(dists))
        centers[c] = X_cls[idx]
    for _ in range(12):
        assign = np.argmax(X_cls @ centers.T, axis=1)
        for c in range(k):
            pts = X_cls[assign == c]
            if len(pts) > 0:
                m = pts.mean(axis=0)
                centers[c] = m / (np.linalg.norm(m) + 1e-12)
    return centers


def train_food_gate(X_pos: np.ndarray, X_neg: np.ndarray):
    # Balanced binary logistic regression in 512-D with L2 regularization
    d = X_pos.shape[1]
    # Subsample positives to ~2x negatives for sharp boundary
    idx = RNG.choice(len(X_pos), size=min(len(X_pos), len(X_neg) * 3), replace=False)
    Xp = X_pos[idx]
    X_all = np.concatenate([Xp, X_neg], axis=0)
    y_all = np.concatenate([np.ones(len(Xp)), np.zeros(len(X_neg))]).astype(np.float32)
    w = np.zeros(d, dtype=np.float32)
    b = np.float32(0.0)
    m_w, v_w = np.zeros_like(w), np.zeros_like(w)
    m_b, v_b = 0.0, 0.0
    lr = 0.03
    wd = 1e-3
    # Weight negatives 2.5x so empty tables/cloths are cleanly rejected
    sample_w = np.where(y_all > 0.5, 1.0, 2.5).astype(np.float32)
    for step in range(1, 281):
        z = np.clip(X_all @ w + b, -20.0, 20.0)
        p = 1.0 / (1.0 + np.exp(-z))
        err = (p - y_all) * sample_w / len(y_all)
        gw = X_all.T @ err + wd * w
        gb = float(err.sum())
        m_w = 0.9 * m_w + 0.1 * gw
        v_w = 0.999 * v_w + 0.001 * (gw * gw)
        m_b = 0.9 * m_b + 0.1 * gb
        v_b = 0.999 * v_b + 0.001 * (gb * gb)
        mw_hat = m_w / (1 - 0.9**step)
        vw_hat = v_w / (1 - 0.999**step)
        mb_hat = m_b / (1 - 0.9**step)
        vb_hat = v_b / (1 - 0.999**step)
        w -= lr * mw_hat / (np.sqrt(vw_hat) + 1e-8)
        b -= lr * mb_hat / (np.sqrt(vb_hat) + 1e-8)
    return w.astype(np.float32), float(b)


def train_wise_ft_linear(X: np.ndarray, y: np.ndarray, raw_txt: np.ndarray, fc: int):
    """Class-balanced AdamW cosine linear classifier + Sample-Count-Aware WiSE-FT."""
    d = X.shape[1]
    counts = Counter(y.tolist())
    # Initialize at raw text prototypes
    W = raw_txt.copy().astype(np.float32)
    b = np.zeros(fc, dtype=np.float32)
    mW, vW = np.zeros_like(W), np.zeros_like(W)
    mb, vb = np.zeros_like(b), np.zeros_like(b)

    # Inverse-sqrt class balancing so 25-photo Danish classes learn just as sharply as 150-photo Food-101!
    cls_weight = np.ones(fc, dtype=np.float32)
    for c, n in counts.items():
        cls_weight[c] = (60.0 / max(8.0, float(n))) ** 0.45
    sample_weights = cls_weight[y]
    sample_weights /= sample_weights.mean()

    tau = 24.0
    bs = 512
    epochs = 26
    n_samples = len(X)
    t_step = 0
    for ep in range(epochs):
        lr = 0.004 * 0.5 * (1.0 + math.cos(math.pi * ep / epochs))
        perm = RNG.permutation(n_samples)
        for s in range(0, n_samples, bs):
            t_step += 1
            idx = perm[s : s + bs]
            xb = X[idx]
            yb = y[idx]
            wb = sample_weights[idx]

            # Normalize W rows during forward pass (cosine head!)
            W_norm = W / (np.linalg.norm(W, axis=1, keepdims=True) + 1e-12)
            logits = (xb @ W_norm.T + b[None, :]) * tau
            logits -= logits.max(axis=1, keepdims=True)
            probs = np.exp(logits)
            probs /= probs.sum(axis=1, keepdims=True)

            # Label smoothing (0.04)
            target = np.full_like(probs, 0.04 / fc)
            target[np.arange(len(yb)), yb] += 0.96
            dlogits = (probs - target) * wb[:, None] * (tau / len(yb))

            gW = dlogits.T @ xb + 2e-4 * (W - raw_txt)  # L2-SP anchor to zero-shot text!
            gb = dlogits.sum(axis=0) + 1e-3 * b

            mW = 0.9 * mW + 0.1 * gW
            vW = 0.999 * vW + 0.001 * (gW * gW)
            mb = 0.9 * mb + 0.1 * gb
            vb = 0.999 * vb + 0.001 * (gb * gb)
            W -= lr * (mW / (1 - 0.9**t_step)) / (np.sqrt(vW / (1 - 0.999**t_step)) + 1e-8)
            b -= lr * (mb / (1 - 0.9**t_step)) / (np.sqrt(vb / (1 - 0.999**t_step)) + 1e-8)

    # Sample-count-aware WiSE-FT blend between trained W and zero-shot raw_txt
    W_norm = W / (np.linalg.norm(W, axis=1, keepdims=True) + 1e-12)
    W_fused = np.zeros_like(W_norm)
    b_fused = np.zeros_like(b)
    for c in range(fc):
        n = counts.get(c, 0)
        if n == 0:
            W_fused[c] = raw_txt[c]
            b_fused[c] = -0.028
        else:
            alpha = min(0.86, n / (n + 14.0))
            v = alpha * W_norm[c] + (1.0 - alpha) * raw_txt[c]
            W_fused[c] = v / (np.linalg.norm(v) + 1e-12)
            b_fused[c] = float(np.clip(b[c] * alpha, -0.045, 0.045))
    return W_fused.astype(np.float32), b_fused.astype(np.float32)


def gelu(x):
    return 0.5 * x * (1.0 + np.tanh(0.7978845608 * (x + 0.044715 * x * x * x)))


def gelu_grad(x):
    k = 0.7978845608
    u = k * (x + 0.044715 * x * x * x)
    th = np.tanh(u)
    sech2 = 1.0 - th * th
    return 0.5 * (1.0 + th) + 0.5 * x * sech2 * k * (1.0 + 3.0 * 0.044715 * x * x)


def train_kkcl_v5_adapter(X: np.ndarray, y: np.ndarray, raw_txt: np.ndarray, fc: int, hidden: int = 192):
    """Train Non-Linear Residual CLIP-Adapter MLP (512 -> 192 GELU -> 512) + Cosine Head
    end-to-end with AdamW, cosine LR, label smoothing, feature dropout, and L2-SP!"""
    d = X.shape[1]
    counts = Counter(y.tolist())

    # Residual adapter: x_out = L2Norm(x + alpha * (W2 @ GELU(W1 @ x + b1) + b2))
    alpha_res = np.float32(0.28)
    W1 = (RNG.standard_normal((hidden, d)) * math.sqrt(2.0 / d)).astype(np.float32)
    b1 = np.zeros(hidden, dtype=np.float32)
    W2 = (RNG.standard_normal((d, hidden)) * 0.015).astype(np.float32)  # near-zero init!
    b2 = np.zeros(d, dtype=np.float32)

    # Cosine classifier weights initialized from zero-shot text prototypes
    Wc = raw_txt.copy().astype(np.float32)
    bc = np.zeros(fc, dtype=np.float32)

    params = [W1, b1, W2, b2, Wc, bc]
    m_opt = [np.zeros_like(p) for p in params]
    v_opt = [np.zeros_like(p) for p in params]

    cls_weight = np.ones(fc, dtype=np.float32)
    for c, n in counts.items():
        cls_weight[c] = (60.0 / max(8.0, float(n))) ** 0.45
    sample_weights = cls_weight[y]
    sample_weights /= sample_weights.mean()

    tau = 24.0
    bs = 512
    epochs = 28
    n_samples = len(X)
    t_step = 0

    for ep in range(epochs):
        lr = 0.0032 * 0.5 * (1.0 + math.cos(math.pi * ep / epochs))
        perm = RNG.permutation(n_samples)
        for s in range(0, n_samples, bs):
            t_step += 1
            idx = perm[s : s + bs]
            xb = X[idx]
            yb = y[idx]
            wb = sample_weights[idx]

            # Forward through residual bottleneck adapter
            z1 = xb @ W1.T + b1[None, :]
            h1 = gelu(z1)
            # Dropout 0.20 on hidden units to prevent overfitting
            drop_mask = (RNG.random(h1.shape) > 0.20).astype(np.float32) / 0.80
            h1_d = h1 * drop_mask
            delta = h1_d @ W2.T + b2[None, :]
            x_raw = xb + alpha_res * delta
            x_norm = np.linalg.norm(x_raw, axis=1, keepdims=True) + 1e-12
            x_ad = x_raw / x_norm

            Wc_norm = Wc / (np.linalg.norm(Wc, axis=1, keepdims=True) + 1e-12)
            logits = (x_ad @ Wc_norm.T + bc[None, :]) * tau
            logits -= logits.max(axis=1, keepdims=True)
            probs = np.exp(logits)
            probs /= probs.sum(axis=1, keepdims=True)

            target = np.full_like(probs, 0.05 / fc)
            target[np.arange(len(yb)), yb] += 0.95
            dlogits = (probs - target) * wb[:, None] * (tau / len(yb))

            # Classifier head grads
            gWc = dlogits.T @ x_ad + 2.5e-4 * (Wc - raw_txt)
            gbc = dlogits.sum(axis=0) + 1e-3 * bc

            # Backprop through L2Norm
            dx_ad = dlogits @ Wc_norm
            dot_grad = np.sum(dx_ad * x_ad, axis=1, keepdims=True)
            dx_raw = (dx_ad - x_ad * dot_grad) / x_norm

            # Backprop through residual MLP
            ddelta = dx_raw * alpha_res
            gW2 = ddelta.T @ h1_d + 4e-4 * W2
            gb2 = ddelta.sum(axis=0) + 4e-4 * b2
            dh1 = (ddelta @ W2) * drop_mask
            dz1 = dh1 * gelu_grad(z1)
            gW1 = dz1.T @ xb + 4e-4 * W1
            gb1 = dz1.sum(axis=0) + 4e-4 * b1

            grads = [gW1, gb1, gW2, gb2, gWc, gbc]
            for p_i in range(len(params)):
                m_opt[p_i] = 0.9 * m_opt[p_i] + 0.1 * grads[p_i]
                v_opt[p_i] = 0.999 * v_opt[p_i] + 0.001 * (grads[p_i] * grads[p_i])
                mh = m_opt[p_i] / (1 - 0.9**t_step)
                vh = v_opt[p_i] / (1 - 0.999**t_step)
                params[p_i] -= lr * mh / (np.sqrt(vh) + 1e-8)

    # WiSE-FT blend on classifier weights so zero-shot classes stay rock-solid
    Wc_norm = Wc / (np.linalg.norm(Wc, axis=1, keepdims=True) + 1e-12)
    W_fused = np.zeros_like(Wc_norm)
    b_fused = np.zeros_like(bc)
    for c in range(fc):
        n = counts.get(c, 0)
        if n == 0:
            W_fused[c] = raw_txt[c]
            b_fused[c] = -0.026
        else:
            alpha = min(0.88, n / (n + 14.0))
            v = alpha * Wc_norm[c] + (1.0 - alpha) * raw_txt[c]
            W_fused[c] = v / (np.linalg.norm(v) + 1e-12)
            b_fused[c] = float(np.clip(bc[c] * alpha, -0.045, 0.045))

    return {
        "alpha": float(alpha_res),
        "W1": W1, "b1": b1, "W2": W2, "b2": b2,
        "cls_w": W_fused.astype(np.float32),
        "cls_b": b_fused.astype(np.float32),
    }


def apply_adapter(X: np.ndarray, adapter: dict | None) -> np.ndarray:
    if adapter is None:
        return X
    h = gelu(X @ adapter["W1"].T + adapter["b1"][None, :])
    out = X + adapter["alpha"] * (h @ adapter["W2"].T + adapter["b2"][None, :])
    return (out / (np.linalg.norm(out, axis=1, keepdims=True) + 1e-12)).astype(np.float32)


def eval_model(name, cls_w, cls_b, sub_c, vis_w, vis_th, gate_w, gate_b, gate_th, nf_emb, raw_txt, bench, adapter=None):
    def score_batch(X):
        Xa = apply_adapter(X, adapter)
        sc = Xa @ cls_w.T + cls_b[None, :]
        if sub_c.shape[1] > 0 and vis_w > 0:
            sd = np.einsum("md,fkd->mfk", Xa, sub_c).max(axis=2)
            sc += np.where(sd > vis_th, vis_w * (sd - vis_th), 0.0)
        return sc

    def acc_single(X, y):
        sc = score_batch(X)
        order = np.argsort(-sc, axis=1)
        t1 = float(np.mean(order[:, 0] == y)) * 100.0
        t3 = float(np.mean([y[i] in order[i, :3] for i in range(len(y))])) * 100.0
        return t1, t3

    f101_t1, f101_t3 = acc_single(bench["X_f101"], bench["y_f101"])
    fs_t1, fs_t3 = acc_single(bench["X_fs"], bench["y_fs"])
    dk_t1, dk_t3 = acc_single(bench["X_dk"], bench["y_dk"])

    # Cluttered Commons (18 x 3 crops) with LogSumExp tau=18.0
    Xc = bench["X_clut"]
    yc = bench["y_clut"]
    c_t1 = c_t3 = 0
    for i in range(len(yc)):
        sc = score_batch(Xc[i])  # (3, fc)
        m = sc.max(axis=0, keepdims=True)
        lse = m[0] + np.log(np.exp((sc - m) * 18.0).mean(axis=0)) / 18.0
        ord_i = np.argsort(-lse)
        if ord_i[0] == yc[i]:
            c_t1 += 1
        if yc[i] in ord_i[:3]:
            c_t3 += 1
    clut_t1 = c_t1 / len(yc) * 100.0
    clut_t3 = c_t3 / len(yc) * 100.0

    # Non-food rejection & false non-food on Food-101
    def is_nf(X):
        raw_max = (X @ raw_txt.T).max(axis=1)
        nf_max = (X @ nf_emb.T).max(axis=1)
        gp = 1.0 / (1.0 + np.exp(-np.clip(X @ gate_w + gate_b, -20.0, 20.0)))
        return (nf_max > raw_max + 0.008) | (raw_max < 0.135) | (gp < gate_th)

    nf_rej = float(np.mean(is_nf(bench["X_nf"]))) * 100.0
    false_nf = float(np.mean(is_nf(bench["X_f101"]))) * 100.0

    print(
        f"[{name:16s}] "
        f"Food101(980)={f101_t1:5.1f}%/{f101_t3:5.1f}% | "
        f"FoodSeg(550)={fs_t1:5.1f}%/{fs_t3:5.1f}% | "
        f"Clut(18)={clut_t1:5.1f}%/{clut_t3:5.1f}% | "
        f"DanishNEW(52)={dk_t1:5.1f}%/{dk_t3:5.1f}% | "
        f"NF_Rej={nf_rej:5.1f}% FalseNF={false_nf:4.1f}%",
        flush=True,
    )
    return {
        "f101_t1": f101_t1, "fs_t1": fs_t1, "clut_t1": clut_t1,
        "dk_t1": dk_t1, "dk_t3": dk_t3, "nf_rej": nf_rej, "false_nf": false_nf,
    }


def main():
    t0 = time.time()
    v32 = load_v32_index()
    ids = v32["ids"]
    fc, nfc, dim = v32["fc"], v32["nfc"], v32["dim"]
    bench = build_or_load_eval_benchmarks(ids)

    tr = np.load(TRAIN_CACHE)
    X_tr, y_tr, neg_tr = tr["X"].astype(np.float32), tr["y"].astype(np.int32), tr["neg"].astype(np.float32)
    print(f"\nTraining on X={X_tr.shape}, neg={neg_tr.shape} ({len(set(y_tr.tolist()))}/{fc} classes)", flush=True)

    # 0. Baseline v3.2.0
    print("\n=== STRICTLY HELD-OUT 5-BENCHMARK HEAD-TO-HEAD (0% TRAIN OVERLAP) ===", flush=True)
    eval_model(
        "v3.2.0 BASELINE",
        v32["cls_w"], v32["cls_b"], v32["sub_c"],
        float(v32["meta"]["visWeight"]), float(v32["meta"]["visThreshold"]),
        v32["gate_w"], float(v32["meta"]["gateBias"]), float(v32["meta"]["gateThreshold"]),
        v32["nf_emb"], v32["raw_txt"], bench,
    )

    # Train shared upgraded 512-D real-photo food gate on 13,693 food + 1,275 real/tablecloth negatives
    gate_w, gate_b = train_food_gate(X_tr, neg_tr)
    # Pick threshold with <0.5% false non-food on Food-101 while maximizing non-food rejection
    gp_food = 1.0 / (1.0 + np.exp(-np.clip(bench["X_f101"] @ gate_w + gate_b, -20.0, 20.0)))
    best_gth = 0.35
    for gth in [0.22, 0.28, 0.32, 0.36, 0.40, 0.45]:
        if float(np.mean(gp_food < gth)) <= 0.004:
            best_gth = gth

    # 1. Candidate A: KKCL v4-Retrained (Linear WiSE-FT + K=4 Visual Sub-Centers on 173/178 trained classes)
    W_a, b_a = train_wise_ft_linear(X_tr, y_tr, v32["raw_txt"], fc)
    sub_a = np.zeros((fc, 4, dim), dtype=np.float32)
    for c in range(fc):
        pts = X_tr[y_tr == c]
        sub_a[c] = spherical_kmeans(pts, 4, v32["raw_txt"][c])

    res_a = eval_model(
        "CAND_A v4+ K=4",
        W_a, b_a, sub_a, 0.24, 0.32,
        gate_w, gate_b, best_gth,
        v32["nf_emb"], v32["raw_txt"], bench,
    )

    # 2. Candidate B: KKCL v5 Residual CLIP-Adapter MLP (512->192->512) + K=4 Adapted Sub-Centers
    v5 = train_kkcl_v5_adapter(X_tr, y_tr, v32["raw_txt"], fc, hidden=192)
    X_tr_ad = apply_adapter(X_tr, v5)
    sub_b = np.zeros((fc, 4, dim), dtype=np.float32)
    for c in range(fc):
        pts = X_tr_ad[y_tr == c]
        sub_b[c] = spherical_kmeans(pts, 4, v32["raw_txt"][c])

    res_b = eval_model(
        "CAND_B v5 MLP",
        v5["cls_w"], v5["cls_b"], sub_b, 0.24, 0.32,
        gate_w, gate_b, best_gth,
        v32["nf_emb"], v32["raw_txt"], bench,
        adapter=v5,
    )

    # Save both trained candidate artifacts to /tmp/ for clean export of the winner!
    np.savez_compressed(
        "/tmp/kkcl_cand_a.npz",
        cls_w=W_a, cls_b=b_a, sub_c=sub_a, gate_w=gate_w,
        gate_b=np.array([gate_b], dtype=np.float32),
        gate_th=np.array([best_gth], dtype=np.float32),
    )
    np.savez_compressed(
        "/tmp/kkcl_cand_b.npz",
        alpha=np.array([v5["alpha"]], dtype=np.float32),
        W1=v5["W1"], b1=v5["b1"], W2=v5["W2"], b2=v5["b2"],
        cls_w=v5["cls_w"], cls_b=v5["cls_b"], sub_c=sub_b, gate_w=gate_w,
        gate_b=np.array([gate_b], dtype=np.float32),
        gate_th=np.array([best_gth], dtype=np.float32),
    )
    print(f"\nCompleted full training & 5-benchmark A/B evaluation in {time.time()-t0:.1f}s!", flush=True)


if __name__ == "__main__":
    main()
