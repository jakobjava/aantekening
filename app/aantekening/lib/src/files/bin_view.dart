/// The bin in the layer: what was deleted, side by side, to be put back or
/// deleted for good.
library;

import 'dart:async';

import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../layer/film.dart';
import '../layer/layer.dart';
import '../layer/layer_pane.dart';
import '../look/dates.dart';
import '../look/motion.dart';
import '../look/panel_dialog.dart';
import '../look/thing_icons.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import '../reported.dart';

/// Everything in the bin, what was deleted last first.
final binProvider = FutureProvider<List<BinEntry>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final store = await ref.watch(storeProvider.future);
  return store.bin.list();
});

/// Opens the bin in the layer.
void showBin(WidgetRef ref) {
  final layer = ref.read(layerProvider.notifier);
  layer.open(
    ViewPlace(
      'Bin',
      pressed: layer.openedBy('b'),
      builder: (place) => BinView(place: place),
    ),
  );
}

/// When [time] was, as a person says it: today at a time, yesterday, a
/// few days ago, or the date.
String timeSaid(int time, {DateTime? now}) {
  final at = DateTime.fromMillisecondsSinceEpoch(time);
  final today = now ?? DateTime.now();
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(at.year, at.month, at.day)).inDays;
  return switch (days) {
    0 => 'today at ${timeOf(at)}',
    1 => 'yesterday',
    < 7 => '$days days ago',
    _ => dateOf(at),
  };
}

/// Asks before deleting for good: the one thing done here that cannot be
/// undone.
Future<bool> confirmPurge(BuildContext context, String what) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (context) => PanelDialog(
        title: 'Delete $what for good?',
        content: const Text(
          'It cannot be restored afterwards, here or on any computer that '
          'shares these notes.',
        ),
        actions: <Widget>[
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete for good'),
          ),
        ],
      ),
    ) ??
    false;

/// Empties the bin, once asked, and collects the pictures and files no
/// page shows any more; says how many pages went.
Future<void> emptyBin(BuildContext context, WidgetRef ref) =>
    runReported(context, 'The bin could not be emptied', () async {
      if (!await confirmPurge(context, 'everything in the bin')) return;
      final store = await ref.read(storeProvider.future);
      final pages = await store.bin.empty();
      await store.assets.collectGarbage();
      ref.read(libraryRevisionProvider.notifier).bump();
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showMessage(
        pages == 1
            ? 'One page deleted for good.'
            : '$pages pages deleted for good.',
      );
    });

class BinView extends ConsumerStatefulWidget {
  const BinView({required this.place, super.key});

  final ViewPlace place;

  @override
  ConsumerState<BinView> createState() => _BinViewState();
}

class _BinViewState extends ConsumerState<BinView> with FilmCursor<BinView> {
  List<BinEntry> get _entries =>
      ref.read(binProvider).value ?? const <BinEntry>[];

  BinEntry? get _entry =>
      _entries.where((entry) => _idOf(entry) == at).firstOrNull;

  static String _idOf(BinEntry entry) => '${entry.kind.name} ${entry.id}';

  @override
  ViewPlace get place => widget.place;

  @override
  List<String> get order => <String>[
    for (final entry in _entries) _idOf(entry),
  ];

  // What is in the bin is not open, nor can it be.
  @override
  void looked(String id) {}

  @override
  KeyLayer get keys {
    final some = _entry != null;
    return KeyLayer.of('Bin', <KeyAction>[
      ...along('them'),
      KeyAction(
        'u',
        'put back',
        run: _restore,
        also: const <String>[ModeKey.enter],
        enabled: some,
      ),
      KeyAction(
        'x',
        'delete for good',
        run: _purge,
        also: const <String>[ModeKey.delete],
        enabled: some,
      ),
      KeyAction(
        'e',
        'empty the bin',
        run: () => unawaited(emptyBin(context, ref)),
        enabled: some,
      ),
    ]);
  }

  void _restore() {
    final entry = _entry;
    if (entry == null) return;
    leave();
    unawaited(
      runReported(context, 'It could not be put back', () async {
        final store = await ref.read(storeProvider.future);
        await store.bin.restore(entry);
        ref.read(libraryRevisionProvider.notifier).bump();
      }),
    );
  }

  void _purge() {
    final entry = _entry;
    if (entry == null) return;
    unawaited(
      runReported(context, 'It could not be deleted for good', () async {
        if (!await confirmPurge(context, '“${_titleOf(entry)}”')) return;
        if (!mounted) return;
        leave();
        final store = await ref.read(storeProvider.future);
        await store.bin.purge(entry);
        await store.assets.collectGarbage();
        ref.read(libraryRevisionProvider.notifier).bump();
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bin = ref.watch(binProvider);
    final entries = bin.value;
    if (entries != null || bin.hasError) takeKeys();
    place.says(tips: ViewKeys.tipsOf(keys));
    if (entries == null || entries.isEmpty) {
      return LayerPane(
        title: 'Bin',
        child: NothingHere(entries == null ? '' : 'The bin is empty'),
      );
    }
    final pages = entries.every((entry) => entry.kind == BinKind.page);
    return framed(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          LayerButtons(<(String, VoidCallback)>[
            ('Put back', _restore),
            ('Delete for good', _purge),
            ('Empty the bin', () => unawaited(emptyBin(context, ref))),
          ]),
          Film(
            parts: <FilmPart>[
              (
                title: pages ? 'Deleted pages' : 'Deleted',
                aside: '${entries.length}',
                cards: <FilmCard>[for (final entry in entries) _card(entry)],
              ),
            ],
          ),
        ],
      ),
    );
  }

  FilmCard _card(BinEntry entry) {
    final id = _idOf(entry);
    // How many pages went with it, for what is more than one page.
    final many =
        entry.pages > (entry.kind == BinKind.page ? 1 : 0) &&
        entry.kind != BinKind.file &&
        entry.kind != BinKind.chat;
    // Where it was, and when it was deleted.
    final note = <String>[
      ?entry.place.lastOrNull,
      if (many) entry.pages == 1 ? '1 page' : '${entry.pages} pages',
      timeSaid(entry.deletedAt),
    ].join('  ');
    // A press goes to it; what is done to it is another.
    void enter() => cursor.put(id);
    if (entry.kind == BinKind.page) {
      return FilmCard.page(
        id: id,
        pageId: entry.id,
        title: _titleOf(entry),
        note: note,
        onEnter: enter,
      );
    }
    return FilmCard(
      id: id,
      title: _titleOf(entry),
      note: note,
      onEnter: enter,
      picture: FilmSign(
        ThingIcon(switch (entry.kind) {
          BinKind.notebook => Thing.notebook,
          BinKind.section => Thing.section,
          BinKind.page => Thing.page,
          BinKind.file => Thing.ofFile(entry.title),
          BinKind.chat => Thing.chat,
        }),
      ),
    );
  }

  static String _titleOf(BinEntry entry) =>
      entry.title.isEmpty ? 'Untitled' : entry.title;
}
