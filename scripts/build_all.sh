#!/usr/bin/env bash
# Builds every AsciiDoc source into HTML using the metanorma Docker image
# (GB flavor). Runs JOBS builds concurrently (default: all CPU cores).
# Results: build-report.txt
set -uo pipefail
cd "$(dirname "$0")/.."
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"

rm -f build-report.txt
build_one() {
  local f="$1"
  local log="/tmp/mnbuild-$(basename "$f" .adoc).log"
  if timeout 400 docker run --rm -v "$PWD":/metanorma -w /metanorma \
      -e RUBYOPT="-r/metanorma/scripts/gb_formula_patch.rb -r/metanorma/scripts/lutaml_type_resolution_patch.rb" \
      metanorma/metanorma:latest metanorma -t gb -x html --agree-to-terms --no-install-fonts "$f" > "$log" 2>&1; then
    echo "PASS $f" >> build-report.txt
  else
    echo "FAIL $f" >> build-report.txt
  fi
}

n=0
while IFS= read -r f; do
  build_one "$f" &
  n=$((n+1))
  [ $((n % JOBS)) -eq 0 ] && wait
done < <(find sources -name "*.adoc" | sort)
wait

echo "=== BUILD SUMMARY ==="
sort build-report.txt | uniq -c | awk '{print $2}' | sort | uniq -c
grep -c "^PASS" build-report.txt | xargs echo "passed:"
grep  "^FAIL" build-report.txt || echo "no failures"
