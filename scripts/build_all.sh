#!/usr/bin/env bash
# Builds every AsciiDoc source into HTML with the document-model GB HTML
# stack (the Gemfile bundle, installed once into ./vendor) inside the
# metanorma Docker image. Runs JOBS builds concurrently (default: all CPU
# cores). Results: build-report.txt
set -uo pipefail
cd "$(dirname "$0")/.."
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
RUBY_VER="$(docker run --rm metanorma/metanorma:latest ruby -e 'print RbConfig::CONFIG["ruby_version"]')"
DOCKER_ENV=(
  -e BUNDLE_GEMFILE=/metanorma/Gemfile
  -e BUNDLE_PATH=/metanorma/vendor
  -e "MN_BUNDLE_PATH=/metanorma/vendor/ruby/${RUBY_VER}"
)

if [ ! -d "vendor/ruby/${RUBY_VER}" ]; then
  docker run --rm -v "$PWD":/metanorma -w /metanorma \
    -e BUNDLE_GEMFILE=/metanorma/Gemfile -e BUNDLE_PATH=/metanorma/vendor \
    -e "MN_BUNDLE_PATH=/metanorma/vendor/ruby/${RUBY_VER}" \
    metanorma/metanorma:latest bundle install --jobs 4
fi

rm -f build-report.txt
build_one() {
  local f="$1"
  local log="/tmp/mnbuild-$(basename "$f" .adoc).log"
  if timeout 400 docker run --rm -v "$PWD":/metanorma -w /metanorma \
      "${DOCKER_ENV[@]}" \
      metanorma/metanorma:latest bundle exec metanorma -t gb -x html \
      --agree-to-terms --no-install-fonts "$f" > "$log" 2>&1; then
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
