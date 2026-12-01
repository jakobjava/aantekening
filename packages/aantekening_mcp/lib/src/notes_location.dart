/// Where the notes are on this computer, found as the app finds them, and
/// where the server keeps its own index of them.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Finds the notes folder and the server's index (see the library comment).
abstract final class NotesLocation {
  /// The app's identifier, the name of its folder beside the user's data.
  static const String appId = 'dev.aantekening.aantekening';

  /// The notes folder the app opens: `AANTEKENING_HOME` if set, as for the
  /// app; else the folder chosen in its settings; else its own.
  static String notesFolder({Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;
    final override = env['AANTEKENING_HOME'];
    if (override != null && override.isNotEmpty) return override;
    final support = appFolder(environment: env);
    final chosen = _chosenFolder(File(p.join(support, 'preferences.json')));
    return chosen ?? p.join(support, 'workspace');
  }

  /// Where the app keeps its settings, as Flutter's `path_provider` puts
  /// it on each system.
  static String appFolder({Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'] ?? '.';
    if (Platform.isWindows) {
      final roaming = env['APPDATA'] ?? p.join(home, 'AppData', 'Roaming');
      return p.join(roaming, 'dev.aantekening', 'aantekening');
    }
    if (Platform.isMacOS) {
      return p.join(home, 'Library', 'Application Support', appId);
    }
    final data = env['XDG_DATA_HOME'];
    return p.join(
      data != null && data.isNotEmpty ? data : p.join(home, '.local', 'share'),
      appId,
    );
  }

  /// Where the server keeps its index of the notes: beside the user's
  /// caches, apart from the app's, never in the notes folder.
  static String indexFolder({Map<String, String>? environment}) {
    final env = environment ?? Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'] ?? '.';
    if (Platform.isWindows) {
      final local = env['LOCALAPPDATA'] ?? p.join(home, 'AppData', 'Local');
      return p.join(local, 'aantekening-mcp');
    }
    if (Platform.isMacOS) {
      return p.join(home, 'Library', 'Caches', 'aantekening-mcp');
    }
    final cache = env['XDG_CACHE_HOME'];
    return p.join(
      cache != null && cache.isNotEmpty ? cache : p.join(home, '.cache'),
      'aantekening-mcp',
    );
  }

  /// The notes folder chosen in the app's [preferences], if one is.
  static String? _chosenFolder(File preferences) {
    try {
      final json = jsonDecode(preferences.readAsStringSync());
      final chosen = json is Map<String, Object?> ? json['notesFolder'] : null;
      return chosen is String && chosen.isNotEmpty ? chosen : null;
    } on Object {
      return null;
    }
  }
}
