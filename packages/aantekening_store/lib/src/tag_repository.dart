/// The tags pages are given: a page's own, every one there is, and the
/// pages each is on.
library;

import 'package:aantekening_core/aantekening_core.dart';

import 'database.dart';
import 'row_read.dart';

/// A tag, and how many pages that are not in the bin have it.
typedef TagCount = ({String name, int pages});

/// Tags pages, and finds pages by their tags.
///
/// A tag is a word or a few, given to a page as a property of it — beside
/// its title and its date, not in its text — and kept in the page's file
/// in the notes folder (`tags`), so it goes wherever the page goes. Tags
/// are told apart without regard to case: a page tagged "Exam" where
/// "exam" is a tag already is tagged "exam".
///
/// A page's tags changed is written to its file as its contents are, but
/// is no change to the page: when it was last changed stays as it was.
class TagRepository {
  TagRepository(this._db);

  final AantekeningDatabase _db;

  /// [typed] as a tag: without the `#` it may be typed with, its spaces
  /// collapsed; null if nothing is left.
  static String? normalize(String typed) {
    final name = typed
        .trim()
        .replaceFirst(RegExp('^#+'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    return name.isEmpty ? null : name;
  }

  /// The tags of page [pageId], by name.
  Future<List<String>> tagsOf(String pageId) async => _sorted(<String>[
    for (final row in _db.select(
      'SELECT t.name AS name FROM tags t '
      'JOIN page_tags pt ON pt.tag_id = t.id WHERE pt.page_id = ?',
      <Object?>[pageId],
    ))
      str(row, 'name'),
  ]);

  /// Every tag on a page that is not in the bin, by name, with how many
  /// such pages have it. Tags differing only in case, from two computers,
  /// are counted as one, by the spelling most pages have.
  Future<List<TagCount>> listTags() async {
    final spellings = <String, Map<String, int>>{};
    for (final row in _db.select(
      'SELECT t.name AS name, COUNT(*) AS pages FROM tags t '
      'JOIN page_tags pt ON pt.tag_id = t.id '
      'JOIN pages p ON p.id = pt.page_id '
      'JOIN sections s ON s.id = p.section_id '
      'JOIN notebooks n ON n.id = s.notebook_id '
      'WHERE p.deleted_at IS NULL AND s.deleted_at IS NULL '
      'AND n.deleted_at IS NULL '
      'GROUP BY t.id',
    )) {
      final name = str(row, 'name');
      (spellings[_key(name)] ??= <String, int>{})[name] = integer(row, 'pages');
    }
    final tags = <TagCount>[
      for (final counts in spellings.values)
        (
          name: counts.entries
              .reduce((most, each) => each.value > most.value ? each : most)
              .key,
          pages: counts.values.fold(0, (sum, each) => sum + each),
        ),
    ];
    return tags..sort((a, b) => _compare(a.name, b.name));
  }

  /// The tags of every page that has any, by the page's id.
  Future<Map<String, List<String>>> tagsByPage() async {
    final tags = <String, List<String>>{};
    for (final row in _db.select(
      'SELECT pt.page_id AS page, t.name AS name FROM page_tags pt '
      'JOIN tags t ON t.id = pt.tag_id',
    )) {
      (tags[str(row, 'page')] ??= <String>[]).add(str(row, 'name'));
    }
    return <String, List<String>>{
      for (final MapEntry(:key, :value) in tags.entries) key: _sorted(value),
    };
  }

  /// Gives page [pageId] the tags [names], and no others: each as
  /// [normalize] has it, spelled as the tag there is already, told apart
  /// without regard to case.
  Future<void> setTags(String pageId, Iterable<String> names) async {
    _db.transaction(() {
      final wanted = <String, String>{};
      for (final typed in names) {
        final name = normalize(typed);
        if (name != null) wanted.putIfAbsent(_key(name), () => name);
      }
      final had = <String, String>{
        for (final row in _db.select(
          'SELECT t.id AS id, t.name AS name FROM tags t '
          'JOIN page_tags pt ON pt.tag_id = t.id WHERE pt.page_id = ?',
          <Object?>[pageId],
        ))
          str(row, 'id'): str(row, 'name'),
      };
      // Only what changes is written, so the page goes to the notes folder
      // only if its tags did change.
      for (final MapEntry(key: id, value: name) in had.entries) {
        if (wanted.remove(_key(name)) == null) {
          _db.run(
            'DELETE FROM page_tags WHERE page_id = ? AND tag_id = ?',
            <Object?>[pageId, id],
          );
        }
      }
      for (final name in wanted.values) {
        _db.run(
          'INSERT INTO page_tags (page_id, tag_id) VALUES (?, ?)',
          <Object?>[pageId, _tagId(name)],
        );
      }
      _forgetUnused();
    });
  }

  /// Calls the tag [from] [to] on every page that has it, the bin's too;
  /// where [to] is a tag already, the two become one.
  Future<void> renameTag(String from, String to) async {
    final name = normalize(to);
    if (name == null) return;
    _db.transaction(() {
      final old = _idsNamed(from);
      if (old.isEmpty) return;
      // Only its case changed: spelled anew, as a tag of its own, so that
      // the rows of its pages change and their files are written again.
      final target = _key(name) == _key(from)
          ? _exactly(name) ?? _made(name)
          : _tagId(name);
      for (final id in old) {
        if (id == target) continue;
        _db
          ..run(
            'INSERT OR IGNORE INTO page_tags (page_id, tag_id) '
            'SELECT page_id, ? FROM page_tags WHERE tag_id = ?',
            <Object?>[target, id],
          )
          ..run('DELETE FROM page_tags WHERE tag_id = ?', <Object?>[id]);
      }
      _forgetUnused();
    });
  }

  /// Takes the tag [name] off every page that has it, the bin's too.
  Future<void> removeTag(String name) async {
    _db.transaction(() {
      for (final id in _idsNamed(name)) {
        _db.run('DELETE FROM page_tags WHERE tag_id = ?', <Object?>[id]);
      }
      _forgetUnused();
    });
  }

  /// The id of the tag [name], told apart without regard to case, made if
  /// there is none.
  String _tagId(String name) => _idsNamed(name).firstOrNull ?? _made(name);

  /// The ids of the tags named [name] in any case, the oldest first.
  ///
  /// Compared here rather than by SQLite's `NOCASE`, which knows the case
  /// of ASCII letters only: "Übung" is "übung" too. There are no more tags
  /// than a person makes, so all of them are read.
  List<String> _idsNamed(String name) {
    final key = _key(name);
    return <String>[
      for (final row in _db.select('SELECT id, name FROM tags ORDER BY id'))
        if (_key(str(row, 'name')) == key) str(row, 'id'),
    ];
  }

  /// The id of the tag spelled exactly [name], if there is one.
  String? _exactly(String name) {
    final there = _db.select('SELECT id FROM tags WHERE name = ?', <Object?>[
      name,
    ]);
    return there.isEmpty ? null : str(there.first, 'id');
  }

  /// Makes the tag [name], giving its id.
  String _made(String name) {
    final id = Ulid.generate();
    _db.run('INSERT INTO tags (id, name) VALUES (?, ?)', <Object?>[id, name]);
    return id;
  }

  /// Lets go of the tags no page has.
  void _forgetUnused() => _db.run(
    'DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM page_tags)',
  );

  static String _key(String name) => name.toLowerCase();

  static int _compare(String a, String b) {
    final byKey = _key(a).compareTo(_key(b));
    return byKey != 0 ? byKey : a.compareTo(b);
  }

  static List<String> _sorted(List<String> names) => names..sort(_compare);
}
