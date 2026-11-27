import 'dart:io';

import 'package:agrolink/features/settings/domain/app_releases.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la versión actual coincide con pubspec.yaml y no se repiten versiones', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*([0-9.]+)', multiLine: true).firstMatch(pubspec);
    expect(match?.group(1), currentAppVersion);
    final versions = appReleases.map((r) => r.version).toList();
    expect(versions.toSet().length, versions.length);
    expect(appReleases.every((r) => r.changes.isNotEmpty), isTrue);
  });
}
