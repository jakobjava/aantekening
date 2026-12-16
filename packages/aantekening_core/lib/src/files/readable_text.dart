/// The text of a file of a section, read without a program of its own:
/// for search, and for an agent to read (ADR 60).
library;

import 'dart:convert';

/// How much of a file's text is kept: as much as a long script holds.
const int readableTextLimit = 2 * 1024 * 1024;

/// Whether a file of [mimeType] is text [readableText] reads.
bool isReadableText(String mimeType) =>
    mimeType.startsWith('text/') ||
    const <String>{
      'application/json',
      'application/xhtml+xml',
      'application/x-tex',
      'application/xml',
      'image/svg+xml',
    }.contains(mimeType);

/// The words of [bytes], a file of [mimeType]: a page of HTML without its
/// markup, scripts and styles; Markdown, LaTeX and plain text as they are.
/// Null for a file that is not text — a PDF's text is read by a PDF
/// engine, which the app and `aantekening-mcp` have.
String? readableText(List<int> bytes, String mimeType) {
  if (!isReadableText(mimeType)) return null;
  var text = utf8.decode(
    bytes.length > readableTextLimit * 2
        ? bytes.sublist(0, readableTextLimit * 2)
        : bytes,
    allowMalformed: true,
  );
  if (mimeType == 'text/html' || mimeType == 'application/xhtml+xml') {
    text = htmlText(text);
  }
  text = text.trim();
  return text.length > readableTextLimit
      ? text.substring(0, readableTextLimit)
      : text;
}

/// The words of [html]: what a browser shows of it, a line to each block,
/// without scripts, styles, comments or markup.
String htmlText(String html) {
  var text = html
      .replaceAll(_unseen, ' ')
      .replaceAll(_comment, ' ')
      .replaceAll(_blockEnd, '\n')
      .replaceAll(_tag, '');
  text = text.replaceAllMapped(_entity, (match) {
    final name = match[1]!;
    if (name.startsWith('#x') || name.startsWith('#X')) {
      final code = int.tryParse(name.substring(2), radix: 16);
      return code == null || code > 0x10FFFF
          ? match[0]!
          : String.fromCharCode(code);
    }
    if (name.startsWith('#')) {
      final code = int.tryParse(name.substring(1));
      return code == null || code > 0x10FFFF
          ? match[0]!
          : String.fromCharCode(code);
    }
    return _entities[name] ?? match[0]!;
  });
  return <String>[
    for (final line in text.split('\n'))
      if (line.replaceAll(_spaces, ' ').trim() case final kept
          when kept.isNotEmpty)
        kept,
  ].join('\n');
}

final RegExp _unseen = RegExp(
  r'<(script|style|head|template|noscript)\b[^>]*>[\s\S]*?</\1\s*>',
  caseSensitive: false,
);
final RegExp _comment = RegExp(r'<!--[\s\S]*?-->');
final RegExp _blockEnd = RegExp(
  r'<br\s*/?>|</(p|div|h[1-6]|li|tr|section|article|header|footer|pre|'
  r'blockquote|table|ul|ol|dt|dd|figcaption)\s*>',
  caseSensitive: false,
);
final RegExp _tag = RegExp('<[^>]*>');
final RegExp _entity = RegExp(
  '&(#[0-9]{1,7}|#[xX][0-9a-fA-F]{1,6}|[a-zA-Z]+);',
);
final RegExp _spaces = RegExp('[ \t\r\f\u00A0]+');

const Map<String, String> _entities = <String, String>{
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
  'auml': 'ä',
  'ouml': 'ö',
  'uuml': 'ü',
  'Auml': 'Ä',
  'Ouml': 'Ö',
  'Uuml': 'Ü',
  'szlig': 'ß',
  'eacute': 'é',
  'egrave': 'è',
  'euro': '€',
  'times': '×',
  'middot': '·',
  'laquo': '«',
  'raquo': '»',
  'bdquo': '„',
  'ldquo': '“',
  'rdquo': '”',
  'lsquo': '‘',
  'rsquo': '’',
};
