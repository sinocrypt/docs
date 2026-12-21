#!/usr/bin/env ruby
# frozen_string_literal: true

# Injects the SinoCrypt site navigation bar into every built standard document
# page so readers can move back to the web site (home, standards index, the
# standard's landing page, About) and switch between the document's language
# editions. Idempotent (marker: id="sinocrypt-site-nav").

require "yaml"
require "date"

SITE_DIR = ARGV[0] || "_site"
ROOT = File.expand_path("..", __dir__)
BASE = "https://www.sinocrypt.org"
MARKER = 'id="sinocrypt-site-nav"'

STYLE = <<~'CSS'
  <style id="sinocrypt-site-nav-style">
  #sinocrypt-site-nav {
    position: relative; z-index: 80;
    background: var(--sc-paper, #f4efe3);
    border-bottom: 1px solid var(--sc-rule, rgba(20, 22, 27, 0.14));
    font-family: "IBM Plex Sans", "Noto Sans SC", system-ui, sans-serif;
    color: var(--sc-ink, #14161b);
    font-size: .8rem;
  }
  #sinocrypt-site-nav .sn-inner {
    max-width: 1440px; margin: 0 auto; padding: .45rem 1.1rem;
    display: flex; align-items: center; gap: .8rem; flex-wrap: wrap;
  }
  #sinocrypt-site-nav a { color: var(--sc-ink-2, #4a4f5b); text-decoration: none; }
  #sinocrypt-site-nav a:hover { color: var(--sc-seal, #c8102e); }
  #sinocrypt-site-nav a:focus-visible { outline: 2px solid var(--sc-seal, #c8102e); outline-offset: 2px; border-radius: 3px; }
  #sinocrypt-site-nav .sn-brand {
    display: inline-flex; align-items: center; gap: .5rem; font-weight: 700;
    color: var(--sc-ink, #14161b); letter-spacing: -.01em; font-size: 1.05rem;
    font-family: "Fraunces", "Noto Serif SC", Georgia, serif;
  }
  #sinocrypt-site-nav .sn-brand:hover { text-decoration: none; color: var(--sc-ink, #14161b); }
  #sinocrypt-site-nav .sn-seal {
    display: inline-grid; place-items: center; width: 1.6rem; height: 1.6rem;
    background: var(--sc-seal, #c8102e); color: #fff;
    border-radius: 5px; font-family: "Noto Serif SC", serif; font-size: .8rem; font-weight: 900; line-height: 1;
    transform: rotate(-3deg);
  }
  #sinocrypt-site-nav .sn-crumbs { display: inline-flex; align-items: center; gap: .4rem; color: var(--sc-ink-3, #767b87); }
  #sinocrypt-site-nav .sn-sep { opacity: .45; }
  #sinocrypt-site-nav .sn-code {
    color: var(--sc-ink, #14161b); font-weight: 500; white-space: nowrap;
    font-family: "IBM Plex Mono", ui-monospace, monospace; font-size: .78rem;
  }
  #sinocrypt-site-nav .sn-gap { flex: 1 1 0; }
  #sinocrypt-site-nav .sn-variants {
    display: inline-flex; gap: 2px; padding: 2px;
    border: 1px solid var(--sc-rule-strong, rgba(20, 22, 27, 0.3)); border-radius: 999px;
    background: var(--sc-panel, #fcf9f1);
  }
  #sinocrypt-site-nav .sn-variants a { padding: .2rem .65rem; border-radius: 999px; font-size: .72rem; white-space: nowrap; }
  #sinocrypt-site-nav .sn-variants a[aria-current="page"] {
    background: var(--sc-ink, #14161b); color: var(--sc-paper, #f4efe3);
  }
  #sinocrypt-site-nav .sn-variants a[aria-current="page"]:hover { text-decoration: none; color: var(--sc-paper, #f4efe3); }
  #sinocrypt-site-nav .sn-links { display: inline-flex; gap: .85rem; white-space: nowrap; }
  @media (max-width: 640px) {
    #sinocrypt-site-nav .sn-links { display: none; }
    #sinocrypt-site-nav .sn-inner { gap: .5rem; padding: .4rem .8rem; }
    #sinocrypt-site-nav .sn-crumbs .sn-sep,
    #sinocrypt-site-nav .sn-crumbs a:first-child { display: none; }
  }
  /* Keyboard-focusable overflow containers (wide formulas, code, tables). */
  [data-sc-focus]:focus-visible { outline: 2px solid var(--mn-primary, #1d2b6b); outline-offset: 2px; }
  </style>
CSS

SCRIPT = <<~'HTML'
  <script id="sinocrypt-doc-theme-script">
  (function () {
    try {
      if (!localStorage.getItem("doc-theme")) {
        var h = localStorage.getItem("sc-theme");
        if (h === "dark" || h === "light") localStorage.setItem("doc-theme", h);
      }
    } catch (e) {}

    // Landmarks: one main element (the engine nests <main class="main-section">
    // inside <main class="doc-content">), no navigation role on <aside>, and
    // the skip link inside the banner landmark instead of outside any landmark.
    function fixLandmarks() {
      var nested = document.querySelectorAll("main.main-section");
      for (var i = 0; i < nested.length; i++) {
        var el = nested[i], div = document.createElement("div");
        div.className = el.className;
        for (var a = 0; a < el.attributes.length; a++) {
          if (el.attributes[a].name !== "class") div.setAttribute(el.attributes[a].name, el.attributes[a].value);
        }
        while (el.firstChild) div.appendChild(el.firstChild);
        el.parentNode.replaceChild(div, el);
      }
      var toc = document.getElementById("toc-sidebar");
      if (toc && toc.getAttribute("role") === "navigation") toc.removeAttribute("role");
      var skip = document.querySelector(".skip-nav"), hdr = document.querySelector(".doc-header");
      if (skip && hdr && skip.parentNode !== hdr) hdr.insertBefore(skip, hdr.firstChild);
    }

    // Overflow containers (wide formulas, code blocks, tables) must be
    // keyboard-focusable to scroll with the keyboard; label them too.
    function scrollerKinds() {
      var zh = (document.documentElement.lang || "").indexOf("zh") === 0;
      return [
        [".table-scroll-wrapper", zh ? "可滚动表格" : "Scrollable table"],
        [".formula-main", zh ? "可滚动公式" : "Scrollable formula"],
        [".formula-main > math", zh ? "可滚动公式" : "Scrollable formula"],
        [".math-container", zh ? "可滚动公式" : "Scrollable formula"],
        ["pre", zh ? "可滚动代码" : "Scrollable code"]
      ];
    }
    function syncScrollers() {
      var kinds = scrollerKinds();
      for (var k = 0; k < kinds.length; k++) {
        var els = document.querySelectorAll(kinds[k][0]);
        for (var i = 0; i < els.length; i++) {
          var el = els[i];
          var scrolls = el.scrollWidth > el.clientWidth || el.scrollHeight > el.clientHeight;
          if (scrolls && !el.hasAttribute("data-sc-focus")) {
            el.setAttribute("tabindex", "0");
            // <math> only accepts its own ARIA role: make it focusable only.
            if (el.tagName.toLowerCase() !== "math") {
              el.setAttribute("role", "group");
              el.setAttribute("aria-label", kinds[k][1]);
            }
            el.setAttribute("data-sc-focus", "1");
          } else if (!scrolls && el.hasAttribute("data-sc-focus")) {
            el.removeAttribute("tabindex");
            el.removeAttribute("role");
            el.removeAttribute("aria-label");
            el.removeAttribute("data-sc-focus");
          }
        }
      }
    }

    var timer = 0;
    function queueSync() {
      if (timer) clearTimeout(timer);
      timer = setTimeout(function () { timer = 0; syncScrollers(); }, 120);
    }
    function init() {
      fixLandmarks();
      syncScrollers();
      if (document.fonts && document.fonts.ready) document.fonts.ready.then(syncScrollers);
      window.addEventListener("resize", queueSync);
      window.addEventListener("load", syncScrollers);
      if (window.ResizeObserver && document.body) new ResizeObserver(queueSync).observe(document.body);
      setTimeout(syncScrollers, 400);
      setTimeout(syncScrollers, 1500);
    }
    if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
    else init();
  })();
  </script>
HTML

catalog = YAML.safe_load(File.read(File.join(ROOT, "catalog.yml")), permitted_classes: [Date])
STANDARDS = catalog["standards"].to_h { |s| [s["id"], s] }

def standard_id_for(path)
  name = File.basename(path, ".html")
  id = name.sub(/-(zh|en|bilingual)\z/, "")
  STANDARDS[id] ? id : nil
end

def lang_for(path)
  name = File.basename(path, ".html")
  return "bilingual" if name.end_with?("-bilingual")
  return "zh" if name.end_with?("-zh")
  return "en" if name.end_with?("-en")
  nil
end

def code_for(std)
  "#{std['prefix']} #{std['number']}—#{std['year']}"
end

def nav_html(id, std)
  <<~HTML
    <div id="sinocrypt-site-nav" role="navigation" aria-label="SinoCrypt site">
      <div class="sn-inner">
        <a class="sn-brand" href="#{BASE}/"><span class="sn-seal" aria-hidden="true">密</span><span>SinoCrypt</span></a>
        <nav class="sn-crumbs" aria-label="Breadcrumb">
          <a href="#{BASE}/standards/">Standards</a>
          <span class="sn-sep" aria-hidden="true">/</span>
          <a class="sn-code" href="#{BASE}/standards/#{id}/" title="Standard record page">#{code_for(std)}</a>
        </nav>
        <span class="sn-gap"></span>
        __VARIANTS__
        <nav class="sn-links" aria-label="Site links">
          <a href="#{BASE}/about/">About</a>
          <a href="https://github.com/sinocrypt">GitHub</a>
        </nav>
      </div>
    </div>
  HTML
end

modified = skipped = 0
Dir.glob(File.join(SITE_DIR, "**", "*.html")).each do |path|
  html = File.read(path)
  next if html.include?(MARKER)

  id = standard_id_for(path)
  next unless id

  std = STANDARDS[id]
  cur = lang_for(path)
  dir = File.dirname(path)
  variants = []
  { "zh" => ["中文", "Chinese edition"], "en" => ["EN", "English edition"],
    "bilingual" => ["对照", "Bilingual view"] }.each do |kind, (label, title)|
    fn = "#{id}-#{kind}.html"
    next unless File.exist?(File.join(dir, fn))

    mark = kind == cur ? ' aria-current="page"' : ""
    variants << %(<a href="#{fn}"#{mark} title="#{title}">#{label}</a>)
  end
  variant_html = variants.size > 1 ? %(<div class="sn-variants" role="group" aria-label="Document language editions">#{variants.join}</div>) : ""
  nav = nav_html(id, std).sub("__VARIANTS__", variant_html)

  unless (m = html.match(/<body[^>]*>/mi))
    next
  end
  html = html.sub(m[0], "#{m[0]}\n#{nav}")
  if (i = html.rindex("</head>"))
    html = html.insert(i, STYLE)
  end
  if (i = html.rindex("</body>"))
    html = html.insert(i, SCRIPT)
  end
  File.write(path, html)
  modified += 1
end

puts "site_nav: modified=#{modified}"
