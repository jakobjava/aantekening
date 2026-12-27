/// What a list can hold, as told by its icon: a notebook, a section, a
/// page, a chat, or a file of some kind.
library;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:path/path.dart' as p;

/// What a list has an icon for.
enum Thing {
  notebook,
  section,
  page,
  chat,
  pdf,
  markdown,
  latex,
  web,
  document,
  spreadsheet,
  slides,
  picture,
  sound,
  film,
  archive,
  otherFile;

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
