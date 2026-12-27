"""Independently review the sample output from ci/smoke.sh.

Run python3 ci/check_print.py <simulator-artifact-directory> on the extracted
simulator ZIP. Requires PyMuPDF, NumPy, and Poppler's pdftotext command.
"""

import argparse
import re
import subprocess
import unicodedata
from pathlib import Path

import numpy as np
import pymupdf as pdf


def normalized(text):
    # Preserve the content order, including punctuation, normalizing compatibility
    # glyphs such as full-width ASCII and ignoring line wraps.
    return "".join(unicodedata.normalize("NFKC", text).split())


def poppler(document, index):
    page = str(index + 1)
    output = subprocess.check_output(
        ["pdftotext", "-raw", "-f", page, "-l", page, document.name, "-"]
    )
    return normalized(output.decode("utf-8"))


def mupdf(document, index):
    return normalized(document[index].get_text())


def same_size(page, width, height):
    assert abs(page.rect.width - width) < 0.51, (page.rect, width)
    assert abs(page.rect.height - height) < 0.51, (page.rect, height)


def raster(page, zoom=1):
    px = page.get_pixmap(matrix=pdf.Matrix(zoom, zoom), colorspace=pdf.csRGB, alpha=False)
    return np.frombuffer(px.samples, dtype=np.uint8).reshape(px.height, px.width, 3).astype(np.int16)


def check_ink(page, width):
    # The test stroke in StudyChecks.swift crosses multiple tile boundaries.
    # Two zoom factors prevent one lucky alignment from hiding a pixel seam.
    for zoom in (2, 4):
        red, green, blue = raster(page, zoom).transpose(2, 0, 1)
        mask = ((red > 105) & (green < 105) & (red - green > 77)
                & (red - blue > 33) & (blue - green > 20))
        y = int(mask.sum(axis=1).argmax())
        xs = np.flatnonzero(mask[y])
        assert len(xs) > zoom * width * 0.8
        start, end = xs[0], xs[-1] + 1
        depth = mask[y - 7 * zoom:y + 7 * zoom, start + 5:end - 5].sum(axis=0)
        assert end - start == len(xs) and depth.min() > 1
        assert abs(y / zoom - 540 * width / 794) < 2
        print(f"✓ {zoom}x, continuous stroke, {len(xs)} pixels")


def check_text(source, exported):
    assert not exported.is_repaired
    for original, output in ((1, 0), (0, len(exported) - 1)):
        title = "由导数图像判断函数的单调性" if original == 1 else "从单调区间到极值"
        for extract in (mupdf, poppler):
            expected = extract(source, original)
            assert title in expected
            assert expected == extract(exported, output), (exported.name, output, extract.__name__)
    data = Path(exported.name).read_bytes()
    # For a corrected ToUnicode table check all pixels before and after.
    if b"/Prev " in data:
        previous = data[:data.index(b"%%EOF") + 6]
        matrix = pdf.Matrix(1.3, 1.3)
        # Start both documents cold. A previously rendered 4x JPEG in the
        # reader's image cache can otherwise change the next resampling pass.
        with pdf.open(stream=previous, filetype="pdf") as raw, pdf.open(stream=data, filetype="pdf") as final:
            assert len(raw) == len(final) == len(exported)
            for index, page in enumerate(final):
                assert page.get_pixmap(matrix=matrix).digest == raw[index].get_pixmap(matrix=matrix).digest
    print("✓", Path(exported.name).name, "matched both text engines and rendered pages")


def check(folder):
    docs = {p.stem[9:]: pdf.open(p) for p in folder.glob("practice-*.pdf")}
    for subject in ("chinese", "math", "english", "physics", "chemistry"):
        for page in docs[subject]:
            same_size(page, 1190.55, 841.89)
        r, g, b = raster(docs[subject][0]).transpose(2, 0, 1)
        assert ((r - b > 80) & (r - g > 80)).sum() > 4000
        print("✓", subject, "red A3")
    source, clean, wide, spread = (docs[k] for k in ("source", "clean", "wide", "spread"))
    assert len(clean) == len(wide) == len(source) == 2
    w, h = source[0].rect.width, source[0].rect.height
    for page in clean:
        same_size(page, w, h)
    for index, factor in enumerate((2, 3)):
        same_size(wide[index], w * factor, h)
    same_size(spread[0], w * 1.5, h)
    same_size(spread[-1], w, h)
    assert len(spread) >= 5
    notes = ""
    for i in range(1, len(spread) - 1):
        same_size(spread[i], 595.28, 841.89)
        notes += spread[i].get_text()
    assert notes.count("TXEND") == 1 and "TXEND" in spread[-2].get_text()
    assert list(map(int, re.findall(r"解题记录\s*(\d+)", notes))) == list(range(1, 95))
    for book in (clean, wide):
        assert all("TXEND" not in page.get_text() for page in book)
    print("✓ 94 records, final marker, A4 overflow and attachments")
    check_ink(spread[0], w)
    for doc in (clean, spread, wide):
        check_text(source, doc)


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("Run without -O to enable assertions")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    check(parser.parse_args().folder)
