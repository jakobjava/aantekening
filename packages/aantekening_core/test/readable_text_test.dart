import 'dart:convert';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:test/test.dart';

void main() {
  test('a page of HTML is read as a browser shows it', () {
    const html = '''
<!doctype html><html><head><title>T</title><style>p{color:red}</style>
<script>var x = "<p>not this</p>";</script></head>
<body><h1>Integrale &amp; Ableitungen</h1><!-- a note -->
<p>Die   Substitution:<br>f&#x27;(x) &nbsp;dx</p><ul><li>eins</li><li>zwei</li></ul>
</body></html>''';
    expect(
      readableText(utf8.encode(html), 'text/html'),
      "Integrale & Ableitungen\nDie Substitution:\nf'(x) dx\neins\nzwei",
    );
  });

  test('Markdown and LaTeX are read as they are; a PDF is not here', () {
    expect(
      readableText(utf8.encode('# Title\n\$x^2\$'), 'text/markdown'),
      '# Title\n\$x^2\$',
    );
    expect(
      readableText(utf8.encode(r'\section{A}'), 'application/x-tex'),
      r'\section{A}',
    );
    expect(
      readableText(<int>[0x25, 0x50, 0x44, 0x46], 'application/pdf'),
      isNull,
    );
  });

  test('the media type of a file of text is known by its name', () {
    expect(mimeTypeOfName('Lernskript.HTML'), 'text/html');
    expect(mimeTypeOfName('notes.md'), 'text/markdown');
    expect(mimeTypeOfName('a.tex'), 'application/x-tex');
  });
}
