/// The tabs in the layer, as pages side by side: the one the cursor is on shows
/// at once, Enter stays there and Esc goes back to the one that showed.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat_news.dart';
import '../layer/film.dart';
import '../layer/key_tips.dart';
import '../layer/layer.dart';
import '../layer/page_look.dart';
import '../look/line_icon.dart';
import '../look/palette.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import 'here_colour.dart';
import 'tab_titles.dart';
import 'tabs.dart';

/// Opens the tabs in the layer.
void showTabs(WidgetRef ref) {
  final layer = ref.read(layerProvider.notifier);
  layer.open(
    ViewPlace(
      'Tabs',
      pressed: layer.openedBy('t'),
      builder: (place) => TabsView(place: place),
      onLeft: ref.read(pageLookProvider.notifier).back,
    ),
  );
}

class TabsView extends ConsumerStatefulWidget {
  const TabsView({required this.place, super.key});

  final ViewPlace place;

  @override
  ConsumerState<TabsView> createState() => _TabsViewState();
}

class _TabsViewState extends ConsumerState<TabsView> with FilmCursor<TabsView> {
  /// The tab that showed as this opened, which the cursor starts on.
  late final String _first = '${ref.read(tabsProvider).current.id}';

  TabsController get _tabs => ref.read(tabsProvider.notifier);
  PageLook get _look => ref.read(pageLookProvider.notifier);
  LayerController get _layer => ref.read(layerProvider.notifier);

  @override
  ViewPlace get place => widget.place;

  @override
  List<String> get order => <String>[
    for (final tab in ref.read(tabsProvider).tabs) '${tab.id}',
  ];

  @override
  String? get start =>
      order.contains(_first) ? _first : '${ref.read(tabsProvider).current.id}';

  @override
  void looked(String id) => _look.atTab(int.parse(id));

  @override
  KeyLayer get keys => KeyLayer.of('Tabs', <KeyAction>[
    ...along('the tabs'),
    KeyAction(ModeKey.enter, 'show', run: _show),
    KeyAction('x', 'close', run: _close),
    KeyAction(
      'u',
      'open again what was closed',
      run: _reopen,
      enabled: _tabs.canReopen,
    ),
    KeyAction('n', 'a new one', run: _open),
    KeyAction(
      'L',
      'move it',
      written: 'H L',
      run: () => _move(1),
      also: const <String>['J'],
      counted: true,
    ),
    KeyAction(
      'H',
      'move it back',
      run: () => _move(-1),
      also: const <String>['K'],
      counted: true,
      listed: false,
    ),
  ]);

  @override
  bool press(String pressed) {
    // A digit goes straight to a tab, as it does with Alt; there are not so
    // many of them that they want counting.
    if (pressed.length == 1 && '123456789'.contains(pressed)) {
      final tabs = ref.read(tabsProvider).tabs;
      final number = int.parse(pressed);
      final index = number == 9 ? tabs.length - 1 : number - 1;
      if (index < tabs.length) {
        _look.atTab(tabs[index].id, now: true);
        _layer.close();
      }
      return true;
    }
    return super.press(pressed);
  }

  void _show() {
    if (at case final id?) _look.atTab(int.parse(id), now: true);
    _layer.close();
  }

  void _close() {
    final index = order.indexOf(at ?? '');
    if (index < 0) return;
    leave();
    _tabs.close(index);
    // The last one closed leaves a new one with nothing in it.
    if (ref.read(tabsProvider).tabs.length == 1) {
      cursor.put('${ref.read(tabsProvider).current.id}');
    }
  }

  void _reopen() {
    _tabs.reopen();
    cursor
      ..put('${ref.read(tabsProvider).current.id}')
      ..show();
  }

  void _open() {
    _tabs.open();
    _layer.close();
  }

  void _move(int by) {
    final from = order.indexOf(at ?? '');
    final to = from + by;
    if (from < 0 || to < 0 || to >= order.length) return;
    _tabs.move(from, to);
    cursor.show();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = ref.watch(tabsProvider);
    final named = TipsShown.of(context);
    takeKeys();
    place.says(
      tips: <String>['1 to 9  straight to one', ...ViewKeys.tipsOf(keys)],
    );
    final on = tabs.tabs.where((tab) => '${tab.id}' == at).firstOrNull;
    return framed(
      colour: switch (on?.pageId) {
        final page? => ref.watch(pageColourProvider(page)),
        null => null,
      },
      Film(
        parts: <FilmPart>[
          (
            title: 'Open tabs',
            aside: '${tabs.tabs.length}',
            cards: <FilmCard>[
              for (final (index, tab) in tabs.tabs.indexed)
                _card(
                  tab,
                  number: named && index < 9 ? '${index + 1}  ' : '',
                  split:
                      tabs.beside != null &&
                      (tabs.beside == index || tabs.active == index),
                ),
            ],
          ),
        ],
      ),
    );
  }

  FilmCard _card(NoteTab tab, {required String number, required bool split}) {
    final id = '${tab.id}';
    final title = ref.watch(tabTitleProvider(tab));
    final section = tab.sectionId;
    final note = tab.pane != null || section == null
        ? ''
        : ref.watch(sectionProvider(section)).value?.title ?? '';
    void enter() {
      cursor.put(id);
      _show();
    }

    final news = ref.watch(
      chatNewsProvider.select((news) => news[tab.chatId]?.said),
    );
    final about = <String>[?news, if (note.isNotEmpty) note];
    final said =
        '$number${<String>[...about, if (split) 'in view'].join('  ·  ')}';
    if (tab.pane case final pane?) {
      return FilmCard(
        id: id,
        title: title,
        note: said,
        starts: id == start,
        onEnter: enter,
        picture: FilmSign(LineIconView(paneIcon(pane), colour: Palette.quiet)),
      );
    }
    return FilmCard.page(
      id: id,
      pageId: tab.pageId,
      title: title,
      note: said,
      starts: id == start,
      onEnter: enter,
    );
  }
}
