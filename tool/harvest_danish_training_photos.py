#!/usr/bin/env python3
"""Politely harvests real food photos from Wikimedia Commons (and Open Food Facts
for Danish packaged staples) for all 66 zero-shot & low-shot KaloriKompas v3.2
classes, saving locally under /tmp/food_datasets/wikimedia_v33/<class_id>/.

Uses sequential polite requests (0.18s delay, proper User-Agent) to avoid HTTP 429.
"""
import io
import json
import os
import time
import urllib.parse
import urllib.request
from pathlib import Path
from PIL import Image

OUT_DIR = Path("/tmp/food_datasets/wikimedia_v33")
OUT_DIR.mkdir(parents=True, exist_ok=True)

UA = "KaloriKompasFoodDatasetTrainer/1.0 (https://github.com/munkhaus/kalorikompas)"

# Targeted search terms per under-trained / zero-shot class (max 10 real photos each)
QUERIES = {
    "boller_i_karry": ["boller i karry", "meatballs curry sauce rice"],
    "stegt_flaesk": ["stegt flæsk", "crispy pork belly potatoes parsley sauce"],
    "flaeskesteg": ["flæskesteg", "danish roast pork crackling"],
    "braendende_kaerlighed": ["brændende kærlighed", "mashed potatoes bacon onions"],
    "biksemad": ["biksemad", "pyttipanna fried egg"],
    "tarteletter": ["tarteletter", "vol au vent chicken asparagus"],
    "fiskefrikadeller": ["fiskefrikadeller", "danish fish cakes"],
    "rugbroed_sild": ["smørrebrød sild", "pickled herring rye bread"],
    "rugbroed_rejer": ["smørrebrød rejer", "shrimp open sandwich egg"],
    "rugbroed_roastbeef": ["smørrebrød roastbeef", "roast beef open sandwich"],
    "rugbroed_leverpostej": ["leverpostej rugbrød", "danish liver pate bread"],
    "rugbroed_makrel": ["makrel i tomat rugbrød", "mackerel tomato bread"],
    "rugbroed_spegepoelse": ["spegepølse rugbrød", "salami rye bread open sandwich"],
    "frikadeller": ["frikadeller", "danish meatballs plate"],
    "kartoffelsalat": ["kartoffelsalat", "creamy potato salad chives"],
    "chili_con_carne": ["chili con carne bowl", "beef kidney bean chili"],
    "butter_chicken": ["butter chicken rice", "chicken tikka masala rice"],
    "tun_salat": ["tuna salad bowl", "tunsalat"],
    "laks_salat": ["smoked salmon salad", "salmon salad bowl"],
    "skyr_baer": ["skyr berries bowl", "icelandic skyr yogurt"],
    "graesk_yoghurt": ["greek yogurt bowl", "greek yoghurt honey"],
    "chiagroed": ["chia pudding jar", "chia seed pudding berries"],
    "yoghurt_muesli": ["yogurt granola bowl", "muesli yogurt breakfast"],
    "ymer_drys": ["ymerdrys", "yogurt rye crumbs"],
    "rundstykke_ost": ["rundstykke ost", "bread roll cheese breakfast"],
    "tebirkes": ["tebirkes", "danish poppy seed pastry"],
    "hindbaersnitte": ["hindbærsnitte", "raspberry slice pastry"],
    "romkugle": ["romkugle", "chocolate rum ball sprinkles"],
    "poelsehorn": ["pølsehorn", "sausage roll bun"],
    "pizzasnegl": ["pizzasnegl", "pizza pinwheel roll"],
    "kanelgifler": ["kanelgifler", "mini cinnamon rolls"],
    "kanelsnegl": ["kanelsnegl", "cinnamon roll pastry"],
    "croissant": ["croissant plate", "fresh butter croissant"],
    "proteinbar": ["protein bar snack", "chocolate protein bar"],
    "proteinpudding": ["chocolate pudding cup", "protein pudding"],
    "proteinshake": ["protein shake glass", "chocolate protein shake"],
    "kakaomaelk": ["chocolate milk glass", "cocio chocolate milk"],
    "havredrik": ["oat milk glass", "oat milk carton"],
    "soed_kartoffel": ["baked sweet potato", "roasted sweet potato"],
    "knaekbroed": ["knækbrød", "crispbread slices"],
    "roedbeder": ["pickled beetroot slices", "roasted beetroot"],
    "spidskaal": ["pointed cabbage", "shredded green cabbage"],
    "rosenkaal": ["brussels sprouts roasted", "brussels sprouts plate"],
    "squash": ["zucchini courgette sliced", "grilled zucchini"],
    "asparges": ["green asparagus plate", "roasted asparagus spears"],
    "blomme": ["fresh purple plums", "ripe plums bowl"],
    "grapefrugt": ["pink grapefruit halved", "grapefruit slices"],
    "granataeble": ["pomegranate seeds bowl", "cut open pomegranate"],
    "dadler": ["medjool dates bowl", "dried dates fruit"],
    "kikarter": ["cooked chickpeas bowl", "roasted chickpeas"],
    "cola_zero": ["coca cola zero can", "pepsi max can"],
    "energidrik": ["red bull can", "monster energy can"],
    "energidrik_zero": ["monster ultra can", "sugar free energy drink can"],
    "danskvand": ["sparkling water glass lemon", "mineral water bottle"],
    "iskaffe": ["iced coffee latte glass", "iced coffee ice cubes"],
    "caffe_latte": ["caffe latte art cup", "latte coffee mug"],
    "oel_pilsner": ["pilsner beer glass", "lager beer pint"],
    "lakrids": ["black licorice candy", "salmiakki licorice"],
    "riskiks": ["puffed rice cakes", "rice cakes stack"],
    "pistacienoedder": ["pistachio nuts bowl", "roasted pistachios"],
    "peanuts": ["roasted peanuts bowl", "salted peanuts"],
    "cashewnoedder": ["cashew nuts bowl", "roasted cashews"],
    "popcorn": ["popcorn bowl", "buttered popcorn"],
    "shawarma_tallerken": ["doner kebab plate fries", "shawarma platter salad"],
    "pitabroed": ["stuffed pita bread", "pita sandwich falafel"],
    "toast_skinke_ost": ["ham cheese toastie", "grilled ham cheese sandwich"],
}


def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.loads(r.read().decode("utf-8"))


def download_img(url, dst: Path):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=15) as r:
        data = r.read()
    im = Image.open(io.BytesIO(data)).convert("RGB")
    if min(im.size) < 120:
        return False
    im.thumbnail((512, 512), Image.LANCZOS)
    im.save(dst, "JPEG", quality=88)
    return True


def harvest_class(cid: str, terms: list[str], target: int = 8):
    cdir = OUT_DIR / cid
    cdir.mkdir(parents=True, exist_ok=True)
    existing = list(cdir.glob("*.jpg"))
    if len(existing) >= target:
        return len(existing)

    saved = len(existing)
    seen_urls = set()
    for q in terms:
        if saved >= target:
            break
        api = (
            "https://commons.wikimedia.org/w/api.php?"
            + urllib.parse.urlencode(
                {
                    "action": "query",
                    "generator": "search",
                    "gsrnamespace": "6",
                    "gsrsearch": f"{q} filetype:bitmap",
                    "gsrlimit": "12",
                    "prop": "imageinfo",
                    "iiprop": "url|mime|size",
                    "iiurlwidth": "512",
                    "format": "json",
                }
            )
        )
        try:
            res = fetch_json(api)
        except Exception:
            time.sleep(0.5)
            continue
        time.sleep(0.16)
        pages = res.get("query", {}).get("pages", {})
        for _, p in pages.items():
            if saved >= target:
                break
            info = (p.get("imageinfo") or [{}])[0]
            mime = info.get("mime", "")
            if mime not in ("image/jpeg", "image/png", "image/webp"):
                continue
            url = info.get("thumburl") or info.get("url")
            if not url or url in seen_urls:
                continue
            seen_urls.add(url)
            dst = cdir / f"{cid}_{saved:02d}.jpg"
            try:
                if download_img(url, dst):
                    saved += 1
            except Exception:
                pass
            time.sleep(0.12)
    return saved


def main():
    total = 0
    low = []
    for idx, (cid, terms) in enumerate(QUERIES.items(), 1):
        n = harvest_class(cid, terms, target=8)
        total += n
        if n < 4:
            low.append((cid, n))
        if idx % 10 == 0 or idx == len(QUERIES):
            print(f"[{idx}/{len(QUERIES)}] total harvested={total} (latest {cid}={n})", flush=True)
    print(f"DONE: {total} real photos across {len(QUERIES)} classes; <4 photos: {low}")


if __name__ == "__main__":
    main()
