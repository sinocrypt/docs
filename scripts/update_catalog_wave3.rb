#!/usr/bin/env ruby
# frozen_string_literal: true

# Wave-3 (bulk wave A) catalog entries: standards transcribed from the
# gmkits mirror. Titles/dates finalized from agent cover reports.

require "yaml"
require "date"

CATALOG = File.expand_path("../catalog.yml", __dir__)
catalog = YAML.safe_load(File.read(CATALOG), permitted_classes: [Date])
standards = catalog["standards"]

WAVE_A = [
  ["gmt-0005-2021", "0005", 2021, "随机性检测规范", "related", nil],
  ["gmt-0021-2023", "0021", 2023, "动态口令密码应用技术规范", "related", nil],
  ["gmt-0022-2023", "0022", 2023, "IPSec VPN技术规范", "related", nil],
  ["gmt-0024-2023", "0024", 2023, "SSL VPN技术规范", "related", nil],
  ["gmt-0025-2023", "0025", 2023, "SSL VPN网关产品规范", "related", "GM/T 0025-2014"],
  ["gmt-0026-2023", "0026", 2023, "安全认证网关产品规范", "related", "GM/T 0026-2014"],
  ["gmt-0028-2024", "0028", 2024, "密码模块安全要求", "related", nil],
  ["gmt-0033-2023", "0033", 2023, "时间戳接口规范", "related", nil],
]

added = 0
WAVE_A.each do |id, number, year, title, family, supersedes|
  entry = standards.find { |s| s["id"] == id }
  if entry
    entry.delete("placeholder")
    next
  end

  standards << {
    "id" => id, "prefix" => "GM/T", "number" => number, "year" => year,
    "title-zh" => title, "title-en" => nil, "family" => family,
    "identification" => "verified", "status" => "current",
    "published-date" => nil, "official" => {
      "platform" => "全国标准信息公共服务平台 (hbba.sacinfo.org.cn)", "record" => nil, "announcement" => nil,
    },
  }.tap { |h| h["supersedes"] = supersedes if supersedes }
  added += 1
end

File.write(CATALOG, YAML.dump(catalog))
puts "wave-A catalog: added=#{added} total=#{standards.size}"
