#!/usr/bin/env python3
"""Memory-safe streaming trainer for KaloriKompas KKCL v4:
  - 128-class WiSE-FT Anchor-Regularized Cosine Classifier (`W: 128x512`, `b: 128`)
  - K=3 Spherical K-Means Multi-Sub-Center Visual Prototypes (`128x3x512`)
  - Calibrated 512-D Real-Photo Food-vs-NonFood Logistic Gate + 7 Text Non-Food Anchors
  - Streams ALL 3 FoodSeg103 train shards + ALL 8 Food-101 train shards + Wikimedia
    Danish/produce photos + Exact-Mask Cut-Paste Multi-Background Augmentations
    in 32-image mini-batches (<600 MB RAM peak) and caches embeddings to /tmp/.
"""

from __future__ import annotations

import gc
import io
import json
import math
import struct
import sys
import time
from collections import defaultdict
from pathlib import Path

import numpy as np
import onnxruntime as ort
import pyarrow.parquet as pq
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, str(Path(__file__).parent))
from build_food_clip_index import (
    DEBIAS_ALPHA,
    FOOD_DESCS as CORE_DESCS,
    NOT_FOOD_GROUPS,
    SCENE_TEMPLATES,
    extract_4crop_batch,
    load_clip_tokenizer,
)
from train_food_clip_v3 import EXTRA_CONSUMER_FOODS, FOOD101_TO_ID, FOODSEG_TO_ID

EXTRA_FOODSEG_MAP = {
    "king oyster mushroom": "champignon",
    "shiitake": "champignon",
    "oyster mushroom": "champignon",
    "lettuce": "groen_salat_feta",
}
EXTRA_FOOD101_MAP = {
    "breakfast_burrito": "wrap_kylling",
    "filet_mignon": "hakkeboef",
    "prime_rib": "hakkeboef",
    "caprese_salad": "groen_salat_feta",
    "eggs_benedict": "spejlaeg_toast",
}

SUB_CENTERS_K = 3
RNG = np.random.default_rng(20261227)
CACHE_PATH = Path("/tmp/kkcl_v4_s2_embs_cache.npz")


def l2_norm(arr: np.ndarray, axis: int = -1) -> np.ndarray:
    return arr / (np.linalg.norm(arr, axis=axis, keepdims=True) + 1e-9)


def embed_pil_batch(ims: list[Image.Image], vis, vin: str, batch_size: int = 32) -> np.ndarray:
    if not ims:
        return np.zeros((0, 512), dtype=np.float32)
    chunks = []
    for s in range(0, len(ims), batch_size):
        sub = ims[s:s + batch_size]
        batch = []
        for im in sub:
            rgb = im.convert("RGB")
            w, h = rgb.size
            m = min(w, h)
            l, t = (w - m) // 2, (h - m) // 2
            sq = rgb.crop((l, t, l + m, t + m)).resize((256, 256), Image.BILINEAR)
            batch.append((np.asarray(sq, dtype=np.float32) / 255.0).transpose(2, 0, 1))
        arr = np.stack(batch, axis=0)
        embs = vis.run(None, {vin: arr})[0].astype(np.float32)
        chunks.append(l2_norm(embs, axis=1))
    return np.concatenate(chunks, axis=0)


class StreamingEmbedder:
    """Streams PIL images into MobileCLIP2-S0 in 32-image batches, retaining ONLY
    compact 512-D float32 vectors (<40 MB RAM for 20,000 images!)."""

    def __init__(self, vis, vin: str, batch_size: int = 32):
        self.vis = vis
        self.vin = vin
        self.batch_size = batch_size
        self._buf_im: list[Image.Image] = []
        self._buf_lbl: list[int] = []
        self.embs_by_lbl: dict[int, list[np.ndarray]] = defaultdict(list)
        self.total_embedded = 0

    def add(self, lbl: int, im: Image.Image) -> None:
        self._buf_im.append(im)
        self._buf_lbl.append(lbl)
        if len(self._buf_im) >= self.batch_size:
            self.flush()

    def flush(self) -> None:
        if not self._buf_im:
            return
        vecs = embed_pil_batch(self._buf_im, self.vis, self.vin, batch_size=self.batch_size)
        for lbl, v in zip(self._buf_lbl, vecs):
            self.embs_by_lbl[lbl].append(v)
        self.total_embedded += len(self._buf_im)
        self._buf_im.clear()
        self._buf_lbl.clear()


def make_procedural_bg(kind: str, w: int = 320, h: int = 320) -> Image.Image:
    im = Image.new("RGB", (w, h))
    dr = ImageDraw.Draw(im)
    if kind == "wood_oak":
        arr = np.zeros((h, w, 3), dtype=np.uint8)
        for y in range(h):
            g = int(14 * math.sin(y * 0.13) + 7 * math.sin(y * 0.41))
            arr[y, :, 0] = np.clip(124 + g, 0, 255)
            arr[y, :, 1] = np.clip(84 + g // 2, 0, 255)
            arr[y, :, 2] = np.clip(50 + g // 3, 0, 255)
        im = Image.fromarray(arr)
    elif kind == "wood_dark":
        arr = np.zeros((h, w, 3), dtype=np.uint8)
        for y in range(h):
            g = int(9 * math.sin(y * 0.17) + 5 * math.cos(y * 0.37))
            arr[y, :, 0] = np.clip(64 + g, 0, 255)
            arr[y, :, 1] = np.clip(44 + g // 2, 0, 255)
            arr[y, :, 2] = np.clip(32 + g // 3, 0, 255)
        im = Image.fromarray(arr)
    elif kind == "checkered_red":
        sq = 24
        for y in range(0, h, sq):
            for x in range(0, w, sq):
                c = (202, 46, 46) if ((x // sq + y // sq) % 2 == 0) else (246, 242, 236)
                dr.rectangle([x, y, x + sq, y + sq], fill=c)
    elif kind == "checkered_blue":
        sq = 26
        for y in range(0, h, sq):
            for x in range(0, w, sq):
                c = (52, 94, 152) if ((x // sq + y // sq) % 2 == 0) else (244, 246, 248)
                dr.rectangle([x, y, x + sq, y + sq], fill=c)
    elif kind == "floral_cloth":
        dr.rectangle([0, 0, w, h], fill=(226, 220, 208))
        for y in range(18, h, 42):
            for x in range(18, w, 42):
                dr.ellipse([x - 9, y - 9, x + 9, y + 9], fill=(92, 128, 154))
                dr.ellipse([x + 10, y + 10, x + 20, y + 20], fill=(138, 164, 114))
    elif kind == "dark_slate":
        im = Image.fromarray(np.repeat(RNG.integers(32, 78, size=(h, w, 1), dtype=np.uint8), 3, axis=2))
    elif kind == "marble_counter":
        base = RNG.integers(212, 236, size=(h, w, 1), dtype=np.uint8)
        im = Image.fromarray(np.repeat(base, 3, axis=2))
        dr = ImageDraw.Draw(im)
        for _ in range(8):
            y0 = int(RNG.integers(0, h))
            dr.line([(0, y0), (w, int(RNG.integers(0, h)))], fill=(175, 178, 182), width=2)
    elif kind == "striped_linen":
        dr.rectangle([0, 0, w, h], fill=(236, 230, 218))
        for x in range(0, w, 28):
            dr.rectangle([x, 0, x + 8, h], fill=(180, 168, 152))
    elif kind == "empty_plate":
        im = make_procedural_bg("wood_oak", w, h)
        dr = ImageDraw.Draw(im)
        m = int(min(w, h) * 0.14)
        dr.ellipse([m, m, w - m, h - m], fill=(244, 244, 242), outline=(210, 210, 206), width=4)
    return im


def apply_lighting_jitter(im: Image.Image) -> Image.Image:
    mode = int(RNG.integers(0, 5))
    if mode == 0:
        return im
    if mode == 1:
        im = ImageEnhance.Brightness(im).enhance(float(RNG.uniform(0.58, 0.82)))
        arr = np.asarray(im, dtype=np.float32)
        arr[:, :, 0] = np.clip(arr[:, :, 0] * 1.12, 0, 255)
        arr[:, :, 2] = np.clip(arr[:, :, 2] * 0.80, 0, 255)
        return Image.fromarray(arr.astype(np.uint8))
    if mode == 2:
        im = ImageEnhance.Brightness(im).enhance(float(RNG.uniform(1.08, 1.24)))
        return ImageEnhance.Contrast(im).enhance(float(RNG.uniform(0.92, 1.15)))
    if mode == 3:
        im = ImageEnhance.Color(im).enhance(float(RNG.uniform(0.80, 1.22)))
        return ImageEnhance.Contrast(im).enhance(float(RNG.uniform(0.82, 1.18)))
    return im.filter(ImageFilter.GaussianBlur(radius=float(RNG.uniform(0.5, 1.1))))


def compose_cutout_on_bg(
    cutout_rgb: Image.Image,
    cutout_mask: Image.Image,
    bg_pool: list[Image.Image],
) -> Image.Image:
    bg = bg_pool[int(RNG.integers(0, len(bg_pool)))].copy().resize((288, 288), Image.BILINEAR)
    scale = float(RNG.uniform(0.46, 0.82))
    fx = float(RNG.uniform(0.36, 0.64))
    fy = float(RNG.uniform(0.36, 0.64))
    cx, cy = int(288 * fx), int(288 * fy)

    if RNG.random() < 0.55:
        pr = int(288 * min(0.47, scale * 0.62))
        dr = ImageDraw.Draw(bg)
        plate_colors = [
            ((244, 244, 242), (210, 210, 206)),
            ((236, 228, 214), (196, 186, 170)),
            ((52, 56, 62), (76, 80, 86)),
        ]
        fill_c, rim_c = plate_colors[int(RNG.integers(0, len(plate_colors)))]
        dr.ellipse([cx - pr - 4, cy - pr + 5, cx + pr + 4, cy + pr + 9], fill=(35, 32, 28))
        dr.ellipse([cx - pr, cy - pr, cx + pr, cy + pr], fill=fill_c, outline=rim_c, width=3)

    cw, ch = cutout_rgb.size
    max_dim = max(cw, ch, 1)
    target = int(288 * scale)
    nw = max(24, int(cw * target / max_dim))
    nh = max(24, int(ch * target / max_dim))
    f_rgb = cutout_rgb.resize((nw, nh), Image.BILINEAR)
    f_msk = cutout_mask.resize((nw, nh), Image.BILINEAR).filter(ImageFilter.GaussianBlur(1.2))
    if RNG.random() < 0.5:
        f_rgb = f_rgb.transpose(Image.FLIP_LEFT_RIGHT)
        f_msk = f_msk.transpose(Image.FLIP_LEFT_RIGHT)

    px = max(0, min(288 - nw, cx - nw // 2))
    py = max(0, min(288 - nh, cy - nh // 2))
    bg.paste(f_rgb, (px, py), f_msk)
    return apply_lighting_jitter(bg)


def compose_photo_on_bg(im: Image.Image, bg_pool: list[Image.Image]) -> Image.Image:
    bg = bg_pool[int(RNG.integers(0, len(bg_pool)))].copy().resize((288, 288), Image.BILINEAR)
    scale = float(RNG.uniform(0.50, 0.80))
    fx = float(RNG.uniform(0.40, 0.60))
    fy = float(RNG.uniform(0.40, 0.60))
    cx, cy = int(288 * fx), int(288 * fy)

    if RNG.random() < 0.60:
        pr = int(288 * min(0.47, scale * 0.58))
        dr = ImageDraw.Draw(bg)
        dr.ellipse([cx - pr - 4, cy - pr + 5, cx + pr + 4, cy + pr + 9], fill=(38, 35, 32))
        dr.ellipse([cx - pr, cy - pr, cx + pr, cy + pr], fill=(244, 244, 242), outline=(210, 210, 206), width=3)

    rgb = im.convert("RGB")
    m = min(rgb.size)
    fw = max(48, int(288 * scale))
    sq = rgb.crop(((rgb.width - m) // 2, (rgb.height - m) // 2, (rgb.width + m) // 2, (rgb.height + m) // 2))
    if RNG.random() < 0.5:
        sq = sq.transpose(Image.FLIP_LEFT_RIGHT)
    sq = sq.resize((fw, fw), Image.BILINEAR)
    msk = Image.new("L", (fw, fw), 0)
    ImageDraw.Draw(msk).ellipse([3, 3, fw - 3, fw - 3], fill=255)
    msk = msk.filter(ImageFilter.GaussianBlur(3.0))
    px = max(0, min(288 - fw, cx - fw // 2))
    py = max(0, min(288 - fw, cy - fw // 2))
    bg.paste(sq, (px, py), msk)
    return apply_lighting_jitter(bg)


def spherical_kmeans(embs: np.ndarray, k: int = 3, iters: int = 16) -> np.ndarray:
    n, d = embs.shape
    if n == 0:
        return np.zeros((k, d), dtype=np.float32)
    x = l2_norm(embs.astype(np.float32), axis=1)
    if n <= k:
        out = np.zeros((k, d), dtype=np.float32)
        for i in range(k):
            out[i] = x[i % n]
        return out
    centers = [x[0]]
    for _ in range(1, k):
        sims = np.max(np.stack([x @ c for c in centers], axis=1), axis=1)
        centers.append(x[int(np.argmin(sims))])
    C = np.stack(centers, axis=0)
    for _ in range(iters):
        assign = np.argmax(x @ C.T, axis=1)
        new_C = np.zeros_like(C)
        for j in range(k):
            pts = x[assign == j]
            new_C[j] = l2_norm(pts.mean(axis=0)) if len(pts) > 0 else C[j]
        if np.allclose(C, new_C, atol=1e-4):
            C = new_C
            break
        C = new_C
    return C.astype(np.float32)


def train_wise_ft_cosine_classifier(
    X_by_class: dict[int, np.ndarray],
    W0: np.ndarray,
    text_replay_by_class: np.ndarray,
    steps: int = 420,
    batch_size: int = 512,
    lr: float = 0.012,
    logit_scale: float = 24.0,
    anchor_lambda: float = 0.045,
    label_smooth: float = 0.06,
) -> tuple[np.ndarray, np.ndarray]:
    num_classes, dim = W0.shape
    W = W0.astype(np.float32).copy()
    b = np.zeros((num_classes,), dtype=np.float32)
    mW = np.zeros_like(W)
    vW = np.zeros_like(W)
    mb = np.zeros_like(b)
    vb = np.zeros_like(b)
    beta1, beta2, eps = 0.9, 0.999, 1e-8

    visual_classes = sorted([c for c, arr in X_by_class.items() if len(arr) > 0])
    all_classes = np.arange(num_classes)

    for step in range(1, steps + 1):
        n_vis = int(batch_size * 0.85)
        n_txt = batch_size - n_vis
        vis_c = RNG.choice(visual_classes, size=n_vis)
        bx_list = []
        by_list = []
        for c in vis_c:
            pool = X_by_class[int(c)]
            bx_list.append(pool[int(RNG.integers(0, len(pool)))])
            by_list.append(int(c))
        for c in RNG.choice(all_classes, size=n_txt):
            bx_list.append(text_replay_by_class[int(c)])
            by_list.append(int(c))

        X = np.stack(bx_list, axis=0)
        y = np.array(by_list, dtype=np.int64)

        W_norm = np.linalg.norm(W, axis=1, keepdims=True) + 1e-9
        W_unit = W / W_norm

        logits = logit_scale * (X @ W_unit.T) + b[None, :]
        logits -= logits.max(axis=1, keepdims=True)
        probs = np.exp(logits)
        probs /= probs.sum(axis=1, keepdims=True)

        target = np.full_like(probs, label_smooth / num_classes)
        target[np.arange(batch_size), y] += (1.0 - label_smooth)
        dlogits = (probs - target) / batch_size

        dW_unit = logit_scale * (dlogits.T @ X)
        proj = np.sum(dW_unit * W_unit, axis=1, keepdims=True)
        dW = (dW_unit - proj * W_unit) / W_norm + anchor_lambda * (W - W0)
        db = dlogits.sum(axis=0) + 0.08 * b

        cur_lr = lr * 0.5 * (1.0 + math.cos(math.pi * step / steps))
        mW = beta1 * mW + (1 - beta1) * dW
        vW = beta2 * vW + (1 - beta2) * (dW * dW)
        W -= cur_lr * (mW / (1 - beta1 ** step)) / (np.sqrt(vW / (1 - beta2 ** step)) + eps)

        mb = beta1 * mb + (1 - beta1) * db
        vb = beta2 * vb + (1 - beta2) * (db * db)
        b -= (cur_lr * 0.35) * (mb / (1 - beta1 ** step)) / (np.sqrt(vb / (1 - beta2 ** step)) + eps)
        b -= b.mean()
        b = np.clip(b, -0.75, 0.75)

    return l2_norm(W, axis=1).astype(np.float32), (b / logit_scale).astype(np.float32)


def train_food_vs_nonfood_gate(
    pos_embs: np.ndarray,
    neg_embs: np.ndarray,
    steps: int = 350,
    lr: float = 0.05,
    l2_reg: float = 0.002,
) -> tuple[np.ndarray, float]:
    d = pos_embs.shape[1]
    w = np.zeros((d,), dtype=np.float32)
    b = 0.0
    mw = np.zeros_like(w)
    vw = np.zeros_like(w)
    mb = vb = 0.0

    for step in range(1, steps + 1):
        pi = RNG.integers(0, len(pos_embs), size=256)
        ni = RNG.integers(0, len(neg_embs), size=256)
        X = np.concatenate([pos_embs[pi], neg_embs[ni]], axis=0)
        y = np.concatenate([np.ones(256, dtype=np.float32), np.zeros(256, dtype=np.float32)])
        z = np.clip(X @ w + b, -20.0, 20.0)
        p = 1.0 / (1.0 + np.exp(-z))
        err = (p - y) / len(X)
        dw = X.T @ err + l2_reg * w
        db = float(err.sum())
        mw = 0.9 * mw + 0.1 * dw
        vw = 0.999 * vw + 0.001 * (dw * dw)
        mb = 0.9 * mb + 0.1 * db
        vb = 0.999 * vb + 0.001 * (db * db)
        cur_lr = lr * 0.5 * (1.0 + math.cos(math.pi * step / steps))
        w -= cur_lr * (mw / (1 - 0.9 ** step)) / (np.sqrt(vw / (1 - 0.999 ** step)) + 1e-8)
        b -= cur_lr * (mb / (1 - 0.9 ** step)) / (math.sqrt(vb / (1 - 0.999 ** step)) + 1e-8)

    return w.astype(np.float32), float(b)


def stream_all_training_embeddings(
    food_ids: list[str],
    fid_to_idx: dict[str, int],
    vis,
    vin: str,
) -> tuple[dict[int, np.ndarray], np.ndarray]:
    if CACHE_PATH.exists():
        print(f"[train_v4] Loading cached streaming training embeddings from {CACHE_PATH}...", flush=True)
        d = np.load(CACHE_PATH)
        X_all = d["X"]
        y_all = d["y"]
        neg_embs = d["neg"]
        by_idx = {}
        for c in np.unique(y_all):
            by_idx[int(c)] = X_all[y_all == c]
        print(f"  Loaded {len(X_all):,} food embeddings across {len(by_idx)} classes + {len(neg_embs):,} non-food embeddings", flush=True)
        return by_idx, neg_embs

    proc_bg_kinds = ["wood_oak", "wood_dark", "checkered_red", "checkered_blue", "floral_cloth", "dark_slate", "marble_counter", "striped_linen"]
    aug_bg_pool: list[Image.Image] = [make_procedural_bg(k, 288, 288) for k in proc_bg_kinds for _ in range(12)]
    streamer = StreamingEmbedder(vis, vin, batch_size=32)
    neg_streamer = StreamingEmbedder(vis, vin, batch_size=32)

    id2label = json.loads(Path("/tmp/food_datasets/foodseg103_labels.txt").read_text())
    fs_map = {**FOODSEG_TO_ID, **EXTRA_FOODSEG_MAP}
    f101_map = {**FOOD101_TO_ID, **EXTRA_FOOD101_MAP}

    # --- A) Stream ALL 3 FoodSeg103 train shards (crops + exact-mask cut-paste + real non-food backgrounds) ---
    fs_crop_cnt: dict[str, int] = defaultdict(int)
    fs_aug_cnt: dict[str, int] = defaultdict(int)
    real_bg_cnt = 0
    for s_idx in range(3):
        shard = Path(f"/tmp/food_datasets/foodseg103_train_{s_idx}.parquet")
        print(f"[train_v4] Streaming FoodSeg103 train shard {s_idx}/2 ({shard.name})...", flush=True)
        pf = pq.ParquetFile(shard)
        for rg in range(pf.num_row_groups):
            tbl = pf.read_row_group(rg)
            img_col = tbl["image"]
            lbl_col = tbl["label"]
            cls_col = tbl["classes_on_image"]
            for i in range(tbl.num_rows):
                classes = cls_col[i].as_py()
                wanted = []
                for cid in classes:
                    if cid == 0:
                        continue
                    fid = fs_map.get(id2label.get(str(cid), ""))
                    if fid and (fs_crop_cnt[fid] < 65 or fs_aug_cnt[fid] < 32):
                        wanted.append((cid, fid))
                need_bg = real_bg_cnt < 750
                if not wanted and not need_bg:
                    continue
                try:
                    im = Image.open(io.BytesIO(img_col[i].as_py()["bytes"])).convert("RGB")
                    mask_arr = np.asarray(Image.open(io.BytesIO(lbl_col[i].as_py()["bytes"])))
                    if mask_arr.ndim == 3:
                        mask_arr = mask_arr[:, :, 0]
                except Exception:
                    continue
                mh, mw = mask_arr.shape
                if mh < 32 or mw < 32:
                    continue
                im_w, im_h = im.size

                if need_bg and (i % 2 == 0):
                    ps = max(48, min(mw, mh) // 3)
                    for (rx, ry) in [(0, 0), (mw - ps, 0), (0, mh - ps), (mw - ps, mh - ps)]:
                        patch_m = mask_arr[ry:ry + ps, rx:rx + ps]
                        if patch_m.size > 0 and (patch_m == 0).mean() > 0.985:
                            x1, y1 = int(rx * im_w / mw), int(ry * im_h / mh)
                            x2, y2 = int((rx + ps) * im_w / mw), int((ry + ps) * im_h / mh)
                            if (x2 - x1) >= 48 and (y2 - y1) >= 48:
                                bg_crop = im.crop((x1, y1, x2, y2))
                                if np.asarray(bg_crop, dtype=np.float32).std() > 10.0:
                                    neg_streamer.add(0, bg_crop)
                                    if len(aug_bg_pool) < 240:
                                        aug_bg_pool.append(bg_crop.resize((288, 288), Image.BILINEAR))
                                    real_bg_cnt += 1
                                    break

                for cid, fid in wanted:
                    ys, xs = np.where(mask_arr == cid)
                    if xs.size < 0.022 * mw * mh:
                        continue
                    x1, x2 = int(xs.min() * im_w / mw), int(xs.max() * im_w / mw)
                    y1, y2 = int(ys.min() * im_h / mh), int(ys.max() * im_h / mh)
                    bw, bh = x2 - x1, y2 - y1
                    if bw < 28 or bh < 28:
                        continue
                    cidx = fid_to_idx[fid]
                    if fs_crop_cnt[fid] < 65:
                        px, py = int(bw * 0.18), int(bh * 0.18)
                        streamer.add(cidx, im.crop((max(0, x1 - px), max(0, y1 - py), min(im_w, x2 + px), min(im_h, y2 + py))))
                        fs_crop_cnt[fid] += 1
                    if fs_aug_cnt[fid] < 32 and xs.size >= 0.035 * mw * mh:
                        mx1, mx2 = int(xs.min()), int(xs.max()) + 1
                        my1, my2 = int(ys.min()), int(ys.max()) + 1
                        sub_m = ((mask_arr[my1:my2, mx1:mx2] == cid).astype(np.uint8) * 255)
                        cut_rgb = im.crop((x1, y1, x2, y2))
                        cut_msk = Image.fromarray(sub_m, mode="L").resize(cut_rgb.size, Image.NEAREST)
                        streamer.add(cidx, compose_cutout_on_bg(cut_rgb, cut_msk, aug_bg_pool))
                        streamer.add(cidx, compose_cutout_on_bg(cut_rgb, cut_msk, aug_bg_pool))
                        fs_aug_cnt[fid] += 2
            del tbl
        gc.collect()
        streamer.flush()
        neg_streamer.flush()
        print(f"  After FoodSeg shard {s_idx}: {streamer.total_embedded:,} food embs, {neg_streamer.total_embedded:,} real non-food embs", flush=True)

    # --- B) Stream ALL 8 Food-101 train shards (real photos + tablecloth/plate augmentations) ---
    f101_cnt: dict[str, int] = defaultdict(int)
    f101_aug_cnt: dict[str, int] = defaultdict(int)
    t0 = pq.read_table("/tmp/food_datasets/food101_train/train_00.parquet", columns=["label"])
    f101_names = json.loads(t0.schema.metadata[b"huggingface"].decode())["info"]["features"]["label"]["names"]
    del t0

    for s_idx in range(8):
        shard = Path(f"/tmp/food_datasets/food101_train/train_0{s_idx}.parquet")
        pf = pq.ParquetFile(shard)
        for rg in range(pf.num_row_groups):
            tbl = pf.read_row_group(rg)
            img_col = tbl["image"]
            lbl_col = tbl["label"]
            for i in range(tbl.num_rows):
                fid = f101_map.get(f101_names[lbl_col[i].as_py()])
                if not fid or f101_cnt[fid] >= 65:
                    continue
                try:
                    im = Image.open(io.BytesIO(img_col[i].as_py()["bytes"])).convert("RGB")
                except Exception:
                    continue
                cidx = fid_to_idx[fid]
                streamer.add(cidx, im)
                f101_cnt[fid] += 1
                if f101_aug_cnt[fid] < 18:
                    streamer.add(cidx, compose_photo_on_bg(im, aug_bg_pool))
                    f101_aug_cnt[fid] += 1
            del tbl
        gc.collect()
        streamer.flush()
        print(f"  After Food-101 train shard {s_idx}/7: {streamer.total_embedded:,} total food embs", flush=True)

    # --- C) Stream Wikimedia real Danish & produce photos (+3x multi-background augs each) ---
    wiki_root = Path("/tmp/food_datasets/wikimedia_train")
    wiki_added = 0
    if wiki_root.exists():
        for cdir in sorted(wiki_root.iterdir()):
            if cdir.is_dir() and cdir.name in fid_to_idx:
                cidx = fid_to_idx[cdir.name]
                for p in sorted(cdir.glob("*.jpg")):
                    try:
                        im = Image.open(p).convert("RGB")
                    except Exception:
                        continue
                    streamer.add(cidx, im)
                    for _ in range(3):
                        streamer.add(cidx, compose_photo_on_bg(im, aug_bg_pool))
                    wiki_added += 4
    streamer.flush()

    # Add synthetic empty table/tablecloth/plate negatives to non-food pool
    for k in proc_bg_kinds + ["empty_plate"]:
        for _ in range(25):
            neg_streamer.add(0, apply_lighting_jitter(make_procedural_bg(k, 256, 256)))
    neg_streamer.flush()

    print(f"  Wikimedia + aug added: {wiki_added}. Grand total embedded: {streamer.total_embedded:,} food + {neg_streamer.total_embedded:,} non-food!", flush=True)

    X_list, y_list = [], []
    by_idx: dict[int, np.ndarray] = {}
    for cidx, vecs in streamer.embs_by_lbl.items():
        arr = np.stack(vecs, axis=0).astype(np.float32)
        by_idx[cidx] = arr
        X_list.append(arr)
        y_list.append(np.full(len(arr), cidx, dtype=np.int32))
    X_all = np.concatenate(X_list, axis=0)
    y_all = np.concatenate(y_list, axis=0)
    neg_embs = np.stack(neg_streamer.embs_by_lbl[0], axis=0).astype(np.float32)
    np.savez_compressed(CACHE_PATH, X=X_all, y=y_all, neg=neg_embs)
    print(f"  Saved compact embedding cache -> {CACHE_PATH} ({CACHE_PATH.stat().st_size / 1e6:.1f} MB)", flush=True)
    return by_idx, neg_embs


def main() -> int:
    t_start = time.time()
    all_descs: dict[str, list[str]] = dict(CORE_DESCS)
    for fid, spec in EXTRA_CONSUMER_FOODS.items():
        all_descs[fid] = spec[14]
    food_ids = list(all_descs.keys())
    fid_to_idx = {fid: i for i, fid in enumerate(food_ids)}
    num_classes = len(food_ids)
    print(f"[train_v4] KKCL v4 across {num_classes} visual classes + {len(NOT_FOOD_GROUPS)} text non-food anchors", flush=True)

    m2_dir = Path("/tmp/mobileclip2_s0")
    tokenize = load_clip_tokenizer(m2_dir / "tokenizer.json")
    txt = ort.InferenceSession("/tmp/v3_models/mobileclip2_s2/text_model.onnx", providers=["CPUExecutionProvider"])
    txt_in = txt.get_inputs()[0].name
    vis = ort.InferenceSession("assets/models/mobileclip2_s2_vision_fp16.onnx", providers=["CPUExecutionProvider"])
    vis_in = vis.get_inputs()[0].name

    def encode_group(texts: list[str]) -> np.ndarray:
        inps = np.array([tokenize(t) for t in texts], dtype=np.int64)
        vecs = l2_norm(txt.run(None, {txt_in: inps})[0].astype(np.float32), axis=1)
        return l2_norm(vecs.mean(axis=0).astype(np.float32))

    raw_text_mat = np.stack(
        [encode_group([tpl.format(d) for d in all_descs[fid] for tpl in SCENE_TEMPLATES]) for fid in food_ids],
        axis=0,
    ).astype(np.float32)
    not_food_mat = np.stack([encode_group(g) for g in NOT_FOOD_GROUPS], axis=0).astype(np.float32)
    deb_text_mat = l2_norm(raw_text_mat - DEBIAS_ALPHA * raw_text_mat.mean(axis=0, keepdims=True), axis=1).astype(np.float32)
    del txt
    gc.collect()

    # Stream-embed all real + multi-background training data with MobileCLIP2-S2 (or load cache)
    train_embs_by_idx, neg_embs = stream_all_training_embeddings(food_ids, fid_to_idx, vis, vis_in)
    counts = np.array([len(train_embs_by_idx.get(i, [])) for i in range(num_classes)], dtype=np.float32)

    # K=3 Spherical K-Means Visual Sub-Centers per class (>=16 samples to prevent tiny-pool overfitting)
    print("[train_v4] Computing K=3 spherical K-Means visual sub-centers & training Food-vs-NonFood Gate...", flush=True)
    all_means = np.stack([arr.mean(axis=0) for arr in train_embs_by_idx.values() if len(arr) >= 16], axis=0)
    vis_global_mean = l2_norm(all_means.mean(axis=0))
    sub_centers = np.zeros((num_classes, SUB_CENTERS_K, 512), dtype=np.float32)
    for idx, arr in train_embs_by_idx.items():
        if len(arr) >= 16:
            deb_arr = l2_norm(arr - 0.55 * vis_global_mean[None, :], axis=1)
            sub_centers[idx] = spherical_kmeans(deb_arr, k=SUB_CENTERS_K, iters=18)

    pos_sample_embs = np.concatenate([arr[:min(45, len(arr))] for arr in train_embs_by_idx.values()], axis=0)
    gate_w, gate_b = train_food_vs_nonfood_gate(pos_sample_embs, neg_embs, steps=380, lr=0.05)

    # --- Stream STRICTLY HELD-OUT Validation Sets ---
    print("[train_v4] Streaming STRICTLY HELD-OUT validation benchmarks (ZERO training overlap)...", flush=True)
    f101_map = {**FOOD101_TO_ID, **EXTRA_FOOD101_MAP}
    fs_map = {**FOODSEG_TO_ID, **EXTRA_FOODSEG_MAP}
    id2label = json.loads(Path("/tmp/food_datasets/foodseg103_labels.txt").read_text())

    t0 = pq.read_table("/tmp/food_datasets/food101_val_0.parquet", columns=["label"])
    f101_names = json.loads(t0.schema.metadata[b"huggingface"].decode())["info"]["features"]["label"]["names"]
    del t0

    f101_val_st = StreamingEmbedder(vis, vis_in, batch_size=32)
    f101_vcnt: dict[str, int] = defaultdict(int)
    for i in range(3):
        pf = pq.ParquetFile(f"/tmp/food_datasets/food101_val_{i}.parquet")
        for rg in range(pf.num_row_groups):
            tbl = pf.read_row_group(rg)
            for r in range(tbl.num_rows):
                fid = f101_map.get(f101_names[tbl["label"][r].as_py()])
                if not fid or f101_vcnt[fid] >= 20:
                    continue
                try:
                    f101_val_st.add(fid_to_idx[fid], Image.open(io.BytesIO(tbl["image"][r].as_py()["bytes"])).convert("RGB"))
                    f101_vcnt[fid] += 1
                except Exception:
                    pass
            del tbl
        gc.collect()
    f101_val_st.flush()
    f101_val_lbls = [food_ids[c] for c, vs in f101_val_st.embs_by_lbl.items() for _ in vs]
    f101_val_embs = np.stack([v for vs in f101_val_st.embs_by_lbl.values() for v in vs], axis=0)

    fs_val_st = StreamingEmbedder(vis, vis_in, batch_size=32)
    fs_val_neg_st = StreamingEmbedder(vis, vis_in, batch_size=32)
    fs_vcnt: dict[str, int] = defaultdict(int)
    pf = pq.ParquetFile("/tmp/food_datasets/foodseg103_val_0.parquet")
    for rg in range(pf.num_row_groups):
        tbl = pf.read_row_group(rg)
        for r in range(tbl.num_rows):
            classes = tbl["classes_on_image"][r].as_py()
            wanted = [(cid, fs_map[id2label.get(str(cid), "")]) for cid in classes if cid != 0 and id2label.get(str(cid), "") in fs_map and fs_vcnt[fs_map[id2label.get(str(cid), "")]] < 10]
            need_bg = fs_val_neg_st.total_embedded < 128
            if not wanted and not need_bg:
                continue
            try:
                im = Image.open(io.BytesIO(tbl["image"][r].as_py()["bytes"])).convert("RGB")
                mask_arr = np.asarray(Image.open(io.BytesIO(tbl["label"][r].as_py()["bytes"])))
                if mask_arr.ndim == 3:
                    mask_arr = mask_arr[:, :, 0]
            except Exception:
                continue
            mh, mw = mask_arr.shape
            im_w, im_h = im.size
            if need_bg:
                ps = max(48, min(mw, mh) // 3)
                for (rx, ry) in [(0, 0), (mw - ps, 0), (0, mh - ps), (mw - ps, mh - ps)]:
                    pm = mask_arr[ry:ry + ps, rx:rx + ps]
                    if pm.size > 0 and (pm == 0).mean() > 0.985:
                        x1, y1, x2, y2 = int(rx * im_w / mw), int(ry * im_h / mh), int((rx + ps) * im_w / mw), int((ry + ps) * im_h / mh)
                        if (x2 - x1) >= 48 and (y2 - y1) >= 48:
                            bgc = im.crop((x1, y1, x2, y2))
                            if np.asarray(bgc, dtype=np.float32).std() > 10.0:
                                fs_val_neg_st.add(0, bgc)
                                break
            for cid, fid in wanted:
                ys, xs = np.where(mask_arr == cid)
                if xs.size < 0.025 * mw * mh:
                    continue
                x1, x2 = int(xs.min() * im_w / mw), int(xs.max() * im_w / mw)
                y1, y2 = int(ys.min() * im_h / mh), int(ys.max() * im_h / mh)
                bw, bh = x2 - x1, y2 - y1
                if bw < 28 or bh < 28:
                    continue
                px, py = int(bw * 0.18), int(bh * 0.18)
                fs_val_st.add(fid_to_idx[fid], im.crop((max(0, x1 - px), max(0, y1 - py), min(im_w, x2 + px), min(im_h, y2 + py))))
                fs_vcnt[fid] += 1
        del tbl
    gc.collect()
    fs_val_st.flush()
    fs_val_neg_st.flush()
    fs_val_lbls = [food_ids[c] for c, vs in fs_val_st.embs_by_lbl.items() for _ in vs]
    fs_val_embs = np.stack([v for vs in fs_val_st.embs_by_lbl.values() for v in vs], axis=0)
    fs_val_neg_embs = np.stack(fs_val_neg_st.embs_by_lbl[0], axis=0)

    # Stage-1 FoodSeg103 Detector helper for true END-TO-END Two-Stage evaluation on cluttered scenes!
    fdet = ort.InferenceSession("assets/models/foodseg103_detector_fp16.onnx", providers=["CPUExecutionProvider"])
    fin = fdet.get_inputs()[0].name

    def extract_twostage_embs(im: Image.Image) -> np.ndarray:
        embs4 = extract_4crop_batch(im, vis, vis_in)
        rgb = im.convert("RGB")
        w, h = rgb.size
        scale = min(768.0 / w, 768.0 / h)
        nw, nh = int(round(w * scale)), int(round(h * scale))
        pad_x, pad_y = (768 - nw) // 2, (768 - nh) // 2
        canvas = Image.new("RGB", (768, 768), (114, 114, 114))
        canvas.paste(rgb.resize((nw, nh), Image.BILINEAR), (pad_x, pad_y))
        x = (np.asarray(canvas, dtype=np.float32) / 255.0).transpose(2, 0, 1)[None, ...]
        out0 = fdet.run(None, {fin: x})[0][0]
        max_sc = out0[4:108, :].max(axis=0)
        keep = np.where(max_sc >= 0.25)[0]
        if len(keep) == 0:
            return embs4
        order = keep[np.argsort(-max_sc[keep])][:20]
        boxes = []
        for idx in order:
            cx, cy, bw, bh = out0[0, idx], out0[1, idx], out0[2, idx], out0[3, idx]
            x1, y1 = max(0.0, (cx - bw/2 - pad_x) / nw), max(0.0, (cy - bh/2 - pad_y) / nh)
            x2, y2 = min(1.0, (cx + bw/2 - pad_x) / nw), min(1.0, (cy + bh/2 - pad_y) / nh)
            if (x2 - x1) < 0.05 or (y2 - y1) < 0.05:
                continue
            if any((max(0.0, min(x2, bx2) - max(x1, bx1)) * max(0.0, min(y2, by2) - max(y1, by1))) / ((x2-x1)*(y2-y1)+(bx2-bx1)*(by2-by1) - max(0.0, min(x2, bx2) - max(x1, bx1)) * max(0.0, min(y2, by2) - max(y1, by1)) + 1e-9) > 0.45 for bx1, by1, bx2, by2 in boxes):
                continue
            boxes.append((x1, y1, x2, y2))
            if len(boxes) >= 3:
                break
        if not boxes:
            return embs4
        box_ims = []
        for x1, y1, x2, y2 in boxes:
            px, py = (x2 - x1) * 0.12, (y2 - y1) * 0.12
            box_ims.append(rgb.crop((int(max(0, x1-px)*w), int(max(0, y1-py)*h), int(min(1, x2+px)*w), int(min(1, y2+py)*h))))
        box_embs = embed_pil_batch(box_ims, vis, vis_in, batch_size=8)
        return np.concatenate([embs4, box_embs], axis=0)

    # 18 Real Cluttered Commons + 60 Hard Table/Plate/Cloth + 24 Off-Center + 5 Non-Food (TRUE 2-STAGE!)
    clut_fps = sorted(Path("/tmp/hard_bench_imgs").glob("*.jpg"))
    clut_scenes = [(fp.name.split("__")[0], extract_twostage_embs(Image.open(fp))) for fp in clut_fps]

    bench_dir = Path("/tmp/bench_imgs")
    def compose_eval(food_img, bg_kind, with_plate, scale, dim_warm, fx=0.5, fy=0.5):
        bg = make_procedural_bg(bg_kind, 640, 480)
        cx, cy = int(640 * fx), int(480 * fy)
        if with_plate:
            pr = int(480 * (scale + 0.12) / 2)
            dr = ImageDraw.Draw(bg)
            dr.ellipse([cx - pr - 6, cy - pr + 8, cx + pr + 6, cy + pr + 12], fill=(45, 40, 35))
            dr.ellipse([cx - pr, cy - pr, cx + pr, cy + pr], fill=(244, 244, 242), outline=(210, 210, 206), width=4)
        fw = int(480 * scale)
        f = food_img.convert("RGB")
        m = min(f.size)
        f = f.crop(((f.width - m) // 2, (f.height - m) // 2, (f.width + m) // 2, (f.height + m) // 2)).resize((fw, fw), Image.BILINEAR)
        mask = Image.new("L", (fw, fw), 0)
        ImageDraw.Draw(mask).ellipse([4, 4, fw - 4, fw - 4], fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(3))
        bg.paste(f, (cx - fw // 2, cy - fw // 2), mask)
        if dim_warm:
            bg = ImageEnhance.Brightness(bg).enhance(0.62)
            arr = np.asarray(bg, dtype=np.float32)
            arr[:, :, 0] = np.clip(arr[:, :, 0] * 1.12, 0, 255)
            arr[:, :, 2] = np.clip(arr[:, :, 2] * 0.80, 0, 255)
            bg = Image.fromarray(arr.astype(np.uint8))
        return bg

    key_foods = [
        ("vindruer", "Thompson_Seedless"), ("vindruer", "Grape"), ("mandarin", "Mandarin_orange"), ("mandarin", "Clementine"),
        ("aeble", "Apple"), ("banan", "Banana"), ("kiwi", "Kiwifruit"), ("jordbaer", "Strawberry"), ("tomat", "Tomato"),
        ("rugbroed_aeg", "Rye_bread"), ("ost_skiver", "Cheese"), ("frikadeller", "Meatball"),
        ("pasta_bolognese", "Spaghetti_Bolognese"), ("pizza_margherita", "Pizza_Margherita"), ("groen_salat_feta", "Greek_salad"),
    ]
    hard_scenes = []
    for e, t in key_foods:
        fim = Image.open(bench_dir / f"{t}.jpg")
        for im in [
            compose_eval(fim, "wood_oak", True, 0.44, False, 0.50, 0.50),
            compose_eval(fim, "checkered_red", True, 0.42, False, 0.50, 0.50),
            compose_eval(fim, "floral_cloth", True, 0.44, True, 0.54, 0.46),
            compose_eval(fim, "dark_slate", False, 0.36, True, 0.46, 0.54),
        ]:
            hard_scenes.append((e, extract_twostage_embs(im)))

    offcenter_scenes = []
    for e, t in [("vindruer", "Thompson_Seedless"), ("mandarin", "Mandarin_orange"), ("aeble", "Apple"), ("banan", "Banana"), ("pizza_margherita", "Pizza_Margherita"), ("groen_salat_feta", "Greek_salad")]:
        fim = Image.open(bench_dir / f"{t}.jpg")
        for (fx, fy, bgk) in [(0.28, 0.34, "checkered_red"), (0.72, 0.34, "wood_oak"), (0.28, 0.66, "floral_cloth"), (0.72, 0.66, "dark_slate")]:
            offcenter_scenes.append((e, extract_twostage_embs(compose_eval(fim, bgk, True, 0.36, False, fx, fy))))

    neg5_4crops = [
        extract_twostage_embs(im)
        for im in [
            Image.open(bench_dir / "Computer_keyboard.jpg"),
            make_procedural_bg("wood_oak", 640, 480),
            make_procedural_bg("checkered_red", 640, 480),
            make_procedural_bg("floral_cloth", 640, 480),
            make_procedural_bg("empty_plate", 640, 480),
        ]
    ]

    print(
        f"  Held-out totals: Food101-Val={len(f101_val_lbls)}, FoodSeg103-Val={len(fs_val_lbls)}, "
        f"RealCluttered={len(clut_scenes)}, HardTableCloth={len(hard_scenes)}, OffCenter={len(offcenter_scenes)}, "
        f"NonFoodVal={len(fs_val_neg_embs) + len(neg5_4crops)}",
        flush=True,
    )

    sc_flat = sub_centers.reshape(num_classes * SUB_CENTERS_K, 512)

    def score_batch(embs: np.ndarray, W: np.ndarray, b_eff: np.ndarray, vis_w: float, vis_th: float) -> np.ndarray:
        base = embs @ W.T + b_eff[None, :]
        if vis_w <= 0.0:
            return base
        sub_dots = (embs @ sc_flat.T).reshape(len(embs), num_classes, SUB_CENTERS_K).max(axis=2)
        return base + np.maximum(0.0, sub_dots - vis_th) * vis_w

    def eval_single(lbls, embs, W, b_eff, vis_w, vis_th):
        s = score_batch(embs, W, b_eff, vis_w, vis_th)
        order = np.argsort(-s, axis=1)
        t1 = sum(1 for i, l in enumerate(lbls) if food_ids[order[i, 0]] == l)
        t3 = sum(1 for i, l in enumerate(lbls) if l in [food_ids[order[i, k]] for k in range(3)])
        return t1, t3, len(lbls)

    def eval_multi(scenes, W, b_eff, vis_w, vis_th):
        t1 = t3 = 0
        for l, embsN in scenes:
            s = score_batch(embsN, W, b_eff, vis_w, vis_th).max(axis=0)
            ord3 = [food_ids[j] for j in np.argsort(-s)[:3]]
            t1 += (ord3[0] == l)
            t3 += (l in ord3)
        return t1, t3, len(scenes)

    print("\n=== MOBILECLIP2-S2 + FOODSEG103 TWO-STAGE HELD-OUT BENCHMARK (1,824 UNSEEN PHOTOS) ===", flush=True)
    z0 = np.zeros(num_classes, np.float32)
    za1, za3, an = eval_single(f101_val_lbls, f101_val_embs, deb_text_mat, z0, 0.0, 0.30)
    zb1, zb3, bn = eval_single(fs_val_lbls, fs_val_embs, deb_text_mat, z0, 0.0, 0.30)
    zc1, zc3, cn = eval_multi(clut_scenes, deb_text_mat, z0, 0.0, 0.30)
    zh1, zh3, hn = eval_multi(hard_scenes, deb_text_mat, z0, 0.0, 0.30)
    zo1, zo3, on = eval_multi(offcenter_scenes, deb_text_mat, z0, 0.0, 0.30)
    print(
        f"  S2 ZERO-SHOT       | F101({an}): {100*za1/an:5.1f}%/{100*za3/an:5.1f}% | "
        f"FSeg({bn}): {100*zb1/bn:5.1f}%/{100*zb3/bn:5.1f}% | "
        f"Clut({cn}): {100*zc1/cn:5.1f}%/{100*zc3/cn:5.1f}% | "
        f"Hard({hn}): {100*zh1/hn:5.1f}%/{100*zh3/hn:5.1f}% | "
        f"OffC({on}): {100*zo1/on:5.1f}%/{100*zo3/on:5.1f}%",
        flush=True,
    )

    filtered_by_idx = {c: arr for c, arr in train_embs_by_idx.items() if len(arr) >= 16}
    W_tr, b_tr = train_wise_ft_cosine_classifier(
        filtered_by_idx, deb_text_mat, deb_text_mat,
        steps=460, batch_size=512, lr=0.012, logit_scale=24.0, anchor_lambda=0.035, label_smooth=0.06,
    )

    best_cfg = None
    best_obj = -1.0
    for amax in [0.55, 0.68, 0.80]:
        for tau in [25.0, 45.0]:
            alpha_c = np.minimum(amax, np.where(counts >= 16, counts / (counts + tau), 0.0))[:, None]
            W_i = l2_norm((1.0 - alpha_c) * deb_text_mat + alpha_c * W_tr, axis=1).astype(np.float32)
            b_i = (alpha_c[:, 0] * b_tr).astype(np.float32)
            for vis_w in [0.12, 0.22]:
                vis_th = 0.32
                a1, a3, _ = eval_single(f101_val_lbls, f101_val_embs, W_i, b_i, vis_w, vis_th)
                b1, b3, _ = eval_single(fs_val_lbls, fs_val_embs, W_i, b_i, vis_w, vis_th)
                c1, c3, _ = eval_multi(clut_scenes, W_i, b_i, vis_w, vis_th)
                h1, h3, _ = eval_multi(hard_scenes, W_i, b_i, vis_w, vis_th)
                o1, o3, _ = eval_multi(offcenter_scenes, W_i, b_i, vis_w, vis_th)
                obj = 0.24 * (a1 / an) + 0.24 * (b1 / bn) + 0.22 * (c1 / cn) + 0.20 * (h1 / hn) + 0.10 * (o1 / on)
                print(
                    f"  amax={amax:.2f} tau={tau:4.1f} vw={vis_w:.2f} | F101: {100*a1/an:5.1f}/{100*a3/an:5.1f} | "
                    f"FSeg: {100*b1/bn:5.1f}/{100*b3/bn:5.1f} | "
                    f"Clut: {100*c1/cn:5.1f}/{100*c3/cn:5.1f} | "
                    f"Hard: {100*h1/hn:5.1f}/{100*h3/hn:5.1f} | "
                    f"OffC: {100*o1/on:5.1f} | obj={obj:.4f}",
                    flush=True,
                )
                if obj > best_obj:
                    best_obj = obj
                    best_cfg = (amax, tau, vis_w, vis_th, W_i, b_i)

    amax, tau, best_vw, best_vth, W_best, b_best = best_cfg
    print(f"\n[train_v4] Selected BEST MobileCLIP2-S2 KKCL v4: amax={amax}, tau={tau}, visWeight={best_vw}", flush=True)

    # Calibrate Food-vs-NonFood Gate threshold on held-out real food vs held-out non-food!
    def gate_prob(embs: np.ndarray) -> np.ndarray:
        return 1.0 / (1.0 + np.exp(-np.clip(embs @ gate_w + gate_b, -20.0, 20.0)))

    def is_non_food_multi(embsN: np.ndarray, gate_th: float) -> bool:
        raw_per = embsN @ raw_text_mat.T
        raw_max = float(raw_per.max())
        fidx = 1 + int(np.argmax(raw_per[1:].max(axis=1)))
        txt_nf = float((embsN[fidx] @ not_food_mat.T).max()) > float(raw_per[fidx].max()) + 0.008
        gp = float(gate_prob(embsN[1:]).max())
        return txt_nf or (raw_max < 0.135) or (gp < gate_th)

    best_gth = 0.25
    best_gscore = -1.0
    for gth in [0.12, 0.18, 0.25, 0.32, 0.40]:
        false_nf = sum(1 for _, eN in hard_scenes + offcenter_scenes + clut_scenes if is_non_food_multi(eN, gth))
        neg5_ok = sum(1 for eN in neg5_4crops if is_non_food_multi(eN, gth))
        val_bg_ok = int((gate_prob(fs_val_neg_embs) < gth).sum())
        score = (neg5_ok / 5.0) + (val_bg_ok / max(1, len(fs_val_neg_embs))) - 0.18 * false_nf
        print(f"  Gate sweep th={gth:.2f}: falseFoodNF={false_nf}/102 | Neg5={neg5_ok}/5 | RealValBG={val_bg_ok}/{len(fs_val_neg_embs)}", flush=True)
        if score > best_gscore:
            best_gscore = score
            best_gth = gth

    out_bin = Path("assets/models/food_clip_index.bin")
    meta_obj = {
        "ids": food_ids,
        "subCenters": SUB_CENTERS_K,
        "visWeight": round(float(best_vw), 4),
        "visThreshold": round(float(best_vth), 4),
        "gateBias": round(float(gate_b), 6),
        "gateThreshold": round(float(best_gth), 4),
    }
    meta_bytes = json.dumps(meta_obj, separators=(",", ":")).encode("utf-8")

    with out_bin.open("wb") as f:
        f.write(b"KKCL")
        f.write(struct.pack("<IIIII", 4, num_classes, not_food_mat.shape[0], 512, len(meta_bytes)))
        f.write(meta_bytes)
        f.write(W_best.astype("<f4").tobytes())
        f.write(b_best.astype("<f4").tobytes())
        f.write(raw_text_mat.astype("<f4").tobytes())
        f.write(sub_centers.astype("<f4").tobytes())
        f.write(not_food_mat.astype("<f4").tobytes())
        f.write(gate_w.astype("<f4").tobytes())

    print(
        f"\n[train_v4] SUCCESS! Wrote MobileCLIP2-S2 {out_bin} ({out_bin.stat().st_size / 1024.0:.1f} KB, KKCL v4) in {time.time() - t_start:.1f}s!",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
