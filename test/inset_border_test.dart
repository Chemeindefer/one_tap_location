// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:one_tap_location/src/fallback_button.dart' show InsetBorder;

const Rect _rect = Rect.fromLTWH(0, 0, 200, 48);

/// [_rect] with the inset of [_border] taken off every side.
const Rect _insetRect = Rect.fromLTWH(4, 4, 192, 40);

const StadiumBorder _stadium = StadiumBorder(
  side: BorderSide(color: Color(0xFF102040), width: 2),
);

final InsetBorder _border = InsetBorder(_stadium, 4);

/// The rounded rectangle that [painter] draws.
///
/// Both borders draw themselves with one call, so this is the whole of what
/// either painted, and the inset is the difference between the two.
RRect drawnRRect(void Function(Canvas canvas) painter) {
  final TestRecordingCanvas canvas = TestRecordingCanvas();
  painter(canvas);
  final Invocation call = canvas.invocations.single.invocation;
  expect(call.memberName, #drawRRect);
  return call.positionalArguments.first as RRect;
}

void main() {
  test('draws its outline where the border it wraps would, inset', () {
    expect(
      drawnRRect((Canvas canvas) => _border.paint(canvas, _rect)),
      drawnRRect((Canvas canvas) => _stadium.paint(canvas, _insetRect)),
    );
    expect(
      drawnRRect((Canvas canvas) => _border.paint(canvas, _rect)),
      isNot(drawnRRect((Canvas canvas) => _stadium.paint(canvas, _rect))),
    );
  });

  test('fills where the border it wraps would, inset', () {
    final Paint paint = Paint()..color = const Color(0xFFE8DEF8);

    expect(_border.preferPaintInterior, _stadium.preferPaintInterior);
    expect(
      drawnRRect(
        (Canvas canvas) => _border.paintInterior(canvas, _rect, paint),
      ),
      drawnRRect(
        (Canvas canvas) => _stadium.paintInterior(canvas, _insetRect, paint),
      ),
    );
    expect(
      drawnRRect(
        (Canvas canvas) => _border.paintInterior(canvas, _rect, paint),
      ),
      isNot(
        drawnRRect(
          (Canvas canvas) => _stadium.paintInterior(canvas, _rect, paint),
        ),
      ),
    );
  });

  test('reports both of its paths inside the inset', () {
    expect(
      _border.getOuterPath(_rect).getBounds(),
      _stadium.getOuterPath(_insetRect).getBounds(),
    );
    expect(
      _border.getInnerPath(_rect).getBounds(),
      _stadium.getInnerPath(_insetRect).getBounds(),
    );
    // The inner path is within the outline, which is within the inset.
    expect(
      _insetRect.contains(_border.getInnerPath(_rect).getBounds().topLeft),
      isTrue,
    );
    expect(
      _border.getInnerPath(_rect).getBounds(),
      isNot(_stadium.getInnerPath(_rect).getBounds()),
    );
  });

  test('takes no space from the content, so the whole area is tappable', () {
    // The inset is not padding: the button fills the area it is given and is
    // tapped anywhere in it, the space around the visible shape included.
    expect(_border.dimensions, _stadium.dimensions);
    expect(_border.dimensions, const EdgeInsets.all(2));
  });

  test('clamps its inset to the area instead of inverting it', () {
    const Rect small = Rect.fromLTWH(10, 20, 6, 4);

    // Each axis stops at the middle of the area on its own, so an area
    // narrower than twice the inset leaves a shape of no width rather than one
    // of negative width.
    expect(
      drawnRRect(
        (Canvas canvas) => InsetBorder(_stadium, 8).paint(canvas, small),
      ),
      drawnRRect(
        (Canvas canvas) =>
            _stadium.paint(canvas, const Rect.fromLTRB(13, 22, 13, 22)),
      ),
    );
  });

  test('keeps the inset through the ways a shape is derived', () {
    const BorderSide thick = BorderSide(color: Color(0xFF102040), width: 5);

    expect(
      _border.copyWith(side: thick),
      InsetBorder(const StadiumBorder(side: thick), 4),
    );
    expect(
      _border.scale(2),
      InsetBorder(
        const StadiumBorder(
          side: BorderSide(color: Color(0xFF102040), width: 4),
        ),
        8,
      ),
    );
    expect(
      ShapeBorder.lerp(InsetBorder(_stadium, 0), _border, 0.5),
      InsetBorder(_stadium, 2),
    );
  });
}
