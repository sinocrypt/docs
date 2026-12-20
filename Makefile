SITE_DIR := _site

# Mirrors .github/workflows/generate.yml:
#   build (all sources, Docker) -> assemble -> bilingual views -> disclaimer
#   -> site nav -> scrub -> reader theme.
# The disclaimer must be injected AFTER merge_bilingual: the bilingual pages
# are built from the Chinese shell, so a banner injected earlier would be the
# Chinese page's yellow one (and would be stripped by the merge).
.PHONY: all build assemble bilingual post fixups clean

all: build assemble bilingual post fixups

build:
	bash scripts/build_all.sh

assemble:
	ruby scripts/assemble_site.rb

bilingual:
	ruby scripts/merge_bilingual.rb $(SITE_DIR)/documents

post:
	ruby scripts/inject_disclaimer.rb $(SITE_DIR)

fixups:
	ruby scripts/inject_site_nav.rb $(SITE_DIR)
	ruby scripts/scrub_metanorma.rb $(SITE_DIR)
	ruby scripts/inject_doc_theme.rb $(SITE_DIR)

clean:
	rm -rf $(SITE_DIR)
