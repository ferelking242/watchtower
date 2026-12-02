#!/usr/bin/env bash
# Captures the app on the emulator started by .github/workflows/ui-screenshots.yml.
#
# The app chooses its layout from the available width in dp (AppUI.device), so a
# single emulator covers every tier: resizing the display between passes is what
# produces the phone / desktop / TV renders.
#
# Run locally against a booted emulator or a USB device:
#   bash tool/ui_screenshots.sh
set -u
cd "$(dirname "$0")/.."

fail=0
shot_dir_root="${WT_SHOT_ROOT:-screenshots}"
passes="${WT_PASSES:-onboarding phone desktop tv}"
max_screens="${WT_MAX_SCREENS:-0}"
pass_timeout="${WT_PASS_TIMEOUT:-1500}"
pass_retries="${WT_PASS_RETRIES:-1}"
# Space separated KEY=VALUE pairs forwarded as --dart-define (diagnostics).
extra_defs=""
for define in ${WT_EXTRA_DEFINES:-}; do
  extra_defs="$extra_defs --dart-define=$define"
done
# Profile by default: an AOT build has no debug banner and no overflow stripes,
# so the gallery shows the app as users see it. `--release` is not an option —
# the app reports through the VM service extension that release builds drop.
build_mode="${WT_BUILD_MODE:-profile}"

case "$build_mode" in
  release) mode_flag="--release" ;;
  profile) mode_flag="--profile" ;;
  debug) mode_flag="--debug" ;;
  *) echo "unknown build mode: $build_mode" >&2; exit 2 ;;
esac

for key in window_animation_scale transition_animation_scale animator_duration_scale; do
  adb shell settings put global "$key" 0 >/dev/null 2>&1
done

# The Smart Library screen asks for media access on open. A permission dialog
# stops the frame pipeline, and the tour then waits on a frame that never
# comes, so grant everything up front. The app is installed by the first pass;
# until then these fail silently.
grant_permissions() {
  for perm in READ_MEDIA_VIDEO READ_MEDIA_AUDIO READ_MEDIA_IMAGES \
    POST_NOTIFICATIONS; do
    adb shell pm grant com.watchtower.app "android.permission.$perm" \
      >/dev/null 2>&1 || true
  done
  adb shell appops set com.watchtower.app MANAGE_EXTERNAL_STORAGE allow \
    >/dev/null 2>&1 || true
  adb shell appops set com.watchtower.app SYSTEM_ALERT_WINDOW allow \
    >/dev/null 2>&1 || true
}

# collect_tombstones <tier> <attempt>
#
# A native abort (Scudo, SIGSEGV) leaves a tombstone with the memory map, and
# that map is the only way to turn the absolute pcs of the logcat backtrace
# into offsets inside libapp.so. Without it the crash can be reported but never
# symbolized.
collect_tombstones() {
  dir="$shot_dir_root/_tombstones-$1-$2"
  mkdir -p "$dir"
  adb root >/dev/null 2>&1 || true
  sleep 2
  adb pull /data/tombstones "$dir/tombstones" >/dev/null 2>&1 || true
  adb pull /data/anr "$dir/anr" >/dev/null 2>&1 || true
  if [ -d "$dir/tombstones" ]; then
    echo "collected $(ls "$dir/tombstones" | wc -l) tombstone(s) in $dir"
  else
    rmdir "$dir" 2>/dev/null || true
  fi
}

# A heap overflow only shows up as a corrupted header at some later free, in a
# thread that has nothing to do with the writer. Scudo's back guard turns the
# overflowing store itself into a SIGSEGV, so the tombstone names the writer.
if [ "${WT_MALLOC_GUARD:-0}" = "1" ]; then
  adb root >/dev/null 2>&1 || true
  sleep 3
  adb shell setprop libc.debug.malloc.options back_guard >/dev/null 2>&1 || true
  adb shell setprop libc.debug.malloc.program com.watchtower.app \
    >/dev/null 2>&1 || true
fi

# run_pass <tier> <wm-size|reset> <density|reset> <skip-onboarding> <onboarding-only>
run_pass() {
  tier="$1"
  size="$2"
  density="$3"
  skip="$4"
  onboarding_only="$5"

  if [ "$size" = "reset" ]; then
    adb shell wm size reset >/dev/null 2>&1
    adb shell wm density reset >/dev/null 2>&1
  else
    adb shell wm size "$size" >/dev/null 2>&1
    adb shell wm density "$density" >/dev/null 2>&1
  fi
  sleep 3
  # The onboarding tier only means something on a clean install: a reinstall
  # keeps the app data, so the second onboarding pass would start on the home
  # screen instead of the wizard.
  if [ "$onboarding_only" = "true" ]; then
    adb shell pm clear com.watchtower.app >/dev/null 2>&1 || true
  fi
  grant_permissions
  echo "::group::capture $tier — $(adb shell wm size | tr -d '\r') @ $(adb shell wm density | tr -d '\r')"

  # The captures only reach the host when the test finishes, so a process death
  # in the middle of a pass loses the whole tier. Retry once before giving up.
  attempt=1
  while : ; do
    WT_SHOT_DIR="$shot_dir_root/$tier" timeout "$pass_timeout" flutter drive \
      --driver=test_driver/screenshots.dart \
      --target=integration_test/ui_tour_test.dart \
      -d emulator-5554 \
      "$mode_flag" \
      --dart-define=WT_PROFILE="$tier" \
      --dart-define=WT_SKIP_ONBOARDING="$skip" \
      --dart-define=WT_ONBOARDING_ONLY="$onboarding_only" \
      --dart-define=WT_MAX_SCREENS="$max_screens" \
      --dart-define=TMDB_READ_TOKEN="${TMDB_READ_TOKEN:-}" \
      $extra_defs && break
    if [ "$attempt" -ge "$((pass_retries + 1))" ]; then
      fail=1
      # A launch failure only shows up in logcat; keep it next to the captures.
      adb logcat -d -t 3000 > "$shot_dir_root/$tier-logcat.txt" 2>/dev/null || true
      collect_tombstones "$tier" "$attempt"
      break
    fi
    collect_tombstones "$tier" "$attempt"
    attempt=$((attempt + 1))
    echo "retrying $tier pass (attempt $attempt)"
  done

  echo "::endgroup::"
}

# First launch has no onboarding marker: capture the showcase. The tour then
# writes the marker, so the three layout passes open straight on the shell.
# WT_PASSES lets a run target a single tier (smoke test) instead of all four.
for pass in $passes; do
  case "$pass" in
    onboarding) run_pass onboarding reset reset false true ;;
    phone) run_pass phone reset reset true false ;;
    desktop) run_pass desktop 1440x900 160 true false ;;
    tv) run_pass tv 1920x1080 160 true false ;;
    *) echo "unknown pass: $pass" >&2; fail=1 ;;
  esac
done

exit "$fail"
