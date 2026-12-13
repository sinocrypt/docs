#!/usr/bin/env bash
# Converts a Word document (translation) to an AsciiDoc body via pandoc.
# usage: docx_to_adoc.sh in.docx out.adoc
set -euo pipefail
in="$1"
out="$2"
pandoc "$in" -f docx -t asciidoc --wrap=none -o "$out"
# drop Word-generated anchor cruft and empty blocks
ruby -i -pe 'gsub(/\[\[_[A-Za-z0-9]+\]\]/, ""); gsub(/\n{3,}/, "\n\n")' "$out" 2>/dev/null || true
echo "wrote $out ($(wc -l < "$out") lines)"
