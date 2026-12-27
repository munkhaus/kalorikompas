# Visible Layering (*Information Scent*) & First-Time Red-Route Rubric (`V1–V12`)

> **Companion Rubric under Consolidated UX Framework v2.0 SSoT** ([`01_principles.md`](01_principles.md) · [`02_design_spec_and_guardrails.md`](02_design_spec_and_guardrails.md) · [`03_evaluation_playbook.md`](03_evaluation_playbook.md)) for evaluating, scoring (`0–10` → `0–100%`), and improving **progressive layering without drawer hiding (*Information Scent*)** and **Day-0 first-time usability across all prioritized user profiles** in Consumer App Factory applications.
>
> **Evidence Tier (`E2` Leads → `M3` Guerrilla-5):** AI-simulated Red-Route and Blind-Find walkthroughs produce strictly **`E2` Leads (hypotheses)** — never final UX proof (*NN/g 2026*). Per [`03_evaluation_playbook.md`](03_evaluation_playbook.md), synthetic `0`-uncertainty sign-offs are forbidden: every audit must emit **Top 3 Unresolved Human Uncertainties** to validate in `M3` (*Guerrilla-5*, `5 × 15 min` real users, `SEQ >= 5.5/7`).
>
> Complements [`docs/ux/usability_rubric.md`](usability_rubric.md) and [`docs/ux/external_analyst_framework.md`](external_analyst_framework.md), and is enforced by [`app-verify-and-audit`](../../.agents/skills/app-verify-and-audit/SKILL.md), [`app-ux-studio`](../../.agents/skills/app-ux-studio/SKILL.md), and [`app-external-analyst`](../../.agents/skills/app-external-analyst/SKILL.md).
>
> **Theoretical Basis:** Jakob Nielsen (*Progressive Disclosure*), Peter Pirolli (*Information Scent*), Papert & Resnick (*Low Floor, High Ceiling, Wide Walls*), David Travis (*Red-Route Cognitive Walkthrough*), and Apple HIG (*Visual Hierarchy & Discoverability*).

---

## 0. Core Principle: *Layering = Visual Hierarchy, NEVER Drawer Hiding*

Feature-rich consumer apps fail on Day 0 when they fall into either **Ditch 1 (Over-Hiding)** — burying workflows inside `⋮` menus, `"More ▾"` drawers, nameless solo icons, or 3-layer Settings toggles — or **Ditch 2 (Button-Soup)** — exposing 30 equal-weight controls above the fold at once.

Instead, every screen distributes complexity across **3 Visible Layers (`L1–L3`)** using visual weight (`A1` filled primary → `A2/A4` borderless/outlined contextual → `A3` `1px`-hairline `›` rows below the fold):

1. **Layer 1 — Immediate Use / *Low Floor* (`0–60 s`, `<= 2` taps, above the fold):** 1 unmistakable primary thumb-zone CTA + core value (`<= 8–12` visible controls), 100% honest free-quota parity across Onboarding/Priming/Paywall, zero mid-flow Day-0 paywall interruptions, and consistent workspace/scope switchers across all root tabs.
2. **Layer 2 — Active Everyday Context (`0` drawers, right where the task lives):** Frequent actions (`>= 80%` edits like `Quantity −/+`, `Folder/Scope ⌄`, empty-state `Paste / Import`, 1-tap collection/set drill-downs, free `+ Save/Wishlist` decoupled from limited `Alert` quotas, and soft 1-trial previews on visible Pro pills) sit visibly in context without `⋮`, camera/root `More ▾` drawers, or `Edit ▾` accordions.
3. **Layer 3 — Expert Depth / *High Ceiling* (Open `›` doors below the fold):** Deep tools, verifications, and analytics live on dedicated sub-pages behind **always-visible, named hairline rows with a 1-line subtitle and `›`** (*strong Information Scent* — `0` nameless solo icons, and missing photos/inputs launch capture on tap instead of hiding the row).

---

## 1. The 8 Weighted Visible-Layering & First-Time Dimensions (`0–10` → `0–100%`)

| # | Dimension | Weight | Day-0 Focus | Pass Criteria (`>= 9.5 / 10`) |
| :-: | :--- | :-: | :--- | :--- |
| **1** | **Day-0 Trust, Onboarding & Quota Honesty** | **15%** | 0-login value & consistent promises | Exact quota parity across Onboarding, priming, and Paywall; intent-routed entry CTAs; Day-0 Aha-paywall deferred until *after* first active session completes |
| **2** | **Layer-1 Clarity & Root-Tab Context Parity** | **15%** | `< 3 s` comprehension & scope visibility | 1 primary CTA, `<= 12` controls above the fold, active workspace/category switcher visible across all primary root tabs, clean `<= 3`-action empty states |
| **3** | **Layer-2 Contextual Accessibility (0 Drawers)** | **15%** | Frequent actions in `1–2` taps | `0` root/detail topbar `⋮`, `0` capture/camera `More ▾` drawers, `0` `⋮`-only primary empty-state actions (`Paste`/`Import` visible on canvas), consolidated inline edits |
| **4** | **Layer-3 *Information Scent* (Named `›` Doors)** | **14%** | Blind discoverability of power tools | `0` nameless solo icons as sole entry to a workflow; every deep tool reachable via a named hairline row with 1-line subtitle + `›` |
| **5** | **Multi-Persona Red-Route Coverage (*Wide Walls*)** | **14%** | Every Day-0 archetype succeeds on 1st job | All 8 canonical first-time archetypes complete their expected 1st use case + 1 Blind-Find task in `<= 2–3` taps with `0` dead ends |
| **6** | **Catalog, Imported & Pre-Purchase Parity** | **10%** | No locked items when added without camera | Items added via search or CSV/import never hide camera/verification rows — tapping launches capture/upload directly |
| **7** | **Honest Free vs. Pro Separation (Soft Preview)** | **9%** | Zero silent quota burn or cold paywall traps | Free saves/wishlists never auto-burn limited alert quotas via pre-filled thresholds; visible Pro mode pills offer 1 soft trial preview before locking |
| **8** | **Domain DNA & Control-Budget Discipline** | **8%** | Zero button-soup & zero ghost UI | Un-collapsing a control merges redundant sibling controls (`Δ controls <= 0`); minority modules use calm contextual `+ Tool` opt-in chips; `0` stale docs for retired UI |

---

## 2. The 12 Visible-Layering Rules (`V1–V12`) & 4 Failure Ditches (`G1–G4`)

Classify every finding by **Layer (`L1–L3`) × Ditch (`G1` Over-Hiding, `G2` Button-Soup, `G3` Mental-Model/Quota Trap, `G4` Context/Domain Dead-End) × Rule (`V1–V12`)**:

1. **`V1` Day-0 Quota Parity & Post-Session Paywall:** Never over-promise free quotas on Onboarding vs. Paywall, and never interrupt an active first capture/creation flow mid-session with an upsell sheet.
2. **`V2` Root-Tab Workspace/Context Switcher Parity:** If the app scopes data by workspace, universe, or account, expose the active switcher consistently across all primary root tabs — never on Tab 1 alone.
3. **`V3` Visible Mode Capsule + Soft Trial (`0` Capture Drawers):** Keep core capture/creation modes visible in the thumb zone (no generic `More ▾` drawer) and grant 1 soft trial on Pro modes instead of a cold lock on first tap.
4. **`V4` Consolidate Before Un-Collapsing on Detail Screens:** Expose `>= 80%` edits (e.g., `Quantity −/+` + `Folder/Scope`) directly on 1 consolidated row while removing duplicate sibling selectors and keeping Hero headers free of Layer-3 jargon.
5. **`V5` Distinct Verbs for *Prepare/Share Listing* vs. *Commit/Archive Mutation*:** Never label a preview/listing builder `"Share"` next to a primary `"Sell/Complete"` button that silently decrements or archives the item.
6. **`V6` Free *Save/Wishlist* Decoupled from Limited *Price/Threshold Alerts*:** Never pre-fill alert thresholds that silently consume limited free alert quotas when a user simply wants to bookmark/wishlist items; keep the wishlist entry visible even after `>= 1` owned item exists.
7. **`V7` 1-Tap Direct Drill-Down on Collection/Group Cards:** Tapping a group/set/project progress card (`X / Y`) opens its dedicated overview screen in 1 tap — never a raw search filter requiring a hidden second pill tap.
8. **`V8` Always-Open Verification & Upgrade Actions on Imported/Catalog Items:** Pre-purchase verification and photo/condition checks remain visible on catalog lookups and CSV-imported items (launching camera/picker on tap when media is missing).
9. **`V9` Visible Primary Setup Actions on Empty Canvases:** Empty workspaces/lists/projects surface `Paste / Import` directly on the empty canvas (never hidden in `⋮`), and collaborative/safety modes use named triggers rather than nameless icon clusters.
10. **`V10` Domain-Appropriate Defaults Without Hidden Dead-Ends:** Keep domain-inappropriate modules `OFF` by default without copy leaks, decouple universal safety/authenticity tools from optional power modules, and offer a calm contextual `+ Tool` opt-in chip where minority users look for it.
11. **`V11` Stable Homes for Specialized Sub-Collections & Custom Tiers:** Keep specialized asset views reachable from the primary scope picker at both `0` and `>= 1` main items, and wire every filter-model field (e.g., custom tiers/tags) to visible filter UI + direct threshold editing.
12. **`V12` Zero Ghost UI After Intentional Feature Pruning:** Check `git log` and decision logs before flagging `0`-entry code; intentionally pruned UI must be cleaned up in docs/dead code rather than re-introduced.

---

## 3. Canonical 8 First-Time Archetype Red-Routes (*Wide Walls* Checklist)

Derive the app's concrete personas from `product_brief.yaml` / `docs/user_stories/` across all 8 canonical Day-0 intents (ordered by expected 1st use case, `0` fabricated telemetry `%` when `telemetry: none`), testing **1 primary Day-0 job + 1 unguided Blind-Find task** per profile (hard **`< 9.0 / 10` score cap** if any profile hits a `⋮`-only entry, nameless solo icon, silent quota trap, or dead end):

1. **Primary Creator / Scanner (`UC-01`):** 0-login cold start → create/capture 1–5 items → edit quantity/core attribute on detail screen (`<= 2` taps, `0` mid-flow paywall).
2. **Secondary-Domain / Variant Power Capturer:** Switch domain/mode on Day 0 → capture ambiguous/multi-variant item or quick price/check batch without polluting main vault.
3. **Couch Explorer & Wishlist Builder:** Tap *"Explore first"* (0 owned items) → switch scope/domain → open a group/set overview in 1 tap → bookmark 4+ items without burning limited alert quotas.
4. **Competitor Migrant (`CSV / Backup Import`):** Import existing CSV/JSON directly from Onboarding → inspect totals → run camera/verification action on an imported item (`0` locked rows).
5. **Pre-Commit / Pre-Purchase Evaluator:** Verify an unowned item (authenticity, photo check, or cost/fit check) directly from Explore/Tools without adding it to owned inventory (`0` nameless solo icons).
6. **Seller / Outbound Sharer:** Preview net payout / generate shareable card or multi-item link/collage without accidentally archiving/deleting the item.
7. **Live / Viral Peer Collaborator:** Install app on the spot to join a friend's live session (QR / room code) or shared link with `0` prior items and `0` nameless-icon guessing.
8. **Safety-, Privacy- or Backup-Conscious Power User:** Enable applicable guardrails or privacy toggles (matching the app's declared age rating and packs), inspect custom tiers/filters, and verify local/encrypted backup & `0` ghost features.

---

## 4. Binding Output Contract (`E2` Leads → `M3` Guerrilla-5)

Aligned with [`03_evaluation_playbook.md §6`](03_evaluation_playbook.md#6-standardized-v20-analysis--result-template-r1r6--e1e3):
1. **8-Dimension Scorecard (`0–10` → `0–100%`, explicitly labeled `E2` AI-Lead)** + `S4 / S3 / S2 / S1` counts (target `>= 95%`, `0` `S4/S3`).
2. **Prioritized Red-Route Persona Table:** Tap counts, dead-end/guess counts, and capped `0–10` scores per first-time profile.
3. **Verified Findings (`E1/E2/E3 × L1–L3 × G1–G4 × V1–V12`, `file:line`)** with **Option A (surgical)** vs. **Option B (structural + `G1` CI guard)**, control-count delta (`Δ controls <= 0` on dense screens), and verification command.
4. **Separate Hygiene Note (`V12`)** for any intentionally pruned UI requiring doc/dead-code sync only.
5. **Mandatory Top 3 Unresolved Human Uncertainties (Anti-Goodhart → `M3`):** Concrete tasks handed directly to `M3` (*Guerrilla-5*) — never sign off a synthetic run with `0` uncertainties.
