#!/usr/bin/env ruby
# frozen_string_literal: true

# Merges a per-language HTML pair (<stem>-zh.html / <stem>-en.html, built by
# Metanorma from the aligned -zh/-en AsciiDoc sources) into a single
# <stem>-bilingual.html. Sections are paired by Metanorma section ID, which
# is derived from the document model and stable across languages. Output is
# side-by-side by default with a zh/en/both toggle; English anchors are
# prefixed with "en-" to avoid duplicate IDs.

require "nokogiri"

DOCS_DIR = ARGV[0] || "_site/documents"

STYLE = <<~CSS
  <style id="sinocrypt-bilingual-style">
    .sc-pair { display: grid; grid-template-columns: 1fr 1fr; gap: 0 2.5em; align-items: start; }
    .sc-pair > .sc-lang { min-width: 0; }
    body.sc-view-zh .sc-lang-en, body.sc-view-en .sc-lang-zh { display: none !important; }
    body.sc-view-zh .sc-pair, body.sc-view-en .sc-pair { grid-template-columns: 1fr; }
    @media (max-width: 900px) { .sc-pair { grid-template-columns: 1fr; } }
    #sc-lang-switch { position: sticky; top: 0; z-index: 999; background: #eee;
      padding: 6px 12px; font-family: system-ui, sans-serif; border-bottom: 1px solid #ccc; }
    #sc-lang-switch button { margin-right: 6px; padding: 2px 10px; cursor: pointer; }
    #sc-lang-switch button[aria-pressed="true"] { background: #333; color: #fff; }
    .sc-lang-zh { border-left: 3px solid #b71c1c33; padding-left: .6em; }
    .sc-lang-en { border-left: 3px solid #0d47a133; padding-left: .6em; }
  </style>
CSS

SWITCH = <<~HTML
  <div id="sc-lang-switch" role="group" aria-label="Language view">
    <button type="button" data-view="both" aria-pressed="true">中文 / EN</button>
    <button type="button" data-view="zh" aria-pressed="false">中文</button>
    <button type="button" data-view="en" aria-pressed="false">EN</button>
  </div>
  <script>
  (function () {
    var body = document.body;
    body.classList.add("sc-view-both");
    document.querySelectorAll("#sc-lang-switch button").forEach(function (btn) {
      btn.addEventListener("click", function () {
        body.classList.remove("sc-view-both", "sc-view-zh", "sc-view-en");
        body.classList.add("sc-view-" + btn.dataset.view);
        document.querySelectorAll("#sc-lang-switch button").forEach(function (b) {
          b.setAttribute("aria-pressed", b === btn ? "true" : "false");
        });
      });
    });
  })();
  </script>
HTML

def top_level_nodes(doc)
  container = doc.at("main") || doc.at("body")
  container.element_children.to_a
end

def prefix_en_ids!(node)
  node.traverse do |el|
    next unless el.element?

    if (id = el["id"])
      el["id"] = "en-#{id}"
    end
    if el.name == "a" && (href = el["href"]) && href.start_with?("#")
      el["href"] = "en-#{href}"
    end
  end
  node
end

pairs = Dir.glob(File.join(DOCS_DIR, "**", "*-zh.html")).filter_map do |zh_path|
  en_path = zh_path.sub(/-zh\.html$/, "-en.html")
  File.exist?(en_path) ? [zh_path, en_path] : nil
end

abort "no -zh/-en HTML pairs found under #{DOCS_DIR}" if pairs.empty?

pairs.each do |zh_path, en_path|
  zh = Nokogiri::HTML(File.read(zh_path))
  en = Nokogiri::HTML(File.read(en_path))

  en_by_id = {}
  top_level_nodes(en).each { |n| en_by_id[n["id"]] = n if n["id"] }

  zh_nodes = top_level_nodes(zh)
  en_nodes = top_level_nodes(en)

  # Pair top-level sections: by matching section ID first; if IDs barely
  # match across languages (Chinese vs English anchors differ), fall back to
  # positional pairing, since clause order is identical.
  pairs = []
  id_matches = zh_nodes.count { |n| n["id"] && en_by_id.key?(n["id"]) }
  positional = id_matches < [zh_nodes.size, en_nodes.size].min * 0.5

  if positional
    [zh_nodes.size, en_nodes.size].max.times do |k|
      pairs << [zh_nodes[k], en_nodes[k]]
    end
  else
    zh_nodes.each { |n| pairs << [n, n["id"] && en_by_id.delete(n["id"])] }
    en_by_id.each { |_, n| pairs << [nil, n] }
  end

  paired = solo = 0
  pairs.each do |zh_node, en_node|
    solo += 1 and next unless zh_node && en_node
    next if !zh_node["id"] && !en_node["id"] && zh_node.text.strip.empty?

    wrapper = Nokogiri::XML::Node.new("div", zh)
    wrapper["class"] = "sc-pair"

    zh_wrap = Nokogiri::XML::Node.new("div", zh)
    zh_wrap["class"] = "sc-lang sc-lang-zh"
    zh_wrap.add_child(zh_node.dup)

    en_wrap = Nokogiri::XML::Node.new("div", zh)
    en_wrap["class"] = "sc-lang sc-lang-en"
    en_wrap.add_child(prefix_en_ids!(en_node.dup))

    wrapper.add_child(zh_wrap)
    wrapper.add_child(en_wrap)
    zh_node.replace(wrapper)
    paired += 1
  end

  zh.at("head").add_child(Nokogiri::HTML::DocumentFragment.parse(zh, STYLE))
  zh.at("body").first_element_child.before(Nokogiri::HTML::DocumentFragment.parse(zh, SWITCH))

  out = zh_path.sub(/-zh\.html$/, "-bilingual.html")
  File.write(out, zh.to_html)
  puts "#{File.basename(out)}: paired=#{paired} zh-only=#{solo}"
end
