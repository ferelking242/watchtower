---
name: Flutter and Android build verification
description: Repository build validation and a case-sensitive JitPack coordinate for NewPipe.
---

Use Flutter 3.47.2 (Dart 3.11+) for dependency resolution, analysis, and builds. After a push, check the repository's Flutter analysis and `build_web.yml` workflows before claiming validation or deployment success.

**Why:** The workspace-provided Flutter SDK can be older than the project's SDK constraint, so local `pub get` and analysis may produce misleading missing-package errors before Dart code is checked.

**How to apply:** Prefer the repository's GitHub Actions workflows for authoritative validation when the local SDK is below `pubspec.yaml` minimum. GitHub Actions may be disabled at the repository level, so verify that runs actually start and finish.

For Android builds using `flutter_new_pipe_extractor`, JitPack requires the artifact segment `NewPipeExtractor` with its original capitalization; lowercase `newpipeextractor` returns 404.

**Why:** A Gradle resolution override lowercased the artifact and caused the release build to fail, while the uppercase JitPack URL resolved successfully.

**How to apply:** Preserve `com.github.teamnewpipe:NewPipeExtractor:<version>` when adding or changing Android Gradle resolution rules.
**2026-11-26 — Flutter 3.50.1 also works.** Installed at `/tmp/sdk/flutter`. It
resolves, analyses and tests the repo with 0 errors, but every
`package:flutter/material.dart` import becomes an info ("deprecated, use
material_ui") and `flutter pub get` rewrites `linux/`, `windows/`, `macos/`
`generated_plugin*` files by reordering plugin lists. Revert those generated
files (`git checkout -- linux/flutter/generated_plugin_registrant.cc ...`) so the
commit stays about the code change.
