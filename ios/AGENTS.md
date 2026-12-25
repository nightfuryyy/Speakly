# Speakly iOS

- Base: `ios-main`. Propose changes on `ios/<name>` via PR to `ios-main`, not the web branch.
- Minimum iOS 17. Use GitHub Actions for Apple-toolchain builds and tests. Do not check in generated Xcode projects or artifacts.
- Keep the first lesson usable offline. Never log or upload recordings, transcripts, API keys, pairing files, user data or raw errors. No runtime third-party dependencies.
- A successful simulator run is not iPhone acceptance. Record the hardware checks in `docs/ios/install-sidestore.md`. No public binaries, debug symbols, feeds or raw logs.
- Do not alter the web app, Worker or data services as part of a native UI change.
- Open PRs with `gh pr create --base ios-main`. New App files must not import SpeaklyServices (`scripts/arch-guard.sh`); put UI in SpeaklyFeatures.
- Tester IPA: push a commit with `[tester-ipa]` to an `ios/*` branch; it packages with Xcode 26 only after `core` and the Xcode 26 Simulator suite pass on that commit (the Xcode 27 job is informational). Adding `[ipa-only]` skips the Simulator suite and packages after `core`: quick personal builds only, never release evidence. A temporary `ios/ci-focused.json` reruns only the failed and new Simulator cases of the run it records; remove it afterwards. Rotate the recipient via `ios/Support/tester-recipient.crt` + `.sha256`.
- Record issues only as closed `SupportReport.Code` values through `SupportLog.shared`; never messages, URLs, bodies or user text. Remote hosts live in `ServiceHosts`.
