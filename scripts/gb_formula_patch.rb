# frozen_string_literal: true

# Workaround for metanorma-gb 1.5.x HTML output: its formula_parse1 reads the
# raw <stem> node, whose HTML handler (semx_stem_parse) is a no-op, so every
# [stem] / [latexmath] block renders as an empty <div class="formula">. The
# rendered MathML lives in the presentation-layer <fmt-stem> sibling (the node
# isodoc's default formula_parse1 reads). Re-map it here until a metanorma-gb
# release carries the fix.
#
# Loaded via RUBYOPT in generate.yml and build_all.sh.

require "metanorma-gb"

module IsoDoc
  module Gb
    module BaseConvert
      def formula_parse1(node, out)
        out.div **attr_code(class: "formula") do |div|
          insert_tab(div, 1)
          parse(node.at(ns("./fmt-stem")), div)
          lbl = node&.at(ns("./fmt-name"))&.text
          unless lbl.nil?
            insert_tab(div, 1)
            div << lbl
          end
        end
      end
    end
  end
end
