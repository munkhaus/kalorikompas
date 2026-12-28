#!/usr/bin/env python3
"""Builds assets/models/food_clip_index.bin (KKCL v2) using Apple MobileCLIP-S0 FP16
text encoder with:
- Scene-invariant multi-template food prompts
- Mean-centered (alpha=0.70) debiased food embeddings (eliminates plate/table/tablecloth bias)
- Raw food embeddings (for calibrated confidence & non-food gating)
- 7 separate non-food anchor embeddings (empty table, tablecloth, empty plate, keyboard, person, pet, room)

Automatically benchmarks Clean (35), Hard Table/Plate/Tablecloth (60),
Extreme Off-Center (24), Real Cluttered Wikimedia Commons (18), and Non-Food Negatives (5).
"""

from __future__ import annotations

import json
import re
import struct
import sys
from pathlib import Path

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

DEBIAS_ALPHA = 0.70

FOOD_DESCS: dict[str, list[str]] = {
    "vindruer": [
        "fresh green seedless grapes",
        "fresh red or purple grapes",
        "a bunch of grapes",
        "loose grapes fruit",
    ],
    "mandarin": [
        "mandarin orange or clementine fruit",
        "tangerine citrus fruit",
        "peeled mandarin orange segments",
    ],
    "appelsin": [
        "large whole navel orange citrus fruit",
        "sliced orange halves",
    ],
    "citron": [
        "yellow lemon citrus fruit",
        "sliced yellow lemon",
    ],
    "banan": [
        "yellow banana fruit",
        "peeled banana or bunch of bananas",
    ],
    "aeble": [
        "fresh red or green apple fruit",
        "whole crisp apple or apple slices",
    ],
    "paere": [
        "fresh green or yellow pear fruit",
        "whole ripe pear",
    ],
    "kiwi": [
        "fresh fuzzy brown kiwi fruit",
        "sliced green kiwifruit with black seeds",
    ],
    "jordbaer": [
        "fresh red strawberries",
        "sliced red strawberries",
    ],
    "blaabaer": [
        "fresh dark blue blueberries",
        "handful of blueberries",
    ],
    "hindbaer": [
        "fresh red raspberries",
        "ripe red raspberries",
    ],
    "vandmelon": [
        "fresh red watermelon slice with green rind",
        "cubed red watermelon",
    ],
    "mango": [
        "fresh ripe mango fruit",
        "diced yellow mango",
    ],
    "ananas": [
        "fresh yellow pineapple fruit",
        "sliced pineapple rings or chunks",
    ],
    "tomat": [
        "fresh whole red tomatoes",
        "ripe red cherry tomatoes",
        "sliced red tomato",
    ],
    "agurk": [
        "fresh green cucumber",
        "sliced green cucumber rounds",
    ],
    "gulerod": [
        "fresh raw orange carrots",
        "peeled carrot sticks",
    ],
    "avocado_hel": [
        "fresh green avocado cut in half with pit",
        "sliced green avocado fruit",
    ],
    "broccoli_dampet": [
        "fresh green broccoli florets",
        "steamed green broccoli",
    ],
    "blomkaal": [
        "fresh white cauliflower head",
        "white cauliflower florets",
    ],
    "peberfrugt": [
        "fresh red yellow or green bell pepper",
        "sliced sweet bell pepper",
    ],
    "champignon": [
        "fresh white or brown button mushrooms",
        "sliced mushrooms",
    ],
    "havregryn_groed": [
        "cooked warm oatmeal porridge",
        "bowl of oats porridge",
    ],
    "skyr_baer": [
        "thick white yogurt or skyr with berries and granola",
        "greek yogurt bowl with fruit",
    ],
    "hytteost": [
        "white lumpy cottage cheese curds",
        "scoop of cottage cheese",
    ],
    "ost_skiver": [
        "sliced yellow gouda or cheddar cheese",
        "block of yellow cheese wedges",
    ],
    "rugbroed_aeg": [
        "dark brown seeded danish rye bread slices",
        "rye bread smorrebrod topped with sliced boiled egg",
    ],
    "rugbroed_makrel": [
        "dark rye bread open sandwich topped with canned mackerel in red tomato sauce",
    ],
    "rugbroed_ost": [
        "dark brown rye bread slice topped with yellow cheese slice",
    ],
    "surdejsbolle_smor": [
        "crusty rustic sourdough bread roll or bun",
        "bread bun cut in half with butter",
    ],
    "avocadomad": [
        "toasted bread slice topped with sliced green avocado",
        "avocado toast",
    ],
    "spejlaeg_toast": [
        "fried sunny side up eggs with yellow yolk",
        "pan fried eggs on toast",
    ],
    "kogte_aeg": [
        "peeled hard boiled eggs",
        "boiled egg cut in half showing yellow yolk",
    ],
    "kyllingebryst": [
        "cooked grilled chicken breast fillet",
        "sliced white cooked chicken meat",
    ],
    "laks_ovn": [
        "cooked baked pink salmon fish fillet",
        "grilled salmon fillet",
    ],
    "frikadeller": [
        "pan fried brown meatballs",
        "danish frikadeller meatballs",
    ],
    "hakkeboef": [
        "grilled beef steak or browned beef burger patty",
        "cooked seared beef meat",
    ],
    "tofu_stegt": [
        "pan fried golden brown tofu cubes",
        "crispy diced tofu",
    ],
    "pasta_bolognese": [
        "spaghetti pasta with red meat bolognese tomato sauce",
        "pasta bolognese",
    ],
    "pasta_carbonara": [
        "creamy spaghetti carbonara pasta with bacon and parmesan",
    ],
    "lasagne": [
        "baked layered lasagna with melted browned cheese",
        "slice of meat lasagna",
    ],
    "kylling_karry_ris": [
        "yellow chicken curry sauce served with white rice",
    ],
    "pizza_margherita": [
        "baked pizza margherita or pepperoni pizza",
        "slice of melted cheese pizza",
    ],
    "burger_okse": [
        "cheeseburger or hamburger in a sesame bun with lettuce",
    ],
    "groen_salat_feta": [
        "fresh green leafy vegetable salad with feta cheese cucumber and tomato",
        "mixed green salad",
    ],
    "poke_bowl_laks": [
        "salmon poke bowl with sushi rice edamame beans and avocado",
    ],
    "sushi_mix": [
        "japanese sushi rolls maki and salmon nigiri",
    ],
    "tomatsuppe": [
        "smooth red tomato soup in a bowl",
        "creamy red tomato soup",
    ],
    "ramen_nudler": [
        "asian ramen noodle soup or stir fried wok noodles",
    ],
    "wrap_kylling": [
        "rolled tortilla wrap or burrito filled with chicken and greens",
    ],
    "falafel_hummus": [
        "crispy fried falafel balls with creamy hummus and pita",
    ],
    "hotdog": [
        "hot dog sausage inside a hot dog bun with ketchup mustard and fried onions",
    ],
    "pommes_frites": [
        "golden crispy french fries potato chips",
    ],
    "kogte_kartofler": [
        "whole boiled yellow potatoes",
        "cooked peeled potatoes",
    ],
    "kogt_ris": [
        "steamed plain white jasmine rice",
        "cooked fluffy white rice",
    ],
    "mandler": [
        "raw whole brown almond nuts",
        "handful of roasted almonds",
    ],
    "moerk_chokolade": [
        "squares of dark chocolate bar",
        "broken dark chocolate pieces",
    ],
    "proteinbar": [
        "chocolate coated protein energy bar",
    ],
    "croissant": [
        "flaky golden crescent shaped french croissant pastry",
    ],
    "kanelsnegl": [
        "swirled glazed cinnamon roll pastry kanelsnegl",
    ],
    "pandekager": [
        "stack of golden pancakes or belgian waffles",
    ],
    "is_flodeis": [
        "scoops of ice cream or gelato in a bowl or waffle cone",
    ],
    "caffe_latte": [
        "cup of caffe latte or cappuccino with steamed milk foam",
    ],
    "sort_kaffe": [
        "mug of dark black coffee or espresso",
    ],
    "smoothie_baer": [
        "thick purple or pink berry smoothie in a glass",
    ],
    "proteinshake": [
        "protein shake in a shaker bottle or glass",
    ],
}

SCENE_TEMPLATES = [
    "a photo of {}",
    "a close-up photo of {}",
    "a photo of {} served on a plate",
    "a photo of {} in a bowl",
]

NOT_FOOD_GROUPS: list[list[str]] = [
    ["a photo of a computer keyboard or laptop", "electronics computer screen and mouse"],
    ["an empty wooden table surface with no food", "bare wood texture table top"],
    ["a checkered or patterned fabric tablecloth with no food", "blank textile pattern cloth"],
    ["a photo of an empty white plate with no food", "clean empty ceramic dish"],
    ["a photo of a person face portrait or hand", "selfie of a human"],
    ["a photo of a dog or cat pet animal", "animal pet indoors"],
    ["a photo of a car street building or room furniture", "empty sofa chair wall floor"],
]


def load_clip_tokenizer(tokenizer_json: Path):
    tj = json.loads(tokenizer_json.read_text(encoding="utf-8"))
    vocab = tj["model"]["vocab"]
    merges_raw = tj["model"]["merges"]
    bpe_ranks = {
        (tuple(m.split()) if isinstance(m, str) else tuple(m)): i
        for i, m in enumerate(merges_raw)
    }

    bs = (
        list(range(ord("!"), ord("~") + 1))
        + list(range(ord("¡"), ord("¬") + 1))
        + list(range(ord("®"), ord("ÿ") + 1))
    )
    cs = bs[:]
    n = 0
    for b in range(256):
        if b not in bs:
            bs.append(b)
            cs.append(256 + n)
            n += 1
    byte_enc = dict(zip(bs, [chr(c) for c in cs]))
    pat = re.compile(
        r"""<\|startoftext\|>|<\|endoftext\|>|'s|'t|'re|'ve|'m|'ll|'d|[a-zA-Z]+|[0-9]+|[^\s\w]+""",
        re.IGNORECASE,
    )
    sot, eot = vocab["<|startoftext|>"], vocab["<|endoftext|>"]

    def bpe(token: str) -> tuple[str, ...]:
        word = tuple(token[:-1]) + (token[-1] + "</w>",)
        while len(word) > 1:
            pairs = [(word[i], word[i + 1]) for i in range(len(word) - 1)]
            bigram = min(pairs, key=lambda p: bpe_ranks.get(p, float("inf")))
            if bigram not in bpe_ranks:
                break
            first, second = bigram
            new_word, i = [], 0
            while i < len(word):
                if i < len(word) - 1 and word[i] == first and word[i + 1] == second:
                    new_word.append(first + second)
                    i += 2
                else:
                    new_word.append(word[i])
                    i += 1
            word = tuple(new_word)
        return word

    def tokenize(text: str) -> list[int]:
        ids = [sot]
        for t in pat.findall(re.sub(r"\s+", " ", text.lower().strip())):
            enc = "".join(byte_enc[b] for b in t.encode("utf-8"))
            for bt in bpe(enc):
                if bt in vocab:
                    ids.append(vocab[bt])
        ids = ids[:76] + [eot]
        return ids + [0] * (77 - len(ids))

    return tokenize


def locate_foreground_center(im: Image.Image) -> tuple[float, float]:
    sm = im.convert("RGB").resize((32, 32), Image.BILINEAR)
    arr = np.asarray(sm, dtype=np.float32) / 255.0
    border = np.concatenate([
        arr[:3, :, :].reshape(-1, 3),
        arr[-3:, :, :].reshape(-1, 3),
        arr[:, :3, :].reshape(-1, 3),
        arr[:, -3:, :].reshape(-1, 3),
    ], axis=0)
    bg_med = np.median(border, axis=0)
    dist = np.linalg.norm(arr - bg_med[None, None, :], axis=2)
    dist[:3, :] = 0
    dist[-3:, :] = 0
    dist[:, :3] = 0
    dist[:, -3:] = 0
    thr = float(np.percentile(dist[3:-3, 3:-3], 65))
    w = np.maximum(0.0, dist - thr) ** 2
    total = float(w.sum())
    if total < 1e-6:
        return 0.5, 0.5
    ys, xs = np.mgrid[0:32, 0:32]
    cx = float((xs * w).sum() / total) / 31.0
    cy = float((ys * w).sum() / total) / 31.0
    return float(np.clip(cx, 0.22, 0.78)), float(np.clip(cy, 0.22, 0.78))


def extract_4crop_batch(im: Image.Image, vis, vis_in: str) -> np.ndarray:
    im = im.convert("RGB")
    w, h = im.size
    m = min(w, h)
    sx, sy = locate_foreground_center(im)
    specs = [
        (1.0, 0.5, 0.5),
        (0.68, 0.5, 0.5),
        (0.46, 0.5, 0.5),
        (0.52, sx, sy),
    ]
    batch = []
    for frac, fx, fy in specs:
        side = max(32, int(round(m * frac)))
        cx = int(round(w * fx))
        cy = int(round(h * fy))
        l = max(0, min(w - side, cx - side // 2))
        t = max(0, min(h - side, cy - side // 2))
        crop = im.crop((l, t, l + side, t + side)).resize((256, 256), Image.BILINEAR)
        batch.append((np.asarray(crop, dtype=np.float32) / 255.0).transpose(2, 0, 1))
    embs = vis.run(None, {vis_in: np.stack(batch, axis=0)})[0].astype(np.float32)
    embs /= (np.linalg.norm(embs, axis=1, keepdims=True) + 1e-9)
    return embs


def main() -> int:
    model_dir = Path("/tmp/mobileclip_s0")
    out_path = Path("assets/models/food_clip_index.bin")
    out_path.parent.mkdir(parents=True, exist_ok=True)

    tokenize = load_clip_tokenizer(model_dir / "tokenizer.json")
    txt = ort.InferenceSession(
        str(model_dir / "text_model_fp16.onnx"), providers=["CPUExecutionProvider"]
    )
    txt_in = txt.get_inputs()[0].name

    def encode_group(texts: list[str]) -> np.ndarray:
        inps = np.array([tokenize(t) for t in texts], dtype=np.int64)
        vecs = txt.run(None, {txt_in: inps})[0].astype(np.float32)
        vecs /= (np.linalg.norm(vecs, axis=1, keepdims=True) + 1e-9)
        avg = vecs.mean(axis=0).astype(np.float32)
        return avg / (np.linalg.norm(avg) + 1e-9)

    food_ids = list(FOOD_DESCS.keys())
    raw_food_mat = np.stack(
        [
            encode_group([tpl.format(d) for d in FOOD_DESCS[fid] for tpl in SCENE_TEMPLATES])
            for fid in food_ids
        ],
        axis=0,
    ).astype("<f4")

    mean_food = raw_food_mat.mean(axis=0, keepdims=True)
    debiased_food_mat = (raw_food_mat - DEBIAS_ALPHA * mean_food).astype(np.float32)
    debiased_food_mat /= (np.linalg.norm(debiased_food_mat, axis=1, keepdims=True) + 1e-9)
    debiased_food_mat = debiased_food_mat.astype("<f4")

    not_food_mat = np.stack([encode_group(g) for g in NOT_FOOD_GROUPS], axis=0).astype("<f4")

    food_count, dim = raw_food_mat.shape
    not_food_count = not_food_mat.shape[0]
    meta_bytes = json.dumps(food_ids).encode("utf-8")

    with out_path.open("wb") as f:
        f.write(b"KKCL")
        f.write(struct.pack("<IIIII", 2, food_count, not_food_count, dim, len(meta_bytes)))
        f.write(meta_bytes)
        f.write(debiased_food_mat.tobytes())
        f.write(raw_food_mat.tobytes())
        f.write(not_food_mat.tobytes())

    print(
        f"[build_food_clip_index] Wrote KKCL v2 {out_path} "
        f"({out_path.stat().st_size} bytes, {food_count} foods + {not_food_count} not-food anchors x {dim}D)"
    )

    # Run full multi-suite benchmark (Clean + Hard Table/Plate/Cloth + Extreme Off-Center + Real Cluttered + Non-Food)
    vis = ort.InferenceSession(
        "assets/models/mobileclip_s0_vision_fp16.onnx", providers=["CPUExecutionProvider"]
    )
    vis_in = vis.get_inputs()[0].name

    def classify(im: Image.Image):
        embs = extract_4crop_batch(im, vis, vis_in)  # [4, 512]
        deb_per_crop = embs @ debiased_food_mat.T    # [4, 66]
        deb_max = deb_per_crop.max(axis=0)           # [66]
        order = np.argsort(-deb_max)
        top3 = [(food_ids[i], float(deb_max[i])) for i in order[:3]]

        raw_per_crop = embs @ raw_food_mat.T         # [4, 66]
        raw_food_max = float(raw_per_crop.max())
        # Focus crop = best among mid(1), tight(2), saliency(3)
        focus_idx = 1 + int(np.argmax(raw_per_crop[1:].max(axis=1)))
        raw_focus = float(raw_per_crop[focus_idx].max())
        nf_focus = float((embs[focus_idx] @ not_food_mat.T).max())
        is_nf = (nf_focus > raw_focus + 0.005) or (raw_food_max < 0.140)
        return top3, is_nf

    def make_bg(kind: str, w=640, h=480) -> Image.Image:
        im = Image.new("RGB", (w, h))
        dr = ImageDraw.Draw(im)
        if kind == "wood_table":
            arr = np.zeros((h, w, 3), dtype=np.uint8)
            for y in range(h):
                g = int(14 * np.sin(y * 0.13) + 8 * np.sin(y * 0.41))
                arr[y, :, 0] = np.clip(118 + g, 0, 255)
                arr[y, :, 1] = np.clip(78 + g // 2, 0, 255)
                arr[y, :, 2] = np.clip(46 + g // 3, 0, 255)
            im = Image.fromarray(arr)
        elif kind == "checkered_tablecloth":
            sq = 32
            for y in range(0, h, sq):
                for x in range(0, w, sq):
                    c = (205, 45, 45) if ((x // sq + y // sq) % 2 == 0) else (245, 240, 232)
                    dr.rectangle([x, y, x + sq, y + sq], fill=c)
        elif kind == "floral_linen_cloth":
            dr.rectangle([0, 0, w, h], fill=(224, 218, 206))
            for y in range(20, h, 48):
                for x in range(20, w, 48):
                    dr.ellipse([x - 10, y - 10, x + 10, y + 10], fill=(95, 130, 155))
                    dr.ellipse([x + 12, y + 12, x + 22, y + 22], fill=(140, 165, 115))
        elif kind == "dark_granite":
            rng = np.random.default_rng(123)
            noise = rng.integers(35, 85, size=(h, w, 1), dtype=np.uint8)
            im = Image.fromarray(np.repeat(noise, 3, axis=2))
        elif kind == "empty_plate":
            im = make_bg("wood_table", w, h)
            dr = ImageDraw.Draw(im)
            dr.ellipse([160, 80, 480, 400], fill=(244, 244, 242), outline=(210, 210, 206), width=5)
        return im

    def compose(food_img: Image.Image, bg_kind: str, with_plate: bool, scale: float, dim_warm: bool, fx=0.5, fy=0.5):
        bg = make_bg(bg_kind, 640, 480)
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

    bench_dir = Path("/tmp/bench_imgs")
    clean_tests = [
        ("vindruer", "Grape"), ("vindruer", "Thompson_Seedless"),
        ("mandarin", "Mandarin_orange"), ("mandarin", "Clementine"),
        ("appelsin", "Orange_(fruit)"), ("banan", "Banana"), ("aeble", "Apple"),
        ("paere", "Pear"), ("kiwi", "Kiwifruit"), ("jordbaer", "Strawberry"),
        ("blaabaer", "Blueberry"), ("tomat", "Tomato"), ("agurk", "Cucumber"),
        ("gulerod", "Carrot"), ("avocado_hel", "Avocado"), ("broccoli_dampet", "Broccoli"),
        ("havregryn_groed", "Oatmeal"), ("skyr_baer", "Yogurt"), ("rugbroed_aeg", "Rye_bread"),
        ("ost_skiver", "Cheese"), ("kogte_aeg", "Boiled_egg"), ("spejlaeg_toast", "Fried_egg"),
        ("kyllingebryst", "Chicken_breast"), ("laks_ovn", "Salmon_as_food"),
        ("frikadeller", "Meatball"), ("pasta_bolognese", "Spaghetti_Bolognese"),
        ("lasagne", "Lasagna"), ("pizza_margherita", "Pizza_Margherita"),
        ("burger_okse", "Hamburger"), ("groen_salat_feta", "Greek_salad"),
        ("sushi_mix", "Sushi"), ("croissant", "Croissant"),
        ("moerk_chokolade", "Dark_chocolate"), ("mandler", "Almond"), ("caffe_latte", "Latte"),
    ]
    key_foods = [
        ("vindruer", "Thompson_Seedless"), ("vindruer", "Grape"),
        ("mandarin", "Mandarin_orange"), ("mandarin", "Clementine"),
        ("aeble", "Apple"), ("banan", "Banana"), ("kiwi", "Kiwifruit"),
        ("jordbaer", "Strawberry"), ("tomat", "Tomato"), ("rugbroed_aeg", "Rye_bread"),
        ("ost_skiver", "Cheese"), ("frikadeller", "Meatball"),
        ("pasta_bolognese", "Spaghetti_Bolognese"), ("pizza_margherita", "Pizza_Margherita"),
        ("groen_salat_feta", "Greek_salad"),
    ]

    def run_suite(title, items):
        t1 = t3 = n = nf_fp = 0
        for exp, im in items:
            top3, is_nf = classify(im)
            n += 1
            t1 += (top3[0][0] == exp)
            t3 += any(x[0] == exp for x in top3)
            nf_fp += int(is_nf)
        print(f"  {title:34s}: Top-1={t1:2d}/{n} ({100*t1/max(1,n):5.1f}%) | Top-3={t3:2d}/{n} ({100*t3/max(1,n):5.1f}%) | falseNotFood={nf_fp}")

    run_suite("1. Clean Real Photos (35)", [(e, Image.open(bench_dir / f"{t}.jpg")) for e, t in clean_tests if (bench_dir / f"{t}.jpg").exists()])

    hard_table = []
    for e, t in key_foods:
        fim = Image.open(bench_dir / f"{t}.jpg")
        hard_table.append((e, compose(fim, "wood_table", True, 0.44, False, 0.50, 0.50)))
        hard_table.append((e, compose(fim, "checkered_tablecloth", True, 0.42, False, 0.50, 0.50)))
        hard_table.append((e, compose(fim, "floral_linen_cloth", True, 0.44, True, 0.54, 0.46)))
        hard_table.append((e, compose(fim, "dark_granite", False, 0.36, True, 0.46, 0.54)))
    run_suite("2. Hard Table/Plate/Cloth (60)", hard_table)

    extreme_off = []
    for e, t in key_foods[:8]:
        fim = Image.open(bench_dir / f"{t}.jpg")
        extreme_off.append((e, compose(fim, "wood_table", True, 0.34, False, 0.27, 0.30)))
        extreme_off.append((e, compose(fim, "checkered_tablecloth", True, 0.36, False, 0.73, 0.68)))
        extreme_off.append((e, compose(fim, "floral_linen_cloth", True, 0.35, True, 0.28, 0.70)))
    run_suite("3. Extreme Off-Center (24)", extreme_off)

    cluttered = [(fp.name.split("__")[0], Image.open(fp)) for fp in sorted(Path("/tmp/hard_bench_imgs").glob("*.jpg"))]
    if cluttered:
        run_suite("4. Real Cluttered Commons (18)", cluttered)

    negs = [
        Image.open(bench_dir / "Computer_keyboard.jpg"),
        make_bg("wood_table"),
        make_bg("checkered_tablecloth"),
        make_bg("floral_linen_cloth"),
        make_bg("empty_plate"),
    ]
    nf_ok = sum(1 for im in negs if classify(im)[1])
    print(f"  {'5. Non-Food Negatives (5)':34s}: Rejected={nf_ok}/{len(negs)} ({100*nf_ok/len(negs):5.1f}%)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
