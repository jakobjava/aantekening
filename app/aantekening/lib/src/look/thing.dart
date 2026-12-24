/// What a list can hold, as told by its icon: a notebook, a section, a
/// page, a chat, or a file of some kind.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:path/path.dart' as p;

/// What a list has an icon for, and what it is called in the theme.
enum Thing {
  notebook('places', 'folder-notes'),
  section('places', 'folder'),
  page('mimetypes', 'text-x-generic'),
  chat('apps', 'internet-chat'),
  pdf('mimetypes', 'application-pdf'),
  markdown('mimetypes', 'text-markdown'),
  latex('mimetypes', 'text-x-tex'),
  web('mimetypes', 'text-html'),
  document('mimetypes', 'x-office-document'),
  spreadsheet('mimetypes', 'x-office-spreadsheet'),
  slides('mimetypes', 'x-office-presentation'),
  picture('mimetypes', 'image-x-generic'),
  sound('mimetypes', 'audio-x-generic'),
  film('mimetypes', 'video-x-generic'),
  archive('mimetypes', 'package-x-generic'),
  otherFile('mimetypes', 'application-octet-stream');

  const Thing(this.folder, this.icon);

  /// The folder of the theme it is in.
  final String folder;
  final String icon;

  /// What [node] is: a file by its kind.
  static Thing of(TreeNode node) => switch (node) {
    Notebook() => notebook,
    Section() => section,
    FileRef() => ofFile(node.title, node.mimeType),
    _ => page,
  };

  /// What a file called [name] is, by its extension, or else by the kind it
  /// was kept as.
  static Thing ofFile(String name, [String mimeType = '']) =>
      switch (p.extension(name).toLowerCase()) {
        '.pdf' => pdf,
        '.md' || '.markdown' => markdown,
        '.tex' || '.bib' || '.sty' || '.cls' => latex,
        '.html' || '.htm' => web,
        '.doc' || '.docx' || '.odt' || '.rtf' => document,
        '.xls' || '.xlsx' || '.ods' || '.csv' => spreadsheet,
        '.ppt' || '.pptx' || '.odp' => slides,
        '.zip' || '.tar' || '.gz' || '.7z' || '.xz' || '.zst' => archive,
        '.txt' => page,
        _ => switch (mimeType.split('/')) {
          ['image', _] => picture,
          ['audio', _] => sound,
          ['video', _] => film,
          ['text', _] => page,
          _ => otherFile,
        },
      };
}
