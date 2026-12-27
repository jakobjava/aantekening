/// The icons beside things in lists: which there are, and that names line up
/// beside them (ADR 68).
library;

import 'package:aantekening/src/look/palette.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/look/thing_icons.dart';
import 'package:aantekening_core/aantekening_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a file is known by its extension, or else by its kind', () {
    expect(Thing.ofFile('Notes.PDF'), Thing.pdf);
    expect(Thing.ofFile('thesis.tex'), Thing.latex);
    expect(Thing.ofFile('marks.xlsx'), Thing.spreadsheet);
    expect(Thing.ofFile('photo', 'image/jpeg'), Thing.picture);
    expect(Thing.ofFile('talk.mp3', 'audio/mpeg'), Thing.sound);
    expect(Thing.ofFile('main.py', 'text/x-python'), Thing.page);
    expect(Thing.ofFile('data.bin'), Thing.otherFile);
  });

  test('a notebook keeps its colour, its own if it has one', () {
    Notebook notebook(String id, {int? color}) => Notebook(
      id: id,
      title: id,
      position: 0,
      createdAt: 0,
      updatedAt: 0,
      color: color,
    );
    final colour = notebookColour(notebook('mechanics'));
    expect(Palette.things, contains(colour));
    expect(notebookColour(notebook('mechanics')), colour);
    expect(<Color>{
      for (var i = 0; i < 40; i++) notebookColour(notebook('notebook $i')),
    }, hasLength(Palette.things.length));
    expect(
      notebookColour(notebook('own', color: 0xFF123456)),
      const Color(0xFF123456),
    );
  });

  testWidgets('each thing is drawn, as a drawing of its own', (tester) async {
    for (final thing in Thing.values) {
      await tester.pumpWidget(
        Center(key: ValueKey<Thing>(thing), child: ThingIcon(thing)),
      );
      expect(tester.takeException(), isNull, reason: '$thing');
      expect(
        tester.renderObject(
          find.descendant(
            of: find.byType(ThingIcon),
            matching: find.byType(CustomPaint),
          ),
        ),
        isNot(paintsNothing),
        reason: '$thing',
      );
    }
  });

  testWidgets('a name begins at the same place in every row', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.desk(),
        home: const Material(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(children: <Widget>[ThingIcon(Thing.page), Text('a page')]),
              Row(children: <Widget>[ThingIcon(Thing.chat), Text('a chat')]),
              Row(children: <Widget>[ThingIcon.none(), Text('neither')]),
            ],
          ),
        ),
      ),
    );
    final left = tester.getTopLeft(find.byType(Column)).dx;
    for (final name in <String>['a page', 'a chat', 'neither']) {
      expect(
        tester.getTopLeft(find.text(name)).dx - left,
        Sizes.iconRoom,
        reason: name,
      );
    }
  });
}
