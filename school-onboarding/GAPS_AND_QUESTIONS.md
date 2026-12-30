# Gaps and Questions — IntelliAttend School Onboarding

Honest record of what the current Parent App / server / Bus Companion **cannot yet do** with the collected data, what needs a school decision, and what was not verified. Nothing here was emailed or sent anywhere; this pack is for review.

## Gaps affecting launch (read first)

### G1 — School branding is hardcoded in the Parent App
School name (“IntelliAttend Public School”), logo asset, session `2026-2027`, fee portal URL and several support/emergency strings are compiled into the app/PDFs (`guardian_portal_sheet.dart`, `report_card_pdf_service.dart`, `fee_payment_service.dart`, ID-card screens). There is **no school-profile endpoint**. Collecting the real name/logo (checklist §1) does not rebrand the current build — a provider-side config/code change is required. Do not promise parents the school name/logo in-app until that ships.

### G2 — No bulk import, and no production path for parent accounts/links (launch blocker)
- No CSV/XLSX upload endpoint exists for students, faculty, guardians, RFID, fees, exams or marks (`app\` UploadFile endpoints are artifacts/resources/media/firmware/admission-docs/platform-assets only). The Excel sync script is MRCET-positional and incomplete.
- Parent `User` + `guardians` + `guardian_students` links are created **nowhere in production code** (dev bootstrap/tests only). Admission enrolment creates the student and stores guardian phone/email admission-side; it does not create a parent login or link.
- Consequence: submitting perfect templates today does **not** by itself let any parent log in. A provider importer (or direct DB/API provisioning runbook) must be built/approved first, including Firebase user creation matching (uid/email/phone), link creation, and verification that a test parent sees exactly their linked children.

### G3 — Parent App mock fallbacks will show fake data if server data is empty (launch blocker)
The app seeds mock children, periods, subjects, leaves, notices, transits, notifications and support contacts at startup, and **keeps them visible when server lists are empty** (lists only replace state when non-empty). Additional fabrications: Tue–Sat fallback timetable, homework assignments + “2 Pending, 3 Completed”, report-card subjects/percentages/ranks/next-exam, default fees and client-generated receipt/txn numbers, mock chat faculty + messages (hardcoded parent sender name), fake notice PDF pill, subject-detail “Sessions Log” invented from counts (CS topics, Room 402), academic/ID-card hardcoded emergency values, local RFID simulation trip, and `kDemoTripData=true` invented trip splits/timeline. Debug builds also allow demo-login paths.
**Required before production:** remove/gate all mock paths (dev mapping §19 index in discovery), ship a build where empty server = empty state, and test with a fresh school tenant containing one real linked child.

### G4 — Transport routes/stops/ETA/driver display are not backed by data
No route/stop tables or endpoints; parent payload hardcodes `stops:[]`, `eta_minutes:null`, route = device label, pickup = first-tap coordinates. Driver name/rating/experience, vehicle plate, RFID number, remaining distance and share token are parsed but not displayed; driver phone has a call button only. `transport_routes_stops.xlsx` data currently has nowhere to land. Also: no admin device-create API (seed script only); presented `device_uid` can switch config↔BLE mid-run (provision both IDs or pin mode); pairing secret cannot be rotated from app UI; companion drops BLE tap `dir` before HTTP (server must run the IN/OUT state machine and return `status/direction/trip_id`); live GPS starts only after a server-confirmed IN syncs, WS queue is in-memory/120s, HTTP-fallback fixes can drop silently (track gaps). Bench tunnel/LAN/cleartext defaults must be replaced with production HTTPS/WSS per device by ops.

### G5 — Parent timetable reads only legacy slots, Mon–Sat
Published timetable versions, period grids/time-patterns (`working_days`), slot definitions (script-only), overrides and holiday substitutions are ignored by the parent endpoint. Importer must populate legacy `timetable_slots`; multi-system schools need a mapping decision.

### G6 — Holidays/calendar invisible to parents
Backend calendar exists and admin bulk entry exists, but there is no parent calendar endpoint/screen. Parents learn holidays via notices only today.

### G7 — Homework/diary has no creation path
`student_homework` rows are readable by parents but creatable by nobody in `app\`; only faculty resource uploads surface (due date always null). App homework fields are raw free-text maps with mocked header counts. Decide: build teacher diary entry, or launch without diary claims and use notices/resources meanwhile.

### G8 — Exams/report cards: publication not enforced; schedule screen absent
Report-card build does not check `exam_cycles.status='published'` — draft marks can reach parents if registration+marks exist. `exam_series/sessions` (newer) are disconnected from report cards/timetable. Parent app has no exam-schedule screen; `next_exam_date` is an unparsed string with mock fallback `10 Dec`. Marks have no DB bound vs max marks — importer must validate.

### G9 — Attendance percentages depend on summary upkeep
No attendance import/capture API for summaries; parent % sums **all** summary rows (any year) and subjects come from the attendance endpoints. Stale summaries ⇒ wrong parent percentages even if daily records are right. Mid-year launches need opening counts (checklist §6) loaded by provider tooling (existing seed is MRCET-hardcoded).

### G10 — Fees need agreement scaffolding; online payment is unverified server-side
`fees.xlsx` rows must be translated into firms/heads/structures/agreements/receipts — amounts alone do not create parent dues. Parent verify/confirm trust a client-supplied `transaction_id`+amount; there are no PSP signature/webhook verification fields. Confirm-flow can mint client-side receipt/txn numbers that display as official. Portal URL is hardcoded in the app. Decide gateway verification design before enabling “Pay”.

### G11 — Notice targeting is heuristic; inbox is not per-child
Parent visibility of master notices depends on free-form `target_spec` role words; there is no per-student/per-section targeting in the master schema, and the app inbox shows all notifications regardless of child (child label is display-only). Class-specific circulars will over-/under-reach unless targeting is tightened. Emergency notices have no filter chip in the app list.

### G12 — Health data has two divergent stores
Admission medical tables vs parent `student_health_records` are not synced either way. App health save drops organ-donor status (always false) and can wipe non-standard blood-group formats. School must name the emergency source of truth (checklist §13).

### G13 — Photos: app “avatar upload” does not upload a file
Picking a photo stores a device-local path (preset strings for illustrations) and PUTs that string; it is meaningless on another device. Pack photos must be ingested server-side and served as URLs. Guardian photo is initials-only in app.

### G14 — Language, leave categories, relationships are fixed lists
Parent UI is English-only (no locale config; chat translate has schema+client call but no mounted endpoint). Leave application offers 5 fixed long labels while backend quotas/codes are CL/SL/EL/OD hardcoded (student CL5/SL5/EL10 per calendar year) and the parent schema accepts arbitrary codes uppercased. Guardian relationship offers 4 fixed values (account-level only — cannot express different relations per child, and there is no co-parent model; two parents = two accounts/devices, switching wipes cached children).

### G15 — Key collisions and K-12 semantics need a decision
`users.email`, `student_profiles.roll_number`, `courses.code` and `regulations.code` are **globally** unique (cross-tenant collisions possible; subject codes must be invented uniquely). Student `year` API allows 1–5 while DB allows 1–12 and class display uses free-text `class_level`/`section_name` — confirm the year↔Class 1–12 mapping before import. `regulations` (required for allocations) is college-shaped and script-seeded. Faculty response schema requires fields create allows to be null. One account = one guardian identity; multi-parent/multi-child edge cases (shared mobile, divorced parents, custody) have no product flow.

### G16 — Mentors endpoint is fetched but never displayed; subject-detail dials the wrong phone
`GET …/mentors` data is stored by the app and rendered nowhere; the subject-detail Call button dials the child’s mentor phone, not the subject teacher’s. Chat category filters depend on department substrings (`Class Teacher`/`Principal`, case-sensitive).

### G17 — Chat mock attribution
Until server conversations load, mock faculty conversations for “Aarav (Class 10)” are shown for almost every child; contact fallback synthesises conversations with department text as the last-message placeholder. Must be removed with G3.

### G18 — Admin Panel cannot onboard a school by itself
Separate Admin Panel/website discovery: no institution CRUD (hardcoded `mrcet`/`default`), no bulk import, no parent management, father-only contact fields on student edit, no exams/marks/fees/transport/holiday/photo entry, subjects/enrolments read-only, partial timetable/resources entry, college-oriented defaults (B.Tech/Sem/R22), plus a flagged SmartBoard deletion issue to re-verify. Plan onboarding via templates + importer/APIs/scripts, not panel screens.

### G19 — Platform onboarding gates are provider operations, not school templates
Legal/compliance/financial/comms/governance publish gates (entity/PAN/GSTIN, UDISE+/board codes for K-12, consent notices in English + state language, retention floors, fee-firm/GSTIN, vault-ref secrets, counters, DLT/SMTP, named owners) and tenant readiness (primary domain, archetype, modules, section/programme, term, staff, slot, faculty+student) must be completed by the provider per school. None of their secret-bearing fields belong in the 15 templates.

## Questions for the school

1. Legal/display school name, academic year, working days, bell timings/breaks, term names/months? Is in-app rebranding required at launch (G1)?
2. Coordinator, accounts contact, transport contact (names/phones/emails)? Office/support numbers parents should see?
3. Mid-year launch? If yes, opening attendance attended/total per student/subject source?
4. Attendance marking owner/timing per section; confirm the 75% display rule or state yours.
5. Grading scale definition (attach); marks approval workflow; internal/external split per subject; who enters marks?
6. Leave categories fit (5 app labels) or mapping needed; approver per class; quotas/policy to advise on?
7. Fee heads/terms/due dates; discount/concession handling; receipt-number issuer; payment modes accepted; gateway expectations (G10)?
8. Parent communication/consent coverage (privacy §3); photo and health-extra inclusion; pickup-person policy; shared-mobile families handling?
9. Teacher phone visibility policy for parents; class-teacher assignment source?
10. Transport: card stock/UID reading process (who reads UID from each card, and how verified); stop coordinate capture owner; bus/device list from provider; driver/attendant roster source?
11. Language needs at launch for parents (G14)?
12. Who issues notices/circulars and in which categories; grievance contact for data corrections?

## Questions for product / engineering (internal)

1. Importer: build a template importer per `DEV_MAPPING_INTERNAL.md` (incl. parent+FCM-link provisioning, Firebase matching, rollback/rejected-row report)? Who owns it and by when (G2)?
2. Mock elimination: ticket each G3/G17 item (seed data, timetable/homework/report/fee/chat fallbacks, fake PDF, fabricated sessions, `kDemoTripData`, demo-login) with a fresh-tenant acceptance test.
3. Branding config: school-profile endpoint (name/logo/session/support/emergency) consumed by app/PDFs (G1)?
4. Transport data model: routes/stops/trip-assignment tables + parent stops/ETA/pickup semantics; device provisioning/rotation UX; dual-ID registration; persistent GPS queue decision (G4)?
5. Parent calendar endpoint + timetable version/grid/override resolution (G5/G6)?
6. Teacher homework create path + structured fields (G7)?
7. Exam publication enforcement in report-card read path; marks bounds validation; connect or retire `exam_series` (G8)?
8. Attendance summary maintenance job + opening-balance import path (G9)?
9. PSP verification (signature/webhook) for fee confirm; remove client-minted receipt/txn display (G10)?
10. Notice targeting model (section/child scoping) + emergency chip; per-child inbox filtering (G11)?
11. Health single-source-of-truth sync; donor-flag and blood-format fixes (G12)? Avatar file-upload endpoint (G13)?
12. i18n plan; leave category mapping backend↔app; per-child relationship/co-parent model (G14/G15)?
13. Tenant-scoped subject/regulation codes or global-uniqueness UX; K-12 `year`/`class_level` mapping; regulation CRUD for K-12 (G15)?
14. Mentors UI surface or remove fetch; subject-teacher phone plumbing (G16)?

## Not verified in this pack (honest limits)

- Templates were structurally validated (see `VALIDATION_REPORT.md`) but **not imported** — no production importer exists to import into (G2); no live server/DB was modified for this pack.
- Excel dropdowns/number formats are client-side aids; server-side validation behaviour for each cell follows the schemas cited in `DEV_MAPPING_INTERNAL.md` and must be re-checked by the importer’s own validators.
- Admin Panel findings are from the separate discovery scan summarised in-chart (G18); SmartBoard behaviour was flagged there and should be re-verified in the panel before any use.
- Production endpoints/devices/billing/tunnel state from earlier parallel work are out of scope here; nothing in this pack provisions devices, secrets, domains or payment gateways.
- Legal adequacy of consent language (privacy notes) was not reviewed by counsel — school/DPO to confirm.
