#!/usr/bin/env ruby
# frozen_string_literal: true

# Downgrades latexmath:[...] spans to monospace text in a document whose
# formulas trip plurimath in the build container. Math fidelity is restored
# once the formulas are individually cleaned up.

file = ARGV[0]
abort "usage: downgrade_math.rb doc.adoc" unless file

text = File.read(file)
out = +""
i = 0
n = 0
while (start = text.index("latexmath:[", i))
  out << text[i...start]
  j = start + "latexmath:[".length
  depth = 1
  while depth.positive? && j < text.length
    case text[j]
    when "[" then depth += 1
    when "]" then depth -= 1
    end
    j += 1
  end
  abort "unbalanced latexmath at #{start}" if depth.positive?

  formula = text[(start + "latexmath:[".length)...(j - 1)]
  out << "`#{formula.strip}`"
  n += 1
  i = j
end
out << text[i...] if i < text.length

# display math blocks: [stem] + ++++ fences -> literal block
out = out.gsub(/\[(?:stem|latexmath)\][ \t]*\n\+\+\+\+\n(.*?)\n\+\+\+\+/m) do
  n += 1
  "....\n#{Regexp.last_match(1)}\n...."
end

File.write(file, out)
puts "#{file}: downgraded #{n} math spans"
