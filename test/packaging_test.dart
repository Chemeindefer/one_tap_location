// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The directory the podspec and the Swift package are read from.
const String _iosDirectory = 'ios';

String _read(String path) => File(path).readAsStringSync();

String _match(String source, String pattern, String what) {
  final RegExpMatch? found = RegExp(
    pattern,
    multiLine: true,
  ).firstMatch(source);
  expect(found, isNotNull, reason: 'no $what found');
  return found!.group(1)!;
}

/// Every Swift file under [_iosDirectory] that a build has to compile, as a
/// path relative to that directory.
///
/// Package.swift is a manifest rather than a source, and is the one Swift file
/// that neither the podspec's glob nor the Swift package's target covers.
List<String> _swiftSources() {
  return <String>[
    for (final FileSystemEntity entity in Directory(
      _iosDirectory,
    ).listSync(recursive: true))
      if (entity is File &&
          entity.path.endsWith('.swift') &&
          !entity.path.endsWith('/Package.swift'))
        entity.path.substring(_iosDirectory.length + 1),
  ]..sort();
}

void main() {
  // The paths in these two files are read by a build that CI does not run.
  // The example is pinned to CocoaPods, which only warns about a license file
  // it cannot find, and no job builds the Swift package at all, so a path
  // that stops resolving is otherwise found by whoever builds the other way.
  test('the podspec points at files that exist', () {
    final String podspec = _read('$_iosDirectory/one_tap_location.podspec');

    // Every path in a podspec is relative to the directory that holds it.
    final String license = _match(
      podspec,
      r":file\s*=>\s*'([^']+)'",
      'license file in the podspec',
    );
    expect(
      File('$_iosDirectory/$license').existsSync(),
      isTrue,
      reason: '$license does not resolve from $_iosDirectory/',
    );

    final String sources = _match(
      podspec,
      r"^\s*s\.source_files\s*=\s*'([^']+)'$",
      'source_files in the podspec',
    );
    expect(sources, endsWith('/**/*.swift'));
    final String sourceDirectory = sources.substring(
      0,
      sources.length - '/**/*.swift'.length,
    );
    expect(
      _swiftSources(),
      everyElement(startsWith('$sourceDirectory/')),
      reason: 'a Swift file sits outside source_files and is not compiled',
    );
    expect(_swiftSources(), isNotEmpty);

    final String privacy = _match(
      podspec,
      r"^\s*s\.resource_bundles\s*=.*'([^']+PrivacyInfo\.xcprivacy)'",
      'privacy manifest in the podspec',
    );
    expect(File('$_iosDirectory/$privacy').existsSync(), isTrue);
  });

  test('the Swift package holds its sources where SwiftPM looks', () {
    final String manifest = _read(
      '$_iosDirectory/one_tap_location/Package.swift',
    );
    final String target = _match(
      manifest,
      r'^\s*\.target\(\n\s*name: "([^"]+)",$',
      'target in Package.swift',
    );
    // The target names no path of its own, so SwiftPM requires exactly this
    // directory. The only path in the manifest is the engine's package.
    expect(
      manifest.substring(manifest.indexOf('.target(')),
      isNot(contains('path:')),
    );
    final String sources = '$_iosDirectory/one_tap_location/Sources/$target';
    expect(
      Directory(sources).existsSync(),
      isTrue,
      reason: '$sources is where SwiftPM looks for the sources of $target',
    );
    expect(
      _swiftSources(),
      everyElement(startsWith('one_tap_location/Sources/$target/')),
    );
    expect(File('$sources/PrivacyInfo.xcprivacy').existsSync(), isTrue);
  });

  test('the podspec and the Swift package agree on the iOS version', () {
    final String podspec = _read('$_iosDirectory/one_tap_location.podspec');
    final String manifest = _read(
      '$_iosDirectory/one_tap_location/Package.swift',
    );

    expect(
      _match(manifest, r'^\s*\.iOS\("([^"]+)"\)$', 'platform in Package.swift'),
      _match(
        podspec,
        r"^\s*s\.platform\s*=\s*:ios,\s*'([^']+)'$",
        'platform in the podspec',
      ),
    );
  });
}
