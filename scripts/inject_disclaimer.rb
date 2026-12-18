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

def lang_for(path)
  name = File.basename(path, ".html")
  return :bilingual if name.end_with?("-bilingual")
  return :zh if name.end_with?("-zh")
  :en
end

def official_en_url(std)
  std.dig("official", "official-english-text") if std
end

def banner(std, lang)
  official = std && official_en_url(std)
  status_note =
    if std && std["status"] == "superseded"
      %(<p style="margin:.3em 0 0;font-size:.9em;">Status: superseded by #{std['superseded-by']} (this is a translation of the #{std['prefix']} #{std['number']}-#{std['year']} edition).</p>)
    else
      ""
    end

  # Green notice: the page carries the committee's official English text.
  if official && (lang == :en || lang == :bilingual)
    link = %( <a href="#{official}">Published announcement (发布通知)</a>)
    zh_note =
      if lang == :bilingual
        %(<p style="margin:.3em 0 0;font-size:.9em;">The Chinese column is an unofficial machine transcription for reference; the English column is the official text. 中文列为非官方机器转录，仅供参考；英文列为官方英文文本。</p>)
      else
        ""
      end
    return <<~HTML
      <div id="sinocrypt-disclaimer" role="note" style="background:#e7f5e9;border-bottom:3px solid #2e7d32;color:#1b3a1e;font-family:system-ui,-apple-system,sans-serif;padding:12px 20px;text-align:center;line-height:1.5;">
      <p style="margin:0;font-weight:700;">✓ This is the OFFICIAL English translation published by the Cryptography Standardization Technical Committee (密码行业标准化技术委员会). SinoCrypt is not the authoritative site; the official Chinese text prevails in case of doubt.#{link}</p>
      <p style="margin:.3em 0 0;font-weight:700;">✓ 本页为密码行业标准化技术委员会官方英文文本。本站非权威来源；如有疑义，以中文正式标准文本为准。</p>
      #{status_note}#{zh_note}</div>
    HTML
  end

  links = []
  if std
    off = std["official"] || {}
    links << %(<a href="#{off['record']}">#{off['platform']} — #{std['prefix']} #{std['number']}-#{std['year']}</a>) if off["record"]
    links << %(<a href="#{off['announcement']}">publication announcement (发布公告)</a>) if off["announcement"]
  end
  official_link_html = links.empty? ? "" : %(<p style="margin:.3em 0 0;font-size:.9em;">Official source (官方标准来源): #{links.join(' · ')}</p>)

  <<~HTML
    <div id="sinocrypt-disclaimer" role="alert" style="background:#fff4ce;border-bottom:3px solid #e0a800;color:#5b4a00;font-family:system-ui,-apple-system,sans-serif;padding:12px 20px;text-align:center;line-height:1.5;">
    <p style="margin:0;font-weight:700;">⚠ Unofficial translation — unofficially published for reference purposes only. SinoCrypt assumes no responsibility for inaccuracies; this document is not a substitute for the official standard, and in case of doubt the official Chinese text prevails.</p>
    <p style="margin:.3em 0 0;font-weight:700;">⚠ 非官方翻译，非官方发布，仅供参考。本站对翻译不准确之处不承担任何责任；不能替代官方标准，如有疑义，以中文正式标准文本为准。</p>
    #{status_note}#{official_link_html}</div>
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
  bar = banner(std, lang_for(path))

  if (m = html.match(/<body[^>]*>/mi))
    html = html.sub(m[0], "#{m[0]}\n#{bar}")
    File.write(path, html)
    injected += 1
  else
    warn "SKIP (no <body> tag): #{path}"
  end
end

puts "disclaimer: injected=#{injected} skipped=#{skipped}"
