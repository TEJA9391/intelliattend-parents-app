"""Build 01_School_Data_Checklist.pdf from 01_School_Data_Checklist.md.

Run with a python that has reportlab:
  python school-onboarding/_build_pdf.py
"""
from pathlib import Path
import re

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.platypus import (
    BaseDocTemplate,
    Frame,
    PageTemplate,
    Paragraph,
    Spacer,
    Table,
    TableStyle,
)

HERE = Path(__file__).parent
SRC = HERE / "01_School_Data_Checklist.md"
OUT = HERE / "01_School_Data_Checklist.pdf"

PAGE_W, PAGE_H = A4
MARGIN = 14 * mm


def clean(text: str) -> str:
    text = text.replace("\u20b9", "Rs.").replace("\u2192", "->").replace("\u2713", "(ok)").replace("\u00d7", "x")
    text = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)
    text = re.sub(r"`([^`]+)`", r"\1", text)
    return text.strip()


def is_table_row(line: str) -> bool:
    return line.strip().startswith("|") and line.strip().endswith("|")


def table_cells(line: str):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def is_separator(line: str) -> bool:
    cells = table_cells(line)
    return bool(cells) and all(re.fullmatch(r":?-{3,}:?", c.replace(" ", "")) for c in cells if c)


styles = {
    "title": ParagraphStyle("title", fontName="Helvetica-Bold", fontSize=20, leading=24, spaceAfter=4 * mm),
    "subtitle": ParagraphStyle("subtitle", fontName="Helvetica-Oblique", fontSize=10.5, leading=14, textColor=colors.HexColor("#475569"), spaceAfter=5 * mm),
    "h1": ParagraphStyle("h1", fontName="Helvetica-Bold", fontSize=15, leading=18, spaceBefore=7 * mm, spaceAfter=3 * mm, textColor=colors.HexColor("#0F172A")),
    "h2": ParagraphStyle("h2", fontName="Helvetica-Bold", fontSize=12.5, leading=15, spaceBefore=6 * mm, spaceAfter=2.5 * mm, textColor=colors.HexColor("#1E293B")),
    "h3": ParagraphStyle("h3", fontName="Helvetica-Bold", fontSize=11, leading=13, spaceBefore=4 * mm, spaceAfter=2 * mm, textColor=colors.HexColor("#334155")),
    "body": ParagraphStyle("body", fontName="Helvetica", fontSize=10, leading=14, spaceAfter=2.5 * mm),
    "quote": ParagraphStyle("quote", fontName="Helvetica-Oblique", fontSize=10, leading=14, spaceAfter=3 * mm, backColor=colors.HexColor("#F1F5F9"), borderPadding=(6, 8, 6)),
    "bullet": ParagraphStyle("bullet", fontName="Helvetica", fontSize=10, leading=14, leftIndent=6 * mm, bulletIndent=2 * mm, spaceAfter=1.5 * mm),
    "cell": ParagraphStyle("cell", fontName="Helvetica", fontSize=7.8, leading=10),
    "cell_h": ParagraphStyle("cell_h", fontName="Helvetica-Bold", fontSize=7.8, leading=10, textColor=colors.white),
}


def footer(canvas, doc):
    canvas.saveState()
    canvas.setFont("Helvetica", 8)
    canvas.setFillColor(colors.HexColor("#64748B"))
    canvas.drawString(MARGIN, 10 * mm, "IntelliAttend Parent App - School Data Checklist")
    canvas.drawRightString(PAGE_W - MARGIN, 10 * mm, f"Page {doc.page}")
    canvas.restoreState()


def build_table(rows):
    ncols = max(len(r) for r in rows)
    usable = PAGE_W - 2 * MARGIN
    if ncols == 5:
        widths = [usable * f for f in (0.20, 0.13, 0.28, 0.17, 0.22)]
    elif ncols == 2:
        widths = [usable * 0.35, usable * 0.65]
    else:
        widths = [usable / ncols] * ncols
    data = []
    for r_idx, row in enumerate(rows):
        style = styles["cell_h"] if r_idx == 0 else styles["cell"]
        data.append([Paragraph(clean(c), style) for c in row])
    table = Table(data, colWidths=widths, repeatRows=1)
    table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#334155")),
        ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
        ("GRID", (0, 0), (-1, -1), 0.4, colors.HexColor("#CBD5E1")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, colors.HexColor("#F8FAFC")]),
        ("TOPPADDING", (0, 0), (-1, -1), 3),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
        ("LEFTPADDING", (0, 0), (-1, -1), 4),
        ("RIGHTPADDING", (0, 0), (-1, -1), 4),
    ]))
    return table


def main():
    story = []
    lines = SRC.read_text(encoding="utf-8").splitlines()
    i = 0
    first_heading = True
    while i < len(lines):
        line = lines[i]
        stripped = line.strip()
        if not stripped or stripped == "---":
            i += 1
            continue
        if is_table_row(line):
            rows = []
            while i < len(lines) and is_table_row(lines[i]):
                if not is_separator(lines[i]):
                    rows.append(table_cells(lines[i]))
                i += 1
            if rows:
                story.append(build_table(rows))
                story.append(Spacer(1, 3 * mm))
            continue
        if stripped.startswith("# "):
            story.append(Paragraph(clean(stripped[2:]), styles["title"]))
            if first_heading:
                story.append(Paragraph(
                    "What information the school must give IntelliAttend to set up the Parent App - "
                    "required and optional items, grouped by feature. Examples use fake sample data only.",
                    styles["subtitle"]))
                first_heading = False
        elif stripped.startswith("## "):
            story.append(Paragraph(clean(stripped[3:]), styles["h2"]))
        elif stripped.startswith("### "):
            story.append(Paragraph(clean(stripped[4:]), styles["h3"]))
        elif stripped.startswith("> "):
            story.append(Paragraph(clean(stripped[2:]), styles["quote"]))
        elif stripped.startswith("- [ ] "):
            story.append(Paragraph(clean(stripped[6:]), styles["bullet"], bulletText="\u2610"))
        elif stripped.startswith("- "):
            story.append(Paragraph(clean(stripped[2:]), styles["bullet"], bulletText="\u2022"))
        elif re.match(r"\d+\.\s", stripped):
            story.append(Paragraph(clean(re.sub(r"^\d+\.\s", "", stripped)), styles["bullet"],
                                     bulletText=stripped.split(".", 1)[0] + "."))
        else:
            story.append(Paragraph(clean(stripped), styles["body"]))
        i += 1

    doc = BaseDocTemplate(str(OUT), pagesize=A4,
                            leftMargin=MARGIN, rightMargin=MARGIN,
                            topMargin=14 * mm, bottomMargin=16 * mm,
                            title="IntelliAttend Parent App - School Data Checklist",
                            author="IntelliAttend")
    frame = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height, id="main")
    doc.addPageTemplates([PageTemplate(id="page", frames=[frame], onPage=footer)])
    doc.build(story)
    print(f"wrote {OUT.name} ({OUT.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
