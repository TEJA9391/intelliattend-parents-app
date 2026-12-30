# IntelliAttend — Data Collection Rules

These rules apply to all 15 Excel templates. They exist so your files join together correctly and import without corrections. Each Excel file also contains a **README sheet** with column-by-column guidance — follow both.

## 1. File handling

1. Open the template, **delete the grey sample row (row 2)**, and type real data from row 3 downwards.
2. Do not rename, move, delete or add header columns. Do not insert title rows above the headers.
3. One row = one record as described on the file’s README sheet (one student, one link, one period…). Do not combine two records in one cell, except where a column explicitly allows a list (e.g. authorised pickup persons separated by `;`, applicable classes separated by commas).
4. Yellow dropdown cells: **pick from the list**. Typed-in variations (“male”, “M”, “Yes ”) will be rejected or misread.
5. Leave a cell **blank** if you do not have the information. Never invent, guess or copy another child’s value to fill a blank. Blank optional fields are safe; wrong required fields are not.
6. Save as `.xlsx`. Do not send screenshots, PDFs or printed copies as the data submission.
7. Corrections after submission: send the updated file **plus a short note listing what changed**. Never “fix” a key (admission number, roll number, subject code, receipt number, card UID) by editing this pack — report it to your provider; keys are corrected on the server so history stays intact.
8. Send completed files only through the secure channel your provider specifies. Keep the school’s copy access-controlled (see privacy notes).

## 2. Formats (exact)

| Kind of value | Format | Example | Not accepted |
|---|---|---|---|
| Date | `YYYY-MM-DD` | `2014-05-17` | `17/05/2014`, `17-May-14`, dates stored as text in other styles |
| Time | 24-hour `HH:MM` | `09:00`, `15:40` | `9 AM`, `9:00 am` |
| Academic year | `YYYY-YY` everywhere | `2026-27` | `2026-2027`, `2026/27`, `26-27` |
| Phone number | `+91` followed by 10 digits, **no spaces or dashes** | `+919000000002` | `9000000002`, `+91 90000 00002`, `09876543210` |
| Email | `name@domain`, no spaces | `ravi.sample@example.com` | Names without `@`, spaces |
| Money | Plain rupees, numbers only (no commas, no `Rs`, no decimals unless paise-exact) | `35000` | `₹35,000`, `35k` |
| Marks / counts | Whole numbers (or the decimals your scale allows) | `72`, `40` | Percentages with `%`, words |
| Latitude / Longitude | Decimal degrees, e.g. `15.465200` — latitude −90…90, longitude −180…180; **both or neither** | `15.465200`, `78.453500` | `15°27′…`, DMS text, coordinates with only one half filled |
| RFID Card UID | UPPERCASE hex only (`0-9`, `A-F`), exactly as read from the card, including leading `0` | `04AA11BB22` | Lowercase, spaces, shortened/padded versions |
| IDs (admission no., roll no., subject code, receipt no., plate, device UID) | Copied verbatim; treated as text (leading zeros matter) | `SAMPLE001`, `MATH06` | Numbers that lose leading zeros (keep the cell as Text) |

Templates pre-format ID/numeric cells, but if Excel shows `001` becoming `1`, format the column as **Text** before typing.

## 3. Uniqueness — these must never repeat for a different person/thing

| Value | Rule |
|---|---|
| Admission Number | Unique per student, never reused after a student leaves |
| Roll Number | Unique across the school (not just within a class) |
| Parent Mobile Number | One parent row per mobile number — the same number cannot be two different parents. If mother and father share one mobile, use **one** parent row and ask your provider how they want the second parent handled |
| Subject Code | Unique school-wide and **never reused for a different subject**. Codes are treated as school-wide keys — invent codes that cannot clash (e.g. include class level: `MATH06`) |
| Teacher Email | Unique per teacher |
| Receipt Number | Unique per receipt |
| RFID Card UID | One card = one student, forever. A lost card’s UID is retired, never given to another child |
| Bus Device UID | One device UID per bus phone/unit, exactly as configured on the device |
| Class + Section + Academic Year | One row per combination |
| Student + Parent link | Only one link row per parent–student pair |
| Student + Subject + Exam (marks) | Only one marks row per student per subject per exam |
| Route + Stop Sequence | One stop per sequence number on a route |

## 4. Wording consistency (how files join)

The system joins your files on exact words. Use **one spelling** everywhere:

- Class: always `Class 6` (never `Class6`, `6th`, `VI`) · Section: always `A` (never `Section-A` in one file and `A` in another).
- Subject: always the same **code** (`MATH06`) in subjects, mapping, timetable, exam schedule and marks. Names are for humans; codes are the join.
- Route and stop names: identical in `transport_routes_stops.xlsx` and `transport_student_mapping.xlsx`.
- Teacher: use the **email** as the join wherever a teacher column allows it; names are only a check.
- Academic year: identical string `2026-27` in every file that asks for it.

## 5. Conditional rules (required only when…)

- **RFID Card UID:** required when Transport Mode = `Bus`; must be blank when `Day Scholar`/`Own Vehicle`.
- **Route + Pickup Stop:** required when Transport Mode = `Bus`.
- **Stop Latitude/Longitude:** both filled or both blank (blank = stop will not be placed on maps; strongly discouraged).
- **Fees paid fields:** if Status = `Paid`, Amount Paid, Paid Date and Receipt Number are required and Amount Paid should equal Amount Due (or explain partial→`Partial`). If `Due`, leave paid fields blank/0.
- **Marks:** Internal + External must not exceed the subject’s Max Marks; External is required, Internal may be blank if your school has no internal component (then Total = External).
- **Links:** every student should have at least one link row; every parent row should have at least one link row; exactly one `Is Primary Parent = Yes` per student (or none — ask provider).

## 6. Cross-file checks to run before sending

1. **Students count** = rows in `students.xlsx`. Every Admission/Roll in links, marks, fees and transport files exists in `students.xlsx` (no extra students hiding in other files).
2. Every parent mobile in `student_parent_links.xlsx` exists **exactly once** in `parents_guardians.xlsx`, and you have re-verified a sample of numbers by calling them.
3. Every Class+Section used anywhere exists in `classes_sections.xlsx`; every Subject Code used exists in `subjects.xlsx`; every Teacher Email used exists in `teachers.xlsx`.
4. Timetable: no period overlaps another for the same class/section/day; start < end; periods fall inside school hours.
5. Marks: for a sample of 10 students, Internal+External matches your source mark register and does not exceed Max Marks.
6. Fees: for a sample of 10 students, Amount Due − Amount Paid matches the accounts ledger; receipt numbers are unique and sequential gaps are explained.
7. Transport: every `Bus` student has exactly one card UID and one pickup stop; no card UID appears twice; every route in the mapping exists in routes/stops; every bus in `buses_drivers.xlsx` has a driver phone you have test-dialled.
8. Dates: no end date before its start date; no exam/marks rows for dates outside the academic year without a note.
9. Search every file for placeholder leftovers (`Sample`, `example.com`, `90000000`) — there must be none in submitted data.
10. Confirm no passwords, pairing secrets, bank account details, Aadhaar or PAN numbers are present anywhere.

## 7. Dropdown lists (do not type your own)

- **Relationship:** `Father`, `Mother`, `Legal Guardian`, `Relative / Local Guardian`
- **Gender:** `Male`, `Female`, `Other` · **Blood group:** `A+ve, A-ve, B+ve, B-ve, O+ve, O-ve, AB+ve, AB-ve`
- **Transport Mode:** `Bus`, `Day Scholar`, `Own Vehicle`
- **Day:** `Monday`…`Saturday` (Sunday only if applicable) · **Calendar Type:** `Holiday`, `Working Day`, `Exam`, `Event`
- **Fee Status:** `Paid`, `Partial`, `Due`
- **Grade:** use your school’s grading scale (samples: `A1 A2 B1 B2 C1 C2 D E`) — attach the scale definition when you return the pack.

If a needed value is not in a dropdown, **stop and ask your provider** — do not type a variant.

## 8. What happens to your files

Your provider imports these templates into the school’s system, runs the same checks above on the server, and reports back any rows rejected (with reasons) for correction. Nothing in this pack is published to parents until the linked student/parent records pass those checks. Keep the submitted version unchanged in school records so any parent query can be traced to the exact file received.
