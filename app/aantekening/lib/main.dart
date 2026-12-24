import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/editor/trackpad.dart';
import 'src/error_log.dart';
import 'src/input_trace.dart';
import 'src/look/thing_icons.dart';

void main() {
  AantekeningBinding.ensureInitialized();
  ErrorLog.install();
  unawaited(
    getApplicationSupportDirectory().then(
      (folder) => ErrorLog.keepIn(folder.path),
      onError: (Object _) {},
    ),
  );
  // The caret of a field stands still (grondwet 6.4): the framework's one
  // switch for it.
  EditableText.debugDeterministicCursor = true;
  installInputTrace();
  listenToTouchpadFingers();
  registerFontLicence();
  unawaited(ThingIcons.load());
  runApp(
    ProviderScope(
      // What fails is said at once, where it shows, for the person to try
      // again: never tried again unseen, behind a wheel turning for half a
      // minute.
      retry: (_, _) => null,
      child: const AantekeningApp(),
    ),
  );
}
