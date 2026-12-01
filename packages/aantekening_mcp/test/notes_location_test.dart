import 'dart:convert';
import 'dart:io';

import 'package:aantekening_mcp/aantekening_mcp.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The notes folder found as the app finds it.
void main() {
  late Directory home;

  setUp(() => home = Directory.systemTemp.createTempSync('aantekening_home_'));
  tearDown(() => home.deleteSync(recursive: true));

  test('AANTEKENING_HOME names the notes, as it does for the app', () {
    expect(
      NotesLocation.notesFolder(
        environment: <String, String>{
          'HOME': home.path,
          'AANTEKENING_HOME': '/elsewhere',
        },
      ),
      '/elsewhere',
    );
  });

  test('the folder chosen in the app\'s settings, else its own', () {
    final environment = <String, String>{
      'HOME': home.path,
      'XDG_DATA_HOME': p.join(home.path, 'data'),
    };
    final support = NotesLocation.appFolder(environment: environment);
    expect(support, p.join(home.path, 'data', 'dev.aantekening.aantekening'));
    expect(
      NotesLocation.notesFolder(environment: environment),
      p.join(support, 'workspace'),
    );

    File(p.join(support, 'preferences.json'))
      ..createSync(recursive: true)
      ..writeAsStringSync(
        jsonEncode(<String, Object?>{'notesFolder': '/OneDrive/Notes'}),
      );
    expect(
      NotesLocation.notesFolder(environment: environment),
      '/OneDrive/Notes',
    );
  }, testOn: 'linux');

  test('the index is kept among the caches', () {
    expect(
      NotesLocation.indexFolder(
        environment: <String, String>{'HOME': home.path},
      ),
      p.join(home.path, '.cache', 'aantekening-mcp'),
    );
  }, testOn: 'linux');
}
