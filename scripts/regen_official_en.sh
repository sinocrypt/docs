#!/usr/bin/env bash
# Regenerates all 15 official English texts (gmbz.org.cn translations) with
# the fixed gmbz-style parser. These are exact transcriptions — no draft flag.
set -uo pipefail
cd "$(dirname "$0")/.."
EN=/tmp/private-references/gmkits/english-official
ok=0; fail=0

mk() { # id pdf title
  local id="$1" pdf="$2" title="$3"
  mkdir -p "sources/$id"
  ruby scripts/transcribe_pdf.rb --pdf "$pdf" --title "$title" --out "/tmp/en-official-$id.adoc" > /dev/null 2>&1 || { echo "FAIL transcribe $id"; fail=$((fail+1)); return; }
  ruby scripts/clean_body.rb "/tmp/en-official-$id.adoc" > /dev/null
  ruby scripts/assemble_doc.rb --id "$id" --lang en --body "/tmp/en-official-$id.adoc" --out "sources/$id/$id-en.adoc" > /dev/null 2>&1 && ok=$((ok+1)) || { echo "FAIL assemble $id"; fail=$((fail+1)); }
}

mk gmt-0002-2012 "$EN/SM4 Block Cipher Algorithm.pdf" "SM4 Block Cipher Algorithm"
mk gmt-0003-1-2012 "$EN/SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves Part 1 General.pdf" "SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 1: General"
mk gmt-0003-2-2012 "$EN/SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves Part 2 Digital Signature Algorithm.pdf" "SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 2: Digital Signature Algorithm"
mk gmt-0003-3-2012 "$EN/SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves Part 3 Key Exchange Protocol.pdf" "SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 3: Key Exchange Protocol"
mk gmt-0003-4-2012 "$EN/SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves Part 4 Public Key Encryption Algorithm.pdf" "SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 4: Public Key Encryption Algorithm"
mk gmt-0003-5-2012 "$EN/SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves Part 5 Parameter Definition.pdf" "SM2 Public Key Cryptographic Algorithms Based on Elliptic Curves — Part 5: Parameter Definition"
mk gmt-0004-2012 "$EN/SM3 Cryptographic Hash Algorithm.pdf" "SM3 Cryptographic Hash Algorithm"
mk gmt-0044-1-2016 "$EN/SM9 Identity-based Cryptographic Algorithms Part 1： General.pdf" "SM9 Identity-based Cryptographic Algorithms — Part 1: General"
mk gmt-0044-2-2016 "$EN/SM9 Identity-based Cryptographic Algorithms Part 2： Digital signature algorithm.pdf" "SM9 Identity-based Cryptographic Algorithms — Part 2: Digital Signature Algorithm"
mk gmt-0044-3-2016 "$EN/SM9 Identity-based Cryptographic Algorithms Part 3： Key exchange protocol.pdf" "SM9 Identity-based Cryptographic Algorithms — Part 3: Key Exchange Protocol"
mk gmt-0044-4-2016 "$EN/SM9 Identity-based Cryptographic Algorithms Part 4： Key encapsulation mechanism and public key encryption algorithm.pdf" "SM9 Identity-based Cryptographic Algorithms — Part 4: Key Encapsulation Mechanism and Public Key Encryption Algorithm"
mk gmt-0044-5-2016 "$EN/SM9 Identity-based Cryptographic Algorithms Part 5： Parameter definition.pdf" "SM9 Identity-based Cryptographic Algorithms — Part 5: Parameter Definition"
mk gmt-0001-1-2012 "$EN/ZUC Stream Cipher Algorithm Part 1： Algorithm Description.pdf" "ZUC Stream Cipher Algorithm — Part 1: Algorithm Description"
mk gmt-0001-2-2012 "$EN/ZUC Stream Cipher Algorithm Part 2： Confidentiality Algorithm.pdf" "ZUC Stream Cipher Algorithm — Part 2: Confidentiality Algorithm"
mk gmt-0001-3-2012 "$EN/ZUC Stream Cipher Algorithm Part 3： Integrity Algorithm.pdf" "ZUC Stream Cipher Algorithm — Part 3: Integrity Algorithm"

echo "official EN regeneration: ok=$ok fail=$fail"
