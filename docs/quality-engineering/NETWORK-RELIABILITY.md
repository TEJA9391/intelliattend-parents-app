# Network Reliability — IntelliAttend Parent

## Baseline (verified from code)

### API client
- Centralized Dio client (`Core/Network/api_client.dart`); base URL from `.env`; auth token + device headers injected.
- Endpoints under `/api/v1/...`.

### Realtime
- WebSocket ticket endpoint `/api/v1/parent/websocket/ticket`; FCM data messages type `bus_transit_update` handled by `SyncFcmHandler`.
- Out-of-order/stale GPS rejected by trip/run/seq + distance guards in `ParentController`.

### Offline handling (claimed)
- Dashboard shows "No children linked" only when not loading and no children.
- Trip Timeline: honest empty states for dates with no records.
- Fees: receipt download validates PDF magic bytes; HTML-as-PDF rejected.
- No explicit global offline banner found — verify.

### Retry / idempotency
- No centralized retry strategy found in baseline grep. Payment verification must be idempotent (backend-dependent).
- Duplicate submission prevention: report-issue form has no backend; fees verify/confirm flow — verify idempotency keys.

## Gaps
1. Add connection-status indicator (offline/weak/reconnecting).
2. Centralize retry with backoff for transient failures.
3. Ensure WebSocket reconnect + state reconciliation.
4. Prevent duplicate payment submissions (idempotency key).

## Status
Baseline from code inspection. Network-fault testing not performed.