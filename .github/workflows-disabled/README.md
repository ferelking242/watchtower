# Disabled workflows

Moved here on purpose: only `build-android-tv.yml` (Android TV APK →
`android-tv-latest` release) is allowed to run. GitHub only schedules files in
`.github/workflows/`, so nothing in this directory ever executes.

To re-enable one, move it back:

    git mv .github/workflows-disabled/<file>.yml .github/workflows/
