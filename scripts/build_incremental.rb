#!/usr/bin/env ruby
# frozen_string_literal: true

# Incremental build helper for the document-model GB HTML build.
#
#   ruby scripts/build_incremental.rb          print the sources/*.adoc that need building
#   ruby scripts/build_incremental.rb --mark   record stamps for every source whose HTML exists
#
# A document is up to date when its stamp matches sha256(source) + the engine
# signature (a digest of Gemfile.lock). The stamp directory and the built
# sources/*/*.html are restored from the CI cache between runs.

require "digest"
require "fileutils"

ROOT = File.expand_path("..", __dir__)
STAMP_DIR = File.join(ROOT, ".build-cache")
SIG = Digest::SHA256.file(File.join(ROOT, "Gemfile.lock")).hexdigest[0, 16]

adocs = Dir.glob(File.join(ROOT, "sources", "*", "*.adoc")).sort
stamp_for = ->(adoc) { File.join(STAMP_DIR, adoc.delete_prefix("#{ROOT}/").tr("/", "__") + ".stamp") }
want = ->(adoc) { "#{Digest::SHA256.file(adoc).hexdigest[0, 16]}-#{SIG}" }
html_for = ->(adoc) { adoc.sub(/\.adoc\z/, ".html") }

if ARGV.include?("--mark")
  FileUtils.mkdir_p(STAMP_DIR)
  marked = 0
  adocs.each do |adoc|
    next unless File.exist?(html_for.call(adoc))

    File.write(stamp_for.call(adoc), want.call(adoc))
    marked += 1
  end
  warn "build_incremental: marked #{marked} documents"
else
  todo = adocs.reject do |adoc|
    stamp = stamp_for.call(adoc)
    File.exist?(html_for.call(adoc)) && File.exist?(stamp) && File.read(stamp).strip == want.call(adoc)
  end
  todo.each { |adoc| puts adoc.delete_prefix("#{ROOT}/") }
  warn "build_incremental: #{todo.size} to build, #{adocs.size - todo.size} up to date"
end
