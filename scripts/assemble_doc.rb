#!/usr/bin/env ruby
# frozen_string_literal: true

# Assembles a full Metanorma-GB AsciiDoc document: GB header (from catalog
# metadata) + transcribed/converted body.
#
# usage: assemble_doc.rb --id gmt-0044-1-2016 --lang zh --body body.adoc --out sources/x/y.adoc

require "yaml"
require "optparse"
require "date"

options = {}
OptionParser.new do |o|
  o.on("--id ID") { |v| options[:id] = v }
  o.on("--lang LANG") { |v| options[:lang] = v }
  o.on("--body PATH") { |v| options[:body] = v }
  o.on("--out PATH") { |v| options[:out] = v }
  o.on("--draft") { options[:draft] = true }
end.parse!(ARGV)
%i[id lang body out].each { |k| abort "missing --#{k}" unless options[k] }

catalog = YAML.safe_load(File.read(File.expand_path("../catalog.yml", __dir__)), permitted_classes: [Date])
std = catalog["standards"].find { |s| s["id"] == options[:id] } ||
      catalog["priority-targets"].find { |s| s["id"] == options[:id] } ||
      { "id" => options[:id], "prefix" => "GM/T",
        "number" => options[:id].sub(/^gmt-/, "").sub(/-\d{4}$/, ""),
        "year" => options[:id][/-(\d{4})$/, 1] }

prefix = std["prefix"] || "GM/T"
number = std["number"] || options[:id][/\d[\d.]*/].to_s.sub(/-$/, "")
year   = std["year"] || options[:id][/(\d{4})\z/, 1]
zh_title = std["title-zh"] || std["id"]
en_title = std["title-en"] || std["id"]
lang = options[:lang]

title = lang == "zh" ? zh_title : en_title
script = lang == "zh" ? "Hans" : "Latn"

body = File.read(options[:body])
body = body.gsub(/^(={2,4}) \d+(\.\d+)*\s+/, '\1 ')            # Metanorma auto-numbers clauses
body = body.gsub(/^(={2,4}) \[\[?[A-Za-z0-9_]+\]?\]\s*/, '\1 ') # drop Word/pandoc heading anchors

header = <<~ADOC
  = #{prefix} #{number}—#{year} #{title}
  :docnumber: #{number}
  :edition: 1
  :copyright-year: #{year}
  :language: #{lang}
  :script: #{script}
  :title-main-zh: #{zh_title}
  :title-main-en: #{en_title}
  :technical-committee-type: technical
  :library-ics: 35.040
  :library-ccs: L80
  :scope: sector
  :topic: method
  :prefix: #{prefix}
  :mandate: recommended
  :proposer: 国家密码管理局
  :authority: 国家密码管理局
  :stem:

ADOC

note = ""
if options[:draft]
  note = <<~ADOC

    [NOTE]
    ====
    本文档为机器转录草稿，未经人工校对，仅供参考。
    This document is a machine-transcribed draft, not yet proofread; for reference only.
    ====

  ADOC
end

File.write(options[:out], header + note + body)
puts "assembled #{options[:out]} (#{lang}, #{prefix} #{number}—#{year})"
