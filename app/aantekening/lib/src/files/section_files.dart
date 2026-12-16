/// The files of sections, beside their pages (ADR 60): brought in, opened
/// with this computer's own programs, replaced and taken back, saved
/// elsewhere, and the chat that made one opened from it.
library;

import 'dart:async';
import 'dart:io';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../chat/chat.dart';
import '../command_menu.dart';
import '../look/controls.dart';
import '../look/glass.dart';
import '../look/icons.dart';
import '../look/motion.dart';
import '../look/tones.dart';
import '../providers.dart';
import '../reported.dart';
import '../shell/library_actions.dart';
import '../shell/library_menu.dart';
import 'attached_files.dart';

/// The text read from [bytes], a file of [mimeType], for search and for
/// agents: a page of HTML's words, Markdown and the like as they are, a
/// PDF's own text; empty for what has none.
Future<String> fileText(Uint8List bytes, String mimeType) async {
  final text = readableText(bytes, mimeType);
  if (text != null) return text;
  if (mimeType != 'application/pdf') return '';
  try {
    await pdfrxFlutterInitialize();
    final document = await PdfDocument.openData(bytes);
    try {
      final out = StringBuffer();
      for (final page in document.pages) {
        final words = (await page.loadText())?.fullText.trim() ?? '';
        if (words.isEmpty) continue;
        if (out.isNotEmpty) out.write('\n\n');
        out.write(words);
        if (out.length > readableTextLimit) break;
      }
      final all = out.toString();
      return all.length > readableTextLimit
          ? all.substring(0, readableTextLimit)
          : all;
    } finally {
      await document.dispose();
    }
  } on Object catch (error) {
    debugPrint('The text of a PDF could not be read: $error');
    return '';
  }
}

/// The bytes of [path], as a file of the notes holds them: and their kind,
/// and the text read from them.
Future<({Uint8List bytes, String mimeType, String text})> _read(
  String path,
) async {
  final bytes = await File(path).readAsBytes();
  final mimeType = mimeTypeOf(bytes, name: p.basename(path));
  return (
    bytes: bytes,
    mimeType: mimeType,
    text: await fileText(bytes, mimeType),
  );
}

/// Adds the files at [paths] to section [sectionId], each copied into the
/// notes, in the order given; returns them.
Future<List<FileRef>> addFiles(
  WidgetRef ref,
  String sectionId,
  List<String> paths,
) async {
  final store = await ref.read(storeProvider.future);
  final added = <FileRef>[];
  for (final path in paths) {
    if (!FileSystemEntity.isFileSync(path)) continue;
    final read = await _read(path);
    final name = p.basename(path);
    final asset = await store.assets.importBytes(
      read.bytes,
      mimeType: read.mimeType,
      originalName: name,
    );
    added.add(
      await store.files.addFile(
        sectionId: sectionId,
        title: name,
        asset: asset,
        text: read.text,
      ),
    );
  }
  ref.read(libraryRevisionProvider.notifier).bump();
  return added;
}

/// Asks which files to add to section [sectionId], and adds them.
Future<void> chooseFilesFor(
  BuildContext context,
  WidgetRef ref,
  String sectionId,
) => runReported(context, 'The files could not be added', () async {
  final chosen = await openFiles(confirmButtonText: 'Add');
  if (chosen.isEmpty) return;
  final added = await addFiles(ref, sectionId, <String>[
    for (final file in chosen) file.path,
  ]);
  if (!context.mounted) return;
  context.say(
    added.length == 1
        ? '“${added.single.title}” is among the section’s files.'
        : '${added.length} files are among the section’s files.',
  );
});

/// Opens [file] with whatever this computer opens its kind with — a page
/// of HTML in the browser — saying so if it cannot be.
Future<void> openSectionFile(
  BuildContext context,
  WidgetRef ref,
  FileRef file,
) async {
  final store = await ref.read(storeProvider.future);
  final opened = await openAssetCopy(store, file.contents.asset, file.title);
  if (!context.mounted) return;
  switch (opened) {
    case OpenedFile.opened:
      break;
    case OpenedFile.runsCode:
      context.say(
        '“${file.title}” would run as a program, so it is not opened; '
        'save a copy to look at it.',
      );
    case OpenedFile.failed:
      context.say('“${file.title}” could not be opened.');
  }
}

/// Asks where to save a copy of [file], and saves one there.
Future<void> saveFileCopy(BuildContext context, WidgetRef ref, FileRef file) =>
    runReported(context, 'The copy could not be saved', () async {
      final store = await ref.read(storeProvider.future);
      final location = await getSaveLocation(
        suggestedName: safeFileName(file.title),
      );
      if (location == null) return;
      await store.assets.fileFor(file.contents.asset).copy(location.path);
    });

/// Asks for a file to replace what [file] holds; what it held is kept
/// among its earlier contents, to be taken back.
Future<void> replaceFileChosen(
  BuildContext context,
  WidgetRef ref,
  FileRef file,
) => runReported(context, 'The file could not be replaced', () async {
  final chosen = await openFile(confirmButtonText: 'Replace');
  if (chosen == null) return;
  final store = await ref.read(storeProvider.future);
  final read = await _read(chosen.path);
  final asset = await store.assets.importBytes(
    read.bytes,
    mimeType: read.mimeType,
    originalName: p.basename(chosen.path),
  );
  await store.files.replaceContents(file.id, asset: asset, text: read.text);
  ref.read(libraryRevisionProvider.notifier).bump();
});

/// Makes [file] hold [earlier] again, as the person's choice.
Future<void> takeBackContents(
  BuildContext context,
  WidgetRef ref,
  FileRef file,
  FileContents earlier,
) => runReported(
  context,
  'What the file held could not be taken back',
  () async {
    final store = await ref.read(storeProvider.future);
    final bytes = await store.assets.readBytes(earlier.asset.id);
    final text = bytes == null
        ? ''
        : await fileText(bytes, earlier.asset.mimeType);
    await store.files.chooseEarlier(file.id, earlier.asset.sha256, text: text);
    ref.read(libraryRevisionProvider.notifier).bump();
  },
);

/// What kind of file [file] is, in a word or two, as a list shows it:
/// its extension, or else its kind; with a mark if an agent made it.
String fileKind(FileRef file) {
  final extension = p.extension(file.title).replaceFirst('.', '');
  final kind = extension.isNotEmpty && extension.length <= 5
      ? extension.toUpperCase()
      : switch (file.mimeType.split('/')) {
          [_, final sub] => sub.toUpperCase(),
          _ => 'FILE',
        };
  return file.contents.by == null ? kind : '$kind · ${file.contents.by}';
}

/// Who put [contents] there, and when, in a few words.
String madeBy(FileContents contents) {
  final at = DateTime.fromMillisecondsSinceEpoch(contents.at);
  String two(int n) => n.toString().padLeft(2, '0');
  final when =
      '${at.day}.${at.month}.${at.year} ${two(at.hour)}:${two(at.minute)}';
  return switch ((contents.by, contents.chosen)) {
    (null, _) => 'Yours, $when',
    (final by?, true) => 'By $by, chosen by you, $when',
    (final by?, false) => 'By $by, $when',
  };
}

/// What can be done to [file]: opening it, saving a copy, replacing it and
/// taking back what it held, the chat that made it, and what can be done
/// to any page — moving it by cutting and pasting, renaming, deleting.
Future<void> showFileMenu(BuildContext context, WidgetRef ref, FileRef file) {
  final actions = ref.read(libraryActionsProvider);
  final chat = file.contents.chat;
  return showCommandMenu(context, <List<MenuCommand>>[
    <MenuCommand>[
      MenuCommand(
        'Open',
        () => unawaited(openSectionFile(context, ref, file)),
        icon: AppIcon.newTab,
      ),
      MenuCommand(
        'Save a copy…',
        () => unawaited(saveFileCopy(context, ref, file)),
        icon: AppIcon.export,
      ),
    ],
    <MenuCommand>[
      MenuCommand(
        'Replace…',
        () => unawaited(replaceFileChosen(context, ref, file)),
        icon: AppIcon.paste,
      ),
      MenuCommand(
        'What it held before…',
        file.earlier.isEmpty
            ? null
            : () => unawaited(showEarlierContents(context, ref, file)),
        icon: AppIcon.reset,
      ),
      if (chat != null)
        MenuCommand('The chat that made it', () {
          unawaited(ref.read(chatProvider.notifier).openChat(chat));
          ref.read(chatOpenProvider.notifier).open();
        }, icon: AppIcon.link),
    ],
    <MenuCommand>[
      MenuCommand('Cut', () => actions.cut(file), icon: AppIcon.cut),
      MenuCommand('Copy', () => actions.copy(file), icon: AppIcon.copy),
    ],
    <MenuCommand>[
      MenuCommand(
        'Rename…',
        () => unawaited(
          renameNamed(context, ref, file, asking: 'Rename the file'),
        ),
        icon: AppIcon.rename,
      ),
      MenuCommand(
        'Delete',
        () => unawaited(deleteToBin(context, ref, file)),
        icon: AppIcon.bin,
      ),
    ],
  ]);
}

/// Shows what [file] held before, each to be taken back.
Future<void> showEarlierContents(
  BuildContext context,
  WidgetRef ref,
  FileRef file,
) => showAppDialog<void>(
  context: context,
  builder: (context) => GlassDialog(
    title: Text('What “${file.title}” held before'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          RowTile(
            title: const Text('Now'),
            subtitle: Text(
              madeBy(file.contents),
              style: TextStyle(fontSize: 11, color: context.tones.muted),
            ),
            selected: true,
          ),
          for (final earlier in file.earlier)
            RowTile(
              title: Text(earlier.isPersons ? 'Yours' : 'An agent’s'),
              subtitle: Text(
                madeBy(earlier),
                style: TextStyle(fontSize: 11, color: context.tones.muted),
              ),
              trailing: SmallButton(
                'Take back',
                tooltip:
                    'Make the file hold this again; what it holds now '
                    'is kept here',
                onPressed: () {
                  Navigator.of(context).pop();
                  unawaited(takeBackContents(context, ref, file, earlier));
                },
              ),
            ),
        ],
      ),
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  ),
);
