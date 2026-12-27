# App UX Profile — KaloriKompas

> **Thin per-app override file.** Core principles, tokens, 19 guardrails, and evaluation methods are inherited directly from `consumer-app-factory` (`docs/ux/01_principles.md`, `02_design_spec_and_guardrails.md`, `03_evaluation_playbook.md`).

## 1. App Archetype & Density Profile
- **Primary Profile:** `Habit / Companion`
- **Rationale:** Daily nutrition tracking succeeds when the canvas stays calm, non-judgmental, and focused on 1–2 tap meal logging, honest uncertainty guidance, and steady weekly consistency.

## 2. Brand Accent Overrides (WCAG 2.2 AA Verified)
- **Light Mode:** `brand.primary = #0F8A5F` (contrast `4.08:1` vs `#F7F7F5`, `4.40:1` vs `#FFFFFF`, white `#FFFFFF` on primary `4.40:1` large/bold UI; darkened text accent `#0B6B49` `6.3:1` for body text), `accent = #D97706` (`#92400E` text).
- **Dark Mode:** `brand.primary = #2AC78C` (contrast `8.9:1` vs `#0E1014`, `#0E1014` ink on primary), `accent = #F59E0B`.

## 3. Domain-Specific Anti-Bias Lens
- **Health & AI Honesty Lens (`pack-health-nutrition` + `pack-ai-vision`):**
  - Never present an AI calorie estimate as laboratory-exact; always show an uncertainty range + "Lokal AI-estimat" label and allow 1-tap adjustment.
  - Never use alarm-red guilt copy when slightly over daily calorie goal; use calm warm amber (`Over dagens mål — helt okay, se ugebalancen`).
  - Always clamp auto-recommended daily targets at `>= 1200 kcal/day` and display a clear wellness disclaimer in onboarding and Settings.

## 4. Current Release Mini-HEART Goals & Counter-Metrics
| HEART Category | Goal (User Outcome) | Metric (Baseline → Target) | Paired Counter-Metric (Anti-Goodhart) |
| :--- | :--- | :--- | :--- |
| **Task Success / Adoption** | First meal scanned or logged effortlessly | % logging first meal `< 25s` (`0% → >= 85%`) | Undo / abandon rate during clarifying Q&A |
| **Retention** | Users track calmly through Day 7 | D7 active logging retention (`0% → >= 45%`) | Day-1 uninstalls or skipped onboarding |
| **Happiness** | Users trust local AI estimates and feel guided, not judged | Post-task SEQ (`0/7 → >= 5.8/7`) | Manual override rate on previously learned meals |
