import 'package:aantekening/src/library/library_contents.dart';
import 'package:aantekening/src/library/library_rows.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _now = DateTime(2026, 12, 17, 15);

PageRef _page(String id, String sectionId, {DateTime? at}) => PageRef(
  id: id,
  sectionId: sectionId,
  title: id,
  position: 0,
  createdAt: (at ?? _now).millisecondsSinceEpoch,
  updatedAt: (at ?? _now).millisecondsSinceEpoch,
);

Section _section(String id) => Section(
  id: id,
  notebookId: 'n',
  title: id,
  position: 0,
  createdAt: 0,
  updatedAt: 0,
);

ChatRef _chat(String id, ChatNotes notes) => ChatRef(
  id: id,
  agent: 'claudeCode',
  title: id,
  createdAt: _now.millisecondsSinceEpoch,
  updatedAt: _now.millisecondsSinceEpoch,
  notes: notes,
);

/// A notebook of two sections: Lectures, with two pages and a chat that
/// read one and changed the other, and Exercises, with one page.
NotebookContents _contents() {
  final chat = _chat(
    'Checking sheet 8',
    const ChatNotes(read: <String>['Lecture 1'], edited: <String>['Lecture 2']),
  );
  return NotebookContents(
    notebook: const Notebook(
      id: 'n',
      title: 'Linear algebra',
      position: 0,
      createdAt: 0,
      updatedAt: 0,
    ),
    sections: <SectionContents>[
      SectionContents(
        section: _section('Lectures'),
        depth: 0,
        pages: <({PageRef page, int depth})>[
          (page: _page('Lecture 1', 'Lectures'), depth: 0),
          (page: _page('Lecture 2', 'Lectures'), depth: 0),
        ],
        files: const <FileRef>[],
        chats: <ChatWork>[
          ChatWork.within(chat, <String>{'Lectures', 'Lecture 1', 'Lecture 2'}),
        ],
      ),
      SectionContents(
        section: _section('Exercises'),
        depth: 0,
        pages: <({PageRef page, int depth})>[
          (page: _page('Sheet 8', 'Exercises'), depth: 0),
        ],
        files: const <FileRef>[],
        chats: const <ChatWork>[],
      ),
    ],
    wholeNotebookChats: <ChatWork>[
      ChatWork(_chat('Which topics come up', ChatNotes.none), given: 1),
    ],
  );
}

void main() {
  group('the contents of a notebook', () {
    List<String> titles(List<LibraryRow> rows) => <String>[
      for (final row in rows) row.title,
    ];

    test('show what an unfolded section holds', () {
      final rows = notebookRows(
        _contents(),
        unfolded: <String>{'Lectures'},
        now: _now,
      );
      expect(titles(rows), <String>[
        'Lectures',
        'Lecture 1',
        'Lecture 2',
        'Checking sheet 8',
        'Exercises',
        'Chats about the whole notebook',
        'Which topics come up',
      ]);
      final lectures = rows[0];
      expect(lectures.detail, '2');
      expect(lectures.unfolded, isTrue);
      expect(rows[4].unfolded, isFalse);
      expect(rows[3].mark, 'read 1 · changed 1');
      expect(rows[6].mark, 'asked about it');
      expect(rows[5].selectable, isFalse, reason: 'a head');
      expect(rows[1].detail, 'today');
      expect(
        rows[1].depth,
        lectures.depth + 1,
        reason: 'it lies in its section',
      );
    });

    test('count with what lies in the sections in one, and nothing there is '
        'none of', () {
      SectionContents holding(String title, int depth, List<String> pages) =>
          SectionContents(
            section: _section(title),
            depth: depth,
            pages: <({PageRef page, int depth})>[
              for (final page in pages) (page: _page(page, title), depth: 0),
            ],
            files: const <FileRef>[],
            chats: const <ChatWork>[],
          );
      final contents = NotebookContents(
        notebook: _contents().notebook,
        sections: <SectionContents>[
          holding('Waves', 0, <String>['Travelling waves']),
          holding('Standing waves', 1, <String>['Strings', 'Harmonics']),
          holding('Forces', 0, <String>['Friction']),
          holding('Energy', 0, <String>[]),
        ],
        wholeNotebookChats: const <ChatWork>[],
      );
      final rows = notebookRows(
        contents,
        unfolded: <String>{'Waves'},
        now: _now,
      );
      expect(
        <String, String>{
          for (final row in rows)
            if (row.kind == LibraryRowKind.section) row.title: row.detail,
        },
        <String, String>{
          'Waves': '3',
          'Standing waves': '2',
          'Forces': '1',
          'Energy': '',
        },
      );
      expect(contents.counts.words, '4 pages');
      expect(const Counts(files: 1, chats: 2).words, '1 file, 2 chats');
      // A section in a section is set in under it, like its pages.
      final depths = <String, int>{
        for (final row in rows) row.title: row.depth,
      };
      expect(depths['Standing waves'], depths['Waves']! + 1);
      expect(depths['Travelling waves'], depths['Waves']! + 1);
    });

    test('fold a section with the sections in it, which has a chevron even '
        'with nothing else in it', () {
      SectionContents holding(String title, int depth, List<String> pages) =>
          SectionContents(
            section: _section(title),
            depth: depth,
            pages: <({PageRef page, int depth})>[
              for (final page in pages) (page: _page(page, title), depth: 0),
            ],
            files: const <FileRef>[],
            chats: const <ChatWork>[],
          );
      final contents = NotebookContents(
        notebook: _contents().notebook,
        sections: <SectionContents>[
          holding('Sky', 0, <String>[]),
          holding('Sun', 1, <String>['Fusion']),
          holding('Spots', 2, <String>['Cycle']),
          holding('Moon', 0, <String>['Tides']),
          holding('Empty', 0, <String>[]),
        ],
        wholeNotebookChats: const <ChatWork>[],
      );
      List<LibraryRow> rows(Set<String> unfolded) =>
          notebookRows(contents, unfolded: unfolded, now: _now);

      final folded = rows(<String>{'Sun'});
      expect(titles(folded), <String>['Sky', 'Moon', 'Empty']);
      expect(folded.first.unfolded, isFalse);
      expect(folded.last.unfolded, isNull, reason: 'nothing in it');
      expect(titles(rows(<String>{'Sky', 'Sun'})), <String>[
        'Sky',
        'Sun',
        'Fusion',
        'Spots',
        'Moon',
        'Empty',
      ]);
    });

    test('date a row by the day', () {
      expect(shortDay(_now, now: _now), 'today');
      expect(shortDay(DateTime(2026, 12, 16), now: _now), 'yesterday');
      expect(shortDay(DateTime(2026, 11, 26), now: _now), '26 Nov');
      expect(shortDay(DateTime(2025, 11, 26), now: _now), '26 Nov 2025');
    });

    test('list all the notebooks, and what they hold', () {
      final rows = shelfRows(
        ShelfContents(
          notebooks: <NotebookSummary>[
            (
              notebook: const Notebook(
                id: 'a',
                title: 'Physics',
                position: 0,
                createdAt: 0,
                updatedAt: 0,
              ),
              counts: const Counts(pages: 3, files: 1, chats: 2),
            ),
          ],
          looseChats: <ChatRef>[_chat('A question of nothing', ChatNotes.none)],
        ),
        now: _now,
      );
      expect(titles(rows), <String>[
        'Physics',
        'Chats with no notebook',
        'A question of nothing',
      ]);
      expect(rows.first.detail, '3 pages, 1 file, 2 chats');
    });
  });
}
