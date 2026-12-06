// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:flutter_test/flutter_test.dart';
import 'package:one_tap_location/one_tap_location.dart';

final DateTime _timestamp = DateTime.utc(2026, 9, 16, 22, 26, 34);

/// A position with every field set, and one field at a time changed by the
/// tests that compare positions.
///
/// Built rather than written out so that no comparison can pass because the
/// two sides are the same constant.
OneTapPosition _position({
  double latitude = 41.0082,
  double longitude = 28.9784,
  DateTime? timestamp,
  bool isPrecise = true,
  double? horizontalAccuracy = 5,
  double? altitude = 62.5,
}) {
  return OneTapPosition(
    latitude: latitude,
    longitude: longitude,
    timestamp: timestamp ?? _timestamp,
    isPrecise: isPrecise,
    horizontalAccuracy: horizontalAccuracy,
    altitude: altitude,
  );
}

OneTapLocationException _exception(
  OneTapLocationErrorCode code, [
  String? message,
]) {
  return OneTapLocationException(code, message);
}

void main() {
  test('describes every field of a position', () {
    expect(
      _position().toString(),
      'OneTapPosition(41.0082, 28.9784, precise, '
      'timestamp: 2026-09-16 22:26:34.000Z, horizontalAccuracy: 5.0, '
      'altitude: 62.5)',
    );
    expect(
      OneTapPosition(
        latitude: 41,
        longitude: 29,
        timestamp: DateTime.utc(2026),
        isPrecise: false,
      ).toString(),
      'OneTapPosition(41.0, 29.0, approximate, '
      'timestamp: 2026-01-01 00:00:00.000Z)',
    );
  });

  test('compares positions by value', () {
    final OneTapPosition position = _position();

    expect(position, _position());
    expect(position.hashCode, _position().hashCode);

    for (final OneTapPosition other in <OneTapPosition>[
      _position(latitude: 41.0083),
      _position(longitude: 28.9785),
      _position(timestamp: DateTime.utc(2026, 9, 16, 22, 26, 35)),
      _position(isPrecise: false),
      _position(horizontalAccuracy: null),
      _position(altitude: null),
    ]) {
      expect(position, isNot(other), reason: '$other');
      expect(position.hashCode, isNot(other.hashCode), reason: '$other');
    }
  });

  test('compares exceptions by value', () {
    final OneTapLocationException exception = _exception(
      OneTapLocationErrorCode.locationUnavailable,
      'No position.',
    );

    expect(
      exception,
      _exception(OneTapLocationErrorCode.locationUnavailable, 'No position.'),
    );
    expect(
      exception.hashCode,
      _exception(
        OneTapLocationErrorCode.locationUnavailable,
        'No position.',
      ).hashCode,
    );

    for (final OneTapLocationException other in <OneTapLocationException>[
      _exception(OneTapLocationErrorCode.unknown, 'No position.'),
      _exception(OneTapLocationErrorCode.locationUnavailable, 'No fix.'),
      _exception(OneTapLocationErrorCode.locationUnavailable),
    ]) {
      expect(exception, isNot(other), reason: '$other');
      expect(exception.hashCode, isNot(other.hashCode), reason: '$other');
    }

    expect(
      exception.toString(),
      'OneTapLocationException(locationUnavailable, No position.)',
    );
    expect(
      _exception(OneTapLocationErrorCode.locationServicesDisabled).toString(),
      'OneTapLocationException(locationServicesDisabled)',
    );
  });

  test('compares results by value', () {
    final OneTapLocationResult granted = OneTapLocationGranted(_position());
    final OneTapLocationResult denied = OneTapLocationDenied();
    final OneTapLocationResult failed = OneTapLocationFailed(
      _exception(OneTapLocationErrorCode.locationUnavailable),
    );

    expect(granted, OneTapLocationGranted(_position()));
    expect(granted.hashCode, OneTapLocationGranted(_position()).hashCode);
    expect(granted, isNot(OneTapLocationGranted(_position(altitude: null))));
    expect(
      granted.hashCode,
      isNot(OneTapLocationGranted(_position(altitude: null)).hashCode),
    );

    expect(denied, OneTapLocationDenied());
    expect(denied.hashCode, OneTapLocationDenied().hashCode);

    expect(
      failed,
      OneTapLocationFailed(
        _exception(OneTapLocationErrorCode.locationUnavailable),
      ),
    );
    expect(
      failed.hashCode,
      OneTapLocationFailed(
        _exception(OneTapLocationErrorCode.locationUnavailable),
      ).hashCode,
    );
    expect(
      failed,
      isNot(OneTapLocationFailed(_exception(OneTapLocationErrorCode.unknown))),
    );
    expect(
      failed.hashCode,
      isNot(
        OneTapLocationFailed(
          _exception(OneTapLocationErrorCode.unknown),
        ).hashCode,
      ),
    );

    const List<int> everyKind = <int>[0, 1, 2];
    final List<OneTapLocationResult> kinds = <OneTapLocationResult>[
      granted,
      denied,
      failed,
    ];
    for (final int kind in everyKind) {
      for (final int other in everyKind) {
        if (kind != other) {
          expect(
            kinds[kind],
            isNot(kinds[other]),
            reason: '${kinds[kind]} and ${kinds[other]}',
          );
        }
      }
    }
  });

  test('describes every result', () {
    expect(
      OneTapLocationGranted(_position()).toString(),
      'OneTapLocationGranted(OneTapPosition(41.0082, 28.9784, precise, '
      'timestamp: 2026-09-16 22:26:34.000Z, horizontalAccuracy: 5.0, '
      'altitude: 62.5))',
    );
    expect(OneTapLocationDenied().toString(), 'OneTapLocationDenied()');
    expect(
      OneTapLocationFailed(
        _exception(OneTapLocationErrorCode.locationServicesDisabled),
      ).toString(),
      'OneTapLocationFailed('
      'OneTapLocationException(locationServicesDisabled))',
    );
  });
}
