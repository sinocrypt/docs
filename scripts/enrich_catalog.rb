#!/usr/bin/env ruby
# frozen_string_literal: true

# Enriches catalog.yml with authoritative data from the 全国标准信息公共服务平台
# (hbba.sacinfo.org.cn) query API: Chinese titles, status, and the verified
# per-standard record URL. Adds entries for standards not yet cataloged.

require "yaml"
require "json"
require "net/http"
require "uri"
require "date"

CATALOG = File.expand_path("../catalog.yml", __dir__)

CODES = %w[
  0001.1 0001.2 0001.3
  0002 0003.1 0003.2 0003.3 0003.4 0003.5 0004 0006
  0009 0010 0015 0034
  0044.1 0044.2 0044.3 0044.4 0044.5
  0046 0047 0048 0049 0050 0051 0052 0053
].freeze

FAMILY = {
  "0001" => "ZUC", "0002" => "SM4", "0003" => "SM2", "0004" => "SM3",
  "0006" => "ZUC", "0009" => "SM2", "0010" => "SM2", "0015" => "SM2",
  "0034" => "SM2", "0044" => "SM9",
}.freeze

def hbba_query(key)
  uri = URI("https://hbba.sacinfo.org.cn/stdQueryList")
  req = Net::HTTP::Post.new(uri)
  req["Content-Type"] = "application/x-www-form-urlencoded; charset=UTF-8"
  req["User-Agent"] = "Mozilla/5.0"
  req.set_form_data("key" => key, "pageNum" => "1", "pageSize" => "20")
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 20, read_timeout: 30) { |h| h.request(req) }
  JSON.parse(res.body)["records"] || []
rescue StandardError => e
  warn "hbba query failed for #{key}: #{e.class}"
  []
end

def slug(code)
  "gmt-#{code.tr('.', '-').downcase}"
end

catalog = YAML.safe_load(File.read(CATALOG), permitted_classes: [Date])
standards = catalog["standards"]

added = updated = 0
CODES.each do |code|
  records = []
  ["GM/T #{code}", "#{code}", "#{code}-2012", "#{code}-2016", "GM/T #{code}-2012", "GM/T #{code}-2016"].each do |key|
    records = hbba_query(key)
    break unless records.empty?
  end
  rec = records.find { |r| r["code"].to_s.include?(code) } || records.first
  next puts "no hbba record for GM/T #{code}" unless rec

  year = rec["code"][/-(\d{4})\z/, 1] || "2016"
  id = "#{slug(code)}-#{year}"
  status = case rec["status"]
           when "现行" then "current"
           when /废止/ then "superseded"
           else "to-verify"
           end
  entry = standards.find { |s| s["id"] == id }

  data = {
    "title-zh" => rec["chName"],
    "status" => status,
    "official" => {
      "platform" => "全国标准信息公共服务平台 (hbba.sacinfo.org.cn)",
      "record" => "https://hbba.sacinfo.org.cn/stdDetail/#{rec['pk']}",
    },
  }

  if entry
    data.each do |k, v|
      if k == "official"
        entry["official"] = (entry["official"] || {}).merge(v)
      elsif entry[k].nil? || entry[k] == "to-verify"
        entry[k] = v
      end
    end
    updated += 1
  else
    standards << {
      "id" => id, "prefix" => "GM/T", "number" => code, "year" => year.to_i,
      "title-en" => nil, "family" => FAMILY[code.split(".").first] || "related",
      "identification" => "unverified",
    }.merge(data)
    added += 1
  end
end

File.write(CATALOG, YAML.dump(catalog))
puts "catalog enriched: added=#{added} updated=#{updated} total=#{standards.size}"
