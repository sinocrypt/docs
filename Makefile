SITE_DIR := _site

# Mirrors .github/workflows/generate.yml:
#   site chrome YAMLs -> build (all sources, Docker) -> assemble -> bilingual
#   views -> disclaimer. The site chrome (top bar, breadcrumb, edition
#   switcher, footer credit) is rendered by the HTML engine from each
#   source's :html-site-chrome: attribute.
# The bilingual views come from the engine's native merge
# (Metanorma::Document::CLI merge-bilingual), one zh/en pair at a time.
# The disclaimer must be injected AFTER the bilingual merge: the bilingual
# pages are built from the Chinese shell, so a banner injected earlier would
# be the Chinese page's yellow one (and would be stripped by the merge).
.PHONY: all build assemble bilingual post clean

all: build assemble bilingual post

build:
	bash scripts/build_all.sh

assemble:
	ruby scripts/assemble_site.rb

bilingual:
	bundle exec ruby -r metanorma/document -r metanorma/document/cli -e 'pairs = Dir.glob("$(SITE_DIR)/documents/**/*-zh.html").sort.filter_map { |zh| en = zh.sub(/-zh\.html\z/, "-en.html"); [zh, en] if File.exist?(en) }; abort "no -zh/-en HTML pairs found under $(SITE_DIR)/documents" if pairs.empty?; pairs.each { |zh, en| Metanorma::Document::CLI.run(["merge-bilingual", zh, en]) }'

post:
	ruby scripts/inject_disclaimer.rb $(SITE_DIR)

clean:
	rm -rf $(SITE_DIR)
