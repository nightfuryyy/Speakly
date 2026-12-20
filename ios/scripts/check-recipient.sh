#!/usr/bin/env bash
# The tester package is encrypted to one recipient certificate. Rotate by
# replacing both files in ios/Support; the workflow itself never changes.
set -euo pipefail
cd "$(dirname "$0")/.."
cert=Support/tester-recipient.crt
pin=Support/tester-recipient.sha256
openssl3=openssl
if command -v brew > /dev/null && [[ -x "$(brew --prefix openssl@3 2>/dev/null)/bin/openssl" ]]; then
    openssl3="$(brew --prefix openssl@3)/bin/openssl"
fi
test -s "$cert" && test -s "$pin" || { echo "::error::Missing $cert or $pin"; exit 1; }
expected="$(tr -d '[:space:]' < "$pin")"
actual="$("$openssl3" x509 -in "$cert" -noout -fingerprint -sha256 | cut -d= -f2)"
if [[ "$actual" != "$expected" ]]; then
    echo "::error::Recipient certificate does not match $pin"
    exit 1
fi
expiry="$("$openssl3" x509 -in "$cert" -noout -enddate | cut -d= -f2)"
if ! "$openssl3" x509 -in "$cert" -noout -checkend 0 > /dev/null; then
    echo "::error::Recipient certificate expired ($expiry). Ask the tester for a new certificate and replace $cert and $pin."
    exit 1
fi
if ! "$openssl3" x509 -in "$cert" -noout -checkend 259200 > /dev/null; then
    echo "::warning::Recipient certificate expires within 3 days ($expiry). Rotate $cert and $pin soon."
fi
echo "Recipient certificate valid until $expiry"
