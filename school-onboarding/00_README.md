# IntelliAttend Parent App — School Onboarding Pack

**For:** School administrator / office team preparing data for the Parent App.
**What to do:** Work through `01_School_Data_Checklist` (`.md` or `.docx`), fill the 15 Excel templates, and follow `02_Data_Collection_Rules`. Return the completed pack to your IntelliAttend IT provider through the secure channel they specify — **do not email student data to a personal inbox, and never write passwords or pairing secrets into these sheets.**

Every example in this pack uses obviously fake data (names like “Asha Sample”, phone numbers ending `…0001`, `example.com` emails). Delete the sample row in each Excel file before you add real data.

## Files in this pack

| File | Who uses it | Purpose |
|---|---|---|
| `00_README.md` | School office | This index |
| `01_School_Data_Checklist.md` / `.docx` / `.pdf` | School administrator | Every item to collect, grouped by feature, marked Required or Optional, with why / example / who usually has it |
| `Required_Information_from_School.pdf` | School office | Complete field-by-field list split into Mandatory (62), Essential (34), Optional (44), plus mandatory confirmations — use this to check nothing is missing |
| `02_Data_Collection_Rules.md` | School office + IT provider | Formats, uniqueness rules, and cross-file checks so data imports cleanly |
| `03_Privacy_and_Consent_Notes.md` | School leadership / DPO | What data is collected, who sees it, consent points, and sign-off areas |
| `students.xlsx` | Office | Master student list |
| `parents_guardians.xlsx` | Office | Parent/guardian accounts (mobile number = login) |
| `student_parent_links.xlsx` | Office | Which parent belongs to which student |
| `classes_sections.xlsx` | Office | Classes, sections, class teachers |
| `subjects.xlsx` | Office / examinations | Subject catalogue with codes |
| `teachers.xlsx` | Office | Teacher/staff records |
| `teacher_class_subject_mapping.xlsx` | Office | Who teaches what, to which class/section |
| `timetable.xlsx` | Office | Weekly period timetable |
| `exam_schedule.xlsx` | Examinations | Exam dates per subject/class |
| `marks_report_cards.xlsx` | Examinations | Marks per student per subject (totals auto-calculated) |
| `holidays_calendar.xlsx` | Office | Holidays, working days, events |
| `transport_routes_stops.xlsx` | Transport in-charge | Bus routes and stop order with map coordinates |
| `transport_student_mapping.xlsx` | Transport in-charge | Student → route/stop, and RFID card per bus student |
| `buses_drivers.xlsx` | Transport in-charge | Buses, drivers, attendants, device IDs (no secrets in this sheet) |
| `fees.xlsx` | Accounts | Fee heads, dues, payments, receipts |
| `DEV_MAPPING_INTERNAL.md` | IT provider (internal) | How each item maps into the system — **not for circulation to parents** |
| `GAPS_AND_QUESTIONS.md` | School + IT provider | Known limitations that need a decision before launch, and questions to answer |
| `VALIDATION_REPORT.md` | IT provider / school office | Checks performed on the templates, and what was **not** verified |

## Required vs Optional — summary

**Required to launch** (the app cannot work without these):

- Students (admission number, roll number, name, date of birth, class, section, academic year)
- Parents/guardians (full name, relationship, mobile number) **and** student↔parent links
- Classes/sections for the current academic year
- Subjects with unique codes; teachers who appear in the app; teacher↔class/subject mapping (needed for “Class Teacher” and subject-teacher names)
- Weekly timetable if parents should see class schedules
- Exam schedule + marks if report cards should be shown
- Fees data if the Fees screen should be shown (fee heads, amounts, paid status, receipt numbers for paid rows)
- For transport: routes/stops, student↔route/stop mapping **including RFID Card UID for every bus student**, and one bus/driver row per bus with its Device UID

**Optional** (blank is acceptable; never invent values to fill a blank):

- Student photo file name, personal email/phone, permanent address, blood group, gender
- Parent alternate mobile, email (recommended), occupation, city, emergency contact, authorised pickup persons
- Teacher phone/designation/department, room numbers, capacities
- Class average in marks, remarks, passing marks, half-day flags, stop landmarks
- Health information beyond blood group (only if already collected at admission — see checklist §13 and the privacy notes)

**Collected during the year, not at onboarding:** daily attendance (marked by teachers), homework/diary entries (by teachers), notices/circulars (by the office). The checklist explains who supplies these and when.

## Important notes before you start

1. **Mobile number accuracy is critical.** Parents log in with an OTP sent to the mobile number in `parents_guardians.xlsx`. A wrong digit means that parent cannot log in. The link sheet joins parents to students using this number — it must match exactly.
2. **One wording everywhere.** Write the class the same way in every file (`Class 6`, not `Class6` in one file and `6th Class` in another). The system joins files on exact words and numbers.
3. **○ Never reuse an ID.** Admission numbers, roll numbers, subject codes, receipt numbers and RFID card UIDs belong to one student/subject/receipt/card only, forever.
4. **Some features are still being finished on our side** (for example, named bus stops and ETAs inside the app, and the parent view of holidays). These are listed honestly in `GAPS_AND_QUESTIONS.md`. Collect the data now as instructed — it is needed operationally and will be used as those features complete — but please do not promise parents features marked “not yet shown in app” in the checklist.
5. **No real student data belongs in the sample rows of this pack.** Send completed files only through the secure route your provider gives you.

> Internal build scripts (`_build_templates.py`, `_build_docx.py`, `_build_pdf.py`, `_build_required_pdf.py`, `_validate_templates.py`) sit alongside these documents so the provider can regenerate the templates — they are not part of the school’s return.

## How to return the pack

1. Fill all 15 templates; delete each grey sample row (row 2).
2. Run the cross-file checks in `02_Data_Collection_Rules.md` (§6).
3. Complete the consent/sign-off areas in `03_Privacy_and_Consent_Notes.md`.
4. Answer the school questions in `GAPS_AND_QUESTIONS.md` that are addressed to the school.
5. Send to your IT provider and keep one copy with the school office. Corrections later should be sent as updated files with a note of what changed — never edit a student’s admission number, roll number, subject code or card UID to “fix” a mistake; ask the provider to correct the key instead.
