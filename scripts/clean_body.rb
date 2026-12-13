#!/usr/bin/env ruby
# frozen_string_literal: true

# Cleans a converted/transcribed body before assembly: drops table-of-contents
# remnants (dot leaders, pandoc TOC links), Word anchors, and excess blanks.

input = ARGV[0]
abort "usage: clean_body.rb body.adoc" unless input

body = File.read(input)
original = body.size

body = body.gsub(/^link:#.*\]\s*$/, "")            # pandoc TOC entries
body = body.gsub(/^.*\.{6,}.*$/, "")                # dot-leader TOC lines
body = body.gsub(/^\s*(目\s*次|Contents?)\s*$/, "")  # TOC titles
body = body.gsub(/^\[\[_Toc\d+\]\].*$/, "")         # Word bookmark anchors
body = body.gsub(/\[\[[A-Za-z0-9_]{6,}\]\]/, "")    # stray anchors
body = body.gsub(/\\middle\s*\|/, "|")               # plurimath cannot parse \middle|
body = body.gsub(/\\middle\s*\\vert/, "|")
body = body.gsub(/\n{3,}/, "\n\n")                  # collapse blanks
body = body.gsub(/\A\s+/, "")                       # leading blanks

File.write(input, body)
puts "cleaned #{input}: #{original} -> #{body.size} bytes"
