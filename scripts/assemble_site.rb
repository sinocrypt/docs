#!/usr/bin/env ruby
# frozen_string_literal: true

# Assembles _site/ from the per-document HTML builds: copies each document
# into _site/documents/<id>/ and generates a bilingual catalog index.html
# (with disclaimer and official-source links) from catalog.yml.

require "yaml"
require "date"
require "fileutils"

ROOT = File.expand_path("..", __dir__)
SITE = File.join(ROOT, "_site")
 FileUtils.mkdir_p(File.join(SITE, "documents"))

catalog = YAML.safe_load(File.read(File.join(ROOT, "catalog.yml")), permitted_classes: [Date])
by_id = catalog["standards"].to_h { |s| [s["id"], s] }

docs = Dir.glob(File.join(ROOT, "sources", "*", "*.html")).reject { |f| f.end_with?(".err.html") }
rows = []
docs.sort.each do |path|
  id = File.basename(File.dirname(path))
  FileUtils.mkdir_p(File.join(SITE, "documents", id))
  FileUtils.cp(path, File.join(SITE, "documents", id, File.basename(path)))
end

ids = Dir.glob(File.join(SITE, "documents", "*")).map { |d| File.basename(d) }.sort

def esc(s) = s.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")

rows = ids.filter_map do |id|
  std = by_id[id] || {}
  dir = File.join(SITE, "documents", id)
  files = Dir.glob(File.join(dir, "*.html")).map { |f| File.basename(f) }
  zh = files.find { |f| f.end_with?("-zh.html") }
  en = files.find { |f| f.end_with?("-en.html") }
  bi = files.find { |f| f.end_with?("-bilingual.html") }
  official = std.dig("official", "record")
  announce = std.dig("official", "announcement")
  status = std["status"]
  links = []
  links << %(<a href="documents/#{id}/#{zh}">中文</a>) if zh
  links << %(<a href="documents/#{id}/#{en}">EN</a>) if en
  links << %(<a href="documents/#{id}/#{bi}">中/EN</a>) if bi
  off = []
  off << %(<a href="#{official}">官方记录</a>) if official
  off << %(<a href="#{announce}">公告</a>) if announce
  status_label = { "current" => "现行", "superseded" => "已替代", "to-verify" => "待核实" }[status] || ""
  <<~HTML
    <tr>
      <td><code>#{esc(std['prefix'])} #{esc(std['number'])}—#{esc(std['year'])}</code></td>
      <td>#{esc(std['title-zh'])}</td>
      <td>#{esc(std['title-en'])}</td>
      <td>#{status_label}#{std['superseded-by'] ? " → #{esc(std['superseded-by'])}" : ''}</td>
      <td>#{links.join(' · ')}</td>
      <td>#{off.join(' · ')}</td>
    </tr>
  HTML
end

html = <<~HTML
  <!DOCTYPE html>
  <html lang="zh-Hans">
  <head>
    <meta charset="utf-8"/>
    <meta name="viewport" content="width=device-width, initial-scale=1"/>
    <title>SinoCrypt — Chinese commercial cryptography standards (bilingual, unofficial)</title>
    <style>
      body { font-family: system-ui, -apple-system, "Noto Sans CJK SC", sans-serif; margin: 2rem auto; max-width: 1100px; padding: 0 1rem; color: #222; }
      table { border-collapse: collapse; width: 100%; font-size: .92rem; }
      th, td { border: 1px solid #ddd; padding: .45rem .6rem; text-align: left; vertical-align: top; }
      th { background: #f5f5f5; }
      code { font-size: .85em; }
      #sinocrypt-disclaimer { background: #fff4ce; border-bottom: 3px solid #e0a800; color: #5b4a00; padding: 12px 20px; text-align: center; line-height: 1.5; margin: -2rem -1rem 2rem; }
      #sinocrypt-disclaimer p { margin: .3em 0; }
    </style>
  </head>
  <body>
    <div id="sinocrypt-disclaimer" role="alert">
      <p style="font-weight:700;">⚠ Unofficial translation — unofficially published for reference purposes only. Not a substitute for the official standard; in case of doubt the official Chinese text prevails.</p>
      <p style="font-weight:700;">⚠ 非官方翻译，非官方发布，仅供参考，不能替代官方标准。如有疑义，以中文正式标准文本为准。</p>
    </div>
    <h1>SinoCrypt — Chinese commercial cryptography standards</h1>
    <p>Bilingual (Chinese/English) reference publications of China's SM2, SM3, SM4, SM9 algorithm families and related standards.
    SinoCrypt exists so that the international community can develop cryptographic software for the Chinese market — and to lower
    technical barriers to trade (WTO TBT) through transparency.</p>
    <p>使国际社会能够为中国市场开发可信赖的密码软件；通过透明度降低技术性贸易壁垒（WTO TBT）。</p>
    <h2>Catalog 目录 (#{rows.size} documents)</h2>
    <table>
      <thead><tr><th>Standard</th><th>中文标题</th><th>English title</th><th>Status</th><th>Read</th><th>Official source 官方来源</th></tr></thead>
      <tbody>
      #{rows.join("\n")}
      </tbody>
    </table>
    <p style="margin-top:2rem;font-size:.85em;color:#666;">Machine-transcribed drafts are marked as such inside each document. Official English texts published by 密码行业标准化技术委员会 are linked from the catalog where they exist.
    Generated from <code>catalog.yml</code>.</p>
  </body>
  </html>
HTML

File.write(File.join(SITE, "index.html"), html)
puts "site assembled: #{rows.size} documents, index written"
