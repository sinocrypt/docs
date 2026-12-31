#!/usr/bin/env ruby
# frozen_string_literal: true

# Incremental build helper for the document-model GB HTML build.
#
#   ruby scripts/build_incremental.rb                 print the sources/*.adoc that need building
#   ruby scripts/build_incremental.rb --shard 0/4     print only shard 0 of 4 of that list
#   ruby scripts/build_incremental.rb --mark [adoc…]  record stamps (all built sources, or the given ones)
#
#   --mark --stage DIR copies each marked document's HTML and stamp into DIR,
#   mirroring the repo-relative paths (used by the CI shard artifacts).
#
# A document is up to date when its stamp matches the input-closure digest
# (source + resolved include/embed/glob closure + update registers + local
# assets + compile options + toolchain/Gemfile.lock, from
# Metanorma::Collection::InputClosure) plus the site-chrome YAML digest.
# The stamp directory and the built sources/*/*.html are restored from the
# CI cache between runs. Without metanorma (older bundle), it falls back to
# the source + site-chrome + Gemfile.lock hash.

require "digest"
require "fileutils"

begin
  require "metanorma/collection/input_closure"
rescue LoadError
  nil
end

ROOT = File.expand_path("..", __dir__)
STAMP_DIR = File.join(ROOT, "build-cache")
SIG = Digest::SHA256.file(File.join(ROOT, "Gemfile.lock")).hexdigest[0, 16]
INPUT_CLOSURE = defined?(Metanorma::Collection::InputClosure)

adocs = Dir.glob(File.join(ROOT, "sources", "*", "*.adoc")).sort
stamp_for = ->(adoc) { File.join(STAMP_DIR, adoc.delete_prefix("#{ROOT}/").tr("/", "__") + ".stamp") }
chrome_for = ->(adoc) { adoc.sub(/\.adoc\z/, ".site-chrome.yaml") }
want = lambda do |adoc|
  # The site-chrome YAML (built from catalog.yml) is baked into the page by
  # the HTML engine: a catalog change that alters it must rebuild the page.
  chrome = chrome_for.call(adoc)
  chrome_digest = if File.exist?(chrome)
                    Digest::SHA256.file(chrome).hexdigest[0, 16]
                  else
                    "none"
                  end
  if INPUT_CLOSURE
    closure = Metanorma::Collection::InputClosure.new(
      adoc, root: ROOT,
      compile_options: { type: "gb", extension_keys: [:html] }
    )
    "#{closure.digest}-#{chrome_digest}"
  else
    content = File.read(adoc) +
      (File.exist?(chrome) ? File.read(chrome) : "")
    "#{Digest::SHA256.hexdigest(content)[0, 16]}-#{SIG}"
  end
end
html_for = ->(adoc) { adoc.sub(/\.adoc\z/, ".html") }

args = ARGV.dup
mark = !args.delete("--mark").nil?
shard = nil
if (i = args.index("--shard"))
  args.delete_at(i)
  idx, total = args.delete_at(i).to_s.split("/").map(&:to_i)
  shard = [idx, total]
end
stage = nil
if (i = args.index("--stage"))
  args.delete_at(i)
  stage = File.expand_path(args.delete_at(i).to_s, ROOT)
end

if mark
  FileUtils.mkdir_p(STAMP_DIR)
  targets = if args.empty?
              adocs.select { |adoc| File.exist?(html_for.call(adoc)) }
            else
              args.map { |p| File.expand_path(p, ROOT) }
            end
  marked = 0
  targets.each do |adoc|
    html = html_for.call(adoc)
    next unless File.exist?(html)

    stamp = stamp_for.call(adoc)
    File.write(stamp, want.call(adoc))
    if stage
      [html, stamp].each do |f|
        dest = File.join(stage, f.delete_prefix("#{ROOT}/"))
        FileUtils.mkdir_p(File.dirname(dest))
        FileUtils.cp(f, dest)
      end
    end
    marked += 1
  end
  warn "build_incremental: marked #{marked} documents"
else
  pending = adocs.reject do |adoc|
    stamp = stamp_for.call(adoc)
    File.exist?(html_for.call(adoc)) && File.exist?(stamp) && File.read(stamp).strip == want.call(adoc)
  end
  todo = pending
  if shard
    idx, total = shard
    todo = pending.each_with_index.select { |_, k| k % total == idx }.map(&:first)
  end
  todo.each { |adoc| puts adoc.delete_prefix("#{ROOT}/") }
  warn "build_incremental: #{todo.size} to build" \
       "#{shard ? " (shard #{shard[0]}/#{shard[1]})" : ""}, #{adocs.size - pending.size} up to date"
end
