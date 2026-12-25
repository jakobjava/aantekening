// Says under what licence each package the app is built from is, and fails
// for one that does not fit the app's own, MIT or Apache-2.0: the GPL and its
// kin, or none it can tell.
//
//   dart tool/licences.dart         names only what does not fit
//   dart tool/licences.dart --all   every package with its licence
//
// It reads the licence kept beside each package, as `flutter pub get` put
// them on this computer; nothing is fetched. Run by tool/check.dart.

import 'dart:convert';
import 'dart:io';

/// The licences that fit, and words only each has: told in this order.
const List<(String, List<String>)> _fitting = <(String, List<String>)>[
  ('Apache-2.0', <String>['Apache License', 'Version 2.0']),
  ('MPL-2.0', <String>['Mozilla Public License', 'Version 2.0']),
  (
    'BSD',
    <String>[
      'Redistribution and use in source and binary forms',
      'without modification',
    ],
  ),
  ('MIT', <String>['Permission is hereby granted, free of charge']),
  ('Zlib', <String>["This software is provided 'as-is'"]),
];

/// Words of licences that bind all that is built with them.
const List<String> _binding = <String>[
  'GNU GENERAL PUBLIC LICENSE',
  'GNU AFFERO GENERAL PUBLIC LICENSE',
  'GNU LESSER GENERAL PUBLIC LICENSE',
];

/// Our own spelling package, whose ported files keep Hunspell's licence, one
/// of three at one's choice: MPL 1.1, which binds those files alone.
const Map<String, String> _known = <String, String>{
  'aantekening_spell': 'MIT, Apache-2.0, and MPL 1.1 for Hunspell’s',
};

void main(List<String> arguments) {
  final root = File.fromUri(Platform.script).parent.parent;
  final config = File('${root.path}/.dart_tool/package_config.json');
  if (!config.existsSync()) {
    stderr.writeln('Run flutter pub get first: ${config.path} is missing.');
    exit(1);
  }
  final read = jsonDecode(config.readAsStringSync()) as Map<String, Object?>;
  final wrong = <String>[];
  for (final each in read['packages']! as List<Object?>) {
    final package = each! as Map<String, Object?>;
    final name = package['name']! as String;
    final folder = config.uri.resolve('${package['rootUri']}/');
    final licence = _known[name] ?? _licenceIn(Directory.fromUri(folder), root);
    if (licence == null) wrong.add(name);
    if (arguments.contains('--all')) {
      stdout.writeln('${name.padRight(36)} ${licence ?? '?'}');
    }
  }
  if (wrong.isEmpty) {
    stdout.writeln('Every package is under a licence that fits.');
    return;
  }
  stderr.writeln(
    'Under a licence that does not fit, or none that can be told: '
    '${wrong.join(', ')}.',
  );
  exit(1);
}

/// The licence kept in [folder], or in the folders it is in: Flutter's own
/// packages have the SDK's, and this repository's the one at its [root]. Null
/// for one that does not fit.
String? _licenceIn(Directory folder, Directory root) {
  // As addresses, which are written alike on every system.
  final here = folder.uri.toString();
  if (here.startsWith(root.uri.toString()) && !here.contains('/third_party/')) {
    return 'MIT OR Apache-2.0';
  }
  var at = folder;
  for (var up = 0; up < 4; up++) {
    for (final name in const <String>['LICENSE', 'LICENSE.md', 'LICENSE.txt']) {
      final file = File.fromUri(at.uri.resolve(name));
      if (file.existsSync()) return _told(file.readAsStringSync());
    }
    at = at.parent;
  }
  return null;
}

String? _told(String text) {
  if (_binding.any(text.contains)) return null;
  final flat = text.replaceAll(RegExp(r'\s+'), ' ');
  for (final (name, words) in _fitting) {
    if (words.every(flat.contains)) return name;
  }
  return null;
}
