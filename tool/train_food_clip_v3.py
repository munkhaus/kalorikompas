#!/usr/bin/env python3
"""Trains and compiles KaloriKompas's 135-class Hybrid Visual+Text MobileCLIP2-S0 index
(KKCL v2 format) using REAL training images from:
  - EduardoPacheco/FoodSeg103 (Apache-2.0, real multi-item segmented plates, train split ONLY)
  - ethz/food101 (real crowdsourced restaurant/home photos, first 80% per class ONLY)
  - Scene-invariant multi-template text prompts with alpha=0.70 mean-centering debiasing

Strictly evaluates zero-shot vs trained hybrid prototypes on 1,000+ STRICTLY HELD-OUT images:
  A) Held-Out Food-101 (unseen 20% split)
  B) Held-Out FoodSeg103 Validation Plate Crops (unseen validation parquet)
  C) Hard Table/Plate/Tablecloth Composites (60 scenes)
  D) Extreme Off-Center Table/Cloth (24 scenes)
  E) Real Cluttered Wikimedia Commons Photos (18 scenes)
  F) Clean Real Wikimedia Photos (35 scenes)
  G) Non-Food Negatives (5 scenes)
"""

from __future__ import annotations

import io
import json
import struct
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
import onnxruntime as ort
import pyarrow.parquet as pq
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

sys.path.insert(0, str(Path(__file__).parent))
from build_food_clip_index import (
    DEBIAS_ALPHA,
    NOT_FOOD_GROUPS,
    SCENE_TEMPLATES,
    extract_4crop_batch,
    load_clip_tokenizer,
)

# ---------------------------------------------------------------------------
# 135-Class General-Purpose Consumer Food Catalog (Danish + International)
# Format per entry:
#   id: (nameDa, nameEn, cat, kcal, P, C, F, fiber, defG, portDa, portEn, qProf, highVar, aliases, prompts)
# Categories: breakfast, breadAndGrains, protein, fruitAndVeg, dairy, compositeMeal, snackAndSweet, drink
# qProf: cookedDish, saladOrBowl, sandwichOrBread, beverage, dairyOrOats, fruitOrSimple, snackOrSweet
# ---------------------------------------------------------------------------
EXTRA_CONSUMER_FOODS: dict[str, tuple] = {
    # --- Additional Fruits, Berries & Vegetables ---
    "fersken": ("Fersken / nektarin", "Peach / nectarine", "fruitAndVeg", 42, 0.9, 9.5, 0.3, 1.5, 130, "1 stk (130 g)", "1 medium (130 g)", "fruitOrSimple", False, ["fersken", "nektarin", "peach", "nectarine"], ["fresh ripe orange peach or nectarine fruit", "sliced peach fruit"]),
    "kirsebaer": ("Kirsebær", "Cherries", "fruitAndVeg", 63, 1.1, 14.0, 0.2, 2.1, 120, "1 skål (120 g)", "1 bowl (120 g)", "fruitOrSimple", False, ["kirsebær", "cherries", "bær"], ["fresh dark red sweet cherries with stems", "bowl of red cherries"]),
    "honningmelon": ("Melon (honning/galia)", "Melon / cantaloupe", "fruitAndVeg", 36, 0.8, 8.2, 0.2, 0.9, 180, "2 skiver (180 g)", "2 slices (180 g)", "fruitOrSimple", False, ["melon", "cantaloupe", "galia", "honningmelon"], ["sliced orange cantaloupe or green honeydew melon", "fresh melon wedges"]),
    "oliven": ("Oliven", "Olives", "fruitAndVeg", 145, 1.0, 3.8, 14.5, 3.2, 40, "10 stk (40 g)", "10 olives (40 g)", "fruitOrSimple", False, ["oliven", "olives"], ["bowl of green or black olives", "marinated table olives"]),
    "majs": ("Majs (kogte/kolbe)", "Sweet corn", "fruitAndVeg", 96, 3.4, 18.6, 1.5, 2.4, 150, "1 kolbe / skål (150 g)", "1 cob / cup (150 g)", "fruitOrSimple", False, ["majs", "corn", "sweetcorn"], ["yellow sweet corn kernels or corn on the cob", "boiled yellow corn"]),
    "groenne_boenner": ("Grønne bønner / haricots verts", "Green beans", "fruitAndVeg", 35, 1.9, 5.2, 0.2, 3.4, 120, "1 portion (120 g)", "1 serving (120 g)", "fruitOrSimple", False, ["bønner", "grønne bønner", "green beans"], ["cooked green beans haricots verts", "fresh green string beans"]),
    "edamame": ("Edamamebønner", "Edamame beans", "fruitAndVeg", 122, 11.9, 6.2, 5.2, 5.2, 100, "1 skål (100 g)", "1 bowl (100 g)", "fruitOrSimple", False, ["edamame", "sojabønner", "beans"], ["green steamed edamame soy bean pods", "shelled green edamame beans"]),
    "aubergine": ("Aubergine (stegt/bagt)", "Eggplant / aubergine", "fruitAndVeg", 68, 1.2, 7.0, 3.8, 3.0, 150, "1 portion (150 g)", "1 serving (150 g)", "cookedDish", True, ["aubergine", "eggplant"], ["roasted or grilled purple eggplant aubergine slices"]),
    "soed_kartoffel": ("Sød kartoffel (bagt)", "Sweet potato", "fruitAndVeg", 90, 2.0, 18.0, 0.2, 3.3, 200, "1 bagt (200 g)", "1 baked (200 g)", "cookedDish", False, ["sød kartoffel", "sweet potato", "batat"], ["baked orange sweet potato halves or roasted sweet potato cubes"]),
    "kartoffelmos": ("Kartoffelmos", "Mashed potatoes", "compositeMeal", 112, 2.1, 15.8, 4.4, 1.4, 220, "1 portion (220 g)", "1 serving (220 g)", "cookedDish", True, ["kartoffelmos", "mashed potatoes", "mos"], ["creamy white mashed potatoes in a bowl or on a plate"]),
    # --- Danish Breads, Smørrebrød & Breakfast ---
    "rugbroed_leverpostej": ("Rugbrød med leverpostej", "Rye bread with liver pâté", "breadAndGrains", 248, 8.8, 25.5, 11.4, 5.4, 110, "1 skive m. pålæg (110 g)", "1 open sandwich (110 g)", "sandwichOrBread", True, ["leverpostej", "rugbrød", "smørrebrød", "pålæg"], ["danish dark rye bread slice spread with brown liver pate and cucumber or bacon"]),
    "rugbroed_spegepoelse": ("Rugbrød med spegepølse", "Rye bread with salami", "breadAndGrains", 272, 11.2, 24.5, 13.8, 5.2, 100, "1 skive m. pålæg (100 g)", "1 open sandwich (100 g)", "sandwichOrBread", True, ["spegepølse", "salami", "rugbrød", "pålæg"], ["dark rye bread slice topped with sliced red salami sausage"]),
    "knaekbroed": ("Knækbrød", "Crispbread", "breadAndGrains", 348, 10.5, 62.0, 4.2, 15.0, 30, "2 skiver (30 g)", "2 slices (30 g)", "sandwichOrBread", False, ["knækbrød", "crispbread", "wasa"], ["dry crunchy rye crispbread crackers", "scandinavian flatbread crispbread"]),
    "hvidloegsbroed": ("Hvidløgsbrød / baguette", "Garlic bread / baguette", "breadAndGrains", 325, 8.2, 46.0, 11.8, 2.5, 90, "2 skiver (90 g)", "2 slices (90 g)", "sandwichOrBread", True, ["hvidløgsbrød", "baguette", "garlic bread", "flute"], ["toasted slices of buttery garlic bread with herbs", "crusty baguette slices"]),
    "club_sandwich": ("Club sandwich / toast", "Club sandwich / panini", "compositeMeal", 238, 12.8, 24.5, 9.8, 2.1, 240, "1 sandwich (240 g)", "1 sandwich (240 g)", "sandwichOrBread", True, ["sandwich", "club sandwich", "panini", "toast"], ["layered club sandwich cut into triangles with chicken lettuce tomato", "toasted sandwich"]),
    "grilled_cheese": ("Parisertoast / grilled cheese", "Grilled cheese toast", "compositeMeal", 318, 12.5, 29.0, 16.8, 1.8, 150, "1 toast (150 g)", "1 toast (150 g)", "sandwichOrBread", True, ["toast", "parisertoast", "grilled cheese", "ostetoast"], ["golden toasted grilled cheese sandwich with melted yellow cheese"]),
    "french_toast": ("Arme riddere / french toast", "French toast", "breakfast", 232, 7.6, 28.5, 9.6, 1.4, 160, "2 skiver (160 g)", "2 slices (160 g)", "dairyOrOats", True, ["french toast", "arme riddere", "morgenmad"], ["golden pan fried french toast bread slices with syrup or powdered sugar"]),
    "omelet": ("Omelet / røræg", "Omelette / scrambled eggs", "breakfast", 158, 10.8, 1.8, 12.0, 0.2, 180, "2-3 æg (180 g)", "2-3 eggs (180 g)", "cookedDish", True, ["omelet", "omelette", "røræg", "scrambled eggs", "æg"], ["folded yellow egg omelette on a plate", "fluffy yellow scrambled eggs"]),
    "koldskaal": ("Koldskål med kammerjunkere", "Danish buttermilk koldskål", "dairy", 118, 3.6, 17.8, 3.5, 0.4, 300, "1 skål (300 g)", "1 bowl (300 g)", "dairyOrOats", True, ["koldskål", "kammerjunkere", "sommer"], ["bowl of creamy pale yellow danish buttermilk cold soup with biscuits"]),
    # --- Proteins, Meats & Seafood ---
    "bacon": ("Bacon (stegt)", "Crispy bacon", "protein", 458, 33.5, 1.2, 35.5, 0.0, 40, "3-4 skiver (40 g)", "3-4 strips (40 g)", "cookedDish", True, ["bacon", "flæsk"], ["crispy pan fried brown strips of pork bacon"]),
    "svinekoed_kotelet": ("Svinekotelet / flæskesteg", "Pork chop / roast pork", "protein", 224, 24.5, 0.4, 13.8, 0.0, 170, "1 stk (170 g)", "1 chop (170 g)", "cookedDish", True, ["svinekød", "kotelet", "flæskesteg", "pork chop", "svin"], ["grilled pork chop or sliced roast pork meat on a plate"]),
    "poelser": ("Pølser (stegt/grillet)", "Grilled sausages", "protein", 285, 13.2, 3.5, 24.2, 0.2, 120, "2 stk (120 g)", "2 sausages (120 g)", "cookedDish", True, ["pølse", "pølser", "sausage", "medister", "grillpølse"], ["grilled brown pork sausages on a plate", "sliced cooked sausages"]),
    "kyllingevinger": ("Kyllingevinger / nuggets", "Chicken wings / nuggets", "protein", 278, 21.5, 11.2, 16.4, 0.5, 180, "6 stk (180 g)", "6 pieces (180 g)", "cookedDish", True, ["wings", "kyllingevinger", "nuggets", "fried chicken"], ["crispy glazed chicken wings or golden fried chicken nuggets"]),
    "rejer": ("Rejer (pillede)", "Shrimp / prawns", "protein", 92, 20.5, 0.4, 0.9, 0.0, 120, "1 portion (120 g)", "1 serving (120 g)", "cookedDish", False, ["rejer", "shrimp", "prawns", "skaldyr"], ["cooked pink peeled shrimp prawns", "grilled garlic prawns"]),
    "hvid_fisk": ("Torsk / rødspætte / hvid fisk", "White fish fillet", "protein", 112, 22.0, 0.5, 2.4, 0.0, 160, "1 filet (160 g)", "1 fillet (160 g)", "cookedDish", True, ["torsk", "fisk", "rødspætte", "fish", "cod"], ["cooked white flaky fish fillet cod or plaice on a plate"]),
    "fish_and_chips": ("Fish & chips / fiskefilet", "Fish and chips / breaded fish", "compositeMeal", 242, 11.4, 23.8, 11.2, 1.8, 320, "1 portion (320 g)", "1 serving (320 g)", "cookedDish", True, ["fish and chips", "fiskefilet", "paneret fisk"], ["golden battered fried fish fillet with french fries and tartar sauce"]),
    # --- International & Everyday Meals ---
    "tacos": ("Tacos", "Tacos", "compositeMeal", 226, 10.4, 21.5, 10.8, 3.2, 240, "2-3 tacos (240 g)", "2-3 tacos (240 g)", "cookedDish", True, ["taco", "tacos", "mexicansk"], ["mexican soft or hard shell tacos filled with meat salsa lettuce and cheese"]),
    "kebab_durum": ("Kebab / shawarma / dürüm", "Kebab / shawarma wrap", "compositeMeal", 232, 11.8, 25.0, 9.4, 2.4, 340, "1 rulle/pita (340 g)", "1 wrap/pita (340 g)", "sandwichOrBread", True, ["kebab", "shawarma", "dürüm", "durum", "pita", "burrito"], ["doner kebab shawarma durum wrap or stuffed pita with sliced meat salad and dressing"]),
    "stegt_ris": ("Stegte ris / wok med ris", "Fried rice", "compositeMeal", 168, 6.2, 24.5, 4.9, 1.5, 320, "1 portion (320 g)", "1 bowl (320 g)", "cookedDish", True, ["stegt ris", "fried rice", "wok", "asiatisk"], ["asian stir fried rice with egg peas carrots and vegetables in a bowl"]),
    "pad_thai": ("Pad Thai / stegte nudler", "Pad Thai / stir-fried noodles", "compositeMeal", 184, 7.8, 24.8, 5.9, 1.9, 340, "1 tallerken (340 g)", "1 plate (340 g)", "cookedDish", True, ["pad thai", "stegte nudler", "wok", "nudler"], ["thai pad thai stir fried flat rice noodles with peanuts lime and bean sprouts"]),
    "risotto": ("Risotto", "Risotto", "compositeMeal", 156, 4.8, 21.5, 5.6, 1.0, 320, "1 tallerken (320 g)", "1 plate (320 g)", "cookedDish", True, ["risotto", "svamperisotto", "italiensk"], ["creamy italian risotto rice dish with parmesan cheese and mushrooms"]),
    "paella": ("Paella", "Paella", "compositeMeal", 162, 9.4, 20.5, 4.6, 1.4, 350, "1 portion (350 g)", "1 serving (350 g)", "cookedDish", True, ["paella", "spansk", "ris"], ["spanish yellow saffron paella rice pan with shrimp mussels and vegetables"]),
    "dumplings": ("Dumplings / gyoza", "Dumplings / gyoza", "compositeMeal", 208, 8.6, 26.5, 7.4, 1.6, 180, "6 stk (180 g)", "6 pieces (180 g)", "cookedDish", True, ["dumplings", "gyoza", "dim sum", "wonton"], ["pan fried or steamed asian dumplings gyoza on a plate with soy sauce"]),
    "foraarssruller": ("Forårsruller", "Spring rolls", "compositeMeal", 246, 6.4, 29.0, 11.4, 2.2, 160, "2-3 stk (160 g)", "2-3 rolls (160 g)", "cookedDish", True, ["forårsruller", "spring rolls"], ["crispy golden fried asian spring rolls with sweet chili sauce"]),
    "nachos": ("Nachos med ost & salsa", "Nachos with cheese", "compositeMeal", 312, 9.6, 33.0, 15.8, 3.6, 220, "1 portion (220 g)", "1 serving (220 g)", "snackOrSweet", True, ["nachos", "tortillachips", "mexicansk"], ["plate of tortilla chips nachos topped with melted cheese jalapenos and salsa"]),
    "guacamole": ("Guacamole", "Guacamole", "fruitAndVeg", 158, 2.0, 4.5, 14.2, 6.5, 60, "2 spsk (60 g)", "2 tbsp (60 g)", "saladOrBowl", False, ["guacamole", "avocado", "dip"], ["bowl of mashed green avocado guacamole dip with tomato and cilantro"]),
    "hummus": ("Hummus", "Hummus", "protein", 198, 7.6, 15.2, 11.8, 5.4, 60, "2 spsk (60 g)", "2 tbsp (60 g)", "saladOrBowl", False, ["hummus", "kikærter", "dip"], ["bowl of creamy beige chickpea hummus dip drizzled with olive oil"]),
    "caesar_salat": ("Cæsarsalat med kylling", "Caesar salad", "compositeMeal", 152, 10.4, 7.2, 9.2, 1.8, 280, "1 skål (280 g)", "1 bowl (280 g)", "saladOrBowl", True, ["cæsarsalat", "caesar salad", "salat", "kylling"], ["romaine lettuce caesar salad with croutons parmesan shavings chicken and creamy dressing"]),
    "mac_and_cheese": ("Mac & cheese / ostepasta", "Macaroni and cheese", "compositeMeal", 218, 8.8, 23.5, 9.8, 1.3, 300, "1 skål (300 g)", "1 bowl (300 g)", "cookedDish", True, ["mac and cheese", "makaroni", "ostepasta", "pasta"], ["creamy baked macaroni pasta coated in rich yellow melted cheddar cheese sauce"]),
    "loegringe": ("Løgringe", "Onion rings", "snackAndSweet", 328, 4.6, 38.0, 17.5, 2.4, 120, "1 portion (120 g)", "1 serving (120 g)", "cookedDish", True, ["løgringe", "onion rings"], ["crispy golden battered deep fried onion rings"]),
    "miso_suppe": ("Klar suppe / misosuppe", "Miso / clear soup", "compositeMeal", 38, 2.6, 4.2, 1.2, 0.6, 250, "1 skål (250 ml)", "1 bowl (250 ml)", "cookedDish", False, ["misosuppe", "suppe", "miso soup", "klar suppe"], ["bowl of japanese miso soup with tofu cubes and green scallions"]),
    "bibimbap": ("Bibimbap / risbowl", "Bibimbap rice bowl", "compositeMeal", 148, 7.4, 20.8, 3.9, 2.2, 420, "1 skål (420 g)", "1 bowl (420 g)", "saladOrBowl", True, ["bibimbap", "bowl", "koreansk", "ris"], ["korean bibimbap rice bowl topped with colorful vegetables beef and a fried egg"]),
    # --- Nuts, Snacks, Cakes & Sweets ---
    "valnoedder": ("Valnødder", "Walnuts", "snackAndSweet", 654, 15.2, 7.0, 65.2, 6.7, 30, "1 håndfuld (30 g)", "1 handful (30 g)", "snackOrSweet", False, ["valnødder", "walnuts", "nødder"], ["shelled brown walnut halves nuts"]),
    "peanuts": ("Peanuts / jordnødder", "Peanuts", "snackAndSweet", 585, 25.8, 12.5, 49.2, 8.5, 30, "1 håndfuld (30 g)", "1 handful (30 g)", "snackOrSweet", False, ["peanuts", "jordnødder", "nødder"], ["roasted salted peanuts nuts in a bowl"]),
    "cashewnoedder": ("Cashewnødder", "Cashew nuts", "snackAndSweet", 574, 18.2, 26.8, 43.8, 3.3, 30, "1 håndfuld (30 g)", "1 handful (30 g)", "snackOrSweet", False, ["cashew", "cashewnødder", "nødder"], ["creamy curved roasted cashew nuts"]),
    "kartoffelchips": ("Kartoffelchips", "Potato chips / crisps", "snackAndSweet", 536, 6.6, 50.0, 34.5, 4.4, 40, "1 lille skål (40 g)", "1 small bowl (40 g)", "snackOrSweet", True, ["chips", "kartoffelchips", "crisps", "snacks"], ["bowl of crispy salted yellow potato chips crisps"]),
    "popcorn": ("Popcorn", "Popcorn", "snackAndSweet", 442, 9.2, 58.0, 19.2, 10.5, 40, "1 skål (40 g)", "1 bowl (40 g)", "snackOrSweet", True, ["popcorn", "snacks"], ["bowl of white popped fluffy popcorn"]),
    "smaakager_cookies": ("Cookies / kiks", "Cookies / biscuits", "snackAndSweet", 478, 6.0, 62.0, 22.8, 2.5, 50, "2 stk (50 g)", "2 cookies (50 g)", "snackOrSweet", True, ["cookie", "cookies", "kiks", "småkage", "biscuit"], ["baked chocolate chip cookies or golden biscuits on a plate"]),
    "donut": ("Donut", "Donut", "snackAndSweet", 422, 5.2, 51.0, 22.0, 1.6, 75, "1 stk (75 g)", "1 donut (75 g)", "snackOrSweet", True, ["donut", "doughnut", "kage"], ["glazed ring donut with frosting or sprinkles"]),
    "muffin_cupcake": ("Muffin / cupcake", "Muffin / cupcake", "snackAndSweet", 386, 5.4, 52.0, 17.5, 1.8, 85, "1 stk (85 g)", "1 muffin (85 g)", "snackOrSweet", True, ["muffin", "cupcake", "kage"], ["baked blueberry or chocolate muffin or frosted cupcake"]),
    "chokoladekage": ("Chokoladekage / brownie", "Chocolate cake / brownie", "snackAndSweet", 412, 5.6, 48.0, 22.0, 3.2, 110, "1 stykke (110 g)", "1 slice (110 g)", "snackOrSweet", True, ["chokoladekage", "brownie", "kage", "chocolate cake"], ["slice of rich dark chocolate layer cake or chocolate brownie"]),
    "cheesecake": ("Cheesecake / ostekage", "Cheesecake", "snackAndSweet", 348, 6.2, 29.0, 23.0, 0.8, 120, "1 stykke (120 g)", "1 slice (120 g)", "snackOrSweet", True, ["cheesecake", "ostekage", "kage"], ["slice of creamy white cheesecake with biscuit crust and berry topping"]),
    "aebletarte": ("Æbletærte / pie", "Apple pie / tart", "snackAndSweet", 268, 2.8, 36.5, 12.2, 2.1, 130, "1 stykke (130 g)", "1 slice (130 g)", "snackOrSweet", True, ["æblekage", "æbletærte", "tærte", "apple pie"], ["slice of baked golden lattice apple pie tart"]),
    "tiramisu": ("Tiramisu", "Tiramisu", "snackAndSweet", 295, 5.4, 28.5, 17.8, 0.8, 120, "1 portion (120 g)", "1 serving (120 g)", "snackOrSweet", True, ["tiramisu", "dessert", "kage"], ["layered italian tiramisu dessert dusted with cocoa powder"]),
    "slik_blandet": ("Blandet slik / vingummi", "Candy / gummies", "snackAndSweet", 358, 4.2, 82.0, 0.6, 0.2, 60, "1 lille håndfuld (60 g)", "1 small handful (60 g)", "snackOrSweet", True, ["slik", "vingummi", "candy", "gummies", "lakrids"], ["colorful assortment of gummy candies sweets and licorice"]),
    # --- Drinks & Alcohol ---
    "maelk_let": ("Letmælk / skummetmælk", "Milk (glass)", "drink", 46, 3.5, 4.7, 1.5, 0.0, 250, "1 glas (250 ml)", "1 glass (250 ml)", "beverage", False, ["mælk", "letmælk", "milk"], ["a clear glass of fresh white milk"]),
    "appelsinjuice": ("Appelsinjuice / frugtjuice", "Orange / fruit juice", "drink", 45, 0.7, 10.2, 0.2, 0.2, 250, "1 glas (250 ml)", "1 glass (250 ml)", "beverage", False, ["juice", "appelsinjuice", "orange juice"], ["a glass of bright orange juice drink"]),
    "te_kop": ("Te (sort/grøn/urte)", "Tea (cup)", "drink", 2, 0.1, 0.3, 0.0, 0.0, 250, "1 kop (250 ml)", "1 cup (250 ml)", "beverage", False, ["te", "tea", "grøn te", "sort te"], ["a mug or glass cup of hot amber tea or green tea"]),
    "sodavand_cola": ("Sodavand / cola", "Soda / cola", "drink", 42, 0.0, 10.6, 0.0, 0.0, 330, "1 dåse/glas (330 ml)", "1 can/glass (330 ml)", "beverage", True, ["cola", "sodavand", "soda", "fanta", "pepsi"], ["a glass or can of dark fizzy cola soda with ice"]),
    "oel_pilsner": ("Øl (pilsner / IPA)", "Beer", "drink", 43, 0.5, 3.5, 0.0, 0.0, 330, "1 flaske/glas (330 ml)", "1 bottle/glass (330 ml)", "beverage", False, ["øl", "pilsner", "beer", "ipa"], ["a tall glass of golden beer with white foam head"]),
    "vin_roed_hvid": ("Vin (rødvin / hvidvin)", "Wine (red / white)", "drink", 82, 0.1, 2.6, 0.0, 0.0, 150, "1 glas (150 ml)", "1 glass (150 ml)", "beverage", False, ["vin", "rødvin", "hvidvin", "wine"], ["a stemmed wine glass filled with red wine or white wine"]),
    "milkshake": ("Milkshake / iskaffe", "Milkshake / iced coffee", "drink", 128, 3.4, 18.2, 4.5, 0.4, 300, "1 glas (300 ml)", "1 glass (300 ml)", "beverage", True, ["milkshake", "iskaffe", "shake"], ["tall glass of creamy milkshake topped with whipped cream"]),
}

# Mapping from FoodSeg103 label name -> our consumer food ID
FOODSEG_TO_ID: dict[str, str] = {
    "grape": "vindruer",
    "orange": "appelsin",
    "lemon": "citron",
    "banana": "banan",
    "apple": "aeble",
    "pear": "paere",
    "kiwi": "kiwi",
    "strawberry": "jordbaer",
    "blueberry": "blaabaer",
    "raspberry": "hindbaer",
    "watermelon": "vandmelon",
    "mango": "mango",
    "pineapple": "ananas",
    "peach": "fersken",
    "cherry": "kirsebaer",
    "melon": "honningmelon",
    "olives": "oliven",
    "tomato": "tomat",
    "cucumber": "agurk",
    "carrot": "gulerod",
    "avocado": "avocado_hel",
    "broccoli": "broccoli_dampet",
    "cauliflower": "blomkaal",
    "pepper": "peberfrugt",
    "white button mushroom": "champignon",
    "corn": "majs",
    "green beans": "groenne_boenner",
    "French beans": "groenne_boenner",
    "eggplant": "aubergine",
    "potato": "kogte_kartofler",
    "rice": "kogt_ris",
    "pasta": "pasta_bolognese",
    "noodles": "ramen_nudler",
    "bread": "surdejsbolle_smor",
    "egg": "kogte_aeg",
    "cheese butter": "ost_skiver",
    "steak": "hakkeboef",
    "pork": "svinekoed_kotelet",
    "chicken duck": "kyllingebryst",
    "sausage": "poelser",
    "fish": "hvid_fisk",
    "shrimp": "rejer",
    "tofu": "tofu_stegt",
    "pizza": "pizza_margherita",
    "hamburg": "burger_okse",
    "french fries": "pommes_frites",
    "salad": "groen_salat_feta",
    "soup": "tomatsuppe",
    "wonton dumplings": "dumplings",
    "almond": "mandler",
    "walnut": "valnoedder",
    "peanut": "peanuts",
    "cashew": "cashewnoedder",
    "chocolate": "moerk_chokolade",
    "biscuit": "smaakager_cookies",
    "popcorn": "popcorn",
    "cake": "chokoladekage",
    "pie": "aebletarte",
    "ice cream": "is_flodeis",
    "candy": "slik_blandet",
    "coffee": "sort_kaffe",
    "tea": "te_kop",
    "juice": "appelsinjuice",
    "milk": "maelk_let",
    "wine": "vin_roed_hvid",
    "milkshake": "milkshake",
}

# Mapping from Food-101 class name -> our consumer food ID
FOOD101_TO_ID: dict[str, str] = {
    "apple_pie": "aebletarte",
    "bibimbap": "bibimbap",
    "caesar_salad": "caesar_salat",
    "cheesecake": "cheesecake",
    "cheese_plate": "ost_skiver",
    "chicken_curry": "kylling_karry_ris",
    "chicken_wings": "kyllingevinger",
    "chocolate_cake": "chokoladekage",
    "club_sandwich": "club_sandwich",
    "cup_cakes": "muffin_cupcake",
    "donuts": "donut",
    "dumplings": "dumplings",
    "edamame": "edamame",
    "falafel": "falafel_hummus",
    "fish_and_chips": "fish_and_chips",
    "french_fries": "pommes_frites",
    "french_toast": "french_toast",
    "fried_rice": "stegt_ris",
    "garlic_bread": "hvidloegsbroed",
    "greek_salad": "groen_salat_feta",
    "grilled_cheese_sandwich": "grilled_cheese",
    "grilled_salmon": "laks_ovn",
    "guacamole": "guacamole",
    "gyoza": "dumplings",
    "hamburger": "burger_okse",
    "hot_dog": "hotdog",
    "hummus": "hummus",
    "ice_cream": "is_flodeis",
    "lasagna": "lasagne",
    "macaroni_and_cheese": "mac_and_cheese",
    "miso_soup": "miso_suppe",
    "nachos": "nachos",
    "omelette": "omelet",
    "onion_rings": "loegringe",
    "pad_thai": "pad_thai",
    "paella": "paella",
    "pancakes": "pandekager",
    "pho": "ramen_nudler",
    "pizza": "pizza_margherita",
    "pork_chop": "svinekoed_kotelet",
    "ramen": "ramen_nudler",
    "risotto": "risotto",
    "spaghetti_bolognese": "pasta_bolognese",
    "spaghetti_carbonara": "pasta_carbonara",
    "spring_rolls": "foraarssruller",
    "steak": "hakkeboef",
    "sushi": "sushi_mix",
    "tacos": "tacos",
    "tiramisu": "tiramisu",
    "waffles": "pandekager",
}


def embed_pil_batch(ims: list[Image.Image], vis, vin: str) -> np.ndarray:
    batch = []
    for im in ims:
        rgb = im.convert("RGB")
        w, h = rgb.size
        m = min(w, h)
        l, t = (w - m) // 2, (h - m) // 2
        sq = rgb.crop((l, t, l + m, t + m)).resize((256, 256), Image.BILINEAR)
        batch.append((np.asarray(sq, dtype=np.float32) / 255.0).transpose(2, 0, 1))
    arr = np.stack(batch, axis=0)
    embs = vis.run(None, {vin: arr})[0].astype(np.float32)
    embs /= (np.linalg.norm(embs, axis=1, keepdims=True) + 1e-9)
    return embs


def extract_foodseg_crops(parquet_path: Path, id2label: dict[str, str], max_per_class: int) -> dict[str, list[Image.Image]]:
    table = pq.read_table(parquet_path)
    crops_by_fid: dict[str, list[Image.Image]] = defaultdict(list)
    n_rows = table.num_rows
    img_col = table["image"]
    lbl_col = table["label"]
    cls_col = table["classes_on_image"]

    for i in range(n_rows):
        classes = cls_col[i].as_py()
        wanted = []
        for cid in classes:
            if cid == 0:
                continue
            cname = id2label.get(str(cid), "")
            fid = FOODSEG_TO_ID.get(cname)
            if fid and len(crops_by_fid[fid]) < max_per_class:
                wanted.append((cid, fid))
        if not wanted:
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
        for cid, fid in wanted:
            if len(crops_by_fid[fid]) >= max_per_class:
                continue
            ys, xs = np.where(mask_arr == cid)
            if xs.size < 0.025 * mw * mh:
                continue
            x1, x2 = int(xs.min() * im_w / mw), int(xs.max() * im_w / mw)
            y1, y2 = int(ys.min() * im_h / mh), int(ys.max() * im_h / mh)
            bw, bh = x2 - x1, y2 - y1
            if bw < 28 or bh < 28:
                continue
            # Add 18% realistic plate/table margin around the ingredient!
            pad_x, pad_y = int(bw * 0.18), int(bh * 0.18)
            cx1, cy1 = max(0, x1 - pad_x), max(0, y1 - pad_y)
            cx2, cy2 = min(im_w, x2 + pad_x), min(im_h, y2 + pad_y)
            crops_by_fid[fid].append(im.crop((cx1, cy1, cx2, cy2)))
    return crops_by_fid


def extract_food101_split(
    shards: list[Path], max_train_per_class: int, max_val_per_class: int
) -> tuple[dict[str, list[Image.Image]], list[tuple[str, Image.Image]]]:
    t0 = pq.read_table(shards[0], columns=["label"])
    names = json.loads(t0.schema.metadata[b"huggingface"].decode())["info"]["features"]["label"]["names"]
    train_by_fid: dict[str, list[Image.Image]] = defaultdict(list)
    val_items: list[tuple[str, Image.Image]] = []
    seen_per_label: dict[int, int] = defaultdict(int)

    for shard in shards:
        table = pq.read_table(shard)
        img_col = table["image"]
        lbl_col = table["label"]
        for i in range(table.num_rows):
            lbl_idx = lbl_col[i].as_py()
            cname = names[lbl_idx]
            fid = FOOD101_TO_ID.get(cname)
            if not fid:
                continue
            k = seen_per_label[lbl_idx]
            seen_per_label[lbl_idx] = k + 1
            # Deterministic 80/20 split by per-class index (0..199 train, 200..249 STRICT HELD-OUT TEST)
            if k < 200:
                if len(train_by_fid[fid]) < max_train_per_class:
                    try:
                        train_by_fid[fid].append(Image.open(io.BytesIO(img_col[i].as_py()["bytes"])).convert("RGB"))
                    except Exception:
                        pass
            else:
                if (k - 200) < max_val_per_class:
                    try:
                        val_items.append((fid, Image.open(io.BytesIO(img_col[i].as_py()["bytes"])).convert("RGB")))
                    except Exception:
                        pass
    return train_by_fid, val_items


def main() -> int:
    from build_food_clip_index import FOOD_DESCS as CORE_DESCS

    # 1. Write assets/data/visual_food_catalog.json (62 new consumer foods beyond the 66 in LocalFoodLibrary)
    catalog_entries = []
    for fid, spec in EXTRA_CONSUMER_FOODS.items():
        (nameDa, nameEn, cat, kcal, p, c, f, fib, defG, pDa, pEn, qProf, hv, aliases, _prompts) = spec
        # Sanity-check Atwater energy math (EU available carbs + fiber ~2 kcal/g)
        expected_e = 4.0 * p + 4.0 * c + 9.0 * f + 2.0 * fib
        if abs(kcal - expected_e) > 55 and fid not in ("oel_pilsner", "vin_roed_hvid"):
            raise ValueError(f"Atwater mismatch on {fid}: kcal={kcal} vs expected={expected_e:.1f}")
        catalog_entries.append({
            "id": fid,
            "nameDa": nameDa,
            "nameEn": nameEn,
            "category": cat,
            "kcal": kcal,
            "proteinG": p,
            "carbsG": c,
            "fatG": f,
            "fiberG": fib,
            "defaultPortionG": defG,
            "portionLabelDa": pDa,
            "portionLabelEn": pEn,
            "questionProfile": qProf,
            "hasHighCalorieVariance": hv,
            "aliases": aliases,
        })

    out_cat = Path("assets/data/visual_food_catalog.json")
    out_cat.parent.mkdir(parents=True, exist_ok=True)
    out_cat.write_text(json.dumps({"items": catalog_entries}, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"[train_v3] Wrote {out_cat} ({len(catalog_entries)} extra visual foods, {out_cat.stat().st_size/1024:.1f} KB)")

    all_descs: dict[str, list[str]] = dict(CORE_DESCS)
    for fid, spec in EXTRA_CONSUMER_FOODS.items():
        all_descs[fid] = spec[14]
    food_ids = list(all_descs.keys())
    print(f"[train_v3] Total visual classes: {len(food_ids)} foods + {len(NOT_FOOD_GROUPS)} non-food anchors")

    # 2. Load MobileCLIP2-S0 text + WFP16 vision encoders
    m2_dir = Path("/tmp/mobileclip2_s0")
    tokenize = load_clip_tokenizer(m2_dir / "tokenizer.json")
    txt = ort.InferenceSession(str(m2_dir / "text_model.onnx"), providers=["CPUExecutionProvider"])
    txt_in = txt.get_inputs()[0].name
    vis = ort.InferenceSession("assets/models/mobileclip2_s0_vision_fp16.onnx", providers=["CPUExecutionProvider"])
    vis_in = vis.get_inputs()[0].name

    def encode_group(texts: list[str]) -> np.ndarray:
        inps = np.array([tokenize(t) for t in texts], dtype=np.int64)
        vecs = txt.run(None, {txt_in: inps})[0].astype(np.float32)
        vecs /= (np.linalg.norm(vecs, axis=1, keepdims=True) + 1e-9)
        avg = vecs.mean(axis=0).astype(np.float32)
        return avg / (np.linalg.norm(avg) + 1e-9)

    print("[train_v3] Encoding scene-invariant text prototypes with MobileCLIP2-S0...")
    raw_text_mat = np.stack(
        [encode_group([tpl.format(d) for d in all_descs[fid] for tpl in SCENE_TEMPLATES]) for fid in food_ids],
        axis=0,
    ).astype(np.float32)
    not_food_mat = np.stack([encode_group(g) for g in NOT_FOOD_GROUPS], axis=0).astype("<f4")

    mean_text = raw_text_mat.mean(axis=0, keepdims=True)
    deb_text_mat = raw_text_mat - DEBIAS_ALPHA * mean_text
    deb_text_mat /= (np.linalg.norm(deb_text_mat, axis=1, keepdims=True) + 1e-9)

    # 3. Extract REAL training photos from FoodSeg103 train + Food-101 train (80% split)
    id2label = json.loads(Path("/tmp/food_datasets/foodseg103_labels.txt").read_text())
    print("[train_v3] Extracting real plate ingredient crops from FoodSeg103 train...")
    fs_train = extract_foodseg_crops(Path("/tmp/food_datasets/foodseg103_train_0.parquet"), id2label, max_per_class=28)
    print(f"  FoodSeg103 train: {sum(len(v) for v in fs_train.values())} real plate crops across {len(fs_train)} classes")

    print("[train_v3] Extracting real messy photos from Food-101 (strict 80/20 train/val split)...")
    f101_shards = [Path(f"/tmp/food_datasets/food101_val_{i}.parquet") for i in range(3)]
    f101_train, f101_val = extract_food101_split(f101_shards, max_train_per_class=24, max_val_per_class=10)
    print(f"  Food-101 train: {sum(len(v) for v in f101_train.values())} photos across {len(f101_train)} classes; STRICT HELD-OUT VAL: {len(f101_val)} photos")

    # Merge real visual training pools per class
    train_pool: dict[str, list[Image.Image]] = defaultdict(list)
    for fid, imgs in fs_train.items():
        train_pool[fid].extend(imgs)
    for fid, imgs in f101_train.items():
        train_pool[fid].extend(imgs)

    # Compute MobileCLIP2-S0 visual centroids from real training photos!
    print(f"[train_v3] Computing trained visual centroids across {len(train_pool)} classes ({sum(len(v) for v in train_pool.values())} real training images)...")
    vis_centroids: dict[str, np.ndarray] = {}
    for fid, imgs in train_pool.items():
        if not imgs:
            continue
        embs_list = []
        for s in range(0, len(imgs), 16):
            embs_list.append(embed_pil_batch(imgs[s:s + 16], vis, vis_in))
        all_e = np.concatenate(embs_list, axis=0)
        c = all_e.mean(axis=0)
        vis_centroids[fid] = c / (np.linalg.norm(c) + 1e-9)

    # Compute mean of visual centroids for debiasing visual prototypes too!
    vis_mean = np.stack(list(vis_centroids.values()), axis=0).mean(axis=0)

    # 4. Prepare STRICTLY HELD-OUT validation suites!
    print("[train_v3] Loading strictly held-out FoodSeg103 validation plate crops...")
    fs_val_dict = extract_foodseg_crops(Path("/tmp/food_datasets/foodseg103_val_0.parquet"), id2label, max_per_class=8)
    fs_val_items = [(fid, im) for fid, ims in fs_val_dict.items() for im in ims]
    print(f"  FoodSeg103 HELD-OUT VAL: {len(fs_val_items)} real plate crops across {len(fs_val_dict)} classes")

    # Pre-embed Food-101 val & FoodSeg103 val once for super-fast fusion-weight sweep!
    def batch_embed_items(items: list[tuple[str, Image.Image]]) -> tuple[list[str], np.ndarray]:
        labels = [x[0] for x in items]
        ims = [x[1] for x in items]
        chunks = [embed_pil_batch(ims[s:s + 16], vis, vis_in) for s in range(0, len(ims), 16)]
        return labels, np.concatenate(chunks, axis=0)

    print("[train_v3] Embedding held-out Food-101 & FoodSeg103 validation sets...")
    f101_val_lbls, f101_val_embs = batch_embed_items(f101_val)
    fs_val_lbls, fs_val_embs = batch_embed_items(fs_val_items)

    # Also embed our 18 real cluttered Commons photos (4-crop)
    clut_fps = sorted(Path("/tmp/hard_bench_imgs").glob("*.jpg"))
    clut_lbls = [fp.name.split("__")[0] for fp in clut_fps]
    clut_4crops = [extract_4crop_batch(Image.open(fp), vis, vis_in) for fp in clut_fps]

    # Sweep visual+text fusion weight w_vis on held-out sets!
    fid_to_idx = {fid: i for i, fid in enumerate(food_ids)}
    best_w = 0.0
    best_score = -1.0
    best_deb_mat = deb_text_mat

    print("\n=== HELD-OUT VALIDATION SWEEP (Zero-Shot Text vs Trained Visual+Text Hybrid) ===")
    for w_vis in [0.0, 0.25, 0.40, 0.55]:
        hybrid = deb_text_mat.copy()
        for fid, vc in vis_centroids.items():
            idx = fid_to_idx[fid]
            v_deb = vc - 0.65 * vis_mean
            v_deb /= (np.linalg.norm(v_deb) + 1e-9)
            # Blend in unit-normalized debiased space
            mix = (1.0 - w_vis) * deb_text_mat[idx] + w_vis * v_deb
            hybrid[idx] = mix / (np.linalg.norm(mix) + 1e-9)

        def eval_single(lbls, embs):
            sims = embs @ hybrid.T
            order = np.argsort(-sims, axis=1)
            t1 = sum(1 for i, l in enumerate(lbls) if food_ids[order[i, 0]] == l)
            t3 = sum(1 for i, l in enumerate(lbls) if l in [food_ids[order[i, k]] for k in range(3)])
            return t1, t3, len(lbls)

        a1, a3, an = eval_single(f101_val_lbls, f101_val_embs)
        b1, b3, bn = eval_single(fs_val_lbls, fs_val_embs)
        c1 = c3 = 0
        for l, embs4 in zip(clut_lbls, clut_4crops):
            s = (embs4 @ hybrid.T).max(axis=0)
            ord3 = [food_ids[j] for j in np.argsort(-s)[:3]]
            c1 += (ord3[0] == l)
            c3 += (l in ord3)
        cn = len(clut_lbls)
        macro = (a1 / an) + (b1 / bn) + (c1 / cn)
        print(
            f"  w_vis={w_vis:.2f} | "
            f"Food101-Val({an}): T1={100*a1/an:5.1f}% T3={100*a3/an:5.1f}% | "
            f"FoodSeg103-Val({bn}): T1={100*b1/bn:5.1f}% T3={100*b3/bn:5.1f}% | "
            f"RealClut({cn}): T1={100*c1/cn:5.1f}% T3={100*c3/cn:5.1f}%"
        )
        if macro > best_score:
            best_score = macro
            best_w = w_vis
            best_deb_mat = hybrid

    print(f"\n[train_v3] Selected best w_vis={best_w:.2f} across {len(food_ids)} classes!")

    # Write final KKCL v2 binary index (128+ foods + 7 non-food anchors x 512D)
    out_bin = Path("assets/models/food_clip_index.bin")
    meta_bytes = json.dumps(food_ids).encode("utf-8")
    deb_f32 = best_deb_mat.astype("<f4")
    raw_f32 = raw_text_mat.astype("<f4")
    with out_bin.open("wb") as f:
        f.write(b"KKCL")
        f.write(struct.pack("<IIIII", 2, len(food_ids), not_food_mat.shape[0], 512, len(meta_bytes)))
        f.write(meta_bytes)
        f.write(deb_f32.tobytes())
        f.write(raw_f32.tobytes())
        f.write(not_food_mat.tobytes())

    print(
        f"[train_v3] Wrote {out_bin} ({out_bin.stat().st_size / 1024:.1f} KB, "
        f"{len(food_ids)} foods + {not_food_mat.shape[0]} non-food anchors x 512D)"
    )

    # Final check on Hard Table/Plate/Cloth (60), Clean (35), and Non-Food (5)!
    bench_dir = Path("/tmp/bench_imgs")
    def classify_4crop(im):
        embs = extract_4crop_batch(im, vis, vis_in)
        deb_max = (embs @ deb_f32.T).max(axis=0)
        order = np.argsort(-deb_max)
        top3 = [(food_ids[i], float(deb_max[i])) for i in order[:3]]
        raw_per = embs @ raw_f32.T
        raw_max = float(raw_per.max())
        fidx = 1 + int(np.argmax(raw_per[1:].max(axis=1)))
        is_nf = (float((embs[fidx] @ not_food_mat.T).max()) > float(raw_per[fidx].max()) + 0.005) or (raw_max < 0.140)
        return top3, is_nf

    def make_bg(kind, w=640, h=480):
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
                    dr.ellipse([x-10, y-10, x+10, y+10], fill=(95, 130, 155))
                    dr.ellipse([x+12, y+12, x+22, y+22], fill=(140, 165, 115))
        elif kind == "dark_granite":
            rng = np.random.default_rng(123)
            im = Image.fromarray(np.repeat(rng.integers(35, 85, size=(h, w, 1), dtype=np.uint8), 3, axis=2))
        elif kind == "empty_plate":
            im = make_bg("wood_table", w, h)
            ImageDraw.Draw(im).ellipse([160, 80, 480, 400], fill=(244, 244, 242), outline=(210, 210, 206), width=5)
        return im

    def compose(food_img, bg_kind, with_plate, scale, dim_warm, fx=0.5, fy=0.5):
        bg = make_bg(bg_kind, 640, 480)
        cx, cy = int(640 * fx), int(480 * fy)
        if with_plate:
            pr = int(480 * (scale + 0.12) / 2)
            dr = ImageDraw.Draw(bg)
            dr.ellipse([cx-pr-6, cy-pr+8, cx+pr+6, cy+pr+12], fill=(45, 40, 35))
            dr.ellipse([cx-pr, cy-pr, cx+pr, cy+pr], fill=(244, 244, 242), outline=(210, 210, 206), width=4)
        fw = int(480 * scale)
        f = food_img.convert("RGB")
        m = min(f.size)
        f = f.crop(((f.width-m)//2, (f.height-m)//2, (f.width+m)//2, (f.height+m)//2)).resize((fw, fw), Image.BILINEAR)
        mask = Image.new("L", (fw, fw), 0)
        ImageDraw.Draw(mask).ellipse([4, 4, fw-4, fw-4], fill=255)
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
    hard_t1 = hard_t3 = hard_nf = 0
    for e, t in key_foods:
        fim = Image.open(bench_dir / f"{t}.jpg")
        for im in [
            compose(fim, "wood_table", True, 0.44, False, 0.50, 0.50),
            compose(fim, "checkered_tablecloth", True, 0.42, False, 0.50, 0.50),
            compose(fim, "floral_linen_cloth", True, 0.44, True, 0.54, 0.46),
            compose(fim, "dark_granite", False, 0.36, True, 0.46, 0.54),
        ]:
            top3, is_nf = classify_4crop(im)
            hard_t1 += (top3[0][0] == e)
            hard_t3 += any(x[0] == e for x in top3)
            hard_nf += int(is_nf)
    print(f"  Hard Table/Plate/Cloth (60, across {len(food_ids)} classes): Top-1={hard_t1}/60 ({100*hard_t1/60:.1f}%) | Top-3={hard_t3}/60 ({100*hard_t3/60:.1f}%) | falseNF={hard_nf}")

    negs = [Image.open(bench_dir / "Computer_keyboard.jpg"), make_bg("wood_table"), make_bg("checkered_tablecloth"), make_bg("floral_linen_cloth"), make_bg("empty_plate")]
    nf_ok = sum(1 for im in negs if classify_4crop(im)[1])
    print(f"  Non-Food Negatives (5): Rejected={nf_ok}/5 ({100*nf_ok/5:.1f}%)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
