/// The sections unfolded in the contents of a notebook, on a phone.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import '../providers.dart';
import '../shell/tree_rows.dart';

/// The sections unfolded, remembered between sessions.
final unfoldedSectionsProvider = NotifierProvider<RememberedRows, Set<String>>(
  () => RememberedRows('library.unfolded'),
);

/// Unfolds [sectionId], and the sections it lies in, for it to be seen.
Future<void> unfoldTo(
  T Function<T>(ProviderListenable<T> provider) read,
  String notebookId,
  String sectionId,
) async {
  final unfolded = read(unfoldedSectionsProvider.notifier)
    ..add(<String>[sectionId]);
  final sections = await read(sectionTreeProvider(notebookId).future);
  unfolded.add(sections.ancestorsOf(sectionId));
}
