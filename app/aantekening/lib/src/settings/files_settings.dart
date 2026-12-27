/// Files: where the notes are kept, their backups, the bin, and bringing
/// notes in from other programs and out again.
library;

import 'dart:async';
import 'dart:io';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../chat/handover.dart';
import '../files/backup_settings.dart';
import '../files/bin_view.dart';
import '../files/export_flow.dart';
import '../files/import_flow.dart';
import '../files/notes_keeper.dart';
import '../files/notes_location.dart';
import '../files/pdf_export.dart';
import '../look/controls.dart';
import '../look/motion.dart';
import '../look/palette.dart';
import '../look/panel_dialog.dart';
import '../look/tones.dart';
import '../preferences.dart';
import '../providers.dart';
import '../shell/tabs.dart';
import 'setting_rows.dart';

/// The files page of the settings.
class FilesSettings extends ConsumerWidget {
  const FilesSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => const Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      _NotesFolderSection(),
      _BackupsSection(),
      _BinSection(),
      _ChatsSection(),
      _ImportSection(),
      _ExportSection(),
    ],
  );
}

/// The chats with agents (ADR 60): which terminal a chat is opened in, to
/// go on in the agent's own app.
class _ChatsSection extends ConsumerStatefulWidget {
  const _ChatsSection();

  @override
  ConsumerState<_ChatsSection> createState() => _ChatsSectionState();
}

class _ChatsSectionState extends ConsumerState<_ChatsSection> {
  late final TextEditingController _terminal = TextEditingController(
    text: switch (ref.read(preferencesProvider).value?[terminalKey]) {
      final String named => named,
      _ => '',
    },
  );

  final FocusNode _typing = FocusNode(debugLabel: 'terminal');

  @override
  void dispose() {
    _typing.dispose();
    _terminal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final found = findTerminal(null);
    return SettingsSection(
      title: 'Chats',
      description:
          'Chats with agents are kept with the notes, and go where they go. '
          '“Open in Claude Code” or “opencode” goes on with one in the agent '
          'itself, in a terminal: this one, or the one found if none is '
          'named. Name it as it is run, with what comes before the command '
          'it runs — “alacritty -e”.',
      children: <Widget>[
        SettingField(
          id: 'Terminal',
          focus: _typing,
          child: SettingLine(
            label: 'Terminal',
            child: TextField(
              controller: _terminal,
              focusNode: _typing,
              decoration: InputDecoration(
                hintText: found == null
                    ? 'None found: name one'
                    : p.basename(found.program),
              ),
              onChanged: (named) => unawaited(
                ref
                    .read(preferencesProvider)
                    .value
                    ?.set(
                      terminalKey,
                      named.trim().isEmpty ? null : named.trim(),
                    ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Whether folders can be chosen here: not on phones, whose apps keep
/// their files to themselves.
bool get _canChooseFolders =>
    !Platform.isAndroid &&
    !Platform.isIOS &&
    (Platform.environment['AANTEKENING_HOME'] ?? '').isEmpty;

/// Something done that takes a moment, with what went wrong said beneath.
Future<void> _attempt(
  BuildContext context,
  Future<void> Function() work,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await work();
  } on Object catch (error) {
    messenger?.showMessage('$error');
  }
}

/// A folder, its path there to be selected, and how it is with it: [bad] if
/// something is wrong.
class _Folder extends StatelessWidget {
  const _Folder(this.path, {required this.said, required this.bad});

  final String? path;
  final String said;
  final bool bad;

  @override
  Widget build(BuildContext context) => SettingBlock(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (path case final path?) SelectableText(path),
        Text(
          said,
          style: Lettering.label(
            color: bad ? Palette.redWords : context.tones.muted,
          ),
        ),
      ],
    ),
  );
}

/// Copying where the folder [path] is, and opening it in the file manager.
List<Widget> _folderButtons(String path) => <Widget>[
  SettingButton(
    'Copy',
    id: 'Copy $path',
    tooltip: 'Copy where the folder is',
    onPressed: () => unawaited(Clipboard.setData(ClipboardData(text: path))),
  ),
  SettingButton(
    'Show',
    id: 'Show $path',
    tooltip: 'Open the folder in the file manager',
    onPressed: () => unawaited(launchUrl(Uri.directory(path))),
  ),
];

class _NotesFolderSection extends ConsumerStatefulWidget {
  const _NotesFolderSection();

  @override
  ConsumerState<_NotesFolderSection> createState() =>
      _NotesFolderSectionState();
}

class _NotesFolderSectionState extends ConsumerState<_NotesFolderSection> {
  bool _moving = false;

  Future<void> _choose() async {
    final chosen = await getDirectoryPath(
      confirmButtonText: 'Keep notes here',
      canCreateDirectories: true,
    );
    if (chosen == null || !mounted) return;
    final current = ref.read(notesFolderProvider).value;
    if (chosen == current) return;
    final location = ref.read(notesLocationProvider);
    final holdsNotes = contentsOf(chosen) == FolderContents.notes;
    final target = holdsNotes ? chosen : notesFolderIn(chosen);
    final agreed = await showAppDialog<bool>(
      context: context,
      builder: (context) => PanelDialog(
        title: holdsNotes
            ? 'Open the notes in this folder?'
            : 'Move your notes?',
        width: 480,
        content: Text(
          holdsNotes
              ? 'The folder holds notes already, as another computer '
                    'keeping its notes there would have put them. They '
                    'are opened, and kept in step with that computer; the '
                    'notes you have open now stay where they are.'
              : 'Your notes are copied to\n$target\nand each file checked '
                    'as it arrives. The folder they are in now is left as '
                    'it is; delete it once you are sure.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(holdsNotes ? 'Open them' : 'Move them'),
          ),
        ],
      ),
    );
    if (agreed != true || !mounted) return;
    setState(() => _moving = true);
    await _attempt(context, () async {
      await keepEverything(ref);
      if (holdsNotes) {
        await location.openAt(target);
      } else {
        await location.moveTo(target);
      }
    });
    if (mounted) setState(() => _moving = false);
  }

  @override
  Widget build(BuildContext context) {
    final folder = ref.watch(notesFolderProvider).value;
    final status = ref.watch(folderStatusProvider).value;
    final problem = status?.problem;
    final state =
        problem ??
        (status == null || status.pending == 0
            ? 'Everything is saved in it.'
            : 'Saving ${status.pending} changes …');
    return SettingsSection(
      title: 'Where your notes are',
      description:
          'Each notebook, section and page is a file of its own in this '
          'folder, with its pictures and files beside it. Put it in a folder '
          'OneDrive, Dropbox or Nextcloud keeps in step, and open that folder '
          'on each of your computers: what you change on one arrives on the '
          'others. The index that makes searching instant stays on this '
          'computer.',
      children: <Widget>[
        _Folder(folder, said: state, bad: problem != null),
        SettingButtons(<Widget>[
          if (folder != null) ..._folderButtons(folder),
          if (_canChooseFolders)
            SettingButton(
              'Keep notes in another folder …',
              onPressed: _moving ? null : _choose,
            ),
          if (_moving) const Working('moving the notes'),
        ]),
      ],
    );
  }
}

class _BackupsSection extends ConsumerWidget {
  const _BackupsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(backupsProvider);
    final backups = ref.read(backupsProvider.notifier);
    final folder =
        settings.folder ?? ref.watch(defaultBackupFolderProvider).value;
    final last = settings.last;

    Future<void> chooseFolder() async {
      final chosen = await getDirectoryPath(
        confirmButtonText: 'Back up here',
        canCreateDirectories: true,
      );
      if (chosen != null) backups.setFolder(chosen);
    }

    Future<void> backUp() async {
      final path = await backups.backUpNow();
      if (path == null || !context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showMessage('Backed up to $path');
    }

    return SettingsSection(
      title: 'Backups',
      description:
          'A backup is every note, picture and file in one zip, kept apart '
          'from the notes — on another drive, ideally. The oldest go once '
          'there are more than you keep.',
      children: <Widget>[
        ChoiceRow<BackupInterval>(
          label: 'Back up',
          choices: BackupInterval.values,
          selected: settings.interval,
          labelOf: (interval) => interval.label,
          onSelected: backups.setInterval,
        ),
        ChoiceRow<int>(
          label: 'Keep',
          choices: BackupSettings.keeps,
          selected: settings.keep,
          labelOf: (keep) => '$keep',
          onSelected: backups.setKeep,
        ),
        _Folder(
          folder,
          said:
              settings.problem ??
              (last == null
                  ? 'No backup made yet.'
                  : 'Last backed up '
                        '${timeSaid(last.millisecondsSinceEpoch)}.'),
          bad: settings.problem != null,
        ),
        SettingButtons(<Widget>[
          SettingButton(
            'Back up now',
            onPressed: settings.running ? null : () => unawaited(backUp()),
          ),
          if (folder != null) ..._folderButtons(folder),
          if (_canChooseFolders)
            SettingButton(
              'Back up to another folder …',
              onPressed: () => unawaited(chooseFolder()),
            ),
          if (settings.folder != null)
            SettingButton(
              'Use the app’s own',
              tooltip: 'Back up beside the app again',
              onPressed: () => backups.setFolder(null),
            ),
          if (_canChooseFolders)
            SettingButton(
              'Restore a backup …',
              onPressed: () => unawaited(_restore(context, ref)),
            ),
          if (settings.running) const Working('backing up'),
        ]),
      ],
    );
  }

  /// Restores a backup into a folder of its own, and opens it there: the
  /// notes open now are left as they are.
  static Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final backup = await openFile(
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(label: 'Backups', extensions: <String>['zip']),
      ],
    );
    if (backup == null || !context.mounted) return;
    final into = await getDirectoryPath(
      confirmButtonText: 'Restore here',
      canCreateDirectories: true,
    );
    if (into == null || !context.mounted) return;
    await _attempt(context, () async {
      final target = notesFolderIn(into);
      await Backups.restore(backup.path, target);
      await keepEverything(ref);
      await ref.read(notesLocationProvider).openAt(target);
    });
  }
}

class _BinSection extends ConsumerWidget {
  const _BinSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(binProvider).value ?? const <BinEntry>[];
    final pages = entries.fold<int>(0, (sum, entry) => sum + entry.pages);
    return SettingsSection(
      title: 'Bin',
      description:
          'What you delete goes to the bin, with everything in it, until you '
          'put it back or delete it for good.',
      children: <Widget>[
        SettingBlock(
          child: Text(
            entries.isEmpty
                ? 'The bin is empty.'
                : '${entries.length} deleted, $pages '
                      '${pages == 1 ? 'page' : 'pages'} in all.',
            style: Lettering.aside,
          ),
        ),
        SettingButtons(<Widget>[
          SettingButton('Open the bin', onPressed: () => showBin(ref)),
          SettingButton(
            'Empty the bin',
            onPressed: entries.isEmpty
                ? null
                : () => unawaited(emptyBin(context, ref)),
          ),
        ]),
      ],
    );
  }
}

class _ImportSection extends ConsumerWidget {
  const _ImportSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) => SettingsSection(
    title: 'Import',
    description:
        'Bring notes over from other programs, as they were: a notebook '
        'becomes a notebook here; documents become pages of the section '
        'open.',
    children: <Widget>[
      for (final importer in importers)
        ActionRow(
          label: importer.name,
          about: importer.description,
          action: 'Import …',
          onPressed: () => unawaited(importNotes(context, importer)),
        ),
    ],
  );
}

class _ExportSection extends ConsumerWidget {
  const _ExportSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(tabsProvider.select((tabs) => tabs.notes));
    final notebook = tab.notebookId == null
        ? null
        : ref
              .watch(notebooksProvider)
              .value
              ?.where((each) => each.id == tab.notebookId)
              .firstOrNull;
    final section = tab.sectionId == null
        ? null
        : ref.watch(sectionProvider(tab.sectionId!)).value;
    final page = tab.pageId == null
        ? null
        : ref.watch(pageProvider(tab.pageId!)).value;
    return SettingsSection(
      title: 'Export',
      description:
          'Save a notebook, section or page with everything in it as a '
          '.$exportExtension file: to keep, or to import on another computer '
          'exactly as it is — or as a PDF, to read, print or hand in, each '
          'page on paper as it looks. A notebook, section or page’s own menu '
          'has Export … and Save as PDF … too.',
      children: <Widget>[
        for (final (label, node) in <(String, TreeNode?)>[
          ('This notebook', notebook),
          ('This section', section),
          ('This page', page),
        ])
          SettingLine(
            label: label,
            atEnd: true,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                SettingButton(
                  'Export …',
                  id: 'Export $label',
                  onPressed: node == null
                      ? null
                      : () => unawaited(exportNotes(context, ref, node)),
                ),
                SettingButton(
                  'Save as PDF …',
                  id: 'Save $label',
                  onPressed: node == null
                      ? null
                      : () => unawaited(exportPdf(context, node)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
