/// An agent's answer set as it reads: its Markdown, and its formulas
/// typeset.
library;

import 'dart:async';

import 'package:aantekening_core/aantekening_core.dart' show MathMode;
import 'package:aantekening_math/aantekening_math.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:url_launcher/url_launcher.dart';

import '../look/chalk.dart';
import '../look/controls.dart';
import '../look/tones.dart';

/// [text], Markdown with formulas in LaTeX — `$…$` and `\(…\)` within a
/// line, `$$…$$` and `\[…\]` on lines of their own — set: headings, lists,
/// quotations, code, tables, links.
///
/// It is read again only when it changes, as it does while it is written.
class ChatMarkdown extends StatefulWidget {
  const ChatMarkdown(this.text, {super.key});

  final String text;

  /// [markdown] read.
  static List<md.Node> read(String markdown) => md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    blockSyntaxes: <md.BlockSyntax>[_DisplayMath()],
    inlineSyntaxes: <md.InlineSyntax>[_Math(), _BracketMath()],
    encodeHtml: false,
  ).parse(markdown);

  @override
  State<ChatMarkdown> createState() => _ChatMarkdownState();
}

class _ChatMarkdownState extends State<ChatMarkdown> {
  late List<md.Node> _nodes = ChatMarkdown.read(widget.text);

  /// What follows the links, let go of as they are set again.
  final List<GestureRecognizer> _links = <GestureRecognizer>[];

  @override
  void didUpdateWidget(ChatMarkdown old) {
    super.didUpdateWidget(old);
    if (widget.text != old.text) _nodes = ChatMarkdown.read(widget.text);
  }

  @override
  void dispose() {
    _letGoOfLinks();
    super.dispose();
  }

  void _letGoOfLinks() {
    for (final link in _links) {
      link.dispose();
    }
    _links.clear();
  }

  @override
  Widget build(BuildContext context) {
    _letGoOfLinks();
    final base = DefaultTextStyle.of(context).style;
    final setter = _Setter(context.tones, base, _links);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: setter.blocks(_nodes),
    );
  }
}

/// Sets Markdown's nodes as widgets, in [base].
class _Setter {
  _Setter(this.tones, this.base, this.links);

  final Tones tones;
  final TextStyle base;
  final List<GestureRecognizer> links;

  static const Set<String> _blockTags = <String>{
    'p',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'ul',
    'ol',
    'pre',
    'blockquote',
    'hr',
    'table',
    'displaymath',
  };

  static bool _isBlock(md.Node node) =>
      node is md.Element && _blockTags.contains(node.tag);

  /// [nodes], one under another, a little apart.
  List<Widget> blocks(List<md.Node> nodes) {
    final out = <Widget>[];
    // What is not a block — the text of a list item close to its marker —
    // is set together, as one paragraph.
    final inline = <md.Node>[];
    void flush() {
      if (inline.isEmpty) return;
      out.add(_rich(List<md.Node>.of(inline), base));
      inline.clear();
    }

    for (final node in nodes) {
      if (_isBlock(node)) {
        flush();
        out.add(_block(node as md.Element));
      } else {
        inline.add(node);
      }
    }
    flush();
    return <Widget>[
      for (final (index, block) in out.indexed)
        Padding(
          padding: EdgeInsets.only(top: index == 0 ? 0 : 8),
          child: block,
        ),
    ];
  }

  Widget _block(md.Element element) {
    final children = element.children ?? const <md.Node>[];
    switch (element.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final level = int.parse(element.tag.substring(1));
        return Padding(
          padding: EdgeInsets.only(top: level <= 2 ? 6 : 2),
          child: _rich(
            children,
            base.copyWith(
              fontSize: switch (level) {
                1 => 24,
                2 => 20,
                _ => base.fontSize,
              },
              fontWeight: level <= 2 ? FontWeight.w400 : FontWeight.w600,
            ),
          ),
        );
      case 'displaymath':
        return _formula(element.textContent);
      case 'pre':
        return _code(element.textContent);
      case 'blockquote':
        return Callout(
          colour: tones.strongLine,
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: blocks(children),
          ),
        );
      case 'ul' || 'ol':
        return _list(element);
      case 'hr':
        return Divider(height: 12, thickness: 1, color: tones.line);
      case 'table':
        return _table(element);
      default:
        return _rich(children, base);
    }
  }

  Widget _formula(String latex) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: MathView(
        source: latex.trim(),
        mode: MathMode.latex,
        textStyle: base.copyWith(
          fontSize: (base.fontSize ?? Lettering.body) * 1.1,
        ),
      ),
    ),
  );

  Widget _code(String code) => Container(
    decoration: BoxDecoration(
      color: tones.text.withValues(alpha: 0.05),
      borderRadius: BorderRadius.zero,
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Text(
        code.endsWith('\n') ? code.substring(0, code.length - 1) : code,
        style: base.copyWith(
          fontFamily: Lettering.mono,
          fontSize: (base.fontSize ?? Lettering.body) * 0.9,
          height: 1.4,
        ),
      ),
    ),
  );

  Widget _list(md.Element list) {
    final ordered = list.tag == 'ol';
    var number = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final items = <Widget>[];
    for (final item in list.children ?? const <md.Node>[]) {
      if (item is! md.Element) continue;
      final marker = ordered ? '${number++}.' : '•';
      items.add(
        Padding(
          padding: EdgeInsets.only(top: items.isEmpty ? 0 : 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: ordered ? 24 : 16,
                child: Text(marker, style: base.copyWith(color: tones.muted)),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: blocks(item.children ?? const <md.Node>[]),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: items,
    );
  }

  Widget _table(md.Element table) {
    final rows = <TableRow>[];
    var columns = 0;
    void addRows(md.Element part, {required bool head}) {
      for (final row in part.children ?? const <md.Node>[]) {
        if (row is! md.Element || row.tag != 'tr') continue;
        final cells = <Widget>[
          for (final cell in row.children ?? const <md.Node>[])
            if (cell is md.Element)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: _rich(
                  cell.children ?? const <md.Node>[],
                  head ? base.copyWith(fontWeight: FontWeight.w700) : base,
                ),
              ),
        ];
        if (cells.length > columns) columns = cells.length;
        rows.add(TableRow(children: cells));
      }
    }

    for (final part in table.children ?? const <md.Node>[]) {
      if (part is md.Element) addRows(part, head: part.tag == 'thead');
    }
    // A row short of cells is filled out, as a table must be.
    final even = <TableRow>[
      for (final row in rows)
        TableRow(
          children: <Widget>[
            ...row.children,
            for (var i = row.children.length; i < columns; i++)
              const SizedBox.shrink(),
          ],
        ),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: tones.line),
        children: even,
      ),
    );
  }

  Widget _rich(List<md.Node> nodes, TextStyle style) =>
      Text.rich(TextSpan(style: style, children: spans(nodes, style)));

  /// [nodes], inline, in [style].
  List<InlineSpan> spans(List<md.Node> nodes, TextStyle style) => <InlineSpan>[
    for (final node in nodes) ?_span(node, style),
  ];

  InlineSpan? _span(md.Node node, TextStyle style) {
    if (node is md.Text) return TextSpan(text: node.text);
    if (node is! md.Element) return null;
    final children = node.children ?? const <md.Node>[];
    TextSpan styled(TextStyle more) {
      final merged = style.merge(more);
      return TextSpan(style: more, children: spans(children, merged));
    }

    return switch (node.tag) {
      'strong' => styled(const TextStyle(fontWeight: FontWeight.w700)),
      'em' => styled(const TextStyle(fontStyle: FontStyle.italic)),
      'del' => styled(const TextStyle(decoration: TextDecoration.lineThrough)),
      'code' => TextSpan(
        text: node.textContent,
        style: TextStyle(
          fontFamily: Lettering.mono,
          fontSize: (style.fontSize ?? Lettering.body) * 0.9,
          backgroundColor: tones.text.withValues(alpha: 0.07),
        ),
      ),
      'a' => _link(node, style),
      'math' || 'displaymath' => WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: MathView(
          source: node.textContent.trim(),
          mode: MathMode.latex,
          displayStyle: node.tag == 'displaymath',
          textStyle: style,
        ),
      ),
      'br' => const TextSpan(text: '\n'),
      'img' => TextSpan(text: node.attributes['alt'] ?? ''),
      'input' => TextSpan(
        text: node.attributes.containsKey('checked') ? '☑ ' : '☐ ',
      ),
      _ => TextSpan(children: spans(children, style)),
    };
  }

  InlineSpan _link(md.Element link, TextStyle style) {
    final target = Uri.tryParse(link.attributes['href'] ?? '');
    final follows = target != null && target.hasScheme
        ? (TapGestureRecognizer()
            ..onTap = () => unawaited(
              launchUrl(target, mode: LaunchMode.externalApplication),
            ))
        : null;
    if (follows != null) links.add(follows);
    final more = TextStyle(
      color: tones.emphasis,
      decoration: TextDecoration.underline,
      decorationColor: tones.emphasis.withValues(alpha: 0.5),
    );
    return TextSpan(
      style: more,
      recognizer: follows,
      mouseCursor: follows == null ? null : SystemMouseCursors.click,
      children: spans(link.children ?? const <md.Node>[], style.merge(more)),
    );
  }
}

/// A formula on lines of its own: `$$…$$` or `\[…\]`, on one line or
/// over several.
class _DisplayMath extends md.BlockSyntax {
  @override
  RegExp get pattern => RegExp(r'^ {0,3}(\$\$|\\\[)');

  @override
  md.Node parse(md.BlockParser parser) {
    final first = parser.current.content.trimLeft();
    final open = first.startsWith(r'$$') ? r'$$' : r'\[';
    final close = open == r'$$' ? r'$$' : r'\]';
    final latex = StringBuffer();
    var line = first.substring(open.length);
    while (true) {
      final end = line.indexOf(close);
      if (end >= 0) {
        latex.write(line.substring(0, end));
        parser.advance();
        break;
      }
      latex.writeln(line);
      parser.advance();
      if (parser.isDone) break;
      line = parser.current.content;
    }
    return md.Element.text('displaymath', latex.toString().trim());
  }
}

/// A formula within a line: `$…$`, not begun or ended by a space — so a
/// price is not one — or `$$…$$`.
class _Math extends md.InlineSyntax {
  _Math()
    : super(
        r'\$\$([^$]+?)\$\$|\$(?![\s$])([^$\n]+?)(?<!\s)\$',
        startCharacter: 0x24,
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final display = match[1];
    parser.addNode(
      md.Element.text(
        display != null ? 'displaymath' : 'math',
        display ?? match[2]!,
      ),
    );
    return true;
  }
}

/// A formula within a line, as `\(…\)`.
class _BracketMath extends md.InlineSyntax {
  _BracketMath() : super(r'\\\((.+?)\\\)', startCharacter: 0x5C);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.text('math', match[1]!));
    return true;
  }
}
