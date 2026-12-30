# IntelliAttend Parent App — Privacy and Consent Notes

**For school leadership / data-protection responsible person.** This note explains, in plain language, what personal data the onboarding pack collects, why, who can see it, and what consent/approval points the school should confirm before submitting real data. It is operational guidance, not legal advice — the school should confirm its obligations (including under India’s DPDP Act, 2023, where applicable) with its own legal/DPO adviser.

## 1. Data categories in this pack and why each is needed

| Category | Examples in pack | Why it is needed | Who can see it |
|---|---|---|---|
| Student identity & enrolment | Name, admission/roll number, date of birth, class/section, academic year | To create the child’s record and place them in the right class | The child’s linked parents; authorised school staff |
| Parent/guardian identity | Name, relationship, mobile number, (optional email, emergency contact, pickup persons) | Parent login (OTP to mobile), account ownership, authorised pickup | That parent; authorised school staff |
| Parent↔student links | Which parent belongs to which child | Controls which children a logged-in parent can see — the core access rule | System enforcement; parents see only their linked children |
| Academic records | Timetable, attendance percentages, exam schedule, marks/grades, report cards | Parent visibility of schooling progress | Linked parents of that child; teachers/office |
| Fees & receipts | Fee heads, amounts due/paid, receipt numbers, transaction references | Accurate dues and downloadable receipts | Linked parents of that child; accounts staff |
| Transport & location | Route/stop assignment, RFID card UID, bus/driver assignment, **live bus location during trips**, boarding/alighting events | Safety: parents see their child board/alight and follow the bus live | Linked parents of that child (trip view); transport staff. Drivers do **not** receive student identity lists on the bus device |
| Contact directory | Teacher names/emails/phones, office support numbers | Parents contact class/subject teachers and the office | Parents (class teachers/subject teachers of their child); school staff |
| Photos (optional) | Student photo files | Child card/ID display in the parent’s own app | Linked parents of that child; school staff |
| Health information (optional, sensitive) | Blood group, allergies, conditions, medicines, doctor/hospital, emergency contact | Emergency readiness | Linked parents of that child; authorised school staff on a need-to-know basis |
| Notices & messages | Circulars, chat between parent and teacher | School communication | Intended recipients (parents/teachers in the conversation) |

**Explicitly not collected in this pack:** passwords or OTPs (parents authenticate by OTP to their registered mobile; staff credentials are provisioned separately), bank account/card details, Aadhaar/PAN numbers, bus pairing secrets, or any student data beyond the columns in the templates. If a legacy school document contains such fields, **leave them out** of your return.

## 2. Access principles the school should expect

1. **Parent-eye view is limited to their own linked children.** A parent account is bound to the mobile number + links in `parents_guardians.xlsx` / `student_parent_links.xlsx`. If a link is wrong, the wrong parent may see (or a rightful parent may miss) a child — hence the verification emphasis in the rules document.
2. **The bus device holds no student identities.** Bus phones/units process card UIDs only; names stay on the server. The card UID itself must still be treated as a personal identifier (it is unique to a child) and handled accordingly.
3. **Live location is trip-scoped.** Bus location is posted while a trip is running so linked parents can follow it. The school should communicate to parents when location sharing is active (while their child is on a school bus trip) and how to use the share-trip link responsibly.
4. **Staff access is role-based.** Office/accounts/teachers see what their role requires. The school should nominate the small set of staff authorised to view/export the full pack files (they contain every child’s data in one place — treat completed templates like a master register: store encrypted/locked, share with named people only).
5. **Shared trip links** (parent-generated, for family members) show trip progress **without student identity details**. Parents should be told to share them only with trusted family.

## 3. Consent and transparency points to confirm

Before submitting real data, the school should confirm — and record who approved each point — that parents/students have been informed (in the school’s usual admission/annual communication, in plain language) about:

- [ ] Parent login uses the registered mobile number (OTP), and the school will keep that number updated.
- [ ] The child’s class, timetable, attendance, marks/report cards and fee position will be visible to linked parents in the app.
- [ ] For bus students: the RFID card records boarding/alighting, and the bus’s live location is shared with linked parents during trips.
- [ ] Student photo (if supplied) will be displayed in the parent app to linked parents.
- [ ] Health information (if supplied beyond blood group) will be stored and visible as described in §1, for emergency purposes.
- [ ] Authorised pickup persons named by parents may be recorded and used for child-collection verification.
- [ ] Who to contact to correct data, withdraw optional items (e.g. photo/health extras), or ask questions (name/phone from the checklist §1).

Suggested sign-off block (complete in ink or secure copy; do not type secrets here):

```
School: ________________________________________   Academic year: __________
Coordinator (name/phone): ____________________________________________________
Privacy/consent approved by (name/role): ____________________________________
Date: __________________   Signature: ______________________________________
Optional data included:  [ ] Photos   [ ] Health extras beyond blood group   [ ] Pickup persons
Secure transfer method agreed with provider: _________________________________
```

## 4. Handling rules for the completed pack

- Transfer only via the provider-agreed secure channel; never via personal email/cloud drives or messaging apps.
- Limit access to completed files to named staff; school copy stored with the same care as the admission register.
- Do not merge this data with Aadhaar/PAN/bank documents, and never add secret fields (passwords, pairing secrets, bank credentials) to any template.
- Corrections: parents report errors to the office; the office sends an updated file + change note (see rules §1). Key identifiers are corrected server-side by the provider so audit history is preserved.
- Retention/deletion: keep the submitted pack per the school’s record-retention policy; when a child leaves, ask your provider to deactivate the student’s access and retire their card UID (never reissue it).
- If a mobile number changes, treat it as an account-identity change: verify the parent through the office before updating — the mobile number *is* the login.

## 5. Known limits to disclose internally (not parent promises)

- Some record types are only partially visible to parents today (holidays calendar, named stops/ETAs, exam calendar screen). Collect the data as instructed, but parent communications should only promise features marked as available in the checklist.
- Per-child targeting of general notices is limited; categorise notices carefully (Exams / Events & PTM / Holidays / Academic / urgent) so class-specific circulars are not broadcast wider than intended.
- Health data supplied at admission and health data later edited by parents in the app are held in the app’s health record; the school office should decide which is the single source of truth for emergencies and note it for staff.

## 6. Questions for the school’s privacy lead

1. Has parent communication covered the points in §3 for this academic year?
2. Who are the named staff authorised to hold the completed pack?
3. What is the school’s retention period for admission/onboarding records, and the process when a student leaves?
4. Is there a school policy on staff phone numbers being visible to parents (teacher phone is optional in the pack)?
5. Any parent community language needs beyond English for privacy communications?
