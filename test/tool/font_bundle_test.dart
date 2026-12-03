// The app draws its own icons (lib/ui/icons.dart), so the bundle carries only
// the fonts pubspec.yaml declares: no Material icon font (1.6 MB that the
// icon tree shaker cannot shrink when no glyph of it is used) and no
// Cupertino icon font.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the bundle carries only the app’s own fonts', () async {
    final manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    );
    expect(manifest, isA<List<Object?>>());
    final families = [
      for (final entry in manifest as List<Object?>)
        (entry as Map<String, Object?>)['family'],
    ];
    expect(families, unorderedEquals(['Anton', 'IBM Plex Mono']));
  });

  test('no code asks for a glyph from an icon font the app does not ship', () {
    // Icons.add, CupertinoIcons.add, or an IconData naming either font.
    final iconFont = RegExp(
      r'\b(?:Cupertino)?Icons\.[a-z]\w*|MaterialIcons|CupertinoIcons',
    );
    final uses = <String>[];
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'));
    for (final file in sources) {
      for (final (index, line) in file.readAsLinesSync().indexed) {
        final code = line.replaceFirst(RegExp(r'//.*$'), '');
        if (iconFont.hasMatch(code)) uses.add('${file.path}:${index + 1}');
      }
    }
    expect(uses, isEmpty, reason: 'draw the icon in lib/ui/icons.dart instead');
  });
}
