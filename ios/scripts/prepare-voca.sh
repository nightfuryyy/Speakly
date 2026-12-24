#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 scripts/voca-catalog.py
mkdir -p Generated
stage=$(mktemp -d Generated/voca.XXXXXXXX)
trap 'rm -rf "$stage"' EXIT
cp MicroVoca/{phones.json,splits.json,NOTICE,LICENSE,LICENSE.cmudict,LICENSE.homograph-data} "$stage/"
for name in Encoder Decoder Vocoder; do
    xcrun coremlcompiler compile "MicroVoca/$name.mlpackage" "$stage"
done
python3 scripts/voca_bundle.py "$stage"
# Replace only this generated folder after all three models have passed validation.
if [[ -e Generated/MicroVoca ]]; then mv Generated/MicroVoca "$stage.old"; fi
mv "$stage" Generated/MicroVoca
rm -rf "$stage.old"
