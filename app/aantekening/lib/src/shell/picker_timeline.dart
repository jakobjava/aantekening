part of 'picker.dart';

/// The picker's timeline: every page, the latest first, or those with the
/// tag chosen along its top; and the keys that go through it.
extension _Timeline on _PickerState {
  /// The tag chosen, if it is one there is still.
  String? _chosenTag(List<TagCount> tags) {
    final tag = ref.watch(timelineTagProvider);
    if (tag == null) return null;
    return tags
        .where((each) => each.name.toLowerCase() == tag.toLowerCase())
        .firstOrNull
        ?.name;
  }

  /// The timeline's rows as they are now.
  List<TimelineRow> _timelineRows() {
    final entries = ref.watch(timelineProvider).value;
    if (entries == null) return const <TimelineRow>[];
    final tags = ref.watch(tagsProvider).value ?? const <TagCount>[];
    return timelineRows(
      timelineGroups(
        entries,
        now: DateTime.now(),
        by: ref.watch(timelineDateProvider),
        tag: _chosenTag(tags),
      ),
    );
  }

  /// The row the cursor is on: the one it was put on, if it is listed,
  /// else the page open, else the first.
  TimelineRow? _timelineAt(List<TimelineRow> rows) {
    TimelineRow? withId(String? id) => id == null
        ? null
        : rows.where((row) => row.entry.page.id == id).firstOrNull;
    return withId(_entry) ?? withId(_page) ?? rows.firstOrNull;
  }

  Widget _timeline() {
    final rows = _timelineRows();
    final tags = ref.watch(tagsProvider).value ?? const <TagCount>[];
    return TimelineView(
      rows: rows,
      tags: tags,
      tag: _chosenTag(tags),
      total: ref.watch(timelineProvider).value?.length ?? 0,
      cursor: _timelineAt(rows)?.entry.page.id,
      open: ref.watch(tabsProvider.select((tabs) => tabs.current.pageId)),
      by: ref.watch(timelineDateProvider),
      onOpen: (entry) {
        _update(() => _entry = entry.page.id);
        _openEntry(entry);
      },
      onMenu: (entry) {
        _update(() => _entry = entry.page.id);
        unawaited(showLibraryMenu(context, ref, entry.page));
      },
      onTag: _showTag,
      onTagMenu: (tag) => unawaited(_tagMenu(tag)),
      onOrder: ref.read(timelineDateProvider.notifier).toggle,
    );
  }

  void _showTag(String? tag) =>
      ref.read(timelineTagProvider.notifier).show(tag);

  void _openEntry(TimelineEntry entry) => ref
      .read(libraryActionsProvider)
      .openPage(
        notebookId: entry.notebookId,
        sectionId: entry.page.sectionId,
        pageId: entry.page.id,
      );

  // ------------------------------------------------------------------ keys

  void _timelineMove(int by) {
    final rows = _timelineRows();
    if (rows.isEmpty) return;
    final at = rows.indexOf(_timelineAt(rows)!);
    _update(
      () => _entry = rows[(at + by).clamp(0, rows.length - 1)].entry.page.id,
    );
  }

  void _timelineToEnd({required bool last}) {
    final rows = _timelineRows();
    if (rows.isEmpty) return;
    _update(() => _entry = (last ? rows.last : rows.first).entry.page.id);
  }

  /// Shows the pages of the tag [by] one along from the one chosen: every
  /// page comes before the first tag.
  void _stepTag(int by) {
    final tags = ref.read(tagsProvider).value ?? const <TagCount>[];
    final names = <String?>[null, for (final (:name, pages: _) in tags) name];
    final at = names.indexOf(_chosenTag(tags));
    _showTag(names[(at + by).clamp(0, names.length - 1)]);
  }

  TimelineEntry? get _timelineEntry => _timelineAt(_timelineRows())?.entry;

  KeyLayer _timelineKeys() {
    final entry = _timelineEntry;
    final tags = ref.read(tagsProvider).value ?? const <TagCount>[];
    final tag = _chosenTag(tags);
    final by = ref.read(timelineDateProvider);
    return KeyLayer('Timeline', <KeyGroup>[
      KeyGroup(title: 'Move', <KeyAction>[
        KeyAction(
          'j',
          'Down',
          run: () => _timelineMove(1),
          also: const <String>[ModeKey.down],
        ),
        KeyAction(
          'k',
          'Up',
          run: () => _timelineMove(-1),
          also: const <String>[ModeKey.up],
        ),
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
        KeyAction('g', 'The latest', run: () => _timelineToEnd(last: false)),
        KeyAction('G', 'The oldest', run: () => _timelineToEnd(last: true)),
        KeyAction('a', 'Every page', run: () => _showTag(null)),
      ]),
      KeyGroup(title: 'Open', <KeyAction>[
        KeyAction(
          ModeKey.enter,
          'Open',
          run: () {
            if (entry != null) _openEntry(entry);
          },
          enabled: entry != null,
        ),
        KeyAction(
          't',
          'In a new tab',
          run: () {
            if (entry != null) {
              unawaited(
                ref.read(libraryActionsProvider).openInNewTab(entry.page),
              );
            }
          },
          enabled: entry != null,
        ),
        KeyAction('/', 'Search instead', run: _searchInstead),
        KeyAction(ModeKey.tab, 'The notebooks', run: _toggleView),
      ]),
      KeyGroup(title: 'Change', <KeyAction>[
        KeyAction(
          '#',
          'Tags of the page',
          run: () {
            if (entry != null) {
              unawaited(
                editPageTags(
                  context,
                  ref,
                  pageId: entry.page.id,
                  title: entry.page.title,
                ),
              );
            }
          },
          enabled: entry != null,
        ),
        KeyAction(
          'o',
          by == TimelineDate.page ? 'By last changed' : 'By the page’s date',
          run: ref.read(timelineDateProvider.notifier).toggle,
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
      KeyGroup(<KeyAction>[
        KeyAction(
          ModeKey.space,
          'More',
          run: () {
            if (entry != null) {
              unawaited(showLibraryMenu(context, ref, entry.page));
            }
          },
          also: const <String>['.'],
          enabled: entry != null,
        ),
        KeyAction('?', 'These keys', layer: _timelineKeys),
        KeyAction(
          ModeKey.escape,
          'Close',
          run: () => Navigator.of(context).maybePop(),
        ),
      ]),
    ]);
  }

  // ------------------------------------------------------------------ tags

  Future<void> _tagMenu(String tag) =>
      showCommandMenu(context, <List<MenuCommand>>[
        <MenuCommand>[
          MenuCommand('Show its pages', () => _showTag(tag)),
          MenuCommand(
            'Rename the tag…',
            () => unawaited(_renameTag(tag)),
            icon: AppIcon.rename,
          ),
          MenuCommand(
            'Take the tag off every page…',
            () => unawaited(_removeTag(tag)),
          ),
        ],
      ]);

  Future<void> _renameTag(String tag) =>
      runReported(context, 'The tag could not be renamed', () async {
        final name = await promptForName(
          context,
          title: 'Rename #$tag',
          hint: tag,
          initial: tag,
          action: 'Rename',
        );
        if (name == null) return;
        await ref.read(libraryActionsProvider).renameTag(tag, name);
        if (TagRepository.normalize(name) case final renamed?) {
          _showTag(renamed);
        }
      });

  Future<void> _removeTag(String tag) => runReported(
    context,
    'The tag could not be taken off',
    () async {
      final pages = (ref.read(tagsProvider).value ?? const <TagCount>[])
          .where((each) => each.name == tag)
          .firstOrNull
          ?.pages;
      final have = switch (pages) {
        1 => 'One page has it. ',
        final count? => '$count pages have it. ',
        null => '',
      };
      final sure = await showAppDialog<bool>(
        context: context,
        builder: (context) => GlassDialog(
          title: Text('Take #$tag off every page?'),
          content: Text('${have}The pages stay as they are, without the tag.'),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Take it off'),
            ),
          ],
        ),
      );
      if (sure != true) return;
      await ref.read(libraryActionsProvider).removeTag(tag);
      _showTag(null);
    },
  );
}
