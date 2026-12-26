#!/usr/bin/env ruby
# frozen_string_literal: true

# Merges a per-language HTML pair (<stem>-zh.html / <stem>-en.html) into a
# single <stem>-bilingual.html bilingual reader.
#
#  * Clause-aligned documents (same top-level section structure in both
#    languages) get a parallel edition: one row per clause, Chinese left /
#    English right, in one scrolling flow so the columns stay aligned. A
#    sticky language bar switches 对照 / 中文 / EN (keys 1/2/3).
#  * Documents whose two language structures differ fall back to a
#    whole-document language toggle (no bogus clause pairing).
#  * The table of contents follows the chosen language.
#  * English ids and in-document links are prefixed with "en-"; the zh
#    document supplies the page shell (head, header, sidebar, scripts).

require "moxml"

DOCS_DIR = ARGV[0] || "_site/documents"
ALIGN_THRESHOLD = 0.9

STYLE = <<~'CSS'
  <style id="sinocrypt-bilingual-style">
  :root { --sc-gap: clamp(1.5rem, 3vw, 3.5rem); }
  .sc-bar { position: sticky; top: var(--header-height, 52px); z-index: 70;
    margin: 0 0 1.75rem; padding: .5rem 0 .5rem;
    background: var(--color-bg, #fff);
    border-top: 1px solid var(--color-border, #e0e2ee);
    border-bottom: 1px solid var(--color-border, #e0e2ee);
    font-family: var(--font-sans, sans-serif); }
  .sc-bar-row { display: flex; align-items: center; gap: .75rem; flex-wrap: wrap; }
  .sc-brand { display: inline-flex; align-items: center; gap: .5rem; margin-right: auto; white-space: nowrap; }
  .sc-brand svg { width: 20px; height: 20px; fill: currentColor; opacity: .8; flex: none; }
  .sc-brand-zh { font-size: .92rem; font-weight: 600; letter-spacing: .08em; color: var(--color-text); }
  .sc-brand-en { font-size: .66rem; letter-spacing: .16em; text-transform: uppercase; color: var(--color-text-muted); }
  .sc-seg { display: inline-flex; align-items: center; padding: 2px; gap: 2px;
    border: 1px solid var(--color-border); border-radius: 999px; background: var(--color-bg-light); }
  .sc-seg button { appearance: none; -webkit-appearance: none; border: 0; margin: 0; background: transparent;
    color: var(--color-text-light); font-family: inherit; font-size: .82rem; line-height: 1.3;
    padding: .34rem .95rem; border-radius: 999px; cursor: pointer;
    transition: background .16s ease, color .16s ease; }
  .sc-seg button:hover { color: var(--color-text); background: var(--color-border); }
  .sc-seg button[aria-pressed="true"] { background: var(--color-text); color: var(--color-bg); }
  .sc-seg button:focus-visible { outline: 2px solid var(--color-text); outline-offset: 2px; }
  .toc-link.sc-toc-active { background: rgba(156, 96, 193, 0.12); border-left-color: var(--mn-accent);
    color: var(--mn-primary); font-weight: 500; }
  [data-theme="dark"] .toc-link.sc-toc-active { background: #1c2858; border-left-color: #6882d4; color: #d0d8f8; }
  [data-theme="sepia"] .toc-link.sc-toc-active { background: #e0d4b0; border-left-color: #a67c20; color: #6b4423; }
  [data-theme="oled"] .toc-link.sc-toc-active { background: #0a0a0a; border-left-color: #9C60C1; color: #f0f0f0; }
  .sc-colheads { display: none; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
    column-gap: var(--sc-gap); padding-top: .45rem; margin-top: .1rem;
    border-top: 1px solid var(--color-border); }
  body.sc-view-both .sc-colheads { display: grid; }
  .sc-colheads span { font-size: .66rem; letter-spacing: .14em; text-transform: uppercase;
    color: var(--color-text-muted); }
  .sc-colheads span::before { content: ""; display: inline-block; width: 6px; height: 6px;
    border-radius: 50%; background: var(--color-text-muted); margin-right: .45rem;
    vertical-align: middle; opacity: .7; }
  body.sc-view-both .doc-content { max-width: min(96vw, 1500px); }
  .sc-pair { position: relative; }
  .sc-pair[id], .sc-lang [id] { scroll-margin-top: calc(var(--header-height, 52px) + 96px); }
  body.sc-view-both .sc-pair { display: grid; grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
    column-gap: var(--sc-gap); padding: 1.15rem 0 1.35rem; }
  body.sc-view-both .sc-pair + .sc-pair { border-top: 1px solid var(--color-border); }
  body.sc-view-both .sc-pair::before { content: ""; position: absolute; top: .4rem; bottom: .4rem;
    left: 50%; width: 0; border-left: 1px solid var(--color-border); opacity: .7; pointer-events: none; }
  .sc-pair > .sc-lang { min-width: 0; }
  body.sc-view-zh .sc-lang-en, body.sc-view-en .sc-lang-zh { display: none !important; }
  body.sc-view-zh .main-section > [data-sc-lang="en"],
  body.sc-view-en .main-section > [data-sc-lang="zh"] { display: none !important; }
  body.sc-view-zh .sc-pair::before, body.sc-view-en .sc-pair::before { display: none; }
  body.sc-view-both .sc-pair.sc-pair-solo { display: block; }
  body.sc-view-both .sc-pair.sc-pair-solo::before { display: none; }
  .sc-solo-tag { display: inline-block; margin-top: .35rem; padding: .12rem .55rem;
    font-size: .62rem; letter-spacing: .1em; text-transform: uppercase;
    color: var(--color-text-muted); border: 1px solid var(--color-border); border-radius: 999px; }
  body.sc-view-zh .sc-solo-tag, body.sc-view-en .sc-solo-tag { display: none; }
  body.sc-view-zh .sc-pair.sc-pair-solo.sc-solo-en,
  body.sc-view-en .sc-pair.sc-pair-solo.sc-solo-zh { display: none !important; }
  body.sc-view-en .toc-nav .sc-toc-zh { display: none !important; }
  body:not(.sc-view-en) .toc-nav .sc-toc-en { display: none !important; }
  @media (max-width: 1023px) {
    .sc-seg button[data-view="both"] { display: none; }
    body.sc-view-both .sc-pair { display: block; padding: 0 0 .9rem; border-top: 0; }
    body.sc-view-both .sc-pair::before { display: none; }
    body.sc-view-both .sc-colheads { display: none; }
    body.sc-view-both .sc-lang-en { display: none !important; }
  }
  @media print { .sc-bar { display: none !important; } }
  </style>
CSS

BAR = <<~'HTML'
  <div class="sc-bar" id="sc-bar" data-mode="pair">
    <div class="sc-bar-row">
      <span class="sc-brand">
        <svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><rect x="2" y="4" width="8.5" height="16" rx="1.5"/><rect x="13.5" y="4" width="8.5" height="16" rx="1.5" opacity=".55"/></svg>
        <span class="sc-brand-zh">双语对照</span>
        <span class="sc-brand-en">Bilingual edition</span>
      </span>
      <div class="sc-seg" role="group" aria-label="Language view 语言视图">
        <button type="button" data-view="both" aria-pressed="true" title="Side by side · 对照 (1)">对照</button>
        <button type="button" data-view="zh" aria-pressed="false" title="中文 (2)">中文</button>
        <button type="button" data-view="en" aria-pressed="false" title="English (3)">EN</button>
      </div>
    </div>
    <div class="sc-colheads" aria-hidden="true"><span>中文 · Chinese</span><span>English</span></div>
  </div>
HTML

SCRIPT = <<~'JS'
  <script id="sinocrypt-bilingual-script">
  (function () {
    var body = document.body;
    var bar = document.getElementById('sc-bar');
    if (!body || !bar) return;
    var mode = bar.getAttribute('data-mode') || 'pair';
    var mq = window.matchMedia('(max-width: 1023px)');
    var KEY = 'sinocrypt-lang-view';
    var root = document.documentElement;
    var origLang = root.getAttribute('lang') || 'zh';
    var buttons = Array.prototype.slice.call(document.querySelectorAll('#sc-bar .sc-seg button'));
    function allowed(v) {
      if (mode === 'toggle') return v === 'zh' || v === 'en';
      return v !== 'both' || !mq.matches;
    }
    function apply(view) {
      if (view !== 'zh' && view !== 'en' && view !== 'both') view = 'both';
      if (!allowed(view)) view = mode === 'toggle' ? 'zh' : (mq.matches ? 'zh' : 'both');
      body.classList.remove('sc-view-zh', 'sc-view-en', 'sc-view-both');
      body.classList.add('sc-view-' + view);
      for (var i = 0; i < buttons.length; i++) {
        buttons[i].setAttribute('aria-pressed', buttons[i].getAttribute('data-view') === view ? 'true' : 'false');
      }
      root.setAttribute('lang', view === 'en' ? 'en' : origLang);
      try { localStorage.setItem(KEY, view); } catch (e) {}
      activeToc();
    }
    function activeToc() {
      var stale = document.querySelectorAll('.toc-link.sc-toc-active');
      for (var k = 0; k < stale.length; k++) stale[k].classList.remove('sc-toc-active');
      var list = document.querySelector(body.classList.contains('sc-view-en') ? '.sc-toc-en' : '.sc-toc-zh');
      if (!list) return;
      var links = Array.prototype.slice.call(list.querySelectorAll('.toc-link'));
      var cut = Math.max(200, window.innerHeight * 0.3);
      var active = null;
      for (var i = 0; i < links.length; i++) {
        var id = links[i].getAttribute('data-target');
        var el = id && document.getElementById(id);
        if (!el) continue;
        if (el.getBoundingClientRect().top <= cut) active = links[i]; else break;
      }
      if (active) active.classList.add('sc-toc-active');
    }
    var tocTick = false;
    window.addEventListener('scroll', function () {
      if (tocTick) return;
      tocTick = true;
      window.requestAnimationFrame(function () { tocTick = false; activeToc(); });
    }, { passive: true });
    buttons.forEach(function (b) {
      b.addEventListener('click', function () { apply(b.getAttribute('data-view')); });
    });
    document.addEventListener('keydown', function (e) {
      if (e.defaultPrevented || e.metaKey || e.ctrlKey || e.altKey) return;
      var t = e.target;
      if (t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.tagName === 'SELECT' || t.isContentEditable)) return;
      if (mode === 'toggle') {
        if (e.key === '1') apply('zh');
        else if (e.key === '2') apply('en');
      } else {
        if (e.key === '1') apply('both');
        else if (e.key === '2') apply('zh');
        else if (e.key === '3') apply('en');
      }
    });
    var saved = null;
    try { saved = localStorage.getItem(KEY); } catch (e) {}
    if (!saved || !allowed(saved)) saved = null;
    apply(saved || (mode === 'toggle' || mq.matches ? 'zh' : 'both'));
    var onChange = function () { if (mq.matches && body.classList.contains('sc-view-both')) apply('zh'); };
    if (mq.addEventListener) mq.addEventListener('change', onChange);
    else if (mq.addListener) mq.addListener(onChange);
  })();
  </script>
JS

def normalize(text)
  text.to_s.tr("　", " ").gsub(/\s+/, " ").strip
end

def section_key(node)
  cls = node["class"].to_s
  return "cover" if cls.include?("title-section")
  return "sep" if node.name == "hr"
  return "theme-intro" if cls.include?("theme-intro")
  return "doc-title" if node.name == "p" && cls.include?("doc-title")

  h = node.at_css("h1,h2,h3,h4,h5,h6")
  head = normalize(h ? h.text : node.text.to_s[0, 120])
  return "contents" if head =~ /\A(目 ?次|Contents)\b/i
  return "foreword" if head =~ /\A(前 ?言|Foreword)\b/i
  return "introduction" if head =~ /\A(引 ?言|Introduction)\b/i
  return "references" if head =~ /\A(参考文献|Bibliography|References)\b/i
  return "index" if head =~ /\A(索 ?引|Index)\b/i

  bare = head.sub(/\A\d+(?:\.\d+)*\s*/, "")
  return "annex:#{Regexp.last_match(1).upcase}" if bare =~ /\A(?:附录|Annex)\s*([A-Z])\b/i
  return "num:#{Regexp.last_match(1)}" if head =~ /\A(\d+(?:\.\d+)*)\b/

  "other:#{head[0, 16]}"
end

def align_keys(zk, ek)
  m = zk.size
  n = ek.size
  dp = Array.new(m + 1) { Array.new(n + 1, 0) }
  (1..m).each do |i|
    (1..n).each do |j|
      dp[i][j] = zk[i - 1] == ek[j - 1] ? dp[i - 1][j - 1] + 1 : [dp[i - 1][j], dp[i][j - 1]].max
    end
  end
  pairs = []
  i = m
  j = n
  while i.positive? && j.positive?
    if zk[i - 1] == ek[j - 1]
      pairs.unshift([i - 1, j - 1])
      i -= 1
      j -= 1
    elsif dp[i - 1][j] >= dp[i][j - 1]
      i -= 1
    else
      j -= 1
    end
  end
  pairs
end

def prefix_en_ids!(node)
  node.traverse do |el|
    next unless el.element?

    if (id = el["id"])
      el["id"] = "en-#{id}"
    end
    if el.name == "a" && (href = el["href"]) && href.start_with?("#")
      # the ids are prefixed en- below, so the in-page link must be too:
      # "#foo" -> "#en-foo", not "en-#foo"
      el["href"] = "#en-#{href[1..]}"
    end
  end
  node
end

MOXML = Moxml.new

def make_lang(doc, node, lang)
  wrap = doc.create_element("div")
  wrap["class"] = "sc-lang sc-lang-#{lang}"
  wrap["lang"] = lang
  wrap.add_child(node)
  wrap
end

def build_pair(doc, zh_node, en_node)
  wrapper = doc.create_element("div")
  wrapper["class"] = "sc-pair"
  if zh_node["id"]
    wrapper["id"] = zh_node["id"]
    zh_node.remove_attribute("id")
  end
  wrapper.add_child(make_lang(doc, zh_node, "zh"))
  wrapper.add_child(make_lang(doc, prefix_en_ids!(en_node), "en"))
  wrapper
end

def build_solo(doc, node, lang)
  wrapper = doc.create_element("div")
  wrapper["class"] = "sc-pair sc-pair-solo sc-solo-#{lang}"
  wrapper["data-sc-solo"] = lang
  node = prefix_en_ids!(node) if lang == "en"
  wrapper.add_child(make_lang(doc, node, lang))
  tag = doc.create_element("div")
  tag["class"] = "sc-solo-tag"
  tag.text = lang == "zh" ? "中文 only" : "EN only"
  wrapper.add_child(tag)
  wrapper
end

def copy_en_toc!(zh_doc, en_doc)
  znav = zh_doc.at_css("nav.toc-nav")
  enav = en_doc.at_css("nav.toc-nav")
  return unless znav && enav

  zul = znav.at_css("ul.toc-list")
  eul = enav.at_css("ul.toc-list")
  return unless zul && eul

  zul["class"] = "#{zul['class']} sc-toc-zh"
  eul["class"] = "#{eul['class']} sc-toc-en"
  eul.css("a.toc-link").each do |a|
    t = a["data-target"]
    a["data-target"] = "en-#{t}" if t
    h = a["href"]
    a["href"] = "#en-#{h[1..]}" if h && h.start_with?("#")
  end
  znav.add_child(eul)
end

pairs = Dir.glob(File.join(DOCS_DIR, "**", "*-zh.html")).sort.filter_map do |zh_path|
  en_path = zh_path.sub(/-zh\.html$/, "-en.html")
  File.exist?(en_path) ? [zh_path, en_path] : nil
end

abort "no -zh/-en HTML pairs found under #{DOCS_DIR}" if pairs.empty?

pairs.each do |zh_path, en_path|
  zh_doc = MOXML.parse_html(File.read(zh_path))
  en_doc = MOXML.parse_html(File.read(en_path))

  # Drop any per-language disclaimer injected before the merge: the bilingual
  # page gets its own banner from inject_disclaimer.rb (green when the English
  # text is official, yellow otherwise) when the pipeline runs after this step.
  zh_doc.at_css("#sinocrypt-disclaimer")&.remove
  en_doc.at_css("#sinocrypt-disclaimer")&.remove

  zh_root = zh_doc.at_css("main.main-section") || zh_doc.at_css("main") || zh_doc.at_css("body")
  en_root = en_doc.at_css("main.main-section") || en_doc.at_css("main") || en_doc.at_css("body")

  zh_nodes = zh_root.elements.to_a
  en_nodes = en_root.elements.to_a
  matches = align_keys(zh_nodes.map { |n| section_key(n) }, en_nodes.map { |n| section_key(n) })
  max = [zh_nodes.size, en_nodes.size].max
  aligned = !zh_nodes.empty? && matches.size >= (ALIGN_THRESHOLD * max).ceil

  if aligned
    rows = []
    zi = 0
    ei = 0
    matches.each do |a, b|
      while zi < a
        rows << [:zh, zi]
        zi += 1
      end
      while ei < b
        rows << [:en, ei]
        ei += 1
      end
      rows << [:both, a, b]
      zi = a + 1
      ei = b + 1
    end
    while zi < zh_nodes.size
      rows << [:zh, zi]
      zi += 1
    end
    while ei < en_nodes.size
      rows << [:en, ei]
      ei += 1
    end

    wrappers = rows.map do |kind, a, b|
      case kind
      when :both then build_pair(zh_doc, zh_nodes[a], en_nodes[b])
      when :zh then build_solo(zh_doc, zh_nodes[a], "zh")
      else build_solo(zh_doc, en_nodes[a], "en")
      end
    end
    zh_root.elements.to_a.each(&:remove)
    wrappers.each { |w| zh_root.add_child(w) }
    summary = "mode=pair rows=#{rows.size} pairs=#{matches.size} " \
              "zh-only=#{rows.count { |r| r[0] == :zh }} en-only=#{rows.count { |r| r[0] == :en }}"
  else
    zh_nodes.each { |n| n["data-sc-lang"] = "zh" }
    en_nodes.each do |n|
      prefix_en_ids!(n)
      n["data-sc-lang"] = "en"
      zh_root.add_child(n)
    end
    summary = "mode=toggle zh=#{zh_nodes.size} en=#{en_nodes.size}"
  end

  copy_en_toc!(zh_doc, en_doc)

  bar = zh_doc.context.parse_html_fragment(BAR).children
        .find { |n| n.element? && n["id"] == "sc-bar" }
  if bar && !aligned
    bar.at_css("button[data-view=both]")&.remove
    bar["data-mode"] = "toggle"
  end
  content = zh_doc.at_css("main.doc-content") || zh_doc.at_css(".doc-content") || zh_doc.at_css("main")
  content&.add_first_child(bar)
  zh_doc.context.parse_html_fragment(STYLE).children
    .each { |n| zh_doc.at_css("head").add_child(n) }
  body = zh_doc.at_css("body")
  view_class = aligned ? "sc-view-both" : "sc-view-zh"
  body["class"] = [body["class"], view_class].compact.reject(&:empty?).join(" ")
  zh_doc.context.parse_html_fragment(SCRIPT).children
    .each { |n| body.add_child(n) }

  out = zh_path.sub(/-zh\.html$/, "-bilingual.html")
  File.write(out, zh_doc.to_html)
  puts "#{File.basename(out)}: #{summary}"
end
