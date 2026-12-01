import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android launcher label uses the official brand', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:label="ZmojejBiblioteki"'));
  });

  test('web title, main heading and install metadata use the official brand',
      () {
    final page = File('web/index.html').readAsStringSync();
    expect(page, contains('<title>ZmojejBiblioteki</title>'));
    expect(page, contains('<h1>ZmojejBiblioteki</h1>'));
    expect(page, isNot(contains('Moja Biblioteka')));
    final manifest =
        jsonDecode(File('web/manifest.webmanifest').readAsStringSync()) as Map;
    expect(manifest['name'], 'ZmojejBiblioteki');
    expect(manifest['short_name'], 'ZmojejBiblioteki');
  });
}
