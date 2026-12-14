#!/usr/bin/env ruby
# frozen_string_literal: true

# Transcribes a text-layer PDF (via pdftotext) of a Chinese standard into an
# AsciiDoc body: clause headings from numbered headings, wrapped lines joined
# into paragraphs, running headers/page numbers stripped. Formulas are kept as
# literal paragraphs (draft quality).

require "optparse"

options = {}
OptionParser.new do |o|
  o.on("--pdf PATH") { |v| options[:pdf] = v }
  o.on("--out PATH") { |v| options[:out] = v }
  o.on("--title TITLE") { |v| options[:title] = v }
end.parse!(ARGV)
abort "usage: transcribe_pdf.rb --pdf in.pdf --out body.adoc" unless options[:pdf] && options[:out]

text = `pdftotext -enc UTF-8 "#{options[:pdf]}" -`
abort "pdftotext failed on #{options[:pdf]}" unless $?.success?

STD_NUMBER = options[:pdf][%r{GM[T]?\s?[\d.]+[-—]\d{4}}i]
DOC_TITLE = options[:title]

PAGE_NUM = %r{\A\s*\d+\s*\z}
ICS_LINE = %r{\A\s*I\s*C\s*S\s*\d}i
COVER_COUNTRY = %r{\A\s*中\s*华\s*人\s*民\s*共\s*和\s*国}
ANNEX = %r{\A\s*附\s*录\s*[A-Z]}
FRONT_BACK = %r{\A\s*(前\s*言|引\s*言|参考文献)\s*\z}
NUMBERED = %r{\A\s*(\d+(?:\.\d+)*)\s+(\S.*)$}
HAN_END = %r{\p{Han}\z}
HAN_START = %r{\A\p{Han}}

def smart_join(lines)
  lines.reduce("") do |acc, l|
    if acc.empty?
      l
    elsif acc =~ HAN_END || l =~ HAN_START
      acc + l
    else
      acc + " " + l
    end
  end
end

out = []
buf = []
flush = lambda do
  return if buf.empty?

  joined = smart_join(buf)
  out << joined unless joined.strip.empty?
  buf.clear
end

lines = text.split("\n").map { |l| l.sub(%r{\s+$}, "") }

lines.each_with_index do |line, idx|
  next_line = lines[idx + 1].to_s.strip

  next if line =~ PAGE_NUM                                       # page number
  next if STD_NUMBER && line.include?(STD_NUMBER) && line.length < 60 && !line.include?("。") # running header
  # gmbz-style running header: the document title alone on a line
  next if DOC_TITLE && line.strip == DOC_TITLE
  next if line =~ %r{\A(Issued|Translated|Published) on}i        # cover dates
  next if line =~ ICS_LINE                                       # ICS cover line
  next if line =~ COVER_COUNTRY && line.length < 40              # cover country line
  next if line =~ %r{\A\s*(GB|GM)\s*/?\s*T?\s*\d} && line.strip.length < 14 # cover designation

  if line.strip.empty?
    flush.call
    next
  end

  if line =~ ANNEX && line.length < 50
    flush.call
    title = line.sub(%r{\A\s*附\s*录\s*}, "").strip
    out << "" << "== 附录 #{title}"
    next
  end

  # English annex: "Annex A" followed by "(informative)" and title lines
  if line =~ %r{\AAnnex\s+[A-Z]\s*\z}
    tail_parts = []
    2.times do |off|
      cand = lines[idx + 1 + off].to_s.strip
      break if cand.empty? || cand.length >= 60 || cand =~ %r{\A\d+(\.\d+)*\s*\z}
      tail_parts << cand
      lines[idx + 1 + off] = ""
    end
    flush.call
    out << "" << "== #{line.strip} #{tail_parts.join(' ')}".strip
    next
  end

  if line =~ FRONT_BACK || line.strip =~ %r{\A(Foreword|Introduction|Bibliography|目\s*次|Contents)\s*\z}
    label = Regexp.last_match(1).to_s
    flush.call
    out << "" << "== #{label.gsub(%r{\s+}, '')}"
    next
  end

  # numbered clause heading, same line: "1 Scope" / "5.1 General"
  if (m = line.match(NUMBERED))
    num = m[1]
    rest = m[2].strip
    words = rest.scan(/\p{Han}|[A-Za-z]/).size
    mathish = rest.match?(/[=^×÷]|\d\^[A-Za-z]|[a-z]\d{2,}/)
    sentenceish = rest.match?(/[，。：]/)
    if rest.length < 45 && words >= 2 && !mathish && !sentenceish && num.split(".").size <= 3
      flush.call
      level = num.split(".").size + 1
      out << "" << ("=" * level) + " #{num} #{rest}"
      next
    end
  end

  # gmbz style: clause number alone on a line, title on the next line
  if line =~ %r{\A(\d+(?:\.\d+)*)\s*\z} && next_line.match?(/\A[[:alpha:]\p{Han}]/)
    num = Regexp.last_match(1)
    titleish = next_line.length < 60 && !next_line.end_with?(".", "。", "：", ":") && next_line.scan(/[A-Za-z]|\p{Han}/).size >= 2
    if titleish && num.split(".").size <= 3
      flush.call
      level = num.split(".").size + 1
      out << "" << ("=" * level) + " #{num} #{next_line}"
      lines[idx + 1] = ""
      next
    end
  end

  buf << line.strip
end
flush.call

File.write(options[:out], out.join("\n") + "\n")
puts "wrote #{options[:out]} (#{out.size} blocks)"
