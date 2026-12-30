# Quality Scorecard — IntelliAttend Parent (baseline, 2026-12-17)

Scores are baseline estimates from code inspection + build/test runs. None are 100; many are unmeasured. Evidence referenced per item.

| Area | Score | Evidence / notes |
|---|---|---|
| Flutter architecture | 7/10 | Provider-only state mgmt; map route cached per trip; GPS dedup; but broad ChangeNotifier watches, ListView not builder in places. |
| Android compatibility | 6/10 | minSdk 26, targetSdk 36; dark-mode flash fixed; device matrix not run (only 513eca4e). |
| iOS compatibility | 3/10 | Deployment target 13.0; no macOS/iOS build or test executed. Info.plist descriptions unaudited. |
| Startup performance | 5/10 | Not measured; Firebase + secure-storage migration on cold start. Target <2s unverified. |
| Animation smoothness | 7/10 | Pulse isolated to puck; camera not auto-following; but not profiled at 60/120 Hz. |
| Memory management | 6/10 | MapController disposed; caches bounded; StreamSubscription cancellation not fully audited. |
| Battery efficiency | 5/10 | Route fetched once; but no battery profiling. |
| API reliability | 6/10 | Centralized Dio client; no centralized retry/backoff; offline banner missing. |
| Offline behavior | 4/10 | Honest empty states; no global offline indicator; no reconciliation tested. |
| Security | 7/10 | Secure storage, fail-closed release signing, Play Integrity, root detection; no dynamic scan (MobSF/ZAP) run. |
| Data integrity | 6/10 | GPS dedup + distance guards; fee receipt PDF validation; payment idempotency backend-dependent. |
| Accessibility | 4/10 | Text scaling mostly default; Semantics labels sparse; reduced motion not respected. |
| Automated test coverage | 3/10 | 5 test files; 61/76 pass in unit env (15 env-limited failures); no integration tests for core flows. |
| Release readiness | 5/10 | Debug build ✅; release/iOS not verified. |

## Remaining limitations
- iOS entirely unverified (no macOS).
- No DevTools profiling captured.
- No dynamic security scan.
- No device matrix beyond one Android device.
- Test failures are environmental; need integration-test harness.