/// The folder a test keeps its files in, deleted when it is over.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Deletes [folder], which must have no file in it still open.
///
/// Windows deletes no file that is open, and a test that ends while a picture
/// is being read leaves it so for good: the clock of the test, which the
/// reading goes on by, stands still by then. Elsewhere nobody would notice, so
/// on Linux, which can say what is open, the test fails here.
void deleteTestFolder(Directory folder) {
  if (!folder.existsSync()) return;
  final open = <String>[
    if (Platform.isLinux)
      for (final file in Directory('/proc/self/fd').listSync())
        if (_goesTo(file.path) case final path?
            when path.startsWith('${folder.path}/'))
          path,
  ];
  folder.deleteSync(recursive: true);
  expect(open, isEmpty, reason: 'still open as the test ended');
}

/// What the open file [link] is, or null if it was closed meanwhile.
String? _goesTo(String link) {
  try {
    return Link(link).targetSync();
  } on FileSystemException {
    return null;
  }
}
