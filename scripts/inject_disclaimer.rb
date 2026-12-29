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
STYLE_ID = "sinocrypt-disclaimer-style"

# The disclaimer styles travel with the bar: the notice is site chrome, not
# reader chrome, so it does not depend on the document theme carrying it (the
# documents library index has no theme stylesheet at all).
STYLE = <<~'CSS'
  <style id="sinocrypt-disclaimer-style">
  #sinocrypt-disclaimer {
    font-family: "IBM Plex Sans", "Noto Sans SC", system-ui, sans-serif;
    padding: 0.7rem 1.25rem;
    text-align: center;
    line-height: 1.55;
    font-size: 0.8rem;
    border-bottom: 1px solid var(--sc-amber-rule, #c99600);
  }
  #sinocrypt-disclaimer.sc-disclaimer-caution {
    background: var(--sc-amber-bg, #fbf0c9);
    border-color: var(--sc-amber-rule, #c99600);
    color: var(--sc-amber, #7a5a00);
  }
  #sinocrypt-disclaimer.sc-disclaimer-official {
    background: var(--sc-jade-bg, #e2f0e9);
    border-color: var(--sc-jade, #0e6a4c);
    color: var(--sc-jade, #0e6a4c);
  }
  #sinocrypt-disclaimer p { margin: 0; }
  #sinocrypt-disclaimer p + p { margin-top: 0.25rem; }
  #sinocrypt-disclaimer .sc-d-strong { font-weight: 600; }
  #sinocrypt-disclaimer .sc-d-note { font-size: 0.92em; opacity: 0.9; }
  #sinocrypt-disclaimer a { color: inherit; text-decoration: underline; text-underline-offset: 2px; }
  </style>
CSS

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
      %(<p class="sc-d-note">Status: superseded by #{std['superseded-by']} (this is a translation of the #{std['prefix']} #{std['number']}-#{std['year']} edition).</p>)
    else
      ""
    end

  # Green notice: the page carries the committee's official English text.
  if official && (lang == :en || lang == :bilingual)
    link = %( <a href="#{official}">Published announcement (发布通知)</a>)
    zh_note =
      if lang == :bilingual
        %(<p class="sc-d-note">The Chinese column is an unofficial machine transcription for reference; the English column is the official text. 中文列为非官方机器转录，仅供参考；英文列为官方英文文本。</p>)
      else
        ""
      end
    return <<~HTML
      <div id="sinocrypt-disclaimer" class="sc-disclaimer sc-disclaimer-official" role="note">
      <p class="sc-d-strong">✓ This is the OFFICIAL English translation published by the Cryptography Standardization Technical Committee (密码行业标准化技术委员会). SinoCrypt is not the authoritative site; the official Chinese text prevails in case of doubt.#{link}</p>
      <p class="sc-d-strong">✓ 本页为密码行业标准化技术委员会官方英文文本。本站非权威来源；如有疑义，以中文正式标准文本为准。</p>
      #{status_note}#{zh_note}</div>
    HTML
  end

  links = []
  if std
    off = std["official"] || {}
    links << %(<a href="#{off['record']}">#{off['platform']} — #{std['prefix']} #{std['number']}-#{std['year']}</a>) if off["record"]
    links << %(<a href="#{off['announcement']}">publication announcement (发布公告)</a>) if off["announcement"]
  end
  official_link_html = links.empty? ? "" : %(<p class="sc-d-note">Official source (官方标准来源): #{links.join(' · ')}</p>)

  <<~HTML
    <div id="sinocrypt-disclaimer" class="sc-disclaimer sc-disclaimer-caution" role="alert">
    <p class="sc-d-strong">⚠ Unofficial translation — unofficially published for reference purposes only. SinoCrypt assumes no responsibility for inaccuracies; this document is not a substitute for the official standard, and in case of doubt the official Chinese text prevails.</p>
    <p class="sc-d-strong">⚠ 非官方翻译，非官方发布，仅供参考。本站对翻译不准确之处不承担任何责任；不能替代官方标准，如有疑义，以中文正式标准文本为准。</p>
    #{status_note}#{official_link_html}</div>
  HTML
end

html_files = Dir.glob(File.join(SITE_DIR, "**", "*.html"))
abort "no HTML files found under #{SITE_DIR}" if html_files.empty?

injected = skipped = styled = 0
html_files.each do |path|
  html = File.read(path)
  original = html.dup
  unless html.include?(%(id="#{STYLE_ID}"))
    if (i = html.rindex("</head>"))
      html = html.insert(i, "#{STYLE}\n")
      styled += 1
    end
  end

  if html.include?(MARKER)
    skipped += 1
  else
    std = STANDARDS[standard_id_for(path)]
    bar = %(<div role="region" aria-label="Disclaimer 免责声明">\n#{banner(std, lang_for(path))}</div>)

    if (m = html.match(/<body[^>]*>/mi))
      html = html.sub(m[0], "#{m[0]}\n#{bar}")
      injected += 1
    else
      warn "SKIP (no <body> tag): #{path}"
    end
  end

  File.write(path, html) if html != original
end

puts "disclaimer: injected=#{injected} skipped=#{skipped} styled=#{styled}"
