/// The top of a page: its title, and the date and time beneath it, after a
/// stroke in the colour of its notebook.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/chat.dart';
import '../chat/kept_chats.dart';
import '../command_menu.dart';
import '../look/date_time_dialogs.dart';
import '../look/dates.dart';
import '../look/palette.dart';
import '../look/tones.dart';
import '../providers.dart';
import '../shell/here_colour.dart';
import '../shell/library_actions.dart';
import '../shell/tabs.dart';
import '../timeline/tags_dialog.dart';
import '../timeline/timeline.dart';
import 'text/text_styles.dart';

/// A page's title with its date and time beneath, at the top-left of the
/// page as in OneNote, drawn on the canvas so it moves and scales with it.
///
/// The title is the page's name, the one in the page list: renaming the page
/// there changes it here, and typing here renames the page. The date and
/// time are when the page was created until they are changed: each opens a
/// picker.
class PageTitle extends ConsumerStatefulWidget {
  const PageTitle({
    required this.pageId,
    this.highlight,
    this.onFinished,
    this.onFramed,
    super.key,
  });

  final String pageId;

  /// Words to mark in the title, as a search found them.
  final SearchTerms? highlight;

  /// Called when the title is left with Enter or Escape, to give the
  /// keyboard to the page beneath it.
  final VoidCallback? onFinished;

  /// Called with where the title lies on the page once it is laid out at
  /// another height: a title too long for one line goes on over more, and
  /// pushes its date down.
  final ValueChanged<Frame>? onFramed;

  /// Where the title sits on the page, in page units, while it takes one
  /// line.
  static const Frame frame = Frame(x: 40, y: 24, width: 560, height: 70);

  /// How long typing pauses before the page is renamed.
  static const Duration typingPause = Duration(milliseconds: 400);

  static const double titleSize = 20 * RichTextStyles.unitsPerPoint;

  /// How far in its words begin: where those of a text box laid at the same
  /// place do, so that the page has one edge down its left.
  static const double inset = TextElement.sidePadding;

  /// What it is set in, on the paper [context] is of.
  static TextStyle styleOf(BuildContext context) =>
      RichTextStyles.paperType(context).copyWith(
        fontSize: titleSize,
        fontWeight: FontWeight.w700,
        color: RichTextStyles.ink,
        height: 1.3,
      );

  /// Between it and its date.
  static const double gap = 7;

  /// The date and the tags beneath it, on the paper as all of the page is.
  static const double dateSize = 12.5;

  @override
  ConsumerState<PageTitle> createState() => _PageTitleState();
}

class _PageTitleState extends ConsumerState<PageTitle> {
  final _MatchingController _title = _MatchingController();
  final FocusNode _focus = FocusNode(debugLabel: 'Page title');

  /// Held, not read through `ref`, so the last rename can be made from
  /// [dispose].
  late final LibraryActions _actions = ref.read(libraryActionsProvider);

  PageRef? _page;

  /// A title typed but not yet saved.
  String? _typed;

  /// The page's tags, as they were when the title was last built.
  List<String> _tagList = const <String>[];

  /// How many chats with agents this page was in (ADR 60), as the title
  /// was last built.
  int _chats = 0;

  Timer? _typing;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
    _page = ref.read(pageProvider(widget.pageId)).value;
    _title.text = _page?.title ?? '';
    ref.listenManual<AsyncValue<PageRef?>>(
      pageProvider(widget.pageId),
      (_, next) => _showPage(next.value),
    );
    // A page just created is named first, as in OneNote; and a page is
    // renamed from the keyboard by asking its title for the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeFocus());
    ref.listenManual<String?>(titleFocusProvider, (_, _) => _takeFocus());
  }

  /// Takes the keyboard, with the title selected, if it was asked to.
  void _takeFocus() {
    if (!mounted ||
        !ref.read(titleFocusProvider.notifier).take(widget.pageId)) {
      return;
    }
    _focus.requestFocus();
    _title.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _title.text.length,
    );
  }

  @override
  void dispose() {
    _save();
    _focus.dispose();
    _title.dispose();
    super.dispose();
  }

  /// Takes in the page as stored, keeping what is being typed.
  void _showPage(PageRef? page) {
    if (page == null) return;
    if (_typed == null && !_focus.hasFocus && _title.text != page.title) {
      _title.text = page.title;
    }
    setState(() => _page = page);
  }

  void _changed(String text) {
    _typed = text;
    _typing?.cancel();
    _typing = Timer(PageTitle.typingPause, _save);
  }

  void _save() {
    _typing?.cancel();
    final typed = _typed;
    if (typed == null) return;
    _typed = null;
    unawaited(_actions.renamePage(widget.pageId, typed.trim()));
  }

  void _leave() {
    final finished = widget.onFinished;
    if (finished == null) {
      _focus.unfocus();
    } else {
      finished();
    }
  }

  Future<void> _pickDate(DateTime date) async {
    final picked = await askForDate(context, date);
    if (picked == null) return;
    await _actions.setPageDate(
      widget.pageId,
      DateTime(picked.year, picked.month, picked.day, date.hour, date.minute),
    );
  }

  Future<void> _pickTime(DateTime date) async {
    final picked = await askForTime(context, TimeOfDay.fromDateTime(date));
    if (picked == null) return;
    await _actions.setPageDate(
      widget.pageId,
      DateTime(date.year, date.month, date.day, picked.hour, picked.minute),
    );
  }

  Future<void> _editTags() =>
      editPageTags(context, ref, pageId: widget.pageId, title: _title.text);

  @override
  Widget build(BuildContext context) {
    final page = _page;
    // Watched here, as the title is built, and not where the date's line
    // is laid out — after the build, where a change to them would never
    // reach it.
    _tagList =
        ref.watch(pageTagsProvider(widget.pageId)).value ?? const <String>[];
    _chats = ref.watch(chatCountsProvider).value?[widget.pageId] ?? 0;
    final date = page == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(page.createdAt);
    _title.terms = widget.highlight;

    // On the paper, so in the page's type rather than the interface's.
    final muted = RichTextStyles.paperType(context)
        .copyWith(fontSize: PageTitle.dateSize, color: RichTextStyles.inkMuted);
    return _ReportsHeight(
      onHeight: (height) => widget.onFramed?.call(
        PageTitle.frame.copyWith(
          height: math.max(PageTitle.frame.height, height),
        ),
      ),
      child: _titleAndDate(context, date, muted),
    );
  }

  Widget _titleAndDate(BuildContext context, DateTime? date, TextStyle muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: PageTitle.inset),
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            // Keys typed into the title are the title's: none of them reach
            // the page, where a letter picks a tool and Delete removes what
            // is selected. Editing keys are handled just below.
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                _leave();
                return KeyEventResult.handled;
              }
              return KeyEventResult.skipRemainingHandlers;
            },
            // Selected on the white paper as text in a box is, whatever the
            // interface's theme.
            child: DefaultTextEditingShortcuts(
              child: TextSelectionTheme(
                data: TextSelectionThemeData(
                  selectionColor: context.tones.paperSelection,
                ),
                child: TextField(
                  controller: _title,
                  focusNode: _focus,
                  // Over as many lines as it takes, but one line of text:
                  // Enter leaves it, and a line break pasted is a space.
                  maxLines: null,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.deny(
                      RegExp(r'[\r\n]+'),
                      replacementString: ' ',
                    ),
                  ],
                  style: PageTitle.styleOf(context),
                  cursorColor: context.tones.paperEmphasis,
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Title',
                    hintStyle: TextStyle(color: RichTextStyles.inkMuted),
                  ),
                  onChanged: _changed,
                  onSubmitted: (_) => _leave(),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: PageTitle.gap),
        if (date != null)
          // Transparent, so the pickers' buttons show their ink on the paper.
          Material(
            type: MaterialType.transparency,
            // One line, however many tags there are, and however large
            // the words: what is written on the page begins just beneath
            // the title, as it always has. The date and time come first,
            // the date cut short only where they alone do not fit; the
            // tags have what is left, and the + to change them is kept.
            child: TitleMark.before(
              colour: ref.watch(pageColourProvider(widget.pageId)),
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: <Widget>[
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: math.max(
                          0,
                          constraints.maxWidth - _plusRoom(muted),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Flexible(
                            child: _DateButton(
                              label: dayOf(date),
                              tooltip: 'Change the date',
                              style: muted,
                              onPressed: () => _pickDate(date),
                            ),
                          ),
                          const SizedBox(width: 12),
                          _DateButton(
                            label: timeOf(date),
                            tooltip: 'Change the time',
                            style: muted,
                            onPressed: () => _pickTime(date),
                          ),
                        ],
                      ),
                    ),
                    ..._tags(muted),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

extension on _PageTitleState {
  String get _plusLabel => _tagList.isEmpty ? '+ Tag' : '+';

  /// How much of the date's line the + that changes the tags takes, with
  /// the space before it, and a little of the tags: kept for them past the
  /// date and time, at any size of the words.
  double _plusRoom(TextStyle muted) {
    final label = TextPainter(
      text: TextSpan(
        text: _plusLabel,
        // Measured as the button sets it.
        style: DefaultTextStyle.of(context).style.merge(muted),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = label.width;
    label.dispose();
    // With tags, the gap before them and enough of them to see they are
    // there.
    final tags = _tagList.isEmpty ? 0 : 12 + 48;
    // The chats it was in, after them, whole.
    var chats = 0.0;
    if (_chats > 0) {
      final said = TextPainter(
        text: TextSpan(
          text: _chatsLabel,
          style: DefaultTextStyle.of(context).style.merge(muted),
        ),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      chats = said.width + _DateButton.padding.horizontal + 12;
      said.dispose();
    }
    return width + _DateButton.padding.horizontal + 6 + tags + chats + 1;
  }

  /// The page's tags, after its date and time on their line — as many as
  /// fit, the rest left off after an ellipsis — and a button to tag it,
  /// each opening the tags to change.
  List<Widget> _tags(TextStyle muted) {
    final tags = _tagList;
    return <Widget>[
      if (tags.isNotEmpty) ...<Widget>[
        const SizedBox(width: 12),
        Flexible(
          child: _DateButton(
            label: tags.map((tag) => '#$tag').join('  '),
            tooltip: 'Change the tags',
            style: muted.copyWith(color: PaperPalette.blue),
            onPressed: () => unawaited(_editTags()),
          ),
        ),
      ],
      const SizedBox(width: 6),
      _DateButton(
        label: _plusLabel,
        tooltip: tags.isEmpty ? 'Tag the page' : 'Change the tags',
        style: muted.copyWith(
          color: RichTextStyles.inkMuted.withValues(alpha: 0.6),
        ),
        onPressed: () => unawaited(_editTags()),
      ),
      if (_chats > 0) ...<Widget>[
        const SizedBox(width: 12),
        _DateButton(
          label: _chatsLabel,
          tooltip: 'The chats with agents that read, made or changed it',
          style: muted,
          onPressed: () => unawaited(_showChats()),
        ),
      ],
    ];
  }

  String get _chatsLabel => _chats == 1 ? 'in 1 chat' : 'in $_chats chats';

  /// The chats this page was in, to open one beside it.
  Future<void> _showChats() async {
    final chats = await ref.read(chatsAboutProvider(widget.pageId).future);
    if (!mounted || chats.isEmpty) return;
    await showCommandMenu(context, <List<MenuCommand>>[
      <MenuCommand>[
        for (final chat in chats)
          MenuCommand(chat.title, () {
            unawaited(ref.read(chatProvider.notifier).openChat(chat.id));
            ref.read(tabsProvider.notifier).showChat();
          }),
      ],
    ]);
  }
}

/// Lays [child] out as tall as it needs, at the width given, and tells
/// [onHeight] its height whenever it changes, after the frame: the title's
/// frame on the page follows, and until then what overruns it is painted.
class _ReportsHeight extends SingleChildRenderObjectWidget {
  const _ReportsHeight({required this.onHeight, required super.child});

  final ValueChanged<double> onHeight;

  @override
  _RenderReportsHeight createRenderObject(BuildContext context) =>
      _RenderReportsHeight(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderReportsHeight renderObject,
  ) {
    renderObject.onHeight = onHeight;
  }
}

class _RenderReportsHeight extends RenderProxyBox {
  _RenderReportsHeight(this.onHeight);

  ValueChanged<double> onHeight;

  /// The height last told, which a frame of the given height already is
  /// at first.
  double? _told;

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) return;
    child.layout(
      BoxConstraints.tightFor(width: size.width),
      parentUsesSize: true,
    );
    final height = child.size.height;
    _told ??= size.height;
    if (height == _told) return;
    _told = height;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (attached && height == _told) onHeight(height);
    });
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.tooltip,
    required this.style,
    required this.onPressed,
  });

  final String label;
  final String tooltip;
  final TextStyle style;
  final VoidCallback onPressed;

  /// Around its label.
  static const EdgeInsets padding = EdgeInsets.symmetric(
    horizontal: 2,
    vertical: 1,
  );

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    // Lit as things on the paper are, which is white in dark mode too.
    child: InkWell(
      onTap: onPressed,
      borderRadius: Corners.mark,
      hoverColor: RichTextStyles.paperHover,
      highlightColor: context.tones.paperEmphasis.withValues(alpha: 0.12),
      child: Padding(
        padding: padding,
        child: Text(
          label,
          style: style,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ),
  );
}

/// A title field that marks the words a search found, except while the
/// input method is composing.
class _MatchingController extends TextEditingController {
  SearchTerms? terms;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (terms == null || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    return TextSpan(
      style: style,
      children: <TextSpan>[markedText(text, terms, context.tones.paperMatch)],
    );
  }
}

/// [text] with the words of [terms] in it on [colour].
TextSpan markedText(String text, SearchTerms? terms, Color colour) {
  final found = TextStyle(backgroundColor: colour);
  final spans = <TextSpan>[];
  var at = 0;
  for (final match in terms?.matchesIn(text) ?? const <TextMatch>[]) {
    spans
      ..add(TextSpan(text: text.substring(at, match.start)))
      ..add(
        TextSpan(text: text.substring(match.start, match.end), style: found),
      );
    at = match.end;
  }
  if (spans.isEmpty) return TextSpan(text: text);
  return TextSpan(children: spans..add(TextSpan(text: text.substring(at))));
}

/// The stroke before a page's date: in the colour of the notebook it is in, as
/// the line under its tab is.
class TitleMark extends StatelessWidget {
  const TitleMark(this.colour, {super.key});

  /// Null while it is not known: then its room is empty.
  final Color? colour;

  static const Size _size = Size(28, 3.5);

  /// [child] after one.
  static Widget before({required Color? colour, required Widget child}) => Row(
    children: <Widget>[
      const SizedBox(width: PageTitle.inset),
      TitleMark(colour),
      const SizedBox(width: 8),
      Expanded(child: child),
    ],
  );

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: _size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: colour,
        borderRadius: BorderRadius.circular(_size.height / 2),
      ),
    ),
  );
}

/// A page's title and when it was made, as [PageTitle] shows them on the
/// paper, for the page printed: [date] the day and time, written out as
/// the title shows them.
class PrintedTitle extends StatelessWidget {
  const PrintedTitle({
    required this.title,
    required this.date,
    this.colour,
    this.found,
    super.key,
  });

  final String title;
  final List<String> date;

  /// Words marked in the title, as those searched for are on the page.
  final SearchTerms? found;

  /// The colour of its notebook.
  final Color? colour;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.only(left: PageTitle.inset),
        child: Text.rich(
          markedText(title, found, context.tones.paperMatch),
          style: PageTitle.styleOf(context),
        ),
      ),
      const SizedBox(height: PageTitle.gap),
      TitleMark.before(
        colour: colour,
        child: Wrap(
          spacing: 12,
          children: <Widget>[
            for (final part in date)
              Padding(
                // As much room round it as round the button it is on the page.
                padding: _DateButton.padding,
                child: Text(
                  part,
                  style: RichTextStyles.paperType(context).copyWith(
                    fontSize: PageTitle.dateSize,
                    color: RichTextStyles.inkMuted,
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
