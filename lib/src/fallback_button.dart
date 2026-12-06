// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'style.dart';

/// The space that the system button on Android leaves between each side of
/// the button and its visible shape. The whole button still receives taps.
const double _androidShapeInset = 4;

/// The widest outline that the system button draws.
const double _maxStrokeWidth = 3;

/// How long the visible shape takes to reach its pressed corners, and the
/// curve it follows, both as Material draws a button.
const Duration _shapeDuration = Duration(milliseconds: 200);
const Curve _shapeCurve = Curves.fastOutSlowIn;

/// How long a button activated from a keyboard stays pressed.
const Duration _keyboardPressDuration = Duration(milliseconds: 100);

/// The Material 3 baseline secondary container, which is what the fallback
/// button used to read from the ambient theme.
const Color _lightBackground = Color(0xFFE8DEF8);
const Color _lightForeground = Color(0xFF4A4458);
const Color _darkBackground = Color(0xFF4A4458);
const Color _darkForeground = Color(0xFFE8DEF8);

/// The state layer, as a Material 3 filled button draws it over its fill.
const double _pressedStateLayerOpacity = 0.1;
const double _hoveredStateLayerOpacity = 0.08;
const double _focusedStateLayerOpacity = 0.1;

/// The sizes of the content follow Material 3, whose three geometries agree on
/// every one of these styles apart from the baseline they align text on, which
/// only matters to a row that aligns its children on their baselines. This one
/// centers them, so one table covers every script.
const TextStyle _smallTextStyle = TextStyle(
  inherit: false,
  fontSize: 14,
  fontWeight: FontWeight.w500,
  letterSpacing: 0.1,
  height: 1.43,
  textBaseline: TextBaseline.alphabetic,
  leadingDistribution: TextLeadingDistribution.even,
);
const TextStyle _mediumTextStyle = TextStyle(
  inherit: false,
  fontSize: 16,
  fontWeight: FontWeight.w500,
  letterSpacing: 0.15,
  height: 1.50,
  textBaseline: TextBaseline.alphabetic,
  leadingDistribution: TextLeadingDistribution.even,
);
const TextStyle _largeTextStyle = TextStyle(
  inherit: false,
  fontSize: 24,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  height: 1.33,
  textBaseline: TextBaseline.alphabetic,
  leadingDistribution: TextLeadingDistribution.even,
);

/// The sizes of the content of the system button, which follow the sizes of
/// Material 3 buttons.
///
/// The system button on Android is at most 136 logical pixels tall, so its
/// visible shape is never tall enough for the extra large size.
enum _ContentSize {
  small(iconSize: 20, iconLabelGap: 4, maxPadding: 16),
  medium(iconSize: 24, iconLabelGap: 8, maxPadding: 24),
  large(iconSize: 32, iconLabelGap: 12, maxPadding: 48);

  const _ContentSize({
    required this.iconSize,
    required this.iconLabelGap,
    required this.maxPadding,
  });

  /// The size for a visible shape whose shorter side is [extent] logical
  /// pixels long.
  factory _ContentSize.forExtent(double extent) {
    if (extent < 56) {
      return small;
    }
    return extent < 96 ? medium : large;
  }

  final double iconSize;

  final double iconLabelGap;

  /// The largest space between the visible shape and the content.
  final double maxPadding;

  TextStyle get textStyle {
    return switch (this) {
      small => _smallTextStyle,
      medium => _mediumTextStyle,
      large => _largeTextStyle,
    };
  }

  /// The corner radius of a pressed visible shape whose shorter side is
  /// [extent] logical pixels long, unless the style sets one.
  static double pressedCornerRadiusFor(double extent) {
    if (extent <= 48) {
      return 8;
    }
    return extent <= 76 ? 12 : 16;
  }
}

/// A button that resembles the system location button.
///
/// Shown on Android versions without the system location button, and in place
/// of the system button while a fake is installed in a test.
class FallbackLocationButton extends StatelessWidget {
  /// Creates a fallback button that looks as [style] describes.
  const FallbackLocationButton({
    super.key,
    required this.style,
    required this.onPressed,
    this.label,
    this.showsLabel,
    this.showsIcon = true,
    this.shapeInset = _androidShapeInset,
  });

  /// The appearance of the button.
  final OneTapLocationButtonStyle style;

  /// Called when the button is tapped; null while a request is in progress.
  final VoidCallback? onPressed;

  /// The text of the button.
  ///
  /// When null, the button shows [OneTapLocationButtonStyle.androidFallbackLabel]
  /// or the English text of [OneTapLocationButtonStyle.androidLabel].
  final String? label;

  /// Whether the button shows its text next to its icon.
  ///
  /// When null, the button shows its text unless
  /// [OneTapLocationButtonStyle.androidLabel] is
  /// [AndroidLocationButtonLabel.none].
  final bool? showsLabel;

  /// Whether the button shows its icon next to its text.
  ///
  /// A button without text always shows its icon.
  final bool showsIcon;

  /// The space between each side of the button and its visible shape, in
  /// logical pixels.
  final double shapeInset;

  @override
  Widget build(BuildContext context) {
    final Brightness brightness =
        MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.light;
    final bool isDark = brightness == Brightness.dark;
    final Color backgroundColor =
        style.backgroundColor ?? (isDark ? _darkBackground : _lightBackground);
    final Color foregroundColor =
        style.foregroundColor ?? (isDark ? _darkForeground : _lightForeground);
    final Color? strokeColor = style.androidStrokeColor;
    final double strokeWidth = math.min(
      style.androidStrokeWidth ?? 0,
      _maxStrokeWidth,
    );
    // Like the system button, the button has no outline without a color.
    final BorderSide side = strokeColor != null && strokeWidth > 0
        ? BorderSide(color: strokeColor, width: strokeWidth)
        : BorderSide.none;
    final String label =
        this.label ??
        style.androidFallbackLabel ??
        englishAndroidLabel(style.androidLabel);
    final bool showsLabel =
        this.showsLabel ??
        style.androidLabel != AndroidLocationButtonLabel.none;
    OutlinedBorder shapeFor(double? cornerRadius) {
      return InsetBorder(
        cornerRadius == null
            ? StadiumBorder(side: side)
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(cornerRadius),
                side: side,
              ),
        shapeInset,
      );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size shapeSize = constraints
            .deflate(EdgeInsets.all(shapeInset))
            .biggest;
        // Like the system button, the content grows with the shorter side of
        // the visible shape, so that a tall and narrow button does not clip it.
        final double extent = shapeSize.shortestSide;
        final _ContentSize contentSize = _ContentSize.forExtent(extent);
        final OutlinedBorder shape = shapeFor(style.cornerRadius);
        final OutlinedBorder pressedShape = shapeFor(
          style.androidPressedCornerRadius ??
              _ContentSize.pressedCornerRadiusFor(extent),
        );
        // Like the system button, a narrow button keeps its icon and cuts the
        // label off, so the padding gives way before the icon does.
        final double contentPadding = showsLabel
            ? clampDouble(
                (shapeSize.width - contentSize.iconSize) / 2,
                0,
                contentSize.maxPadding,
              )
            : 0;
        return _FallbackButtonSurface(
          onPressed: onPressed,
          size: constraints.biggest,
          backgroundColor: backgroundColor,
          foregroundColor: foregroundColor,
          shape: shape,
          pressedShape: pressedShape,
          padding: EdgeInsets.symmetric(
            horizontal: showsLabel ? shapeInset + contentPadding : 0,
          ),
          textStyle: contentSize.textStyle,
          iconSize: contentSize.iconSize,
          child: showsLabel
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (showsIcon) const _LocationIcon(),
                    // The gap disappears together with the label.
                    Flexible(
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: showsIcon ? contentSize.iconLabelGap : 0,
                        ),
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                )
              : Semantics(label: label, child: const _LocationIcon()),
        );
      },
    );
  }
}

/// Draws the fallback button, and answers a pointer, a keyboard and a screen
/// reader.
///
/// The button is drawn here rather than with a Material filled button so that
/// the package does not carry a design system into applications that do not
/// use one. The fill, the outline, the state layer, the corner radius it takes
/// while pressed and the typography of its label all follow Material 3, which
/// is what the system button on Android follows.
///
/// A press does not spread an ink ripple. Material draws that with a fragment
/// shader that ships inside the Material library and that nothing outside it
/// loads, and the press feedback of the system button is the corner radius,
/// which this button takes.
class _FallbackButtonSurface extends StatefulWidget {
  const _FallbackButtonSurface({
    required this.onPressed,
    required this.size,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.shape,
    required this.pressedShape,
    required this.padding,
    required this.textStyle,
    required this.iconSize,
    required this.child,
  });

  /// Called when the button is tapped; null while a request is in progress.
  final VoidCallback? onPressed;

  /// The size the button fills.
  final Size size;

  /// The fill of the visible shape.
  final Color backgroundColor;

  /// The color of the label, the icon and the state layer.
  final Color foregroundColor;

  /// The visible shape at rest.
  final OutlinedBorder shape;

  /// The visible shape while the button is held down.
  final OutlinedBorder pressedShape;

  /// The space between the visible shape and the content.
  final EdgeInsetsGeometry padding;

  /// The typography of the label.
  final TextStyle textStyle;

  /// The side of the square the icon is drawn in.
  final double iconSize;

  /// The label, the icon, or both.
  final Widget child;

  @override
  State<_FallbackButtonSurface> createState() => _FallbackButtonSurfaceState();
}

class _FallbackButtonSurfaceState extends State<_FallbackButtonSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _shapeDuration,
  );
  late final CurvedAnimation _press = CurvedAnimation(
    parent: _controller,
    curve: _shapeCurve,
    reverseCurve: _shapeCurve.flipped,
  );

  Timer? _keyboardPress;
  bool _pressed = false;
  bool _hovered = false;
  bool _focused = false;
  late FocusHighlightMode _highlightMode;

  bool get _enabled => widget.onPressed != null;

  /// Whether the focus is drawn, which a focus that a touch moved last is
  /// not, as Material draws the focus of a button.
  bool get _showsFocus =>
      _focused && _highlightMode == FocusHighlightMode.traditional;

  @override
  void initState() {
    super.initState();
    _highlightMode = FocusManager.instance.highlightMode;
    FocusManager.instance.addHighlightModeListener(_handleHighlightModeChange);
  }

  @override
  void didUpdateWidget(_FallbackButtonSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pressed && !_enabled) {
      // The callbacks that end a press go with the tap the button no longer
      // answers, so the press ends here instead. This sets the field rather
      // than calling setState, because the framework is already rebuilding
      // the button, and the gesture recognizer it is about to dispose
      // reports the cancel in the middle of that build.
      _keyboardPress?.cancel();
      _pressed = false;
      _controller.reverse();
    }
  }

  void _handleHighlightModeChange(FocusHighlightMode mode) {
    if (mounted) {
      setState(() {
        _highlightMode = mode;
      });
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(
      _handleHighlightModeChange,
    );
    _keyboardPress?.cancel();
    _press.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _setPressed(bool value) {
    if (_pressed == value) {
      return;
    }
    setState(() {
      _pressed = value;
    });
    if (value) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  void _handleTap() {
    Feedback.forTap(context);
    widget.onPressed!();
  }

  Object? _handleActivate(Intent intent) {
    if (!_enabled) {
      return null;
    }
    // A key press has no beginning and end to follow, so the button shows
    // that it was pressed for a moment. The moment outlasts the tap that
    // disables the button, so that the key press is answered at all.
    _setPressed(true);
    _keyboardPress?.cancel();
    _keyboardPress = Timer(_keyboardPressDuration, () {
      if (mounted) {
        _setPressed(false);
      }
    });
    _handleTap();
    return null;
  }

  /// The layer drawn over the fill, as the Material 3 state layers are drawn.
  ///
  /// The table gives one opacity per state, and a button that is in more than
  /// one of them draws the strongest of their layers. The pressed layer
  /// follows the corners, so that both halves of a press appear and fade
  /// together.
  ///
  /// A disabled button keeps its focus layer, because it stays focusable while
  /// a request is in progress and a keyboard user must still see where the
  /// focus is. It shows nothing for a pointer it does not answer.
  Color? _stateLayer() {
    double opacity = 0;
    if (_enabled && _hovered) {
      opacity = _hoveredStateLayerOpacity;
    }
    if (_showsFocus) {
      opacity = math.max(opacity, _focusedStateLayerOpacity);
    }
    // A press is only ever under way if it began while the button answered
    // taps, so it fades out with the corners even when the tap it carried
    // has just put a request in progress.
    opacity = math.max(opacity, _pressedStateLayerOpacity * _press.value);
    if (opacity == 0) {
      return null;
    }
    return widget.foregroundColor.withValues(alpha: opacity);
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = DefaultTextStyle(
      style: widget.textStyle.copyWith(color: widget.foregroundColor),
      child: IconTheme.merge(
        data: IconThemeData(
          size: widget.iconSize,
          color: widget.foregroundColor,
        ),
        child: Padding(
          padding: widget.padding,
          child: Center(child: widget.child),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: true,
      enabled: _enabled,
      child: Actions(
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: _handleActivate,
          ),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
            onInvoke: _handleActivate,
          ),
        },
        child: Focus(
          onFocusChange: (bool value) {
            setState(() {
              _focused = value;
            });
          },
          child: MouseRegion(
            // Material shows the hand over a button on the web alone, so that
            // a button in an application keeps the pointer of its platform.
            // This package runs on Android and on iOS.
            cursor: SystemMouseCursors.basic,
            onEnter: (PointerEnterEvent event) {
              setState(() {
                _hovered = true;
              });
            },
            onExit: (PointerExitEvent event) {
              setState(() {
                _hovered = false;
              });
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: _enabled
                  ? (TapDownDetails details) => _setPressed(true)
                  : null,
              onTapUp: _enabled
                  ? (TapUpDetails details) => _setPressed(false)
                  : null,
              onTapCancel: _enabled ? () => _setPressed(false) : null,
              onTap: _enabled ? _handleTap : null,
              child: ConstrainedBox(
                constraints: BoxConstraints.tight(widget.size),
                child: AnimatedBuilder(
                  animation: _press,
                  builder: (BuildContext context, Widget? child) {
                    // At either end the button draws the shape it was
                    // given, rather than an interpolation that is not equal
                    // to it however it paints.
                    final OutlinedBorder shape = switch (_press.value) {
                      0 => widget.shape,
                      1 => widget.pressedShape,
                      final double t =>
                        ShapeBorder.lerp(widget.shape, widget.pressedShape, t)!
                            as OutlinedBorder,
                    };
                    final OutlinedBorder fill = shape.copyWith(
                      side: BorderSide.none,
                    );
                    // The outline goes over the fill but under the state
                    // layer and the content, which is where Material draws
                    // the outline of a button.
                    final Color? stateLayer = _stateLayer();
                    return DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: fill,
                        color: widget.backgroundColor,
                      ),
                      child: DecoratedBox(
                        decoration: ShapeDecoration(shape: shape),
                        child: stateLayer == null
                            ? child
                            : DecoratedBox(
                                decoration: ShapeDecoration(
                                  shape: fill,
                                  color: stateLayer,
                                ),
                                child: child,
                              ),
                      ),
                    );
                  },
                  child: content,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The English text of the system button on Android for [label].
///
/// A button without text uses the text of
/// [AndroidLocationButtonLabel.preciseLocation] for its semantics.
String englishAndroidLabel(AndroidLocationButtonLabel label) {
  return switch (label) {
    AndroidLocationButtonLabel.none ||
    AndroidLocationButtonLabel.preciseLocation => 'Precise location',
    AndroidLocationButtonLabel.usePreciseLocation => 'Use precise location',
    AndroidLocationButtonLabel.sharePreciseLocation => 'Share precise location',
    AndroidLocationButtonLabel.nearMyPreciseLocation =>
      'Near my precise location',
    AndroidLocationButtonLabel.nearYourPreciseLocation =>
      'Near your precise location',
  };
}

/// The English text of the system button on iOS for [label].
///
/// A button without text uses the text of
/// [IOSLocationButtonLabel.currentLocation] for its semantics.
String englishIOSLabel(IOSLocationButtonLabel label) {
  return switch (label) {
    IOSLocationButtonLabel.none ||
    IOSLocationButtonLabel.currentLocation => 'Current Location',
    IOSLocationButtonLabel.sendCurrentLocation => 'Send Current Location',
    IOSLocationButtonLabel.sendMyCurrentLocation => 'Send My Current Location',
    IOSLocationButtonLabel.shareCurrentLocation => 'Share Current Location',
    IOSLocationButtonLabel.shareMyCurrentLocation =>
      'Share My Current Location',
  };
}

/// Draws [border] inside the area it is given, leaving [inset] logical pixels
/// on every side.
///
/// A button with this shape receives taps in the whole area, including the
/// space around the visible shape.
@immutable
class InsetBorder extends OutlinedBorder {
  /// Creates a border that draws [border] inset by [inset] on every side.
  InsetBorder(this.border, this.inset)
    : assert(inset >= 0),
      super(side: border.side);

  /// The border that is drawn.
  final OutlinedBorder border;

  /// The space on every side, in logical pixels.
  final double inset;

  Rect _insetRect(Rect rect) {
    final double horizontal = math.min(inset, rect.width / 2);
    final double vertical = math.min(inset, rect.height / 2);
    return Rect.fromLTRB(
      rect.left + horizontal,
      rect.top + vertical,
      rect.right - horizontal,
      rect.bottom - vertical,
    );
  }

  @override
  EdgeInsetsGeometry get dimensions => border.dimensions;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) {
    return border.getInnerPath(_insetRect(rect), textDirection: textDirection);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    return border.getOuterPath(_insetRect(rect), textDirection: textDirection);
  }

  @override
  bool get preferPaintInterior => border.preferPaintInterior;

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) {
    border.paintInterior(
      canvas,
      _insetRect(rect),
      paint,
      textDirection: textDirection,
    );
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    border.paint(canvas, _insetRect(rect), textDirection: textDirection);
  }

  @override
  InsetBorder copyWith({BorderSide? side}) {
    return InsetBorder(border.copyWith(side: side), inset);
  }

  @override
  ShapeBorder scale(double t) {
    final ShapeBorder scaled = border.scale(t);
    return scaled is OutlinedBorder ? InsetBorder(scaled, inset * t) : scaled;
  }

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is InsetBorder) {
      final ShapeBorder? lerped = ShapeBorder.lerp(a.border, border, t);
      if (lerped is OutlinedBorder) {
        return InsetBorder(lerped, lerpDouble(a.inset, inset, t)!);
      }
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is InsetBorder) {
      final ShapeBorder? lerped = ShapeBorder.lerp(border, b.border, t);
      if (lerped is OutlinedBorder) {
        return InsetBorder(lerped, lerpDouble(inset, b.inset, t)!);
      }
    }
    return super.lerpTo(b, t);
  }

  @override
  bool operator ==(Object other) =>
      other is InsetBorder && other.border == border && other.inset == inset;

  @override
  int get hashCode => Object.hash(border, inset);

  @override
  String toString() => 'InsetBorder($border, $inset)';
}

/// The location icon of the system button, in the color and size of the
/// ambient [IconTheme].
class _LocationIcon extends StatelessWidget {
  const _LocationIcon();

  @override
  Widget build(BuildContext context) {
    final IconThemeData iconTheme = IconTheme.of(context);
    return SizedBox.square(
      dimension: iconTheme.size ?? _ContentSize.small.iconSize,
      child: CustomPaint(
        painter: _LocationIconPainter(
          iconTheme.color ?? const Color(0xFF000000),
        ),
      ),
    );
  }
}

/// Paints a crosshair: two rings and four ticks, measured on a grid of 960
/// units.
class _LocationIconPainter extends CustomPainter {
  const _LocationIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = size.shortestSide / 960;
    final Offset center = size.center(Offset.zero);
    final Paint paint = Paint()..color = color;
    for (final Offset direction in const <Offset>[
      Offset(0, -1),
      Offset(1, 0),
      Offset(0, 1),
      Offset(-1, 0),
    ]) {
      canvas.drawRect(
        Rect.fromCenter(
          center: center + direction * 398 * unit,
          width: 80 * unit,
          height: 80 * unit,
        ),
        paint,
      );
    }
    paint.style = PaintingStyle.stroke;
    canvas
      ..drawCircle(center, 319 * unit, paint..strokeWidth = 78 * unit)
      ..drawCircle(center, 120 * unit, paint..strokeWidth = 80 * unit);
  }

  @override
  bool shouldRepaint(_LocationIconPainter oldDelegate) {
    return color != oldDelegate.color;
  }
}
