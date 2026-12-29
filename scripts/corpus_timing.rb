#!/usr/bin/env ruby
# frozen_string_literal: true

# Corpus timing gate for the ractor-compile workflow.
#
# The metanorma CLI's plain progress renderer prints one line per compiled
# document: an ordinal, the percentage, a glyph, the file basename and the
# seconds it took:
#
#   [3/12  25%] ✅ gmt-0035-2-2014-zh.adoc (11.5s)
#
# Each shard saves those lines as shard/shard-<n>.timing.txt (the job log
# API truncates the heaviest shard logs), and this script compares the
# per-document seconds against the committed baseline
# (.github/corpus-baseline.json).
#
# The gate fails on the TOTAL: a regression beyond --threshold percent
# (default 15). Per-document regressions beyond --doc-threshold percent
# (default 50, with the --doc-min-delta absolute floor so noise on tiny
# documents is ignored) are always reported in the summary and the JSON
# report, but do NOT fail the run by default: single-document times vary
# several-fold between runs on the shared relaton GB lookups (lookup
# timeouts, sinocrypt/docs#96 — between runs 52533012906 and 52557249296
# the total improved 5.5 % while 4 documents regressed 62-98 % and 5
# others improved 56-78 %), so a hard per-document limit would flap. Pass
# the opt-in --fail-on-doc-regression flag to gate on them as well.
#
# Usage:
#   ruby scripts/corpus_timing.rb [options] PATH [PATH ...]
#
#   A PATH may be a timing file (shard-N.timing.txt), a shard compile log
#   (compile-shard-N.log), a glob pattern, or a directory searched for
#   *.timing.txt and *.log files. Raw job logs (with the GH Actions
#   timestamp prefix and ANSI colour codes) parse the same way.
#
# Options:
#   --baseline PATH        committed baseline JSON
#                          (default: .github/corpus-baseline.json)
#   --report PATH          write the JSON report (per-document deltas and
#                          the verdict) to PATH
#   --summary              print the Markdown summary on stdout (the workflow
#                          appends it to $GITHUB_STEP_SUMMARY)
#   --threshold PCT        total regression limit in percent (default 15);
#                          the gate's only hard limit by default
#   --doc-threshold PCT    per-document regression reporting limit in
#                          percent (default 50)
#   --doc-min-delta SECS   absolute floor for a per-document regression in
#                          seconds (default 5); smaller changes are reported
#                          but never counted as over the limit
#   --fail-on-doc-regression
#                          also fail the run when a single document
#                          regresses beyond --doc-threshold (off by default:
#                          shared lookup timeouts make single-document
#                          times flap between runs)
#   --no-fail              report only; regressions still exit 0
#   --update-baseline PATH write a fresh baseline JSON to PATH from the
#                          parsed timings and exit 0 (workflow_dispatch
#                          update_baseline=true); --stack, --run, --date and
#                          --note are recorded in the file
#   --stack TEXT           stack description recorded by --update-baseline
#   --run ID               workflow run id/label recorded by --update-baseline
#   --date DATE            date recorded by --update-baseline (default: UTC
#                          today)
#   --note TEXT            note recorded in the baseline's "notes" list by
#                          --update-baseline (repeatable)
#   -h, --help             show this help
#
# Exit status: 0 pass or report only, 1 regression or no timings, 2 usage
# or configuration error.
#
# Baseline JSON (committed at .github/corpus-baseline.json):
#
#   {
#     "comment": "Per-document compile times of the corpus ...",
#     "stack": "docs main 3b3a024; metanorma 3.6.21 ...",
#     "run": 52533012906,
#     "date": "2026-12-29",
#     "total_seconds": 7631.6,
#     "documents_timed": 283,
#     "documents": { "gbt-32213-2015-zh.adoc": 134.7, ... }
#   }
#
#   "documents" maps the document basename printed by the CLI to its compile
#   seconds; total_seconds is their sum. Refresh the baseline after an
#   intentional improvement or a stack change by dispatching the workflow
#   with update_baseline=true and committing the corpus-baseline artifact
#   over .github/corpus-baseline.json.
#
# Report JSON (--report):
#
#   {
#     "generated_at": "2026-12-29T15:30:00Z",
#     "baseline": { "stack": ..., "run": ..., "date": ...,
#                   "total_seconds": ..., "documents": <count> },
#     "current":  { "total_seconds": ..., "documents_timed": <count>,
#                   "documents": { ... } },
#     "compared": { "documents": <count>, "baseline_seconds": ...,
#                   "current_seconds": ..., "delta_seconds": ...,
#                   "delta_percent": ... },
#     "missing_documents": [ ... ],  # in the baseline, not timed this run
#     "new_documents": [ ... ],      # timed this run, not in the baseline
#     "regressions":  [ { "document", "baseline_seconds",
#                         "current_seconds", "delta_seconds",
#                         "delta_percent" }, ... ],
#     "improvements": [ ... same shape, negative deltas ... ],
#     "verdict": { "pass": true|false, "total_exceeded": ...,
#                  "fail_on_doc_regression": true|false,
#                  "doc_regression_exceeded": true|false,
#                  "failed": ...,
#                  "documents_over_threshold": [ ... ],
#                  "failed_documents": [ ... ],
#                  "thresholds": { "total_percent": 15.0,
#                                  "doc_percent": 50.0,
#                                  "doc_min_delta_seconds": 5.0 } }
#   }
#
#   "documents_over_threshold" lists every document over the per-document
#   limit (always reported); "failed_documents" lists those that actually
#   fail the run — empty unless --fail-on-doc-regression is passed, in
#   which case it equals the documents over the limit.
#
# Stdlib only (json, optparse, time).

require "json"
require "optparse"
require "time"

module CorpusTiming
  # [n/total  p%] <glyph> <file.adoc> (<secs>s)  — any glyph (✅ ⚠️ ❌)
  DONE_LINE = /\[(\d+)\/(\d+)\s+\d+%\]\s+\S+\s+(\S+\.adoc)\s+\(([0-9.]+)s\)/
  ANSI = /\e\[[0-9;]*[A-Za-z]/
  TIMING_GLOB = "{*.timing.txt,*.log}"

  Baseline = Struct.new(:stack, :run, :date, :total_seconds, :documents,
                        keyword_init: true)
  Options = Struct.new(:baseline, :report, :summary, :threshold,
                       :doc_threshold, :doc_min_delta, :fail_on_doc_regression,
                       :no_fail, :update_baseline, :stack, :run, :date,
                       :notes, :paths,
                       keyword_init: true)

  module_function

  def parse_options(argv)
    options = Options.new(
      baseline: ".github/corpus-baseline.json",
      report: nil,
      summary: false,
      threshold: 15.0,
      doc_threshold: 50.0,
      doc_min_delta: 5.0,
      fail_on_doc_regression: false,
      no_fail: false,
      update_baseline: nil,
      stack: nil,
      run: nil,
      date: nil,
      notes: [],
      paths: [],
    )
    parser = OptionParser.new do |opts|
      opts.banner = "Usage: ruby scripts/corpus_timing.rb [options] PATH [PATH ...]"
      opts.on("--baseline PATH", "Committed baseline JSON (default: #{options.baseline})") do |v|
        options.baseline = v
      end
      opts.on("--report PATH", "Write the JSON report to PATH") do |v|
        options.report = v
      end
      opts.on("--summary", "Print the Markdown summary on stdout") do
        options.summary = true
      end
      opts.on("--threshold PCT", Float, "Total regression limit in percent (default 15)") do |v|
        options.threshold = v
      end
      opts.on("--doc-threshold PCT", Float, "Per-document regression reporting limit in percent (default 50)") do |v|
        options.doc_threshold = v
      end
      opts.on("--doc-min-delta SECS", Float, "Per-document absolute floor in seconds (default 5)") do |v|
        options.doc_min_delta = v
      end
      opts.on("--fail-on-doc-regression",
              "Also fail when a single document regresses beyond --doc-threshold (off by default)") do
        options.fail_on_doc_regression = true
      end
      opts.on("--no-fail", "Report only; never exit non-zero for a regression") do
        options.no_fail = true
      end
      opts.on("--update-baseline PATH", "Write a fresh baseline JSON to PATH and exit 0") do |v|
        options.update_baseline = v
      end
      opts.on("--stack TEXT", "Stack description for --update-baseline") do |v|
        options.stack = v
      end
      opts.on("--run ID", "Workflow run id/label for --update-baseline") do |v|
        options.run = v
      end
      opts.on("--date DATE", "Date for --update-baseline (default: UTC today)") do |v|
        options.date = v
      end
      opts.on("--note TEXT", "Note for --update-baseline's notes list (repeatable)") do |v|
        options.notes << v
      end
      opts.on("-h", "--help", "Show this help") do
        puts opts
        exit 0
      end
    end
    options.paths = parser.parse(argv)
    options
  rescue OptionParser::ParseError => e
    warn "corpus_timing: #{e.message}"
    exit 2
  end

  def expand_paths(paths)
    files = []
    missing = []
    paths.each do |arg|
      if File.directory?(arg)
        files.concat(Dir.glob(File.join(arg, "**", TIMING_GLOB)).sort)
      elsif arg.match?(/[*?\[\]{}]/)
        found = Dir.glob(arg).sort
        found.empty? ? missing << arg : files.concat(found)
      elsif File.file?(arg)
        files << arg
      else
        missing << arg
      end
    end
    missing.each { |m| warn "corpus_timing: no such path: #{m}" }
    files.uniq
  end

  # Returns { document_basename => seconds } from the given timing/log files.
  def parse_files(files)
    docs = {}
    files.each do |path|
      text = File.binread(path).force_encoding("UTF-8").scrub
      text.split(/\r?\n/).each do |line|
        clean = line.gsub(ANSI, "")
        m = DONE_LINE.match(clean) or next
        docs[m[3]] = m[4].to_f
      end
    end
    docs
  end

  def load_baseline(path)
    unless File.file?(path)
      warn "corpus_timing: baseline not found: #{path}"
      exit 2
    end
    data = JSON.parse(File.read(path, encoding: "UTF-8"))
    docs = data["documents"]
    unless docs.is_a?(Hash) && !docs.empty?
      warn "corpus_timing: baseline has no documents map: #{path}"
      exit 2
    end
    Baseline.new(
      stack: data["stack"],
      run: data["run"],
      date: data["date"],
      total_seconds: data["total_seconds"],
      documents: docs.transform_values(&:to_f),
    )
  rescue JSON::ParserError => e
    warn "corpus_timing: baseline is not valid JSON (#{path}): #{e.message}"
    exit 2
  end

  def build_baseline(docs, options)
    sorted = docs.sort.to_h { |name, secs| [name, secs.round(1)] }
    run = options.run
    run = run.to_i if run.is_a?(String) && run.match?(/\A\d+\z/)
    baseline = {
      "comment" => "Per-document compile times of the sinocrypt/docs corpus " \
                   "(ractor-compile workflow, one worker per shard). Refresh " \
                   "with workflow_dispatch update_baseline=true and commit " \
                   "the corpus-baseline artifact over this file.",
      "stack" => options.stack,
      "run" => run,
      "date" => options.date || Time.now.utc.strftime("%Y-%m-%d"),
      "total_seconds" => sorted.values.sum.round(1),
      "documents_timed" => sorted.size,
    }
    notes = Array(options.notes).map(&:to_s).reject(&:empty?)
    baseline["notes"] = notes unless notes.empty?
    baseline["documents"] = sorted
    baseline
  end

  def compare(docs, baseline, options)
    base_docs = baseline.documents
    common = (docs.keys & base_docs.keys).sort
    base_total = common.sum { |d| base_docs[d] }
    curr_total = common.sum { |d| docs[d] }
    delta = curr_total - base_total
    pct = base_total.positive? ? (delta / base_total * 100.0) : 0.0

    changes = common.map do |d|
      b = base_docs[d]
      c = docs[d]
      dsecs = c - b
      dpct = b.positive? ? (dsecs / b * 100.0) : 0.0
      {
        "document" => d,
        "baseline_seconds" => b.round(1),
        "current_seconds" => c.round(1),
        "delta_seconds" => dsecs.round(1),
        "delta_percent" => dpct.round(1),
        "_delta_raw" => dsecs,
        "_delta_pct_raw" => dpct,
      }
    end
    over_docs = changes.select do |c|
      c["_delta_pct_raw"] > options.doc_threshold &&
        c["_delta_raw"] >= options.doc_min_delta
    end
    changes.each do |c|
      c.delete("_delta_raw")
      c.delete("_delta_pct_raw")
    end
    regressions = changes.select { |c| c["delta_seconds"].positive? }
      .sort_by { |c| -c["delta_seconds"] }
    improvements = changes.select { |c| c["delta_seconds"].negative? }
      .sort_by { |c| c["delta_seconds"] }
    total_exceeded = pct > options.threshold
    over_names = over_docs.map { |c| c["document"] }.sort
    # Per-document regressions are reported always, but only fail the run
    # with the opt-in --fail-on-doc-regression: the shared relaton GB
    # lookups make single-document times flap between runs (#96).
    doc_failed = options.fail_on_doc_regression && !over_names.empty?
    failed = total_exceeded || doc_failed || common.empty?

    {
      "generated_at" => Time.now.utc.iso8601,
      "baseline" => {
        "stack" => baseline.stack,
        "run" => baseline.run,
        "date" => baseline.date,
        "total_seconds" => base_total.round(1),
        "documents" => base_docs.size,
      },
      "current" => {
        "total_seconds" => docs.values.sum.round(1),
        "documents_timed" => docs.size,
        "documents" => docs.sort.to_h { |name, secs| [name, secs.round(1)] },
      },
      "compared" => {
        "documents" => common.size,
        "baseline_seconds" => base_total.round(1),
        "current_seconds" => curr_total.round(1),
        "delta_seconds" => delta.round(1),
        "delta_percent" => pct.round(1),
      },
      "missing_documents" => (base_docs.keys - docs.keys).sort,
      "new_documents" => (docs.keys - base_docs.keys).sort,
      "regressions" => regressions,
      "improvements" => improvements,
      "verdict" => {
        "pass" => !failed,
        "total_exceeded" => total_exceeded,
        "fail_on_doc_regression" => options.fail_on_doc_regression,
        "doc_regression_exceeded" => !over_names.empty?,
        "failed" => failed,
        "documents_over_threshold" => over_names,
        "failed_documents" => doc_failed ? over_names : [],
        "thresholds" => {
          "total_percent" => options.threshold,
          "doc_percent" => options.doc_threshold,
          "doc_min_delta_seconds" => options.doc_min_delta,
        },
      },
    }
  end

  def fmt_secs(v)
    format("%.1f", v)
  end

  def fmt_signed(v)
    format("%+.1f", v)
  end

  def fmt_pct(v)
    format("%+.1f%%", v)
  end

  def markdown_summary(report, docs, files)
    cmp = report["compared"]
    verdict = report["verdict"]
    lines = []
    lines << "## Corpus timing gate"
    lines << ""
    b = report["baseline"]
    lines << "- **Baseline**: #{fmt_secs(b['total_seconds'])} s over #{b['documents']} documents" \
             "#{b['run'] ? " (run #{b['run']})" : ''}#{b['stack'] ? " — #{b['stack']}" : ''}"
    lines << "- **This run**: #{fmt_secs(report['current']['total_seconds'])} s over " \
             "#{report['current']['documents_timed']} documents (from #{files.size} timing sources)"
    if cmp["documents"].zero?
      lines << "- **Compared**: no documents in common with the baseline — cannot compare"
    else
      lines << "- **Compared** (#{cmp['documents']} common documents): " \
               "#{fmt_secs(cmp['baseline_seconds'])} s → #{fmt_secs(cmp['current_seconds'])} s " \
               "(#{fmt_signed(cmp['delta_seconds'])} s, #{fmt_pct(cmp['delta_percent'])})"
    end
    lines << "- **Verdict**: #{verdict['pass'] ? '✅ PASS' : '❌ FAIL'} — " \
             "limits: total #{fmt_pct(verdict['thresholds']['total_percent']).delete('+')}" \
             "#{verdict['fail_on_doc_regression'] ? ", per-document #{fmt_pct(verdict['thresholds']['doc_percent']).delete('+')} (floor #{fmt_secs(verdict['thresholds']['doc_min_delta_seconds'])} s, --fail-on-doc-regression)" : ''}"
    if verdict["total_exceeded"]
      lines << "  - total regression #{fmt_pct(cmp['delta_percent'])} exceeds #{verdict['thresholds']['total_percent']}%"
    end
    unless verdict["documents_over_threshold"].empty?
      if verdict["fail_on_doc_regression"]
        lines << "  - documents over #{verdict['thresholds']['doc_percent']}%: " \
                 "#{verdict['documents_over_threshold'].join(', ')}"
      else
        lines << "- **Reported, not gated** (#{verdict['documents_over_threshold'].size} document(s) over " \
                 "#{verdict['thresholds']['doc_percent']}%, floor #{fmt_secs(verdict['thresholds']['doc_min_delta_seconds'])} s): " \
                 "single-document times vary with the shared relaton GB lookups (sinocrypt/docs#96); " \
                 "pass --fail-on-doc-regression to gate on them — " \
                 "#{verdict['documents_over_threshold'].join(', ')}"
      end
    end
    unless report["missing_documents"].empty?
      lines << "- Not timed this run (in baseline, missing from the timings): " \
               "#{report['missing_documents'].size}"
    end
    unless report["new_documents"].empty?
      lines << "- New documents not in the baseline: #{report['new_documents'].size}"
    end
    unless report["regressions"].empty?
      lines << ""
      lines << "### Top regressions"
      lines << ""
      lines << "| Document | Baseline s | Now s | Δ s | Δ % |"
      lines << "|---|---:|---:|---:|---:|"
      report["regressions"].first(10).each do |c|
        lines << "| #{c['document']} | #{fmt_secs(c['baseline_seconds'])} | " \
                 "#{fmt_secs(c['current_seconds'])} | #{fmt_signed(c['delta_seconds'])} | " \
                 "#{fmt_pct(c['delta_percent'])} |"
      end
    end
    unless report["improvements"].empty?
      lines << ""
      lines << "### Top improvements"
      lines << ""
      lines << "| Document | Baseline s | Now s | Δ s | Δ % |"
      lines << "|---|---:|---:|---:|---:|"
      report["improvements"].first(5).each do |c|
        lines << "| #{c['document']} | #{fmt_secs(c['baseline_seconds'])} | " \
                 "#{fmt_secs(c['current_seconds'])} | #{fmt_signed(c['delta_seconds'])} | " \
                 "#{fmt_pct(c['delta_percent'])} |"
      end
    end
    lines.join("\n")
  end

  def text_summary(report)
    cmp = report["compared"]
    verdict = report["verdict"]
    out = []
    out << "corpus_timing: baseline #{fmt_secs(report['baseline']['total_seconds'])} s " \
           "(#{report['baseline']['documents']} docs) -> current " \
           "#{fmt_secs(report['current']['total_seconds'])} s " \
           "(#{report['current']['documents_timed']} timed, #{cmp['documents']} compared): " \
           "#{fmt_signed(cmp['delta_seconds'])} s (#{fmt_pct(cmp['delta_percent'])})"
    out << "corpus_timing: missing=#{report['missing_documents'].size} " \
           "new=#{report['new_documents'].size} " \
           "regressions=#{report['regressions'].size} " \
           "improvements=#{report['improvements'].size}"
    report["regressions"].first(5).each do |c|
      out << format("  regression %-40s %7.1f -> %7.1f s (%+.1f s, %+.1f%%)",
                    c["document"], c["baseline_seconds"], c["current_seconds"],
                    c["delta_seconds"], c["delta_percent"])
    end
    unless verdict["documents_over_threshold"].empty?
      mode = verdict["fail_on_doc_regression"] ? "gating" : "reported, not gating"
      out << "corpus_timing: documents over #{verdict['thresholds']['doc_percent']}% (#{mode}): " \
             "#{verdict['documents_over_threshold'].join(', ')}"
    end
    out << "corpus_timing: #{verdict['pass'] ? 'PASS' : 'FAIL'}"
    out.join("\n")
  end

  def write_json(path, data)
    dir = File.dirname(path)
    require "fileutils"
    FileUtils.mkdir_p(dir) unless dir == "." || File.directory?(dir)
    File.write(path, "#{JSON.pretty_generate(data)}\n")
  end

  def run(argv)
    options = parse_options(argv)
    files = expand_paths(options.paths)
    if files.empty?
      warn "corpus_timing: no timing files found in: #{options.paths.join(' ')}"
      exit 2 if options.update_baseline

      warn "corpus_timing: no per-document timings available"
      exit(options.no_fail ? 0 : 1)
    end
    docs = parse_files(files)
    if docs.empty?
      warn "corpus_timing: no per-document completion lines in #{files.size} file(s)"
      exit 2 if options.update_baseline

      exit(options.no_fail ? 0 : 1)
    end

    if options.update_baseline
      baseline = build_baseline(docs, options)
      write_json(options.update_baseline, baseline)
      if options.summary
        lines = []
        lines << "## Corpus timing baseline"
        lines << ""
        lines << "- **New baseline**: #{fmt_secs(baseline['total_seconds'])} s over " \
                 "#{baseline['documents_timed']} documents (from #{files.size} timing sources)"
        lines << "- **Written to**: `#{options.update_baseline}` (artifact `corpus-timing`)"
        lines << "- Commit it over `.github/corpus-baseline.json` to refresh the gate."
        puts lines.join("\n")
      else
        puts "corpus_timing: wrote baseline #{options.update_baseline} " \
             "(#{baseline['documents_timed']} docs, #{fmt_secs(baseline['total_seconds'])} s)"
      end
      exit 0
    end

    baseline = load_baseline(options.baseline)
    report = compare(docs, baseline, options)
    write_json(options.report, report) if options.report
    puts(options.summary ? markdown_summary(report, docs, files) : text_summary(report))
    exit(options.no_fail || report["verdict"]["pass"] ? 0 : 1)
  end
end

CorpusTiming.run(ARGV) if $PROGRAM_NAME == __FILE__
