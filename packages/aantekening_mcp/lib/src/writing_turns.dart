/// Turns at writing in the notes, for agents at work on them at once, each
/// with a server of its own (ADR 77).
library;

import 'dart:io';

/// Lets one server at a time write, by a lock on the file at [path], which
/// every server of the same notes uses.
///
/// Each reads what changed in the notes folder and then writes. Two doing so
/// at once would each write a page the other had not read, and one of the two
/// would be kept as another version of it.
final class WritingTurns {
  const WritingTurns(this.path);

  final String path;

  /// Does [write] once no other server is writing. The lock goes with the
  /// program that has it, so one that was stopped keeps nobody waiting.
  Future<T> take<T>(Future<T> Function() write) async {
    final file = await File(path).open(mode: FileMode.append);
    try {
      await file.lock(FileLock.blockingExclusive);
      return await write();
    } finally {
      await file.close();
    }
  }
}
