/// Storage: the notes folder, and the SQLite index that makes finding and
/// searching in it instant.
///
/// The notes are files in a folder — one for each notebook, section and
/// page, gzipped JSON for pages — and the organisational tree, page bodies
/// and derived indexes are kept in one SQLite database beside the app, so
/// that navigation and search are index lookups rather than directory walks.
library;

// The files of the notes folder are read and written by more than the
// store, and defined beside the page format; the store's callers still
// find them here.
export 'package:aantekening_core/aantekening_core.dart'
    show
        ChatFile,
        EntityFile,
        EntityKind,
        FileFile,
        NotebookFile,
        PageFile,
        SectionFile,
        Tombstone,
        pageCompression;

export 'src/archive_export.dart';
export 'src/asset_store.dart';
export 'src/backups.dart';
export 'src/bin_repository.dart';
export 'src/chat_repository.dart';
export 'src/database.dart';
export 'src/draft_storing.dart';
export 'src/file_repository.dart';
export 'src/files/folder_mirror.dart';
export 'src/files/notes_folder.dart';
export 'src/fts_query.dart';
export 'src/library_repository.dart';
export 'src/page_repository.dart' show BodyEncoding, PageRepository;
export 'src/rescue.dart';
export 'src/schema.dart';
export 'src/search_repository.dart';
export 'src/store.dart';
export 'src/tag_repository.dart';
