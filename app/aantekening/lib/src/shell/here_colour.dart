/// Which colour where one is has: its notebook's (`look/here.dart`).
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../look/here.dart';
import '../look/palette.dart';
import '../look/thing_icons.dart';
import '../providers.dart';

/// The colour of the notebook the tab showing is in, or blue while it is in
/// none.
final hereColourProvider = Provider<Color>(
  (ref) => Here.seen(
    _colourOf(ref, ref.watch(selectedNotebookProvider)) ?? Palette.blue,
  ),
);

/// The colour of the notebook the page [pageId] is in, once that is known.
final pageColourProvider = Provider.autoDispose.family<Color?, String>((
  ref,
  pageId,
) {
  final page = ref.watch(pageProvider(pageId)).value;
  if (page == null) return null;
  final section = ref.watch(sectionProvider(page.sectionId)).value;
  return _colourOf(ref, section?.notebookId);
});

Color? _colourOf(Ref ref, String? notebookId) {
  if (notebookId == null) return null;
  final notebook = ref
      .watch(notebooksProvider)
      .value
      ?.where((notebook) => notebook.id == notebookId)
      .firstOrNull;
  return notebook == null ? null : notebookColour(notebook);
}
