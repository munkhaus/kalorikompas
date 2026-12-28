#!/usr/bin/env python3
"""Extract & cache expanded multi-background MobileCLIP2-S2 training embeddings
covering all 178 visual food classes (including 357 newly harvested Danish &
international photos with strict 1-per-class held-out val split + newly mapped
FoodSeg103/Food-101 train shards + hard non-food backgrounds).

Saves:
  - /tmp/kkcl_v5_s2_train_cache.npz  (X_train, y_train, neg_train)
  - /tmp/kkcl_v5_s2_val_danish.npz   (X_val_dk, y_val_dk — strictly unseen!)
"""
import io
import json
import math
import os
import random
import struct
import sys
from pathlib import Path

import numpy as np
import onnxruntime as ort
import pyarrow.parquet as pq
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parent.parent
INDEX_PATH = ROOT / "assets/models/food_clip_index.bin"
V4_CACHE = Path("/tmp/kkcl_v4_s2_embs_cache.npz")
V5_TRAIN_CACHE = Path("/tmp/kkcl_v5_s2_train_cache.npz")
V5_VAL_DK_CACHE = Path("/tmp/kkcl_v5_s2_val_danish.npz")
HARVEST_DIR = Path("/tmp/food_datasets/wikimedia_v33")

RNG = random.Random(20261228)

# Load 178 visual class IDs from v3.2 index
raw = INDEX_PATH.read_bytes()
_, fc, _, dim, mlen = struct.unpack("<IIIII", raw[4:24])
ALL_IDS = json.loads(raw[24 : 24 + mlen].decode("utf-8"))["ids"]
ID2IDX = {fid: i for i, fid in enumerate(ALL_IDS)}
assert len(ALL_IDS) == 178

clip_sess = ort.InferenceSession(
    str(ROOT / "assets/models/mobileclip2_s2_vision_fp16.onnx"),
    providers=["CPUExecutionProvider"],
)


def make_table_bg(size: int = 256) -> Image.Image:
    style = RNG.choice(["wood", "checkered", "linen", "dark_slate", "plate"])
    im = Image.new("RGB", (size, size), (180, 160, 140))
    draw = ImageDraw.Draw(im)
    if style == "wood":
        base = (RNG.randint(120, 175), RNG.randint(80, 125), RNG.randint(45, 85))
        im = Image.new("RGB", (size, size), base)
        draw = ImageDraw.Draw(im)
        for y in range(0, size, RNG.randint(6, 14)):
            delta = RNG.randint(-18, 18)
            c = tuple(max(0, min(255, v + delta)) for v in base)
            draw.line([(0, y), (size, y)], fill=c, width=RNG.randint(1, 3))
    elif style == "checkered":
        c1 = (242, 240, 236)
        c2 = RNG.choice([(195, 55, 55), (55, 95, 165), (65, 130, 80)])
        step = RNG.choice([20, 28, 36])
        for y in range(0, size, step):
            for x in range(0, size, step):
                c = c1 if ((x // step + y // step) % 2 == 0) else c2
                draw.rectangle([x, y, x + step, y + step], fill=c)
    elif style == "linen":
        base = (RNG.randint(205, 238), RNG.randint(200, 232), RNG.randint(188, 222))
        im = Image.new("RGB", (size, size), base)
    elif style == "dark_slate":
        base = (RNG.randint(35, 65), RNG.randint(38, 68), RNG.randint(42, 72))
        im = Image.new("RGB", (size, size), base)
    else:
        im = Image.new("RGB", (size, size), (145, 118, 92))
        draw = ImageDraw.Draw(im)
        draw.ellipse([16, 16, size - 16, size - 16], fill=(242, 242, 240), outline=(210, 210, 206), width=4)
    return im


def to_nchw(im: Image.Image) -> np.ndarray:
    im2 = im.resize((256, 256), Image.BILINEAR)
    arr = np.asarray(im2, dtype=np.float32) / 255.0
    return np.transpose(arr, (2, 0, 1))


def center_crop(im: Image.Image, frac: float = 1.0) -> Image.Image:
    w, h = im.size
    side = max(32, min(w, h, round(min(w, h) * frac)))
    l, t = (w - side) // 2, (h - side) // 2
    return im.crop((l, t, l + side, t + side))


def make_5_augs(im: Image.Image) -> list[np.ndarray]:
    # 1. Full center square
    c1 = center_crop(im, 1.0)
    # 2. Tight plate zoom (70%)
    c2 = center_crop(im, 0.70)
    # 3. Flipped + lighting jitter
    c3 = ImageOps.mirror(center_crop(im, 0.88))
    c3 = ImageEnhance.Brightness(c3).enhance(RNG.uniform(0.78, 1.22))
    c3 = ImageEnhance.Color(c3).enhance(RNG.uniform(0.82, 1.20))
    # 4. Synthetic table/tablecloth/plate composite (off-center!)
    bg = make_table_bg(256)
    scale = RNG.randint(136, 192)
    fg = center_crop(im, 0.90).resize((scale, scale), Image.BILINEAR)
    mask = Image.new("L", (scale, scale), 0)
    ImageDraw.Draw(mask).ellipse([4, 4, scale - 4, scale - 4], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=4))
    ox = RNG.randint(8, 256 - scale - 8)
    oy = RNG.randint(8, 256 - scale - 8)
    bg.paste(fg, (ox, oy), mask)
    c4 = bg
    # 5. Slight handheld tilt + mild contrast/softness
    c5 = center_crop(im, 0.84).rotate(RNG.uniform(-11, 11), resample=Image.BILINEAR)
    c5 = ImageEnhance.Contrast(c5).enhance(RNG.uniform(0.84, 1.18))
    return [to_nchw(x) for x in (c1, c2, c3, c4, c5)]


class StreamEmbedder:
    def __init__(self, batch_size: int = 32):
        self.bs = batch_size
        self.buf_x = []
        self.buf_y = []
        self.all_embs = []
        self.all_y = []

    def add(self, arr_nchw: np.ndarray, label: int):
        self.buf_x.append(arr_nchw)
        self.buf_y.append(label)
        if len(self.buf_x) >= self.bs:
            self.flush()

    def flush(self):
        if not self.buf_x:
            return
        embs = clip_sess.run(None, {"pixel_values": np.stack(self.buf_x)})[0].astype(np.float32)
        embs /= np.linalg.norm(embs, axis=1, keepdims=True) + 1e-12
        self.all_embs.append(embs)
        self.all_y.append(np.array(self.buf_y, dtype=np.int32))
        self.buf_x.clear()
        self.buf_y.clear()

    def result(self):
        self.flush()
        if not self.all_embs:
            return np.zeros((0, 512), dtype=np.float32), np.zeros((0,), dtype=np.int32)
        return np.concatenate(self.all_embs, axis=0), np.concatenate(self.all_y, axis=0)


def main():
    # 1. Load existing 10,348 MobileCLIP2-S2 food embs + 975 real non-food embs
    v4 = np.load(V4_CACHE)
    base_X = v4["X"].astype(np.float32)
    base_y = v4["y"].astype(np.int32)
    base_neg = v4["neg"].astype(np.float32)
    print(f"Loaded v4 S2 cache: X={base_X.shape}, neg={base_neg.shape}", flush=True)

    train_emb = StreamEmbedder(32)
    val_dk_emb = StreamEmbedder(32)

    # 2. Embed all 357 harvested Danish/international photos with strict 1-photo holdout per class (>=4)
    dk_train_imgs = 0
    dk_val_imgs = 0
    for cdir in sorted(HARVEST_DIR.iterdir()):
        if not cdir.is_dir():
            continue
        cid = cdir.name
        if cid not in ID2IDX:
            continue
        cidx = ID2IDX[cid]
        imgs = sorted(cdir.glob("*.jpg"))
        if not imgs:
            continue
        if len(imgs) >= 4:
            # Strictly hold out the LAST photo as unseen Danish validation!
            val_path = imgs[-1]
            train_paths = imgs[:-1]
            try:
                vim = ImageOps.exif_transpose(Image.open(val_path).convert("RGB"))
                val_dk_emb.add(to_nchw(center_crop(vim, 1.0)), cidx)
                dk_val_imgs += 1
            except Exception:
                pass
        else:
            train_paths = imgs

        for p in train_paths:
            try:
                im = ImageOps.exif_transpose(Image.open(p).convert("RGB"))
                for aug in make_5_augs(im):
                    train_emb.add(aug, cidx)
                dk_train_imgs += 1
            except Exception:
                pass
    print(f"Embedded harvested Danish/intl photos: {dk_train_imgs} train (x5 augs) | {dk_val_imgs} strictly held-out val", flush=True)

    # 3. Mine newly mapped classes + extra hard multi-item crops from FoodSeg103 train shards!
    FS_NEW_MAP = {
        6: "popcorn",
        19: "cashewnoedder",
        23: "peanuts",
        26: "dadler",
        47: "flaeskesteg",
        85: "asparges",
        91: "spidskaal",
    }
    # Also boost low-count FoodSeg103 classes (fruits, veggies, eggs, fish, bread, cheese)
    FS_BOOST_MAP = {
        24: "kogte_aeg",
        25: "aeble",
        28: "avocado_hel",
        29: "banan",
        30: "jordbaer",
        32: "blaabaer",
        33: "hindbaer",
        37: "citron",
        38: "paere",
        41: "vindruer",
        42: "kiwi",
        44: "appelsin",
        45: "vandmelon",
        49: "poelser",
        54: "hvid_fisk",
        56: "rejer",
        73: "tomat",
        82: "agurk",
        84: "gulerod",
        87: "broccoli_dampet",
        94: "peberfrugt",
        102: "groen_salat_feta",
    }
    fs_counts = {}
    fs_added = 0
    for shard_idx in range(3):
        sp = Path(f"/tmp/food_datasets/foodseg103_train_{shard_idx}.parquet")
        if not sp.exists():
            continue
        tbl = pq.read_table(sp)
        for i in range(len(tbl)):
            im = Image.open(io.BytesIO(tbl["image"][i].as_py()["bytes"])).convert("RGB")
            lb = np.asarray(Image.open(io.BytesIO(tbl["label"][i].as_py()["bytes"])))
            w, h = im.size
            for cid in np.unique(lb):
                cid = int(cid)
                target_id = FS_NEW_MAP.get(cid) or FS_BOOST_MAP.get(cid)
                if not target_id or target_id not in ID2IDX:
                    continue
                cap = 90 if cid in FS_NEW_MAP else 45
                if fs_counts.get(target_id, 0) >= cap:
                    continue
                ys, xs = np.where(lb == cid)
                if len(xs) < 600:
                    continue
                x1, x2 = max(0, int(xs.min()) - 8), min(w, int(xs.max()) + 8)
                y1, y2 = max(0, int(ys.min()) - 8), min(h, int(ys.max()) + 8)
                if x2 - x1 < 32 or y2 - y1 < 32:
                    continue
                crop = im.crop((x1, y1, x2, y2))
                train_emb.add(to_nchw(crop), ID2IDX[target_id])
                fs_counts[target_id] = fs_counts.get(target_id, 0) + 1
                fs_added += 1
    print(f"Mined {fs_added} extra FoodSeg103 segmented crops across {len(fs_counts)} classes", flush=True)

    # 4. Mine newly mapped classes from Food-101 train shards!
    F101_NEW_MAP = {
        "beet_salad": "roedbeder",
        "chicken_curry": "butter_chicken",
        "croque_madame": "toast_skinke_ost",
        "greek_salad": "groen_salat_feta",
        "pork_chop": "flaeskesteg",
        "tuna_tartare": "tun_salat",
        "pulled_pork_sandwich": "club_sandwich",
    }
    f101_counts = {}
    f101_added = 0
    for shard_idx in range(8):
        sp = Path(f"/tmp/food_datasets/food101_train/train_{shard_idx:02d}.parquet")
        if not sp.exists():
            continue
        tbl = pq.read_table(sp)
        hf_meta = json.loads(tbl.schema.metadata[b"huggingface"].decode("utf-8"))
        names = hf_meta["info"]["features"]["label"]["names"]
        for i in range(len(tbl)):
            lbl = names[tbl["label"][i].as_py()]
            target_id = F101_NEW_MAP.get(lbl)
            if not target_id or target_id not in ID2IDX:
                continue
            if f101_counts.get(target_id, 0) >= 85:
                continue
            im = Image.open(io.BytesIO(tbl["image"][i].as_py()["bytes"])).convert("RGB")
            train_emb.add(to_nchw(center_crop(im, 0.90)), ID2IDX[target_id])
            f101_counts[target_id] = f101_counts.get(target_id, 0) + 1
            f101_added += 1
    print(f"Mined {f101_added} extra Food-101 train images across {len(f101_counts)} classes", flush=True)

    # 5. Also add 300 synthetic messy tablecloth/wood/empty-plate non-food negatives
    neg_emb = StreamEmbedder(32)
    for _ in range(300):
        neg_emb.add(to_nchw(make_table_bg(256)), 0)
    extra_neg, _ = neg_emb.result()

    new_X, new_y = train_emb.result()
    val_X, val_y = val_dk_emb.result()

    comb_X = np.concatenate([base_X, new_X], axis=0).astype(np.float32)
    comb_y = np.concatenate([base_y, new_y], axis=0).astype(np.int32)
    comb_neg = np.concatenate([base_neg, extra_neg], axis=0).astype(np.float32)

    np.savez_compressed(V5_TRAIN_CACHE, X=comb_X, y=comb_y, neg=comb_neg)
    np.savez_compressed(V5_VAL_DK_CACHE, X=val_X, y=val_y)
    covered = len(set(comb_y.tolist()))
    print(
        f"SAVED {V5_TRAIN_CACHE}: X={comb_X.shape} ({covered}/178 classes trained!), "
        f"neg={comb_neg.shape} | val_dk={val_X.shape}",
        flush=True,
    )


if __name__ == "__main__":
    main()
