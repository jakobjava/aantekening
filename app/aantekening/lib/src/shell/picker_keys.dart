part of 'picker.dart';

/// The picker's keys: what each does in the columns and in the graph, and
/// how a key pressed finds what it does.
extension _Keys on _PickerState {
  /// How the column is ordered, to choose from: on a file, how the
  /// section's files are, which have an order of their own.
  KeyLayer _orders() {
    final list = _column == _Column.pages && _nodeAt(_Column.pages) is FileRef
        ? OrderedList.files
        : _listOf(_column);
    final order = ref.read(listOrderProvider(list));
    final keys = galleryKeys(ListOrder.values.length);
    return KeyLayer.of('Order of the ${list.name}', <KeyAction>[
      for (final (index, choice) in ListOrder.values.indexed)
        KeyAction(
          keys[index],
          choice.label,
          run: () => ref.read(listOrderProvider(list).notifier).choose(choice),
          checked: choice == order,
        ),
    ]);
  }

  /// The picker's keys: what they do, and what the guide and the foot call
  /// them.
  KeyLayer _keys() {
    final pages = _column == _Column.pages;
    return KeyLayer('Picker', <KeyGroup>[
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
          'h',
          'The column before',
          run: () => _step(-1),
          also: const <String>[ModeKey.left, '{'],
          counted: true,
        ),
        KeyAction(
          'l',
          'The column after',
          run: () => _step(1),
          also: const <String>[ModeKey.right, '}'],
          counted: true,
        ),
        KeyAction.twice('g', 'The first', run: () => _toEnd(last: false)),
        KeyAction('G', 'The last', run: () => _toEnd(last: true)),
        KeyAction('z', 'Fold or unfold', run: _fold),
      ]),
      KeyGroup(title: 'Open', <KeyAction>[
        KeyAction(
          ModeKey.enter,
          pages ? 'Open' : 'Into it',
          run: _enter,
          also: const <String>['o'],
        ),
        KeyAction(
          't',
          'In a new tab',
          run: () {
            if (_nodeAt(_Column.pages) case final PageRef page) {
              unawaited(ref.read(libraryActionsProvider).openInNewTab(page));
            }
          },
          enabled: pages,
        ),
        KeyAction(
          'v',
          'Beside',
          run: () => _openBeside(stacked: false),
          enabled: pages,
        ),
        KeyAction(
          's',
          'Beneath',
          run: () => _openBeside(stacked: true),
          enabled: pages,
        ),
        KeyAction('/', 'Search instead', run: _searchInstead),
        KeyAction(ModeKey.tab, 'The library', run: _toLibrary),
      ]),
      KeyGroup(title: 'Change', <KeyAction>[
        KeyAction('n', 'New ${_newOf(_column)}', run: _create),
        if (_column != _Column.notebooks)
          KeyAction(
            'N',
            pages ? 'New subpage' : 'New subsection',
            run: () => _create(beneath: true),
          ),
        KeyAction('r', 'Rename', run: () => unawaited(_rename())),
        KeyAction.twice('d', 'Delete', run: _delete),
        KeyAction(
          'u',
          'Put back what was deleted',
          run: LastUndo.take,
          enabled: LastUndo.isThere,
        ),
        KeyAction(ModeKey.delete, 'Delete', run: _delete),
        KeyAction('x', 'Cut', run: () => _clip(cut: true)),
        KeyAction.twice('y', 'Copy', run: () => _clip(cut: false)),
        KeyAction('p', 'Paste', run: _paste),
        KeyAction('J', 'Move down', run: () => _shift(1), counted: true),
        KeyAction('K', 'Move up', run: () => _shift(-1), counted: true),
        KeyAction('O', 'Order', layer: _orders),
      ]),
      KeyGroup(<KeyAction>[
        KeyAction(ModeKey.space, 'More', run: _menu, also: const <String>['.']),
        KeyAction('b', 'Bin', run: () => unawaited(showBin(context))),
        KeyAction(
          ':',
          'Commands …',
          run: () {
            final commands = ref.read(commandHandlersProvider);
            Navigator.of(context).pop();
            commands.run(AppCommand.commands);
          },
        ),
        KeyAction('?', 'These keys', layer: _keys),
        KeyAction(
          ModeKey.escape,
          'Close',
          run: () => Navigator.of(context).maybePop(),
        ),
      ]),
    ]);
  }

  static String _newOf(_Column column) => switch (column) {
    _Column.notebooks => 'notebook',
    _Column.sections => 'section',
    _Column.pages => 'page',
  };

  /// Takes a key, saying whether it did.
  bool _press(String pressed) {
    // Under a dialog it opened — naming a notebook — the keys are its.
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return false;
    }
    if (_count.take(pressed)) return true;
    final action = _keys().actionFor(pressed);
    if (action == null || !action.enabled) {
      _count.clear();
      return false;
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
    return true;
  }
}
