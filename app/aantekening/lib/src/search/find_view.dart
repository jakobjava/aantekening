/// Find, in the layer: a line to type a few words into, and beneath it the pages
/// that have them, each with a strip cut from it round what was found; then the
/// sections, files and commands named so. The page the cursor is on shows at
/// once, its words marked: Enter stays there, with the marks, for n and N to go
/// from one page found to the next; Esc goes back to where one was.
library;

import 'dart:async';

import 'package:aantekening_store/aantekening_store.dart' show SnippetMarkers;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/open_chat.dart';
import '../commands/app_command.dart';
import '../commands/shortcuts.dart';
import '../commands/typing_keys.dart';
import '../files/section_files.dart';
import '../graph/note_graph.dart';
import '../layer/field_cursor.dart';
import '../layer/film.dart';
import '../layer/key_tips.dart';
import '../layer/layer.dart';
import '../layer/layer_pane.dart';
import '../layer/page_look.dart';
import '../library/library_rows.dart' show shortDay;
import '../look/band.dart';
import '../look/cursor_list.dart';
import '../look/fields.dart';
import '../look/here.dart';
import '../look/line_icon.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../look/tones.dart';
import '../modes/mode_keys.dart';
import '../providers.dart';
import '../shell/here_colour.dart';
import '../shell/library_actions.dart';
import 'found.dart';
import 'page_strip.dart';
import 'search_session.dart';

/// Opens Find in the layer, with [typed] in its line already: the
/// [commandSign], for commands alone.
void showFind(WidgetRef ref, {String typed = ''}) {
  final layer = ref.read(layerProvider.notifier);
  final look = ref.read(pageLookProvider.notifier);
  final session = ref.read(searchSessionProvider.notifier);
  layer.open(
    ViewPlace(
      'Find',
      pressed: layer.openedBy('/'),
      builder: (place) => FindView(place: place, typed: typed),
      scrolls: false,
      onLeft: () {
        look.back();
        session.clear();
      },
    ),
  );
}

class FindView extends ConsumerStatefulWidget {
  const FindView({required this.place, this.typed = '', super.key});

  final ViewPlace place;
  final String typed;

  /// How long typing pauses before what was typed is searched for.
  static const Duration typingPause = Duration(milliseconds: 120);

  /// What the line says it is for.
  static const String asks = 'Find a page, words in it, or a command';

  @override
  ConsumerState<FindView> createState() => _FindViewState();
}

class _FindViewState extends ConsumerState<FindView> {
  late final TextEditingController _line = TextEditingController(
    text: widget.typed,
  );
  final FocusNode _field = FocusNode(debugLabel: 'Find');

  /// What had the keyboard, which has it again once this goes.
  final FocusNode? _before = FocusManager.instance.primaryFocus;
  final FieldCursor _cursor = FieldCursor();
  Timer? _typing;

  /// What was searched for last, of what is typed.
  late String _searched = widget.typed;

  Findings _found = const Findings();

  /// What the cursor was put on, by id; the first, put nowhere since something
  /// was typed.
  String? _at;

  /// What was last gone to, for it to be gone to once.
  String? _shown;

  SearchSession get _session => ref.read(searchSessionProvider.notifier);
  PageLook get _look => ref.read(pageLookProvider.notifier);
  LayerController get _layer => ref.read(layerProvider.notifier);

  @override
  void initState() {
    super.initState();
    // Taken from the page, which has it in the same scope.
    _field.requestFocus();
    ref.listenManual(
      layerProvider.select((layer) => layer.places.contains(widget.place)),
      (_, there) {
        // As the layer goes, not once it has gone: the next key is the page's.
        if (!there) _giveBack();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.place.attach(_press, typed: _isTyped, ahead: _typedAhead);
    });
  }

  @override
  void dispose() {
    _typing?.cancel();
    _line.dispose();
    _field.dispose();
    _cursor.dispose();
    super.dispose();
  }

  void _giveBack() {
    _typing?.cancel();
    final before = _before;
    if (before != null && before.context != null) {
      before.requestFocus();
    } else {
      _field.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);
    }
  }

  // ------------------------------------------------------------------ keys

  /// Takes [pressed], saying whether it did: what it does not, is typed.
  bool _press(String pressed) {
    if (!mounted) return false;
    switch (pressed) {
      // Along the pages opened lately, while there is nothing to go along in
      // the line.
      case ModeKey.right when _line.text.isEmpty:
        _step(1);
      case ModeKey.left when _line.text.isEmpty:
        _step(-1);
      case ModeKey.down || ModeKey.tab:
        _step(1);
      case ModeKey.up || 'Shift+${ModeKey.tab}':
        _step(-1);
      case ModeKey.enter:
        unawaited(_enter());
      case 'Ctrl+${ModeKey.enter}':
        unawaited(_enter(aside: true));
      default:
        return false;
    }
    return true;
  }

  /// Whether [pressed] is typed in the line: with nothing in it, Backspace goes
  /// back instead, and ? names the keys.
  bool _isTyped(String pressed) =>
      pressed != ModeKey.escape &&
      (_line.text.isNotEmpty ||
          (pressed != ModeKey.backspace && pressed != '?'));

  /// Takes a key pressed before the line was there to be typed in.
  void _typedAhead(String pressed) {
    if (_press(pressed)) return;
    final text = _line.text;
    if (pressed == ModeKey.backspace) {
      if (text.isEmpty) return _layer.back();
      _put(text.substring(0, text.length - 1));
    } else if (pressed == ModeKey.space) {
      _put('$text ');
    } else if (pressed.length == 1) {
      _put('$text$pressed');
    }
  }

  void _put(String text) {
    _line.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _changed(text);
  }

  void _changed(String text) {
    _typing?.cancel();
    _typing = Timer(FindView.typingPause, () => _search(text));
  }

  void _search(String text) {
    _typing?.cancel();
    _typing = null;
    if (!mounted || text == _searched) return;
    _session.search(text.startsWith(commandSign) ? '' : text);
    setState(() {
      _searched = text;
      _at = null;
    });
  }

  // ---------------------------------------------------------------- cursor

  Found? get _on {
    final all = _found.all;
    return all.where((each) => each.id == _at).firstOrNull ?? all.firstOrNull;
  }

  void _step(int by) {
    final all = _found.all;
    final on = _on;
    if (on == null) return;
    final to = (all.indexOf(on) + by) % all.length;
    _goTo(all[to].id);
  }

  void _goTo(String id) {
    setState(() => _at = id);
    _cursor
      ..put(id)
      ..show();
  }

  /// Shows what the cursor is on, if that is a page; else the page there was.
  void _follow() {
    final on = _on;
    if (on?.id == _shown || !_layerHasThis) return;
    _shown = on?.id;
    if (on is FoundPage) {
      if (on.hit case final hit?) _session.at(hit);
      _look.at(
        notebookId: on.notebookId,
        sectionId: on.sectionId,
        pageId: on.pageId,
      );
    } else {
      _look.back();
    }
  }

  bool get _layerHasThis =>
      ref.read(layerProvider).places.contains(widget.place);

  /// Goes to what the cursor is on, or runs it; with [aside], a page in a tab
  /// of its own.
  Future<void> _enter({bool aside = false}) async {
    // Typed and entered at once: it is searched for before it is gone to.
    if (_typing != null) {
      _search(_line.text);
      await ref.read(searchResultsProvider.future);
      await ref.read(noteGraphProvider.future);
      if (!mounted || !_layerHasThis) return;
      _found = Findings.of(ref, _searched);
    }
    final on = _on;
    if (on == null || !mounted) return;
    switch (on) {
      case FoundPage(:final pageId, :final hit) when aside:
        if (hit == null) _session.clear();
        _look.openInNewTab(pageId);
      case FoundPage(
        :final pageId,
        :final notebookId,
        :final sectionId,
        :final hit,
      ):
        // The words stay marked where there are any.
        hit == null ? _session.clear() : _session.at(hit);
        _look.at(
          notebookId: notebookId,
          sectionId: sectionId,
          pageId: pageId,
          now: true,
        );
        _layer.close();
      case FoundPlace(:final node):
        _leaveFor(() {
          final library = ref.read(libraryActionsProvider);
          node.kind == GraphNodeKind.notebook
              ? library.openNotebook(node.id)
              : library.openSection(node.notebookId, node.id);
        });
      // It opens in the program this computer opens its kind with; the line
      // stays, for another.
      case FoundFile(:final hit):
        unawaited(openSectionFile(context, ref, hit.file));
      case FoundChat(:final chat):
        _leaveFor(() => unawaited(openKeptChat(context, chat.id)));
      case FoundCommand(:final action):
        if (action.isEnabled) _leaveFor(action.run);
    }
  }

  /// Takes the layer away with nothing changed by having looked, and then does
  /// [run].
  void _leaveFor(VoidCallback run) {
    _look.back();
    _session.clear();
    _layer.close();
    run();
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    _found = Findings.of(ref, _searched);
    final on = _on;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (on != null) _cursor.put(on.id);
      _follow();
    });
    widget.place.says(
      tips: const <String>[
        'Up Down  choose',
        'Enter  go there',
        'Ctrl+Enter  in a new tab',
        '$commandSign  commands only',
      ],
    );
    final colour = on is FoundPage
        ? ref.watch(pageColourProvider(on.pageId))
        : null;
    return Here(
      colour: colour == null ? context.tones.here : Here.seen(colour),
      child: CursorField(
        cursor: _cursor,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            RowsBeneath(
              onStep: _step,
              child: TypeLine(
                label: FindView.asks,
                leading: const LineIconView(
                  LineIcon.find,
                  colour: Palette.quiet,
                ),
                padding: 12,
                controller: _line,
                focusNode: _field,
                onChanged: _changed,
              ),
            ),
            const SizedBox(height: paneGap),
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) => ConstrainedBox(
                  // Along the top or the foot of the window, of many pages
                  // found only the first show at once, for there to be
                  // something to see of the page.
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxWidth > _wide
                        ? _most
                        : double.infinity,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _panes(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Wider than this, the strip of a page is beside its name; and the most
  /// there shows of what was found: five pages.
  static const double _wide = 560;
  static const double _most = LayerPane.chrome + 5 * 60;

  List<Widget> _panes() {
    final typed = _searched.trim();
    final (:pages, :places, :files, :chats, :commands) = (
      pages: _found.pages,
      places: _found.places,
      files: _found.files,
      chats: _found.chats,
      commands: _found.commands,
    );
    final panes = <Widget>[
      if (pages.isNotEmpty && typed.isEmpty)
        Film(
          parts: <FilmPart>[
            (
              title: 'Lately',
              aside: null,
              cards: <FilmCard>[
                for (final page in pages)
                  FilmCard.page(
                    id: page.id,
                    pageId: page.pageId,
                    title: page.title,
                    note: page.section,
                    onEnter: () => _tapped(page.id),
                  ),
              ],
            ),
          ],
        )
      else if (pages.isNotEmpty)
        SpotPane(
          title: 'Pages',
          aside: '${_found.pagesFound}',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final page in pages)
                _PageRow(
                  key: ValueKey<String>(page.id),
                  page: page,
                  words: page.hit == null ? '' : typed,
                  onEnter: () => _tapped(page.id),
                ),
            ],
          ),
        ),
      if (places.isNotEmpty)
        _rows('Notebooks and sections', <Widget>[
          for (final place in places)
            _Row(
              id: place.id,
              icon: ThingIcon(
                place.node.kind == GraphNodeKind.notebook
                    ? Thing.notebook
                    : Thing.section,
              ),
              name: place.node.label,
              aside: place.within,
              onEnter: () => _tapped(place.id),
            ),
        ]),
      if (files.isNotEmpty)
        _rows('Files', <Widget>[
          for (final file in files)
            _Row(
              id: file.id,
              icon: ThingIcon(Thing.of(file.hit.file)),
              name: file.hit.file.title,
              aside: file.hit.snippet
                  .replaceAll(SnippetMarkers.start, '')
                  .replaceAll(SnippetMarkers.end, '')
                  .replaceAll('\n', ' '),
              onEnter: () => _tapped(file.id),
            ),
        ]),
      if (chats.isNotEmpty)
        _rows('Chats', <Widget>[
          for (final each in chats)
            _Row(
              id: each.id,
              icon: const ThingIcon(Thing.chat),
              name: each.chat.title,
              aside: shortDay(
                DateTime.fromMillisecondsSinceEpoch(each.chat.updatedAt),
                now: DateTime.now(),
              ),
              onEnter: () => _tapped(each.id),
            ),
        ]),
      // All of them, by what they belong to; else those named so.
      if (typed == commandSign)
        PaneRows(
          panes: <({Widget pane, double share, double least})>[
            for (final group in CommandGroup.values)
              if (<FoundCommand>[
                    for (final each in commands)
                      if (each.command.group == group) each,
                  ]
                  case final some when some.isNotEmpty)
                (
                  pane: _rows(group.label, <Widget>[
                    for (final each in some) _command(each),
                  ]),
                  share: 1,
                  least: 300,
                ),
          ],
        )
      else if (commands.isNotEmpty)
        _rows('Commands', <Widget>[
          for (final each in commands)
            _command(each, aside: each.command.group.label),
        ]),
    ];
    if (panes.isEmpty) {
      final searching =
          typed.isNotEmpty && ref.watch(searchResultsProvider).isLoading;
      return <Widget>[
        LayerPane(
          title: typed.isEmpty ? 'Lately' : 'Nothing found',
          child: NothingHere(
            typed.isEmpty || searching ? '' : 'Nothing has these words',
          ),
        ),
      ];
    }
    return <Widget>[
      for (final (index, pane) in panes.indexed) ...<Widget>[
        if (index > 0) const SizedBox(height: paneGap),
        pane,
      ],
    ];
  }

  Widget _command(FoundCommand found, {String aside = ''}) => _Row(
    id: found.id,
    enabled: found.action.isEnabled,
    name: found.command.label,
    aside: aside,
    keyName: ref.watch(shortcutsProvider).of(found.command).firstOrNull?.label,
    onEnter: () => _tapped(found.id),
  );

  Widget _rows(String title, List<Widget> rows) => SpotPane(
    title: title,
    aside: '${rows.length}',
    child: Column(mainAxisSize: MainAxisSize.min, children: rows),
  );

  void _tapped(String id) {
    setState(() => _at = id);
    unawaited(_enter());
  }
}

/// Something found, which the cursor can be on.
class _Spot extends StatelessWidget {
  const _Spot({
    required this.id,
    required this.onEnter,
    required this.child,
    this.enabled = true,
  });

  final String id;
  final VoidCallback onEnter;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => CursorSpot(
    id: id,
    onEnter: onEnter,
    builder: (context, {required here}) => Semantics(
      button: true,
      enabled: enabled,
      selected: here,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: enabled ? onEnter : null,
          canRequestFocus: false,
          hoverColor: here ? context.hereBand : Palette.raised,
          borderRadius: Corners.row,
          child: OnCursorBand(there: here, child: child),
        ),
      ),
    ),
  );
}

/// A page: its name and section, and the strip cut from it.
class _PageRow extends StatelessWidget {
  const _PageRow({
    required this.page,
    required this.words,
    required this.onEnter,
    super.key,
  });

  final FoundPage page;
  final String words;
  final VoidCallback onEnter;

  /// How wide what it is called is beside the strip; and the strip, how tall
  /// there, and beneath it.
  static const double _named = 250;
  static const double _tall = 50;
  static const double _low = 34;

  @override
  Widget build(BuildContext context) => _Spot(
    id: page.id,
    onEnter: onEnter,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final beside = constraints.maxWidth > 560;
        final strip = OnceSeen(
          builder: (_, {required seen}) => seen
              ? PageStrip(
                  pageId: page.pageId,
                  words: words,
                  snippet: page.snippet,
                )
              : const SizedBox.expand(),
        );
        final title = Text(
          page.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Palette.text),
        );
        final section = Builder(
          builder: (context) => Text(
            page.section,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.aside,
          ),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: beside
              ? Row(
                  children: <Widget>[
                    SizedBox(
                      width: _named,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[title, section],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: SizedBox(height: _tall, child: strip),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(child: title),
                        const SizedBox(width: 12),
                        Flexible(child: section),
                      ],
                    ),
                    const SizedBox(height: 3),
                    SizedBox(height: _low, child: strip),
                  ],
                ),
        );
      },
    ),
  );
}

/// Anything else: its name, and a word on it.
class _Row extends StatelessWidget {
  const _Row({
    required this.id,
    required this.name,
    required this.aside,
    required this.onEnter,
    this.icon,
    this.keyName,
    this.enabled = true,
  });

  final String id;
  final Widget? icon;
  final String name;
  final String aside;

  /// The key that runs it, said while keys are named.
  final String? keyName;
  final bool enabled;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) => _Spot(
    id: id,
    enabled: enabled,
    onEnter: onEnter,
    child: SizedBox(
      height: CursorList.scaled(context, Sizes.panelRow),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: <Widget>[
            ?icon,
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: enabled ? Palette.text : Palette.dim),
              ),
            ),
            if (aside.isNotEmpty) ...<Widget>[
              const SizedBox(width: 16),
              Expanded(
                child: Builder(
                  builder: (context) => Text(
                    aside,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: context.aside,
                  ),
                ),
              ),
            ],
            if (keyName case final key? when TipsShown.of(context)) ...<Widget>[
              const SizedBox(width: 12),
              KeyCap(key),
            ],
          ],
        ),
      ),
    ),
  );
}
