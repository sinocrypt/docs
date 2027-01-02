#!/usr/bin/env bash
# Builds AsciiDoc sources into HTML with the document-model GB HTML stack
# (the Gemfile bundle, installed once into ./vendor) inside the metanorma
# Docker image. Incremental: only sources whose content or the engine
# signature (Gemfile.lock) changed since the last build are rebuilt
# (FORCE=1 clears the stamps and rebuilds everything). Runs JOBS builds
# concurrently (default: all CPU cores). Results: build-report.txt; per
# chunk compile logs are kept under build-cache/logs/.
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

if [ ! -d "vendor/ruby/${RUBY_VER}" ]; then
  docker run --rm -v "$PWD":/metanorma -w /metanorma \
    "${DOCKER_ENV[@]}" \
    metanorma/metanorma:latest bundle install --jobs 4
fi

# One container runs the whole incremental build: site chrome, the
# document list, JOBS parallel chunks (each chunk is one `metanorma
# compile --file-list` invocation), stamp marking and the summary.
docker run --rm -v "$PWD":/metanorma -w /metanorma \
  "${DOCKER_ENV[@]}" \
  -e "JOBS=${JOBS}" \
  -e "FORCE=${FORCE:-0}" \
  metanorma/metanorma:latest bash scripts/build_all_inner.sh
