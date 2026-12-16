# IntelliAttend Parent App — School Data Checklist

**Plain-language checklist for the school office.** Items are grouped by feature. **Required** = the Parent App cannot work for that feature without it. **Optional** = useful, but leave blank if you do not have it — never invent a value. Examples use fake “Sample” data. The Excel file to fill is named at the start of each section; full format rules are in `02_Data_Collection_Rules.md`.

> Please use the **same words** for a class, subject or route in every file (for example always `Class 6`, always `MATH06`). The system matches files to each other on exact spelling.

---

## 1. School basics (answers, not a template)

Tell your IT provider these once. They are needed to set the school up correctly.

| Item | Required / Optional | Why it is needed | Example | Who usually has it |
|---|---|---|---|---|
| School legal name and display name | **Required** | Identifies the school on accounts, receipts and notices | Display: “Sample Public School” | Office / trust records |
| Academic year being launched | **Required** | Every template uses this year (format `2026-27`) | `2026-27` | Office |
| Working days | **Required** | Timetable and attendance depend on which days school runs | Monday–Saturday | Office |
| School day timings and break times | **Required** if timetable is supplied | Period start/end times must match the real bell schedule | 09:00–15:40, lunch 12:30–13:10 | Office / timetable in-charge |
| Terms in the year (names and approximate months) | **Required** | Fees and report cards are organised by term | Term 1 (Jun–Sep), Term 2 (Oct–Jan) | Office |
| Office phone and email shown to parents | **Required** | Parents use these for help; shown in the app’s support contacts | +91 9000000000, office@example.com | Office |
| Grievance/contact person for data questions | **Required** | Parents must know who to contact about their child’s data | Name + office phone | Principal’s office |
| School logo file (if rebranding is agreed) | Optional | App branding. Note: the current app build shows the IntelliAttend logo/name — a rebrand is a provider-side change, so confirm before promising it | `logo.png` | Office |

**Not yet shown in app:** none of the above is blocked — but school name/logo inside the current Parent App are fixed placeholders, so confirm branding expectations with your provider (see `GAPS_AND_QUESTIONS.md`, G1).

## 2. Students — `students.xlsx`

One row per student. This is the master list parents’ screens are built from.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Admission Number | **Required** | The school’s unique ID for the child; used to join every other file | `ADM-2026-001` | Admission register |
| Roll Number | **Required** | Shown in the app; must be unique school-wide; never reuse | `SAMPLE001` | Class registers |
| Full Name (name + surname) | **Required** | Shown on the child’s card, report card and ID | Asha Sample | Admission register |
| Date of Birth (`YYYY-MM-DD`) | **Required** | Part of the student record | `2014-05-17` | Admission form |
| Class (e.g. `Class 6`) | **Required** | Shown everywhere; joins to classes sheet | `Class 6` | Office |
| Section (e.g. `A`) | **Required** | Shown everywhere; joins to classes sheet | `A` | Office |
| Academic Year (`2026-27`) | **Required** | Keeps records in the right year | `2026-27` | Office |
| Gender | Optional | Student record completeness | `Female` | Admission form |
| Blood Group (`B+ve` style) | Optional | Shown on the child’s emergency/ID card back | `B+ve` | Admission/health form |
| Personal Email / Student Phone (`+91` + 10 digits) | Optional | Only if the school issues them | `asha.sample@example.com` | Office |
| Permanent Address (one line) | Optional | Student record | `12 Sample Street, Sample Town` | Admission form |
| Photo File Name | Optional | Links the supplied photo (see §14) | `photos/ADM-2026-001.jpg` | Office |
| Transport Mode (school-side note) | Optional | Office reference only | `Bus` | Transport in-charge |

## 3. Parents and guardians — `parents_guardians.xlsx` + `student_parent_links.xlsx`

Parents log in to the Parent App with an OTP sent to their mobile number. **A wrong digit = a locked-out parent.** A parent with two children appears **once** in the parents file and twice on the links file (once per child). A child may have a father row and a mother row on the links file.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Parent Full Name (name + surname) | **Required** | Must match what the parent types at first login | Ravi Sample | Admission form |
| Relationship (`Father`, `Mother`, `Legal Guardian`, `Relative / Local Guardian`) | **Required** | Shown on the parent’s profile; the app only offers these four | `Father` | Admission form |
| Mobile Number (`+91` + 10 digits, no spaces) | **Required** | **Login identity** — OTP is sent here; links join on this number | `+919000000002` | Admission form |
| Email | Optional (recommended) | Receipts and account help | `ravi.sample@example.com` | Admission form |
| Alternate Mobile | Optional | Office use | `+919000000003` | Admission form |
| Occupation | Optional | Admission record | `Teacher` | Admission form |
| City | Optional | Parent profile | `Sample Town` | Admission form |
| Emergency Contact Name + Phone | Optional | Shown for emergencies | `Sita Sample`, `+919000000004` | Parent |
| Authorised Pickup Persons | Optional | Who may collect the child (name, phone, relation; separate people with `;`) | `Sita Sample (+919000000004) - Grandmother` | Parent / office |

**Links file (`student_parent_links.xlsx`):**

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Student Admission Number + Roll Number | **Required** | Must match the students file exactly | `ADM-2026-001`, `SAMPLE001` | Office (copy from students file) |
| Parent Mobile Number | **Required** | Must match the parents file exactly | `+919000000002` | Office (copy from parents file) |
| Relationship to Student | **Required** | Father/mother row per child | `Father` | Office |
| Is Primary Parent (`Yes`/`No`) | Optional | Marks the main parent account for the child (only one `Yes` per child) | `Yes` | Office |

> Without a link row, that parent simply cannot see that child in the app. Please double-check siblings: every child of the same parent needs their own link row.

## 4. Classes, sections, subjects and teachers

Files: `classes_sections.xlsx`, `subjects.xlsx`, `teachers.xlsx`, `teacher_class_subject_mapping.xlsx`.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Class Level + Section + Academic Year (one row per section) | **Required** | Defines every class/section parents can belong to | `Class 6`, `A`, `2026-27` | Office |
| Class Teacher Name + Email | Optional (strongly recommended) | “Class Teacher” name parents see and may call | Meena Sample | Office |
| Room Number, Strength/Capacity, Term label | Optional | Reference info | `Room 12`, `40` | Office |
| Subject Code (unique forever, e.g. `MATH06`) | **Required** | Joins subjects to timetable, exams and marks | `MATH06` | Office / examinations |
| Subject Name (+ short name) | **Required** | Shown to parents | `Mathematics` | Examinations |
| Max / Internal / External marks (defaults 100 / 20 / 80) | Optional | Report-card display | `100`, `20`, `80` | Examinations |
| Teacher Full Name + Email | **Required** for teachers shown in the app | Login/identity for staff; email must be unique | `meena.sample@school.example` | Office |
| Employee ID | Optional | Staff ID if you use one | `TCH-001` | Office |
| Teacher Phone (format `+91` + 10 digits) | Optional | Parents may tap-to-call the class teacher | `+919000000005` | Teacher |
| Designation / Department / Subjects Taught | Optional | Staff directory info | `Class Teacher` | Office |
| Mapping: Teacher + Subject + Class + Section + Year | **Required** | Powers class-teacher and subject-teacher names | Meena, `MATH06`, `Class 6`, `A` | Office |
| Mapping: Is Class Teacher (`Yes` only once per section) | Optional (recommended) | Marks the one main class teacher | `Yes` | Office |

## 5. Timetable — `timetable.xlsx`

One row per period. Times in 24-hour `HH:MM`. Days Monday–Saturday (add Sunday rows only if the school really works Sundays).

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Class + Section + Day + Period Number | **Required** | Places the period in the week | `Class 6`, `A`, `Monday`, `1` | Timetable in-charge |
| Subject Code | **Required** | Must match the subjects file | `MATH06` | Timetable in-charge |
| Start Time + End Time | **Required** | Shown to parents exactly as written | `09:00`–`09:45` | Bell schedule |
| Teacher Email (preferred) or Name | Optional (recommended) | Shows who takes the period | `meena.sample@school.example` | Timetable in-charge |
| Room Number | Optional | Room changes/activity periods | `Room 12` | Timetable in-charge |

Breaks: do not add break rows unless your provider asks — include breaks only as timetable gaps between periods, as agreed.

## 6. Attendance (daily process, plus opening position)

Attendance is **marked every day by teachers** in the system — it is not a one-time upload. Parents see an overall percentage and per-subject attended/total counts.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Who marks attendance daily, per class/section | **Required** (process answer) | Percentages are wrong if marking lapses | Class teacher, by 09:30 | Principal/office |
| Attendance rule (e.g. 75% needed) | Confirm amount | The app currently displays a fixed 75% line — tell your provider if your rule differs | “75% required” | Office policy |
| Opening attended/total counts **only if launching mid-year** | Required if mid-year launch |otherwise parents see 0% until enough days are marked | Attended 42 / Total 45 | Registers (mid-year only) |

## 7. Exams, marks and report cards — `exam_schedule.xlsx` + `marks_report_cards.xlsx`

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Exam Name + Class/Section + Subject + Date + Max Marks | **Required** for report cards | Defines each paper | `Term 1 Assessment`, `2026-07-15`, `100` | Examinations |
| Start/End Time, Passing Marks, Exam Type | Optional | Schedule detail | `09:00`–`12:00`, `33` | Examinations |
| Per student per subject: Internal Marks + External Marks | **Required** | Total is calculated automatically; these two numbers are what the office enters | Internal `18` + External `72` = Total `90` | Subject teachers |
| Grade (from your grading scale) | Optional | Shown on report card; attach your grading scale (A1…E samples in the file) | `A1` | Examinations |
| Class Average, Remarks | Optional | Extra report-card context | `78`, “Good progress” | Examinations |
| Who approves marks before parents see them | **Required** (process answer) | Prevents drafts reaching parents | “Principal approves” | Office |

**Not yet shown in app:** a separate exam-calendar screen for parents does not exist today — exam dates reach parents through report-card information and notices. The schedule file above is still required so marks join correctly.

## 8. Leave (categories and approvals)

Parents apply for leave from the app using five fixed categories: *Medical Leave, Academic On-Duty (OD), Family Event / Function, Special Leave, Emergency Leave*. The office approves in the system.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Confirm the five app categories fit your school (or note your categories) | **Required** (answer) | Parents can only pick these five today | “Fits” / mapping note | Office |
| Who approves leave, per class | **Required** (process answer) | Requests must not sit unattended | Class teacher | Office |
| Your leave quotas/rules (if any) | Optional info | Currently enforced quotas are fixed on our side; tell us yours so we can advise | “CL 5/year” | Office policy |

## 9. Holidays, calendar and notices — `holidays_calendar.xlsx`

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Date From / Date To + Name + Type (`Holiday`, `Working Day`, `Exam`, `Event`) | **Required** for a complete calendar | Defines closures and special working days for the year | `2026-08-15`, “Independence Day”, `Holiday` | Office |
| Follows Day (only for a working day run to a different weekday’s timetable) | Optional | Lets attendance/timetable follow the right day | `Friday` | Office |
| Half Day flag + Notes | Optional | Half-day closures | `No` | Office |
| Who issues notices/circulars, and categories used | **Required** (process answer) | Notices reach parents by category: Exams, Events & PTM, Holidays, Academic, plus urgent | Office clerk | Office |

**Not yet shown in app:** there is no parent calendar screen today; holidays reach parents as notices. Supply the calendar file now — it is required for correct working-day records and will feed the parent view when released.

## 10. Fees — `fees.xlsx`

Money is entered as plain numbers in rupees (no commas, no “Rs”). One row per fee head per student per term.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Student Admission/Roll + Fee Head + Academic Year | **Required** | Joins the fee to the student | `Tuition Fee`, `2026-27` | Accounts |
| Amount Due (INR) | **Required** | What is owed for that head/term | `35000` | Accounts |
| Amount Paid (INR), Paid Date, Status (`Paid`/`Partial`/`Due`) | **Required** to reflect reality | Drives the parent’s dues screen; status picks itself from your Paid/Due amounts — keep them consistent | Paid `35000` → `Paid` | Accounts |
| Receipt Number | **Required if paid** | Unique per receipt; shown/downloaded by parents | `REC-2026-001` | Accounts |
| Transaction ID / Reference, Due Date, Term | Optional (recommended) | Payment proof and reminders context | `TXN-SAMPLE-001` | Accounts/bank |

Tell accounts: discounts/concessions need a provider-side adjustment entry — do not create negative dues. Confirm who issues receipts so numbers never duplicate.

## 11. Transport and RFID — `transport_routes_stops.xlsx`, `transport_student_mapping.xlsx`, `buses_drivers.xlsx`

Live bus tracking works like this: the student taps their RFID card on the bus device; the device sends the tap and the bus’s live location to the server; linked parents then see their child’s bus. **The card UID→student binding and device→bus binding are therefore safety-critical data.** Never guess or “correct” a card UID — copy it exactly (UPPERCASE hex, preserve any leading `0`).

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Route Number/Name + Stop Sequence + Stop Name | **Required** for bus routes | Defines each route and stop order | `Route 1 - Morning`, `1`, `Sample Nagar Bus Stop` | Transport in-charge |
| Stop Latitude + Longitude (both or neither) | **Required** for map picking — strongly recommended | Lets the system place stops on the map. How to get them: open the stop in any maps app → Share → copy the coordinates | `15.465200`, `78.453500` | Transport in-charge (phone maps app) |
| Pickup / Drop Times, Landmark | Optional | Driver/parent reference | `07:15` | Transport in-charge |
| Student → Transport Mode (`Bus` / `Day Scholar` / `Own Vehicle`) | **Required** for every student in this file | Decides who should/shouldn’t appear in live tracking | `Bus` | Transport in-charge |
| Route + Pickup Stop (+ times) | **Required if Bus** | The child’s boarding point | `Route 1 - Morning` | Transport in-charge |
| **RFID Card UID** | **Required if Bus** (blank for Day Scholar) | The exact UID from the child’s card; one card = one child, forever | `04AA11BB22` | Read from card via provider’s tool/student card stock |
| Bus Number/Label + Device UID | **Required** per bus | Device UID is the ID configured on that bus’s phone/unit — exact spelling, given by your IT provider (do not invent IDs) | `Bus #1`, `BUS-NFC-01` | IT provider + transport in-charge |
| Driver Name + Driver Phone | **Required** per bus | Reachable driver; phone in `+91` format | `D. Sample`, `+919000000006` | Transport in-charge |
| Vehicle Plate Number, Attendant Name/Phone, Route Assigned, Capacity | Optional (plate recommended) | Fleet record | `TS00AA0001` | Transport in-charge |

**Security:** the bus pairing secret must **never** be written in `buses_drivers.xlsx` or sent by email. Your provider provisions secrets per device separately.

**Not yet shown in app:** named stops list, ETAs and route maps inside the Parent App are still being completed — today parents see the live bus on a map, boarding/alighting events and trip statistics. Collect stops/coordinates now; do not promise parents a stops timetable yet.

## 12. Photos and documents

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Student photo per child (one file each) | Optional (recommended) | Shown on child card/ID instead of a placeholder illustration | File named same as Photo File Name in `students.xlsx` | Office/photographer |
| Photo consent confirmation | **Required** if photos supplied | See privacy notes — confirm consent covers in-app display | Signed consent process | Office |
| Fee receipts / report cards | Generated by system | Parents download PDFs generated from fees/marks data — no upload needed | — | Accounts/examinations |
| Homework/diary and circulars during term | Ongoing | Teachers/office add these in-term; not part of this one-time pack | — | Teachers/office |

Photo guidance: clear front-facing photo, JPG, named by Admission Number (matches `students.xlsx`). Do not send class-group photos or photos of other children.

## 13. Health information (sensitive — optional)

Parents can view/edit health details in the app, and the school admission form often already holds some of this. Supply **only** what you already collect at admission and are permitted to share (see privacy notes). Fields parents can see include blood group (also in `students.xlsx`), allergies, ongoing conditions, daily medicines, doctor name/phone, preferred hospital, emergency contact, height/weight and dietary needs.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Blood Group | Optional (in `students.xlsx`) | Emergency card display | `B+ve` | Admission/health form |
| Allergies / conditions / medicines / doctor / hospital / emergency contact | Optional | Emergency readiness | “Peanut allergy” | Admission/health form |
| Confirmation that sharing is covered by consent/policy | **Required if supplied** | Health data is sensitive | Administrator sign-off | Principal/DPO |

## 14. Support contacts shown in the app

Parents see tap-to-call support numbers. Supply current, monitored numbers only.

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| Office/academic helpdesk title + phone | **Required** | First port of call for parents | `Academic Office Helpdesk`, `+91 9000000000` | Office |
| Health centre / emergency number | Optional (recommended) | Urgent parent contact | `Student Health Centre` | Office |
| Email support address | Optional | Written queries | `office@example.com` | Office |

## 15. Languages

**Confirm with your provider before launch:** the current Parent App interface is in English only, and chat translation is not yet available to parents. If your parent community needs another language at launch, raise it now — do not write translated expectations into the data files.

## 16. People and sign-off

| Item | Required / Optional | Why | Example | Who usually has it |
|---|---|---|---|---|
| School coordinator name + phone/email | **Required** | Single point of contact for corrections | Office administrator | Principal |
| Accounts contact for fees queries | **Required** if fees shown | Receipt/fee corrections | Accounts head | Office |
| Transport contact for bus queries | **Required** if transport shown | Card/bus corrections | Transport in-charge | Office |
| Privacy/consent sign-off (file 03) | **Required** | Confirms lawful collection and sharing | Signed section in privacy notes | Principal/DPO |

---

### Administrator’s final check before sending

- [ ] Sample rows deleted from every Excel file; headers untouched.
- [ ] Every parent mobile number double-verified (OTP login depends on it); link file joins copied exactly from students/parents files; siblings each have a link row.
- [ ] Class/subject/route wording identical across all files; subject codes, admission/roll numbers, receipt numbers and card UIDs unique and never reused.
- [ ] Bus students all have an RFID Card UID; day scholars are marked Day Scholar with card blank.
- [ ] No pairing secrets, passwords, bank details or Aadhaar/PAN numbers anywhere in the pack.
- [ ] Questions in `GAPS_AND_QUESTIONS.md` addressed to the school have been answered.
- [ ] Files sent only via the provider’s secure channel.
