# frozen_string_literal: true

# Profile the MXG semantic stage on sinocrypt documents in one process:
# cold/warm breakdown for a tiny doc, phase timings for a pathological
# table-heavy doc, and per-normalization-pass timings inside Source.parse.

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

$timings = Hash.new(0.0)

def wrap_singleton(target, name, label)
  sc = target.singleton_class
  return unless sc.method_defined?(name) || sc.private_method_defined?(name)

  wrapper = Module.new do
    define_method(name) do |*args, **kwargs, &blk|
      t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        if kwargs.empty?
          super(*args, &blk)
        else
          super(*args, **kwargs, &blk)
        end
      ensure
        $timings[label] += Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
      end
    end
  end
  sc.prepend(wrapper)
end

t0 = clock
require "metanorma-gb"
require "metanorma"
require "moxml"
puts format("require: %.3fs", clock - t0)
puts "Ruby #{RUBY_VERSION}; metanorma #{Metanorma::VERSION}"

ADAPTER = Metanorma::Document::Builder::Source::AsciiDoc

wrap_singleton(Ceradoc::AsciiDoc, :parse, "Ceradoc::AsciiDoc.parse")
wrap_singleton(Ceradoc::AsciiDoc, :parse_to_core,
               "Ceradoc::AsciiDoc.parse_to_core")

%i[
  restore_protected_markers stem_notation reviewer_annotations block_roles
  block_attributes anchor_reftext_ids formula_keys source_callouts
  paragraph_continuations list_item_breaks year_list_continuations
  table_cell_comments nested_lists attach_list_continuations
  merge_sibling_lists merge_definition_list_continuations
  flatten_list_continuations mixed_marker_lists recover_image_blocks
  recover_table_attribute_paragraphs drop_comment_paragraphs
  recover_page_break_roles definition_inline_escapes reviewer_bookmarks
  literal_notes authored_ids bare_cross_references literal_cross_references
  xref_display_children demote_bare_scheme_links repair_space_italics
  bare_link_labels restore_content_newlines repair_stem_continuations
  unescape_stem_content pseudocode_blocks sourcecode_languages
  escaped_backtick_links recover_sourcecode_angles
  collapse_consecutive_line_breaks typography quote_adjacent_monospace
  truncate_malformed_role_spans restore_stem_bracket_markers
  restore_novalid_markers recover_structured_bibitems
  recover_appendix_bibliographies recover_unnumbered_blocks
].each { |name| wrap_singleton(ADAPTER, name, "AsciiDoc.#{name}") }

%w[
  DefinitionLists QuoteIndexes ListItems Footnotes RoleSpans IdentifierMacros
  TermMacros CodeSpans BareLinks Autolinks Bibliographies Spans Italics Bold
  EmphasisSpans TableStyles Tables Links
].each do |name|
  mod = ADAPTER.const_get(name) rescue next
  wrap_singleton(mod, :apply, "#{name}.apply")
  wrap_singleton(mod, :repair_split_links, "Links.repair_split_links") if
    name == "Links"
end

DOCS = [
  ["sources/gmt-0003-5-2012/gmt-0003-5-2012-en.adoc", 2],
  ["sources/gbt-42589-2023/gbt-42589-2023-zh.adoc", 1],
  ["sources/gbt-15843-1-2017/gbt-15843-1-2017-zh.adoc", 1],
].freeze

DOCS.each do |doc, rounds|
  source = File.read(doc, encoding: "UTF-8")
  base_dir = File.dirname(File.expand_path(doc))
  puts "\n=== #{doc} (#{source.bytesize} bytes) ==="

  rounds.times do |round|
    $timings.clear
    t = clock
    core = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, base_dir: base_dir,
              resolve_includes: true, docfile: doc,
    )
    t_source = clock - t

    t = clock
    node = Metanorma::Document::Builder::Attributes.from_document(
      core, filename: doc, backend: "gb", output_dir: nil,
            novalid: true, log: nil, extra_attributes: {},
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

    total = t_source + t_attrs + t_converter + t_build + t_xml
    puts format(
      "round %d: source=%.3fs attrs=%.3fs converter=%.3fs build=%.3fs to_xml=%.3fs total=%.3fs xml=%d bytes",
      round, t_source, t_attrs, t_converter, t_build, t_xml, total,
      xml.bytesize,
    )
    if round.zero? || t_source > 10
      puts "  top Source.parse timings:"
      $timings.sort_by { |_, sec| -sec }.first(18).each do |name, sec|
        puts format("    %-45s %.3fs", name, sec)
      end
    end
  end
end
