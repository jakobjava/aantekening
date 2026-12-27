/// The notes as tools for an agent: finding, reading and searching them,
/// and making a page in them as anyone makes one.
library;

import 'dart:math' as math;

import 'package:aantekening_core/aantekening_core.dart';
import 'package:aantekening_interchange/aantekening_interchange.dart';
import 'package:aantekening_store/aantekening_store.dart';

import 'chat_trace.dart';
import 'file_tools.dart';
import 'mcp_server.dart';
import 'page_editing.dart';
import 'page_reading.dart';
import 'printouts.dart';
import 'writing_turns.dart';

/// The tools that work on the notes in [_store] (see the library comment).
///
/// Every call first reads what changed in the notes folder since the last,
/// so what the app wrote a moment ago is read; a page made is written to
/// the folder before the call answers, for the app to read in turn.
final class NoteTools {
  NoteTools(
    this._store, {
    DateTime Function()? clock,
    this.readingTokens = defaultReadingTokens,
    String? Function()? client,
    this.trace,
    this.turns,
  }) : _clock = clock ?? DateTime.now,
       _client = client ?? (() => null),
       _printouts = Printouts(_store.assets);

  /// The chat of the app's the agent is in, if it is in one: told what it
  /// reads, makes and changes (ADR 60).
  final ChatTrace? trace;

  /// Shared with the other servers of these notes, for one to write at a time;
  /// null with no others.
  final WritingTurns? turns;

  /// The files of sections, as the tools give them.
  late final FileTools _files = FileTools(
    _store,
    _printouts,
    agent: () => agentName,
    trace: trace,
    readingTokens: readingTokens,
  );

  /// What the agent calling names itself, if it has said.
  final String? Function() _client;

  /// What the agent calling is called, as the person is shown it.
  String get agentName => agentNamed(_client());

  /// The agent [client] names, as the person is shown it.
  static String agentNamed(String? client) => switch (client) {
    null || '' => 'An agent',
    'claude-code' || 'claude-cli' => 'Claude Code',
    'opencode' => 'opencode',
    'codex' || 'codex-mcp-client' => 'Codex',
    'gemini-cli-mcp-client' || 'gemini-cli' => 'Gemini CLI',
    _ => client,
  };

  final AantekeningStore _store;
  final DateTime Function() _clock;

  /// The printouts and pictures read and drawn for an answer, let go of
  /// once it is given.
  final Printouts _printouts;

  /// About how many tokens of the notes one call of `read_notes` gives,
  /// text and pictures, before saying where to go on from: within what an
  /// agent takes from one tool (Claude Code: 25,000).
  final int readingTokens;
  static const int defaultReadingTokens = 20000;

  /// What the agent is told of the tools as a whole.
  static const String instructions =
      'aantekening is a note-taking app. Its notes are notebooks, which hold '
      'sections (nested), which hold pages (with subpages). These tools read '
      'the notes and make new pages in them. Find things with '
      'list_notebooks, list_pages, search_notes and list_tags; read them with '
      'read_notes; make a page with create_page, which writes LaTeX and '
      'can put live plots of functions beside it; change a page with '
      'edit_page. A page made is an ordinary page: it shows in the app as '
      'any other does. What you make or change is marked as yours, and the '
      'person can undo it. '
      'Sections also hold files beside their pages — old exams, exercise '
      'sheets, summaries as PDFs, pages of HTML: list_pages lists them, '
      'search_notes finds them, read_notes reads their text. Make one with '
      'add_file, for what is to be opened rather than written in: a '
      'Lernskript as HTML, a summary as a PDF. '
      'Most notes are printouts — worksheets, slides, scripts — written on: '
      'read_notes gives a printout\'s text with what was typed onto it in '
      'its place, and pictures of every printout with handwriting or '
      'drawing on it, of handwriting, and of pictures. Look at them: what '
      'is written by hand is only in them. Pages may be tagged (#exam): '
      'list_tags gives the tags and the pages of one.';

  List<McpTool> get tools => <McpTool>[
    McpTool(
      name: 'list_notebooks',
      title: 'List notebooks',
      description:
          'Every notebook and its sections, nested, each with its id and how '
          'many pages it holds. Start here to find where things are.',
      parameters: const <String, Map<String, Object?>>{},
      call: (_) => _fresh(_notebooks),
    ),
    McpTool(
      name: 'list_pages',
      title: 'List pages',
      description:
          'The pages of a section, in order, subpages beneath their page, '
          'each with its id and the day it was made; then its files, each '
          'with its id and kind.',
      parameters: const <String, Map<String, Object?>>{
        'section_id': <String, Object?>{
          'type': 'string',
          'description': 'The id of the section, from list_notebooks.',
        },
      },
      required: const <String>['section_id'],
      call: (arguments) =>
          _fresh(() => _pages(_string(arguments, 'section_id'))),
    ),
    McpTool(
      name: 'search_notes',
      title: 'Search notes',
      description:
          'Full-text search of the pages\' titles and text, best match '
          'first, with the words found and the id of each page; then of '
          'the files\' names and text.',
      parameters: const <String, Map<String, Object?>>{
        'query': <String, Object?>{
          'type': 'string',
          'description': 'The words to find.',
        },
        'notebook_id': <String, Object?>{
          'type': 'string',
          'description': 'Only in this notebook.',
        },
        'section_id': <String, Object?>{
          'type': 'string',
          'description': 'Only in this section.',
        },
        'limit': <String, Object?>{
          'type': 'integer',
          'description': 'How many pages at most; 20 if not given.',
          'minimum': 1,
          'maximum': 100,
        },
      },
      required: const <String>['query'],
      call: (arguments) => _fresh(
        () => _search(
          _string(arguments, 'query'),
          notebookId: _stringOrNull(arguments, 'notebook_id'),
          sectionId: _stringOrNull(arguments, 'section_id'),
          limit: _int(arguments, 'limit') ?? 20,
        ),
      ),
    ),
    McpTool(
      name: 'list_tags',
      title: 'List tags',
      description:
          'Without a tag, every tag the pages are given, with how many pages '
          'have each. With one, the pages that have it, the latest first by '
          'the date beneath their title, each with where it is and its id.',
      parameters: const <String, Map<String, Object?>>{
        'tag': <String, Object?>{
          'type': 'string',
          'description': 'The tag whose pages to list, with or without #.',
        },
      },
      call: (arguments) => _fresh(() => _tags(_stringOrNull(arguments, 'tag'))),
    ),
    McpTool(
      name: 'read_notes',
      title: 'Read notes',
      description:
          'A page, or every page of a section (its subsections too) or a '
          'notebook, in order: its text as Markdown, formulas as LaTeX; a '
          'printout\'s text with what was typed onto it between ⟦ and ⟧ '
          'where it was typed; and, after each page\'s text, pictures of '
          'what is seen rather than read — printouts with handwriting or '
          'drawing over them, handwriting, pictures — each named in the '
          'text where it is ([Picture 2: …]). A long section or notebook '
          'comes in parts: each says where the next begins.',
      parameters: const <String, Map<String, Object?>>{
        'id': <String, Object?>{
          'type': 'string',
          'description':
              'The id of a page, a section, a notebook, or a file of a '
              'section.',
        },
        'start': <String, Object?>{
          'type': 'integer',
          'description':
              'Which of its pages to begin with, counted from 0; 0 if not '
              'given.',
          'minimum': 0,
        },
        'picture': <String, Object?>{
          'type': 'integer',
          'description':
              'Which picture of the start page to begin with, counted from '
              '1, as a part that ends within a page says; the page\'s '
              'text is then not given again.',
          'minimum': 1,
        },
      },
      required: const <String>['id'],
      call: (arguments) => _fresh(
        () => _read(
          _string(arguments, 'id'),
          start: _int(arguments, 'start') ?? 0,
          picture: _int(arguments, 'picture') ?? 1,
        ),
      ),
    ),
    McpTool(
      name: 'create_page',
      title: 'Create page',
      description:
          'Makes a new page at the end of a section — or beneath a page, as '
          'its subpage — with a title and content, as any page is made. The '
          'content is LaTeX, without a preamble: paragraphs; \\section, '
          '\\subsection and \\subsubsection for headings; itemize and '
          'enumerate; tabular; \\textbf, \\emph, \\underline, \\href; '
          r'formulas as $...$ in the text and \[...\] or align on their own '
          'line; tikzpicture for drawings. Formulas are typeset, the rest '
          'is ordinary text on the page. Functions to be plotted go in '
          'plots: each is a live plot, drawn from its formulas and opened '
          'in the app\'s plotter with a double click, set beside the text.',
      parameters: <String, Map<String, Object?>>{
        'section_id': <String, Object?>{
          'type': 'string',
          'description': 'The id of the section the page goes into.',
        },
        'title': <String, Object?>{
          'type': 'string',
          'description': 'The page\'s title.',
        },
        'content': <String, Object?>{
          'type': 'string',
          'description': 'What is on the page, in LaTeX.',
        },
        'parent_page_id': <String, Object?>{
          'type': 'string',
          'description':
              'The id of a page of the section to put it beneath, as a '
              'subpage; at the end of the section if not given.',
        },
        'tags': <String, Object?>{
          'type': 'array',
          'items': <String, Object?>{'type': 'string'},
          'description':
              'Tags to give the page, as list_tags names them; none if '
              'not given.',
        },
        'plots': <String, Object?>{
          'type': 'array',
          'description':
              'Plots to put on the page, beside the text, one beneath '
              'another; none if not given.',
          'items': <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{
              'formulas': <String, Object?>{
                'type': 'array',
                'items': <String, Object?>{'type': 'string'},
                'description':
                    'The formulas plotted, each LaTeX, each drawn in a '
                    'colour of its own. In the plane: y = x^2 (a curve of '
                    'x), x = y^2, r = 1 + \\cos\\theta (polar), '
                    '(\\cos t, \\sin t) (a curve in t from 0 to 2π), '
                    'x^2 + y^2 = 4 (an equation), y < x^2 (a region), '
                    '(1, 2) (a point), f(x) = e^{-x^2} (a function the '
                    'others use), a = 2 (a slider, from -10 to 10, which a '
                    'letter nothing else sets wants). Derivatives '
                    '(\\frac{d}{dx}, f\'(x)), integrals, sums, products '
                    'and cases may be used. Vectors '
                    '\\begin{pmatrix}1\\\\2\\end{pmatrix} are arrows, '
                    'matrices the grid they map; A v, A^T, A^{-1}, '
                    '\\det(A), \\operatorname{eig}(A), u \\cdot v and '
                    'u \\times v are worked out. In space: z = x^2 - y^2, '
                    '(\\cos u, \\sin u, v) (u and v from 0 to 2π), '
                    '(\\cos t, \\sin t, t/4), x^2 + y^2 + z^2 = 4 (a '
                    'surface), z <= 1 - x^2 - y^2 (a solid).',
              },
              'in_space': <String, Object?>{
                'type': 'boolean',
                'description':
                    'Whether it is plotted in three dimensions, in a box; '
                    'in the plane if not given.',
              },
              'x': _range('x', 'from -10 to 10, or -5 to 5 in space'),
              'y': _range(
                'y',
                'about 0, at the scale of x, or -5 to 5 in space',
              ),
              'z': _range('z', 'from -5 to 5; in space only'),
            },
            'required': <String>['formulas'],
          },
        },
      },
      required: const <String>['section_id', 'title', 'content'],
      readOnly: false,
      call: (arguments) => _inTurn(
        () => _create(
          sectionId: _string(arguments, 'section_id'),
          title: _string(arguments, 'title'),
          content: _string(arguments, 'content'),
          parentId: _stringOrNull(arguments, 'parent_page_id'),
          tags: <String>[
            if (arguments['tags'] case final List<Object?> tags)
              ...tags.whereType<String>(),
          ],
          plots: _plots(arguments['plots']),
        ),
      ),
    ),
    PageEditing(
      _store,
      agent: () => agentName,
      clock: _clock,
      trace: trace,
    ).tool(_inTurn),
    _files.tool(_inTurn),
  ];

  /// Answers [answer] after reading what changed in the folder; then lets
  /// go of the printouts it read.
  Future<List<ToolPart>> _fresh(Future<Object> Function() answer) async {
    await _store.mirror?.scan();
    try {
      final answered = await answer();
      return switch (answered) {
        final String text => <ToolPart>[TextPart(text)],
        final List<ToolPart> parts => parts,
        _ => throw StateError('$answered is no answer'),
      };
    } finally {
      await _printouts.close();
    }
  }

  /// As [_fresh], for what writes in the notes: once no other server does, so
  /// that what it changes is what the last one left.
  Future<List<ToolPart>> _inTurn(Future<Object> Function() answer) =>
      switch (turns) {
        final turns? => turns.take(() => _fresh(answer)),
        null => _fresh(answer),
      };

  // ----------------------------------------------------------------- lists

  Future<String> _notebooks() async {
    final out = StringBuffer();
    for (final notebook in await _store.library.listNotebooks()) {
      out.writeln('${notebook.title}  (notebook ${notebook.id})');
      final sections = Section.hierarchy(
        await _store.library.listAllSections(notebook.id),
      );
      for (final entry in sections.walk()) {
        final count = (await _store.pages.listPages(entry.id)).length;
        final files = (await _store.files.listFiles(entry.id)).length;
        out.writeln(
          '${'  ' * (entry.depth + 1)}${entry.item.title}  '
          '(section ${entry.id}, ${_count(count, 'page')}'
          '${files == 0 ? '' : ', ${_count(files, 'file')}'})',
        );
      }
    }
    return out.isEmpty ? 'There are no notebooks.' : out.toString();
  }

  Future<String> _pages(String sectionId) async {
    final section = await _section(sectionId);
    final pages = PageRef.hierarchy(await _store.pages.listPages(section.id));
    final files = await _files.listing(section.id);
    if (pages.isEmpty && files.isEmpty) {
      return 'The section ${await _pathOf(section)} is empty.';
    }
    final tags = await _store.tags.tagsByPage();
    final out = StringBuffer(
      pages.isEmpty
          ? 'The section ${await _pathOf(section)} has no pages.\n'
          : 'Pages of ${await _pathOf(section)}:\n',
    );
    for (final entry in pages.walk()) {
      out.writeln(
        '${'  ' * entry.depth}- ${_title(entry.item.title)}  '
        '(page ${entry.id}, ${PageReader.dayOf(_day(entry.item.createdAt))}'
        '${_tagged(tags[entry.id])})',
      );
    }
    if (files.isNotEmpty) out.write('\n$files');
    return out.toString();
  }

  Future<String> _tags(String? typed) async {
    final tags = await _store.tags.listTags();
    if (typed == null) {
      if (tags.isEmpty) return 'No page is tagged.';
      return <String>[
        for (final (:name, :pages) in tags)
          '#$name  (${_count(pages, 'page')})',
      ].join('\n');
    }
    final wanted = (TagRepository.normalize(typed) ?? '').toLowerCase();
    final tag = tags
        .where((each) => each.name.toLowerCase() == wanted)
        .firstOrNull
        ?.name;
    if (tag == null) {
      return 'No page is tagged #${TagRepository.normalize(typed) ?? typed}.';
    }
    final byPage = await _store.tags.tagsByPage();
    final pages = <PageRef>[
      for (final page in await _store.pages.listAllPages())
        if (byPage[page.id]?.any((each) => each.toLowerCase() == wanted) ??
            false)
          page,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final out = StringBuffer('Pages tagged #$tag, the latest first:\n');
    for (final page in pages) {
      final section = await _store.library.findSection(page.sectionId);
      final path = section == null ? '' : ' — ${await _pathOf(section)}';
      out.writeln(
        '- ${_title(page.title)}$path  (page ${page.id}, '
        '${PageReader.dayOf(_day(page.createdAt))}${_tagged(byPage[page.id])})',
      );
    }
    return out.toString();
  }

  // ---------------------------------------------------------------- search

  Future<String> _search(
    String query, {
    required int limit,
    String? notebookId,
    String? sectionId,
  }) async {
    final hits = await _store.search.search(
      query,
      limit: limit.clamp(1, 100),
      notebookId: notebookId,
      sectionId: sectionId,
    );
    final files = await _files.found(
      query,
      limit: limit.clamp(1, 100),
      notebookId: notebookId,
      sectionId: sectionId,
      pathOf: _pathOf,
    );
    if (hits.isEmpty && files.isEmpty) return 'Nothing was found for "$query".';
    final out = StringBuffer();
    for (final hit in hits) {
      final page = await _store.pages.findPage(hit.pageId);
      final section = page == null
          ? null
          : await _store.library.findSection(page.sectionId);
      final path = section == null ? '' : ' — ${await _pathOf(section)}';
      final words = hit.snippet
          .replaceAll(SnippetMarkers.start, '**')
          .replaceAll(SnippetMarkers.end, '**')
          .replaceAll('\n', ' ');
      out
        ..writeln('- ${_title(hit.title)}$path (page ${hit.pageId})')
        ..writeln('  $words');
    }
    if (files.isNotEmpty) {
      out.write('${hits.isEmpty ? '' : '\n'}Files:\n$files');
    }
    return out.toString();
  }

  // --------------------------------------------------------------- reading

  Future<List<ToolPart>> _read(
    String id, {
    required int start,
    required int picture,
  }) async {
    if (await _files.read(id, start: start) case final file?) return file;
    final (what, pages) = await _pagesOf(id);
    trace?.record('read', id);
    // A section's files, named where its pages begin.
    final files = start == 0 && picture <= 1 ? await _files.listing(id) : '';
    if (pages.isEmpty) {
      return <ToolPart>[
        TextPart('$what holds no pages.${files.isEmpty ? '' : '\n\n$files'}'),
      ];
    }
    final first = start.clamp(0, pages.length - 1);
    final parts = <ToolPart>[];
    var tokens = 0;
    var page = first;
    // The first picture of [page] still to give, counted from 0.
    var from = math.max(0, picture - 1);
    ({int page, int picture})? next;
    reading:
    while (page < pages.length) {
      final ref = pages[page];
      final reading = await _readPage(ref);
      if (from == 0) {
        final cost = reading.text.length ~/ 3;
        if (parts.isNotEmpty && tokens + cost > readingTokens) {
          next = (page: page, picture: 1);
          break;
        }
        parts.add(TextPart(reading.text));
        tokens += cost;
      }
      for (var i = from; i < reading.pictures.length; i++) {
        final shown = reading.pictures[i];
        final cost = shown.width * shown.height ~/ 750 + 50;
        if (parts.isNotEmpty && tokens + cost > readingTokens) {
          next = (page: page, picture: i + 1);
          break reading;
        }
        parts
          ..add(TextPart('Picture ${i + 1} of ${_title(ref.title)}:'))
          ..add(ImagePart(shown.jpeg));
        tokens += cost;
      }
      page++;
      from = 0;
    }
    final last = next == null
        ? pages.length
        : next.picture > 1
        ? next.page + 1
        : next.page;
    if (pages.length > 1 || first > 0) {
      parts.insert(
        0,
        TextPart(
          '$what: ${_count(pages.length, 'page')}; '
          '${first + 1} to $last of them here.',
        ),
      );
    }
    if (files.isNotEmpty) parts.insert(0, TextPart(files));
    if (next != null) {
      parts.add(
        TextPart(
          next.picture > 1
              ? 'More of ${_title(pages[next.page].title)}: read_notes with '
                    'id $id, start ${next.page} and picture ${next.picture} '
                    'goes on.'
              : '${_count(pages.length - next.page, 'more page')}: '
                    'read_notes with id $id and start ${next.page} goes on.',
        ),
      );
    }
    return parts;
  }

  /// What [id] names, said, and its pages in the order they are read.
  Future<(String, List<PageRef>)> _pagesOf(String id) async {
    final page = await _store.pages.findPage(id);
    if (page != null && !page.isDeleted) {
      return ('The page ${_title(page.title)}', <PageRef>[page]);
    }
    final section = await _store.library.findSection(id);
    if (section != null && !section.isDeleted) {
      final sections = Section.hierarchy(
        await _store.library.listAllSections(section.notebookId),
      );
      return (
        'The section ${await _pathOf(section)}',
        await _pagesIn(<Section>[section, ..._beneath(sections, section.id)]),
      );
    }
    final notebook = await _store.library.findNotebook(id);
    if (notebook != null && !notebook.isDeleted) {
      final sections = Section.hierarchy(
        await _store.library.listAllSections(notebook.id),
      );
      return (
        'The notebook ${notebook.title}',
        await _pagesIn(<Section>[
          for (final entry in sections.walk()) entry.item,
        ]),
      );
    }
    throw ToolFailure(
      'No page, section, notebook or file has the id $id; list_notebooks, '
      'list_pages and search_notes give ids.',
    );
  }

  /// The sections beneath [id] in [sections], in the order they are shown.
  static Iterable<Section> _beneath(Hierarchy<Section> sections, String id) =>
      sections
          .childrenOf(id)
          .expand((child) => <Section>[child, ..._beneath(sections, child.id)]);

  /// Every page of [sections], each section's in the order it shows them.
  Future<List<PageRef>> _pagesIn(List<Section> sections) async => <PageRef>[
    for (final section in sections)
      for (final entry in PageRef.hierarchy(
        await _store.pages.listPages(section.id),
      ).walk())
        entry.item,
  ];

  Future<PageReading> _readPage(PageRef page) async {
    final document =
        await _store.pages.loadDocument(page.id) ??
        PageDocument.empty(id: page.id);
    final section = await _store.library.findSection(page.sectionId);
    return PageReader(_printouts).read(
      document,
      title: page.title,
      path: section == null ? '' : await _pathOf(section),
      made: _day(page.createdAt),
      tags: await _store.tags.tagsOf(page.id),
    );
  }

  // ---------------------------------------------------------------- making

  Future<String> _create({
    required String sectionId,
    required String title,
    required String content,
    String? parentId,
    List<String> tags = const <String>[],
    List<PlotData> plots = const <PlotData>[],
  }) async {
    final section = await _section(sectionId);
    if (title.trim().isEmpty) throw const ToolFailure('The title is empty.');
    if (parentId != null) {
      final parent = await _store.pages.findPage(parentId);
      if (parent == null ||
          parent.isDeleted ||
          parent.sectionId != section.id) {
        throw ToolFailure(
          'No page of the section ${section.title} has the id $parentId.',
        );
      }
    }
    final latex = LatexText.read(content);
    if (latex.blocks.isEmpty) {
      throw const ToolFailure('The content holds nothing to put on a page.');
    }
    final page = await _store.pages.createPage(
      sectionId: section.id,
      title: title.trim(),
      parentId: parentId,
    );
    final at = _clock().millisecondsSinceEpoch;
    final document = LatexImporter.documentOf(latex, id: page.id, at: at);
    // Everything on it the agent's: marked as one change of its, which the
    // person can undo, as any other.
    final made = AgentEdit(
      PageDocument(id: page.id, canvas: document.canvas),
      AgentChange(
        id: Ulid.generate(),
        by: agentName,
        at: at,
        why: 'Made the page',
      ),
    );
    for (final element in <NoteElement>[
      ...document.elements,
      ..._placed(plots, at: at),
    ]) {
      made.addElement(element);
    }
    await _store.pages.saveDocument(page.id, made.finish());
    trace?.record('made', page.id);
    if (tags.isNotEmpty) await _store.tags.setTags(page.id, tags);
    // Written to the notes folder now, for the app to read.
    await _store.pages.idle;
    await _store.mirror?.flush();
    final plotted = plots.isEmpty
        ? ''
        : ', with ${_count(plots.length, 'plot')}';
    return 'Made the page ${title.trim()} in ${await _pathOf(section)} '
        '(page ${page.id}, ${NoteLink.page(page.id)})$plotted. The app '
        'shows it within a moment.';
  }

  /// How wide a plot is put on a page, and how far apart plots are.
  static const double plotWidth = 480;
  static const double plotGap = 24;

  /// [plots] as elements on a page: to the right of the text, which grows
  /// downward as the app lays it out, one beneath another — each as tall
  /// as its view needs at the same scale both ways, within reason, or, in
  /// space, about square.
  static List<NoteElement> _placed(List<PlotData> plots, {required int at}) {
    const text = LatexImporter.boxFrame;
    final x = text.x + text.width + 40;
    var y = text.y;
    final placed = <NoteElement>[];
    for (final plot in plots) {
      final window = plot.window;
      final height = plot.inSpace
          ? plotWidth * 0.85
          : (plotWidth * window.height / window.width).clamp(200.0, 720.0);
      placed.add(
        PlotElement(
          id: Ulid.generate(),
          frame: Frame(x: x, y: y, width: plotWidth, height: height),
          createdAt: at,
          updatedAt: at,
          plot: plot,
        ),
      );
      y += height + plotGap;
    }
    return placed;
  }

  /// The plots asked for in [value], `create_page`'s `plots`.
  static List<PlotData> _plots(Object? value) {
    if (value == null) return const <PlotData>[];
    if (value is! List<Object?>) {
      throw const ToolFailure('plots is a list of plots.');
    }
    return <PlotData>[
      for (final (index, plot) in value.indexed) plotOf(plot, index + 1),
    ];
  }

  /// The plot asked for in [value], plot [number] of what was asked.
  static PlotData plotOf(Object? value, int number) {
    if (value is! Map<String, Object?>) {
      throw ToolFailure('Plot $number is not an object with its formulas.');
    }
    final formulas = <String>[
      if (value['formulas'] case final List<Object?> formulas)
        for (final formula in formulas)
          if (formula is String && formula.trim().isNotEmpty) formula.trim(),
    ];
    if (formulas.isEmpty) {
      throw ToolFailure('Plot $number has no formulas.');
    }
    final palette = PlotEntry.palette;
    final entries = <PlotEntry>[
      for (final (index, formula) in formulas.indexed)
        PlotEntry(latex: formula, color: palette[index % palette.length]),
    ];
    final x = _rangeOf(value, 'x', number);
    final y = _rangeOf(value, 'y', number);
    if (value['in_space'] == true) {
      const standard = PlotBox.standard;
      final z = _rangeOf(value, 'z', number);
      return PlotData(
        entries: entries,
        inSpace: true,
        box: PlotBox(
          xMin: x?.$1 ?? standard.xMin,
          xMax: x?.$2 ?? standard.xMax,
          yMin: y?.$1 ?? standard.yMin,
          yMax: y?.$2 ?? standard.yMax,
          zMin: z?.$1 ?? standard.zMin,
          zMax: z?.$2 ?? standard.zMax,
        ),
      );
    }
    const standard = PlotWindow.standard;
    final (xMin, xMax) = x ?? (standard.xMin, standard.xMax);
    // As tall as the standard view, for the width asked for.
    final half = (xMax - xMin) * standard.height / standard.width / 2;
    final (yMin, yMax) = y ?? (-half, half);
    return PlotData(
      entries: entries,
      window: PlotWindow(xMin: xMin, xMax: xMax, yMin: yMin, yMax: yMax),
    );
  }

  /// The range [name] of a plot, if it gives one.
  static (double, double)? _rangeOf(
    Map<String, Object?> plot,
    String name,
    int number,
  ) {
    final value = plot[name];
    if (value == null) return null;
    if (value case [final num low, final num high]
        when low.isFinite && high.isFinite && low < high) {
      return (low.toDouble(), high.toDouble());
    }
    throw ToolFailure(
      'Plot $number\'s $name is [from, to], two numbers, the first the '
      'smaller.',
    );
  }

  /// The schema of a plot's range along [axis].
  static Map<String, Object?> _range(String axis, String otherwise) =>
      <String, Object?>{
        'type': 'array',
        'items': <String, Object?>{'type': 'number'},
        'minItems': 2,
        'maxItems': 2,
        'description':
            'How far along $axis it shows, [from, to]; $otherwise '
            'if not given.',
      };

  // --------------------------------------------------------------- helpers

  Future<Section> _section(String id) async {
    final section = await _store.library.findSection(id);
    if (section == null || section.isDeleted) {
      throw ToolFailure(
        'No section has the id $id; list_notebooks gives the sections.',
      );
    }
    return section;
  }

  /// Where [section] is: its notebook, the sections above it, and it.
  Future<String> _pathOf(Section section) async {
    final names = <String>[section.title];
    var parentId = section.parentId;
    while (parentId != null) {
      final parent = await _store.library.findSection(parentId);
      if (parent == null) break;
      names.insert(0, parent.title);
      parentId = parent.parentId;
    }
    final notebook = await _store.library.findNotebook(section.notebookId);
    if (notebook != null) names.insert(0, notebook.title);
    return names.join(' › ');
  }

  static String _title(String title) =>
      title.trim().isEmpty ? 'Untitled' : title.trim();

  static DateTime _day(int millisecondsSinceEpoch) =>
      DateTime.fromMillisecondsSinceEpoch(millisecondsSinceEpoch);

  /// [tags], after what is said of a page, if it has any.
  static String _tagged(List<String>? tags) => tags == null || tags.isEmpty
      ? ''
      : ', ${tags.map((tag) => '#$tag').join(' ')}';

  static String _count(int n, String thing) =>
      n == 1 ? '1 $thing' : '$n ${thing}s';

  static String _string(Map<String, Object?> arguments, String name) {
    final value = arguments[name];
    if (value is String && value.isNotEmpty) return value;
    throw ToolFailure('$name is missing: it is a string.');
  }

  static String? _stringOrNull(Map<String, Object?> arguments, String name) {
    final value = arguments[name];
    return value is String && value.isNotEmpty ? value : null;
  }

  static int? _int(Map<String, Object?> arguments, String name) =>
      switch (arguments[name]) {
        final int value => value,
        final double value when value == value.roundToDouble() => value.toInt(),
        final String value => int.tryParse(value),
        _ => null,
      };
}
