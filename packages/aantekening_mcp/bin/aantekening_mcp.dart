/// `aantekening-mcp`: the notes served to agents over the Model Context
/// Protocol, on standard input and output.
///
/// ```sh
/// claude mcp add aantekening -- aantekening-mcp
/// ```
///
/// It opens the notes folder the app opens, with an index of its own, as
/// another computer sharing the folder would: what the app writes is read
/// at each call, and a page made here is written to the folder, where the
/// app reads it.
library;

import 'dart:async';
import 'dart:io';

import 'package:aantekening_mcp/aantekening_mcp.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:path/path.dart' as p;

const String _version = '0.1.0';

const String _usage = '''
aantekening-mcp: the notes of aantekening, served to agents over the Model
Context Protocol on standard input and output.

  aantekening-mcp [--notes FOLDER] [--chat ID [--touched FILE]]

  --notes FOLDER   the notes folder; by default the one the app opens
  --chat ID        the app's chat the agent is in: what it makes is
                   marked as made in it
  --touched FILE   where to tell the app, a line of JSON each, what the
                   agent read, made and changed in the chat
  --help           this
  --version        the version

With Claude Code: claude mcp add aantekening -- aantekening-mcp''';

Future<void> main(List<String> arguments) async {
  String? notes;
  String? chat;
  String? touched;
  for (var i = 0; i < arguments.length; i++) {
    switch (arguments[i]) {
      case '--help' || '-h':
        stdout.writeln(_usage);
        return;
      case '--version':
        stdout.writeln(_version);
        return;
      case '--notes' when i + 1 < arguments.length:
        notes = arguments[++i];
      case '--chat' when i + 1 < arguments.length:
        chat = arguments[++i];
      case '--touched' when i + 1 < arguments.length:
        touched = arguments[++i];
      default:
        stderr.writeln('Not understood: ${arguments[i]}\n\n$_usage');
        exitCode = 64;
        return;
    }
  }
  notes ??= NotesLocation.notesFolder();

  // Notes are never made here: a folder that holds none is the wrong one.
  final identity = NotesFolder(notes).readIdentity();
  if (identity == null) {
    stderr.writeln(
      'There are no notes in $notes. Open them in the app once, or name '
      'their folder with --notes.',
    );
    exitCode = 66;
    return;
  }

  // Each server has an index of its own; a second one at once — another
  // agent's — makes one for as long as it runs.
  Directory? temporary;
  AantekeningStore store;
  try {
    store = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: NotesLocation.indexFolder(),
      automatic: false,
      expecting: identity,
    );
  } on NotesInUse {
    temporary = Directory.systemTemp.createTempSync('aantekening-mcp-');
    store = await AantekeningStore.open(
      notesFolder: notes,
      indexFolder: temporary.path,
      automatic: false,
      expecting: identity,
    );
  }

  late final McpServer server;
  server = McpServer(
    name: 'aantekening',
    version: _version,
    tools: NoteTools(
      store,
      client: () => server.clientName,
      trace: chat == null
          ? null
          : ChatTrace(chat, log: touched == null ? null : File(touched)),
      turns: WritingTurns(
        p.join(NotesLocation.indexFolder(), '$identity.writing'),
      ),
    ).tools,
    instructions: NoteTools.instructions,
  );

  Future<void> stop() async {
    await store.close();
    if (temporary != null && temporary.existsSync()) {
      temporary.deleteSync(recursive: true);
    }
  }

  // Stopped by a signal, the index is closed as it is at the input's end.
  final signals = <StreamSubscription<ProcessSignal>>[
    ProcessSignal.sigint.watch().listen((_) async {
      await stop();
      exit(0);
    }),
    if (!Platform.isWindows)
      ProcessSignal.sigterm.watch().listen((_) async {
        await stop();
        exit(0);
      }),
  ];

  await server.serve(stdin, stdout);
  for (final signal in signals) {
    await signal.cancel();
  }
  await stop();
}
