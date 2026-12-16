"""Build Required_Information_from_School.pdf — every field, categorised.

Categories:
  MANDATORY  = starred (*) columns in the Excel templates + mandatory answers.
  ESSENTIAL  = unstarred in the file, but a feature will be blank/wrong
               without it, or it is conditionally required (e.g. Bus mode).
  OPTIONAL   = may be left blank; never invent a value.
  AUTO       = system-calculated (Total Marks) — school must NOT enter it.

Field lists are imported from _build_templates.DATASETS so this PDF can
never drift from the 15 Excel templates.

Run: python school-onboarding/_build_required_pdf.py
"""
from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).parent))
from _build_templates import DATASETS  # noqa: E402

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.platypus import (
    BaseDocTemplate, Frame, PageTemplate, Paragraph, Spacer, Table, TableStyle,
)

HERE = Path(__file__).parent
OUT = HERE / "Required_Information_from_School.pdf"
PAGE_W, _ = A4
MARGIN = 14 * mm

ESSENTIAL = {
    "students.xlsx": {"Blood Group", "Photo File Name"},
    "parents_guardians.xlsx": {"Email", "Emergency Contact Name", "Emergency Phone"},
    "classes_sections.xlsx": {"Class Teacher Name", "Class Teacher Email"},
    "subjects.xlsx": {"Max Marks", "Internal Max Marks", "External Max Marks"},
    "teachers.xlsx": {"Phone", "Designation", "Department / Assigned Classes"},
    "teacher_class_subject_mapping.xlsx": {"Is Class Teacher"},
    "timetable.xlsx": {"Teacher Email"},
    "exam_schedule.xlsx": {"Start Time", "End Time", "Passing Marks"},
    "marks_report_cards.xlsx": {"Internal Marks", "Grade"},
    "holidays_calendar.xlsx": {"Date To", "Follows Day", "Half Day"},
    "transport_routes_stops.xlsx": {"Stop Latitude", "Stop Longitude", "Pickup Time", "Drop Time"},
    "transport_student_mapping.xlsx": {"Route Number/Name", "Pickup Stop", "RFID Card UID"},
    "fees.xlsx": {"Amount Paid (INR)", "Paid Date", "Receipt Number", "Transaction ID / Reference"},
}

# Why each essential field matters (short, school-facing)
ESSENTIAL_WHY = {
    ("students.xlsx", "Blood Group"): "Shown on the child's emergency/ID card. If blank, the app may show a dummy fallback.",
    ("students.xlsx", "Photo File Name"): "Essential IF the school supplies photos - links each photo file to the right child.",
    ("parents_guardians.xlsx", "Email"): "Needed for receipts and account help. Strongly recommended.",
    ("parents_guardians.xlsx", "Emergency Contact Name"): "Person to call in an emergency (with Emergency Phone).",
    ("parents_guardians.xlsx", "Emergency Phone"): "Number to call in an emergency (with Emergency Contact Name).",
    ("classes_sections.xlsx", "Class Teacher Name"): "Shown to parents as the class teacher. Blank = blank in app.",
    ("classes_sections.xlsx", "Class Teacher Email"): "Joins the class teacher row to the teachers file.",
    ("subjects.xlsx", "Max Marks"): "Report-card full marks. Defaults exist, but your real value is essential for accuracy.",
    ("subjects.xlsx", "Internal Max Marks"): "Internal part of the report-card split (with External).",
    ("subjects.xlsx", "External Max Marks"): "Exam part of the report-card split (with Internal).",
    ("teachers.xlsx", "Phone"): "Parents tap-to-call teachers. Blank = call buttons dial nothing.",
    ("teachers.xlsx", "Designation"): "Teacher role shown to parents in contacts.",
    ("teachers.xlsx", "Department / Assigned Classes"): "Used to show/classify teachers in parent chat contacts.",
    ("teacher_class_subject_mapping.xlsx", "Is Class Teacher"): "Marks the ONE main class teacher per section (Yes once per section).",
    ("timetable.xlsx", "Teacher Email"): "Shows who takes each period; email is the reliable join.",
    ("exam_schedule.xlsx", "Start Time"): "Exam timing completeness (with End Time).",
    ("exam_schedule.xlsx", "End Time"): "Exam timing completeness (with Start Time).",
    ("exam_schedule.xlsx", "Passing Marks"): "Minimum pass marks for the paper.",
    ("marks_report_cards.xlsx", "Internal Marks"): "Essential IF your school has an internal component (Total = Internal + External).",
    ("marks_report_cards.xlsx", "Grade"): "Shown on the report card. If blank, the app may show a dummy grade.",
    ("holidays_calendar.xlsx", "Date To"): "Essential for multi-day holidays/events; leave blank for a single day.",
    ("holidays_calendar.xlsx", "Follows Day"): "Essential only when a working day follows another weekday's timetable.",
    ("holidays_calendar.xlsx", "Half Day"): "Essential for half-day closures (pair with Notes).",
    ("transport_routes_stops.xlsx", "Stop Latitude"): "Essential - places the stop on the map (both lat + lng, or neither).",
    ("transport_routes_stops.xlsx", "Stop Longitude"): "Essential - places the stop on the map (both lat + lng, or neither).",
    ("transport_routes_stops.xlsx", "Pickup Time"): "Morning bus time at this stop (driver/parent reference).",
    ("transport_routes_stops.xlsx", "Drop Time"): "Evening bus time at this stop (driver/parent reference).",
    ("transport_student_mapping.xlsx", "Route Number/Name"): "CONDITIONALLY REQUIRED - every Bus student. Blank only for Day Scholar.",
    ("transport_student_mapping.xlsx", "Pickup Stop"): "CONDITIONALLY REQUIRED - every Bus student's boarding stop.",
    ("transport_student_mapping.xlsx", "RFID Card UID"): "CONDITIONALLY REQUIRED - every Bus student card. Blank only for Day Scholar. Exact UID, uppercase, leading 0 preserved.",
    ("fees.xlsx", "Amount Paid (INR)"): "CONDITIONALLY REQUIRED - Paid/Partial rows. Drives the dues screen.",
    ("fees.xlsx", "Paid Date"): "CONDITIONALLY REQUIRED - Paid rows (shown on receipt).",
    ("fees.xlsx", "Receipt Number"): "CONDITIONALLY REQUIRED - Paid rows. Unique per receipt.",
    ("fees.xlsx", "Transaction ID / Reference"): "Essential for online/bank payments - payment proof.",
}

# Mandatory answers / confirmations that are not Excel columns (checklist).
CONFIRMATIONS = [
    ("School legal name + display name", "Mandatory", "Identifies the school on accounts, receipts and notices."),
    ("Academic year (YYYY-YY, e.g. 2026-27)", "Mandatory", "Used in every template; one format everywhere."),
    ("Working days (e.g. Monday-Saturday)", "Mandatory", "Timetable and attendance depend on it."),
    ("School day timings + break times", "Mandatory (if timetable supplied)", "Period/exam times must match the real bell schedule."),
    ("Term names and months", "Mandatory", "Fees and report cards are organised by term."),
    ("Office / support phone + email shown to parents", "Mandatory", "Parents' help contact inside the app."),
    ("Grievance / data contact person (name + phone)", "Mandatory", "Who parents contact about their child's data."),
    ("School coordinator (name + phone/email)", "Mandatory", "Single contact for corrections and questions."),
    ("Accounts contact", "Mandatory (if fees shown)", "Receipt and fee corrections."),
    ("Transport contact", "Mandatory (if transport shown)", "Card, route and bus corrections."),
    ("Attendance marking owner + timing (per section)", "Mandatory process", "Percentages are wrong if daily marking lapses."),
    ("Attendance rule confirmation (e.g. 75%)", "Mandatory answer", "The app displays a fixed 75% line - confirm yours."),
    ("Opening attended/total counts", "CONDITIONALLY MANDATORY", "Only if launching mid-year; otherwise start-of-year launches skip this."),
    ("Marks entry + approval owner", "Mandatory process", "Stops draft marks reaching parents."),
    ("Grading scale definition (attach)", "Essential", "Your A1...E (or other) scale behind the Grade column."),
    ("Leave categories confirmation + approver per class", "Mandatory answer/process", "Parents pick from 5 fixed app categories; requests must be approved."),
    ("Notice/circular issuer + categories used", "Mandatory process", "Who sends Exams/Events/Holidays/Academic/urgent notices."),
    ("Photo consent confirmation", "CONDITIONALLY MANDATORY", "Only if student photos are supplied."),
    ("Health-data sharing confirmation", "CONDITIONALLY MANDATORY", "Only if health information beyond blood group is supplied."),
    ("Language needs confirmation", "Mandatory answer", "Parent UI is English-only today - confirm this is acceptable at launch."),
    ("Privacy/consent sign-off (03_Privacy_and_Consent_Notes)", "Mandatory", "Signed approval before real data is submitted."),
]


def category_of(filename, col):
    if col["header"] == "Total Marks":
        return "AUTO"
    if col["required"]:
        return "MANDATORY"
    if col["header"] in ESSENTIAL.get(filename, set()):
        return "ESSENTIAL"
    return "OPTIONAL"


def clean(text: str) -> str:
    if text is None:
        return ""
    text = str(text).replace("\u20b9", "Rs.").replace("\u2192", "->").replace("\u00d7", "x").replace("\u2713", "(ok)")
    text = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"`([^`]+)`", r"\1", text)
    return text.strip()


S = {
    "title": ParagraphStyle("title", fontName="Helvetica-Bold", fontSize=19, leading=23, spaceAfter=3 * mm),
    "subtitle": ParagraphStyle("subtitle", fontName="Helvetica-Oblique", fontSize=10.5, leading=14, textColor=colors.HexColor("#475569"), spaceAfter=4 * mm),
    "h1": ParagraphStyle("h1", fontName="Helvetica-Bold", fontSize=14, leading=17, spaceBefore=7 * mm, spaceAfter=2.5 * mm, textColor=colors.HexColor("#0F172A")),
    "h2": ParagraphStyle("h2", fontName="Helvetica-Bold", fontSize=11.5, leading=14, spaceBefore=4.5 * mm, spaceAfter=2 * mm, textColor=colors.HexColor("#1E293B")),
    "body": ParagraphStyle("body", fontName="Helvetica", fontSize=10, leading=14, spaceAfter=2.5 * mm),
    "bullet": ParagraphStyle("bullet", fontName="Helvetica", fontSize=10, leading=14, leftIndent=6 * mm, bulletIndent=2 * mm, spaceAfter=1.5 * mm),
    "cell": ParagraphStyle("cell", fontName="Helvetica", fontSize=8, leading=10.5),
    "cellb": ParagraphStyle("cellb", fontName="Helvetica-Bold", fontSize=8, leading=10.5),
    "cellh": ParagraphStyle("cellh", fontName="Helvetica-Bold", fontSize=8, leading=10.5, textColor=colors.white),
}


def footer(canvas, doc):
    canvas.saveState()
    canvas.setFont("Helvetica", 8)
    canvas.setFillColor(colors.HexColor("#64748B"))
    canvas.drawString(MARGIN, 10 * mm, "IntelliAttend - Information Required from School")
    canvas.drawRightString(PAGE_W - MARGIN, 10 * mm, f"Page {doc.page}")
    canvas.restoreState()


def make_table(headers, rows, widths_frac):
    usable = PAGE_W - 2 * MARGIN
    widths = [usable * f for f in widths_frac]
    data = [[Paragraph(clean(h), S["cellh"]) for h in headers]]
    for row in rows:
        data.append([Paragraph(clean(c), S["cell"]) for c in row])
    t = Table(data, colWidths=widths, repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#334155")),
        ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#CBD5E1")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F8FAFC")]),
        ("TOPPADDING", (0, 0), (-1, -1), 3),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
        ("LEFTPADDING", (0, 0), (-1, -1), 4),
        ("RIGHTPADDING", (0, 0), (-1, -1), 4),
    ]))
    return t


def field_rows(filename, cols, want):
    rows = []
    for c in cols:
        cat = category_of(filename, c)
        if cat != want:
            continue
        why = ESSENTIAL_WHY.get((filename, c["header"]), c["note"]) if want == "ESSENTIAL" else c["note"]
        example = c["example"] if c["example"] is not None else "(auto - do not enter)"
        rows.append([c["header"], str(example), why])
    return rows


def main():
    # counts
    counts = {"MANDATORY": 0, "ESSENTIAL": 0, "OPTIONAL": 0, "AUTO": 0}
    for filename, _sheet, _purpose, cols in DATASETS:
        for c in cols:
            counts[category_of(filename, c)] += 1

    story = []
    story.append(Paragraph("Information Required from School", S["title"]))
    story.append(Paragraph(
        "Complete list of every field in the 15 onboarding templates, split into Mandatory, Essential and Optional - "
        "plus the confirmations the school must also give. Fill the Excel templates; this PDF is the master list of "
        "what is required. Examples use fake sample data only.", S["subtitle"]))

    story.append(Paragraph("How to read this list", S["h1"]))
    for bullet in [
        "<b>Mandatory</b> - the school must give this. The app feature cannot work without it. In the Excel files these headers are starred (*).",
        "<b>Essential</b> - the cell may be left blank in the file, but the feature will be blank, wrong or incomplete without it - or it is <b>conditionally required</b> (for example RFID Card UID for every Bus student, receipt number for every Paid fee). Give these wherever they apply.",
        "<b>Optional</b> - give it if you have it; leave blank if you do not. Never invent a value to fill an optional blank.",
        "<b>Auto-calculated</b> - Total Marks only. The sheet calculates it; do not type in that column.",
        "Every field in every template appears exactly once below (Mandatory, Essential or Optional), so this list and the Excel files always match.",
    ]:
        story.append(Paragraph(bullet, S["bullet"], bulletText="\u2022"))

    story.append(Paragraph("Summary counts", S["h2"]))
    story.append(make_table(
        ["Category", "Fields", "Meaning"],
        [
            ["Mandatory", str(counts["MANDATORY"]), "Starred (*) columns - must be given for the feature to work."],
            ["Essential", str(counts["ESSENTIAL"]), "Blank allowed by the file, but required for correct display, or conditionally required."],
            ["Optional", str(counts["OPTIONAL"]), "Give if available; blank is acceptable."],
            ["Auto-calculated", str(counts["AUTO"]), "Total Marks - filled by formula, not by the school."],
            ["Confirmations (not Excel columns)", str(len(CONFIRMATIONS)), "Answers/process owners listed in Part D."],
        ],
        [0.42, 0.13, 0.45]))

    # PART A mandatory
    story.append(Paragraph("Part A - Mandatory fields (must give)", S["h1"]))
    story.append(Paragraph(
        "These are the starred (*) columns. A missing mandatory field means that record cannot be used - "
        "for example a student without a links row cannot be seen by their parent, and a bus student without an RFID Card UID (Part B, conditional) cannot be tracked.", S["body"]))
    for filename, sheet, _purpose, cols in DATASETS:
        rows = field_rows(filename, cols, "MANDATORY")
        if not rows:
            continue
        story.append(Paragraph(f"{filename}", S["h2"]))
        story.append(make_table(["Field *", "Example / format", "Why it is required"], rows, [0.28, 0.24, 0.48]))

    # PART B essential
    story.append(Paragraph("Part B - Essential fields (give wherever they apply)", S["h1"]))
    story.append(Paragraph(
        "Not starred in Excel because they are conditional or feature-dependent - but treat them as required "
        "whenever the condition applies. A blank essential field does not stop the file, it degrades the app "
        "(blank teacher, dummy grade fallback, untracked bus child, incomplete receipt).", S["body"]))
    for filename, _sheet, _purpose, cols in DATASETS:
        rows = field_rows(filename, cols, "ESSENTIAL")
        if not rows:
            continue
        story.append(Paragraph(f"{filename}", S["h2"]))
        story.append(make_table(["Field", "Example / format", "Why / when required"], rows, [0.28, 0.24, 0.48]))

    # PART C optional
    story.append(Paragraph("Part C - Optional fields (give if available)", S["h1"]))
    story.append(Paragraph(
        "Leave blank if you do not have the information. Blank optional fields are safe; invented values are not. "
        "Total Marks is not listed here - it is auto-calculated (Internal + External).", S["body"]))
    for filename, _sheet, _purpose, cols in DATASETS:
        rows = field_rows(filename, cols, "OPTIONAL")
        if not rows:
            continue
        story.append(Paragraph(f"{filename}", S["h2"]))
        story.append(make_table(["Field", "Example / format", "What it is for"], rows, [0.28, 0.24, 0.48]))
    story.append(Paragraph("Auto-calculated (do not enter): <b>marks_report_cards.xlsx - Total Marks</b> = Internal Marks + External Marks.", S["body"]))

    # PART D confirmations
    story.append(Paragraph("Part D - Mandatory confirmations and process owners (not Excel columns)", S["h1"]))
    story.append(Paragraph(
        "The school must also give these answers/owners - several app features depend on a named person or rule, "
        "not just file data. Conditional items are mandatory only when their condition applies.", S["body"]))
    story.append(make_table(
        ["Confirmation / owner", "Category", "Details"],
        [[a, b, c] for a, b, c in CONFIRMATIONS],
        [0.36, 0.22, 0.42]))

    story.append(Paragraph("Before sending - final check", S["h1"]))
    for item in [
        "Delete the grey sample row (row 2) in every Excel file; headers untouched.",
        "Every Bus student has an RFID Card UID; every Day Scholar is marked Day Scholar with card/route blank.",
        "Every parent mobile number re-verified (it is the OTP login); links copied exactly from students/parents files; siblings each have a link row.",
        "Class/subject/route wording identical across all files; admission numbers, roll numbers, subject codes, receipt numbers and card UIDs unique and never reused.",
        "No passwords, bus pairing secrets, bank details or Aadhaar/PAN numbers anywhere in the pack.",
        "Complete the privacy sign-off and send only through the provider's secure channel.",
    ]:
        story.append(Paragraph(item, S["bullet"], bulletText="\u2610"))

    doc = BaseDocTemplate(str(OUT), pagesize=A4,
                            leftMargin=MARGIN, rightMargin=MARGIN,
                            topMargin=14 * mm, bottomMargin=16 * mm,
                            title="IntelliAttend - Information Required from School (Mandatory, Essential, Optional)",
                            author="IntelliAttend")
    frame = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height, id="main")
    doc.addPageTemplates([PageTemplate(id="page", frames=[frame], onPage=footer)])
    doc.build(story)
    print(f"wrote {OUT.name} ({OUT.stat().st_size} bytes); counts={counts}; confirmations={len(CONFIRMATIONS)}")


if __name__ == "__main__":
    main()
