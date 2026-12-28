#!/usr/bin/env python3
"""Second-pass polite harvester filling remaining <4-photo classes using:
1. Open Food Facts DK (`dk.openfoodfacts.org`) for Danish supermarket products
   (Cola Zero, Skyr, Græsk yoghurt, Knækbrød, Riskiks, Proteinpudding, Leverpostej, etc.)
2. Wikipedia API (`da.wikipedia.org` + `en.wikipedia.org` pageimages/images) for
   classic Danish & international dishes (Boller i karry, Stegt flæsk, Flæskesteg,
   Biksemad, Frikadeller, Smørrebrød, Chili con carne, Butter chicken, etc.).
"""
import io
import json
import time
import urllib.parse
import urllib.request
from pathlib import Path
from PIL import Image

OUT_DIR = Path("/tmp/food_datasets/wikimedia_v33")
OUT_DIR.mkdir(parents=True, exist_ok=True)
UA = "KaloriKompasFoodTrainer/1.1 (https://github.com/munkhaus/kalorikompas)"

# Danish supermarket products via Open Food Facts (real phone photos of Danish packages!)
OFF_QUERIES = {
    "cola_zero": ["coca cola zero", "pepsi max"],
    "danskvand": ["danskvand", "ramlosa"],
    "skyr_baer": ["skyr arla", "cheasy skyr"],
    "graesk_yoghurt": ["græsk yoghurt", "greek yogurt"],
    "ymer_drys": ["ymer arla", "ymerdrys"],
    "proteinpudding": ["protein pudding ehrmann", "barebells pudding"],
    "proteinshake": ["protein shake barebells", "protein milk shake"],
    "knaekbroed": ["wasa knækbrød", "knækbrød"],
    "riskiks": ["riskiks", "rice cakes"],
    "lakrids": ["haribo lakrids", "lakrids"],
    "cashewnoedder": ["cashewnødder", "cashew nuts"],
    "popcorn": ["popcorn"],
    "rugbroed_leverpostej": ["stryhns leverpostej", "leverpostej"],
    "rugbroed_makrel": ["makrel i tomat", "sæby makrel"],
    "rugbroed_spegepoelse": ["spegepølse"],
    "kartoffelsalat": ["kartoffelsalat"],
    "chiagroed": ["chia pudding", "chiagrød"],
    "kanelsnegl": ["kanelsnegl", "kanelbullar"],
    "pizzasnegl": ["pizzasnegl"],
    "rundstykke_ost": ["rundstykke"],
    "tebirkes": ["tebirkes"],
    "hindbaersnitte": ["hindbærsnitte"],
    "romkugle": ["romkugle"],
}

# Classic dishes & produce via Wikipedia REST / MediaWiki API
WIKI_PAGES = {
    "boller_i_karry": [("da", "Boller_i_karry"), ("en", "Meatball")],
    "stegt_flaesk": [("da", "Stegt_flæsk"), ("en", "Stegt_flæsk")],
    "flaeskesteg": [("da", "Flæskesteg"), ("en", "Flæskesteg")],
    "biksemad": [("da", "Biksemad"), ("en", "Pyttipanna")],
    "fiskefrikadeller": [("da", "Fiskefrikadelle"), ("en", "Fishcake")],
    "frikadeller": [("da", "Frikadelle"), ("en", "Frikadeller")],
    "rugbroed_sild": [("da", "Smørrebrød"), ("en", "Pickled_herring")],
    "rugbroed_rejer": [("da", "Smørrebrød"), ("en", "Smørrebrød")],
    "rugbroed_roastbeef": [("da", "Roastbeef"), ("en", "Roast_beef")],
    "kartoffelsalat": [("da", "Kartoffelsalat"), ("en", "Potato_salad")],
    "chili_con_carne": [("en", "Chili_con_carne"), ("da", "Chili_con_carne")],
    "butter_chicken": [("en", "Butter_chicken"), ("en", "Chicken_tikka_masala")],
    "tebirkes": [("da", "Tebirkes"), ("en", "Danish_pastry")],
    "hindbaersnitte": [("da", "Hindbærsnitte")],
    "romkugle": [("da", "Romkugle"), ("en", "Rum_ball")],
    "kanelsnegl": [("da", "Kanelsnegl"), ("en", "Cinnamon_roll")],
    "roedbeder": [("da", "Rødbede"), ("en", "Beetroot")],
    "squash": [("da", "Squash_(grøntsag)"), ("en", "Zucchini")],
    "asparges": [("da", "Asparges"), ("en", "Asparagus")],
    "blomme": [("da", "Blomme"), ("en", "Plum")],
    "granataeble": [("da", "Granatæble"), ("en", "Pomegranate")],
    "dadler": [("da", "Daddel"), ("en", "Date_palm")],
    "shawarma_tallerken": [("en", "Shawarma"), ("en", "Doner_kebab")],
}


def fetch_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=15) as r:
        return json.loads(r.read().decode("utf-8"))


def save_url(url, dst: Path) -> bool:
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=15) as r:
        data = r.read()
    im = Image.open(io.BytesIO(data)).convert("RGB")
    if min(im.size) < 100:
        return False
    im.thumbnail((512, 512), Image.LANCZOS)
    im.save(dst, "JPEG", quality=88)
    return True


def harvest_off(cid: str, queries: list[str], target: int = 8):
    cdir = OUT_DIR / cid
    cdir.mkdir(parents=True, exist_ok=True)
    saved = len(list(cdir.glob("*.jpg")))
    if saved >= target:
        return saved
    seen = set()
    for q in queries:
        if saved >= target:
            break
        url = (
            "https://world.openfoodfacts.org/cgi/search.pl?"
            + urllib.parse.urlencode(
                {
                    "search_terms": q,
                    "search_simple": 1,
                    "action": "process",
                    "json": 1,
                    "page_size": 12,
                    "fields": "product_name,image_front_url,image_url",
                }
            )
        )
        try:
            res = fetch_json(url)
        except Exception:
            continue
        for prod in res.get("products", []):
            if saved >= target:
                break
            img_url = prod.get("image_front_url") or prod.get("image_url")
            if not img_url or img_url in seen:
                continue
            seen.add(img_url)
            dst = cdir / f"off_{cid}_{saved:02d}.jpg"
            try:
                if save_url(img_url, dst):
                    saved += 1
            except Exception:
                pass
            time.sleep(0.10)
    return saved


def harvest_wiki(cid: str, pages: list[tuple[str, str]], target: int = 6):
    cdir = OUT_DIR / cid
    cdir.mkdir(parents=True, exist_ok=True)
    saved = len(list(cdir.glob("*.jpg")))
    if saved >= target:
        return saved
    for lang, title in pages:
        if saved >= target:
            break
        url = f"https://{lang}.wikipedia.org/api/rest_v1/page/media-list/{urllib.parse.quote(title)}"
        try:
            res = fetch_json(url)
        except Exception:
            continue
        for item in res.get("items", []):
            if saved >= target:
                break
            if item.get("type") != "image":
                continue
            title_low = (item.get("title") or "").lower()
            if any(x in title_low for x in (".svg", "flag", "map", "icon", "logo", "coat_of_arms", "diagram")):
                continue
            srcset = item.get("srcset") or []
            img_url = srcset[0].get("src") if srcset else None
            if not img_url:
                continue
            if img_url.startswith("//"):
                img_url = "https:" + img_url
            dst = cdir / f"wiki_{cid}_{saved:02d}.jpg"
            try:
                if save_url(img_url, dst):
                    saved += 1
            except Exception:
                pass
            time.sleep(0.25)
    return saved


def main():
    off_total = 0
    for cid, qs in OFF_QUERIES.items():
        n = harvest_off(cid, qs, target=8)
        off_total += n
    print(f"After OFF DK pass: {off_total} photos across {len(OFF_QUERIES)} classes", flush=True)

    wiki_total = 0
    for cid, pages in WIKI_PAGES.items():
        n = harvest_wiki(cid, pages, target=6)
        wiki_total += n
    print(f"After Wiki pass: {wiki_total} photos across {len(WIKI_PAGES)} classes", flush=True)

    # Summary of all harvested directories
    all_cnt = {d.name: len(list(d.glob("*.jpg"))) for d in sorted(OUT_DIR.iterdir()) if d.is_dir()}
    still_zero = [k for k, v in all_cnt.items() if v == 0]
    print(f"GRAND TOTAL harvested in {OUT_DIR}: {sum(all_cnt.values())} real photos across {len(all_cnt)} classes; still 0: {len(still_zero)} -> {still_zero}")


if __name__ == "__main__":
    main()
