#!/usr/bin/env ruby
# frozen_string_literal: true

# Assembles _site/ from the per-document HTML builds: copies each document
# into _site/documents/<id>/ and generates a catalog index.html (the document
# library) from catalog.yml, in the SinoCrypt Cipher Folio design.

require "yaml"
require "date"
require "fileutils"

ROOT = File.expand_path("..", __dir__)
SITE = File.join(ROOT, "_site")
FileUtils.mkdir_p(File.join(SITE, "documents"))

catalog = YAML.safe_load(File.read(File.join(ROOT, "catalog.yml")), permitted_classes: [Date])
by_id = catalog["standards"].to_h { |s| [s["id"], s] }

docs = Dir.glob(File.join(ROOT, "sources", "*", "*.html")).reject { |f| f.end_with?(".err.html") }
docs.sort.each do |path|
  id = File.basename(File.dirname(path))
  FileUtils.mkdir_p(File.join(SITE, "documents", id))
  FileUtils.cp(path, File.join(SITE, "documents", id, File.basename(path)))
end

ids = Dir.glob(File.join(SITE, "documents", "*")).map { |d| File.basename(d) }.sort

def esc(s)
  s.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;").gsub('"', "&quot;")
end

STATUS_LABELS = {
  "current" => ["Current", "现行"],
  "superseded" => ["Superseded", "已替代"],
  "to-verify" => ["To verify", "待核实"],
}.freeze

items = ids.map do |id|
  std = by_id[id] || {}
  dir = File.join(SITE, "documents", id)
  files = Dir.glob(File.join(dir, "*.html")).map { |f| File.basename(f) }
  zh = files.find { |f| f.end_with?("-zh.html") }
  en = files.find { |f| f.end_with?("-en.html") }
  bi = files.find { |f| f.end_with?("-bilingual.html") }
  code = "#{std['prefix']} #{std['number']}—#{std['year']}"
  status = std["status"]
  label = STATUS_LABELS[status] || [status.to_s, ""]
  read = []
  read << %(<a class="bi" href="documents/#{esc(id)}/#{esc(bi)}">中 / EN</a>) if bi
  read << %(<a href="documents/#{esc(id)}/#{esc(zh)}">中文</a>) if zh
  read << %(<a href="documents/#{esc(id)}/#{esc(en)}">EN</a>) if en
  off = []
  if (rec = std.dig("official", "record"))
    off << %(<a href="#{esc(rec)}" title="Official government record">记录</a>)
  end
  if (ann = std.dig("official", "announcement"))
    off << %(<a href="#{esc(ann)}" title="Publication announcement">公告</a>)
  end
  sup = std["superseded-by"] ? %(<span class="sl-sup" title="Replaced by">→ #{esc(std['superseded-by'])}</span>) : ""
  zh_title = std["title-zh"].to_s
  en_title = std["title-en"].to_s
  main_title = zh_title.empty? ? (en_title.empty? ? code : en_title) : zh_title
  main_lang = zh_title.empty? ? "en" : "zh-Hans"
  sub_html = zh_title.empty? || en_title.empty? ? "" : %(<span class="sl-en" lang="en">#{esc(en_title)}</span>)
  search = "#{code} #{std['title-zh']} #{std['title-en']} #{status}".downcase
  <<~HTML
    <li class="sl-item" data-search="#{esc(search)}">
      <a class="sl-code" href="documents/#{esc(id)}/#{esc(bi || zh || en || '')}">#{esc(code)}</a>
      <div class="sl-titles">
        <a class="sl-zh" href="documents/#{esc(id)}/#{esc(bi || zh || en || '')}" lang="#{main_lang}">#{esc(main_title)}</a>
        #{sub_html}
      </div>
      <div class="sl-side">
        <span class="sl-badge sl-#{esc(status)}">#{esc(label[0])} <span lang="zh-Hans">#{esc(label[1])}</span></span>
        #{sup}
        <span class="sl-read">#{read.join(' ')}</span>
        <span class="sl-off">#{off.join(' · ')}</span>
      </div>
    </li>
  HTML
end

html = <<~HTML
  <!DOCTYPE html>
  <html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>SinoCrypt — document library</title>
    <meta name="description" content="SinoCrypt document library — bilingual Chinese commercial cryptography standards." />
    <script>
      (function () {
        if (document.documentElement.dataset.theme) return;
        var h = null;
        try { h = localStorage.getItem("sc-theme") || localStorage.getItem("doc-theme"); } catch (e) {}
        if (h === "dark" || h === "oled") { document.documentElement.dataset.theme = "dark"; return; }
        if (h === "light" || h === "sepia") { document.documentElement.dataset.theme = "light"; return; }
        if (window.matchMedia && matchMedia("(prefers-color-scheme: dark)").matches) document.documentElement.dataset.theme = "dark";
      })();
    </script>
    <style id="sinocrypt-index-style">
      :root {
        --sc-ink: #14161b; --sc-ink-2: #4a4f5b; --sc-ink-3: #666b77;
        --sc-paper: #f4efe3; --sc-paper-2: #ece5d6; --sc-panel: #fcf9f1;
        --sc-rule: rgba(20, 22, 27, 0.14); --sc-rule-strong: rgba(20, 22, 27, 0.3);
        --sc-seal: #c8102e; --sc-seal-soft: rgba(200, 16, 46, 0.08);
        --sc-jade: #0e6a4c; --sc-jade-bg: #e2f0e9;
        --sc-amber: #7a5a00; --sc-amber-bg: #fbf0c9; --sc-amber-rule: #c99600;
        --sc-grid: rgba(20, 22, 27, 0.05);
      }
      html[data-theme="dark"] { --sc-grid: rgba(236, 231, 218, 0.05); }
      html { background: var(--sc-paper); }
      body {
        margin: 0; background: var(--sc-paper); color: var(--sc-ink); line-height: 1.65;
        font-family: "IBM Plex Sans", "Noto Sans SC", system-ui, -apple-system, sans-serif;
        -webkit-font-smoothing: antialiased;
        background-image:
          radial-gradient(1100px 520px at 6% -10%, var(--sc-seal-soft), transparent 65%),
          linear-gradient(var(--sc-grid) 1px, transparent 1px),
          linear-gradient(90deg, var(--sc-grid) 1px, transparent 1px);
        background-size: auto, 48px 48px, 48px 48px;
      }
      a { color: inherit; }
      .sl-wrap { max-width: 1180px; margin: 0 auto; padding: 0 1.5rem; }
      .sl-top { display: flex; align-items: center; gap: .75rem; padding: 1.1rem 0; border-bottom: 1px solid var(--sc-rule); }
      .sl-brand { display: inline-flex; align-items: center; gap: .6rem; font-family: "Fraunces", "Noto Serif SC", Georgia, serif; font-weight: 700; font-size: 1.2rem; text-decoration: none; }
      .sl-seal { display: inline-grid; place-items: center; width: 34px; height: 34px; border-radius: 7px; background: var(--sc-seal); color: #fff; font-family: "Noto Serif SC", serif; font-weight: 900; font-size: 17px; line-height: 1; transform: rotate(-3deg); }
      .sl-top nav { margin-left: auto; display: flex; gap: 1rem; font-size: .85rem; flex-wrap: wrap; }
      .sl-top nav a { color: var(--sc-ink-2); text-decoration: none; }
      .sl-top nav a:hover { color: var(--sc-seal); }
      .sl-hero { padding: 3.2rem 0 1.25rem; }
      .sl-eyebrow { font-family: "IBM Plex Mono", ui-monospace, monospace; font-size: 11px; letter-spacing: .16em; text-transform: uppercase; color: var(--sc-ink-3); margin: 0 0 .9rem; }
      .sl-title { font-family: "Fraunces", "Noto Serif SC", Georgia, serif; font-size: clamp(34px, 5vw, 56px); line-height: 1.03; letter-spacing: -.02em; margin: 0; font-weight: 700; text-wrap: balance; }
      .sl-lede { margin: 1rem 0 0; max-width: 52rem; color: var(--sc-ink-2); font-size: 1.02rem; }
      .sl-filter { display: flex; align-items: center; gap: .75rem; margin: 1.75rem 0 .75rem; padding: .65rem 1rem; border: 1px solid var(--sc-rule-strong); border-radius: 10px; background: var(--sc-panel); }
      .sl-filter input { flex: 1 1 auto; min-width: 0; border: 0; background: transparent; color: inherit; font: inherit; font-size: 15px; outline: none; }
      .sl-filter input:focus-visible { outline: 2px solid var(--sc-seal); outline-offset: 2px; border-radius: 4px; }
      .sl-count { font-family: "IBM Plex Mono", ui-monospace, monospace; font-size: 11px; letter-spacing: .08em; text-transform: uppercase; color: var(--sc-ink-3); white-space: nowrap; }
      .sl-list { list-style: none; margin: 0; padding: 0; border-top: 1px solid var(--sc-rule-strong); }
      .sl-item { display: grid; grid-template-columns: 10.5rem minmax(0, 1fr) auto; gap: .35rem 1.25rem; align-items: start; padding: .9rem .25rem; border-bottom: 1px solid var(--sc-rule); }
      .sl-code { font-family: "IBM Plex Mono", ui-monospace, monospace; font-size: 13px; white-space: nowrap; text-decoration: none; padding-top: .15rem; }
      .sl-code:hover { color: var(--sc-seal); }
      .sl-titles { min-width: 0; }
      .sl-zh { display: block; font-family: "Noto Serif SC", serif; font-size: 16px; font-weight: 600; line-height: 1.4; text-decoration: none; }
      .sl-zh:hover { color: var(--sc-seal); }
      .sl-en { display: block; margin-top: .1rem; font-size: 13px; color: var(--sc-ink-2); }
      .sl-side { display: flex; flex-direction: column; align-items: flex-end; gap: .3rem; text-align: right; }
      .sl-badge { font-family: "IBM Plex Mono", ui-monospace, monospace; font-size: 10.5px; letter-spacing: .06em; text-transform: uppercase; padding: .15rem .5rem; border-radius: 999px; border: 1px solid; }
      .sl-current { color: var(--sc-jade); border-color: var(--sc-jade); background: var(--sc-jade-bg); }
      .sl-superseded { color: var(--sc-amber); border-color: var(--sc-amber-rule); background: var(--sc-amber-bg); }
      .sl-sup { font-family: "IBM Plex Mono", ui-monospace, monospace; font-size: 10.5px; color: var(--sc-ink-3); }
      .sl-read { display: flex; gap: .7rem; font-family: "IBM Plex Mono", ui-monospace, monospace; font-size: 11px; white-space: nowrap; }
      .sl-read a { color: var(--sc-ink-2); text-decoration: none; border-bottom: 1px solid var(--sc-rule-strong); padding-bottom: 1px; }
      .sl-read a:hover { color: var(--sc-seal); border-color: var(--sc-seal); }
      .sl-read a.bi { color: var(--sc-seal); font-weight: 600; }
      .sl-off { font-size: 11px; }
      .sl-off a { color: var(--sc-ink-3); text-decoration: underline; text-underline-offset: 2px; }
      .sl-off a:hover { color: var(--sc-seal); }
      .sl-empty { display: none; padding: 1.5rem 0; color: var(--sc-ink-2); }
      .sl-empty.show { display: block; }
      .sl-foot { padding: 2rem 0 3rem; color: var(--sc-ink-3); font-size: 12px; }
      .sl-foot code { font-family: "IBM Plex Mono", ui-monospace, monospace; }
      @media (max-width: 760px) {
        .sl-item { grid-template-columns: 1fr; }
        .sl-side { align-items: flex-start; text-align: left; flex-direction: row; flex-wrap: wrap; align-items: center; gap: .5rem 1rem; }
      }
    </style>
  </head>
  <body>
    <div role="region" aria-label="Disclaimer 免责声明">
      <div id="sinocrypt-disclaimer" class="sc-disclaimer sc-disclaimer-caution" role="alert">
        <p class="sc-d-strong">⚠ Unofficial translation — unofficially published for reference purposes only. Not a substitute for the official standard; in case of doubt the official Chinese text prevails.</p>
        <p class="sc-d-strong">⚠ 非官方翻译，非官方发布，仅供参考，不能替代官方标准。如有疑义，以中文正式标准文本为准。</p>
      </div>
    </div>
    <div class="sl-wrap">
      <header class="sl-top">
        <a class="sl-brand" href="https://www.sinocrypt.org/"><span class="sl-seal" aria-hidden="true">密</span>SinoCrypt</a>
        <nav aria-label="SinoCrypt">
          <a href="https://www.sinocrypt.org/standards/">Standards</a>
          <a href="https://www.sinocrypt.org/about/">About</a>
          <a href="https://github.com/sinocrypt/docs">GitHub</a>
        </nav>
      </header>

      <section class="sl-hero">
        <p class="sl-eyebrow">Document library · 文档库</p>
        <h1 class="sl-title">Every published document.</h1>
        <p class="sl-lede">
          Bilingual (Chinese/English) reference publications of China's SM2, SM3, SM4, SM9 algorithm families and related
          standards — assembled from the AsciiDoc sources and catalog. The curated catalogue lives at
          <a href="https://www.sinocrypt.org/standards/">sinocrypt.org/standards</a>.
        </p>
      </section>

      <div class="sl-filter" role="search">
        <input id="sl-search" type="search" autocomplete="off" placeholder="Search by code, title or status…" aria-label="Search documents" />
        <span class="sl-count" aria-live="polite"><span id="sl-count">#{ids.size}</span> documents</span>
      </div>
      <p id="sl-empty" class="sl-empty">No documents match this search.</p>

      <ul class="sl-list">
        #{items.join("\n")}
      </ul>

      <p class="sl-foot">
        Generated from <code>catalog.yml</code>. Official English texts published by 密码行业标准化技术委员会 are linked from the catalogue where they exist.
        In case of doubt the official Chinese text prevails.
      </p>
    </div>
    <script>
      (function () {
        var input = document.getElementById("sl-search");
        if (!input) return;
        var items = Array.prototype.slice.call(document.querySelectorAll(".sl-item"));
        var count = document.getElementById("sl-count");
        var empty = document.getElementById("sl-empty");
        function apply() {
          var q = (input.value || "").trim().toLowerCase();
          var n = 0;
          items.forEach(function (it) {
            var ok = !q || (it.getAttribute("data-search") || "").indexOf(q) >= 0;
            it.style.display = ok ? "" : "none";
            if (ok) n++;
          });
          if (count) count.textContent = String(n);
          if (empty) empty.classList.toggle("show", n === 0);
        }
        input.addEventListener("input", apply);
        apply();
      })();
    </script>
  </body>
  </html>
HTML

File.write(File.join(SITE, "index.html"), html)
puts "site assembled: #{ids.size} documents, index written"
