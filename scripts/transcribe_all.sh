#!/usr/bin/env bash
# Bulk transcription/conversion of all locally available standards into
# Metanorma-GB AsciiDoc sources under sources/.
#
# usage: scripts/transcribe_all.sh   (run from repo root)
set -uo pipefail
cd "$(dirname "$0")/.."

CORPUS=/Users/mulgogi/src/sinocrypt
WORK=/tmp/sinocrypt-bodies
mkdir -p "$WORK"
ok=0; fail=0

pdf_to_doc() { # id lang pdf outdir draft
  local id="$1" lang="$2" pdf="$3" draft="$4"
  local dir="sources/$id"
  mkdir -p "$dir"
  if ! ruby scripts/transcribe_pdf.rb --pdf "$pdf" --out "$WORK/$id-$lang.adoc" > /dev/null 2>&1; then
    echo "FAIL transcribe $id $lang"; fail=$((fail+1)); return
  fi
  ruby scripts/clean_body.rb "$WORK/$id-$lang.adoc" > /dev/null
  [ "$(wc -c < "$WORK/$id-$lang.adoc")" -lt 400 ] && { echo "SKIP $id $lang (no text layer)"; rm -f "$WORK/$id-$lang.adoc"; return; }
  local draftflag=""; [ "$draft" = draft ] && draftflag="--draft"
  ruby scripts/assemble_doc.rb --id "$id" --lang "$lang" --body "$WORK/$id-$lang.adoc" --out "$dir/$id-$lang.adoc" $draftflag > /dev/null && ok=$((ok+1)) || { echo "FAIL assemble $id $lang"; fail=$((fail+1)); }
}

docx_to_doc() { # id lang docx draft
  local id="$1" lang="$2" docx="$3" draft="$4"
  local dir="sources/$id"
  mkdir -p "$dir"
  pandoc "$docx" -f docx -t asciidoc --wrap=none -o "$WORK/$id-$lang.adoc" 2>/dev/null || { echo "FAIL pandoc $id $lang"; fail=$((fail+1)); return; }
  ruby scripts/clean_body.rb "$WORK/$id-$lang.adoc" > /dev/null
  local draftflag=""; [ "$draft" = draft ] && draftflag="--draft"
  ruby scripts/assemble_doc.rb --id "$id" --lang "$lang" --body "$WORK/$id-$lang.adoc" --out "$dir/$id-$lang.adoc" $draftflag > /dev/null && ok=$((ok+1)) || { echo "FAIL assemble $id $lang"; fail=$((fail+1)); }
}

html_to_doc() { # id lang html draft
  local id="$1" lang="$2" html="$3" draft="$4"
  local dir="sources/$id"
  mkdir -p "$dir"
  pandoc "$html" -f html -t asciidoc --wrap=none -o "$WORK/$id-$lang.adoc" 2>/dev/null || { echo "FAIL pandoc-html $id $lang"; fail=$((fail+1)); return; }
  ruby scripts/clean_body.rb "$WORK/$id-$lang.adoc" > /dev/null
  local draftflag=""; [ "$draft" = draft ] && draftflag="--draft"
  ruby scripts/assemble_doc.rb --id "$id" --lang "$lang" --body "$WORK/$id-$lang.adoc" --out "$dir/$id-$lang.adoc" $draftflag > /dev/null && ok=$((ok+1)) || { echo "FAIL assemble $id $lang"; fail=$((fail+1)); }
}

# --- SM9 2016 (5 parts): zh draft from PDF, en from Word translation ---
for n in 1 2 3 4 5; do
  pdf_to_doc  "gmt-0044-$n-2016" zh "$CORPUS/gmt-0044/original/SM9_$n.pdf" draft
  docx_to_doc "gmt-0044-$n-2016" en "$CORPUS/gmt-0044/SM9 translations final cleaned/$(ls "$CORPUS/gmt-0044/SM9 translations final cleaned/" | grep "^Part ${n}_.*docx$" | head -1)" clean
done

# --- SM2 GM/T 0003.1-.5-2012: official English texts (local PDFs) ---
pdf_to_doc gmt-0003-1-2012 en "$CORPUS/sm2-english/1532401673134070738.pdf" draft
pdf_to_doc gmt-0003-2-2012 en "$CORPUS/sm2-english/1532401673138056311.pdf" draft
pdf_to_doc gmt-0003-3-2012 en "$CORPUS/sm2-english/1532401673149005052.pdf" draft
pdf_to_doc gmt-0003-4-2012 en "$CORPUS/sm2-english/1532401673367034870.pdf" draft
pdf_to_doc gmt-0003-5-2012 en "$CORPUS/sm2-english/1532401863206085511.pdf" draft

# --- SM3 / SM4 official English (gmbz.org.cn downloads) ---
[ -f /tmp/gmbz/sm3-gmt0004-2012-en.pdf ] && pdf_to_doc gmt-0004-2012 en /tmp/gmbz/sm3-gmt0004-2012-en.pdf draft
[ -f /tmp/gmbz/sm4-gmt0002-2012-en.pdf ] && pdf_to_doc gmt-0002-2012 en /tmp/gmbz/sm4-gmt0002-2012-en.pdf draft
[ -f /tmp/gmbz/zuc-gmt0001-2012-en.pdf ] && pdf_to_doc gmt-0001-2012 en /tmp/gmbz/zuc-gmt0001-2012-en.pdf draft

# --- GM/T 0015-2012: existing 2018 adoc conversion (zh/en) ---
mkdir -p sources/gmt-0015-2012
cp "$CORPUS/gmt-0015-2012/gmt-0015-2012-zh.adoc" sources/gmt-0015-2012/ && ok=$((ok+1))
cp "$CORPUS/gmt-0015-2012/gmt-0015-2012-en.adoc" sources/gmt-0015-2012/ && ok=$((ok+1))

# --- GM/T 0010-2012: 2018 HTML outputs -> adoc drafts ---
html_to_doc gmt-0010-2012 zh "$CORPUS/gmt-0010-2012/index-zh.html" draft
html_to_doc gmt-0010-2012 en "$CORPUS/gmt-0010-2012/index.html" draft

# --- GM/T 0034-2014 + GMT 0046..0053-2016: zh drafts from named PDFs ---
pdf_to_doc gmt-0034-2014 zh "$CORPUS/gmt-0034-2014-raw.PDF" draft
for n in 0046 0047 0048 0049 0050 0051 0052 0053; do
  f=$(ls "$CORPUS"/GMT\ $n-2016*.pdf 2>/dev/null | head -1)
  [ -n "$f" ] && pdf_to_doc "gmt-$n-2016" zh "$f" draft
done

echo "DONE: ok=$ok fail=$fail"
ls sources/ | tr '\n' ' '
