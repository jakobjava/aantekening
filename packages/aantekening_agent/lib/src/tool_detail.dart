/// What a tool is called on, read from its input, whichever agent calls it.
library;

/// The keys of a tool's input that say what it acts on, the first given
/// first: the file, the command, the search.
const List<String> _telling = <String>[
  'file_path',
  'filePath',
  'path',
  'notebook_path',
  'command',
  'pattern',
  'query',
  'url',
  'description',
  'code',
];

/// What [input] says a tool acts on, in one line; null if it says nothing
/// that fits on one.
String? toolDetail(Object? input) {
  if (input is! Map) return null;
  for (final key in _telling) {
    final value = input[key];
    if (value is String && value.trim().isNotEmpty) return oneLine(value);
  }
  return null;
}

/// [text] as one line, no longer than [most] characters.
String oneLine(String text, {int most = 160}) {
  final line = text.trim().replaceAll(RegExp(r'\s+'), ' ');
  return line.length <= most ? line : '${line.substring(0, most - 1)}…';
}
