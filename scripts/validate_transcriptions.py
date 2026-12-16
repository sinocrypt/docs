#!/usr/bin/env python3
"""Validate transcriptions against the original PDFs.

For each sources/<id>/*-zh.adoc transcription, compare normalized Han
content against the original PDF (private-references mirror): the PDF's text
layer when usable, else tesseract OCR (chi_sim) for scanned PDFs.

Reports global and per-page window coverage so missing or garbled sections
are visible. Exit status 0 always; report on stdout.
"""
import argparse
import glob
import os
import re
import subprocess
import sys
import tempfile

import pymupdf

DEFAULT_PDF_DIR = "/tmp/private-references/gmkits/gmt-current"
WIN = 10


def han(s: str) -> str:
    return re.sub(r"[^一-鿿]", "", s)


def adoc_text(path: str) -> str:
    out = []
    for line in open(path, encoding="utf-8"):
        if line.startswith(":") or line.startswith("=") and not line.startswith("=="):
            continue
        if line.strip() in ("|===", "----", "++++", "....", "===="):
            continue
        if line.startswith("//"):
            continue
        out.append(line)
    return han("".join(out))


def pdf_for(doc_id: str, pdf_dir: str):
    m = re.match(r"^gmt-(\d+)(?:-(\d+))?-(\d{4})$", doc_id)
    if not m:
        return None
    num = m.group(1) + ("." + m.group(2) if m.group(2) else "")
    year = m.group(3)
    dirs = [pdf_dir,
            os.path.join(os.path.dirname(pdf_dir), "gmt-abolished"),
            os.path.join(os.path.dirname(pdf_dir), "..", "corpus-2017-2018")]
    pats = [f"GMT {num}-{year}", f"GMT_{num}-{year}", f"GMT {num}-{year}",
            f"gmt-{num}-{year}", f"gmt-{num.replace('.', '-')}-{year}"]
    hits = []
    for d in dirs:
        for f in glob.glob(os.path.join(d, "*.pdf")) + glob.glob(os.path.join(d, "*.PDF")):
            b = os.path.basename(f)
            if any(b.startswith(x) or b.startswith(x.replace(" ", "_")) for x in pats):
                hits.append(f)
    if len(hits) > 1 and doc_id.startswith("gmt-0125-"):
        part = doc_id.split("-")[2]
        pref = [h for h in hits if f"第{part}部分" in h]
        if pref:
            return pref[0]
    return hits[0] if hits else None



def windows(s: str, win: int = WIN, step: int = 5):
    return [s[i:i + win] for i in range(0, max(0, len(s) - win + 1), step)]


def page_coverage(pdf_han: str, trans_han: str) -> float:
    ws = windows(pdf_han)
    if not ws:
        return 1.0
    return sum(1 for w in ws if w in trans_han) / len(ws)


def ocr_page(page, td, idx):
    pix = page.get_pixmap(dpi=150)
    png = os.path.join(td, f"p{idx}.png")
    pix.save(png)
    r = subprocess.run(
        ["tesseract", png, "stdout", "-l", "chi_sim", "--psm", "3"],
        capture_output=True, text=True,
    )
    return r.stdout


def validate(doc_id: str, src: str, pdf_dir: str, use_ocr: bool):
    adoc = glob.glob(os.path.join(src, doc_id, f"{doc_id}-zh.adoc"))
    if not adoc:
        return None
    th = adoc_text(adoc[0])
    pdf = pdf_for(doc_id, pdf_dir)
    if not pdf:
        return (doc_id, None, None, "no-pdf")
    doc = pymupdf.open(pdf)
    texts = [p.get_text() for p in doc]
    scanned = sum(len(han(t)) for t in texts) < 200
    if scanned and not use_ocr:
        return (doc_id, len(doc), None, "scanned-skip")
    covs = []
    ocr_used = 0
    with tempfile.TemporaryDirectory() as td:
        for i, page in enumerate(doc):
            h = han(texts[i])
            c = page_coverage(h, th) if len(h) >= WIN else 0.0
            if use_ocr and (scanned or c < 0.5):
                ho = han(ocr_page(page, td, i))
                co = page_coverage(ho, th) if len(ho) >= WIN else 0.0
                if co > c:
                    c = co
                    ocr_used += 1
            if len(h) >= WIN or ocr_used and c > 0:
                covs.append((i + 1, c))
    if not covs:
        return (doc_id, len(doc), None, "empty")
    total = sum(c for _, c in covs) / len(covs)
    low = [(n, round(c, 2)) for n, c in covs if c < 0.3]
    tag = "ocr" if scanned else ("text+ocr" if ocr_used else "text")
    return (doc_id, len(doc), round(total, 3), f"{tag} low={low[:6]}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default=os.path.join(os.path.dirname(__file__), "..", "sources"))
    ap.add_argument("--pdf-dir", default=DEFAULT_PDF_DIR)
    ap.add_argument("--id", action="append")
    ap.add_argument("--ocr", action="store_true", help="OCR scanned PDFs with tesseract")
    args = ap.parse_args()

    ids = args.id or sorted(
        os.path.basename(os.path.dirname(p))
        for p in glob.glob(os.path.join(args.src, "*", "*-zh.adoc"))
    )
    bad = []
    for doc_id in ids:
        r = validate(doc_id, args.src, args.pdf_dir, args.ocr)
        if r is None:
            continue
        print(f"{r[0]}\tpages={r[1]}\tcov={r[2]}\t{r[3]}", flush=True)
        if r[2] is not None and r[2] < 0.85:
            bad.append(r[0])
    print("LOW-COVERAGE:", " ".join(bad) if bad else "none")


if __name__ == "__main__":
    main()
