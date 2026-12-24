part of 'library_pane.dart';

/// The library's keys: what each does, and how a key pressed finds what it
/// does; and what the foot line names.
extension _Keys on _LibraryPaneState {
  // ------------------------------------------------------------------ keys

  ChatRef? get _chat => _on == LibraryFocus.recent ? _entry?.chat : _row?.chat;

  /// The library's keys: what they do, and what the guide and the foot
  /// call them.
  KeyLayer _keys() {
    final page = _page != null;
    final chat = _chat;
    final recent = _on == LibraryFocus.recent;
    final tag = ref.read(timelineTagProvider);
    return KeyLayer('Library', <KeyGroup>[
      // In the recent list, h and l go from tag to tag, as the timeline's
      // did.
      if (recent)
        KeyGroup(title: 'Tags', <KeyAction>[
          KeyAction(
            'h',
            'The tag before',
            run: () => _stepTag(-1),
            also: const <String>[ModeKey.left],
          ),
          KeyAction(
            'l',
            'The tag after',
            run: () => _stepTag(1),
            also: const <String>[ModeKey.right],
          ),
          KeyAction(
            'R',
            'Rename the tag',
            run: () {
              if (tag != null) unawaited(_renameTag(tag));
            },
            enabled: tag != null,
          ),
          KeyAction(
            'X',
            'Take the tag off every page',
            run: () {
              if (tag != null) unawaited(_removeTag(tag));
            },
            enabled: tag != null,
          ),
        ]),
      KeyGroup(title: 'Move', <KeyAction>[
        KeyAction(
          'j',
          'Down',
          run: () => _move(1),
          also: const <String>[ModeKey.down],
          counted: true,
        ),
        KeyAction(
          'k',
          'Up',
          run: () => _move(-1),
          also: const <String>[ModeKey.up],
          counted: true,
        ),
        KeyAction(
          'l',
          'Unfold',
          run: _unfold,
          also: const <String>[ModeKey.right],
        ),
        KeyAction('h', 'Fold', run: _fold, also: const <String>[ModeKey.left]),
        KeyAction(
          'z',
          'Fold or unfold',
          run: () => _row?.unfolded == true ? _fold() : _unfold(),
        ),
        KeyAction.twice('g', 'The first', run: () => _toEnd(last: false)),
        KeyAction('G', 'The last', run: () => _toEnd(last: true)),
        KeyAction(
          'H',
          'The notebook before',
          run: () => _stepNotebook(-1),
          also: const <String>['['],
          counted: true,
        ),
        KeyAction(
          'L',
          'The notebook after',
          run: () => _stepNotebook(1),
          also: const <String>[']'],
          counted: true,
        ),
        KeyAction(
          '-',
          'All the notebooks',
          run: _up,
          enabled: _notebook != null,
        ),
        KeyAction(
          ModeKey.tab,
          'Recent, the graph, the contents',
          run: _nextFocus,
          also: const <String>['}'],
        ),
        KeyAction(
          'Shift+${ModeKey.tab}',
          'And back',
          run: _previousFocus,
          also: const <String>['{'],
        ),
      ]),
      KeyGroup(title: 'Open', <KeyAction>[
        KeyAction(
          ModeKey.enter,
          'Open here',
          run: _enter,
          also: const <String>['o'],
        ),
        KeyAction(
          'v',
          'Beside',
          run: () => unawaited(_openBeside(stacked: false)),
          enabled: page,
        ),
        KeyAction(
          's',
          'Beneath',
          run: () => unawaited(_openBeside(stacked: true)),
          enabled: page,
        ),
        KeyAction(
          't',
          'In a new tab',
          run: () {
            if (_page case final page?) {
              unawaited(ref.read(libraryActionsProvider).openInNewTab(page));
            }
          },
          enabled: page,
        ),
        KeyAction(
          'c',
          'Its chats',
          run: () {
            final row = _row;
            if (row == null || row.unfolded == null) return;
            _update(() {
              if (!_pagesWithChats.remove(row.key)) {
                _pagesWithChats.add(row.key);
              }
            });
          },
          enabled: _row?.kind == LibraryRowKind.page && _row?.unfolded != null,
        ),
        KeyAction(
          'a',
          'In its agent’s app',
          run: () {
            if (chat != null) unawaited(_handOver(chat));
          },
          enabled: chat != null,
        ),
      ]),
      KeyGroup(title: 'Narrow', <KeyAction>[
        KeyAction('/', 'By words', run: _field.requestFocus),
        KeyAction('f', 'By what they are', layer: _kindKeys),
      ]),
      KeyGroup(title: 'Change', <KeyAction>[
        KeyAction(
          'n',
          _newOf(beneath: false) ?? 'New',
          run: _create,
          enabled: _newOf(beneath: false) != null,
        ),
        KeyAction(
          'N',
          _newOf(beneath: true) ?? 'New beneath',
          run: () => _create(beneath: true),
          enabled: _newOf(beneath: true) != null,
        ),
        KeyAction('r', 'Rename', run: _rename, enabled: _node != null),
        KeyAction('#', 'Tags of the page', run: _tagPage, enabled: page),
        KeyAction.twice('d', 'Delete', run: _delete, enabled: _node != null),
        KeyAction(
          'u',
          'Put back what was deleted',
          run: LastUndo.take,
          enabled: LastUndo.isThere,
        ),
        KeyAction(
          ModeKey.delete,
          'Delete',
          run: _delete,
          enabled: _node != null,
        ),
        KeyAction(
          'x',
          'Cut',
          run: () => _clip(cut: true),
          enabled: _node != null,
        ),
        KeyAction.twice(
          'y',
          'Copy',
          run: () => _clip(cut: false),
          enabled: _node != null,
        ),
        KeyAction('p', 'Paste', run: _paste, enabled: _node != null),
        KeyAction(
          'J',
          'Move down',
          run: () => _shift(1),
          enabled: _row?.node != null,
          counted: true,
        ),
        KeyAction(
          'K',
          'Move up',
          run: () => _shift(-1),
          enabled: _row?.node != null,
          counted: true,
        ),
        KeyAction('O', 'Order', layer: _orders, enabled: _ordered != null),
      ]),
      KeyGroup(<KeyAction>[
        KeyAction(ModeKey.space, 'More', run: _menu, enabled: _node != null),
        KeyAction('b', 'Bin', run: () => unawaited(showBin(context))),
        KeyAction(
          ':',
          'Commands …',
          run: () => ref.read(commandHandlersProvider).run(AppCommand.commands),
        ),
        KeyAction('?', 'These keys', layer: _keys),
        KeyAction(
          ModeKey.escape,
          _narrowed ? 'Show everything again' : 'Back to the page',
          run: _narrowed ? _widen : _leave,
          also: const <String>['Ctrl+o'],
        ),
      ]),
    ]);
  }

  /// The kinds of thing it can show, to choose from.
  KeyLayer _kindKeys() => KeyLayer.of('What the library shows', <KeyAction>[
    for (final kinds in LibraryKinds.values)
      KeyAction(
        kinds.label[0].toLowerCase(),
        kinds == LibraryKinds.all
            ? 'Everything'
            : 'Only ${kinds.label.toLowerCase()}',
        run: () => _update(() => _kinds = kinds),
        checked: _kinds == kinds,
      ),
  ]);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // What is typed into the words it is narrowed by is the field's: an r
    // there is an r, not Rename.
    if (_field.hasFocus) return KeyEventResult.ignored;
    final pressed = ModeKey.of(event, HardwareKeyboard.instance);
    if (pressed == null) return KeyEventResult.ignored;
    if (_count.take(pressed)) return KeyEventResult.handled;
    final action = _keys().actionFor(pressed);
    if (action == null || !action.enabled) {
      _count.clear();
      return KeyEventResult.ignored;
    }
    if (action.layer case final next?) {
      _count.clear();
      openKeyGuide(
        context,
        pressed: pressed,
        layer: next,
        atOnce: !action.waits,
      );
    } else {
      _count.run(action);
    }
    return KeyEventResult.handled;
  }

  /// What the foot line says the cursor is on.
  String _about() {
    if (_on == LibraryFocus.graph) return 'the graph';
    if (_on == LibraryFocus.recent) {
      final entry = _entry;
      return entry == null ? '' : entry.title;
    }
    final row = _row;
    return row == null ? '' : row.title;
  }

  /// The keys the foot line names, for what the cursor is on.
  List<(String, String)> _footKeys() {
    if (_on == LibraryFocus.graph) {
      return const <(String, String)>[
        (ModeKey.tab, 'the contents'),
        (ModeKey.escape, 'back to the page'),
      ];
    }
    final row = _on == LibraryFocus.contents ? _row : null;
    final entry = _on == LibraryFocus.recent ? _entry : null;
    final page = row?.kind == LibraryRowKind.page || entry?.page != null;
    final chat = _chat != null;
    return <(String, String)>[
      (
        ModeKey.enter,
        switch (row?.kind) {
          LibraryRowKind.section => 'unfold',
          LibraryRowKind.notebook =>
            _notebook == null ? 'into it' : 'all notebooks',
          _ => 'open it here',
        },
      ),
      if (page) ...<(String, String)>[('v', 'beside'), ('s', 'beneath')],
      if (row?.kind == LibraryRowKind.page && row?.unfolded != null)
        ('c', 'its chats'),
      if (chat) ('a', 'in its agent’s app'),
      if (_notebook != null) ('H L', 'other notebooks'),
      ('/', 'narrow'),
      (ModeKey.tab, _on == LibraryFocus.contents ? 'recent' : 'the graph'),
      ('?', 'keys'),
    ];
  }
}
