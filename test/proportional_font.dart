import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app font (Plus Jakarta Sans via google_fonts) is fetched at runtime
/// and is unavailable in tests, which would fall back to the square-glyph
/// test font and make every width check meaningless. Register the SDK's
/// bundled Roboto under the app's family name so text has real proportions.
Future<void> loadProportionalFont() async {
  // flutter_tester lives in <sdk>/bin/cache/artifacts/engine/<platform>/.
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent.path;
  final fonts = '$artifacts${Platform.pathSeparator}material_fonts';
  Future<ByteData> read(String name) async {
    final f = File('$fonts${Platform.pathSeparator}$name');
    if (!f.existsSync()) {
      fail('Roboto not found at ${f.path}; cannot measure text widths.');
    }
    return ByteData.sublistView(await f.readAsBytes());
  }

  for (final family in [
    'PlusJakartaSans',
    'PlusJakartaSans_regular',
    'PlusJakartaSans_500',
    'PlusJakartaSans_600',
    'PlusJakartaSans_700',
  ]) {
    final loader = FontLoader(family)
      ..addFont(read('roboto-regular.ttf'))
      ..addFont(read('roboto-medium.ttf'))
      ..addFont(read('roboto-bold.ttf'));
    await loader.load();
  }
}
