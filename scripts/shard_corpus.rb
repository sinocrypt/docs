#!/usr/bin/env ruby
# frozen_string_literal: true

# Split the corpus into shards of roughly equal compile cost.
#
# Round-robin sharding put several of the heaviest documents (2000+ stem
# formulas each, half an hour of semantic-stage work apiece) into shards
# that then overran the job timeout while other shards finished in fifteen
# minutes. The cost model is the measured one: about 30 s per document plus
# about 1 s per stem formula; the assignment is longest-processing-time-
# first, so the heaviest document lands alone in its shard and every shard
# comes out near the same total. The result depends only on the tracked
# sources, so the compile matrix and the verify job compute the same lists.
#
#   ruby scripts/shard_corpus.rb --count 32 --index 7   # paths of shard 7
#   ruby scripts/shard_corpus.rb --count 32 --summary   # one line per shard

require 'optparse'

options = { count: nil, index: nil, summary: false }
OptionParser.new do |o|
  o.on('--count N') { |v| options[:count] = Integer(v) }
  o.on('--index N') { |v| options[:index] = Integer(v) }
  o.on('--summary') { options[:summary] = true }
end.parse!

count = options[:count] or abort '--count is required'
count.positive? or abort '--count must be positive'

BASE_SECONDS = 30
SECONDS_PER_FORMULA = 1.0
FORMULA = /stem:\[|\[asciimath|\[latexmath|asciimath:|latexmath:/i.freeze

docs = Dir['sources/*/*.adoc'].sort.map do |path|
  formulas = File.read(path).scan(FORMULA).size
  [path, BASE_SECONDS + SECONDS_PER_FORMULA * formulas]
end

shards = Array.new(count) { [] }
docs.sort_by { |path, weight| [-weight, path] }.each do |path, weight|
  shard = shards.each_with_index.min_by { |s, i| [s.sum { |_, w| w }, i] }.first
  shard << [path, weight]
end

if options[:summary]
  shards.each_with_index do |s, i|
    minutes = s.sum { |_, weight| weight } / 60
    puts format('shard %<index>2d: %<docs>2d documents, ~%<minutes>3d min',
                index: i, docs: s.size, minutes: minutes)
  end
else
  index = options[:index] or abort '--index is required (or --summary)'
  (0...count).cover?(index) or abort "--index must be in 0...#{count}"
  puts shards[index].map(&:first)
end
