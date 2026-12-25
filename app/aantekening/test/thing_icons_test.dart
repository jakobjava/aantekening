/// The icons beside things in lists: which there are, where they are taken
/// from, and that names line up beside them (ADR 67).
library;

import 'dart:io';

import 'package:aantekening/src/look/chalk.dart';
import 'package:aantekening/src/look/theme.dart';
import 'package:aantekening/src/look/thing_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The icon the app brings for [thing], for a system without the theme.
Future<String?> brought(Thing thing) async =>
    File('assets/papirus/${thing.icon}.svg').readAsStringSync();

void main() {
  tearDown(ThingIcons.forget);

  test('a file is known by its extension, or else by its kind', () {
    expect(Thing.ofFile('Notes.PDF'), Thing.pdf);
    expect(Thing.ofFile('thesis.tex'), Thing.latex);
    expect(Thing.ofFile('marks.xlsx'), Thing.spreadsheet);
    expect(Thing.ofFile('photo', 'image/jpeg'), Thing.picture);
    expect(Thing.ofFile('talk.mp3', 'audio/mpeg'), Thing.sound);
    expect(Thing.ofFile('main.py', 'text/x-python'), Thing.page);
    expect(Thing.ofFile('data.bin'), Thing.otherFile);
  });

  test('the app brings an icon for each thing, and their licence', () {
    for (final thing in Thing.values) {
      final file = File('assets/papirus/${thing.icon}.svg');
      expect(file.existsSync(), isTrue, reason: thing.icon);
      // What draws them reads no style sheets: such an icon would be black.
      expect(file.readAsStringSync(), isNot(contains('<style')));
    }
    expect(
      File('assets/papirus/LICENSE').readAsStringSync(),
      contains('GNU GENERAL PUBLIC LICENSE'),
    );
  });

  test('the theme is looked for where the desktop keeps them, the '
      "person's own first", () {
    final root = Directory.systemTemp.createTempSync('aantekening_theme_');
    addTearDown(() => root.deleteSync(recursive: true));
    final environment = <String, String>{
      'HOME': p.join(root.path, 'home'),
      'XDG_DATA_DIRS': '${p.join(root.path, 'a')}:${p.join(root.path, 'b')}',
    };
    Directory? found() => ThingIcons.themeFolder(environment: environment);
    String make(String under) => (Directory(
      p.join(root.path, under, 'icons', 'Papirus-Dark'),
    )..createSync(recursive: true)).path;

    expect(found(), isNull);
    final systems = make('b');
    expect(found()!.path, systems);
    final own = make(p.join('home', '.local', 'share'));
    expect(found()!.path, own);
    // Asked of Linux alone: elsewhere the app brings them, and a list of
    // folders is not written so.
  }, skip: !Platform.isLinux);

  testWidgets('a name begins at the same place in every row', (tester) async {
    await tester.runAsync(
      () => ThingIcons.load(
        // A thing whose icon the theme lacks keeps its place.
        read: (thing) async => thing == Thing.chat ? null : brought(thing),
      ),
    );
    await tester.pumpWidget(_rows());
    final left = tester.getTopLeft(find.byType(Column)).dx;
    for (final name in <String>['a page', 'a chat', 'neither']) {
      expect(
        tester.getTopLeft(find.text(name)).dx - left,
        Sizes.iconRoom,
        reason: name,
      );
    }
  });

  testWidgets('without the theme there is no column for them', (tester) async {
    await tester.runAsync(() => ThingIcons.load(read: (_) async => null));
    await tester.pumpWidget(_rows());
    final left = tester.getTopLeft(find.byType(Column)).dx;
    expect(tester.getTopLeft(find.text('a page')).dx, left);
    expect(tester.getTopLeft(find.text('neither')).dx, left);
  });
}

Widget _rows() => MaterialApp(
  theme: AppTheme.chalk(),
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
);
