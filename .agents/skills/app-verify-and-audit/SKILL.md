---
name: app-verify-and-audit
description: Single front-door for ALL automated analyses, health checks, PR code reviews, and All-in-One evaluations driven by tool/analyses_manifest.json and tool/run_analyses.py.
---
# App Verify & Audit (Single Front-Door)

One entry point for deterministic health checks, PR code reviews, and full multi-track evaluations. Never run raw logs sequentially in one context; read structured JSON summaries and delegate qualitative tracks to parallel read-only research subagents.

## Profiles (`tool/run_analyses.py`)

| Shortcut | Command | Scope |
| :--- | :--- | :--- |
| **Quick Health** | `python3 tool/run_analyses.py --profile fast` | Config/skill validation, static analyze, CI guards, domain invariants |
| **Standard Technical** | `python3 tool/run_analyses.py --profile standard` | + Full offline test suite, critical coverage ratchet, headless UI matrix |
| **Full / Release 360°** | `python3 tool/run_analyses.py --profile full` | + Dependency CVE/size audit, live contract checks, parallel qualitative tracks |
| **Visible Layering & First-Time Red-Routes** | Scoped `HEAD` UI renders + read-only 8-archetype Day-0 walkthrough (`E2` Leads → `M3`) | Scores **3-Layer Visible Hierarchy (*Information Scent* — `V1–V12`)** + emits 3 Unresolved Human Uncertainties per [`visible_layering_and_first_time_rubric.md`](../../../docs/ux/visible_layering_and_first_time_rubric.md) & [`03_evaluation_playbook.md`](../../../docs/ux/03_evaluation_playbook.md) |
| **PR Code Review** | `bash tool/fast_check.sh` + read-only diff review | Architecture, lifecycle/memory safety, l10n, 18 Guardrails, visible layering & pack compliance |

## PR Code Review Checklist (Read-Only Subagent)
1. **Lifecycle, Memory & Selection-to-Payload Parity:** Every `TextEditingController`, `AnimationController`, `StreamSubscription`, and `FocusNode` is disposed; `mounted` checked after every `await`; user selections/forms preserved on modal cancel; explicit multi-item selections use isolated content-hash scope keys (never overwriting folder/collection links), never silently drop items across folders/subtypes in export sheets, switch dirty CTAs to `"Update & share"`, and warn visibly on payload truncation.
2. **Architecture:** Feature-First isolation (`lib/core/domain/` has zero Flutter/DB imports); no raw `Navigator.push` or `ScaffoldMessenger.showSnackBar` bypasses if canonical helpers exist.
3. **Security & Compliance:** Zero embedded secrets/API keys, zero cleartext `http://`, active pack rules satisfied.
4. **UX, 18 Negative Guardrails, Visible Layering & L10n ([`02_design_spec_and_guardrails.md`](../../../docs/ux/02_design_spec_and_guardrails.md) & [`visible_layering_and_first_time_rubric.md`](../../../docs/ux/visible_layering_and_first_time_rubric.md)):**
   - **18 Negative Guardrails (`#1–#18`):** Spatial Proximity (sticky list controls touching target, never stranded in `AppBar` above Hero), 4-Question MECE (zero "Menu-Medusa"), Anti-Pill-Wall (`<= 1` anchor pill + borderless controls), `0.0 px` CLS & persistent `0 selected` bar (positive brand accent), `K1–K3`/`B1–B3`, `0` Sheet-on-Sheet, `360px` multi-locale widths (`>= 44 dp`, WCAG 2.2 AA, `{12,13,15,18,20,32}`, `gen-l10n` ARB parity, `GLOSSARY.md`).
   - **3-Layer Visible Hierarchy (`V1–V12` · `Layering ≠ Hiding`):** Honest Day-0 quota parity & post-session paywalls, consistent root-tab switchers, drawer-free Layer 2 (`0` `⋮`/`More ▾` drawers; consolidate duplicates before un-collapsing; decouple free saves from limited alerts; soft 1-trial Pro previews), and named `›` Layer 3 rows (`0` nameless solo icons; missing media launches capture on tap; check `git log` for intentional pruning).

## Output Contract
Always return a concise structured report (aligned with [`03_evaluation_playbook.md`](../../../docs/ux/03_evaluation_playbook.md)):
1. **Overall Status:** `PASS` / `WARN` / `FAIL` (with delta vs. previous `summary.json` if available).
2. **Prioritized Findings (`P0`/`P1`/`P2` · Evidence `E1/E2/E3`):** Deduplicated with exact `file:line`, violated Guardrail `#1–#18`, and Ratchet destination (`G1–G3`).
3. **Single Clear Next Step:** Offer to fix top findings on a branch or sync GitHub Issues.
