"""Generate a 315.2 MB, two-page PDF with a sparse attachment for import checks."""
from pathlib import Path
import sys

destination = Path(sys.argv[1])
destination.parent.mkdir(parents=True, exist_ok=True)
with destination.open("wb") as out:
    out.write(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = []

    def line(text):
        out.write((text + "\n").encode("ascii"))

    def obj(header):
        offsets.append(out.tell())
        line(f"{len(offsets)} 0 obj")
        line(header)
        line("endobj")

    obj("<< /Type /Catalog /Pages 2 0 R /Names << /EmbeddedFiles << /Names [(pad.bin) 7 0 R] >> >> >>")
    obj("<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>")
    for n in [5, 6]:
        obj(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << >> /Contents {n} 0 R >>")
    for n in [112, 196]:
        s = f"0.1 0.25 0.7 rg 72 708 {n} 22 re f"
        obj(f"<< /Length {len(s)} >>\nstream\n{s}\nendstream")
    obj("<< /Type /Filespec /F (pad.bin) /EF << /F 8 0 R >> >>")
    offsets.append(out.tell())
    line("8 0 obj\n<< /Type /EmbeddedFile /Length 315200000 >>\nstream")
    out.seek(315200000, 1)
    line("\nendstream\nendobj")
    xref = out.tell()
    line(f"xref\n0 {len(offsets)+1}\n0000000000 65535 f ")
    for offset in offsets:
        line(f"{offset:010d} 00000 n ")
    line(f"trailer\n<< /Root 1 0 R /Size {len(offsets)+1} >>\nstartxref\n{xref}\n%%EOF")
