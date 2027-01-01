# frozen_string_literal: true

# Profile the MXG GB path on sinocrypt documents in one process:
# - require breakdown (inclusive/exclusive per required file)
# - cold/warm breakdown of the semantic stages, with per-stage autoloads
# - per-normalization-pass timings inside Source.parse
# - per-builder method timings on the warm path

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

$stage = :require
$require_by_stage = Hash.new { |h, k| h[k] = Hash.new(0.0) }
$require_roots = []
$require_stack = []
$require_frames = []

module RequireTiming
  def require(name)
    frame = {
      name: name,
      parent: $require_stack.last && $require_stack.last[:name],
      start: Process.clock_gettime(Process::CLOCK_MONOTONIC),
      child: 0.0,
    }
    $require_stack.push(frame)
    begin
      result = super
      frame[:loaded] = result
      result
    ensure
      frame[:total] = Process.clock_gettime(Process::CLOCK_MONOTONIC) -
        frame[:start]
      $require_stack.pop
      frame[:self] = frame[:total] - frame[:child]
      $require_by_stage[$stage][frame[:name]] += frame[:self]
      $require_frames << frame
      if (parent = $require_stack.last)
        parent[:child] += frame[:total]
      else
        $require_roots << frame
      end
    end
  end

  def require_relative(feature)
    loc = caller_locations(1, 1).first
    path = loc && loc.absolute_path
    return super unless path

    require(File.expand_path(feature, File.dirname(path)))
  end
end

Kernel.prepend(RequireTiming)

t0 = clock
require "metanorma-gb"
require "metanorma"
require "metanorma/cli"
require "moxml"
puts format("require: %.3fs", clock - t0)
puts "Ruby #{RUBY_VERSION}; metanorma #{Metanorma::VERSION}"

puts "\n=== require breakdown ==="
$require_roots.sort_by { |f| -f[:total] }.first(20).each do |f|
  puts format("root %7.3fs total %7.3fs self  %s",
              f[:total], f[:self], f[:name])
end
puts "top exclusive (self) require frames:"
$require_frames.sort_by { |f| -f[:self] }.first(50).each do |f|
  puts format("  %7.3fs self %7.3fs total %-70s <- %s",
              f[:self], f[:total], f[:name], f[:parent])
end
puts "top inclusive require frames:"
$require_frames.sort_by { |f| -f[:total] }.first(25).each do |f|
  puts format("  %7.3fs total %7.3fs self %s",
              f[:total], f[:self], f[:name])
end

$timings = Hash.new(0.0)

def wrap_methods(klass, names, prefix)
  mod = Module.new do
    names.each do |name|
      define_method(name) do |*args, **kwargs, &blk|
        t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        begin
          if kwargs.empty?
            super(*args, &blk)
          else
            super(*args, **kwargs, &blk)
          end
        ensure
          $timings["#{prefix}.#{name}"] +=
            Process.clock_gettime(Process::CLOCK_MONOTONIC) - t
        end
      end
    end
  end
  klass.prepend(mod)
end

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

$stage = :preload
t = clock
ADAPTER = Metanorma::Document::Builder::Source::AsciiDoc
t_adapter = clock - t
puts format("\nSource::AsciiDoc autoload: %.3fs", t_adapter)

wrap_singleton(Ceradoc::AsciiDoc, :parse, "Ceradoc::AsciiDoc.parse")
wrap_singleton(Ceradoc::AsciiDoc, :parse_to_core,
               "Ceradoc::AsciiDoc.parse_to_core")
wrap_singleton(Ceradoc::AsciiDoc, :parse_with_core,
               "Ceradoc::AsciiDoc.parse_with_core")
wrap_singleton(Ceradoc::AsciiDoc, :parse_included_with_core,
               "Ceradoc::AsciiDoc.parse_included_with_core")
if defined?(::Plurimath)
  # Ractor-safe: the stem prewarmer parses in worker Ractors; a $timings
  # write inside a worker would raise Ractor::IsolationError. Keep a
  # per-Ractor accumulator and copy the main Ractor's into $timings.
  PlurimathParseTimer = Module.new do
    define_method(:parse) do |*args, **kwargs, &blk|
      t = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        kwargs.empty? ? super(*args, &blk) : super(*args, **kwargs, &blk)
      ensure
        key = :profile_plurimath_parse_seconds
        Ractor.current[key] =
          (Ractor.current[key] || 0.0) +
          (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t)
      end
    end
  end
  ::Plurimath::Math.singleton_class.prepend(PlurimathParseTimer) rescue nil
end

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

if defined?(Metanorma::Gb::Converter)
  wrap_methods(
    Metanorma::Gb::Converter,
    %i[init init_vars init_misc init_processing init_log init_suppression
       init_image init_reqt init_toc init_output init_i18n init_biblio
       init_bib_db init_bib_caches init_iev_caches init_bib_log biblio_cutoff
       init_math init_xref init_metadata],
    "Converter",
  )
end

$stage = :preload
t = clock
gb_builder = Metanorma::Gb::Document::Builder
iso_builder = Metanorma::Iso::Document::Builder
bibliography_class = Metanorma::Document::Builder::Bibliography
puts format("\nGB/ISO builder + Bibliography preload: %.3fs",
            clock - t)
wrap_methods(
  gb_builder,
  %i[build_body bibliography_data gb_boilerplate gb_top_level_types
     append_foreword_drafting add_boilerplate prepare_footnote_blocks
     reserve_ids apply_build_cleanups renumber_footnotes
     metanorma_extension boilerplate_for build_clause add_section_content
     section_identity title_element append block paragraph inline_content
     document_label smart_text stem_element math_model mathml_fragment],
  "GbBuilder",
)
wrap_methods(
  iso_builder,
  %i[build_body prefetch_bibliography presort_bibliography add_iso_section
     add_references add_boilerplate add_foreword],
  "IsoBuilder",
)
wrap_methods(bibliography_class, %i[prefetch fetch], "Bibliography")

DOCS = [
  ["sources/gmt-0003-5-2012/gmt-0003-5-2012-en.adoc", 2],
  ["sources/gbt-15843-1-2017/gbt-15843-1-2017-zh.adoc", 1],
  ["sources/gmt-0015-2023/gmt-0015-2023-zh.adoc", 1],
  ["sources/gbt-38647-2-2020/gbt-38647-2-2020-zh.adoc", 1],
].freeze

DOCS.each do |doc, rounds|
  source = File.read(doc, encoding: "UTF-8")
  base_dir = File.dirname(File.expand_path(doc))
  puts "\n=== #{doc} (#{source.bytesize} bytes) ==="

  rounds.times do |round|
    $timings.clear
    Ractor.current[:profile_plurimath_parse_seconds] = 0.0 if defined?(Ractor)
    $require_by_stage.clear

    $stage = :source
    t = clock
    core = Metanorma::Document::Builder::Source.parse(
      source, format: :asciidoc, base_dir: base_dir,
              resolve_includes: true, docfile: doc,
    )
    t_source = clock - t

    $stage = :attrs
    t = clock
    node = Metanorma::Document::Builder::Attributes.from_document(
      core, filename: doc, backend: "gb", output_dir: nil,
            novalid: true, log: nil, extra_attributes: {},
    )
    t_attrs = clock - t

    $stage = :converter
    t = clock
    converter = Metanorma::Document::Builder::FlavorConverter.for("gb", node)
    t_converter = clock - t

    $stage = :root_class
    t = clock
    root_class = Metanorma::Document::Builder.root_class_for(:gb)
    t_root_class = clock - t

    $stage = :build
    t = clock
    root = Metanorma::Document::Builder.build(
      core,
      root_class: root_class,
      converter: converter,
      node: node,
    )
    t_build = clock - t

    $stage = :to_xml
    t = clock
    xml = root.to_xml(declaration: true, encoding: "UTF-8",
                      escape_entities: true, indent: 0)
    t_xml = clock - t
    if round.zero? && doc.include?("38647")
      t2 = clock
      root.to_xml(declaration: true, encoding: "UTF-8",
                  escape_entities: true, indent: 0)
      puts format("  warm to_xml: %.3fs", clock - t2)
    end
    if round.zero? && doc.include?("gmt-0011")
      puts format("  equals cells in xml: =%d #%d",
                  xml.scan("=TCM2_RC_VALUE").size,
                  xml.scan("#TCM2_RC_VALUE").size)
    end

    total = t_source + t_attrs + t_converter + t_root_class + t_build + t_xml
    puts format(
      "round %d: source=%.3fs attrs=%.3fs converter=%.3fs root_class=%.3fs build=%.3fs to_xml=%.3fs total=%.3fs xml=%d bytes",
      round, t_source, t_attrs, t_converter, t_root_class, t_build, t_xml,
      total, xml.bytesize,
    )
    next unless round.zero?

    if defined?(Ractor)
      $timings["Plurimath.parse"] =
        Ractor.current[:profile_plurimath_parse_seconds] || 0.0
    end
    puts "  internal timings:"
    $timings.sort_by { |_, sec| -sec }.first(20).each do |name, sec|
      puts format("    %-45s %.3fs", name, sec)
    end
    puts "  requires during stages (self seconds, top per stage):"
    %i[source attrs converter root_class build to_xml].each do |stage|
      entries = $require_by_stage[stage].sort_by { |_, sec| -sec }.first(12)
      next if entries.empty?

      puts format("    [%s] total required self=%.3fs",
                  stage, $require_by_stage[stage].values.sum)
      entries.each do |name, sec|
        puts format("      %-55s %.3fs", name, sec)
      end
    end
    puts "  top Source.parse timings:"
    $timings.select { |name, _| name.start_with?("AsciiDoc.", "Ceradoc::") }
      .sort_by { |_, sec| -sec }.first(18).each do |name, sec|
      puts format("    %-45s %.3fs", name, sec)
    end
  end
end


doc = DOCS.first[0]
source = File.read(doc, encoding: "UTF-8")
base_dir = File.dirname(File.expand_path(doc))
core = Metanorma::Document::Builder::Source.parse(
  source, format: :asciidoc, base_dir: base_dir,
  resolve_includes: true, docfile: doc,
)
node = Metanorma::Document::Builder::Attributes.from_document(
  core, filename: doc, backend: "gb", output_dir: nil,
  novalid: true, log: nil, extra_attributes: {},
)
converter = Metanorma::Document::Builder::FlavorConverter.for("gb", node)
$timings.clear
$stage = :warm_build
t = clock
root = Metanorma::Document::Builder.build(
  core,
  root_class: Metanorma::Document::Builder.root_class_for(:gb),
  converter: converter,
  node: node,
)
puts format("\nwarm builder breakdown (%s): %.3fs", doc, clock - t)
$timings.sort_by { |_, sec| -sec }.each do |name, sec|
  puts format("  %-45s %.3fs", name, sec)
end
t = clock
root.to_xml(declaration: true, encoding: "UTF-8",
            escape_entities: true, indent: 0)
puts format("warm to_xml: %.3fs", clock - t)
