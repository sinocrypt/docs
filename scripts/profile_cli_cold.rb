# frozen_string_literal: true

# Cold-process profiling wrapper for the metanorma CLI. Run in place of
# bin/metanorma: records require cost per compile phase and the time spent
# in the presentation and HTML conversion helpers.

def clock
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

$stage = :startup
$require_by_stage = Hash.new { |h, k| h[k] = Hash.new(0.0) }
$require_stage_log = Hash.new { |h, k| h[k] = [] }
$require_stack = []
$require_roots = []
$timings = Hash.new(0.0)
$t_start = clock

module CliRequireTiming
  def require(name)
    frame = { name: name, stage: $stage, start: Process.clock_gettime(Process::CLOCK_MONOTONIC), child: 0.0 }
    $require_stack.push(frame)
    begin
      result = super
      frame[:loaded] = result
      result
    ensure
      frame[:total] = Process.clock_gettime(Process::CLOCK_MONOTONIC) - frame[:start]
      $require_stack.pop
      frame[:self] = frame[:total] - frame[:child]
      $require_by_stage[frame[:stage]][frame[:name]] += frame[:self]
      if frame[:stage] == :presentation && frame[:self] >= 0.01
        frame[:callers] = caller_locations(4, 8).map do |loc|
          "#{File.basename(loc.path)}:#{loc.lineno}:#{loc.label}"
        end
      end
      $require_stage_log[frame[:stage]] << frame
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

Kernel.prepend(CliRequireTiming)

t0 = clock
require "metanorma/cli"
puts format("wrapper require: %.3fs", clock - t0)

module StageTimer
  def time(name)
    prev = $stage
    $stage = name.to_sym
    super
  ensure
    $stage = prev
  end
end
if defined?(Metanorma::Compile::PhaseTimer)
  Metanorma::Compile::PhaseTimer.prepend(StageTimer)
end

def wrap_cli_methods(klass, names, prefix)
  mod = Module.new do
    names.each do |name|
      define_method(name) do |*args, **kwargs, &blk|
        t = clock
        begin
          if kwargs.empty?
            super(*args, &blk)
          else
            super(*args, **kwargs, &blk)
          end
        ensure
          $timings["#{prefix}.#{name}"] += clock - t
        end
      end
    end
  end
  klass.prepend(mod)
end

begin
  wrap_cli_methods(Metanorma::Presentation::Convert,
                   %i[convert convert_init convert_i18n_init postprocess],
                   "PresXML")
  wrap_cli_methods(Metanorma::Presentation::XMLConvert,
                   %i[convert1 presxml_convert_init conversions metadata
                      bibdata section block terms inline cleanup validate
                      provide_ids anchor_sanitise populate_id add_missing_id
                      docid_prefixes bibitem_lookup rearrange_clauses
                      references clause mathml stem_dup localize_maths
                      display_order toc middle_title missing_title annex
                      term clausetitle floattitle index],
                   "PresXML")
rescue StandardError => e
  warn "wrap PresXML failed: #{e.class}: #{e.message}"
end
begin
  require "metanorma-iso"
  wrap_cli_methods(Metanorma::Iso::Presentation::Xref,
                   %i[parse initial_anchor_names back_anchor_names
                      asset_anchor_names localise_anchors amend_preprocess
                      preface_anchor_names main_anchor_names
                      amend_subclause_names annex_anchor_names
                      back_clauses_anchor_names middle_section_asset_names
                      termnote_anchor_names termexample_anchor_names
                      note_anchor_names admonition_anchor_names
                      example_anchor_names para_anchor_names
                      list_anchor_names deflist_anchor_names
                      bookmark_anchor_names asset_title stripsemx semx
                      section_names sequential_table_names
                      sequential_figure_names sequential_formula_names
                      sequential_permission_names],
                   "Xref")
rescue StandardError => e
  warn "wrap Xref failed: #{e.class}: #{e.message}"
end
begin
  wrap_cli_methods(Metanorma::Iso::Presentation::XMLConvert,
                   %i[block section inline bibdata conversions],
                   "IsoPresXML")
rescue StandardError => e
  warn "wrap IsoPresXML failed: #{e.class}: #{e.message}"
end
begin
  wrap_cli_methods(Relaton::Render::General,
                   %i[initialize render_all facade_bibitems],
                   "RelatonRender")
rescue StandardError => e
  warn "wrap RelatonRender failed: #{e.class}: #{e.message}"
end
begin
  require "metanorma/core/document_html_converter"
  wrap_cli_methods(Metanorma::Core::DocumentHtmlConverter,
                   %i[convert parse_document], "Html")
rescue StandardError => e
  warn "wrap Html failed: #{e.class}: #{e.message}"
end

begin
  require "metanorma-gb"
  require "metanorma/html/base_renderer"
  require "metanorma/html/renderers/inline_renderer"
  require "metanorma/html/renderers/block_renderer"
  require "metanorma/html/standard_renderer"
  wrap_cli_methods(Metanorma::Html::BaseRenderer,
                   %i[generate_full_document render render_liquid
                      render_stem_inline render_math], "HtmlBase")
  wrap_cli_methods(Metanorma::Html::StandardRenderer, %i[render],
                   "StdRenderer") rescue nil
  wrap_cli_methods(Metanorma::Html::Renderers::InlineRenderer,
                   %i[render_inline_element render_mixed_inline
                      render_math render_stem_inline render_fmt_stem
                      render_liquid],
                   "InlineRenderer") rescue nil
  wrap_cli_methods(Metanorma::Html::Renderers::BlockRenderer,
                   %i[render render_liquid], "BlockRenderer") rescue nil
rescue StandardError => e
  warn "wrap HtmlRenderer failed: #{e.class}: #{e.message}"
end

at_exit do
  puts "\n=== require roots ==="
  $require_roots.sort_by { |f| -f[:total] }.first(12).each do |f|
    puts format("root %7.3fs self %7.3fs %s", f[:total], f[:self], f[:name])
  end
  puts "\n=== require by stage ==="
  $require_by_stage.keys.each do |stage|
    entries = $require_by_stage[stage]
    total = entries.values.sum
    next if total < 0.01

    puts format("[%s] total require self %.3fs", stage, total)
    entries.sort_by { |_, v| -v }.first(45).each do |name, secs|
      next if secs < 0.01
      puts format("  %7.3fs %s", secs, name)
    end
    $require_stage_log[stage].select { |f| f[:callers] && f[:self] >= 0.01 }
      .sort_by { |f| -f[:self] }.first(8).each do |f|
        puts "    callers of #{f[:name]}: #{f[:callers].join(' <- ')}"
      end
  end
  puts "\n=== method timings ==="
  $timings.sort_by { |_, v| -v }.first(45).each do |k, v|
    puts format("  %7.3fs %s", v, k)
  end
  puts format("wrapper total: %.3fs", clock - $t_start)
end

Metanorma::Cli.start(ARGV)
