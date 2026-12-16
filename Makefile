SITE_DIR := _site

.PHONY: all site post bilingual clean

all: site post bilingual

site:
	metanorma site generate --agree-to-terms

post:
	ruby scripts/inject_disclaimer.rb $(SITE_DIR)

bilingual:
	ruby scripts/merge_bilingual.rb $(SITE_DIR)/documents
	ruby scripts/inject_site_nav.rb $(SITE_DIR)
	ruby scripts/scrub_metanorma.rb $(SITE_DIR)
	ruby scripts/fix_gb_html.rb $(SITE_DIR)

clean:
	rm -rf $(SITE_DIR)
