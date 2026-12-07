// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The files that carry the version of the package, and the pattern that reads
/// it from each of them. A release moves the version in every one of them.
const Map<String, String> versionedFiles = <String, String>{
  'ios/one_tap_location.podspec': r"^\s*s\.version\s*=\s*'(\S+)'$",
  'example/lib/src/plugin_version.dart':
      r"^const String pluginVersion = '(\S+)';$",
};

/// The file that stamps the version the screenshots were recorded at, and the
/// pattern that reads it.
///
/// The screenshots carry the version in the header of the example, and they
/// are recorded by hand on three devices, so they are re-recorded when the
/// minor series moves rather than at every release: a patch changes nothing
/// they show. The stamp is what makes a release that moves the series and
/// forgets them fail here instead of on pub.dev.
const String screenshotStampFile = 'doc/screenshots/RECORDED.md';
const String screenshotStampPattern = r'^Recorded for version: (\S+)$';

/// The major and minor of a version, which is the series it belongs to.
String series(String version) => version.split('.').take(2).join('.');

void main() {
  test('every file that carries the version agrees with the pubspec', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final RegExpMatch? declared = RegExp(
      r'^version: (\S+)$',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(declared, isNotNull, reason: 'pubspec.yaml declares no version');
    final String version = declared!.group(1)!;

    for (final MapEntry<String, String> entry in versionedFiles.entries) {
      final File file = File(entry.key);
      expect(
        file.existsSync(),
        isTrue,
        reason: '${entry.key} is missing; update versionedFiles',
      );
      final RegExpMatch? found = RegExp(
        entry.value,
        multiLine: true,
      ).firstMatch(file.readAsStringSync());
      expect(
        found,
        isNotNull,
        reason: 'no version found in ${entry.key}; update versionedFiles',
      );
      expect(
        found!.group(1),
        version,
        reason: '${entry.key} is not at the version of the pubspec',
      );
    }
  });

  test('the screenshots were recorded in the series being released', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    final String version = RegExp(
      r'^version: (\S+)$',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1)!;

    final File file = File(screenshotStampFile);
    expect(
      file.existsSync(),
      isTrue,
      reason: '$screenshotStampFile is missing',
    );
    final RegExpMatch? found = RegExp(
      screenshotStampPattern,
      multiLine: true,
    ).firstMatch(file.readAsStringSync());
    expect(
      found,
      isNotNull,
      reason: 'no version found in $screenshotStampFile',
    );
    expect(
      series(found!.group(1)!),
      series(version),
      reason:
          'the screenshots were recorded in another series than the one being '
          'released; record them again',
    );
  });

  test('the changelog has an entry for the version of the pubspec', () {
    final RegExpMatch? declared = RegExp(
      r'^version: (\S+)$',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync());
    final String version = declared!.group(1)!;

    expect(
      File('CHANGELOG.md').readAsLinesSync().first,
      '## $version',
      reason: 'the changelog does not open with the version being released',
    );
  });
}
