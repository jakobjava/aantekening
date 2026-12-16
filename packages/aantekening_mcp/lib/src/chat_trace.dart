/// What an agent did with the notes, for the chat it did it in (ADR 60).
library;

import 'dart:convert';
import 'dart:io';

/// The chat `aantekening-mcp` serves, and where it tells the app what the
/// agent read, made and changed: one line of JSON for each,
/// `{"how": "read", "id": "01J…"}`, added to [log] as it happens.
///
/// The app keeps the chat; this only tells it, so the two never write one
/// file. A thing made also names the chat itself, in its own data: a file's
/// contents their `chat`.
final class ChatTrace {
  const ChatTrace(this.chat, {this.log});

  /// The chat's id, as the app keeps it.
  final String chat;

  /// Where what was done is told, if the app is listening.
  final File? log;

  /// Tells that the agent did [how] — `read`, `made` or `edited` — to the
  /// notebook, section, page or file [id]. A log that cannot be written
  /// loses only this.
  void record(String how, String id) {
    final log = this.log;
    if (log == null) return;
    try {
      log
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(
          '${jsonEncode(<String, String>{'how': how, 'id': id})}\n',
          mode: FileMode.append,
          flush: true,
        );
    } on FileSystemException catch (error) {
      stderr.writeln('What the agent did could not be told: $error');
    }
  }

  /// What [log] tells, in the order it was done: each `how` and `id`.
  static List<({String how, String id})> read(File log) {
    if (!log.existsSync()) return const <({String how, String id})>[];
    final out = <({String how, String id})>[];
    for (final line in log.readAsLinesSync()) {
      try {
        if (jsonDecode(line) case {
          'how': final String how,
          'id': final String id,
        }) {
          out.add((how: how, id: id));
        }
      } on FormatException {
        // Cut short as it was written: the rest is still read.
      }
    }
    return out;
  }
}
