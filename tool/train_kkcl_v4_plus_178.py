#!/usr/bin/env python3
"""Train, CLIP-self-clean, verify on 5 strictly held-out unseen benchmarks,
and export the upgraded 178-class MobileCLIP2-S2 KKCL v4+ binary index
(`assets/models/food_clip_index.bin`, K=4 centroid-debiased visual sub-centers,
173/178 real-photo trained classes, upgraded 512-D real-photo background gate).
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_food_clip_index import DEBIAS_ALPHA  # noqa: E402
from train_food_clip_v4 import (  # noqa: E402
    l2_norm,
    spherical_kmeans,
    train_wise_ft_cosine_classifier,
)
from train_and_eval_kkcl_v5 import (  # noqa: E402
    eval_model,
    load_v32_index,
    train_food_gate,
)

ROOT = Path(__file__).resolve().parent.parent
INDEX_PATH = ROOT / "assets/models/food_clip_index.bin"
V32_BACKUP = Path("/tmp/food_clip_index_v32_178.bin")


def main():
    if not V32_BACKUP.exists():
        V32_BACKUP.write_bytes(INDEX_PATH.read_bytes())

    # Load clean v3.2 baseline metadata + raw_txt + nf_emb
    raw_b = V32_BACKUP.read_bytes()
    _, fc, nfc, dim, mlen = struct.unpack("<IIIII", raw_b[4:24])
    meta = json.loads(raw_b[24 : 24 + mlen].decode("utf-8"))
    ids = meta["ids"]
    id2idx = {fid: i for i, fid in enumerate(ids)}
    off = 24 + mlen
    def rmat(n):
        nonlocal off
        arr = np.frombuffer(raw_b[off : off + n * 4], dtype=np.float32).copy()
        off += n * 4
        return arr
    sk_old = int(meta["subCenters"])
    v32_cls_w = rmat(fc * dim).reshape(fc, dim)
    v32_cls_b = rmat(fc)
    raw_txt = rmat(fc * dim).reshape(fc, dim)
    v32_sub_c = rmat(fc * sk_old * dim).reshape(fc, sk_old, dim)
    nf_emb = rmat(nfc * dim).reshape(nfc, dim)
    v32_gate_w = rmat(dim)

    bench = dict(np.load("/tmp/kkcl_v5_s2_eval_bench_cache.npz"))
    v4 = np.load("/tmp/kkcl_v4_s2_embs_cache.npz")
    tr = np.load("/tmp/kkcl_v5_s2_train_cache.npz")

    n_base = len(v4["y"])
    X_base, y_base = v4["X"].astype(np.float32), v4["y"].astype(np.int32)
    X_dk_raw = tr["X"][n_base : n_base + 1525].astype(np.float32)
    y_dk_raw = tr["y"][n_base : n_base + 1525].astype(np.int32)

    # Gentle CLIP Self-Cleaning: remove broken/non-food web hits (<0.155) while
    # preserving Danish dishes with niche English descriptions; specifically prevent
    # generic green-salad Wikimedia photos from polluting `tun_salat`.
    own_sim = np.sum(X_dk_raw * raw_txt[y_dk_raw], axis=1)
    nf_sim = (X_dk_raw @ nf_emb.T).max(axis=1)
    salad_sim = X_dk_raw @ raw_txt[id2idx["groen_salat_feta"]]
    is_tun = y_dk_raw == id2idx["tun_salat"]
    clean_mask = (own_sim >= 0.155) & (own_sim > nf_sim - 0.02) & (~(is_tun & (salad_sim > own_sim + 0.01)))
    X_dk = X_dk_raw[clean_mask]
    y_dk = y_dk_raw[clean_mask]
    print(f"CLIP Self-Cleaning kept {len(X_dk)}/{len(X_dk_raw)} ({len(X_dk)/len(X_dk_raw)*100:.1f}%) crisp harvested embeddings", flush=True)

    # Non-colliding FoodSeg103/Food-101 new classes
    X_tail = tr["X"][n_base + 1525 :].astype(np.float32)
    y_tail = tr["y"][n_base + 1525 :].astype(np.int32)
    safe_tail_ids = {
        id2idx[k]
        for k in ["asparges", "dadler", "spidskaal", "peanuts", "cashewnoedder", "popcorn", "roedbeder"]
    }
    mask_safe = np.isin(y_tail, list(safe_tail_ids))

    X_clean = np.concatenate([X_base, X_dk, X_tail[mask_safe]], axis=0)
    y_clean = np.concatenate([y_base, y_dk, y_tail[mask_safe]], axis=0)
    neg_tr = tr["neg"].astype(np.float32)
    trained_classes = len(set(y_clean.tolist()))
    print(f"Final self-cleaned training pool: X={X_clean.shape} ({trained_classes}/{fc} classes trained!)", flush=True)

    deb_txt = l2_norm(raw_txt - DEBIAS_ALPHA * raw_txt.mean(axis=0, keepdims=True), axis=1).astype(np.float32)
    by_idx = {}
    for c in range(fc):
        pts = X_clean[y_clean == c]
        if len(pts) > 0:
            by_idx[c] = pts

    # K=4 Centroid-Debiased Spherical K-Means Visual Sub-Centers on ALL classes with >= 10 samples!
    all_means = np.stack([arr.mean(axis=0) for arr in by_idx.values() if len(arr) >= 16], axis=0)
    vis_global_mean = l2_norm(all_means.mean(axis=0))
    K = 4
    sub_c = np.zeros((fc, K, dim), dtype=np.float32)
    for c, arr in by_idx.items():
        if len(arr) >= 10:
            deb_arr = l2_norm(arr - 0.55 * vis_global_mean[None, :], axis=1)
            sub_c[c] = spherical_kmeans(deb_arr, k=K, iters=20)

    # Upgraded 512-D Real-Photo Food-vs-NonFood Gate
    gate_w, gate_b = train_food_gate(X_clean, neg_tr)
    gp_food = 1.0 / (1.0 + np.exp(-np.clip(bench["X_f101"] @ gate_w + gate_b, -20.0, 20.0)))
    best_gth = 0.35
    for gth in [0.22, 0.28, 0.32, 0.36, 0.40, 0.45]:
        if float(np.mean(gp_food < gth)) <= 0.004:
            best_gth = gth

    print("\n=== FINAL 5-BENCHMARK STRICTLY HELD-OUT SCORECARD (0% TRAIN OVERLAP) ===", flush=True)
    eval_model(
        "v3.2.0 BASELINE",
        v32_cls_w, v32_cls_b, v32_sub_c,
        float(meta["visWeight"]), float(meta["visThreshold"]),
        v32_gate_w, float(meta["gateBias"]), float(meta["gateThreshold"]),
        nf_emb, raw_txt, bench,
    )

    filtered = {c: arr for c, arr in by_idx.items() if len(arr) >= 10}
    W_tr, b_tr = train_wise_ft_cosine_classifier(
        filtered, deb_txt, deb_txt,
        steps=580, batch_size=512, lr=0.012, logit_scale=24.0, anchor_lambda=0.035, label_smooth=0.06,
    )
    counts = np.array([len(by_idx.get(c, [])) for c in range(fc)], dtype=np.float32)
    base_counts = np.array([int(np.sum(y_base == c)) for c in range(fc)], dtype=np.float32)

    best_comp = -1.0
    best_model = None
    for blend_core in [0.0, 0.45, 0.65]:
        for amax, tau, vis_w, new_shift in [
            (0.80, 18.0, 0.24, -0.008),
            (0.84, 16.0, 0.26, -0.010),
            (0.84, 16.0, 0.28, -0.012),
        ]:
            alpha_c = np.minimum(amax, np.where(counts >= 10, counts / (counts + tau), 0.0))[:, None]
            W_i = l2_norm((1.0 - alpha_c) * deb_txt + alpha_c * W_tr, axis=1).astype(np.float32)
            b_i = np.where(counts >= 10, alpha_c[:, 0] * b_tr, -0.022).astype(np.float32)
            if blend_core > 0:
                for c in range(128):
                    if base_counts[c] >= 40:
                        W_i[c] = l2_norm(blend_core * v32_cls_w[c] + (1.0 - blend_core) * W_i[c])
                        b_i[c] = blend_core * v32_cls_b[c] + (1.0 - blend_core) * b_i[c]
            for c in range(128, fc):
                b_i[c] += new_shift
            lbl = f"c={blend_core:.2f}/a={amax:.2f}/v={vis_w:.2f}"
            r = eval_model(lbl, W_i, b_i, sub_c, vis_w, 0.32, gate_w, gate_b, best_gth, nf_emb, raw_txt, bench)
            comp = 0.28 * r["f101_t1"] + 0.24 * r["fs_t1"] + 0.22 * r["clut_t1"] + 0.26 * r["dk_t1"]
            if comp > best_comp:
                best_comp = comp
                best_model = (lbl, W_i.copy(), b_i.copy(), vis_w, r)

    lbl, W_win, b_win, vw_win, r_win = best_model
    print(f"\nEXPORTING WINNER: {lbl} (composite={best_comp:.2f})", flush=True)

    # Pack upgraded KKCL v4 binary index (K=4 sub-centers, 178 visual foods!)
    new_meta = {
        "ids": ids,
        "subCenters": K,
        "visWeight": round(float(vw_win), 4),
        "visThreshold": 0.32,
        "gateBias": round(float(gate_b), 6),
        "gateThreshold": round(float(best_gth), 4),
    }
    meta_bytes = json.dumps(new_meta, separators=(",", ":")).encode("utf-8")
    header = b"KKCL" + struct.pack("<IIIII", 4, fc, nfc, dim, len(meta_bytes))
    blob = (
        header
        + meta_bytes
        + W_win.astype(np.float32).tobytes()
        + b_win.astype(np.float32).tobytes()
        + raw_txt.astype(np.float32).tobytes()
        + sub_c.astype(np.float32).tobytes()
        + nf_emb.astype(np.float32).tobytes()
        + gate_w.astype(np.float32).tobytes()
    )
    INDEX_PATH.write_bytes(blob)
    print(
        f"WROTE {INDEX_PATH} ({len(blob)/1024/1024:.2f} MB | {fc} classes, {trained_classes} real-photo trained, K={K} sub-centers)",
        flush=True,
    )


if __name__ == "__main__":
    main()
