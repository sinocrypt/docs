#!/usr/bin/env ruby
# frozen_string_literal: true

# Applies the SinoCrypt "Cipher Folio" reader theme to every generated HTML
# page: loads the site typography and overrides the GB reader palette, chrome
# and typography. Also carries the styles used by the injected site-navigation
# bar and the disclaimer banner. Idempotent (marker: id="sinocrypt-doc-theme").

SITE_DIR = ARGV[0] || "_site"
MARKER = 'id="sinocrypt-doc-theme"'

FONTS = <<~'HTML'
  <link rel="preconnect" href="https://fonts.googleapis.com" />
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin />
  <link href="https://fonts.googleapis.com/css2?family=Fraunces:ital,opsz,wght@0,9..144,300..900;1,9..144,300..900&family=IBM+Plex+Mono:wght@400;500;600&family=IBM+Plex+Sans:wght@400;500;600;700&family=Noto+Serif+SC:wght@500;700;900&family=Noto+Sans+SC:wght@400;500;700&display=swap" rel="stylesheet" />
HTML

STYLE = <<~'CSS'
  <style id="sinocrypt-doc-theme">
  /* SinoCrypt — Cipher Folio reader theme (paper, ink, seal vermilion). */
  :root {
    --sc-ink: #14161b;
    --sc-ink-2: #4a4f5b;
    --sc-ink-3: #666b77;
    --sc-paper: #f4efe3;
    --sc-paper-2: #ece5d6;
    --sc-panel: #fcf9f1;
    --sc-rule: rgba(20, 22, 27, 0.14);
    --sc-rule-strong: rgba(20, 22, 27, 0.3);
    --sc-seal: #c8102e;
    --sc-seal-soft: rgba(200, 16, 46, 0.08);
    --sc-jade: #0e6a4c;
    --sc-jade-bg: #e2f0e9;
    --sc-amber: #7a5a00;
    --sc-amber-bg: #fbf0c9;
    --sc-amber-rule: #c99600;

    --mn-primary: var(--sc-ink);
    --mn-accent: var(--sc-seal);
    --mn-primary-light: #eae3d4;
    --mn-accent-light: #f3e2de;
    --mn-primary-dark: #14161b;
    --mn-header-bg: #14161b;
    --mn-cover-bg: #ffffff;
    --mn-cover-separator: #14161b;

    --color-text: var(--sc-ink);
    --color-text-light: var(--sc-ink-2);
    --color-text-muted: var(--sc-ink-3);
    --color-bg: var(--sc-paper);
    --color-bg-light: var(--sc-paper-2);
    --color-border: var(--sc-rule);
    --color-sidebar-bg: #efe9db;

    --note-bg: #f3e2de;
    --note-border: var(--sc-seal);
    --note-color: var(--sc-seal);
    --example-bg: rgba(14, 106, 76, 0.07);
    --example-border: var(--sc-jade);
    --example-color: var(--sc-jade);
    --admonition-bg: #fbf0c9;
    --admonition-border: var(--sc-amber-rule);
    --admonition-color: var(--sc-amber);

    --font-body: "IBM Plex Sans", "Noto Sans SC", "PingFang SC", "Microsoft YaHei", system-ui, sans-serif;
    --font-sans: "IBM Plex Sans", "Noto Sans SC", "PingFang SC", "Microsoft YaHei", system-ui, sans-serif;
    --font-mono: "IBM Plex Mono", ui-monospace, "SF Mono", Menlo, Consolas, monospace;
  }

  html[data-theme="dark"] {
    --sc-ink: #ece7da;
    --sc-ink-2: #bab7ac;
    --sc-ink-3: #8b887f;
    --sc-paper: #0c0e12;
    --sc-paper-2: #12151b;
    --sc-panel: #141820;
    --sc-rule: rgba(236, 231, 218, 0.14);
    --sc-rule-strong: rgba(236, 231, 218, 0.32);
    --sc-seal: #ff6470;
    --sc-seal-soft: rgba(255, 100, 112, 0.12);
    --sc-jade: #6fd3a8;
    --sc-jade-bg: rgba(44, 160, 120, 0.14);
    --sc-amber: #e8bd55;
    --sc-amber-bg: rgba(210, 160, 30, 0.14);
    --sc-amber-rule: rgba(232, 189, 85, 0.5);

    --mn-primary: var(--sc-ink);
    --mn-accent: var(--sc-seal);
    --mn-primary-light: #1a1f29;
    --mn-accent-light: rgba(255, 100, 112, 0.14);
    --mn-primary-dark: #0c0e12;
    --mn-header-bg: #0c0e12;

    --color-text: var(--sc-ink);
    --color-text-light: var(--sc-ink-2);
    --color-text-muted: var(--sc-ink-3);
    --color-bg: var(--sc-paper);
    --color-bg-light: var(--sc-paper-2);
    --color-border: var(--sc-rule);
    --color-sidebar-bg: #10131a;

    --note-bg: rgba(255, 100, 112, 0.12);
    --note-border: var(--sc-seal);
    --note-color: var(--sc-seal);
    --example-bg: rgba(44, 160, 120, 0.1);
    --example-border: var(--sc-jade);
    --example-color: var(--sc-jade);
    --admonition-bg: rgba(210, 160, 30, 0.12);
    --admonition-border: var(--sc-amber-rule);
    --admonition-color: var(--sc-amber);
  }

  /* Display typography */
  h1, h2, h3, h4, h5, h6,
  .toc-heading, .toc-heading *,
  .gb-cover-class, .gb-cover-docid, .gb-cover-title, .gb-cover-title-other {
    font-family: "Fraunces", "Noto Serif SC", "Source Han Serif SC", "Songti SC", "STSong", Georgia, serif !important;
    font-optical-sizing: auto;
    letter-spacing: -0.015em;
  }
  h1, h2 { text-wrap: balance; }

  .doc-content a {
    color: var(--sc-seal);
    text-decoration-color: color-mix(in srgb, var(--sc-seal) 40%, transparent);
    text-underline-offset: 3px;
  }
  .doc-content a:hover { color: var(--sc-seal); }

  .doc-header {
    background: var(--sc-ink) !important;
    color: var(--sc-paper);
  }
  html[data-theme="dark"] .doc-header { background: #0c0e12 !important; }

  .toc-sidebar { border-right-color: var(--sc-rule); }
  .toc-link.toc-active, [data-theme="dark"] .toc-link.toc-active {
    background: var(--sc-seal-soft) !important;
    border-left-color: var(--sc-seal) !important;
    color: var(--sc-seal) !important;
  }
  [data-theme="dark"] .toc-link:hover { background: var(--mn-primary-light); color: var(--sc-ink); }
  [data-theme="dark"] .toc-link.toc-active { background: var(--sc-seal-soft) !important; color: var(--sc-seal) !important; }
  [data-theme="dark"] .toc-level-1 > .toc-link { color: var(--sc-ink); }
  [data-theme="dark"] .toc-heading { color: var(--sc-ink); }
  [data-theme="dark"] .toc-header { background: var(--mn-primary-light); border-color: var(--sc-rule); }

  [data-theme="dark"] h1, [data-theme="dark"] h2, [data-theme="dark"] h3,
  [data-theme="dark"] h4, [data-theme="dark"] h5, [data-theme="dark"] h6 { color: var(--sc-ink); }
  [data-theme="dark"] code { background: var(--mn-primary-light); color: #ece7da; }
  [data-theme="dark"] blockquote { color: var(--sc-ink-2); }
  [data-theme="dark"] .doc-content table caption { background: var(--sc-paper-2); border-color: var(--sc-rule); color: var(--sc-ink); }
  [data-theme="dark"] th { background: var(--mn-primary-light); color: var(--sc-ink); }
  [data-theme="dark"] td { border-color: var(--sc-rule); }
  [data-theme="dark"] tr:nth-child(even) td { background: var(--sc-paper-2); }
  [data-theme="dark"] tr:hover td { background: var(--mn-primary-light); }
  [data-theme="dark"] .sourcecode pre { background: #10131a; border-color: var(--sc-rule); color: #ece7da; }
  [data-theme="dark"] .doc-footer { background: var(--sc-paper-2); border-top-color: var(--sc-rule); color: var(--sc-ink-2); }
  [data-theme="dark"] .back-to-top { background: var(--sc-paper-2); border-color: var(--sc-rule); color: var(--sc-ink-2); }
  [data-theme="dark"] .back-to-top:hover { background: var(--sc-seal); color: #1a0a0d; border-color: var(--sc-seal); }
  [data-theme="dark"] .search-panel { background: var(--sc-paper-2); }
  [data-theme="dark"] .search-btn { background: var(--mn-primary-light); border-color: var(--sc-rule); }
  [data-theme="dark"] mark.search-match { background: rgba(255, 100, 112, 0.25); box-shadow: 0 0 0 1px rgba(255, 100, 112, 0.5); color: var(--sc-ink); }
  [data-theme="dark"] .theme-intro { background: var(--sc-paper-2); border-color: var(--sc-rule); }

  /* The GB cover is a facsimile of the printed page: keep ink-on-paper in
     every reader theme, including dark. */
  html[data-theme="dark"] .gb-cover, html[data-theme="dark"] .gb-cover * { color: #000; }
  html[data-theme="dark"] .gb-cover .gb-cover-title::after { background: #000; }

  /* Disclaimer banner */
  #sinocrypt-disclaimer {
    font-family: "IBM Plex Sans", "Noto Sans SC", system-ui, sans-serif;
    padding: 0.7rem 1.25rem;
    text-align: center;
    line-height: 1.55;
    font-size: 0.8rem;
    border-bottom: 1px solid var(--sc-amber-rule);
  }
  #sinocrypt-disclaimer.sc-disclaimer-caution {
    background: var(--sc-amber-bg);
    border-color: var(--sc-amber-rule);
    color: var(--sc-amber);
  }
  #sinocrypt-disclaimer.sc-disclaimer-official {
    background: var(--sc-jade-bg);
    border-color: var(--sc-jade);
    color: var(--sc-jade);
  }
  #sinocrypt-disclaimer p { margin: 0; }
  #sinocrypt-disclaimer p + p { margin-top: 0.25rem; }
  #sinocrypt-disclaimer .sc-d-strong { font-weight: 600; }
  #sinocrypt-disclaimer .sc-d-note { font-size: 0.92em; opacity: 0.9; }
  #sinocrypt-disclaimer a { color: inherit; text-decoration: underline; text-underline-offset: 2px; }

  /* Reader chrome contrast (axe WCAG 2.1 AA) */
  .reading-time, .toc-list-toggle, .doc-footer { color: var(--sc-ink-2); }
  .toc-list-count { color: var(--sc-ink-2); opacity: 1; }
  .sourcecode pre, .sourcecode pre .w { color: #d4d4e8; }
  .sourcecode pre .p, .sourcecode pre .pi, .sourcecode pre .g, .sourcecode pre .x { color: #d4d4e8; }
  .code-copy-btn { background: #26263e; color: #aeb6cc; border-color: #3a3a5c; opacity: 1; }
  .code-copy-btn:hover { background: #34345a; color: #e6e9f5; }

  /* Long inline MathML must scroll in its own box, not widen the page on mobile */
  .doc-content p .math-container, .doc-content li .math-container,
  .doc-content dd .math-container, .doc-content td .math-container {
    display: inline-block; max-width: 100%; overflow-x: auto; overflow-y: hidden;
    vertical-align: middle;
  }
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
    function focusableTables() {
      var wraps = document.querySelectorAll(".table-scroll-wrapper");
      for (var i = 0; i < wraps.length; i++) {
        var el = wraps[i];
        if (el.scrollWidth > el.clientWidth + 1 && !el.hasAttribute("tabindex")) {
          el.setAttribute("tabindex", "0");
          el.setAttribute("role", "region");
          el.setAttribute("aria-label", "Scrollable table");
        }
      }
    }
    if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", focusableTables);
    else focusableTables();
  })();
  </script>
HTML

html_files = Dir.glob(File.join(SITE_DIR, "**", "*.html")).sort
abort "no HTML files found under #{SITE_DIR}" if html_files.empty?

modified = skipped = 0
html_files.each do |path|
  html = File.read(path)
  if html.include?(MARKER) || !html.include?("</head>")
    skipped += 1
    next
  end
  html = html.sub("</head>", "#{FONTS}\n#{STYLE}\n#{SCRIPT}\n</head>")
  File.write(path, html)
  modified += 1
end

puts "doc_theme: modified=#{modified} skipped=#{skipped}"
