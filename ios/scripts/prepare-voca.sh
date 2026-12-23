#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=Generated/MicroVoca
mkdir -p "$out"
cp MicroVoca/{phones.json,splits.json,NOTICE,LICENSE,LICENSE.cmudict,LICENSE.homograph-data} "$out/"
for name in Encoder Decoder Vocoder; do
    xcrun coremlcompiler compile "MicroVoca/$name.mlpackage" "$out"
done
