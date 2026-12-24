/// The window as the desktop has it: its name in the desktop's list of
/// windows, and its asking to be looked at.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Asks things of the desktop's window, where it can be asked: on Linux.
abstract final class DesktopWindow {
  static const MethodChannel _channel = MethodChannel('aantekening/window');

  /// Calls it [title].
  static void name(String title) => _ask('title', title);

  /// Has the desktop mark it, unless it is the one in use.
  static void wantAttention() => _ask('attention');

  static void _ask(String method, [Object? argument]) {
    if (defaultTargetPlatform != TargetPlatform.linux) return;
    unawaited(
      _channel
          .invokeMethod<void>(method, argument)
          // Without the runner, in a test, there is no window to ask.
          .onError<MissingPluginException>((_, _) {}),
    );
  }
}
