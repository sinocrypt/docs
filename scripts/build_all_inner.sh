#!/usr/bin/env bash
# Runs inside the metanorma Docker image (see build_all.sh): writes the
# per-document site-chrome files, finds the documents whose inputs changed,
# builds them in JOBS parallel chunks with one `metanorma compile
# --file-list` per chunk (the bundle/CLI boot is paid once per chunk
# instead of once per document), marks the successful builds, and prints
# the build summary.
set -uo pipefail
cd "$(dirname "$0")/.."
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"

if [ "${FORCE:-0}" = "1" ]; then rm -rf build-cache; fi

# Per-document site-chrome YAML files (from catalog.yml) read by the HTML
# engine through each source's :html-site-chrome: attribute.
bundle exec ruby scripts/build_site_chrome.rb

rm -f build-report.txt
to_build="$(mktemp)"
bundle exec ruby scripts/build_incremental.rb > "$to_build"
if [ ! -s "$to_build" ]; then
  echo "All documents up to date."
  rm -f "$to_build"
  exit 0
fi
echo "Building $(wc -l < "$to_build" | tr -d ' ') document(s)…"

log_dir="$PWD/build-cache/logs"
result_dir="$(mktemp -d)"
chunk_dir="$(mktemp -d)"
mkdir -p "$log_dir"
awk -v n="$JOBS" -v dir="$chunk_dir" \
  '{print > (dir "/chunk-" ((NR-1) % n) ".txt")}' "$to_build"
export log_dir result_dir

printf '%s\0' "$chunk_dir"/chunk-*.txt | xargs -0 -P "$JOBS" -n 1 bash -c '
  chunk="$1"
  idx="$(basename "$chunk" .txt)"
  log="$log_dir/${idx}.log"
  result="$result_dir/${idx}.result"
  docs="$(cat "$chunk")"
  limit=$((1500 * $(wc -l < "$chunk")))
  if timeout "$limit" bundle exec metanorma compile -t gb -x html \
      --agree-to-terms --no-install-fonts --file-list "$chunk" \
      > "$log" 2>&1; then
    while IFS= read -r f; do
      [ -n "$f" ] && echo "PASS $f"
    done <<< "$docs"
  else
    while IFS= read -r f; do
      [ -n "$f" ] && echo "FAIL $f"
    done <<< "$docs"
  fi > "$result"
' _

cat "$result_dir"/*.result > build-report.txt
pass_list="$result_dir/pass.txt"
grep '^PASS ' build-report.txt | cut -d' ' -f2- > "$pass_list" || true
rm -rf "$chunk_dir" "$to_build"

# Mark only the documents that built successfully: a failed document
# keeps its previous stamp so the next run rebuilds it.
if [ -s "$pass_list" ]; then
  tr '\n' '\0' < "$pass_list" | xargs -0 bundle exec ruby scripts/build_incremental.rb --mark
fi
rm -rf "$result_dir"

echo "=== BUILD SUMMARY ==="
sort build-report.txt | uniq -c | awk '{print $2}' | sort | uniq -c
grep -c "^PASS" build-report.txt | xargs echo "passed:"
grep "^FAIL" build-report.txt || echo "no failures"
