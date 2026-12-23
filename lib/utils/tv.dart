import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/material.dart';
import 'package:watchtower/services/device_capabilities.dart';

/// Whether the current UI should use the 10-foot television layout.
///
/// A 1080p Android TV reports roughly 960 × 540 dp (density 2), so a width
/// threshold alone never fires. Prefer the native Leanback flag, then the
/// directional navigation mode Flutter derives from the platform, and only
/// fall back to a very wide window for desktop/box builds that report neither.
bool isTvUi(BuildContext context) {
  if (DeviceCapabilities.isTelevision) return true;
  final media = MediaQuery.maybeOf(context);
  if (media == null) return false;
  if (media.navigationMode == NavigationMode.directional) return true;
  return media.size.width >= 1600;
}

/// Scale applied to the reader chrome on TV.
///
/// Kept in one place so the rail, the app bar and the settings panel agree on
/// the same size. The manga page is never scaled by this value.
double tvChromeScale(BuildContext context, double configuredScale) {
  if (!isTvUi(context)) return 1.0;
  return configuredScale.clamp(1.0, 1.75).toDouble();
}

/// Whether the app runs somewhere a two-pane settings hub makes sense: a
/// television or a desktop computer.
///
/// Phones and tablets keep the single-column list, where a permanent left dock
/// would eat half the screen.
bool isDesktopOrTv(BuildContext context) {
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) return true;
  return isTvUi(context);
}
