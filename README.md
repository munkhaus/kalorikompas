# KaloriKompas

**Privacy-first Flutter calorie counter with 100% on-device AI food recognition, guided uncertainty Q&A, goal onboarding, calendar & statistics.**

Built with [`consumer-app-factory`](https://github.com/munkhaus/consumer-app-factory) — the same reusable app library & verification harness powering MintStax (`kit_core_domain`, `kit_ui`, `kit_vision_index`, `kit_ai_proxy`, `pack-health-nutrition`, and `pack-ai-vision`).

## Key Capabilities

- **100% On-Device Local AI Food Recognition (`LocalFoodAiEngine` + `kit_vision_index`):**
  - Strips EXIF GPS/camera metadata (`JpegExifSanitizer`), extracts multi-scale color/texture/spatial features (`LocalPixelGridEmbedder`, with pluggable `OnDeviceFoodEmbedder` interface for optional TFLite/DINOv3 models), and matches against a bundled **MVIX v2** binary vector index (`MvixCodec.searchTopK`).
  - **Personal Meal Memory (`PersonalVisualMemoryIndex`):** Learns your own home-cooked meals and plates locally on-device via EMA prototype sharpening so repeat scans get faster and more accurate over time — zero cloud uploads.
  - **Honest Uncertainty & Guided Clarifying Q&A:** When confidence is medium/low or a dish has hidden-calorie variance (cooking fat, dressings, spreads, milk/toppings, portion size), KaloriKompas shows top 2–3 visual candidates, photo-quality coaching (dark/overexposed/blurry), and 1–3 quick tap questions that live-update the calorie estimate and narrow the uncertainty band.
- **Offline Food Library & Nutrition-Label OCR:**
  - Curated Nordic/Danish & international food catalog (`LocalFoodLibrary`) with EU/DTU Frida-aligned available-carb Atwater math, barcodes, and Danish/English search.
  - Offline Danish/English `NutritionLabelOcrParser` supporting `kcal`, automatic `kJ → kcal` conversion (`4.184`), and comma/dot decimals.
- **4-Step Goal Onboarding (`TdeeCalculator`):**
  - Mifflin-St Jeor BMR/TDEE calculation, balanced macro targets, water target, explicit wellness disclaimer, and mandatory `>= 1200 kcal/day` safe floor.
- **Daily Diary, Calendar & Multi-Range Statistics:**
  - Calm Habit/Companion UX (Alabaster Daylight Light & Obsidian Graphite Dark, WCAG 2.2 AA, `2.0x` text scale safe, `5s` Undo snackbar).
  - Timezone/DST-safe `CivilDate` month calendar with icon+color goal indicators.
  - `7d / 30d / 90d` calorie trend charts, macro split, meal-slot distribution, streaks, weight tracking, and GDPR JSON/CSV export.

## Local Verification

```bash
flutter pub get
flutter gen-l10n
python3 tool/run_analyses.py --profile full
python3 tool/pipeline_gate.py --state docs/release/pipeline_state.json
```

## Store Handoff

See [`docs/HUMAN_LAUNCH_HANDOFF.md`](docs/HUMAN_LAUNCH_HANDOFF.md) for the final 5% human store steps (signing, TestFlight/Play Console, and Guerrilla-5 testing).
