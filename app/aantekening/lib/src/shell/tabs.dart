/// The tabs on the bar, each with a page of its own, and the notebook and
/// section it is in — or with something that stands beside the pages: the chat
/// (ADR 62), the graph or the settings (ADR 74).
library;

import 'dart:convert';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_store/aantekening_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../preferences.dart';

/// The chat that had the keys last, by its id, shown when a chat is asked for
/// and none is in a tab.
const String lastChatKey = 'chat.current';

/// What stands beside a page, in a tab of its own: there is one at most of the
/// graph and the settings, and a tab for each chat (ADR 77).
enum SidePane {
  chat('Chat'),
  graph('Graph'),
  settings('Settings');

  const SidePane(this.label);

  final String label;
}

/// One tab: the notebook, section and page it has chosen, and its search; or
/// what stands beside those, its [pane].
@immutable
class NoteTab {
  const NoteTab({
    required this.id,
    this.notebookId,
    this.sectionId,
    this.pageId,
    this.search = '',
    this.pane,
    this.apart = false,
    this.chatId,
  });

  /// What it shows in place of a page, choosing nothing of the notes; null for
  /// a page's.
  final SidePane? pane;

  /// Whether its [pane] was given the tab to itself, to be gone to as a page's
  /// is, rather than being brought beside the page when it is asked for.
  final bool apart;

  /// Which chat it shows, if its [pane] is one.
  final String? chatId;

  /// Tells tabs apart for as long as they are open; not kept between
  /// sessions.
  final int id;

  final String? notebookId;
  final String? sectionId;

  /// The page the tab shows, or null for none.
  final String? pageId;

  /// What the tab is searching for.
  final String search;

  /// Whether the tab has chosen anything: a notebook, a section, a page.
  bool get hasChoice =>
      notebookId != null || sectionId != null || pageId != null;

  /// The one of this tab's notebook, section and page that [choice] names.
  String? chosen(TabChoice choice) => switch (choice) {
    TabChoice.notebook => notebookId,
    TabChoice.section => sectionId,
    TabChoice.page => pageId,
  };

  /// This tab with [id] chosen as its [choice].
  NoteTab choosing(TabChoice choice, String? id) => _copy(
    notebookId: choice == TabChoice.notebook ? id : notebookId,
    sectionId: choice == TabChoice.section ? id : sectionId,
    pageId: choice == TabChoice.page ? id : pageId,
  );

  /// This tab with [notebookId], [sectionId] and [pageId] chosen, all at
  /// once.
  NoteTab choosingAll({
    String? notebookId,
    String? sectionId,
    String? pageId,
  }) =>
      notebookId == this.notebookId &&
          sectionId == this.sectionId &&
          pageId == this.pageId
      ? this
      : _copy(notebookId: notebookId, sectionId: sectionId, pageId: pageId);

  NoteTab searching(String search) => _copy(search: search);

  /// This tab as another, [id], opened again once this one was closed.
  NoteTab reopenedAs(int id) => NoteTab(
    id: id,
    notebookId: notebookId,
    sectionId: sectionId,
    pageId: pageId,
    search: search,
    pane: pane,
    apart: apart,
    chatId: chatId,
  );

  /// This tab, its [pane] with the tab to itself or not.
  NoteTab setApart(bool apart) =>
      NoteTab(id: id, pane: pane, apart: apart, chatId: chatId);

  /// This tab with the chat [chatId].
  NoteTab withChat(String chatId) =>
      NoteTab(id: id, pane: pane, apart: apart, chatId: chatId);

  /// This tab with nothing chosen of [ids] or of what lies in them.
  NoteTab forgetting(Set<String> ids) {
    final notebook = ids.contains(notebookId);
    final section = notebook || ids.contains(sectionId);
    final page = section || ids.contains(pageId);
    return !page
        ? this
        : _copy(
            notebookId: notebook ? null : notebookId,
            sectionId: section ? null : sectionId,
            pageId: null,
          );
  }

  /// This tab with what is given changed, null included.
  NoteTab _copy({
    Object? notebookId = _same,
    Object? sectionId = _same,
    Object? pageId = _same,
    String? search,
  }) => NoteTab(
    id: id,
    notebookId: _or(notebookId, this.notebookId),
    sectionId: _or(sectionId, this.sectionId),
    pageId: _or(pageId, this.pageId),
    search: search ?? this.search,
    pane: pane,
    apart: apart,
    chatId: chatId,
  );

  static const Object _same = Object();

  static T? _or<T>(Object? given, T? kept) =>
      identical(given, _same) ? kept : given as T?;

  /// What is kept between sessions: all but the search.
  Map<String, Object?> toJson() => <String, Object?>{
    if (pane case final pane?) 'pane': pane.name,
    if (apart) 'apart': true,
    if (chatId case final chatId?) 'chat': chatId,
    if (notebookId != null) 'notebook': notebookId,
    if (sectionId != null) 'section': sectionId,
    if (pageId != null) 'page': pageId,
  };

  static NoteTab fromJson(int id, Map<String, Object?> json) => NoteTab(
    id: id,
    notebookId: readStringOrNull(json, 'notebook'),
    sectionId: readStringOrNull(json, 'section'),
    pageId: readStringOrNull(json, 'page'),
    pane: json['chat'] == true
        // As it was saved while the chat was the only one.
        ? SidePane.chat
        : SidePane.values.asNameMap()[json['pane']],
    apart: json['apart'] == true,
    chatId: switch (json['chat']) {
      final String chatId => chatId,
      _ => null,
    },
  );
}

/// The notebook, section and page a tab has chosen.
enum TabChoice { notebook, section, page }

@immutable
class TabsState {
  const TabsState(this.tabs, this.active, {this.beside, this.stacked = false});

  /// Left to right; never empty.
  final List<NoteTab> tabs;

  /// The index of the tab showing, which has the keys.
  final int active;

  /// The index of the tab shown beside it, the window split between the
  /// two, or null while it is not split.
  final int? beside;

  /// Whether the split puts one above the other, rather than side by side.
  final bool stacked;

  NoteTab get current => tabs[active];

  /// The index of the tab the notes are worked in: the one showing, or the
  /// page beside it if that is none — null with no page in view.
  int? get notesIndex {
    if (current.pane == null) return active;
    return switch (beside) {
      final index? when tabs[index].pane == null => index,
      _ => null,
    };
  }

  /// The tab the notes are worked in, which the picker, the search and the
  /// agent go by. With no page in view it is the one showing, which has chosen
  /// nothing.
  NoteTab get notes => tabs[notesIndex ?? active];

  /// The index of the tab in view with [pane], the one with the keys first; null
  /// with none.
  int? inView(SidePane pane) => current.pane == pane
      ? active
      : besideTab?.pane == pane
      ? beside
      : null;

  /// Whether [pane] is in view, showing or beside the tab showing.
  bool shows(SidePane pane) => inView(pane) != null;

  /// The chat in view, the one with the keys first, by its id.
  String? get chatInView => switch (inView(SidePane.chat)) {
    final index? => tabs[index].chatId,
    null => null,
  };

  /// Whether the chat [chatId] is in view.
  bool showsChat(String chatId) =>
      current.chatId == chatId || besideTab?.chatId == chatId;

  /// The tab shown beside the one showing, if the window is split.
  NoteTab? get besideTab => switch (beside) {
    final index? => tabs[index],
    null => null,
  };
}

/// The open tabs, and which one is showing, remembered between sessions.
class TabsController extends Notifier<TabsState> {
  static const String _tabsKey = 'tabs';
  static const String _activeKey = 'tabs.active';
  static const String _besideKey = 'tabs.beside';
  static const String _stackedKey = 'tabs.stacked';

  int _nextId = 0;

  /// How many pages back each tab remembers, and how many closed tabs are
  /// kept to be reopened.
  static const int _remembered = 50;

  /// The pages each tab has left, by tab, the most recent last; and those
  /// gone back from, to go forward to again.
  final Map<int, List<String>> _back = <int, List<String>>{};
  final Map<int, List<String>> _forward = <int, List<String>>{};

  /// The page being gone back or forward to, whose opening is not itself
  /// remembered as a step.
  String? _travellingTo;

  /// The tabs closed, the most recent last.
  final List<NoteTab> _closed = <NoteTab>[];

  /// The tabs as last saved, so a change to what is not saved — a search —
  /// writes nothing.
  String? _saved;

  @override
  TabsState build() {
    final saved = ref.preference(_tabsKey);
    final tabs = <NoteTab>[
      if (saved is List)
        for (final tab in saved.whereType<Map<Object?, Object?>>())
          _whole(NoteTab.fromJson(_nextId++, tab.cast<String, Object?>())),
    ];
    if (tabs.isEmpty) tabs.add(NoteTab(id: _nextId++));
    final shown = ref.preference(_activeKey);
    final active = shown is int ? shown.clamp(0, tabs.length - 1) : 0;
    final beside = ref.preference(_besideKey);
    return TabsState(
      tabs,
      active,
      beside: beside is int && beside != active && beside < tabs.length
          ? beside
          : null,
      stacked: ref.preference(_stackedKey) == true,
    );
  }

  /// [tab] with a chat, if it is to show one: kept while there was only one, it
  /// names none.
  NoteTab _whole(NoteTab tab) => tab.pane == SidePane.chat && tab.chatId == null
      ? tab.withChat(_lastChat)
      : tab;

  /// The chat that had the keys last, or else a new one.
  String get _lastChat =>
      switch (ref.read(preferencesProvider).value?[lastChatKey]) {
        final String chatId => chatId,
        _ => Ulid.generate(),
      };

  /// Opens a tab after the one showing and shows it: with [pageId] and the
  /// section and notebook it is in, or else on the notebooks and pages the
  /// tab showing has chosen, with no page yet.
  void open({String? notebookId, String? sectionId, String? pageId}) {
    final from = state.notes;
    final tab = pageId == null
        ? NoteTab(
            id: _nextId++,
            notebookId: from.notebookId,
            sectionId: from.sectionId,
          )
        : NoteTab(
            id: _nextId++,
            notebookId: notebookId,
            sectionId: sectionId,
            pageId: pageId,
          );
    final at = state.active + 1;
    _set(<NoteTab>[...state.tabs]..insert(at, tab), at);
  }

  /// Closes the tab at [index]. Closing the last one opens a new, empty tab
  /// in its place, so there is always one.
  void close(int index) {
    _keepClosed(state.tabs[index]);
    final beside = state.besideTab;
    final tabs = <NoteTab>[...state.tabs]..removeAt(index);
    if (tabs.isEmpty) tabs.add(NoteTab(id: _nextId++));
    // The tab beside one closed takes the window, whole.
    if (index == state.active && beside != null) {
      _set(tabs, tabs.indexOf(beside), besideId: null);
      return;
    }
    final active = index < state.active || state.active >= tabs.length
        ? state.active - 1
        : state.active;
    _set(tabs, active.clamp(0, tabs.length - 1));
  }

  /// Closes the tab showing.
  void closeShowing() => close(state.active);

  bool get canReopen => _closed.isNotEmpty;

  /// Keeps [tab], closed, to be opened again, and the way back and
  /// forward it had with it; the tab closed longest ago, and its way, are
  /// forgotten once there are too many.
  void _keepClosed(NoteTab tab) {
    // What stands beside the pages is opened again by asking for it.
    if (tab.pane != null) return;
    _closed.add(tab);
    if (_closed.length <= _remembered) return;
    final forgotten = _closed.removeAt(0).id;
    _back.remove(forgotten);
    _forward.remove(forgotten);
  }

  /// Opens the tab closed last again, after the one showing, as it was:
  /// the pages it had been to still there to go back to.
  void reopen() {
    if (_closed.isEmpty) return;
    final closed = _closed.removeLast();
    final tab = closed.reopenedAs(_nextId++);
    if (_back.remove(closed.id) case final back?) _back[tab.id] = back;
    if (_forward.remove(closed.id) case final forward?) {
      _forward[tab.id] = forward;
    }
    final at = state.active + 1;
    _set(<NoteTab>[...state.tabs]..insert(at, tab), at);
  }

  /// Shows the [number]th tab from the left, counting from 1; 9 is the last,
  /// however many there are.
  void showNumber(int number) {
    final count = state.tabs.length;
    if (number == 9) {
      activate(count - 1);
    } else if (number <= count) {
      activate(number - 1);
    }
  }

  bool get canGoBack => _back[state.notes.id]?.isNotEmpty ?? false;

  bool get canGoForward => _forward[state.notes.id]?.isNotEmpty ?? false;

  /// The page the tab showing had open before this one, taken as the page
  /// it is going to, or null if there is none.
  String? goBack() => _travel(from: _back, to: _forward);

  /// The page the tab showing went back from, taken as the page it is going
  /// to, or null if there is none.
  String? goForward() => _travel(from: _forward, to: _back);

  String? _travel({
    required Map<int, List<String>> from,
    required Map<int, List<String>> to,
  }) {
    final tab = state.notes;
    final steps = from[tab.id];
    if (steps == null || steps.isEmpty) return null;
    final target = steps.removeLast();
    if (tab.pageId case final here?) (to[tab.id] ??= <String>[]).add(here);
    return _travellingTo = target;
  }

  /// Forgets the page being gone to, which could not be opened.
  void cancelTravel() => _travellingTo = null;

  /// Whether pages opened now take the place of the one showing rather
  /// than being stepped to.
  bool _replacing = false;

  /// Carries out [open], the page it opens in the tab showing taking the
  /// place of the page there, as a better match a search found does of the
  /// one it showed a moment ago: Back goes to the page before both.
  void replacing(void Function() open) {
    _replacing = true;
    try {
      open();
    } finally {
      _replacing = false;
    }
  }

  /// Remembers [pageId] as the page the tab [id] came from, for one opened by
  /// [replacing] that is to stay.
  void cameFrom(int id, String pageId) {
    final tab = state.tabs.where((tab) => tab.id == id).firstOrNull;
    if (tab != null) _step(tab, pageId, tab.pageId);
  }

  /// Remembers that the tab showing is leaving [from] for [to], unless it is
  /// going back or forward.
  void _step(NoteTab tab, String? from, String? to) {
    if (from == to || _replacing) return;
    if (to != null && to == _travellingTo) {
      _travellingTo = null;
      return;
    }
    if (from == null) return;
    final back = _back[tab.id] ??= <String>[];
    back.add(from);
    if (back.length > _remembered) back.removeAt(0);
    _forward[tab.id]?.clear();
  }

  /// Closes every tab but the one at [index], and shows that one. Each
  /// can be opened again, as a tab closed by itself can.
  void closeOthers(int index) {
    for (final (at, tab) in state.tabs.indexed) {
      if (at != index) _keepClosed(tab);
    }
    _set(<NoteTab>[state.tabs[index]], 0, besideId: null);
  }

  /// Shows the tab at [index]. The tab beside the one showing, it takes
  /// the keys, and the one showing goes beside it.
  void activate(int index) {
    if (index == state.active) return;
    _set(
      state.tabs,
      index,
      besideId: index == state.beside ? state.current.id : _keep,
    );
  }

  /// Shows the tab [id], if it is there, as it would show from the one
  /// [from] with [beside] beside that, whatever has been looked at since: for
  /// going along the tabs and back again.
  void look(int id, {required int from, required int? beside}) {
    final at = state.tabs.indexWhere((tab) => tab.id == id);
    if (at < 0) return;
    _set(state.tabs, at, besideId: id == beside ? from : beside);
  }

  /// Splits the window, the tab showing beside another — [stacked], one
  /// above the other: the next tab, or a new one on the same notebook and
  /// section, which takes the keys. Split already, it only turns.
  void split({required bool stacked}) {
    if (state.beside != null) {
      _set(state.tabs, state.active, stacked: stacked);
      return;
    }
    final showing = state.current;
    if (state.tabs.length > 1) {
      _set(
        state.tabs,
        (state.active + 1) % state.tabs.length,
        besideId: showing.id,
        stacked: stacked,
      );
      return;
    }
    final tab = NoteTab(
      id: _nextId++,
      notebookId: showing.notebookId,
      sectionId: showing.sectionId,
    );
    _set(
      <NoteTab>[...state.tabs, tab],
      state.tabs.length,
      besideId: showing.id,
      stacked: stacked,
    );
  }

  /// Shows the tab showing alone, the one beside it a tab again. What stood
  /// beside the page has its tab to itself then.
  void unsplit() {
    final showing = state.current;
    _set(
      <NoteTab>[...state.tabs]
        ..[state.active] = showing.pane == null
            ? showing
            : showing.setApart(true),
      state.active,
      besideId: null,
    );
  }

  /// Gives the keys to the tab beside the one showing.
  void toBeside() {
    if (state.beside case final beside?) activate(beside);
  }

  /// Gives the keys to the page in view, if there is one.
  void toNotes() {
    if (state.notesIndex case final at?) activate(at);
  }

  /// Shows the tab [by] places to the right of the one showing, or to the
  /// left for a negative [by], going round from either end.
  void step(int by) => activate((state.active + by) % state.tabs.length);

  /// Moves the tab at [from] to [to], the tab showing still showing.
  void move(int from, int to) {
    if (from == to) return;
    final showing = state.current;
    final tabs = <NoteTab>[...state.tabs];
    final tab = tabs.removeAt(from);
    tabs.insert(to.clamp(0, tabs.length), tab);
    _set(tabs, tabs.indexOf(showing));
  }

  /// Changes the tab the notes are worked in ([TabsState.notes]): the one
  /// showing, or the page beside what does, which a page opened there gives the
  /// keys — unless it is only looked at, in the place of another ([replacing]).
  /// With no page in view, what is chosen opens in a tab of its own beside what
  /// is.
  void updateCurrent(NoteTab Function(NoteTab tab) change) {
    final at = state.notesIndex;
    if (at == null) {
      final tab = change(NoteTab(id: _nextId++));
      if (!tab.hasChoice) return;
      final pane = state.current;
      final looking = _replacing;
      _set(
        <NoteTab>[...state.tabs]..insert(state.active, tab),
        looking ? state.active + 1 : state.active,
        besideId: looking ? tab.id : pane.id,
      );
      return;
    }
    final before = state.tabs[at];
    final changed = change(before);
    if (identical(changed, before)) return;
    _step(changed, before.pageId, changed.pageId);
    final tabs = <NoteTab>[...state.tabs]..[at] = changed;
    if (at != state.active && changed.pageId != before.pageId && !_replacing) {
      _set(tabs, at, besideId: state.current.id);
    } else {
      _set(tabs, state.active);
    }
  }

  /// A new tab with [pane]: the chat that had the keys last, of the chats.
  NoteTab _paneTab(SidePane pane, {bool apart = false}) => NoteTab(
    id: _nextId++,
    pane: pane,
    apart: apart,
    chatId: pane == SidePane.chat ? _lastChat : null,
  );

  /// The tab [pane] is gone to in, if it has one: that in view; else, of the
  /// chats, the one that had the keys last.
  int? _tabOf(SidePane pane) {
    if (state.inView(pane) case final at?) return at;
    final last = _lastChat;
    var found = -1;
    for (final (at, tab) in state.tabs.indexed) {
      if (tab.pane != pane) continue;
      found = at;
      if (tab.chatId == last) break;
    }
    return found < 0 ? null : found;
  }

  /// Whether the window has only a tab with nothing in it.
  bool get _onEmpty =>
      state.beside == null &&
      state.current.pane == null &&
      state.current.pageId == null;

  /// Shows [pane] beside the page, in a split side by side if the window was
  /// not split, and gives it the keys: its tab opened, if it has none, or
  /// brought there, in the place of what was beside the page. With no page in
  /// view it goes beside what is.
  ///
  /// With a tab to itself ([NoteTab.apart]) it is gone to there. An empty tab
  /// becomes a new chat, which is about no page in particular.
  void showPane(SidePane pane) {
    if (pane == SidePane.chat && _onEmpty) {
      showChat(Ulid.generate(), keep: true);
      return;
    }
    switch (_tabOf(pane)) {
      case final at?:
        _goTo(at);
      case null:
        _putBeside(_paneTab(pane), state.tabs);
    }
  }

  /// Shows the chat [chatId] and gives it the keys: in its tab, if it has one,
  /// or in the place of the chat in view, whose tab it takes unless that is to
  /// [keep] one. With no chat in view it goes beside the page, or into an empty
  /// tab.
  void showChat(String chatId, {required bool keep}) {
    final at = state.tabs.indexWhere((tab) => tab.chatId == chatId);
    final shown = state.inView(SidePane.chat);
    if (at >= 0 && (shown == null || at == shown || state.tabs[at].apart)) {
      _goTo(at);
      return;
    }
    if (shown == null && !_onEmpty) {
      _putBeside(
        NoteTab(id: _nextId++, pane: SidePane.chat, chatId: chatId),
        state.tabs,
      );
      return;
    }
    // What is in view with it stays there.
    final other = switch (shown == state.active) {
      true => state.besideTab?.id,
      false => shown == null ? null : state.current.id,
    };
    if (at >= 0) {
      _set(state.tabs, at, besideId: other);
      return;
    }
    final place = shown ?? state.active;
    final tab = NoteTab(
      id: _nextId++,
      pane: SidePane.chat,
      chatId: chatId,
      apart: shown == null || state.tabs[place].apart,
    );
    final tabs = <NoteTab>[...state.tabs];
    if (shown != null && keep) {
      tabs.insert(place + 1, tab);
    } else {
      tabs[place] = tab;
    }
    _set(tabs, tabs.indexOf(tab), besideId: other);
  }

  /// Has each tab with the chat [chatId] show [now] instead, which it has
  /// become, or which begins in its place.
  void replaceChat(String chatId, String now) {
    if (!state.tabs.any((tab) => tab.chatId == chatId)) return;
    _set(<NoteTab>[
      for (final tab in state.tabs)
        tab.chatId == chatId ? tab.withChat(now) : tab,
    ], state.active);
  }

  /// The tab [_goTo] went to a pane's own from, to go back to.
  int? _cameFrom;

  /// Gives the keys to the tab at [at], which has a pane: where it is, in view
  /// or with the tab to itself, and else beside the page.
  void _goTo(int at) {
    if (at == state.active) return;
    if (at == state.beside || state.tabs[at].apart) {
      _cameFrom = state.current.id;
      activate(at);
      return;
    }
    final tabs = <NoteTab>[...state.tabs];
    _putBeside(tabs.removeAt(at), tabs);
  }

  /// Shows [tab] beside the page, put after it among [others].
  void _putBeside(NoteTab tab, List<NoteTab> others) {
    final page = state.notes;
    final beside = tab.setApart(false);
    final index = others.indexOf(page) + 1;
    _set(
      <NoteTab>[...others]..insert(index, beside),
      index,
      besideId: page.id,
      stacked: state.beside == null ? false : null,
    );
  }

  /// Shows [pane], or gives it the keys; having them, closes it, the page
  /// beside it taking the window. A conversation goes on in it, and is there as
  /// it was when it is shown again. From a tab to itself it goes back to the
  /// tab before, and closes nothing.
  void togglePane(SidePane pane) {
    if (state.current.pane != pane) {
      showPane(pane);
    } else if (state.current.apart &&
        state.beside == null &&
        state.tabs.length > 1) {
      activate(_before(state.active));
    } else {
      close(state.active);
    }
  }

  /// The tab gone back to from the one at [at]: where [_goTo] went there from
  /// or, that being gone, the one next to it.
  int _before(int at) {
    final from = state.tabs.indexWhere((tab) => tab.id == _cameFrom);
    if (from >= 0 && from != at) return from;
    return at > 0 ? at - 1 : at + 1;
  }

  /// Whether [pane] is alone in the window, in a tab to itself.
  bool isApart(SidePane pane) =>
      state.current.pane == pane && state.beside == null;

  /// Whether [turnPane] can: beside a page there has to be one.
  bool canTurn(SidePane pane) =>
      !isApart(pane) || state.tabs.any((tab) => tab.pane == null);

  /// Gives [pane] a tab to itself, the whole window, opening it if need be; or,
  /// alone already, puts it beside the page it was last gone to from.
  void turnPane(SidePane pane) {
    if (isApart(pane)) {
      final before = state.tabs.length > 1
          ? _before(state.active)
          : state.active;
      final pages = <int>[
        if (state.tabs[before].pane == null) before,
        for (final (index, tab) in state.tabs.indexed)
          if (tab.pane == null) index,
      ];
      if (pages.isEmpty) return;
      final tab = state.current;
      _set(state.tabs, pages.first, besideId: null);
      _putBeside(tab, <NoteTab>[
        for (final each in state.tabs)
          if (each.id != tab.id) each,
      ]);
      return;
    }
    if (state.current.pane != pane) _cameFrom = state.current.id;
    final tabs = <NoteTab>[...state.tabs];
    final at = _tabOf(pane) ?? state.active + 1;
    if (_tabOf(pane) == null) {
      tabs.insert(at, _paneTab(pane, apart: true));
    } else {
      tabs[at] = tabs[at].setApart(true);
    }
    _set(tabs, at, besideId: null);
  }

  /// Opens [pageId] of [sectionId] in [notebookId] in a new tab beside the
  /// one showing, in a split side by side or, [stacked], one above the
  /// other; the new tab takes the keys.
  void openBeside({
    required String notebookId,
    required String sectionId,
    required String pageId,
    required bool stacked,
  }) {
    final showing = state.current;
    final tab = NoteTab(
      id: _nextId++,
      notebookId: notebookId,
      sectionId: sectionId,
      pageId: pageId,
    );
    final at = state.active + 1;
    _set(
      <NoteTab>[...state.tabs]..insert(at, tab),
      at,
      besideId: showing.id,
      stacked: stacked,
    );
  }

  /// Closes the tab [pane] has, if it has one: that in view, of several.
  void closePane(SidePane pane) {
    if (_tabOf(pane) case final at?) close(at);
  }

  /// Has every tab with one of [pageIds] open find it in [sectionId] of
  /// [notebookId], where it has been moved, its page still open.
  void relocate(
    Set<String> pageIds, {
    required String notebookId,
    required String sectionId,
  }) {
    final tabs = <NoteTab>[
      for (final tab in state.tabs)
        pageIds.contains(tab.pageId)
            ? tab.choosingAll(
                notebookId: notebookId,
                sectionId: sectionId,
                pageId: tab.pageId,
              )
            : tab,
    ];
    if (!listEquals(tabs, state.tabs)) _set(tabs, state.active);
  }

  /// Unchooses [ids] — notebooks, sections or pages deleted — and what lies
  /// in them, in every tab.
  void forget(Iterable<String> ids) {
    final gone = ids.toSet();
    final tabs = <NoteTab>[for (final tab in state.tabs) tab.forgetting(gone)];
    if (!listEquals(tabs, state.tabs)) _set(tabs, state.active);
  }

  /// Unchooses what tabs kept from an earlier session that is no longer in
  /// [store], or is in its recycle bin.
  Future<void> forgetMissing(AantekeningStore store) async {
    final gone = <String>{};
    for (final tab in state.tabs) {
      if (tab.notebookId case final id?) {
        final notebook = await store.library.findNotebook(id);
        if (notebook == null || notebook.isDeleted) gone.add(id);
      }
      if (tab.sectionId case final id?) {
        final section = await store.library.findSection(id);
        if (section == null || section.isDeleted) gone.add(id);
      }
      if (tab.pageId case final id?) {
        final page = await store.pages.findPage(id);
        if (page == null || page.isDeleted) gone.add(id);
      }
    }
    if (gone.isNotEmpty) forget(gone);
  }

  /// Stands for the tab beside the one showing kept as it is.
  static const Object _keep = Object();

  /// Shows [tabs], the one at [active] showing and [besideId]'s beside it —
  /// by default the tab beside it now, wherever it has gone among [tabs] —
  /// and saves them.
  void _set(
    List<NoteTab> tabs,
    int active, {
    Object? besideId = _keep,
    bool? stacked,
  }) {
    final id = identical(besideId, _keep) ? state.besideTab?.id : besideId;
    final beside = id == null ? -1 : tabs.indexWhere((tab) => tab.id == id);
    final next = TabsState(
      tabs,
      active,
      beside: beside < 0 || beside == active ? null : beside,
      stacked: stacked ?? state.stacked,
    );
    state = next;
    final saving = <Object?>[for (final tab in next.tabs) tab.toJson()];
    final saved = jsonEncode(<Object?>[
      saving,
      next.active,
      next.beside,
      next.stacked,
    ]);
    if (saved == _saved) return;
    _saved = saved;
    ref
      ..savePreference(_tabsKey, saving)
      ..savePreference(_activeKey, next.active)
      ..savePreference(_besideKey, next.beside)
      ..savePreference(_stackedKey, next.stacked ? true : null);
    if (next.current.chatId case final chatId?) {
      ref.savePreference(lastChatKey, chatId);
    }
  }
}

final tabsProvider = NotifierProvider<TabsController, TabsState>(
  TabsController.new,
);

/// How much of the window split the first pane takes — the left, or the
/// upper — remembered between sessions.
class SplitShare extends PreferenceNotifier<double> {
  /// Half each, as a split begins.
  static const double even = 0.5;

  /// The least either pane is left with.
  static const double least = 0.15;

  @override
  String get key => 'tabs.share';

  @override
  double decode(Object? saved) => switch (saved) {
    final num share => clamp(share.toDouble()),
    _ => even,
  };

  @override
  Object? encode(double share) => share == even ? null : share;

  static double clamp(double share) => share.clamp(least, 1 - least);

  void set(double share) => save(clamp(share));
}

final splitShareProvider = NotifierProvider<SplitShare, double>(SplitShare.new);
