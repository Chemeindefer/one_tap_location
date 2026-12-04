// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// Pixel reference for the fallback button. The cases that pass explicit
// colors must not change when the button stops depending on Material; the
// cases that rely on an ambient theme are expected to.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:one_tap_location/one_tap_location.dart';
import 'package:one_tap_location/src/fallback_button.dart';

const Key _boundary = Key('golden');

const Color _background = Color(0xFF5B21B6);
const Color _foreground = Color(0xFFFFF7ED);

Widget _harness(
  Widget child, {
  required Size size,
  ThemeData? theme,
  TextDirection textDirection = TextDirection.ltr,
  Brightness platformBrightness = Brightness.light,
}) {
  Widget tree = SizedBox.fromSize(size: size, child: child);
  if (theme != null) {
    tree = Theme(data: theme, child: tree);
  }
  return MediaQuery(
    data: MediaQueryData(platformBrightness: platformBrightness),
    child: Directionality(
      textDirection: textDirection,
      child: Center(
        child: RepaintBoundary(
          key: _boundary,
          child: ColoredBox(
            color: const Color(0xFFFFFFFF),
            child: Padding(padding: const EdgeInsets.all(16), child: tree),
          ),
        ),
      ),
    ),
  );
}

void main() {
  Future<void> golden(
    WidgetTester tester,
    String name,
    Widget child, {
    required Size size,
    ThemeData? theme,
    TextDirection textDirection = TextDirection.ltr,
    Brightness platformBrightness = Brightness.light,
  }) async {
    await tester.pumpWidget(
      _harness(
        child,
        size: size,
        theme: theme,
        textDirection: textDirection,
        platformBrightness: platformBrightness,
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byKey(_boundary), matchesGoldenFile('goldens/$name.png'));
  }

  FallbackLocationButton button({
    OneTapLocationButtonStyle style = const OneTapLocationButtonStyle(),
    VoidCallback? onPressed = _noop,
    String? label,
    bool? showsLabel,
    bool showsIcon = true,
  }) {
    return FallbackLocationButton(
      style: style,
      onPressed: onPressed,
      label: label,
      showsLabel: showsLabel,
      showsIcon: showsIcon,
    );
  }

  group('explicit colors (must not change)', () {
    testWidgets('small stadium with label', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_small_stadium',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
        ),
        size: const Size(180, 48),
      );
    });

    testWidgets('medium stadium with label', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_medium_stadium',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
        ),
        size: const Size(240, 72),
      );
    });

    testWidgets('large stadium with label', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_large_stadium',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
        ),
        size: const Size(320, 120),
      );
    });

    testWidgets('rounded corner', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_corner_12',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
            cornerRadius: 12,
          ),
        ),
        size: const Size(220, 56),
      );
    });

    testWidgets('stroke', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_stroke',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
            androidStrokeColor: Color(0xFF111827),
            androidStrokeWidth: 2,
          ),
        ),
        size: const Size(220, 56),
      );
    });

    testWidgets('stroke wider than the system draws is clamped', (
      WidgetTester tester,
    ) async {
      await golden(
        tester,
        'explicit_stroke_clamped',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
            androidStrokeColor: Color(0xFF111827),
            androidStrokeWidth: 10,
          ),
        ),
        size: const Size(220, 56),
      );
    });

    testWidgets('icon only', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_icon_only',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
          showsLabel: false,
        ),
        size: const Size(48, 48),
      );
    });

    testWidgets('label without icon', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_label_no_icon',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
          showsIcon: false,
        ),
        size: const Size(220, 56),
      );
    });

    testWidgets('narrow keeps the icon and clips the label', (
      WidgetTester tester,
    ) async {
      await golden(
        tester,
        'explicit_narrow',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
        ),
        size: const Size(84, 48),
      );
    });

    testWidgets('disabled keeps its look', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_disabled',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
          onPressed: null,
        ),
        size: const Size(220, 56),
      );
    });

    testWidgets('right to left', (WidgetTester tester) async {
      await golden(
        tester,
        'explicit_rtl',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
        ),
        size: const Size(220, 56),
        textDirection: TextDirection.rtl,
      );
    });

    testWidgets('a long label is cut off with an ellipsis', (
      WidgetTester tester,
    ) async {
      await golden(
        tester,
        'explicit_long_label',
        button(
          style: const OneTapLocationButtonStyle(
            backgroundColor: _background,
            foregroundColor: _foreground,
          ),
          label: 'Share my precise location right now please',
        ),
        size: const Size(220, 56),
      );
    });
  });

  group('ambient theme (expected to change)', () {
    testWidgets('no theme at all', (WidgetTester tester) async {
      await golden(tester, 'theme_absent', button(), size: const Size(220, 56));
    });

    testWidgets('light theme with a custom seed', (WidgetTester tester) async {
      await golden(
        tester,
        'theme_custom_light',
        button(),
        size: const Size(220, 56),
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00695C)),
        ),
      );
    });

    testWidgets('dark theme', (WidgetTester tester) async {
      await golden(
        tester,
        'theme_dark',
        button(),
        size: const Size(220, 56),
        theme: ThemeData(brightness: Brightness.dark),
        platformBrightness: Brightness.dark,
      );
    });
  });
}

void _noop() {}
