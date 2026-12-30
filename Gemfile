source "https://rubygems.org"

# The GB HTML stack: the document-model HTML engine (metanorma-gb >= 1.5.30,
# metanorma >= 3.5.54). The metanorma/metanorma:latest image ships an older
# bundle; CI installs this bundle and runs `bundle exec metanorma`.
# metanorma-cli 1.19.16 is the released CLI carrying `--no-valid` and the
# Precono JSONL output channels.
gem "metanorma-cli", "= 1.19.16"
gem "metanorma-gb", "= 1.5.43"
gem "metanorma", "= 3.6.27"
gem "lutaml", "= 0.12.71"
# moxml 0.6.90+ omits wrapper-class minting on HTML-parsed documents, so
# create_element nodes fetch as bare binding natives and text= raises
# NoMethodError in merge-bilingual; pin until the fix release lands.
gem "moxml", "= 0.6.89"
