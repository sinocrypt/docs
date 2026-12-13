#!/usr/bin/env ruby
# frozen_string_literal: true

# Injects the SinoCrypt unofficial-translation warning bar into every HTML
# page of the built site. The bar links to the official government record of
# the source standard (from catalog.yml). Idempotent: pages already carrying
# the bar are left untouched.

require "yaml"

SITE_DIR = ARGV[0] || "_site"
ROOT = File.expand_path("..", __dir__)
MARKER = 'id="sinocrypt-disclaimer"'

catalog = YAML.safe_load(File.read(File.join(ROOT, "catalog.yml")), permitted_classes: [Date])
STANDARDS = catalog["standards"].to_h { |s| [s["id"], s] }

def standard_id_for(path)
  name = File.basename(path, ".html")
  id = name.sub(/-(zh|en|bilingual)$/, "")
  STANDARDS[id] ? id : nil
end

def official_link(std)
  official = std["official"] || {}
  links = []
  if official["record"]
    links << %(<a href="#{official['record']}">#{official['platform']} — #{std['prefix']} #{std['number']}-#{std['year']}</a>)
  end
  if official["announcement"]
    links << %(<a href="#{official['announcement']}">publication announcement (发布公告)</a>)
  end
  return "" if links.empty?

  %(<p style="margin:.3em 0 0;font-size:.9em;">Official source (官方标准来源): #{links.join(' · ')}</p>)
end

def banner(std)
  status_note =
    if std && std["status"] == "superseded"
      %(<p style="margin:.3em 0 0;font-size:.9em;">Status: superseded by #{std['superseded-by']} (this is a translation of the #{std['prefix']} #{std['number']}-#{std['year']} edition).</p>)
    else
      ""
    end

  <<~HTML
    <div id="sinocrypt-disclaimer" role="alert" style="background:#fff4ce;border-bottom:3px solid #e0a800;color:#5b4a00;font-family:system-ui,-apple-system,sans-serif;padding:12px 20px;text-align:center;line-height:1.5;">
    <p style="margin:0;font-weight:700;">⚠ Unofficial translation — unofficially published for reference purposes only. Not a substitute for the official standard; in case of doubt the official Chinese text prevails.</p>
    <p style="margin:.3em 0 0;font-weight:700;">⚠ 非官方翻译，非官方发布，仅供参考，不能替代官方标准。如有疑义，以中文正式标准文本为准。</p>
    #{status_note}#{official_link(std)}</div>
  HTML
end

html_files = Dir.glob(File.join(SITE_DIR, "**", "*.html"))
abort "no HTML files found under #{SITE_DIR}" if html_files.empty?

injected = skipped = 0
html_files.each do |path|
  html = File.read(path)
  if html.include?(MARKER)
    skipped += 1
    next
  end

  std = STANDARDS[standard_id_for(path)]
  bar = banner(std)

  if (m = html.match(/<body[^>]*>/mi))
    html = html.sub(m[0], "#{m[0]}\n#{bar}")
    File.write(path, html)
    injected += 1
  else
    warn "SKIP (no <body> tag): #{path}"
  end
end

puts "disclaimer: injected=#{injected} skipped=#{skipped}"
