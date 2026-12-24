/// Finding the notes on a phone (ADR 65): a sync app has put the folder
/// somewhere in the phone's storage, and it is looked for there rather than
/// asked for.
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../files/notes_location.dart';
import '../look/controls.dart';
import '../preferences.dart';
import '../providers.dart';
import 'phone.dart';

/// How deep a notes folder is looked for, and in how many folders at most.
const int _deepest = 8;
const int _most = 20000;

/// The folders of notes in [root], those nearest it first. Hidden folders
/// are passed over, and `Android`, which is the apps' own.
List<String> notesFoldersIn(String root) {
  final found = <String>[];
  var level = <Directory>[Directory(root)];
  var seen = 0;
  for (var depth = 0; depth <= _deepest && level.isNotEmpty; depth++) {
    final next = <Directory>[];
    for (final directory in level) {
      if (++seen > _most) return found;
      if (NotesFolder(directory.path).readIdentity() != null) {
        found.add(directory.path);
        continue;
      }
      try {
        for (final entity in directory.listSync(followLinks: false)) {
          if (entity is! Directory) continue;
          final name = p.basename(entity.path);
          if (name.startsWith('.') || (depth == 0 && name == 'Android')) {
            continue;
          }
          next.add(entity);
        }
      } on FileSystemException {
        // Not the app's to look in.
      }
    }
    level = next;
  }
  return found;
}

/// [notesFoldersIn] on an isolate of its own, as a phone's storage is large.
/// Out here, where what is sent to it can hold nothing of the window.
Future<List<String>> _lookIn(String root) =>
    Isolate.run(() => notesFoldersIn(root));

/// Where the notes are looked for: the phone's storage; nowhere on a
/// computer, which is told where they are.
final notesSearchedProvider = Provider<String?>(
  (ref) => Platform.isAndroid ? Phone.sharedStorage : null,
);

/// Shown while there are no notes to read: asks for leave to read the
/// phone's files, looks for the notes, and opens those chosen.
class FindNotes extends ConsumerStatefulWidget {
  const FindNotes({super.key});

  @override
  ConsumerState<FindNotes> createState() => _FindNotesState();
}

class _FindNotesState extends ConsumerState<FindNotes> {
  /// Null until it is known.
  bool? _mayRead;

  /// The folders found; null while they are looked for.
  List<String>? _found;

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Leave is given in the system's settings: looked at again on the way
    // back from them.
    _lifecycle = AppLifecycleListener(onResume: () => unawaited(_look()));
    unawaited(_look());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _look() async {
    final root = ref.read(notesSearchedProvider);
    final mayRead = await Phone.mayReadFiles();
    if (!mounted) return;
    setState(() {
      _mayRead = mayRead;
      _found = null;
    });
    if (!mayRead) return;
    final found = root == null ? const <String>[] : await _lookIn(root);
    if (mounted) setState(() => _found = found);
  }

  Future<void> _open(String folder) async {
    final preferences = await ref.read(preferencesProvider.future);
    await preferences.set(notesFolderKey, folder);
    ref
      ..invalidate(notesFolderProvider)
      ..invalidate(storeProvider);
  }

  @override
  Widget build(BuildContext context) {
    final root = ref.watch(notesSearchedProvider);
    final found = _found;
    if (_mayRead == false) {
      return EmptyMessage(
        'aantekening may not read the files on this phone yet.',
        detail:
            'The notes are kept in a folder that a sync app brings here. '
            'They are only read, never changed.',
        actions: <Widget>[
          PillButton(
            'Allow it in the settings',
            lit: true,
            onPressed: () => unawaited(Phone.askToReadFiles()),
          ),
        ],
      );
    }
    if (_mayRead == null || found == null) return const Loading();
    if (found.isEmpty) {
      return EmptyMessage(
        'There are no notes here yet.',
        detail: root == null
            ? 'Set AANTEKENING_HOME to the notes folder.'
            : 'Have a sync app bring the notes folder to this phone, then '
                  'look again.',
        actions: <Widget>[
          PillButton(
            'Look again',
            lit: true,
            onPressed: () => unawaited(_look()),
          ),
        ],
      );
    }
    return EmptyMessage(
      found.length == 1 ? 'Your notes are here.' : 'Which notes?',
      actions: <Widget>[
        for (final folder in found)
          PillButton(
            root == null ? folder : p.relative(folder, from: root),
            lit: found.length == 1,
            onPressed: () => unawaited(_open(folder)),
          ),
      ],
    );
  }
}
