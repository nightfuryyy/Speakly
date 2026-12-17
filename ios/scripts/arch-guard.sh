#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Cheap guardrails, not a substitute for Swift compilation or a design review.
rule='(^|[^a-zA-Z0-9_])(SpeaklyServices|AVFoundation|AVFAudio|AVAudioEngine|URLSession|URLRequest|FileManager|UserDefaults|Keychain|Security|CoreData|SwiftData|Network|print|NSLog)([^a-zA-Z0-9_]|$)|try!|Task[.]detached'
for sample in 'import SpeaklyServices' 'URLSession.shared' 'FileManager.default' 'import AVFAudio' 'UserDefaults.standard' 'try! run()'; do
    if ! printf '%s\n' "$sample" | grep -Eq "$rule"; then echo 'Guard self-test failed'; exit 1; fi
done
folder=Packages/SpeaklyKit/Sources/SpeaklyFeatures
test -f "$folder/PracticeScreen.swift"
if grep -rEn "$rule" "$folder"; then echo 'Move I/O out of Features'; exit 1; fi
if grep -rEn 'import (SwiftUI|AVFAudio|AVFoundation|SpeaklyServices|SpeaklyFeatures)' Packages/SpeaklyKit/Sources/SpeaklyCore; then
    echo 'Core must not import UI or Services'; exit 1
fi
