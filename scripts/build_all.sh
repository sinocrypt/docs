#!/usr/bin/env bash
# Builds AsciiDoc sources into HTML with the document-model GB HTML stack
# (the Gemfile bundle, installed once into ./vendor) inside the metanorma
# Docker image. Incremental: only sources whose content or the engine
# signature (Gemfile.lock) changed since the last build are rebuilt
# (FORCE=1 clears the stamps and rebuilds everything). Runs JOBS builds
# concurrently (default: all CPU cores). Results: build-report.txt
set -uo pipefail
cd "$(dirname "$0")/.."
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
RUBY_VER="$(docker run --rm metanorma/metanorma:latest ruby -e 'print RbConfig::CONFIG["ruby_version"]')"
DOCKER_ENV=(
  -e RUBYOPT=
  -e BUNDLE_GEMFILE=/metanorma/Gemfile
  -e BUNDLE_PATH=/metanorma/vendor
  -e "MN_BUNDLE_PATH=/metanorma/vendor/ruby/${RUBY_VER}"
)
docker_ruby() {
  docker run --rm -v "$PWD":/metanorma -w /metanorma \
    metanorma/metanorma:latest ruby "$@"
}
docker_bundle_ruby() {
  docker run --rm -v "$PWD":/metanorma -w /metanorma \
    "${DOCKER_ENV[@]}" \
    metanorma/metanorma:latest bundle exec ruby "$@"
}

if [ ! -d "vendor/ruby/${RUBY_VER}" ]; then
  docker run --rm -v "$PWD":/metanorma -w /metanorma \
    "${DOCKER_ENV[@]}" \
    metanorma/metanorma:latest bundle install --jobs 4
fi

if [ "${FORCE:-0}" = "1" ]; then rm -rf build-cache; fi

# Per-document site-chrome YAML files (from catalog.yml) read by the HTML
# engine through each source's :html-site-chrome: attribute.
docker_ruby scripts/build_site_chrome.rb

rm -f build-report.txt
build_one() {
  local f="$1"
  local log="/tmp/mnbuild-$(basename "$f" .adoc).log"
  if timeout 1500 docker run --rm -v "$PWD":/metanorma -w /metanorma \
      "${DOCKER_ENV[@]}" \
      metanorma/metanorma:latest bundle exec metanorma -t gb -x html \
      --agree-to-terms --no-install-fonts "$f" > "$log" 2>&1; then
    echo "PASS $f" >> build-report.txt
  else
    echo "FAIL $f" >> build-report.txt
  fi
}

TO_BUILD="$(mktemp)"
docker_bundle_ruby scripts/build_incremental.rb > "$TO_BUILD"
if [ ! -s "$TO_BUILD" ]; then
  echo "All documents up to date."
  rm -f "$TO_BUILD"
  exit 0
fi
echo "Building $(wc -l < "$TO_BUILD" | tr -d ' ') document(s)…"

n=0
while IFS= read -r f; do
  build_one "$f" &
  n=$((n+1))
  [ $((n % JOBS)) -eq 0 ] && wait
done < "$TO_BUILD"
wait
rm -f "$TO_BUILD"

docker_bundle_ruby scripts/build_incremental.rb --mark

echo "=== BUILD SUMMARY ==="
sort build-report.txt | uniq -c | awk '{print $2}' | sort | uniq -c
grep -c "^PASS" build-report.txt | xargs echo "passed:"
grep "^FAIL" build-report.txt || echo "no failures"
