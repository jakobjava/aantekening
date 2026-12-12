import 'dart:convert';

import 'package:aantekening_core/aantekening_core.dart';
import 'package:test/test.dart';

const Frame _frame = Frame(x: 10, y: 10, width: 400, height: 100);

TextElement _box(String id, List<String> paragraphs) => TextElement(
  id: id,
  frame: _frame,
  createdAt: 0,
  updatedAt: 0,
  blocks: <TextBlock>[for (final text in paragraphs) TextBlock.plain(text)],
);

PlotElement _plot(String id) => PlotElement(
  id: id,
  frame: _frame,
  createdAt: 0,
  updatedAt: 0,
  plot: const PlotData(
    entries: <PlotEntry>[PlotEntry(latex: 'y=x^2', color: 0xFF2D70B3)],
  ),
);

AgentChange _change(String id, {String why = ''}) =>
    AgentChange(id: id, by: 'Claude Code', at: 1796000000000, why: why);

/// The text of box [id] as it is shown: paragraphs apart by a new line,
/// formulas as `$…$`; null if it is not shown.
String? _shown(PageDocument page, [String id = 'b']) {
  final box = page.elementById(id);
  if (box is! TextElement) return null;
  return <String>[
    for (final block in box.blocks)
      <String>[
        for (final run in block.runs) run.isMath ? '\$${run.text}\$' : run.text,
      ].join(),
  ].join('\n');
}

/// [page] with box [id]'s paragraphs set to [paragraphs], as the person
/// edits them.
PageDocument _typed(
  PageDocument page,
  List<String> paragraphs, [
  String id = 'b',
]) {
  final box = page.elementById(id)! as TextElement;
  return page.withElementReplaced(
    box.copyWith(
      blocks: <TextBlock>[for (final text in paragraphs) TextBlock.plain(text)],
    ),
  );
}

PageDocument _reread(PageDocument page) => PageDocument.decode(page.encode());

PageDocument _page(List<NoteElement> elements) =>
    PageDocument(id: 'p', elements: elements);

PageDocument _replaced(
  PageDocument page,
  String change,
  String find,
  String replacement,
) => (AgentEdit(page, _change(change))..replace(find, replacement)).finish();

void main() {
  group('a change replaces text by hiding it and adding the new', () {
    final before = _page(<NoteElement>[
      _box('b', <String>['The wavelength is twice the length.']),
    ]);
    final changed = _replaced(
      before,
      'c1',
      'twice the length',
      r'$\lambda = 2L$',
    );

    test('shown as replaced', () {
      expect(_shown(changed), r'The wavelength is $\lambda = 2L$.');
      expect(changed.agentChanges.single.id, 'c1');
      expect(changed.revision, before.revision + 1);
    });

    test('switched off, as it was; on again, as it was changed', () {
      final off = changed.withAgentChangeSwitched('c1', on: false);
      expect(_shown(off), 'The wavelength is twice the length.');
      expect(off.agentChanges.single.on, isFalse);
      final on = off.withAgentChangeSwitched('c1', on: true);
      expect(_shown(on), _shown(changed));
    });

    test('marked where it is, in a page of the next format', () {
      final json = jsonDecode(changed.encode()) as Map<String, Object?>;
      expect(json['formatVersion'], PageDocument.agentFormatVersion);
      expect(json['agentChanges'], <Object?>[
        <String, Object?>{
          'id': 'c1',
          'by': 'Claude Code',
          'at': 1796000000000,
          'on': true,
        },
      ]);
      final runs =
          (((json['elements']! as List<Object?>).single!
                          as Map<String, Object?>)['blocks']!
                      as List<Object?>)
                  .single!
              as Map<String, Object?>;
      expect(runs['runs'], <Object?>[
        <String, Object?>{'text': 'The wavelength is '},
        <String, Object?>{
          'text': 'twice the length',
          'hiddenBy': <String>['c1'],
        },
        <String, Object?>{
          'text': r'\lambda = 2L',
          'math': 'latex',
          'addedBy': 'c1',
        },
        <String, Object?>{'text': '.'},
      ]);
    });

    test('read back whole, and switched as before', () {
      final read = _reread(changed);
      expect(_shown(read), _shown(changed));
      expect(read.agentChanges, changed.agentChanges);
      expect(
        _shown(read.withAgentChangeSwitched('c1', on: false)),
        'The wavelength is twice the length.',
      );
    });

    test('what reads the page reads only what is shown', () {
      expect(changed.extractSearchText(), contains(r'\lambda = 2L'));
      expect(changed.extractSearchText(), isNot(contains('twice')));
    });

    test('a page no agent changed is written as before', () {
      final json = jsonDecode(before.encode()) as Map<String, Object?>;
      expect(json['formatVersion'], PageDocument.currentFormatVersion);
      expect(json.containsKey('agentChanges'), isFalse);
      expect(before.agentLayer, isNull);
    });
  });

  group("the person's edits keep the marks working", () {
    final changed = _replaced(
      _page(<NoteElement>[
        _box('b', <String>['A wave is twice the length here.']),
      ]),
      'c1',
      'twice the length',
      'half',
    );

    test('what they type is theirs, and stays when the change is off', () {
      final typed = _typed(changed, <String>['A wave is half, roughly, here.']);
      expect(_shown(typed), 'A wave is half, roughly, here.');
      final off = typed.withAgentChangeSwitched('c1', on: false);
      expect(_shown(off), 'A wave is twice the length, roughly, here.');
      // Written and read back first, the same.
      expect(
        _shown(_reread(typed).withAgentChangeSwitched('c1', on: false)),
        _shown(off),
      );
    });

    test('typed in the middle of what the agent added, it is theirs too', () {
      final typed = _typed(changed, <String>['A wave is ha-lf here.']);
      final off = typed.withAgentChangeSwitched('c1', on: false);
      // What the agent added follows what it hid, and so does what was
      // typed in it.
      expect(_shown(off), 'A wave is twice the length- here.');
    });

    test('what they format keeps its marks', () {
      final box = changed.elementById('b')! as TextElement;
      final bold = changed.withElementReplaced(
        box.copyWith(
          blocks: <TextBlock>[
            const TextBlock(
              runs: <TextRun>[
                TextRun('A wave is '),
                TextRun('half', TextMarks(bold: true)),
                TextRun(' here.'),
              ],
            ),
          ],
        ),
      );
      final off = bold.withAgentChangeSwitched('c1', on: false);
      expect(_shown(off), 'A wave is twice the length here.');
      final on = off.withAgentChangeSwitched('c1', on: true);
      final runs = (on.elementById('b')! as TextElement).blocks.single.runs;
      expect(runs[1], const TextRun('half', TextMarks(bold: true)));
    });

    test('what they delete is gone, with what was hidden strictly inside', () {
      final cut = _typed(changed, <String>['A here.']);
      final off = cut.withAgentChangeSwitched('c1', on: false);
      expect(_shown(off), 'A here.');
    });

    test('what was hidden at either end of what they delete is kept', () {
      // "half" alone deleted: the hidden text before it is at its edge.
      final cut = _typed(changed, <String>['A wave is  here.']);
      final off = cut.withAgentChangeSwitched('c1', on: false);
      expect(_shown(off), 'A wave is twice the length here.');
    });

    test('deleting a box keeps what an agent hid at its edge, hidden', () {
      final page = _replaced(
        _page(<NoteElement>[
          _box('b', <String>['Hello world.']),
        ]),
        'c1',
        'Hello ',
        '',
      );
      expect(_shown(page), 'world.');
      final gone = page.withElementsRemoved(<String>{'b'});
      final read = _reread(gone);
      expect(read.elementById('b'), isNull);
      // Undoing what hid it brings it back, and nothing the person deleted.
      expect(_shown(read.withAgentChangeSwitched('c1', on: false)), 'Hello ');
    });

    test('deleting the box deletes what was hidden in it', () {
      final gone = changed.withElementsRemoved(<String>{'b'});
      expect(gone.withAgentChangeSwitched('c1', on: false).elements, isEmpty);
    });
  });

  group('keeping and removing', () {
    final changed = _replaced(
      _page(<NoteElement>[
        _box('b', <String>['Speed is distance over time.']),
      ]),
      'c1',
      'distance over time',
      r'$v = s/t$',
    );

    test('kept while on, it is the page as it is, unmarked', () {
      final kept = changed.withAgentChangeLetGo('c1');
      expect(_shown(kept), r'Speed is $v = s/t$.');
      expect(kept.agentChanges, isEmpty);
      expect(kept.agentLayer, isNull);
      final json = jsonDecode(kept.encode()) as Map<String, Object?>;
      expect(json['formatVersion'], PageDocument.currentFormatVersion);
      expect(kept.encode(), isNot(contains('distance')));
    });

    test('removed while off, it is gone, what it hid shown', () {
      final removed = changed
          .withAgentChangeSwitched('c1', on: false)
          .withAgentChangeLetGo('c1');
      expect(_shown(removed), 'Speed is distance over time.');
      expect(removed.agentLayer, isNull);
      expect(removed.encode(), isNot(contains('v = s/t')));
    });

    test('one kept, the other stays to be undone', () {
      final twice = _replaced(changed, 'c2', 'Speed', 'Velocity');
      final kept = twice.withAgentChangeLetGo('c1');
      expect(kept.agentChanges.map((change) => change.id), <String>['c2']);
      expect(
        _shown(kept.withAgentChangeSwitched('c2', on: false)),
        r'Speed is $v = s/t$.',
      );
    });
  });

  group('paragraphs and elements', () {
    final page = _page(<NoteElement>[
      _box('b', <String>['First.', 'Second.']),
      _plot('plot'),
    ]);

    test('paragraphs added after one, and switched off', () {
      final changed =
          (AgentEdit(page, _change('c1'))..addParagraphs(<TextBlock>[
                TextBlock.plain('Between.'),
              ], after: 'First'))
              .finish();
      expect(_shown(changed), 'First.\nBetween.\nSecond.');
      expect(
        _shown(changed.withAgentChangeSwitched('c1', on: false)),
        'First.\nSecond.',
      );
    });

    test('paragraphs added at the end of a box', () {
      final changed =
          (AgentEdit(page, _change('c1'))..addParagraphs(<TextBlock>[
                TextBlock.plain('Third.'),
              ], elementId: 'b'))
              .finish();
      expect(_shown(changed), 'First.\nSecond.\nThird.');
    });

    test('a box added, and what the person writes in it stays', () {
      final changed = (AgentEdit(
        page,
        _change('c1'),
      )..addElement(_box('new', <String>['By the agent.']))).finish();
      expect(_shown(changed, 'new'), 'By the agent.');
      expect(
        changed.withAgentChangeSwitched('c1', on: false).elementById('new'),
        isNull,
      );
      final typed = _typed(changed, <String>['By the agent. Mine.'], 'new');
      final off = typed.withAgentChangeSwitched('c1', on: false);
      expect(_shown(off, 'new'), ' Mine.');
      // Read back, still hidden until switched on.
      final on = _reread(off).withAgentChangeSwitched('c1', on: true);
      expect(_shown(on, 'new'), 'By the agent. Mine.');
    });

    test('a plot hidden, and shown again', () {
      final changed = (AgentEdit(
        page,
        _change('c1'),
      )..hideElement('plot')).finish();
      expect(changed.elementById('plot'), isNull);
      final read = _reread(changed);
      expect(read.elementById('plot'), isNull);
      expect(
        read.withAgentChangeSwitched('c1', on: false).elementById('plot'),
        isA<PlotElement>(),
      );
    });

    test('a box with nothing left to show is not shown, nor lost', () {
      final changed = (AgentEdit(
        page,
        _change('c1'),
      )..hideElement('b')).finish();
      expect(changed.elementById('b'), isNull);
      // What drops empty boxes finds nothing to drop.
      final read = _reread(changed);
      expect(
        _shown(read.withAgentChangeSwitched('c1', on: false)),
        'First.\nSecond.',
      );
    });

    test('a paragraph hidden whole joins nothing', () {
      final changed = _replaced(page, 'c1', 'First.\n', '');
      expect(_shown(changed), 'Second.');
      expect(
        _shown(changed.withAgentChangeSwitched('c1', on: false)),
        'First.\nSecond.',
      );
    });

    test('a new line in what is added begins a paragraph', () {
      final changed = _replaced(page, 'c1', 'First.', 'One.\nTwo.');
      expect(_shown(changed), 'One.\nTwo.\nSecond.');
    });
  });

  group('what an agent asks that cannot be done is said', () {
    final page = _page(<NoteElement>[
      const TextElement(
        id: 'b',
        frame: _frame,
        createdAt: 0,
        updatedAt: 0,
        blocks: <TextBlock>[
          TextBlock(
            runs: <TextRun>[
              TextRun('a and a, then '),
              TextRun.math('x^2', MathMode.latex),
            ],
          ),
        ],
      ),
    ]);

    test('text not there', () {
      expect(
        () => AgentEdit(page, _change('c1')).replace('nowhere', 'x'),
        throwsA(
          isA<AgentEditFailure>().having(
            (failure) => failure.message,
            'message',
            contains('is not on the page'),
          ),
        ),
      );
    });

    test('text there more than once', () {
      expect(
        () => AgentEdit(page, _change('c1')).replace('a', 'x'),
        throwsA(
          isA<AgentEditFailure>().having(
            (failure) => failure.message,
            'message',
            contains('3 times'),
          ),
        ),
      );
    });

    test('a formula cut in two', () {
      expect(
        () => AgentEdit(page, _change('c1')).replace('x^2', 'y'),
        throwsA(isA<AgentEditFailure>()),
      );
      final whole = (AgentEdit(
        page,
        _change('c1'),
      )..replace(r'$x^2$', r'$y^3$')).finish();
      expect(_shown(whole), r'a and a, then $y^3$');
    });

    test('an element not there', () {
      expect(
        () => AgentEdit(page, _change('c1')).hideElement('nope'),
        throwsA(isA<AgentEditFailure>()),
      );
    });
  });

  test('a page copied under another id keeps what agents changed', () {
    final changed = _replaced(
      _page(<NoteElement>[
        _box('b', <String>['Old text.']),
      ]),
      'c1',
      'Old',
      'New',
    );
    final copy = changed.withId('q');
    expect(copy.id, 'q');
    expect(
      _shown(_reread(copy).withAgentChangeSwitched('c1', on: false)),
      'Old text.',
    );
  });

  test('changes on top of each other switch in any order', () {
    var page = _page(<NoteElement>[
      _box('b', <String>['one two three']),
    ]);
    page = _replaced(page, 'c1', 'two', 'TWO');
    page = _replaced(page, 'c2', 'TWO three', 'ZWEI drei');
    expect(_shown(page), 'one ZWEI drei');
    final bothOff = page
        .withAgentChangeSwitched('c2', on: false)
        .withAgentChangeSwitched('c1', on: false);
    expect(_shown(bothOff), 'one two three');
    final otherOrder = page
        .withAgentChangeSwitched('c1', on: false)
        .withAgentChangeSwitched('c2', on: false);
    expect(_shown(otherOrder), 'one two three');
    expect(
      _shown(
        bothOff
            .withAgentChangeSwitched('c1', on: true)
            .withAgentChangeSwitched('c2', on: true),
      ),
      'one ZWEI drei',
    );
  });

  group('what the overlay shows', () {
    test('added text and what it hid, where they are', () {
      final page = _replaced(
        _page(<NoteElement>[
          _box('b', <String>['The wavelength is twice the length.']),
        ]),
        'c1',
        'twice the length',
        r'$\lambda = 2L$',
      );
      final marks = page.agentTextMarks['b']!;
      expect(marks, hasLength(1));
      // "The wavelength is " is 18 long; the formula as long as its source.
      expect(marks.single.added, <AddedSpan>[const AddedSpan(18, 30, 'c1')]);
      expect(marks.single.hidden.single.text, 'twice the length');
      expect(marks.single.hidden.single.change, 'c1');
      expect(marks.single.hidden.single.at, 18);
    });

    test('a change switched off shows nothing', () {
      final page = _replaced(
        _page(<NoteElement>[
          _box('b', <String>['one two three']),
        ]),
        'c1',
        'two',
        'TWO',
      ).withAgentChangeSwitched('c1', on: false);
      expect(
        page.agentTextMarks['b']?.every((marks) => marks.isEmpty) ?? true,
        isTrue,
      );
    });

    test('elements added and hidden are listed', () {
      final page =
          (AgentEdit(_page(<NoteElement>[_plot('old')]), _change('c1'))
                ..hideElement('old')
                ..addElement(_plot('new')))
              .finish();
      expect(
        page.agentElements.map((e) => (e.element.id, e.change, e.hidden)),
        unorderedEquals(<Object>[('new', 'c1', false), ('old', 'c1', true)]),
      );
      expect(
        page.withAgentChangeSwitched('c1', on: false).agentElements,
        isEmpty,
      );
    });
  });
}
