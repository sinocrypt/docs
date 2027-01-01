# frozen_string_literal: true

# Profile the MXG semantic stage on small sinocrypt documents in one process,
# separating cold first-compile initialization from warm repeated compiles.

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

t0 = clock
require "metanorma/gb"
require "metanorma"
require "moxml"
puts format("require: %.3fs", clock - t0)
puts "Ruby #{RUBY_VERSION}; metanorma #{Metanorma::VERSION}; gb #{Metanorma::Gb::VERSION}"

DOCS = [
  "sources/gmt-0003-5-2012/gmt-0003-5-2012-en.adoc",
  "sources/gmt-0044-5-2016/gmt-0044-5-2016-en.adoc",
].freeze

DOCS.each_with_index do |doc, doc_index|
  source = File.read(doc, encoding: "UTF-8")
  base_dir = File.dirname(File.expand_path(doc))
  puts "\n=== #{doc} ==="

  3.times do |round|
    t = clock
    core = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, base_dir: base_dir,
              resolve_includes: true, docfile: doc,
    )
    t_source = clock - t

    t = clock
    node = Metanorma::Document::Builder::Attributes.from_document(
      core, filename: doc, backend: "gb", output_dir: nil,
            novalid: false, log: nil, extra_attributes: {},
    )
    t_attrs = clock - t

    t = clock
    converter = Metanorma::Document::Builder::FlavorConverter.for("gb", node)
    t_converter = clock - t

    t = clock
    root = Metanorma::Document::Builder.build(
      core,
      root_class: Metanorma::Document::Builder.root_class_for(:gb),
      converter: converter,
      node: node,
    )
    t_build = clock - t

    t = clock
    xml = root.to_xml(declaration: true, encoding: "UTF-8",
                      escape_entities: true, indent: 0)
    t_xml = clock - t

    t = clock
    doc_model = Moxml.new(:leptris).parse(xml)
    doc_model.root&.delete("xmlns")
    validator = converter.validate_class.new(converter)
    validator.validate(doc_model)
    t_validate = clock - t

    total = t_source + t_attrs + t_converter + t_build + t_xml + t_validate
    puts format(
      "round %d: source=%.3fs attrs=%.3fs converter=%.3fs build=%.3fs to_xml=%.3fs validate=%.3fs total=%.3fs",
      round, t_source, t_attrs, t_converter, t_build, t_xml, t_validate, total,
    )
  end
end
