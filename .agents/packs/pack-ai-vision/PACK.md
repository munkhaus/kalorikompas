---
name: pack-ai-vision
category: ai_features
description: Security, cost-control, and compliance pack for apps using LLM or Vision AI (e.g. meal photo recognition, receipt OCR, AI coaching).
---
# Domain & Compliance Pack: AI & Vision Features

Activate this pack whenever `pack-ai-vision` is listed in `app_factory.yaml` or `architecture.ai_features == true`.

## 1. Non-Negotiable Security & Cost Gates
1. **Zero Embedded AI API Keys:** Never ship OpenAI, Gemini, Anthropic, or other LLM provider keys in client binaries or `.env` bundled assets. All inference **MUST** route through a controlled backend proxy (e.g. Supabase Edge Function / Cloud Run) authenticated per user/session.
2. **Rate Limiting & Cost Caps:** Enforce per-user daily/monthly quotas on the server proxy (separate Free vs. Pro tiers) + payload size limits (resize/compress images to `<= 1024 px` JPEG before upload).
3. **Strict Structured Output Parsing:** Validate all AI JSON responses with defensive schema parsing, clamping extreme/hallucinated values, and showing editable user confirmation before persisting to the database.
4. **Offline & Failure Resilience:** Handle `429` (quota exceeded), `503`, timeouts, and airplane mode with graceful fallback to manual entry or barcode search—never trap the user on an infinite spinner.

## 2. Regulatory & Store Transparency (2026)
- **EU AI Act & App Store Transparency:** Clearly label AI-generated estimates (e.g. "AI estimate — tap to adjust") and never present probabilistic guesses as laboratory-verified measurements.
- **Image Retention Disclosure:** State clearly in Privacy Policy whether uploaded photos are discarded immediately after inference or stored, and never train models on user photos without explicit opt-in.
- **Content Moderation:** Handle non-target/inappropriate images safely with a neutral error state.
