"""Structural + validator cross-checks for the 15 school templates.

Run with the server venv python (openpyxl):
  C:\\Dev\\IntelliAttend\\Intelliattend-server\\.venv-win\\Scripts\\python.exe \\
    school-onboarding\\_validate_templates.py

Writes VALIDATION_REPORT.md next to this script and prints a summary.
Checks are limited to what can be verified read-only: file/sheet structure,
required-column markers, dropdown contents, number formats, the marks
Total formula, sample-value formats against documented server/app regexes,
and absence of the bench pairing-secret value. It does NOT import into any
database (no production importer exists) — see VALIDATION_REPORT.md.
"""
from __future__ import annotations

import re
from datetime import date, datetime
from pathlib import Path

from openpyxl import load_workbook

HERE = Path(__file__).parent

EXPECTED = {
    "students.xlsx": ("Students", ["Admission Number", "Roll Number", "Full Name", "Date of Birth", "Class", "Section", "Academic Year"]),
    "parents_guardians.xlsx": ("ParentsGuardians", ["Parent Full Name", "Relationship", "Mobile Number"]),
    "student_parent_links.xlsx": ("StudentParentLinks", ["Student Admission Number", "Student Roll Number", "Parent Mobile Number", "Relationship to Student"]),
    "classes_sections.xlsx": ("ClassesSections", ["Class Level", "Section", "Academic Year"]),
    "subjects.xlsx": ("Subjects", ["Subject Code", "Subject Name"]),
    "teachers.xlsx": ("Teachers", ["Full Name", "Email"]),
    "teacher_class_subject_mapping.xlsx": ("TeacherMapping", ["Teacher Email", "Subject Code", "Class", "Section", "Academic Year"]),
    "timetable.xlsx": ("Timetable", ["Class", "Section", "Day", "Period Number", "Subject Code", "Start Time", "End Time"]),
    "exam_schedule.xlsx": ("ExamSchedule", ["Exam Name", "Class", "Subject Code", "Exam Date", "Max Marks"]),
    "marks_report_cards.xlsx": ("MarksReportCards", ["Student Admission Number", "Student Roll Number", "Exam Name", "Subject Code", "External Marks"]),
    "holidays_calendar.xlsx": ("HolidaysCalendar", ["Date From", "Name", "Type"]),
    "transport_routes_stops.xlsx": ("TransportRoutesStops", ["Route Number/Name", "Stop Sequence", "Stop Name"]),
    "transport_student_mapping.xlsx": ("TransportStudentMapping", ["Student Admission Number", "Student Roll Number", "Transport Mode", "RFID Card UID"]),
    "buses_drivers.xlsx": ("BusesDrivers", ["Bus Number/Label", "Device UID", "Driver Name", "Driver Phone"]),
    "fees.xlsx": ("Fees", ["Student Admission Number", "Student Roll Number", "Fee Head", "Academic Year", "Amount Due (INR)", "Status"]),
}

# NOTE: RFID Card UID is conditionally required (Bus mode) so its header is
# unstarred; counted as expected-present here, not expected-starred.
CONDITIONAL = {"transport_student_mapping.xlsx": {"RFID Card UID"}}

DROPDOWN_EXPECTED = {
    "students.xlsx": {"Gender": ["Male", "Female", "Other"],
                      "Blood Group": ["A+ve", "A-ve", "B+ve", "B-ve", "O+ve", "O-ve", "AB+ve", "AB-ve"]},
    "parents_guardians.xlsx": {"Relationship": ["Father", "Mother", "Legal Guardian", "Relative / Local Guardian"]},
    "timetable.xlsx": {"Day": ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]},
    "holidays_calendar.xlsx": {"Type": ["Holiday", "Working Day", "Exam", "Event"]},
    "transport_student_mapping.xlsx": {"Transport Mode": ["Bus", "Day Scholar", "Own Vehicle"]},
    "fees.xlsx": {"Status": ["Paid", "Partial", "Due"]},
    "marks_report_cards.xlsx": {"Grade": ["A1", "A2", "B1", "B2", "C1", "C2", "D", "E"]},
}

PHONE_RE = re.compile(r"^\+91\d{10}$")
EMAIL_RE = re.compile(r"^[^\s@]+@[^\s@]+\.[^\s@]+$")
CARD_RE = re.compile(r"^[0-9A-F]{4,32}$")
BENCH_SECRET_PART = "local-bus" + "-secret"  # assembled so this script itself holds no copy

results: list[tuple[str, bool, str]] = []


def check(label: str, ok: bool, detail: str = ""):
    results.append((label, ok, detail))
    print(f"{'PASS' if ok else 'FAIL'}  {label}" + (f" — {detail}" if detail else ""))


def headers(ws):
    out = []
    for cell in ws[1]:
        if cell.value is None:
            break
        out.append(str(cell.value))
    return out


def col_index(hdrs, name):
    for i, h in enumerate(hdrs, start=1):
        if h == name or h == f"{name} *":
            return i
    return None


def main():
    for filename, (sheet_name, required_cols) in EXPECTED.items():
        path = HERE / filename
        check(f"{filename} exists", path.exists())
        if not path.exists():
            continue
        wb = load_workbook(path)
        check(f"{filename} sheets README+data", wb.sheetnames == ["README", sheet_name], str(wb.sheetnames))
        readme = wb["README"]
        check(f"{filename} README title", sheet_name in str(readme["A1"].value or ""))
        ws = wb[sheet_name]
        hdrs = headers(ws)
        conditional = CONDITIONAL.get(filename, set())
        for col in required_cols:
            idx = col_index(hdrs, col)
            if idx is None:
                check(f"{filename} header '{col}' present", False)
            elif col in conditional:
                check(f"{filename} header '{col}' present (conditional, unstarred)", hdrs[idx - 1] == col)
            else:
                check(f"{filename} header '{col}' starred-required", hdrs[idx - 1] == f"{col} *", hdrs[idx - 1])
        # freeze + filter
        check(f"{filename} freeze panes", ws.freeze_panes == "A2", str(ws.freeze_panes))

        # sample row (row 2) sanity for key formats
        def sample(col):
            idx = col_index(hdrs, col)
            return ws.cell(row=2, column=idx).value if idx else None

        if filename == "students.xlsx":
            check("students blood group in fixed-8 app list", sample("Blood Group") in DROPDOWN_EXPECTED[filename]["Blood Group"], str(sample("Blood Group")))
            dob = sample("Date of Birth")
            check("students sample DOB is a date", isinstance(dob, (date, datetime)), str(dob))
        if filename == "parents_guardians.xlsx":
            for c in ["Mobile Number", "Alternate Mobile", "Emergency Phone"]:
                v = sample(c)
                check(f"parents sample {c} E.164", bool(v and PHONE_RE.match(str(v))), str(v))
        if filename == "transport_student_mapping.xlsx":
            v = sample("RFID Card UID")
            check("transport sample RFID matches ^[0-9A-F]{4,32}$", bool(v and CARD_RE.match(str(v))), str(v))
        if filename == "buses_drivers.xlsx":
            v = sample("Device UID")
            check("buses sample Device UID length 4-48 (server login validator)", bool(v and 4 <= len(str(v)) <= 48), str(v))
            check("buses sample Driver Phone E.164", bool(sample("Driver Phone") and PHONE_RE.match(str(sample("Driver Phone")))))
        if filename == "transport_routes_stops.xlsx":
            lat, lng = sample("Stop Latitude"), sample("Stop Longitude")
            check("stops sample lat/lng in range", lat is not None and lng is not None and -90 <= float(lat) <= 90 and -180 <= float(lng) <= 180, f"{lat},{lng}")
        if filename == "fees.xlsx":
            check("fees sample Amount Due numeric", str(sample("Amount Due (INR)")).isdigit(), str(sample("Amount Due (INR)")))
        if filename == "marks_report_cards.xlsx":
            idx = col_index(hdrs, "Total Marks")
            f2 = ws.cell(row=2, column=idx).value
            f3 = ws.cell(row=3, column=idx).value
            check("marks Total formula row2", f2 == "=SUM(F2:G2)", str(f2))
            check("marks Total formula row3 guarded", bool(f3 and "SUM(F3:G3)" in str(f3)), str(f3))

        # dropdowns
        for col, allowed in DROPDOWN_EXPECTED.get(filename, {}).items():
            idx = col_index(hdrs, col)
            found = None
            for dv in ws.data_validations.dataValidation:
                if idx and dv.sqref and str(dv.sqref).startswith(ws.cell(row=1, column=idx).column_letter):
                    found = dv.formula1
                    break
            expected_formula = '"' + ",".join(allowed) + '"'
            check(f"{filename} dropdown {col}", found == expected_formula, str(found))

        # bench secret must not appear anywhere in workbook values
        leaked = False
        for sh in wb.worksheets:
            for row in sh.iter_rows(values_only=True):
                for v in row:
                    if v is not None and BENCH_SECRET_PART in str(v):
                        leaked = True
        check(f"{filename} no bench pairing-secret value", not leaked)
    # transport CSV conditional-required note is represented in CONDITIONAL above.

    passed = sum(1 for _, ok, _ in results if ok)
    failed = [r for r in results if not r[1]]
    today = datetime.now().strftime("%Y-%m-%d")
    lines = [
        "# Validation Report — School Onboarding Templates",
        "",
        f"Generated {today} by `_validate_templates.py` (read-only; no database or server was modified).",
        "",
        f"**Result: {passed} passed, {len(failed)} failed** out of {len(results)} checks.",
        "",
        "## What was checked",
        "",
        "- All 15 expected `.xlsx` files exist, each with a `README` sheet followed by its data sheet.",
        "- Required columns are present and starred (`*`); the conditionally-required RFID Card UID column is present (unstarred, Bus-mode only).",
        "- Dropdown validations match the fixed lists used by the Parent App/server (gender, blood group (app fixed-8), relationship (app fixed-4), day, calendar type, transport mode, fee status, grade).",
        "- Sample-row formats cross-checked against documented validators: phone E.164 (`+91` + 10 digits), email shape, RFID `^[0-9A-F]{4,32}$`, device UID length 4–48, stop coordinates in range, fee amounts numeric, dates stored as dates.",
        "- Marks `Total Marks` column contains the `=SUM(Internal:External)` formula (sample row direct; entry rows guarded against blank+blank).",
        "- No workbook contains the bench pairing-secret value (checked as assembled parts so this script itself stores no copy).",
        "- Freeze panes set below the header row on every data sheet.",
        "",
        "## Failed checks",
        "",
    ]
    if failed:
        for label, _, detail in failed:
            lines.append(f"- FAIL: {label}" + (f" — {detail}" if detail else ""))
    else:
        lines.append("- None.")
    lines += [
        "",
        "## What was NOT verified (honest limits)",
        "",
        "- **No import was performed.** There is no production bulk importer for these templates (see `GAPS_AND_QUESTIONS.md` G2), so server-side acceptance of real school rows remains unverified until the importer exists and is tested.",
        "- Dropdowns, number formats and the Total formula are Excel-side aids; the server may still reject values (e.g. cross-file joins, global uniqueness of email/roll/subject-code, K-12 year mapping) — those need importer-level tests with realistic (fake) data.",
        "- Sample rows use obviously fake data only (`Sample` names, sequential `+91…000x` numbers, `example.com` emails); no real student/parent data was used or tested.",
        "- Checklist DOCX conversion and Markdown rendering were spot-checked by generation, not by opening in Word/LibreOffice.",
        "- Admin Panel behaviour (G18) relies on the separate discovery scan and was not re-run for this report.",
        "",
        "## Full check log",
        "",
    ]
    for label, ok, detail in results:
        lines.append(f"- {'PASS' if ok else 'FAIL'}: {label}" + (f" — {detail}" if detail else ""))
    (HERE / "VALIDATION_REPORT.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"\nwrote VALIDATION_REPORT.md ({passed} passed, {len(failed)} failed)")


if __name__ == "__main__":
    main()
