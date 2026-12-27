# Human Launch Handoff — KaloriKompas (`kalorikompas`)

> **Bundle IDs:** iOS `com.munkhaus.kalorikompas` · Android `com.munkhaus.kalorikompas`  
> **Category:** `health_fitness` · **Stage:** `v1.0_store_ready` · **Locales:** `da, en`

## 1. Automated by Consumer App Factory (Already Done / CI-Enforced)
- Feature-First Flutter codebase + pure-Dart domain invariants + offline unit/widget tests.
- Static analysis (`--fatal-infos --fatal-warnings`), CI guard suite, and multi-profile headless UI audit.
- `gen-l10n` ARB localization sync, Fastlane metadata structure, Privacy/Terms HTML pages, and obfuscated release workflow with symbol archiving.

## 2. Mandatory Human-Only Steps (The Final 5%)

### A. Apple App Store Connect & Google Play Console
1. **Create App Records:** Register `com.munkhaus.kalorikompas` in App Store Connect and `com.munkhaus.kalorikompas` in Google Play Console.
2. **Developer Verification:** Complete Apple Developer enrollment, EU DSA Trader status disclosure, US Tax (W-8BEN/W-9), and Google Play identity verification.
3. **Signing & CI Secrets:** Configure GitHub Actions secrets (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `PLAY_SERVICE_ACCOUNT_JSON`).
4. **Google Play Closed Testing (Personal Accounts):** Complete 12-tester / 14-day closed testing requirement if using a personal Google Play account.

### D. Health & Nutrition Compliance (`pack-health-nutrition`)
- Enable HealthKit entitlement in Apple Developer Portal and declare Health Connect scopes in Google Play Console.
- Review GDPR Article 9 health-data consent text and Medical / SaMD non-advice disclaimer with legal counsel.

### E. AI / Vision Backend Proxy (`pack-ai-vision`)
- Provision server-side AI proxy secrets (never in the mobile binary) and set hard monthly spend alerts + per-user rate limits.
- Verify Privacy Policy discloses third-party AI image/text processing and retention policy.

### Final 10-Minute Physical Device Gate (`agent:manual-only`)
- Install release-signed build on 1 physical iPhone and 1 physical Android device.
- Verify cold start, core user loop, VoiceOver/TalkBack navigation, dark/light mode, and offline airplane-mode launch.
- Confirm live HTTPS legal pages: `https://kalorikompas.app/privacy.html` and `https://kalorikompas.app/terms.html`.
