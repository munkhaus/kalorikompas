#!/usr/bin/env python3
"""Builds assets/models/food_clip_index.bin using Apple MobileCLIP-S0 FP16 text encoder
and benchmarks the generated binary index directly on 36 real food photographs.
"""

from __future__ import annotations

import json
import re
import struct
import sys
from pathlib import Path

import numpy as np
import onnxruntime as ort
from PIL import Image

# Multi-prompt text ensembles for every FoodItem.id in LocalFoodLibrary + __not_food__ anchors.
FOOD_PROMPTS: dict[str, list[str]] = {
    "vindruer": ["a photo of fresh green or red grapes", "a bunch of grapes fruit", "seedless grapes"],
    "mandarin": ["a photo of a mandarin orange or clementine", "tangerine clementine citrus fruit", "whole or peeled mandarin"],
    "appelsin": ["a photo of a large navel orange citrus fruit", "sliced orange fruit"],
    "citron": ["a photo of a yellow lemon citrus fruit", "fresh yellow lemon"],
    "banan": ["a photo of a yellow banana fruit", "fresh yellow bananas"],
    "aeble": ["a photo of a fresh red or green apple fruit", "crisp apple fruit"],
    "paere": ["a photo of a fresh pear fruit", "green or yellow pear fruit"],
    "kiwi": ["a photo of a fresh kiwi fruit", "sliced green kiwifruit"],
    "jordbaer": ["a photo of fresh red strawberries", "bowl of strawberries"],
    "blaabaer": ["a photo of fresh blueberries", "bowl of dark blueberries"],
    "hindbaer": ["a photo of fresh red raspberries", "raspberries fruit"],
    "vandmelon": ["a photo of fresh red watermelon slice", "sliced watermelon fruit"],
    "mango": ["a photo of a fresh mango fruit", "sliced yellow mango"],
    "ananas": ["a photo of a fresh pineapple fruit", "sliced yellow pineapple"],
    "tomat": ["a photo of fresh red tomatoes", "ripe red cherry tomatoes"],
    "agurk": ["a photo of a fresh green cucumber", "sliced green cucumber"],
    "gulerod": ["a photo of fresh orange carrots", "raw orange carrots"],
    "avocado_hel": ["a photo of a fresh green avocado cut in half", "whole green avocado fruit"],
    "broccoli_dampet": ["a photo of fresh green broccoli florets", "steamed green broccoli"],
    "blomkaal": ["a photo of fresh white cauliflower head", "cauliflower florets"],
    "peberfrugt": ["a photo of fresh red yellow or green bell pepper", "sliced bell pepper"],
    "champignon": ["a photo of fresh white or brown mushrooms", "sliced button mushrooms"],
    "havregryn_groed": ["a photo of a bowl of cooked oatmeal porridge", "warm oats porridge"],
    "skyr_baer": ["a photo of a bowl of white yogurt or skyr with berries and granola", "greek yogurt bowl"],
    "hytteost": ["a photo of white cottage cheese curds in a bowl", "cottage cheese"],
    "ost_skiver": ["a photo of sliced yellow cheese or cheddar block", "danish gouda or cheddar cheese"],
    "rugbroed_aeg": ["a photo of dark danish rye bread slices", "rye bread smorrebrod with boiled egg"],
    "rugbroed_makrel": ["a photo of rye bread topped with mackerel in red tomato sauce", "mackerel in tomato on rye bread"],
    "rugbroed_ost": ["a photo of dark rye bread with sliced yellow cheese on top", "rye bread cheese sandwich"],
    "surdejsbolle_smor": ["a photo of a rustic sourdough bread bun or roll", "bread roll with butter and cheese"],
    "avocadomad": ["a photo of avocado toast with sliced green avocado on bread", "rye bread with mashed avocado"],
    "spejlaeg_toast": ["a photo of fried sunny side up eggs on toast", "pan fried eggs"],
    "kogte_aeg": ["a photo of hard boiled eggs", "peeled boiled egg cut in half"],
    "kyllingebryst": ["a photo of cooked grilled chicken breast fillet", "sliced pan seared chicken breast"],
    "laks_ovn": ["a photo of baked or raw salmon fish fillet", "cooked salmon fillet"],
    "frikadeller": ["a photo of pan fried meatballs", "danish frikadeller meatballs"],
    "hakkeboef": ["a photo of a grilled beef steak or ground beef patty", "cooked beef steak"],
    "tofu_stegt": ["a photo of pan fried golden tofu cubes", "crispy tofu"],
    "pasta_bolognese": ["a photo of spaghetti bolognese with meat tomato sauce", "pasta with tomato meat sauce"],
    "pasta_carbonara": ["a photo of creamy spaghetti carbonara pasta with bacon", "pasta carbonara"],
    "lasagne": ["a photo of baked lasagna with melted cheese", "slice of meat lasagna"],
    "kylling_karry_ris": ["a photo of yellow chicken curry with white rice", "curry sauce with chicken and rice"],
    "pizza_margherita": ["a photo of a pizza margherita or pepperoni pizza", "whole pizza or pizza slice"],
    "burger_okse": ["a photo of a cheeseburger or hamburger in a bun", "beef burger"],
    "groen_salat_feta": ["a photo of a fresh green salad bowl with feta cheese and vegetables", "greek salad bowl"],
    "poke_bowl_laks": ["a photo of a salmon poke bowl with rice edamame and avocado", "poke bowl"],
    "sushi_mix": ["a photo of japanese sushi rolls maki and nigiri", "plate of sushi"],
    "tomatsuppe": ["a photo of a bowl of red tomato soup", "creamy tomato soup"],
    "ramen_nudler": ["a photo of a bowl of ramen noodle soup or stir fried noodles", "asian noodle bowl"],
    "wrap_kylling": ["a photo of a tortilla wrap or burrito filled with chicken and greens", "chicken wrap"],
    "falafel_hummus": ["a photo of crispy falafel balls with hummus and pita", "falafel and hummus plate"],
    "hotdog": ["a photo of a hot dog sausage in a bun with ketchup and mustard", "danish hotdog"],
    "pommes_frites": ["a photo of golden crispy french fries", "plate of french fries"],
    "kogte_kartofler": ["a photo of boiled potatoes", "whole cooked yellow potatoes"],
    "kogt_ris": ["a photo of a bowl of steamed white jasmine rice", "plain cooked white rice"],
    "mandler": ["a photo of raw brown almonds nuts", "handful of almonds"],
    "moerk_chokolade": ["a photo of dark chocolate squares or chocolate bar", "pieces of dark chocolate"],
    "proteinbar": ["a photo of a chocolate coated protein bar snack", "protein bar"],
    "croissant": ["a photo of a flaky golden french croissant pastry", "butter croissant"],
    "kanelsnegl": ["a photo of a glazed cinnamon roll pastry", "danish pastry kanelsnegl"],
    "pandekager": ["a photo of a stack of pancakes or waffles", "pancakes with syrup"],
    "is_flodeis": ["a photo of scoops of ice cream or gelato in a bowl or cone", "ice cream"],
    "caffe_latte": ["a photo of a cup of caffe latte or cappuccino with milk foam", "latte art coffee cup"],
    "sort_kaffe": ["a photo of a mug of black coffee or espresso", "black coffee cup"],
    "smoothie_baer": ["a photo of a purple or pink berry smoothie in a glass", "fruit smoothie"],
    "proteinshake": ["a photo of a protein shake bottle or shaker glass", "chocolate or vanilla shake"],
    "__not_food__": [
        "a photo of a computer keyboard or laptop",
        "a photo of an empty wooden table chair or room",
        "a photo of a car street or building",
        "a photo of a dog cat or pet animal",
        "a photo of a person face or hand holding phone",
    ],
}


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


def main() -> int:
    model_dir = Path("/tmp/mobileclip_s0")
    out_path = Path("assets/models/food_clip_index.bin")
    out_path.parent.mkdir(parents=True, exist_ok=True)

    tokenize = load_clip_tokenizer(model_dir / "tokenizer.json")
    txt = ort.InferenceSession(
        str(model_dir / "text_model_fp16.onnx"), providers=["CPUExecutionProvider"]
    )
    txt_in_name = txt.get_inputs()[0].name

    ids = list(FOOD_PROMPTS.keys())
    embs = []
    for fid in ids:
        vecs = []
        for prompt in FOOD_PROMPTS[fid]:
            inp = np.array([tokenize(prompt)], dtype=np.int64)
            v = txt.run(None, {txt_in_name: inp})[0][0].astype(np.float32)
            vecs.append(v / (np.linalg.norm(v) + 1e-9))
        avg = np.mean(vecs, axis=0).astype(np.float32)
        avg = avg / (np.linalg.norm(avg) + 1e-9)
        embs.append(avg)

    mat = np.stack(embs, axis=0).astype("<f4")
    n_items, dim = mat.shape
    meta_bytes = json.dumps(ids).encode("utf-8")

    with out_path.open("wb") as f:
        f.write(b"KKCL")
        f.write(struct.pack("<IIII", 1, n_items, dim, len(meta_bytes)))
        f.write(meta_bytes)
        f.write(mat.tobytes())

    print(f"[build_food_clip_index] Wrote {out_path} ({out_path.stat().st_size} bytes, {n_items} items x {dim}D)")

    # Verify against cached real Wikimedia photos!
    cache = Path("/tmp/bench_imgs")
    vis = ort.InferenceSession(
        "assets/models/mobileclip_s0_vision_fp16.onnx", providers=["CPUExecutionProvider"]
    )
    vis_in_name = vis.get_inputs()[0].name

    tests = [
        ("vindruer", "Grape"),
        ("vindruer", "Thompson_Seedless"),
        ("mandarin", "Mandarin_orange"),
        ("mandarin", "Clementine"),
        ("appelsin", "Orange_(fruit)"),
        ("banan", "Banana"),
        ("aeble", "Apple"),
        ("paere", "Pear"),
        ("kiwi", "Kiwifruit"),
        ("jordbaer", "Strawberry"),
        ("blaabaer", "Blueberry"),
        ("tomat", "Tomato"),
        ("agurk", "Cucumber"),
        ("gulerod", "Carrot"),
        ("avocado_hel", "Avocado"),
        ("broccoli_dampet", "Broccoli"),
        ("havregryn_groed", "Oatmeal"),
        ("skyr_baer", "Yogurt"),
        ("rugbroed_aeg", "Rye_bread"),
        ("ost_skiver", "Cheese"),
        ("kogte_aeg", "Boiled_egg"),
        ("spejlaeg_toast", "Fried_egg"),
        ("kyllingebryst", "Chicken_breast"),
        ("laks_ovn", "Salmon_as_food"),
        ("frikadeller", "Meatball"),
        ("pasta_bolognese", "Spaghetti_Bolognese"),
        ("lasagne", "Lasagna"),
        ("pizza_margherita", "Pizza_Margherita"),
        ("burger_okse", "Hamburger"),
        ("groen_salat_feta", "Greek_salad"),
        ("sushi_mix", "Sushi"),
        ("croissant", "Croissant"),
        ("moerk_chokolade", "Dark_chocolate"),
        ("mandler", "Almond"),
        ("caffe_latte", "Latte"),
        ("__not_food__", "Computer_keyboard"),
    ]

    top1 = top3 = total = 0
    for expected, title in tests:
        img_path = cache / f"{title}.jpg"
        if not img_path.exists():
            continue
        im = Image.open(img_path).convert("RGB")
        w, h = im.size
        sc = 256.0 / min(w, h)
        im = im.resize((int(round(w * sc)), int(round(h * sc))), Image.BILINEAR)
        l, t = (im.width - 256) // 2, (im.height - 256) // 2
        im = im.crop((l, t, l + 256, t + 256))
        arr = (np.asarray(im, dtype=np.float32) / 255.0).transpose(2, 0, 1)[None, ...]
        emb = vis.run(None, {vis_in_name: arr})[0][0].astype(np.float32)
        emb = emb / (np.linalg.norm(emb) + 1e-9)
        sims = mat @ emb
        idxs = np.argsort(sims)[::-1][:3]
        preds = [(ids[i], round(float(sims[i]), 3)) for i in idxs]
        hit1 = preds[0][0] == expected
        hit3 = any(x[0] == expected for x in preds)
        top1 += int(hit1)
        top3 += int(hit3)
        total += 1
        mark = "PASS" if hit1 else ("TOP3" if hit3 else "MISS")
        print(f"  [{mark}] {title:22s} -> {preds}")

    print(f"[benchmark 67-class compiled .bin] Top-1={top1}/{total} ({100*top1/max(1,total):.1f}%), Top-3={top3}/{total} ({100*top3/max(1,total):.1f}%)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
