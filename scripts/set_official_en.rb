#!/usr/bin/env ruby
# frozen_string_literal: true

# Marks catalog entries as carrying the official 密标委 English text and sets
# the official English titles from the PDF covers.

require "yaml"
require "date"

CATALOG = File.expand_path("../catalog.yml", __dir__)
catalog = YAML.safe_load(File.read(CATALOG), permitted_classes: [Date])

OFFICIAL = {
  "gmt-0002-2012" => ["SM4 Block Cipher Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174734"],
  "gmt-0003-1-2012" => ["SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 1: General", "http://www.gmbz.org.cn/main/postDetail.html?id=20241118111410"],
  "gmt-0003-2-2012" => ["SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 2: Digital Signature Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20241118111410"],
  "gmt-0003-3-2012" => ["SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 3: Key Exchange Protocol", "http://www.gmbz.org.cn/main/postDetail.html?id=20241118111410"],
  "gmt-0003-4-2012" => ["SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 4: Public Key Encryption Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20241118111410"],
  "gmt-0003-5-2012" => ["SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 5: Parameter Definition", "http://www.gmbz.org.cn/main/postDetail.html?id=20241118111410"],
  "gmt-0004-2012" => ["SM3 Cryptographic Hash Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20241118111047"],
  "gmt-0044-1-2016" => ["SM9 Identity-based Cryptographic Algorithms — Part 1: General", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174859"],
  "gmt-0044-2-2016" => ["SM9 Identity-based Cryptographic Algorithms — Part 2: Digital Signature Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174859"],
  "gmt-0044-3-2016" => ["SM9 Identity-based Cryptographic Algorithms — Part 3: Key Exchange Protocol", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174859"],
  "gmt-0044-4-2016" => ["SM9 Identity-based Cryptographic Algorithms — Part 4: Key Encapsulation Mechanism and Public Key Encryption Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174859"],
  "gmt-0044-5-2016" => ["SM9 Identity-based Cryptographic Algorithms — Part 5: Parameter Definition", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174859"],
  "gmt-0001-1-2012" => ["ZUC Stream Cipher Algorithm — Part 1: Algorithm Description", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174530"],
  "gmt-0001-2-2012" => ["ZUC Stream Cipher Algorithm — Part 2: Confidentiality Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174530"],
  "gmt-0001-3-2012" => ["ZUC Stream Cipher Algorithm — Part 3: Integrity Algorithm", "http://www.gmbz.org.cn/main/postDetail.html?id=20250123174530"],
}

changed = 0
OFFICIAL.each do |id, (title_en, url)|
  std = catalog["standards"].find { |s| s["id"] == id }
  abort "missing catalog entry: #{id}" unless std
  std["title-en"] = title_en
  official = std["official"] ||= {}
  official["official-english-text"] = url || "http://www.gmbz.org.cn/main/bzlb.html"
  changed += 1
end

File.write(CATALOG, YAML.dump(catalog))
puts "official EN flags set: #{changed}"
