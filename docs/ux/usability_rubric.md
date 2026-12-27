# Consumer App Usability Rubric (Unified v2.0 — 8 Weighted Dimensions)

> **Part of the Consolidated UX Framework v2.0:**  
> [`01_principles.md`](01_principles.md) · [`02_design_spec_and_guardrails.md`](02_design_spec_and_guardrails.md) · [`03_evaluation_playbook.md`](03_evaluation_playbook.md)

Target Release Shield gate: **Overall Score >= 95%** with **0 S4 (Blocker)** and **0 S3 (Major)** findings across all configured `ui_audit.profiles` (Light & Dark, `360x800`, `2.0x` text scale, and RTL if enabled), paired with the mandatory **Anti-Goodhart Counter-Metric**: `M3` **Guerrilla-5** real-user task completion **`>= 80%`** (and `SEQ >= 5.5/7`).

## Nielsen Severity Scale
- **S4 (Blocker):** Crash, data loss, impossible core task, clipped/unreadable primary CTA, broken Account Deletion or Restore Purchases, banned root-tab `⋮` drawer.
- **S3 (Major):** RenderFlex overflow, touch target `< 44 dp`, WCAG AA contrast failure (`< 3.0:1`), overlapping interactive controls, mid-word Latin break on button/headline, `> 14` viewport controls, multi-row pill wall.
- **S2 (Minor):** WCAG AA text contrast dip (`3.0–4.49:1`), visual clutter, inconsistent spacing/radius, redundant secondary badge, missing skeleton loader or `a11y_label`.
- **S1 (Cosmetic):** Subtle alignment, `< 8 dp` button gap, or microcopy polish.

## Unified 8 Weighted Dimensions (0–10 each → 0–100%)
1. **Flow Efficiency & Tap Budget (16%)** — Core loop completed in `<= 2 taps`; smart defaults minimize typing; zero dead ends; flat IA (`<= 3` levels).
2. **Visual Hierarchy, 3-Second Comprehension & Cognitive Load (15%)** — Single clear job per screen; max `1` primary brand CTA per viewport; `<= 14` controls; **zero multi-row outlined "pill walls"** above content (`<= 1` anchor scope pill + borderless controls); above-the-fold clarity.
3. **Layout Stability & Responsive Reflow (15%)** — Zero overflows, zero overlaps, clean `360x800` + `2.0x` text scale + long locales + RTL reflow, `0.0 px` CLS across `Browse ↔ Select` and inline `Search` transitions.
4. **Touch Ergonomics, Contrast & Accessibility (16%)** — WCAG 2.2 AA (`>= 4.5:1` text, `>= 3.0:1` UI) in Light & Dark (selected & unselected, zero white-on-white); `>= 44 dp` targets (`52 dp` primary CTA); `>= 8 dp` gap; tooltips & `Semantics(identifier:)`.
5. **Spatial Proximity, MECE & Component Grammar (12%)** — List/grid controls sit sticky directly above the items they govern (never stranded in `AppBar` above a Hero card); 4-question MECE separation (Scope vs. Display vs. Unified Share/Export vs. Select/Mutate — zero "Menu-Medusa"); `K1–K3` (zero box-in-box); `B1–B3` sticky bottom bar discipline; persistent `0 selected` bottom bar with positive brand accent; `16 dp` standard / `20 dp` hero cards, `28 dp` sheets, `999 dp` pills, zero Sheet-on-Sheet.
6. **System Status, Error Recovery & Safe Escape (10%)** — Skeletons, instant 5s Undo for reversible actions, `PopScope` / confirmation for irreversible or `> 30s` work loss, input preservation on error, graceful offline/empty states.
7. **Copy, Data Trust & Localization Quality (8%)** — Plain human language, 100% Sentence case (acronyms `<= 4` chars only), zero jargon/duplicates, 100% `gen-l10n` ARB coverage, honest charts & price coverage (`X of Y`), cognitive clarity.
8. **Motion, Haptics & Native OS Feel (8%)** — Optimistic UI, 4-tier haptics, 60/120 fps, `disableAnimationsOf` compliance, native Predictive Back / iOS swipe-back / share sheet / Dynamic Type idioms.

## 3-Layer Visible Hierarchy (*Information Scent* — Layering ≠ Hiding) & Red-Route First-Time Walkthrough (`E2` Leads → `M3`)
> Full `V1–V12` rules, 8 dimensions, and 8 Day-0 archetype walkthroughs: [`visible_layering_and_first_time_rubric.md`](visible_layering_and_first_time_rubric.md). AI-simulated walkthroughs produce strictly **`E2` Leads** per [`03_evaluation_playbook.md`](03_evaluation_playbook.md) — never final proof, and must always emit **3 Unresolved Human Uncertainties** for `M3` (*Guerrilla-5*).
- **Layer 1 (*Immediate Use / Low Floor* — `0–60 s`, `<= 2` taps, above the fold):** 1 primary thumb-zone CTA + core outcome (`<= 8–12` visible controls), honest quota parity across Onboarding/Priming/Paywall, zero mid-flow Day-0 paywalls, and consistent workspace/scope context across root tabs.
- **Layer 2 (*Active Context* — `0` drawers):** Keep frequent/contextual actions (`Quantity −/+`, `Folder/Scope ⌄`, empty-state `Paste/Import`, free `+ Wishlist/Save` decoupled from limited `Alert` quotas, and soft 1-trial previews on visible Pro pills) visible in context without `⋮`, camera/root `More ▾` drawers, or `Edit ▾` accordions — consolidate duplicate sibling controls before un-collapsing so total control count never rises.
- **Layer 3 (*Power Depth / High Ceiling* — open `›` doors below the fold):** Expose deep tools behind named `1px`-hairline rows with 1-line subtitles (`0` nameless solo icons; missing photos/inputs prompt capture on tap instead of hiding the row).
- **Prioritized First-Time Red-Routes & Anti-Pendulum Guardrails:** Walk cold Day-0 (`0` and `1–5` items) across all user archetypes ordered strictly by expected 1st use case (`0` fabricated telemetry `%` when `telemetry: none`). Check `git log` / ADRs before flagging intentionally pruned UI as "hidden", respect domain-specific module defaults (offer calm `+ Tool` opt-in chips for minority workflows instead of global button bloat), and verify against fresh `HEAD` renders.
