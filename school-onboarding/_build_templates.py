"""Internal generator for school onboarding Excel templates.

Run with the server venv python (has openpyxl):
  C:\Dev\IntelliAttend\Intelliattend-server\.venv-win\Scripts\python.exe \
    school-onboarding\_build_templates.py

All sample data is obviously fake (SAMPLE names, example phones/emails).
"""

from __future__ import annotations

from datetime import date, datetime, time
from pathlib import Path

from openpyxl import Workbook
from openpyxl.comments import Comment
from openpyxl.formatting.rule import CellIsRule
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.worksheet.datavalidation import DataValidation

OUT = Path(__file__).parent
FILL = PatternFill("solid", fgColor="334155")
FONT = Font(bold=True, color="FFFFFF", size=11)
SAMPLE_FONT = Font(italic=True, color="64748B")
TITLE_FONT = Font(bold=True, size=14)

# columns: (header, required, example, note, dropdown_or_None, width, number_format)
def C(header, required, example, note, dropdown=None, width=20, fmt=None):
    return {
        "header": header,
        "required": required,
        "example": example,
        "note": note,
        "dropdown": dropdown,
        "width": width,
        "fmt": fmt,
    }

GENDERS = ["Male", "Female", "Other"]
BLOOD = ["A+ve", "A-ve", "B+ve", "B-ve", "O+ve", "O-ve", "AB+ve", "AB-ve"]
YESNO = ["Yes", "No"]
DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
GRADES = ["A1", "A2", "B1", "B2", "C1", "C2", "D", "E"]
DATEFMT = "yyyy-mm-dd"
TIMEFMT = "hh:mm"

DATASETS = [
    (
        "students.xlsx",
        "Students",
        "One row per student. This is the master student list the Parent app reads (name, class, section, roll number).",
        [
            C("Admission Number", True, "ADM-2026-001", "Your school's unique admission number. Never repeated for two students.", width=18, fmt="@"),
            C("Roll Number", True, "SAMPLE001", "Class roll number shown in the app. Must be unique across the school.", width=15, fmt="@"),
            C("Full Name", True, "Asha Sample", "Student name exactly as in school records (first name + surname).", width=22),
            C("Date of Birth", True, "2014-05-17", "YYYY-MM-DD format.", width=14, fmt=DATEFMT),
            C("Gender", False, "Female", "Optional. Pick from the list.", GENDERS, 12),
            C("Blood Group", False, "B+ve", "Optional. Pick from the list (format like B+ve).", BLOOD, 13),
            C("Class", True, "Class 6", "e.g. Class 6, Class 10. Use the same wording for every row.", width=13),
            C("Section", True, "A", "e.g. A, B, C.", width=11),
            C("Academic Year", True, "2026-27", "Format YYYY-YY, e.g. 2026-27. Same format everywhere in all files.", width=15, fmt="@"),
            C("Personal Email", False, "asha.sample@example.com", "Optional. Student email if the school issues one.", width=26),
            C("Student Phone", False, "+91 9000000001", "Optional. Format: +91 then 10 digits, no spaces (see README).", width=18, fmt="@"),
            C("Permanent Address", False, "12 Sample Street, Sample Town", "Optional, one line is enough.", width=34),
            C("Photo File Name", False, "photos/ADM-2026-001.jpg", "Optional. Name of the student's photo file if you supply photos separately. Leave blank if not supplying photos.", width=24),
            C("Transport Mode", False, "Bus", "Optional school-side info (not shown to parents today).", ["Bus", "Day Scholar", "Own"], 15),
        ],
    ),
    (
        "parents_guardians.xlsx",
        "ParentsGuardians",
        "One row per parent/guardian who will use the Parent app. A parent with two children appears ONCE here and is linked on the links sheet. Mobile number is the login identity — accuracy matters (OTP is sent to it).",
        [
            C("Parent Full Name", True, "Ravi Sample", "Name + surname, exactly as the parent will type it at first login.", width=22),
            C("Relationship", True, "Father", "Parent's relation to the child. Pick from the list.", ["Father", "Mother", "Legal Guardian", "Relative / Local Guardian"], 22),
            C("Mobile Number", True, "+919000000002", "Login number. Format: +91 then 10 digits, NO spaces. OTP is sent here.", width=18, fmt="@"),
            C("Alternate Mobile", False, "+919000000003", "Optional second number (for school office use).", width=18, fmt="@"),
            C("Email", False, "ravi.sample@example.com", "Optional but recommended (receipts, password help).", width=26),
            C("Occupation", False, "Teacher", "Optional.", width=18),
            C("City", False, "Sample Town", "Optional.", width=16),
            C("Emergency Contact Name", False, "Sita Sample", "Optional. Person to call in an emergency.", width=22),
            C("Emergency Phone", False, "+919000000004", "Format: +91 then 10 digits, no spaces.", width=18, fmt="@"),
            C("Authorized Pickup Persons", False, "Sita Sample (+919000000004) - Grandmother", "Optional. Other people allowed to pick up the child: name, phone and relation, separated by semicolons if more than one.", width=40),
        ],
    ),
    (
        "student_parent_links.xlsx",
        "StudentParentLinks",
        "Which parent belongs to which student. One row per parent-student link. A student can have a father row and a mother row; a parent with siblings gets one row per child. Without a link here, the parent cannot see that child in the app.",
        [
            C("Student Admission Number", True, "ADM-2026-001", "Must match the students sheet exactly.", width=24, fmt="@"),
            C("Student Roll Number", True, "SAMPLE001", "Must match the students sheet exactly.", width=18, fmt="@"),
            C("Parent Mobile Number", True, "+919000000002", "Must match the parents sheet exactly.", width=20, fmt="@"),
            C("Relationship to Student", True, "Father", "Pick from the list.", ["Father", "Mother", "Legal Guardian", "Relative / Local Guardian"], 22),
            C("Is Primary Parent", False, "Yes", "Yes = main parent account for this child (only one per child).", YESNO, 16),
        ],
    ),
    (
        "classes_sections.xlsx",
        "ClassesSections",
        "Every class and section in the school for this academic year, with its class teacher.",
        [
            C("Class Level", True, "Class 6", "e.g. Class 1 ... Class 12. Same wording everywhere.", width=14),
            C("Section", True, "A", "e.g. A, B, C.", width=11),
            C("Academic Year", True, "2026-27", "Format YYYY-YY.", width=15, fmt="@"),
            C("Term / Semester", False, "Term 1", "Optional (Term 1, Sem 1...). Use one style school-wide.", width=16),
            C("Class Teacher Name", False, "Meena Sample", "Optional but strongly recommended (shown to parents).", width=22),
            C("Class Teacher Email", False, "meena.sample@school.example", "Email of the class teacher (must match teachers sheet).", width=30),
            C("Room Number", False, "Room 12", "Optional.", width=14),
            C("Strength / Capacity", False, "40", "Optional. Expected number of students.", width=18, fmt="0"),
        ],
    ),
    (
        "subjects.xlsx",
        "Subjects",
        "Subject catalogue, one row per subject. Subject codes must be unique across the whole school and never reused for a different subject.",
        [
            C("Subject Code", True, "MATH06", "Short unique code you invent once (letters/numbers). Never reuse it for another subject.", width=16, fmt="@"),
            C("Subject Name", True, "Mathematics", "Full subject name shown to parents.", width=22),
            C("Short Name", False, "Maths", "Optional short display name.", width=16),
            C("Applicable Classes", False, "Class 6, Class 7", "Optional. Classes that study this subject, comma separated.", width=28),
            C("Max Marks", False, "100", "Optional. Exam full marks (default 100).", width=12, fmt="0"),
            C("Internal Max Marks", False, "20", "Optional. Internal assessment part of the 100.", width=18, fmt="0"),
            C("External Max Marks", False, "80", "Optional. Exam part of the 100.", width=18, fmt="0"),
        ],
    ),
    (
        "teachers.xlsx",
        "Teachers",
        "One row per teacher/staff member who appears in the Parent app (class teachers, subject teachers).",
        [
            C("Employee ID", False, "TCH-001", "Optional. Your staff ID. If blank, email part is used instead.", width=15, fmt="@"),
            C("Full Name", True, "Meena Sample", "Name + surname.", width=22),
            C("Email", True, "meena.sample@school.example", "Login email. Format: name@domain, no spaces. Must be unique.", width=32),
            C("Phone", False, "+919000000005", "Format: +91 then 10 digits, no spaces.", width=18, fmt="@"),
            C("Designation", False, "Class Teacher", "Optional (e.g. Class Teacher, Vice Principal). Free text.", width=20),
            C("Department / Assigned Classes", False, "Class 6", "Optional. Classes/department this teacher belongs to.", width=28),
            C("Subjects Taught", False, "Mathematics (MATH06)", "Optional. Subjects this teacher teaches.", width=30),
        ],
    ),
    (
        "teacher_class_subject_mapping.xlsx",
        "TeacherMapping",
        "Which teacher teaches which subject to which class/section. This powers 'Class Teacher' and subject-teacher names in the Parent app. One row per teacher-subject-class combination; mark the class teacher with Is Class Teacher = Yes (one per section).",
        [
            C("Teacher Email", True, "meena.sample@school.example", "Must match the teachers sheet.", width=32),
            C("Teacher Name", False, "Meena Sample", "For checking only (email is the key).", width=22),
            C("Subject Code", True, "MATH06", "Must match the subjects sheet.", width=15, fmt="@"),
            C("Class", True, "Class 6", "Must match classes sheet.", width=12),
            C("Section", True, "A", "Must match classes sheet.", width=11),
            C("Academic Year", True, "2026-27", "Format YYYY-YY.", width=15, fmt="@"),
            C("Term / Semester", False, "Term 1", "Optional.", width=16),
            C("Is Class Teacher", False, "Yes", "Yes for the one main class teacher of the section.", YESNO, 16),
            C("Room Number", False, "Room 12", "Optional.", width=14),
        ],
    ),
    (
        "timetable.xlsx",
        "Timetable",
        "Weekly timetable: one row per period. Day names Monday-Saturday (Sunday only if school works Sundays).",
        [
            C("Class", True, "Class 6", "Must match classes sheet.", width=12),
            C("Section", True, "A", "Must match classes sheet.", width=11),
            C("Day", True, "Monday", "Pick from the list.", DAYS, 12),
            C("Period Number", True, "1", "1st period = 1, 2nd = 2, and so on.", width=14, fmt="0"),
            C("Subject Code", True, "MATH06", "Must match the subjects sheet.", width=15, fmt="@"),
            C("Subject Name", False, "Mathematics", "For checking (code is the key).", width=20),
            C("Start Time", True, "09:00", "24-hour HH:MM, e.g. 09:00.", width=12, fmt=TIMEFMT),
            C("End Time", True, "09:45", "24-hour HH:MM, after start time.", width=12, fmt=TIMEFMT),
            C("Teacher Email", False, "meena.sample@school.example", "Preferable. Must match teachers sheet.", width=32),
            C("Teacher Name", False, "Meena Sample", "For checking (email is preferred).", width=22),
            C("Room Number", False, "Room 12", "Optional.", width=14),
        ],
    ),
    (
        "exam_schedule.xlsx",
        "ExamSchedule",
        "One row per exam sitting (subject x class/section).",
        [
            C("Exam Name", True, "Term 1 Assessment", "e.g. Unit Test 1, Term 1 Assessment, Annual Exam.", width=24),
            C("Exam Type", False, "Summative", "Optional (e.g. Formative, Summative, Unit Test).", width=16),
            C("Class", True, "Class 6", "Must match classes sheet.", width=12),
            C("Section", False, "A", "Leave blank if whole class together.", width=11),
            C("Subject Code", True, "MATH06", "Must match the subjects sheet.", width=15, fmt="@"),
            C("Subject Name", False, "Mathematics", "For checking (code is the key).", width=20),
            C("Exam Date", True, "2026-07-15", "YYYY-MM-DD format.", width=13, fmt=DATEFMT),
            C("Start Time", False, "09:00", "HH:MM (24-hour). Optional.", width=12, fmt=TIMEFMT),
            C("End Time", False, "12:00", "HH:MM (24-hour). Optional.", width=12, fmt=TIMEFMT),
            C("Max Marks", True, "100", "Full marks for this paper.", width=12, fmt="0"),
            C("Passing Marks", False, "33", "Optional. Minimum pass marks.", width=14, fmt="0"),
        ],
    ),
    (
        "marks_report_cards.xlsx",
        "MarksReportCards",
        "One row per student per exam subject. Internal + External = Total (column is auto-calculated). Grade must match your school grading scale (samples use A1 best ... E).",
        [
            C("Student Admission Number", True, "ADM-2026-001", "Must match the students sheet.", width=24, fmt="@"),
            C("Student Roll Number", True, "SAMPLE001", "Must match the students sheet.", width=18, fmt="@"),
            C("Student Name", False, "Asha Sample", "For checking only.", width=22),
            C("Exam Name", True, "Term 1 Assessment", "Must match exam_schedule sheet.", width=24),
            C("Subject Code", True, "MATH06", "Must match the subjects sheet.", width=15, fmt="@"),
            C("Internal Marks", False, "18", "Optional. Internal assessment marks obtained.", width=15, fmt="0"),
            C("External Marks", True, "72", "Theory/exam marks obtained.", width=15, fmt="0"),
            C("Total Marks", False, None, "Auto-calculated = Internal + External. Do not type here.", width=13, fmt="0"),
            C("Grade", False, "A1", "Pick from your grading scale list.", GRADES, 11),
            C("Class Average", False, "78", "Optional. Class average for this subject (for info).", width=14, fmt="0"),
            C("Remarks", False, "Good progress", "Optional teacher remark, max ~200 characters.", width=28),
        ],
    ),
    (
        "holidays_calendar.xlsx",
        "HolidaysCalendar",
        "Holidays, working days (e.g. Saturday working day), exams and events for the year. One row per date or date range.",
        [
            C("Date From", True, "2026-08-15", "YYYY-MM-DD. First date of the holiday/event.", width=13, fmt=DATEFMT),
            C("Date To", False, "2026-08-15", "Leave blank for single day. YYYY-MM-DD.", width=13, fmt=DATEFMT),
            C("Name", True, "Independence Day", "Holiday/event name shown to parents.", width=26),
            C("Type", True, "Holiday", "Pick from the list.", ["Holiday", "Working Day", "Exam", "Event"], 14),
            C("Follows Day", False, "Friday", "Only when a working day follows another weekday's timetable. Pick from list.", DAYS, 13),
            C("Half Day", False, "No", "Is it a half day? Pick Yes/No.", YESNO, 11),
            C("Notes", False, "School closes for the day", "Optional short note.", width=30),
        ],
    ),
    (
        "transport_routes_stops.xlsx",
        "TransportRoutesStops",
        "Routes and stops in running order. Latitude/longitude: tap the stop on any maps app > Share > copy coordinates (lat, lng). Either both or leave both blank.",
        [
            C("Route Number/Name", True, "Route 1 - Morning", "Your route name/number used by parents and drivers.", width=24),
            C("Stop Sequence", True, "1", "Order of the stop on the route (1, 2, 3...).", width=15, fmt="0"),
            C("Stop Name", True, "Sample Nagar Bus Stop", "Landmark name parents recognise.", width=30),
            C("Stop Latitude", False, "15.465200", "e.g. 15.465200 (decimal degrees). Both or neither with longitude.", width=16, fmt="0.000000"),
            C("Stop Longitude", False, "78.453500", "e.g. 78.453500 (decimal degrees). Both or neither with latitude.", width=16, fmt="0.000000"),
            C("Pickup Time", False, "07:15", "HH:MM (24-hour), bus reaches stop in the morning.", width=13, fmt=TIMEFMT),
            C("Drop Time", False, "15:40", "HH:MM (24-hour), bus reaches stop in the evening.", width=13, fmt=TIMEFMT),
            C("Landmark", False, "Near Sample Temple", "Optional nearby landmark to help parents find the stop.", width=26),
        ],
    ),
    (
        "transport_student_mapping.xlsx",
        "TransportStudentMapping",
        "Which student uses which route and stop, and which RFID card they carry. One row per student. Bus students: route, stop and RFID Card UID are required. Day-scholar students: include one row with Transport Mode = Day Scholar (route/stop/card may be blank).",
        [
            C("Student Admission Number", True, "ADM-2026-001", "Must match the students sheet.", width=24, fmt="@"),
            C("Student Roll Number", True, "SAMPLE001", "Must match the students sheet.", width=18, fmt="@"),
            C("Student Name", False, "Asha Sample", "For checking only.", width=22),
            C("Transport Mode", True, "Bus", "Pick from the list.", ["Bus", "Day Scholar", "Own Vehicle"], 16),
            C("Route Number/Name", False, "Route 1 - Morning", "Must match transport_routes_stops sheet (bus students).", width=24),
            C("Pickup Stop", False, "Sample Nagar Bus Stop", "Must match the routes/stops sheet (bus students).", width=30),
            C("Pickup Time", False, "07:15", "HH:MM (24-hour). Optional.", width=13, fmt=TIMEFMT),
            C("Drop Stop", False, "Sample Nagar Bus Stop", "Optional if different from pickup stop.", width=30),
            C("Drop Time", False, "15:40", "HH:MM (24-hour). Optional.", width=13, fmt=TIMEFMT),
            C("RFID Card UID", False, "04AA11BB22", "Bus students only — required if Transport Mode = Bus, leave blank for Day Scholar. Exact UID read from the student's card: UPPERCASE letters/numbers only (0-9, A-F), copy it exactly including any leading 0. Never invent or shorten it.", width=18, fmt="@"),
        ],
    ),
    (
        "buses_drivers.xlsx",
        "BusesDrivers",
        "One row per bus. CAUTION: do not type the pairing secret in this sheet — hand it to your IT provider separately in person. Device UID must exactly match the ID configured on that bus's phone/unit.",
        [
            C("Bus Number/Label", True, "Bus #1", "Label shown to parents, e.g. Bus #1.", width=18),
            C("Vehicle Plate Number", False, "TS00AA0001", "Registration plate. Optional but recommended.", width=20, fmt="@"),
            C("Device UID", True, "BUS-NFC-01", "ID configured on the bus phone/unit for this bus (given by IT provider). Exact spelling matters.", width=18, fmt="@"),
            C("Driver Name", True, "D. Sample", "Driver full name.", width=22),
            C("Driver Phone", True, "+919000000006", "Format: +91 then 10 digits, no spaces.", width=18, fmt="@"),
            C("Attendant Name", False, "K. Sample", "Optional bus attendant/aya name.", width=22),
            C("Attendant Phone", False, "+919000000007", "Format: +91 then 10 digits, no spaces.", width=18, fmt="@"),
            C("Route Assigned", False, "Route 1 - Morning", "Optional. Route this bus runs.", width=24),
            C("Capacity", False, "40", "Optional. Seats.", width=11, fmt="0"),
        ],
    ),
    (
        "fees.xlsx",
        "Fees",
        "One row per fee head per student per term (Tuition, Transport, Exam...). Money in rupees (numbers only, no commas, no Rs symbol). Paid rows need receipt number + paid date.",
        [
            C("Student Admission Number", True, "ADM-2026-001", "Must match the students sheet.", width=24, fmt="@"),
            C("Student Roll Number", True, "SAMPLE001", "Must match the students sheet.", width=18, fmt="@"),
            C("Student Name", False, "Asha Sample", "For checking only.", width=22),
            C("Class", False, "Class 6", "For reference.", width=12),
            C("Fee Head", True, "Tuition Fee", "e.g. Tuition Fee, Transport Fee, Exam Fee.", width=22),
            C("Term", False, "Term 1", "Optional (Term 1, Term 2...).", width=12),
            C("Academic Year", True, "2026-27", "Format YYYY-YY.", width=15, fmt="@"),
            C("Amount Due (INR)", True, "35000", "Total fee for this head/term in rupees, numbers only.", width=16, fmt="0"),
            C("Due Date", False, "2026-07-15", "YYYY-MM-DD. Optional.", width=13, fmt=DATEFMT),
            C("Amount Paid (INR)", False, "35000", "Settled so far in rupees, numbers only. Leave 0/blank if unpaid.", width=16, fmt="0"),
            C("Paid Date", False, "2026-07-10", "YYYY-MM-DD when paid (only if paid).", width=13, fmt=DATEFMT),
            C("Receipt Number", False, "REC-2026-001", "Only for paid rows. Must be unique per receipt.", width=18, fmt="@"),
            C("Transaction ID / Reference", False, "TXN-SAMPLE-001", "Bank/UPI reference for paid rows. Optional but recommended.", width=24, fmt="@"),
            C("Status", True, "Paid", "Pick from the list.", ["Paid", "Partial", "Due"], 12),
        ],
    ),
]

HEADER_FILL = PatternFill("solid", fgColor="334155")
HEADER_FONT = Font(bold=True, color="FFFFFF", size=11)
VERBATIM = ["Admission Number", "Roll Number", "Student Admission Number", "Student Roll Number",
            "Subject Code", "Device UID", "Vehicle Plate Number", "Receipt Number",
            "Transaction ID / Reference", "Employee ID", "RFID Card UID"]


def build(filename, sheet_name, purpose, columns):
    wb = Workbook()
    ws = wb.active
    ws.title = sheet_name

    # README sheet
    readme = wb.create_sheet("README", 0)
    readme["A1"] = f"{sheet_name} — instructions"
    readme["A1"].font = Font(bold=True, size=14)
    readme["A2"] = purpose
    readme["A2"].alignment = Alignment(wrap_text=True, vertical="top")
    readme.row_dimensions[2].height = 45
    lines = [
        "",
        "HOW TO FILL:",
        "1. Row 2 (grey, italic) is a SAMPLE — delete that row before submitting, or leave it and tell us.",
        "2. Type your data from row 3 downwards. Columns marked * in the header are Required.",
        "3. Yellow dropdown cells: pick from the list — do not type your own words there.",
        "4. Do not rename/move/delete header columns. Do not add extra columns.",
        "5. Dates: YYYY-MM-DD. Times: HH:MM (24-hour). Phone: +91 then 10 digits, no spaces.",
        "6. Leave optional cells blank if you don't have the information — never invent values.",
        "",
        "REQUIRED COLUMNS: " + ", ".join(c["header"] for c in columns if c["required"]),
        "",
        "COLUMN GUIDE:",
    ]
    row = 4
    for note_line in lines:
        readme.cell(row=row, column=1, value=note_line)
        row += 1
    for c in columns:
        req = "REQUIRED" if c["required"] else "optional"
        extra = ""
        if c["dropdown"]:
            extra = f" Allowed values: {' | '.join(c['dropdown'])}."
        readme.cell(row=row, column=1,
                    value=f"{c['header']} ({req}): {c['note']}{extra} Example: {c['example'] if c['example'] is not None else '(auto-calculated)'}")
        readme.cell(row=row, column=1).alignment = Alignment(wrap_text=True)
        readme.row_dimensions[row].height = 30
        row += 1
    readme.column_dimensions["A"].width = 130

    # Data sheet headers
    for col_idx, c in enumerate(columns, start=1):
        cell = ws.cell(row=1, column=col_idx,
                       value=f"{c['header']} *" if c["required"] else c["header"])
        cell.fill = HEADER_FILL
        cell.font = HEADER_FONT
        cell.alignment = Alignment(wrap_text=True, vertical="center")
        ws.column_dimensions[cell.column_letter].width = c["width"]
        if c["note"]:
            cell.comment = Comment(c["note"], "IntelliAttend")
    ws.row_dimensions[1].height = 32

    # Sample row (row 2) — fake data, marked with a SAMPLE prefix on the first cell handled by notes
    def typed(example, fmt):
        """Store date/time/number samples as real Excel values, not text."""
        if example is None or fmt is None or fmt == "@":
            return example
        if fmt == DATEFMT:
            return date.fromisoformat(str(example))
        if fmt == TIMEFMT:
            return datetime.strptime(str(example), "%H:%M").time()
        if fmt == "0":
            return int(example)
        if fmt == "0.000000":
            return float(example)
        return example

    for col_idx, c in enumerate(columns, start=1):
        cell = ws.cell(row=2, column=col_idx, value=typed(c["example"], c["fmt"]))
        cell.font = SAMPLE_FONT
        fill_color = "F1F5F9"
        cell.fill = PatternFill("solid", fgColor=fill_color)
        if c["fmt"]:
            cell.number_format = c["fmt"]
    ws["A2"].comment = Comment(
        "SAMPLE ROW — delete this row before submitting your real data.", "IntelliAttend")

    # Marks total formula column (if named Total Marks)
    for col_idx, c in enumerate(columns, start=1):
        if c["header"] == "Total Marks":
            for r in range(2, 202):
                cell = ws.cell(row=r, column=col_idx)
                cell.value = f"=SUM(F{r}:G{r})" if r == 2 else f'=IF(AND(F{r}="",G{r}=""),"",SUM(F{r}:G{r}))'
                cell.number_format = "0"
            break

    # Data validations on entry rows 3..201
    for col_idx, c in enumerate(columns, start=1):
        letter = ws.cell(row=1, column=col_idx).column_letter
        if c["fmt"]:
            for r in range(3, 202):
                ws[f"{letter}{r}"].number_format = c["fmt"]
        if c["dropdown"]:
            dv = DataValidation(type="list", formula1='"' + ",".join(c["dropdown"]) + '"',
                                allow_blank=True, showDropDown=False)
            dv.error = "Please pick a value from the list."
            dv.errorTitle = "Pick from list"
            dv.prompt = "Choose a value from the dropdown."
            dv.promptTitle = c["header"]
            ws.add_data_validation(dv)
            dv.add(f"{letter}3:{letter}201")
        if c["header"] in VERBATIM:
            for r in range(3, 202):
                ws[f"{letter}{r}"].number_format = "@"

    ws.freeze_panes = "A2"
    ws.auto_filter.ref = ws.dimensions
    ws.sheet_properties.pageSetUpPr.fitToPage = True
    out = OUT / filename
    wb.save(out)
    print(f"wrote {out.name}")
    return out


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for filename, sheet, purpose, cols in DATASETS:
        build(filename, sheet, purpose, cols)
    print(f"done: {len(DATASETS)} templates")


if __name__ == "__main__":
    main()
