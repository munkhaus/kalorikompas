---
name: pack-health-nutrition
category: health_fitness
description: Domain & compliance pack for calorie counters, nutrition trackers, and fitness/workout apps.
---
# Domain & Compliance Pack: Health, Nutrition & Calorie Tracking

Activate this pack whenever `pack-health-nutrition` is listed in `app_factory.yaml`.

## 1. Mandatory Domain Invariants (Lock in CI Unit Tests)
1. **Atwater Macro Math:** `4 * protein_g + 4 * carbs_g + 9 * fat_g` must reconcile within tolerance (`±15 kcal` or `±5%` to allow fiber/alcohol/label rounding) against displayed `kcal`; never allow negative macros or `NaN`/`Infinity`.
2. **Unit & Serving Roundtrip:** `g ↔ oz`, `ml ↔ fl oz`, `kcal ↔ kJ` (`1 kcal = 4.184 kJ`), and serving multiplier scaling must be exact and reversible without cumulative float drift.
3. **Timezone & Midnight Boundary:** Daily diary totals reset at local midnight (`YYYY-MM-DD` civil date, never UTC timestamp truncation) and remain stable across DST transitions and travel.
4. **Barcode & Food Database Normalization:** OpenFoodFacts / USDA payloads missing per-serving fields must fall back cleanly to per-100g values with an explicit editable portion selector—never silently log `0 kcal`.
5. **Safe Goal Bounds:** Clamp auto-calculated TDEE/deficit recommendations to safe floors (e.g., never recommend `< 1200 kcal/day` without explicit user override & safety note) and avoid eating-disorder-promoting messaging.

## 2. Store & Regulatory Compliance Gates
- **Apple HealthKit & Google Health Connect:** Request only minimal read/write scopes actually used; display clear pre-permission rationale; handle denied permissions gracefully without crashing or nagging.
- **GDPR Article 9 (Special Category Health Data):** Explicit opt-in consent before syncing health/weight/nutrition data to any cloud backend; full data export (JSON/CSV) and permanent in-app + web Account Deletion.
- **Medical / SaMD Disclaimer:** Prominent non-medical-advice disclaimer in onboarding and Settings ("For general wellness and informational purposes only; not a substitute for professional medical advice"). Never claim to diagnose, treat, or cure conditions.
- **Privacy Policy:** Explicitly disclose whether meal photos or nutrition logs are sent to third-party AI/barcode APIs.
