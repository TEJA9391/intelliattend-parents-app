"""Convert 01_School_Data_Checklist.md to .docx (school-facing, plain formatting).

Run with a python that has python-docx:
  python school-onboarding/_build_docx.py
"""
from pathlib import Path
import re
import docx
from docx.shared import Pt

HERE = Path(__file__).parent
SRC = HERE / "01_School_Data_Checklist.md"
OUT = HERE / "01_School_Data_Checklist.docx"


def clean(text: str) -> str:
    text = re.sub(r"\*\*(.+?)\*\*", r"\1", text)
    text = re.sub(r"`([^`]+)`", r"\1", text)
    return text.strip()


def is_table_row(line: str) -> bool:
    return line.strip().startswith("|") and line.strip().endswith("|")


def table_cells(line: str):
    return [clean(c) for c in line.strip().strip("|").split("|")]


def is_separator(line: str) -> bool:
    cells = table_cells(line)
    return all(re.fullmatch(r":?-{3,}:?", c.replace(" ", "")) for c in cells if c) and cells


def main():
    doc = docx.Document()
    style = doc.styles["Normal"]
    style.font.name = "Calibri"
    style.font.size = Pt(11)

    lines = SRC.read_text(encoding="utf-8").splitlines()
    i = 0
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
                table = doc.add_table(rows=0, cols=max(len(r) for r in rows))
                try:
                    table.style = "Table Grid"
                except Exception:
                    pass
                for r_idx, row in enumerate(rows):
                    cells = table.add_row().cells
                    for c_idx, value in enumerate(row):
                        cells[c_idx].text = value
                        if r_idx == 0:
                            for paragraph in cells[c_idx].paragraphs:
                                for run in paragraph.runs:
                                    run.bold = True
                doc.add_paragraph()
            continue

        if stripped.startswith("### "):
            doc.add_heading(clean(stripped[4:]), level=3)
        elif stripped.startswith("## "):
            doc.add_heading(clean(stripped[3:]), level=2)
        elif stripped.startswith("# "):
            doc.add_heading(clean(stripped[2:]), level=1)
        elif stripped.startswith("> "):
            p = doc.add_paragraph(clean(stripped[2:]))
            p.style = doc.styles["Intense Quote"] if "Intense Quote" in doc.styles else p.style
        elif stripped.startswith("- [ ] "):
            doc.add_paragraph(clean(stripped[6:]), style="List Bullet")
        elif stripped.startswith("- "):
            doc.add_paragraph(clean(stripped[2:]), style="List Bullet")
        elif re.match(r"\d+\.\s", stripped):
            doc.add_paragraph(clean(re.sub(r"^\d+\.\s", "", stripped)), style="List Number")
        else:
            doc.add_paragraph(clean(stripped))
        i += 1

    doc.save(OUT)
    print(f"wrote {OUT.name}")


if __name__ == "__main__":
    main()
