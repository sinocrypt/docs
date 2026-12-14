#!/usr/bin/env ruby
# frozen_string_literal: true

# Wave-2 catalog update: exact titles/dates from the vision-transcription
# reports, the GM/T 0009-2023 entry, and placeholder entries for announced
# new editions (公告第54号) plus current editions not yet published here.

require "yaml"
require "date"

CATALOG = File.expand_path("../catalog.yml", __dir__)
catalog = YAML.safe_load(File.read(CATALOG), permitted_classes: [Date])
standards = catalog["standards"]

UPDATED = {
  "gmt-0034-2014" => ["基于SM2密码算法的证书认证系统密码及其相关安全技术规范", "Specifications of cryptograph and related security technology for certification system based on SM2 cryptographic algorithm", "2014-02-13"],
  "gmt-0046-2016" => ["金融数据密码机检测规范", "Test specification for financial cryptographic server", "2016-12-23"],
  "gmt-0047-2016" => ["安全电子签章密码检测规范", "Cryptography test specification for secure electronic seal", "2016-12-23"],
  "gmt-0048-2016" => ["智能密码钥匙密码检测规范", "Cryptography test specification for cryptographic smart token", "2016-12-23"],
  "gmt-0049-2016" => ["密码键盘密码检测规范", "Cryptography test specification for EPP", "2016-12-23"],
  "gmt-0050-2016" => ["密码设备管理 设备管理技术规范", "Cryptography device management — Specification of device management technology", "2016-12-23"],
  "gmt-0051-2016" => ["密码设备管理 对称密钥管理技术规范", "Cryptography device management — Technical specification of symmetric key management", "2016-12-23"],
  "gmt-0052-2016" => ["密码设备管理 VPN设备监察管理规范", "Cryptographic equipment management — Monitoring management specification of VPN equipment", "2016-12-23"],
  "gmt-0053-2016" => ["密码设备管理 远程监控与合规性检验接口数据规范", "Cryptography device management — Remote monitoring and compliance inspection interface data specification", "2016-12-23"],
  "gmt-0003-1-2012" => ["SM2椭圆曲线公钥密码算法 第1部分：总则", nil, "2012-03-21"],
  "gmt-0003-2-2012" => ["SM2椭圆曲线公钥密码算法 第2部分：数字签名算法", nil, "2012-03-21"],
  "gmt-0003-3-2012" => ["SM2椭圆曲线公钥密码算法 第3部分：密钥交换协议", nil, "2012-03-21"],
  "gmt-0003-4-2012" => ["SM2椭圆曲线公钥密码算法 第4部分：公钥加密算法", nil, "2012-03-21"],
  "gmt-0003-5-2012" => ["SM2椭圆曲线公钥密码算法 第5部分：参数定义", nil, "2012-03-21"],
  "gmt-0004-2012" => ["SM3密码杂凑算法", nil, "2012-03-21"],
  "gmt-0002-2012" => ["SM4分组密码算法", nil, "2012-03-21"],
  "gmt-0001-1-2012" => ["祖冲之序列密码算法 第1部分：算法描述", nil, "2012-03-21"],
  "gmt-0001-2-2012" => ["祖冲之序列密码算法 第2部分：基于祖冲之算法的机密性算法", nil, "2012-03-21"],
  "gmt-0001-3-2012" => ["祖冲之序列密码算法 第3部分：基于祖冲之算法的完整性算法", nil, "2012-03-21"],
}

UPDATED.each do |id, (zh, en, date)|
  std = standards.find { |s| s["id"] == id }
  next puts "MISSING entry #{id}" unless std

  std["title-zh"] = zh
  std["title-en"] = en if en && (std["title-en"].nil? || std["title-en"].to_s.empty?)
  std["published-date"] = date
  std["status"] = "current" if std["status"] == "to-verify"
end

# GM/T 0009-2023 (new edition, zh transcribed)
unless standards.any? { |s| s["id"] == "gmt-0009-2023" }
  standards << {
    "id" => "gmt-0009-2023", "prefix" => "GM/T", "number" => "0009", "year" => 2023,
    "title-zh" => "SM2密码算法使用规范", "title-en" => "SM2 cryptography algorithm application specification",
    "family" => "SM2", "identification" => "verified", "status" => "current",
    "published-date" => "2023-12-04", "implemented-date" => "2024-06-01",
    "supersedes" => "GM/T 0009-2012",
    "official" => { "platform" => "全国标准信息公共服务平台 (hbba.sacinfo.org.cn)", "record" => nil, "announcement" => nil },
  }
end

# Placeholders: announced new editions (公告第54号, effective 2026-07-01) and
# current editions available in the reference archive but not yet transcribed.
ANNO54 = "https://www.oscca.gov.cn/sca/xwdt/2026-01/05/content_1061311.shtml"
PLACEHOLDERS = [
  ["gmt-0044-1-2025", "0044.1", 2025, "SM9标识密码算法 第1部分：总则", "SM9", ANNO54, "GM/T 0044.1-2016"],
  ["gmt-0044-2-2025", "0044.2", 2025, "SM9标识密码算法 第2部分：数字签名算法", "SM9", ANNO54, "GM/T 0044.2-2016"],
  ["gmt-0044-3-2025", "0044.3", 2025, "SM9标识密码算法 第3部分：密钥交换协议", "SM9", ANNO54, "GM/T 0044.3-2016"],
  ["gmt-0044-4-2025", "0044.4", 2025, "SM9标识密码算法 第4部分：密钥封装机制和公钥加密算法", "SM9", ANNO54, "GM/T 0044.4-2016"],
  ["gmt-0044-5-2025", "0044.5", 2025, "SM9标识密码算法 第5部分：参数定义", "SM9", ANNO54, "GM/T 0044.5-2016"],
  ["gmt-0053-2025", "0053", 2025, "密码设备管理 远程监控与合规性检验接口数据规范", "related", ANNO54, "GM/T 0053-2016"],
  ["gmt-0144-2025", "0144", 2025, "基于SM2密码算法的协同签名技术规范", "SM2", ANNO54, nil],
  ["gmt-0145-2025", "0145", 2025, "基于SM2密码算法的协同签名系统检测规范", "SM2", ANNO54, nil],
  ["gmt-0031-2025", "0031", 2025, "安全电子签章密码技术规范", "related", ANNO54, "GM/T 0031-2014"],
  ["gmt-0035-1-2025", "0035.1", 2025, "射频识别系统密码应用技术要求 第1部分：密码安全保护框架及安全级别", "related", ANNO54, "GM/T 0035.1-2014"],
  ["gmt-0046-2024", "0046", 2024, "金融数据密码机检测规范", "related", nil, "GM/T 0046-2016"],
  ["gmt-0047-2024", "0047", 2024, "安全电子签章密码检测规范", "related", nil, "GM/T 0047-2016"],
  ["gmt-0010-2023", "0010", 2023, "SM2密码算法加密签名消息语法规范", "SM2", nil, "GM/T 0010-2012"],
  ["gmt-0006-2023", "0006", 2023, "密码应用标识规范", "related", nil, "GM/T 0006-2012"],
  ["gmt-0001-4-2024", "0001.4", 2024, "祖冲之序列密码算法 第4部分：鉴别式加密机制", "ZUC", nil, nil],
]

PLACEHOLDERS.each do |id, number, year, title, family, announcement, supersedes|
  next if standards.any? { |s| s["id"] == id }

  entry = {
    "id" => id, "prefix" => "GM/T", "number" => number, "year" => year,
    "title-zh" => title, "title-en" => nil, "family" => family,
    "identification" => "verified", "status" => "current",
    "placeholder" => true,
    "official" => { "platform" => "全国标准信息公共服务平台 (hbba.sacinfo.org.cn)", "record" => nil, "announcement" => announcement },
  }
  entry["supersedes"] = supersedes if supersedes
  standards << entry
end

File.write(CATALOG, YAML.dump(catalog))
puts "catalog: #{standards.size} standards (placeholders: #{standards.count { |s| s['placeholder'] }})"
