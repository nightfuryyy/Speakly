# Speakly iOS

- Base: `ios-main`. Propose changes on `ios/<name>` via PR to `ios-main`, not the web branch.
- Minimum iOS 17. Use GitHub Actions for Apple-toolchain builds and tests. Do not check in generated Xcode projects or artifacts.
- Keep the first lesson usable offline. Never log or upload recordings, transcripts, API keys, pairing files, user data or raw errors. No runtime third-party dependencies.
- A successful simulator run is not iPhone acceptance. Record the hardware checks in `docs/ios/install-sidestore.md`. No public binaries, debug symbols, feeds or raw logs.
- Do not alter the web app, Worker or data services as part of a native UI change.
