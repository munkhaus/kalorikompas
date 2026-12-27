# ADR-0001: 100% On-Device Visual Food Recognition & Guided Uncertainty Q&A

- **Status:** Accepted
- **Date:** 2026-12-27

## Context
Users want fast photo-based calorie estimation without uploading personal meal photos to paid cloud LLM APIs, while avoiding the silent hallucinations common in black-box food scanners (e.g., mistaking oil-fried chicken for steamed chicken or misjudging portion size by 2x).

## Decision
1. **Local-First Multi-Signal Vision Pipeline:** Reuse `kit_vision_index` (`MvixCodec` binary vector search + `PersonalVisualMemoryIndex` EMA prototype learning + `JpegExifSanitizer`) paired with a deterministic on-device visual feature extractor (`LocalImageDescriptorEmbedder`) and an adapter interface (`OnDeviceFoodEmbedder`) ready for optional quantized TFLite/DINOv3 `.tflite` weights.
2. **Offline Food Library + Local OCR:** Bundle a curated 100+ item Nordic & international nutrition library (per-100g macros, default portions, visual prototypes, preparation modifiers, barcode IDs) plus an offline Danish/English `NutritionLabelOcrParser`.
3. **Calibrated Uncertainty & Guided Q&A:** When top-1 similarity or top-1/top-2 margin falls below high-confidence thresholds (or the dish has high hidden-calorie variance), present top 2–3 visual candidates plus 1–3 adaptive clarifying questions (portion, cooking fat, sauce/toppings) that live-update the calorie estimate and narrow the uncertainty band.

## Consequences
- **Positive:** Zero cloud latency/cost, 100% GDPR Art. 9 privacy (meal photos never leave the phone), works in airplane mode, and improves over time as users save their regular meals to `PersonalVisualMemoryIndex`.
- **Trade-off:** Initial cold-start visual accuracy relies on color/texture/spatial prototypes until the user logs personal staples or loads an optional TFLite food model — explicitly mitigated by honest confidence badges, top-3 disambiguation, clarifying Q&A, nutrition-label OCR, and fast library search.
