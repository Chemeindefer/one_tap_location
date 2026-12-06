// Copyright 2026 Batuhan Delice. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'dart:async';
import 'dart:ui' show ImageFilter;

// The design libraries are deprecated in favour of packages that need
// Flutter 3.47, and this package supports Flutter 3.44. The package itself
// imports neither of them; this is an application, or a test that builds one.
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
// The design libraries are deprecated in favour of packages that need
// Flutter 3.47, and this package supports Flutter 3.44. The package itself
// imports neither of them; this is an application, or a test that builds one.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:one_tap_location/one_tap_location.dart';
import 'package:one_tap_location/src/fallback_button.dart'
    show FallbackLocationButton, InsetBorder;
import 'package:one_tap_location/src/platform.dart'
    show resetPlatformStateForTesting;

/// The Material 3 baseline secondary container, which the fallback button
/// draws when the style names no colors.
const Color _defaultBackground = Color(0xFFE8DEF8);
const Color _defaultForeground = Color(0xFF4A4458);

const MethodChannel _pluginChannel = MethodChannel('one_tap_location');
const StandardMethodCodec _methodCodec = StandardMethodCodec();

/// Longer than the time the button must stay fully visible before it is shown.
const Duration _afterShowDelay = Duration(seconds: 1);

/// Shorter than the time the button must stay fully visible before it is
/// shown.
const Duration _beforeShowDelay = Duration(milliseconds: 100);

const Map<String, Object?> _grantedResult = <String, Object?>{
  'status': 'granted',
  'position': <String, Object?>{
    'latitude': 41.0082,
    'longitude': 28.9784,
    'timestamp': 1757800000000,
    'isPrecise': true,
  },
};

final OneTapLocationGranted _grantedLocation = OneTapLocationGranted(
  OneTapPosition(
    latitude: 41.0082,
    longitude: 28.9784,
    timestamp: DateTime.fromMillisecondsSinceEpoch(1757800000000, isUtc: true),
    isPrecise: true,
  ),
);

Widget _center(Widget button) => Center(child: button);

/// A page that owns a controller and disposes it with its own state, which is
/// what the README shows an application doing.
class _ControllerOwner extends StatefulWidget {
  const _ControllerOwner({required this.onResult});

  final ValueChanged<OneTapLocationResult> onResult;

  @override
  State<_ControllerOwner> createState() => _ControllerOwnerState();
}

class _ControllerOwnerState extends State<_ControllerOwner> {
  final OneTapLocationController _controller = OneTapLocationController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: OneTapLocationButton(
        controller: _controller,
        onResult: widget.onResult,
      ),
    );
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(_afterShowDelay);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final TargetPlatformVariant onIOS = TargetPlatformVariant.only(
    TargetPlatform.iOS,
  );
  final TargetPlatformVariant onAndroid = TargetPlatformVariant.only(
    TargetPlatform.android,
  );
  final TargetPlatformVariant onMobile = TargetPlatformVariant(<TargetPlatform>{
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  late List<MethodCall> measureCalls;
  late List<Completer<Object?>> pendingMeasurements;
  late bool deferMeasurements;
  late bool failMeasurements;
  late bool isSystemButtonAvailable;
  late int availabilityChecks;
  late bool deferAvailabilityChecks;
  late List<Completer<Object?>> pendingAvailabilityChecks;
  late List<Completer<Object?>> pendingPermissionRequests;
  late List<int> positionRequestIds;
  late List<Completer<Object?>> pendingPositionRequests;
  late List<int> cancelledPositionRequestIds;
  late bool isSurfaceControlEnabled;
  late int surfaceControlChecks;
  late bool deferCreation;
  late List<Completer<Object?>> pendingCreations;
  late List<({String channel, Map<Object?, Object?> arguments})> createCalls;
  late List<int> createdViewIds;
  late List<({int viewId, MethodCall call})> viewCalls;

  Future<Object?> pendingReply(List<Completer<Object?>> pendingReplies) {
    final Completer<Object?> completer = Completer<Object?>();
    pendingReplies.add(completer);
    return completer.future;
  }

  Map<String, Object?> availabilityFor(bool isSystemButtonAvailable) {
    return <String, Object?>{
      'isSystemButtonAvailable': isSystemButtonAvailable,
      'isPreciseLocationRestrictedToSystemButton': false,
    };
  }

  // The fake system requires a fractional size that grows with the font size.
  Map<String, Object?> sizeFor(MethodCall call) {
    final Map<Object?, Object?> style = call.arguments as Map<Object?, Object?>;
    final double fontSize = (style['iosFontSize'] as num?)?.toDouble() ?? 17;
    return <String, Object?>{
      'width': 12 * fontSize + 0.33,
      'height': 3 * fontSize + 0.5,
    };
  }

  Future<Object?> handlePlatformViewsCall(
    MethodChannel channel,
    MethodCall call,
  ) {
    switch (call.method) {
      case 'isSurfaceControlEnabled':
        surfaceControlChecks += 1;
        return Future<Object?>.value(isSurfaceControlEnabled);
      case 'create':
        final Map<Object?, Object?> arguments =
            call.arguments as Map<Object?, Object?>;
        final int viewId = arguments['id']! as int;
        createCalls.add((channel: channel.name, arguments: arguments));
        createdViewIds.add(viewId);
        messenger.setMockMethodCallHandler(
          MethodChannel('one_tap_location/location_button/$viewId'),
          (MethodCall call) async {
            viewCalls.add((viewId: viewId, call: call));
            return null;
          },
        );
        if (deferCreation) {
          final Completer<Object?> completer = Completer<Object?>();
          pendingCreations.add(completer);
          return completer.future;
        }
    }
    return Future<Object?>.value();
  }

  setUp(() {
    resetPlatformStateForTesting();
    measureCalls = <MethodCall>[];
    pendingMeasurements = <Completer<Object?>>[];
    deferMeasurements = false;
    failMeasurements = false;
    isSystemButtonAvailable = true;
    availabilityChecks = 0;
    deferAvailabilityChecks = false;
    pendingAvailabilityChecks = <Completer<Object?>>[];
    pendingPermissionRequests = <Completer<Object?>>[];
    positionRequestIds = <int>[];
    pendingPositionRequests = <Completer<Object?>>[];
    cancelledPositionRequestIds = <int>[];
    isSurfaceControlEnabled = false;
    surfaceControlChecks = 0;
    deferCreation = false;
    pendingCreations = <Completer<Object?>>[];
    createCalls = <({String channel, Map<Object?, Object?> arguments})>[];
    createdViewIds = <int>[];
    viewCalls = <({int viewId, MethodCall call})>[];
    messenger.setMockMethodCallHandler(_pluginChannel, (MethodCall call) {
      switch (call.method) {
        case 'getAvailability':
          availabilityChecks += 1;
          if (deferAvailabilityChecks) {
            return pendingReply(pendingAvailabilityChecks);
          }
          return Future<Object?>.value(
            availabilityFor(isSystemButtonAvailable),
          );
        case 'measureButton':
          measureCalls.add(call);
          if (failMeasurements) {
            throw PlatformException(code: 'unavailable');
          }
          if (!deferMeasurements) {
            return Future<Object?>.value(sizeFor(call));
          }
          return pendingReply(pendingMeasurements);
        case 'requestFallbackPermission':
          return pendingReply(pendingPermissionRequests);
        case 'requestFallbackPosition':
          positionRequestIds.add(call.arguments! as int);
          return pendingReply(pendingPositionRequests);
        case 'cancelFallbackPosition':
          cancelledPositionRequestIds.add(call.arguments! as int);
          return Future<Object?>.value();
      }
      return null;
    });
    for (final MethodChannel channel in <MethodChannel>[
      SystemChannels.platform_views,
      SystemChannels.platform_views_2,
    ]) {
      messenger.setMockMethodCallHandler(
        channel,
        (MethodCall call) => handlePlatformViewsCall(channel, call),
      );
    }
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(_pluginChannel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views_2, null);
    for (final int viewId in createdViewIds) {
      messenger.setMockMethodCallHandler(
        MethodChannel('one_tap_location/location_button/$viewId'),
        null,
      );
    }
  });

  Future<void> sendFromView(int id, String method, [Object? arguments]) async {
    await messenger.handlePlatformMessage(
      'one_tap_location/location_button/$id',
      _methodCodec.encodeMethodCall(MethodCall(method, arguments)),
      (ByteData? reply) {},
    );
  }

  List<Object?> callsTo(String method) {
    return <Object?>[
      for (final ({int viewId, MethodCall call}) viewCall in viewCalls)
        if (viewCall.call.method == method) viewCall.call.arguments,
    ];
  }

  List<Object?> callsToView(int id, String method) {
    return <Object?>[
      for (final ({int viewId, MethodCall call}) viewCall in viewCalls)
        if (viewCall.viewId == id && viewCall.call.method == method)
          viewCall.call.arguments,
    ];
  }

  Object? creationStyle(
    ({String channel, Map<Object?, Object?> arguments}) create,
  ) {
    return const StandardMessageCodec().decodeMessage(
      ByteData.sublistView(create.arguments['params']! as Uint8List),
    );
  }

  Widget buildButton({
    Key? key,
    ValueChanged<OneTapLocationResult>? onResult,
    OneTapLocationController? controller,
    OneTapLocationButtonStyle style = const OneTapLocationButtonStyle(),
    OneTapLocationFallbackBuilder? fallbackBuilder,
    Widget Function(Widget button) wrap = _center,
  }) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: wrap(
        OneTapLocationButton(
          key: key,
          onResult: onResult ?? (OneTapLocationResult result) {},
          controller: controller,
          style: style,
          fallbackBuilder: fallbackBuilder,
        ),
      ),
    );
  }

  Route<void> pageRoute(Widget page) {
    return PageRouteBuilder<void>(pageBuilder: (_, _, _) => page);
  }

  Route<void> dialogRoute() {
    return RawDialogRoute<void>(
      barrierLabel: 'Dismiss',
      pageBuilder: (_, _, _) => const SizedBox(width: 100, height: 100),
    );
  }

  testWidgets(
    'renders nothing on platforms without a system button',
    (WidgetTester tester) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      expect(measureCalls, isEmpty);
      expect(createCalls, isEmpty);
      expect(tester.getSize(find.byType(OneTapLocationButton)), Size.zero);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'asserts that a controller is attached to one button',
    (WidgetTester tester) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: <Widget>[
              OneTapLocationButton(
                controller: controller,
                onResult: (OneTapLocationResult result) {},
              ),
              OneTapLocationButton(
                controller: controller,
                onResult: (OneTapLocationResult result) {},
              ),
            ],
          ),
        ),
      );

      expect(tester.takeException(), isAssertionError);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets(
    'stops checking the attachment of a controller the app disposed',
    (WidgetTester tester) async {
      // The check runs once the frame is complete, so that a button which
      // replaces another can attach before its predecessor detaches. An
      // application that disposes the controller in that window leaves two
      // buttons attached to a controller whose state no longer means
      // anything, and gets no assertion about it. Disposed here rather than
      // in a tear down, which would dispose it twice.
      final OneTapLocationController controller = OneTapLocationController();
      tester.binding.addPostFrameCallback((Duration timeStamp) {
        controller.dispose();
      });

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: <Widget>[
              OneTapLocationButton(
                controller: controller,
                onResult: (OneTapLocationResult result) {},
              ),
              OneTapLocationButton(
                controller: controller,
                onResult: (OneTapLocationResult result) {},
              ),
            ],
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

  testWidgets('forwards progress, results and diagnostics', (
    WidgetTester tester,
  ) async {
    final OneTapLocationController controller = OneTapLocationController();
    addTearDown(controller.dispose);
    final List<OneTapLocationResult> results = <OneTapLocationResult>[];
    final List<OneTapLocationDiagnostic> diagnostics =
        <OneTapLocationDiagnostic>[];
    final StreamSubscription<OneTapLocationDiagnostic> subscription = controller
        .diagnostics
        .listen(diagnostics.add);
    addTearDown(subscription.cancel);

    await tester.pumpWidget(
      buildButton(onResult: results.add, controller: controller),
    );
    await tester.pumpAndSettle();
    final int viewId = createdViewIds.single;

    await sendFromView(viewId, 'onDiagnostic', <String, Object?>{
      'diagnostic': 'tapWithoutAuthorization',
    });
    await sendFromView(viewId, 'onLocating');
    expect(controller.isLocating, isTrue);

    await sendFromView(viewId, 'onResult', _grantedResult);
    await sendFromView(viewId, 'onResult', <String, Object?>{
      'status': 'denied',
    });
    await sendFromView(viewId, 'onResult', <String, Object?>{
      'status': 'failed',
      'code': 'locationUnavailable',
    });
    await tester.pump();

    expect(controller.isLocating, isFalse);
    expect(diagnostics, <OneTapLocationDiagnostic>[
      OneTapLocationDiagnostic.tapWithoutAuthorization,
    ]);
    expect(results, <OneTapLocationResult>[
      _grantedLocation,
      const OneTapLocationDenied(),
      const OneTapLocationFailed(
        OneTapLocationException(OneTapLocationErrorCode.locationUnavailable),
      ),
    ]);
  }, variant: onMobile);

  testWidgets('clears the location progress when the button is removed', (
    WidgetTester tester,
  ) async {
    final OneTapLocationController controller = OneTapLocationController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(buildButton(controller: controller));
    await tester.pumpAndSettle();
    await sendFromView(createdViewIds.single, 'onLocating');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(controller.isLocating, isFalse);
  }, variant: onMobile);

  testWidgets('moves the location progress to a new controller', (
    WidgetTester tester,
  ) async {
    final OneTapLocationController first = OneTapLocationController();
    addTearDown(first.dispose);
    final OneTapLocationController second = OneTapLocationController();
    addTearDown(second.dispose);
    await tester.pumpWidget(buildButton(controller: first));
    await tester.pumpAndSettle();
    await sendFromView(createdViewIds.single, 'onLocating');

    await tester.pumpWidget(buildButton(controller: second));
    await tester.pump();

    expect(first.isLocating, isFalse);
    expect(second.isLocating, isTrue);
  }, variant: onMobile);

  testWidgets('keeps the location progress of a button that moves', (
    WidgetTester tester,
  ) async {
    final OneTapLocationController controller = OneTapLocationController();
    addTearDown(controller.dispose);
    final GlobalKey buttonKey = GlobalKey();
    await tester.pumpWidget(
      buildButton(key: buttonKey, controller: controller),
    );
    await tester.pumpAndSettle();
    await sendFromView(createdViewIds.single, 'onLocating');

    await tester.pumpWidget(
      buildButton(
        key: buttonKey,
        controller: controller,
        wrap: (Widget button) => Align(child: button),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(controller.isLocating, isTrue);
  }, variant: onMobile);

  testWidgets(
    'resets the location progress of a button that is recreated',
    (WidgetTester tester) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(buildButton(controller: controller));
      await tester.pumpAndSettle();
      await sendFromView(createdViewIds.single, 'onLocating');

      await tester.pumpWidget(
        buildButton(
          controller: controller,
          wrap: (Widget button) => Align(child: button),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(controller.isLocating, isFalse);
    },
    variant: onMobile,
  );

  testWidgets('accepts a controller that moves to a replacement button', (
    WidgetTester tester,
  ) async {
    final OneTapLocationController controller = OneTapLocationController();
    addTearDown(controller.dispose);
    Widget keyed(int key) {
      return buildButton(
        key: ValueKey<int>(key),
        controller: controller,
        wrap: (Widget button) => Column(children: <Widget>[button]),
      );
    }

    await tester.pumpWidget(keyed(1));
    await tester.pumpAndSettle();
    await tester.pumpWidget(keyed(2));
    await tester.pumpAndSettle();
    await sendFromView(createdViewIds.last, 'onLocating');

    expect(tester.takeException(), isNull);
    expect(controller.isLocating, isTrue);
  }, variant: onMobile);

  testWidgets('notifies listeners once the button is removed', (
    WidgetTester tester,
  ) async {
    final OneTapLocationController controller = OneTapLocationController();
    addTearDown(controller.dispose);
    final ValueNotifier<bool> hasButton = ValueNotifier<bool>(true);
    addTearDown(hasButton.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: <Widget>[
            ListenableBuilder(
              listenable: controller,
              builder: (BuildContext context, Widget? child) =>
                  Text(controller.isLocating ? 'Locating' : 'Idle'),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: hasButton,
              builder: (BuildContext context, bool value, Widget? child) =>
                  value
                  ? OneTapLocationButton(
                      controller: controller,
                      onResult: (OneTapLocationResult result) {},
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await sendFromView(createdViewIds.single, 'onLocating');
    await tester.pump();
    expect(find.text('Locating'), findsOneWidget);

    hasButton.value = false;
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Idle'), findsOneWidget);
  }, variant: onMobile);

  testWidgets('notifies the listeners of both controllers when they swap', (
    WidgetTester tester,
  ) async {
    final OneTapLocationController first = OneTapLocationController();
    addTearDown(first.dispose);
    final OneTapLocationController second = OneTapLocationController();
    addTearDown(second.dispose);
    final ValueNotifier<bool> usesSecond = ValueNotifier<bool>(false);
    addTearDown(usesSecond.dispose);
    Widget progress(String name, OneTapLocationController controller) {
      return ListenableBuilder(
        listenable: controller,
        builder: (BuildContext context, Widget? child) =>
            Text('$name ${controller.isLocating ? 'locating' : 'idle'}'),
      );
    }

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: <Widget>[
            progress('first', first),
            progress('second', second),
            ValueListenableBuilder<bool>(
              valueListenable: usesSecond,
              builder: (BuildContext context, bool value, Widget? child) =>
                  OneTapLocationButton(
                    controller: value ? second : first,
                    onResult: (OneTapLocationResult result) {},
                  ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await sendFromView(createdViewIds.single, 'onLocating');
    await tester.pump();

    usesSecond.value = true;
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('first idle'), findsOneWidget);
    expect(find.text('second locating'), findsOneWidget);
  }, variant: onMobile);

  testWidgets('reports errors thrown while handling a result', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      buildButton(
        onResult: (OneTapLocationResult result) =>
            throw StateError('Failure in the app.'),
      ),
    );
    await tester.pumpAndSettle();

    await sendFromView(createdViewIds.single, 'onResult', <String, Object?>{
      'status': 'denied',
    });

    expect(tester.takeException(), isStateError);
  }, variant: onMobile);

  testWidgets('leaves unknown methods unhandled', (WidgetTester tester) async {
    await tester.pumpWidget(buildButton());
    await tester.pumpAndSettle();

    ByteData? reply = ByteData(1);
    await messenger.handlePlatformMessage(
      'one_tap_location/location_button/${createdViewIds.single}',
      _methodCodec.encodeMethodCall(const MethodCall('onUnknown')),
      (ByteData? data) => reply = data,
    );

    expect(reply, isNull);
  }, variant: onMobile);

  testWidgets('asserts that the background color is opaque', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      buildButton(
        style: const OneTapLocationButtonStyle(
          backgroundColor: Color(0x803366FF),
        ),
      ),
    );

    expect(tester.takeException(), isAssertionError);
  }, variant: onMobile);

  group('on iOS', () {
    testWidgets('sizes the system button to the size the system requires', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            iosLabel: IOSLocationButtonLabel.shareCurrentLocation,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Map<Object?, Object?> style =
          measureCalls.single.arguments as Map<Object?, Object?>;
      expect(style['iosLabel'], 'shareCurrentLocation');
      expect(tester.getSize(find.byType(UiKitView)), const Size(205, 52));
      expect(createdViewIds, hasLength(1));
    }, variant: onIOS);

    testWidgets('restyles the system button and resizes it once measured', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      deferMeasurements = true;

      await tester.pumpWidget(
        buildButton(style: const OneTapLocationButtonStyle(iosFontSize: 22)),
      );
      await tester.pump();

      expect(callsTo('setStyle'), <Object?>[
        <String, Object?>{
          'iosLabel': 'currentLocation',
          'iosIcon': 'arrowFilled',
          'iosFontSize': 22.0,
        },
      ]);
      expect(tester.getSize(find.byType(UiKitView)), const Size(205, 52));

      pendingMeasurements.single.complete(sizeFor(measureCalls.last));
      await tester.pumpAndSettle();

      expect(createdViewIds, hasLength(1));
      expect(tester.getSize(find.byType(UiKitView)), const Size(265, 67));
    }, variant: onIOS);

    testWidgets('sends a style that changed while the view was created', (
      WidgetTester tester,
    ) async {
      deferCreation = true;
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        buildButton(style: const OneTapLocationButtonStyle(cornerRadius: 12)),
      );
      pendingCreations.single.complete();
      await tester.pumpAndSettle();

      expect(createCalls, hasLength(1));
      expect(callsTo('setStyle'), <Object?>[
        <String, Object?>{
          'iosLabel': 'currentLocation',
          'iosIcon': 'arrowFilled',
          'cornerRadius': 12.0,
        },
      ]);
    }, variant: onIOS);

    testWidgets(
      'keeps the system button when only Android properties change',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildButton());
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          buildButton(
            style: const OneTapLocationButtonStyle(
              androidLabel: AndroidLocationButtonLabel.none,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(measureCalls, hasLength(1));
        expect(createdViewIds, hasLength(1));
        expect(callsTo('setStyle'), isEmpty);
      },
      variant: onIOS,
    );

    testWidgets('reports a measurement that fails', (
      WidgetTester tester,
    ) async {
      failMeasurements = true;

      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isA<PlatformException>());
      expect(tester.getSize(find.byType(OneTapLocationButton)), Size.zero);
    }, variant: onIOS);

    testWidgets('ignores the measurement of a style that changed back', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      deferMeasurements = true;

      await tester.pumpWidget(
        buildButton(style: const OneTapLocationButtonStyle(iosFontSize: 22)),
      );
      await tester.pumpWidget(buildButton());
      pendingMeasurements.single.complete(sizeFor(measureCalls.last));
      await tester.pumpAndSettle();

      expect(measureCalls, hasLength(2));
      expect(createdViewIds, hasLength(1));
      expect(tester.getSize(find.byType(UiKitView)), const Size(205, 52));
    }, variant: onIOS);

    testWidgets('reports no baseline to the parent', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[const Text('Address'), button],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final RenderBox row = tester.renderObject(find.byType(Row));
      final RenderBox box = tester.renderObject(
        find.byType(OneTapLocationButton),
      );

      // CLLocationButton has no baseline. A baseline-aligned parent has only
      // the label's to align to, so both sit at the top of the row; a button
      // that reported a baseline of its own, which is taller than the label's,
      // would push the label down by the difference.
      final double rowTop = tester.getTopLeft(find.byType(Row)).dy;

      expect(
        box.getDryBaseline(box.constraints, TextBaseline.alphabetic),
        isNull,
      );
      expect(tester.getTopLeft(find.byType(OneTapLocationButton)).dy, rowTop);
      expect(tester.getTopLeft(find.text('Address')).dy, rowTop);
      expect(
        () => row.getDryLayout(const BoxConstraints(maxWidth: 400)),
        returnsNormally,
      );
      expect(tester.takeException(), isNull);
    }, variant: onIOS);

    testWidgets('ignores the measurement of an outdated style', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      deferMeasurements = true;

      await tester.pumpWidget(
        buildButton(style: const OneTapLocationButtonStyle(iosFontSize: 22)),
      );
      await tester.pumpWidget(
        buildButton(style: const OneTapLocationButtonStyle(iosFontSize: 30)),
      );
      pendingMeasurements[1].complete(sizeFor(measureCalls[2]));
      await tester.pumpAndSettle();
      pendingMeasurements[0].complete(sizeFor(measureCalls[1]));
      await tester.pumpAndSettle();

      expect(createdViewIds, hasLength(1));
      expect(tester.getSize(find.byType(UiKitView)), const Size(361, 91));
    }, variant: onIOS);

    testWidgets('keeps a request in progress when the style changes', (
      WidgetTester tester,
    ) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);
      final List<OneTapLocationResult> results = <OneTapLocationResult>[];
      await tester.pumpWidget(
        buildButton(onResult: results.add, controller: controller),
      );
      await tester.pumpAndSettle();
      final int viewId = createdViewIds.single;
      await sendFromView(viewId, 'onLocating');

      await tester.pumpWidget(
        buildButton(
          onResult: results.add,
          controller: controller,
          style: const OneTapLocationButtonStyle(
            backgroundColor: Color(0xFF1A5CE5),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(controller.isLocating, isTrue);

      await sendFromView(viewId, 'onResult', _grantedResult);

      expect(createdViewIds, hasLength(1));
      expect(measureCalls, hasLength(1));
      expect(callsTo('setStyle'), <Object?>[
        <String, Object?>{
          'iosLabel': 'currentLocation',
          'iosIcon': 'arrowFilled',
          'backgroundColor': 0xFF1A5CE5,
        },
      ]);
      expect(controller.isLocating, isFalse);
      expect(results, <OneTapLocationResult>[_grantedLocation]);
    }, variant: onIOS);

    testWidgets('gives a new button a size measured before right away', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton(key: const ValueKey<int>(1)));
      await tester.pumpAndSettle();
      deferMeasurements = true;

      await tester.pumpWidget(buildButton(key: const ValueKey<int>(2)));
      await tester.pump();

      expect(availabilityChecks, 1);
      expect(measureCalls, hasLength(1));
      expect(tester.getSize(find.byType(UiKitView)), const Size(205, 52));
    }, variant: onIOS);

    testWidgets('reuses the size measured for the content of a style', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        buildButton(style: const OneTapLocationButtonStyle(iosFontSize: 22)),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(UiKitView)), const Size(265, 67));

      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            backgroundColor: Color(0xFF1A5CE5),
          ),
        ),
      );
      await tester.pump();

      expect(measureCalls, hasLength(2));
      expect(tester.getSize(find.byType(UiKitView)), const Size(205, 52));
    }, variant: onIOS);

    testWidgets(
      'asserts that the parent allows the size the system requires',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildButton(key: const ValueKey<int>(1)));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          buildButton(
            key: const ValueKey<int>(2),
            wrap: (Widget button) =>
                Center(child: SizedBox(height: 48, child: button)),
          ),
        );

        expect(tester.takeException(), isAssertionError);
      },
      variant: onIOS,
    );

    testWidgets('renders nothing where the system button ignores taps', (
      WidgetTester tester,
    ) async {
      isSystemButtonAvailable = false;

      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      expect(measureCalls, isEmpty);
      expect(find.byType(UiKitView), findsNothing);
      expect(tester.getSize(find.byType(OneTapLocationButton)), Size.zero);
    }, variant: onIOS);

    testWidgets('does not build the fallback button', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          fallbackBuilder: (BuildContext context, VoidCallback? onPressed) =>
              throw StateError('The fallback button was built on iOS.'),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(UiKitView), findsOneWidget);
    }, variant: onIOS);
  });

  group('on Android', () {
    testWidgets('hosts the system button with hybrid composition', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            androidLabel: AndroidLocationButtonLabel.usePreciseLocation,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final ({String channel, Map<Object?, Object?> arguments}) create =
          createCalls.single;
      expect(create.channel, SystemChannels.platform_views.name);
      expect(create.arguments['hybrid'], isTrue);
      expect(creationStyle(create), <String, Object?>{
        'androidLabel': 'usePreciseLocation',
      });
    }, variant: onAndroid);

    testWidgets('uses hybrid composition++ when the app enables it', (
      WidgetTester tester,
    ) async {
      isSurfaceControlEnabled = true;

      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      expect(createCalls.single.channel, SystemChannels.platform_views_2.name);
    }, variant: onAndroid);

    testWidgets('recreates the system button for a new pixel ratio', (
      WidgetTester tester,
    ) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(buildButton(controller: controller));
      await _settle(tester);
      await sendFromView(createdViewIds.single, 'onLocating');

      tester.view.devicePixelRatio = 3.5;
      addTearDown(tester.view.resetDevicePixelRatio);
      await _settle(tester);

      expect(createdViewIds, hasLength(2));
      expect(controller.isLocating, isFalse);
      expect(callsToView(createdViewIds.last, 'setVisible'), <Object?>[true]);
    }, variant: onAndroid);

    testWidgets('checks for the system button once', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton(key: const ValueKey<int>(1)));
      await tester.pumpAndSettle();

      await tester.pumpWidget(buildButton(key: const ValueKey<int>(2)));

      expect(availabilityChecks, 1);
      expect(surfaceControlChecks, 1);
      expect(find.byType(PlatformViewLink), findsOneWidget);
    }, variant: onAndroid);

    testWidgets('checks once for buttons built in the same frame', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => Column(
            children: <Widget>[
              button,
              OneTapLocationButton(onResult: (OneTapLocationResult result) {}),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(availabilityChecks, 1);
      expect(surfaceControlChecks, 1);
      expect(createCalls, hasLength(2));
    }, variant: onAndroid);

    testWidgets('shares the check with the availability query', (
      WidgetTester tester,
    ) async {
      final OneTapLocationAvailability availability =
          await OneTapLocationButton.checkAvailability();
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      expect(availability.buttonType, OneTapLocationButtonType.system);
      expect(availabilityChecks, 1);
      expect(createCalls, hasLength(1));
    }, variant: onAndroid);

    testWidgets('fills the width of its parent', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) =>
              Center(child: SizedBox(width: 320, child: button)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(OneTapLocationButton)),
        const Size(320, 48),
      );
    }, variant: onAndroid);

    testWidgets('is a square without a label', (WidgetTester tester) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            androidLabel: AndroidLocationButtonLabel.none,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(OneTapLocationButton)),
        const Size(48, 48),
      );
    }, variant: onAndroid);

    testWidgets('supports parents that measure intrinsic sizes', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => Center(
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SizedBox(width: 280, height: 10),
                  button,
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(OneTapLocationButton)),
        const Size(280, 48),
      );
    }, variant: onAndroid);

    testWidgets('supports baseline-aligned parents', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                const Text('Address'),
                SizedBox(width: 200, child: button),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final RenderBox row = tester.renderObject(find.byType(Row));

      expect(
        () => row.getDryLayout(const BoxConstraints(maxWidth: 400)),
        returnsNormally,
      );
      expect(tester.takeException(), isNull);
    }, variant: onAndroid);

    testWidgets('asserts that the width is bounded', (
      WidgetTester tester,
    ) async {
      final List<Object> exceptions = <Object>[];
      final FlutterExceptionHandler? previousHandler = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails details) {
        exceptions.add(details.exception);
      };

      await tester.pumpWidget(
        buildButton(wrap: (Widget button) => Row(children: <Widget>[button])),
      );
      await tester.pumpAndSettle();
      FlutterError.onError = previousHandler;

      expect(
        exceptions.first,
        isAssertionError.having(
          (AssertionError error) => error.message,
          'message',
          contains('unbounded width'),
        ),
      );
    }, variant: onAndroid);

    testWidgets('asserts the height the system button is given', (
      WidgetTester tester,
    ) async {
      final List<Object> exceptions = <Object>[];
      final FlutterExceptionHandler? previousHandler = FlutterError.onError;
      FlutterError.onError = (FlutterErrorDetails details) {
        exceptions.add(details.exception);
      };

      // Centered, or the unbounded width of a bare SizedBox asserts first.
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) =>
              Center(child: SizedBox(width: 200, height: 200, child: button)),
        ),
      );
      await tester.pumpAndSettle();
      FlutterError.onError = previousHandler;

      expect(
        exceptions.first,
        isAssertionError.having(
          (AssertionError error) => error.message,
          'message',
          allOf(
            contains('the size Size(200.0, 200.0)'),
            contains('at least 48.0 logical pixels in each direction'),
            contains('at most 136.0 in height'),
          ),
        ),
      );
    }, variant: onAndroid);

    testWidgets('shows the system button once it stays fully visible', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      await tester.pump(_beforeShowDelay);
      expect(callsTo('setVisible'), isEmpty);

      await tester.pump(_afterShowDelay);
      expect(callsTo('setVisible'), <Object?>[true]);
    }, variant: onAndroid);

    testWidgets('hides the system button while another route covers it', (
      WidgetTester tester,
    ) async {
      final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => Navigator(
            key: navigator,
            onGenerateRoute: (RouteSettings settings) =>
                pageRoute(Center(child: button)),
          ),
        ),
      );
      await _settle(tester);

      unawaited(navigator.currentState!.push(pageRoute(const SizedBox())));
      await tester.pump();
      expect(callsTo('setVisible'), <Object?>[true, false]);

      await tester.pumpAndSettle();
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(callsTo('setVisible'), <Object?>[true, false]);

      await tester.pump(_afterShowDelay);
      expect(callsTo('setVisible'), <Object?>[true, false, true]);
      expect(createCalls, hasLength(1));
    }, variant: onAndroid);

    testWidgets('hides the system button under a dialog', (
      WidgetTester tester,
    ) async {
      final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => MediaQuery.fromView(
            view: tester.view,
            child: Navigator(
              key: navigator,
              onGenerateRoute: (RouteSettings settings) =>
                  pageRoute(Center(child: button)),
            ),
          ),
        ),
      );
      await _settle(tester);

      unawaited(navigator.currentState!.push(dialogRoute()));
      await tester.pumpAndSettle();
      expect(callsTo('setVisible'), <Object?>[true, false]);

      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(_beforeShowDelay);
      expect(callsTo('setVisible'), <Object?>[true, false]);

      await _settle(tester);
      expect(callsTo('setVisible'), <Object?>[true, false, true]);
    }, variant: onAndroid);

    testWidgets('waits out the longest closing transition of the SDK', (
      WidgetTester tester,
    ) async {
      final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => MediaQuery.fromView(
            view: tester.view,
            child: Navigator(
              key: navigator,
              onGenerateRoute: (RouteSettings settings) =>
                  pageRoute(Center(child: button)),
            ),
          ),
        ),
      );
      await _settle(tester);

      ModalRoute<Object?>? popup;
      unawaited(
        showCupertinoModalPopup<void>(
          context: navigator.currentContext!,
          builder: (BuildContext context) {
            popup = ModalRoute.of(context);
            return const SizedBox(height: 100);
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(callsTo('setVisible'), <Object?>[true, false]);

      // A route ignores pointer events while it closes, so the delay starts
      // as the popup starts closing. It has to outlast the transition, or the
      // button is shown to the system while a route still covers it. The
      // figure comes from the route rather than from this test, so that a
      // longer transition in a later SDK fails here as well as a shorter
      // delay in the package.
      navigator.currentState!.pop();
      await tester.pump();
      await tester.pump(popup!.reverseTransitionDuration);
      expect(find.byType(CupertinoPopupSurface), findsNothing);
      expect(callsTo('setVisible'), <Object?>[true, false]);

      await _settle(tester);
      expect(callsTo('setVisible'), <Object?>[true, false, true]);
    }, variant: onAndroid);

    testWidgets(
      'hides the system button under a dialog of an outer navigator',
      (WidgetTester tester) async {
        final GlobalKey<NavigatorState> outerNavigator =
            GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => MediaQuery.fromView(
              view: tester.view,
              child: Navigator(
                key: outerNavigator,
                onGenerateRoute: (RouteSettings settings) => pageRoute(
                  Navigator(
                    onGenerateRoute: (RouteSettings settings) =>
                        pageRoute(Center(child: button)),
                  ),
                ),
              ),
            ),
          ),
        );
        await _settle(tester);

        unawaited(outerNavigator.currentState!.push(dialogRoute()));
        await tester.pumpAndSettle();
        expect(callsTo('setVisible'), <Object?>[true, false]);

        outerNavigator.currentState!.pop();
        await _settle(tester);
        expect(callsTo('setVisible'), <Object?>[true, false, true]);
      },
      variant: onAndroid,
    );

    testWidgets(
      'hides the system button under content that receives taps',
      (WidgetTester tester) async {
        Widget covered(bool isCovered) {
          return buildButton(
            wrap: (Widget button) => Stack(
              children: <Widget>[
                Center(child: button),
                if (isCovered)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                    ),
                  ),
              ],
            ),
          );
        }

        await tester.pumpWidget(covered(false));
        await _settle(tester);
        await tester.pumpWidget(covered(true));
        await tester.pump();
        expect(callsTo('setVisible'), <Object?>[true, false]);

        await tester.pumpWidget(covered(false));
        await _settle(tester);
        expect(callsTo('setVisible'), <Object?>[true, false, true]);
      },
      variant: onAndroid,
    );

    testWidgets(
      'hides the system button under content that absorbs taps',
      (WidgetTester tester) async {
        Widget covered(bool isCovered) {
          return buildButton(
            wrap: (Widget button) => Stack(
              children: <Widget>[
                Center(child: button),
                if (isCovered)
                  const Positioned.fill(
                    child: AbsorbPointer(
                      child: ColoredBox(color: Color(0x8A000000)),
                    ),
                  ),
              ],
            ),
          );
        }

        await tester.pumpWidget(covered(false));
        await _settle(tester);
        await tester.pumpWidget(covered(true));
        await tester.pump();

        expect(callsTo('setVisible'), <Object?>[true, false]);
      },
      variant: onAndroid,
    );

    testWidgets('hides the system button under content covering an edge', (
      WidgetTester tester,
    ) async {
      Widget covered(bool isCovered) {
        return buildButton(
          wrap: (Widget button) => Stack(
            children: <Widget>[
              Center(child: button),
              if (isCovered)
                Positioned(
                  left: 600,
                  top: 312,
                  width: 48,
                  height: 24,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {},
                  ),
                ),
            ],
          ),
        );
      }

      await tester.pumpWidget(covered(false));
      await _settle(tester);
      await tester.pumpWidget(covered(true));
      await tester.pump();

      expect(callsTo('setVisible'), <Object?>[true, false]);
    }, variant: onAndroid);

    testWidgets(
      'shows the system button at the edges of a closed drawer',
      (WidgetTester tester) async {
        final GlobalKey<ScaffoldState> scaffold = GlobalKey<ScaffoldState>();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              key: scaffold,
              drawer: const Drawer(),
              endDrawer: const Drawer(),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  OneTapLocationButton(
                    onResult: (OneTapLocationResult result) {},
                  ),
                ],
              ),
            ),
          ),
        );
        await _settle(tester);
        expect(callsTo('setVisible'), <Object?>[true]);

        scaffold.currentState!.openDrawer();
        await tester.pumpAndSettle();
        expect(callsTo('setVisible'), <Object?>[true, false]);
      },
      variant: onAndroid,
    );

    testWidgets(
      'shows the system button at the back swipe edge of a page',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            onGenerateRoute: (RouteSettings settings) =>
                CupertinoPageRoute<void>(
                  builder: (BuildContext context) => ListView(
                    padding: const EdgeInsets.all(16),
                    children: <Widget>[
                      OneTapLocationButton(
                        onResult: (OneTapLocationResult result) {},
                      ),
                    ],
                  ),
                ),
          ),
        );
        await _settle(tester);

        expect(callsTo('setVisible'), <Object?>[true]);
      },
      variant: onAndroid,
    );

    testWidgets('shows the system button inside a rounded clip', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => Center(
            child: SizedBox(
              width: 320,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: button,
              ),
            ),
          ),
        ),
      );
      await _settle(tester);

      expect(callsTo('setVisible'), <Object?>[true]);
    }, variant: onAndroid);

    testWidgets(
      'keeps the system button shown while its list is dragged',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => ListView(
              children: <Widget>[
                const SizedBox(height: 200),
                button,
                const SizedBox(height: 2000),
              ],
            ),
          ),
        );
        await _settle(tester);

        final TestGesture gesture = await tester.startGesture(
          const Offset(400, 500),
        );
        for (int step = 0; step < 6; step += 1) {
          await gesture.moveBy(const Offset(0, -4));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await tester.pump(_afterShowDelay);
        await gesture.up();
        await tester.pump(_afterShowDelay);

        expect(callsTo('setVisible'), <Object?>[true]);
      },
      variant: onAndroid,
      semanticsEnabled: false,
    );

    // The button lies 200 logical pixels below the top of the list, and the box
    // covers the top 100 logical pixels of the screen.
    Widget listUnderBox(Widget button, ScrollController controller) {
      return Stack(
        children: <Widget>[
          ListView(
            controller: controller,
            children: <Widget>[
              const SizedBox(height: 200),
              button,
              const SizedBox(height: 2000),
            ],
          ),
          Positioned(
            left: 0,
            top: 0,
            right: 0,
            height: 100,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
            ),
          ),
        ],
      );
    }

    Future<void> drag(WidgetTester tester, double distance) async {
      final TestGesture gesture = await tester.startGesture(
        const Offset(400, 500),
      );
      for (int step = 0; step < 10; step += 1) {
        await gesture.moveBy(Offset(0, distance / 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(_afterShowDelay);
      await gesture.up();
    }

    testWidgets(
      'checks again whether content covers the system button once a drag ends',
      (WidgetTester tester) async {
        final ScrollController controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => listUnderBox(button, controller),
          ),
        );
        await _settle(tester);

        await drag(tester, -150);
        expect(callsTo('setVisible'), <Object?>[true]);
        expect(tester.binding.hasScheduledFrame, isTrue);

        await tester.pump();
        expect(callsTo('setVisible'), <Object?>[true, false]);
      },
      variant: onAndroid,
      semanticsEnabled: false,
    );

    testWidgets(
      'keeps a covered system button hidden while its list is dragged',
      (WidgetTester tester) async {
        final ScrollController controller = ScrollController(
          initialScrollOffset: 150,
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => listUnderBox(button, controller),
          ),
        );
        await _settle(tester);

        await drag(tester, 150);
        expect(callsTo('setVisible'), isEmpty);

        await _settle(tester);
        expect(callsTo('setVisible'), <Object?>[true]);
      },
      variant: onAndroid,
      semanticsEnabled: false,
    );

    testWidgets(
      'keeps a system button hidden that is dragged into view under content',
      (WidgetTester tester) async {
        final ScrollController controller = ScrollController(
          initialScrollOffset: 350,
        );
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => listUnderBox(button, controller),
          ),
        );
        await _settle(tester);

        await drag(tester, 200);
        expect(callsTo('setVisible'), isEmpty);

        await _settle(tester);
        expect(callsTo('setVisible'), isEmpty);
      },
      variant: onAndroid,
      semanticsEnabled: false,
    );

    testWidgets(
      'keeps a system button hidden that appears under content during a drag',
      (WidgetTester tester) async {
        final ScrollController controller = ScrollController(
          initialScrollOffset: 150,
        );
        addTearDown(controller.dispose);
        final ValueNotifier<bool> hasButton = ValueNotifier<bool>(false);
        addTearDown(hasButton.dispose);
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => listUnderBox(
              ValueListenableBuilder<bool>(
                valueListenable: hasButton,
                builder: (BuildContext context, bool value, Widget? child) =>
                    value ? button : const SizedBox(height: 48),
              ),
              controller,
            ),
          ),
        );
        await _settle(tester);

        final TestGesture gesture = await tester.startGesture(
          const Offset(400, 500),
        );
        for (int step = 0; step < 4; step += 1) {
          await gesture.moveBy(const Offset(0, 5));
          await tester.pump(const Duration(milliseconds: 16));
        }
        hasButton.value = true;
        await tester.pumpAndSettle();
        await tester.pump(_afterShowDelay);
        expect(callsTo('setVisible'), isEmpty);

        await gesture.up();
      },
      variant: onAndroid,
      semanticsEnabled: false,
    );

    testWidgets(
      'keeps a system button hidden that is dragged back into view under content',
      (WidgetTester tester) async {
        final ScrollController controller = ScrollController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => listUnderBox(button, controller),
          ),
        );
        await _settle(tester);
        controller.jumpTo(350);
        await tester.pump();
        expect(callsTo('setVisible'), <Object?>[true, false]);

        await drag(tester, 200);
        await _settle(tester);

        expect(callsTo('setVisible'), <Object?>[true, false]);
      },
      variant: onAndroid,
      semanticsEnabled: false,
    );

    testWidgets('shows a system button that was created after the delay', (
      WidgetTester tester,
    ) async {
      deferCreation = true;
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      await tester.pump(_afterShowDelay);
      expect(callsTo('setVisible'), isEmpty);

      pendingCreations.single.complete();
      await _settle(tester);

      expect(callsTo('setVisible'), <Object?>[true]);
    }, variant: onAndroid);

    testWidgets('hides the system button while an ancestor clips it', (
      WidgetTester tester,
    ) async {
      Widget clipped(double heightFactor) {
        return buildButton(
          wrap: (Widget button) => Center(
            child: ClipRect(
              child: Align(
                alignment: Alignment.topCenter,
                heightFactor: heightFactor,
                child: button,
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(clipped(0.5));
      await _settle(tester);
      expect(callsTo('setVisible'), isEmpty);

      await tester.pumpWidget(clipped(1));
      await _settle(tester);
      expect(callsTo('setVisible'), <Object?>[true]);
    }, variant: onAndroid);

    testWidgets('hides the system button while an ancestor fades it', (
      WidgetTester tester,
    ) async {
      Widget faded(double opacity) {
        return buildButton(
          wrap: (Widget button) => Center(
            child: Opacity(opacity: opacity, child: button),
          ),
        );
      }

      await tester.pumpWidget(faded(0.5));
      await _settle(tester);
      expect(callsTo('setVisible'), isEmpty);

      await tester.pumpWidget(faded(1));
      await _settle(tester);
      expect(callsTo('setVisible'), <Object?>[true]);
    }, variant: onAndroid);

    testWidgets(
      'hides the system button while an ancestor scales or rotates it',
      (WidgetTester tester) async {
        Widget transformed(Matrix4 transform) {
          return buildButton(
            wrap: (Widget button) => Center(
              child: SizedBox(
                width: 320,
                child: Transform(
                  transform: transform,
                  alignment: Alignment.center,
                  child: button,
                ),
              ),
            ),
          );
        }

        await tester.pumpWidget(
          transformed(Matrix4.diagonal3Values(0.98, 0.98, 1)),
        );
        await _settle(tester);
        expect(callsTo('setVisible'), isEmpty);

        await tester.pumpWidget(transformed(Matrix4.rotationZ(0.1)));
        await _settle(tester);
        expect(callsTo('setVisible'), isEmpty);

        await tester.pumpWidget(transformed(Matrix4.identity()));
        await _settle(tester);
        expect(callsTo('setVisible'), <Object?>[true]);
      },
      variant: onAndroid,
    );

    testWidgets(
      'hides the system button while an ancestor applies an image filter',
      (WidgetTester tester) async {
        Widget filtered(Widget Function(Widget button) filter) {
          return buildButton(
            wrap: (Widget button) =>
                Center(child: SizedBox(width: 320, child: filter(button))),
          );
        }

        await tester.pumpWidget(
          filtered(
            (Widget button) => Transform.scale(
              scale: 0.5,
              filterQuality: FilterQuality.medium,
              child: button,
            ),
          ),
        );
        await _settle(tester);
        expect(callsTo('setVisible'), isEmpty);

        await tester.pumpWidget(
          filtered(
            (Widget button) => ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 2, sigmaY: 2),
              child: button,
            ),
          ),
        );
        await _settle(tester);
        expect(callsTo('setVisible'), isEmpty);

        await tester.pumpWidget(filtered((Widget button) => button));
        await _settle(tester);
        expect(callsTo('setVisible'), <Object?>[true]);
      },
      variant: onAndroid,
    );

    testWidgets('hides the system button while it is not painted', (
      WidgetTester tester,
    ) async {
      Widget offstage(bool isOffstage) {
        return buildButton(
          wrap: (Widget button) => Center(
            child: Offstage(offstage: isOffstage, child: button),
          ),
        );
      }

      await tester.pumpWidget(offstage(false));
      await _settle(tester);
      await tester.pumpWidget(offstage(true));
      await tester.pump();
      expect(callsTo('setVisible'), <Object?>[true, false]);

      await tester.pumpWidget(offstage(false));
      await _settle(tester);
      expect(callsTo('setVisible'), <Object?>[true, false, true]);
    }, variant: onAndroid);

    testWidgets(
      'hides the system button while it is scrolled out of view',
      (WidgetTester tester) async {
        final ScrollController scrollController = ScrollController();
        addTearDown(scrollController.dispose);
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => ListView(
              controller: scrollController,
              children: <Widget>[
                const SizedBox(height: 100),
                button,
                const SizedBox(height: 2000),
              ],
            ),
          ),
        );
        await _settle(tester);

        scrollController.jumpTo(120);
        await tester.pump();
        expect(callsTo('setVisible'), <Object?>[true, false]);

        scrollController.jumpTo(0);
        await _settle(tester);
        expect(callsTo('setVisible'), <Object?>[true, false, true]);
      },
      variant: onAndroid,
    );

    testWidgets('hides the system button under the system bars', (
      WidgetTester tester,
    ) async {
      addTearDown(tester.view.resetViewPadding);
      tester.view.viewPadding = const FakeViewPadding(top: 200);
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) =>
              Align(alignment: Alignment.topCenter, child: button),
        ),
      );
      await _settle(tester);
      expect(callsTo('setVisible'), isEmpty);

      tester.view.resetViewPadding();
      await _settle(tester);
      expect(callsTo('setVisible'), <Object?>[true]);
    }, variant: onAndroid);

    testWidgets('hides the system button under the keyboard', (
      WidgetTester tester,
    ) async {
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) =>
              Align(alignment: Alignment.bottomCenter, child: button),
        ),
      );
      await _settle(tester);

      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      await tester.pumpAndSettle();

      expect(callsTo('setVisible'), <Object?>[true, false]);
    }, variant: onAndroid);

    testWidgets('keeps a hidden button hidden while it is removed', (
      WidgetTester tester,
    ) async {
      final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
      final ValueNotifier<bool> hasButton = ValueNotifier<bool>(true);
      addTearDown(hasButton.dispose);
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => MediaQuery.fromView(
            view: tester.view,
            child: Navigator(
              key: navigator,
              onGenerateRoute: (RouteSettings settings) => pageRoute(
                ValueListenableBuilder<bool>(
                  valueListenable: hasButton,
                  builder: (BuildContext context, bool value, Widget? child) =>
                      Center(child: value ? button : null),
                ),
              ),
            ),
          ),
        ),
      );
      await _settle(tester);
      unawaited(navigator.currentState!.push(dialogRoute()));
      await tester.pumpAndSettle();

      hasButton.value = false;
      await _settle(tester);

      expect(callsTo('setVisible'), <Object?>[true, false]);
    }, variant: onAndroid);

    testWidgets('sends a new style to the existing system button', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            androidLabel: AndroidLocationButtonLabel.sharePreciseLocation,
          ),
        ),
      );
      await tester.pump();

      expect(createCalls, hasLength(1));
      expect(callsTo('setStyle'), <Object?>[
        <String, Object?>{'androidLabel': 'sharePreciseLocation'},
      ]);
    }, variant: onAndroid);

    testWidgets('sends no style when only iOS properties change', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        buildButton(style: const OneTapLocationButtonStyle(iosFontSize: 22)),
      );
      await tester.pump();

      expect(callsTo('setStyle'), isEmpty);
    }, variant: onAndroid);

    testWidgets('sends a style that changed while the view was created', (
      WidgetTester tester,
    ) async {
      deferCreation = true;
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            androidLabel: AndroidLocationButtonLabel.sharePreciseLocation,
          ),
        ),
      );
      pendingCreations.single.complete();
      await tester.pumpAndSettle();

      expect(createCalls, hasLength(1));
      expect(callsTo('setStyle'), <Object?>[
        <String, Object?>{'androidLabel': 'sharePreciseLocation'},
      ]);
    }, variant: onAndroid);

    testWidgets(
      'sends a style that changed while a replacement was created',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildButton());
        await _settle(tester);
        deferCreation = true;
        tester.view.devicePixelRatio = 3.5;
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pump();

        await tester.pumpWidget(
          buildButton(
            style: const OneTapLocationButtonStyle(
              androidLabel: AndroidLocationButtonLabel.sharePreciseLocation,
            ),
          ),
        );
        pendingCreations.single.complete();
        await _settle(tester);

        expect(createdViewIds, hasLength(2));
        // The replacement was created before the style changed, so the style it
        // carries is the one the button was given at the time.
        expect(creationStyle(createCalls.last), <String, Object?>{
          'androidLabel': 'preciseLocation',
        });
        expect(callsToView(createdViewIds.last, 'setStyle'), <Object?>[
          <String, Object?>{'androidLabel': 'sharePreciseLocation'},
        ]);
      },
      variant: onAndroid,
    );

    testWidgets('creates a replacement with the style of the same frame', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await _settle(tester);
      tester.view.devicePixelRatio = 3.5;
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            androidLabel: AndroidLocationButtonLabel.sharePreciseLocation,
          ),
        ),
      );
      await _settle(tester);

      expect(createdViewIds, hasLength(2));
      expect(creationStyle(createCalls.last), <String, Object?>{
        'androidLabel': 'sharePreciseLocation',
      });
      expect(callsToView(createdViewIds.last, 'setStyle'), isEmpty);
    }, variant: onAndroid);

    testWidgets('reports a system button that cannot be shown', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      await sendFromView(
        createdViewIds.single,
        'onUnavailable',
        <String, Object?>{
          'message': 'The app must declare ACCESS_FINE_LOCATION.',
        },
      );
      await tester.pump();

      expect(
        tester.takeException(),
        isA<FlutterError>().having(
          (FlutterError error) => error.message,
          'message',
          contains('The app must declare ACCESS_FINE_LOCATION.'),
        ),
      );
      expect(find.byType(PlatformViewLink), findsNothing);
      expect(
        tester.getSize(find.byType(OneTapLocationButton)),
        const Size(800, 48),
      );
    }, variant: onAndroid);

    testWidgets(
      'ends the progress of a system button that cannot be shown',
      (WidgetTester tester) async {
        final OneTapLocationController controller = OneTapLocationController();
        addTearDown(controller.dispose);
        final List<OneTapLocationResult> results = <OneTapLocationResult>[];
        await tester.pumpWidget(
          buildButton(onResult: results.add, controller: controller),
        );
        await tester.pumpAndSettle();
        final int viewId = createdViewIds.single;
        await sendFromView(viewId, 'onLocating');

        await sendFromView(viewId, 'onUnavailable', <String, Object?>{
          'message': 'The location button render service stopped.',
        });
        await tester.pump();

        expect(tester.takeException(), isFlutterError);
        expect(controller.isLocating, isFalse);
        expect(results, isEmpty);
        expect(find.byType(PlatformViewLink), findsNothing);
      },
      variant: onAndroid,
    );
  });

  group('on Android without the system button', () {
    setUp(() {
      isSystemButtonAvailable = false;
    });

    // The button draws its fill, then its outline, then its state layer when
    // it has one to draw, each with a decoration of its own and the content
    // inside all of them. They come in that order.
    Finder fallbackShape() => find
        .descendant(
          of: find.byType(FallbackLocationButton),
          matching: find.byType(DecoratedBox),
        )
        .first;

    List<DecoratedBox> fallbackBoxes(WidgetTester tester) {
      return tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(FallbackLocationButton),
              matching: find.byType(DecoratedBox),
            ),
          )
          .toList();
    }

    ShapeDecoration fallbackDecoration(WidgetTester tester) {
      return tester.widget<DecoratedBox>(fallbackShape()).decoration
          as ShapeDecoration;
    }

    ShapeDecoration fallbackOutline(WidgetTester tester) {
      return fallbackBoxes(tester)[1].decoration as ShapeDecoration;
    }

    // The shape that the button draws, in the coordinates of the button.
    Rect visibleShape(WidgetTester tester) {
      return fallbackDecoration(tester).shape
          .getOuterPath(Offset.zero & tester.getSize(fallbackShape()))
          .getBounds();
    }

    TextStyle fallbackTextStyle(WidgetTester tester) {
      return tester
          .widget<DefaultTextStyle>(
            find
                .descendant(
                  of: find.byType(FallbackLocationButton),
                  matching: find.byType(DefaultTextStyle),
                )
                .first,
          )
          .style;
    }

    // The button paints other parts with custom painters too, so the icon is
    // looked up next to the label.
    Finder fallbackIcon() => find.descendant(
      of: find.descendant(
        of: find.byType(FallbackLocationButton),
        matching: find.byType(Row),
      ),
      matching: find.byType(CustomPaint),
    );

    // The state layer sits between the outline and the content, and only
    // while the button has one to draw.
    ShapeDecoration? fallbackStateLayer(WidgetTester tester) {
      final List<DecoratedBox> boxes = fallbackBoxes(tester);
      return boxes.length > 2 ? boxes[2].decoration as ShapeDecoration : null;
    }

    MouseCursor fallbackCursor(WidgetTester tester) {
      return tester
          .widget<MouseRegion>(
            find
                .descendant(
                  of: find.byType(FallbackLocationButton),
                  matching: find.byType(MouseRegion),
                )
                .first,
          )
          .cursor;
    }

    // The corner radius of the visible shape, which only a shape with the
    // same radius on every corner has.
    double fallbackCornerRadius(WidgetTester tester) {
      final InsetBorder shape = fallbackOutline(tester).shape as InsetBorder;
      final RoundedRectangleBorder border =
          shape.border as RoundedRectangleBorder;
      return (border.borderRadius as BorderRadius).topLeft.x;
    }

    VoidCallback? fallbackOnPressed(WidgetTester tester) {
      return tester
          .widget<GestureDetector>(
            find
                .descendant(
                  of: find.byType(FallbackLocationButton),
                  matching: find.byType(GestureDetector),
                )
                .first,
          )
          .onTap;
    }

    Future<void> tapFallbackButton(WidgetTester tester) async {
      await tester.tap(find.byType(OneTapLocationButton));
      await tester.pump();
    }

    testWidgets(
      'shows a fallback button that resembles the system button',
      (WidgetTester tester) async {
        await tester.pumpWidget(buildButton());
        await tester.pumpAndSettle();

        expect(createCalls, isEmpty);
        expect(
          tester.getSize(find.byType(OneTapLocationButton)),
          const Size(800, 48),
        );
        expect(visibleShape(tester), const Rect.fromLTWH(4, 4, 792, 40));
        expect(find.text('Precise location'), findsOneWidget);
        expect(fallbackDecoration(tester).color, _defaultBackground);
        expect(fallbackTextStyle(tester).color, _defaultForeground);
        expect(
          fallbackDecoration(tester).shape,
          InsetBorder(const StadiumBorder(), 4),
        );
        expect(
          tester.getSemantics(fallbackShape()),
          isSemantics(
            label: 'Precise location',
            isButton: true,
            hasEnabledState: true,
            isEnabled: true,
            hasTapAction: true,
          ),
        );
      },
      variant: onAndroid,
    );

    testWidgets('shows the English text of the Android label', (
      WidgetTester tester,
    ) async {
      const Map<AndroidLocationButtonLabel, String> texts =
          <AndroidLocationButtonLabel, String>{
            AndroidLocationButtonLabel.preciseLocation: 'Precise location',
            AndroidLocationButtonLabel.usePreciseLocation:
                'Use precise location',
            AndroidLocationButtonLabel.sharePreciseLocation:
                'Share precise location',
            AndroidLocationButtonLabel.nearMyPreciseLocation:
                'Near my precise location',
            AndroidLocationButtonLabel.nearYourPreciseLocation:
                'Near your precise location',
          };

      for (final MapEntry<AndroidLocationButtonLabel, String> text
          in texts.entries) {
        await tester.pumpWidget(
          buildButton(style: OneTapLocationButtonStyle(androidLabel: text.key)),
        );
        await tester.pumpAndSettle();

        expect(find.text(text.value), findsOneWidget);
      }
    }, variant: onAndroid);

    testWidgets('shows the text that the app provides', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            androidLabel: AndroidLocationButtonLabel.sharePreciseLocation,
            androidFallbackLabel: 'Use my location',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Use my location'), findsOneWidget);
      expect(find.text('Share precise location'), findsNothing);
    }, variant: onAndroid);

    testWidgets('shows only the icon without a label', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            androidLabel: AndroidLocationButtonLabel.none,
            androidFallbackLabel: 'My location',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(OneTapLocationButton)),
        const Size(48, 48),
      );
      expect(visibleShape(tester), const Rect.fromLTWH(4, 4, 40, 40));
      expect(
        fallbackDecoration(tester).shape,
        InsetBorder(const StadiumBorder(), 4),
      );
      expect(find.byType(Text), findsNothing);
      expect(
        tester.getSemantics(fallbackShape()),
        isSemantics(label: 'My location', isButton: true, hasTapAction: true),
      );
    }, variant: onAndroid);

    testWidgets('sizes its content by its height like the system button', (
      WidgetTester tester,
    ) async {
      for (final (double height, double iconSize, double gap, double fontSize)
          in <(double, double, double, double)>[
            (63, 20, 4, 14),
            (64, 24, 8, 16),
            (104, 32, 12, 24),
            (136, 32, 12, 24),
          ]) {
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => Center(
              child: SizedBox(width: 320, height: height, child: button),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Rect icon = tester.getRect(fallbackIcon());
        final Rect text = tester.getRect(find.text('Precise location'));
        expect(
          visibleShape(tester),
          Rect.fromLTWH(4, 4, 312, height - 8),
          reason: 'height $height',
        );
        expect(icon.size, Size.square(iconSize), reason: 'height $height');
        expect(text.left - icon.right, gap, reason: 'height $height');
        expect(
          fallbackTextStyle(tester).fontSize,
          fontSize,
          reason: 'height $height',
        );
      }
    }, variant: onAndroid);

    testWidgets('draws the location icon of the system button', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) =>
              Center(child: SizedBox(width: 320, height: 64, child: button)),
        ),
      );
      await tester.pumpAndSettle();

      // The icon is drawn on a grid of 960 units across its shorter side, so
      // that it keeps the proportions of the system icon at every size. The
      // reference images are not compared on a machine other than the one
      // they were recorded on, so the figures of the grid are held here.
      final Size size = tester.getSize(fallbackIcon());
      final double unit = size.shortestSide / 960;
      final Offset center = size.center(Offset.zero);
      Rect tick(Offset direction) => Rect.fromCenter(
        center: center + direction * 398 * unit,
        width: 80 * unit,
        height: 80 * unit,
      );
      // A Paint holds a stroke width as a 32-bit float, so the widths are
      // compared at the precision the painter gave them.
      double asPainted(double width) =>
          (Paint()..strokeWidth = width).strokeWidth;

      expect(size, const Size.square(24));
      expect(
        fallbackIcon(),
        paints
          ..rect(rect: tick(const Offset(0, -1)), color: _defaultForeground)
          ..rect(rect: tick(const Offset(1, 0)), color: _defaultForeground)
          ..rect(rect: tick(const Offset(0, 1)), color: _defaultForeground)
          ..rect(rect: tick(const Offset(-1, 0)), color: _defaultForeground)
          ..circle(
            x: center.dx,
            y: center.dy,
            radius: 319 * unit,
            strokeWidth: asPainted(78 * unit),
            style: PaintingStyle.stroke,
            color: _defaultForeground,
          )
          ..circle(
            x: center.dx,
            y: center.dy,
            radius: 120 * unit,
            strokeWidth: asPainted(80 * unit),
            style: PaintingStyle.stroke,
            color: _defaultForeground,
          ),
      );
    }, variant: onAndroid);

    testWidgets('sizes its icon by its shorter side without a label', (
      WidgetTester tester,
    ) async {
      for (final (Size size, double iconSize) in <(Size, double)>[
        (const Size(96, 96), 24),
        (const Size(48, 136), 20),
        (const Size(160, 48), 20),
      ]) {
        await tester.pumpWidget(
          buildButton(
            style: const OneTapLocationButtonStyle(
              androidLabel: AndroidLocationButtonLabel.none,
            ),
            wrap: (Widget button) => Center(
              child: SizedBox.fromSize(size: size, child: button),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Finder icon = find.descendant(
          of: find.byType(FallbackLocationButton),
          matching: find.byWidgetPredicate(
            (Widget widget) =>
                widget is Semantics &&
                widget.properties.label == 'Precise location',
          ),
        );
        expect(
          visibleShape(tester),
          Rect.fromLTWH(4, 4, size.width - 8, size.height - 8),
          reason: 'size $size',
        );
        expect(
          tester.getSize(icon),
          Size.square(iconSize),
          reason: 'size $size',
        );
      }
    }, variant: onAndroid);

    testWidgets('takes the pressed shape of the system button', (
      WidgetTester tester,
    ) async {
      for (final (double height, double? cornerRadius, double pressedRadius)
          in <(double, double?, double)>[
            (56, null, 8),
            (57, null, 12),
            (84, 20, 12),
            (85, null, 16),
          ]) {
        await tester.pumpWidget(
          buildButton(
            style: OneTapLocationButtonStyle(cornerRadius: cornerRadius),
            wrap: (Widget button) => Center(
              child: SizedBox(width: 320, height: height, child: button),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final TestGesture gesture = await tester.startGesture(
          tester.getCenter(find.byType(OneTapLocationButton)),
        );
        await tester.pumpAndSettle();

        expect(
          fallbackDecoration(tester).shape,
          InsetBorder(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(pressedRadius)),
            ),
            4,
          ),
          reason: 'height $height',
        );
        await gesture.cancel();
        await tester.pumpAndSettle();
      }
    }, variant: onAndroid);

    testWidgets('receives taps in its whole area', (WidgetTester tester) async {
      Future<void> tapNearEdge(OneTapLocationButtonStyle style) async {
        await tester.pumpWidget(buildButton(style: style));
        await tester.pumpAndSettle();
        final Rect area = tester.getRect(find.byType(OneTapLocationButton));

        await tester.tapAt(area.centerLeft + const Offset(2, 0));
        await tester.pumpAndSettle();
        pendingPermissionRequests.last.complete('denied');
        await tester.pumpAndSettle();
      }

      await tapNearEdge(const OneTapLocationButtonStyle());
      await tapNearEdge(
        const OneTapLocationButtonStyle(
          androidLabel: AndroidLocationButtonLabel.none,
        ),
      );

      expect(pendingPermissionRequests, hasLength(2));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    }, variant: onAndroid);

    testWidgets('keeps its content inside narrow widths', (
      WidgetTester tester,
    ) async {
      for (final double width in <double>[48, 56, 63]) {
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => Center(
              child: SizedBox(width: width, child: button),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'width $width');
        final Rect icon = tester.getRect(fallbackIcon());
        expect(
          tester
              .getRect(find.byType(OneTapLocationButton))
              .contains(icon.center),
          isTrue,
          reason: 'width $width',
        );
        expect(icon.width, 20, reason: 'width $width');
      }
    }, variant: onAndroid);

    testWidgets('shortens a label too long for the button, on one line', (
      WidgetTester tester,
    ) async {
      Future<Size> labelSize(double width) async {
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => Center(
              child: SizedBox(width: width, height: 48, child: button),
            ),
          ),
        );
        await tester.pumpAndSettle();
        return tester.getSize(find.text('Precise location'));
      }

      final Size roomy = await labelSize(320);
      final Size cramped = await labelSize(120);

      // The label keeps the one line the button is tall enough for, and takes
      // only the width it is left.
      expect(cramped.height, roomy.height);
      expect(cramped.width, lessThan(roomy.width));

      // Whether the end of the label is replaced by an ellipsis or cut off is
      // settled by glyphs the host font supplies, which the reference images
      // record on one machine and no other test can see, so the contract is
      // read from the widget instead.
      final Text label = tester.widget<Text>(find.text('Precise location'));
      expect(label.maxLines, 1);
      expect(label.softWrap, isFalse);
      expect(label.overflow, TextOverflow.ellipsis);
    }, variant: onAndroid);

    testWidgets('applies the style to the fallback button', (
      WidgetTester tester,
    ) async {
      const BorderSide side = BorderSide(color: Color(0xFF90CAF9), width: 3);
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            backgroundColor: Color(0xFF1B3A6B),
            foregroundColor: Color(0xFFFFFFFF),
            cornerRadius: 8,
            androidStrokeColor: Color(0xFF90CAF9),
            androidStrokeWidth: 5,
            androidPressedCornerRadius: 2,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(fallbackDecoration(tester).color, const Color(0xFF1B3A6B));
      expect(fallbackTextStyle(tester).color, const Color(0xFFFFFFFF));
      expect(
        fallbackOutline(tester).shape,
        InsetBorder(
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
            side: side,
          ),
          4,
        ),
      );

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byType(OneTapLocationButton)),
      );
      await tester.pumpAndSettle();

      expect(
        fallbackOutline(tester).shape,
        InsetBorder(
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(2)),
            side: side,
          ),
          4,
        ),
      );
      await gesture.cancel();
    }, variant: onAndroid);

    testWidgets('draws no outline without a stroke color', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(androidStrokeWidth: 2),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        fallbackOutline(tester).shape,
        InsetBorder(const StadiumBorder(), 4),
      );
    }, variant: onAndroid);

    testWidgets('ignores the button styling of the app theme', (
      WidgetTester tester,
    ) async {
      final ThemeData plain = ThemeData();
      final ThemeData themed = ThemeData(
        textTheme: const TextTheme(
          labelLarge: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            iconColor: const Color(0xFFD50000),
            side: const BorderSide(color: Color(0xFFD50000), width: 2),
            textStyle: const TextStyle(fontSize: 30),
            elevation: 6,
          ),
        ),
      );
      Future<
        ({
          ShapeBorder? shape,
          TextStyle? textStyle,
          Color? fill,
          Color? iconColor,
        })
      >
      look(ThemeData theme) async {
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => Theme(
              data: theme,
              child: Center(child: button),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final IconThemeData icon = IconTheme.of(tester.element(fallbackIcon()));
        return (
          shape: fallbackOutline(tester).shape,
          textStyle: fallbackTextStyle(tester),
          fill: fallbackDecoration(tester).color,
          iconColor: icon.color,
        );
      }

      expect(await look(themed), await look(plain));
    }, variant: onAndroid);

    testWidgets('lights a state layer under a pointer', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            foregroundColor: Color(0xFF102030),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fallbackStateLayer(tester), isNull);

      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer();
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(OneTapLocationButton)));
      await tester.pumpAndSettle();

      expect(
        fallbackStateLayer(tester)!.color,
        isSameColorAs(const Color(0xFF102030).withValues(alpha: 0.08)),
      );

      final TestGesture press = await tester.startGesture(
        tester.getCenter(find.byType(OneTapLocationButton)),
      );
      await tester.pumpAndSettle();
      expect(
        fallbackStateLayer(tester)!.color,
        isSameColorAs(const Color(0xFF102030).withValues(alpha: 0.1)),
      );

      await press.cancel();
      await tester.pumpAndSettle();
      expect(
        fallbackStateLayer(tester)!.color,
        isSameColorAs(const Color(0xFF102030).withValues(alpha: 0.08)),
      );

      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(fallbackStateLayer(tester), isNull);
    }, variant: onAndroid);

    testWidgets('keeps the pointer of the platform over the button', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      // Material shows the hand over a button on the web alone, so that a
      // button in an application keeps the pointer of its platform.
      expect(fallbackCursor(tester), SystemMouseCursors.basic);

      await tapFallbackButton(tester);
      expect(fallbackOnPressed(tester), isNull);
      expect(fallbackCursor(tester), SystemMouseCursors.basic);
    }, variant: onAndroid);

    testWidgets(
      'draws the fill, the outline and the state layer in order',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          buildButton(
            style: const OneTapLocationButtonStyle(
              backgroundColor: Color(0xFF1B3A6B),
              foregroundColor: Color(0xFFFFFFFF),
              cornerRadius: 8,
              androidStrokeColor: Color(0xFF90CAF9),
              androidStrokeWidth: 5,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final TestGesture mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer();
        addTearDown(mouse.removePointer);
        await mouse.moveTo(tester.getCenter(find.byType(OneTapLocationButton)));
        await tester.pumpAndSettle();

        final List<DecoratedBox> boxes = fallbackBoxes(tester);
        expect(boxes, hasLength(3));
        // Each layer is drawn behind the one inside it, as Material draws the
        // outline of a button under its state layer and its content.
        for (final DecoratedBox box in boxes) {
          expect(box.position, DecorationPosition.background);
        }
        final InsetBorder filled = InsetBorder(
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
          4,
        );
        final ShapeDecoration fill = boxes[0].decoration as ShapeDecoration;
        final ShapeDecoration outline = boxes[1].decoration as ShapeDecoration;
        final ShapeDecoration layer = boxes[2].decoration as ShapeDecoration;
        expect(fill.color, const Color(0xFF1B3A6B));
        expect(fill.shape, filled);
        expect(outline.color, isNull);
        expect(
          outline.shape,
          InsetBorder(
            const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(8)),
              side: BorderSide(color: Color(0xFF90CAF9), width: 3),
            ),
            4,
          ),
        );
        // The state layer covers the fill rather than the whole button, and it
        // carries no outline of its own to draw over the one above it.
        expect(layer.shape, filled);
        expect(
          layer.color,
          isSameColorAs(const Color(0xFFFFFFFF).withValues(alpha: 0.08)),
        );
        expect(
          find.descendant(
            of: find.byWidget(boxes[2]),
            matching: find.text('Precise location'),
          ),
          findsOneWidget,
        );
      },
      variant: onAndroid,
    );

    testWidgets('fades the state layer in with the corners of a press', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        buildButton(
          style: const OneTapLocationButtonStyle(
            foregroundColor: Color(0xFF102030),
            cornerRadius: 20,
            androidPressedCornerRadius: 8,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(fallbackCornerRadius(tester), 20);

      final TestGesture press = await tester.startGesture(
        tester.getCenter(find.byType(OneTapLocationButton)),
      );
      await tester.pump();
      expect(fallbackCornerRadius(tester), 20);
      expect(fallbackStateLayer(tester), isNull);

      // Half way through, both halves of the press are half way through.
      await tester.pump(const Duration(milliseconds: 100));
      expect(fallbackCornerRadius(tester), greaterThan(8));
      expect(fallbackCornerRadius(tester), lessThan(20));
      expect(fallbackStateLayer(tester)!.color!.a, greaterThan(0));
      expect(fallbackStateLayer(tester)!.color!.a, lessThan(0.1));

      await tester.pump(const Duration(milliseconds: 100));
      expect(fallbackCornerRadius(tester), 8);
      expect(fallbackStateLayer(tester)!.color!.a, closeTo(0.1, 0.001));

      // The tap puts a request in progress, and the press the button was
      // holding still fades out with its corners.
      await press.up();
      await tester.pump();
      expect(fallbackOnPressed(tester), isNull);
      await tester.pump(const Duration(milliseconds: 100));
      expect(fallbackCornerRadius(tester), greaterThan(8));
      expect(fallbackCornerRadius(tester), lessThan(20));
      expect(fallbackStateLayer(tester)!.color!.a, greaterThan(0));
      expect(fallbackStateLayer(tester)!.color!.a, lessThan(0.1));

      await tester.pumpAndSettle();
      expect(fallbackCornerRadius(tester), 20);
      expect(fallbackStateLayer(tester), isNull);
      pendingPermissionRequests.single.complete('denied');
      await tester.pumpAndSettle();
    }, variant: onAndroid);

    testWidgets('ends a press that a key press interrupts', (
      WidgetTester tester,
    ) async {
      final FocusNode textField = FocusNode();
      addTearDown(textField.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: Column(
              children: <Widget>[
                TextField(focusNode: textField),
                OneTapLocationButton(
                  style: const OneTapLocationButtonStyle(
                    cornerRadius: 20,
                    androidPressedCornerRadius: 8,
                  ),
                  onResult: (OneTapLocationResult result) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      textField.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(fallbackCornerRadius(tester), 20);

      // A finger holds the button down while the keyboard activates it, so
      // the tap it is holding is taken away in the middle of the press.
      final TestGesture press = await tester.startGesture(
        tester.getCenter(find.byType(OneTapLocationButton)),
      );
      await tester.pumpAndSettle();
      expect(fallbackCornerRadius(tester), 8);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(pendingPermissionRequests, hasLength(1));
      expect(fallbackOnPressed(tester), isNull);
      await tester.pumpAndSettle();
      expect(fallbackCornerRadius(tester), 20);

      await press.up();
      await tester.pumpAndSettle();
      expect(fallbackCornerRadius(tester), 20);
      pendingPermissionRequests.single.complete('denied');
      await tester.pumpAndSettle();
    }, variant: onAndroid);

    testWidgets('shows no state layer for a pointer it cannot answer', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      await tapFallbackButton(tester);
      expect(fallbackOnPressed(tester), isNull);

      final TestGesture mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
      );
      await mouse.addPointer();
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(OneTapLocationButton)));
      await tester.pumpAndSettle();

      expect(fallbackStateLayer(tester), isNull);
    }, variant: onAndroid);

    testWidgets('follows the brightness of the screen', (
      WidgetTester tester,
    ) async {
      for (final (Brightness brightness, Color background, Color foreground)
          in <(Brightness, Color, Color)>[
            (Brightness.light, _defaultBackground, _defaultForeground),
            (Brightness.dark, _defaultForeground, _defaultBackground),
          ]) {
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) => MediaQuery(
              data: MediaQueryData(platformBrightness: brightness),
              child: Center(child: button),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          fallbackDecoration(tester).color,
          background,
          reason: '$brightness',
        );
        expect(
          fallbackTextStyle(tester).color,
          foreground,
          reason: '$brightness',
        );
      }
    }, variant: onAndroid);

    testWidgets(
      'gives a custom fallback button the size of the system button',
      (WidgetTester tester) async {
        final List<VoidCallback?> callbacks = <VoidCallback?>[];
        await tester.pumpWidget(
          buildButton(
            wrap: (Widget button) =>
                Center(child: SizedBox(width: 320, child: button)),
            fallbackBuilder: (BuildContext context, VoidCallback? onPressed) {
              callbacks.add(onPressed);
              return GestureDetector(
                onTap: onPressed,
                child: const ColoredBox(color: Color(0xFF1B3A6B)),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(FallbackLocationButton), findsNothing);
        expect(tester.getSize(find.byType(ColoredBox)), const Size(320, 48));
        expect(callbacks.last, isNotNull);

        await tester.tap(find.byType(ColoredBox));
        await tester.pump();
        expect(pendingPermissionRequests, hasLength(1));
        expect(callbacks.last, isNull);

        pendingPermissionRequests.single.complete('denied');
        await tester.pumpAndSettle();
        expect(callbacks.last, isNotNull);
      },
      variant: onAndroid,
    );

    testWidgets('plays the click the platform plays for a tap', (
      WidgetTester tester,
    ) async {
      // What Feedback.forTap did for the Material button, on the two
      // platforms it plays a sound for. The sound rides the platform channel;
      // the accessibility half of it is a message rather than a method call.
      final List<MethodCall> platformCalls = <MethodCall>[];
      messenger.setMockMethodCallHandler(SystemChannels.platform, (
        MethodCall call,
      ) async {
        platformCalls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();
      await tapFallbackButton(tester);

      expect(
        <Object?>[
          for (final MethodCall call in platformCalls)
            if (call.method == 'SystemSound.play') call.arguments,
        ],
        <Object?>['SystemSoundType.click'],
      );
    }, variant: onAndroid);

    testWidgets('reports the position once access is granted', (
      WidgetTester tester,
    ) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);
      final List<OneTapLocationResult> results = <OneTapLocationResult>[];
      await tester.pumpWidget(
        buildButton(onResult: results.add, controller: controller),
      );
      await tester.pumpAndSettle();
      final Color? color = fallbackDecoration(tester).color;

      await tapFallbackButton(tester);
      expect(pendingPermissionRequests, hasLength(1));
      expect(controller.isLocating, isFalse);
      expect(fallbackOnPressed(tester), isNull);
      expect(fallbackDecoration(tester).color, color);
      // The button spends the whole permission dialog in this state, and a
      // screen reader is told that it answers nothing while it lasts.
      expect(
        tester.getSemantics(fallbackShape()),
        isSemantics(
          label: 'Precise location',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );

      pendingPermissionRequests.single.complete('granted');
      await tester.pumpAndSettle();
      expect(controller.isLocating, isTrue);
      expect(positionRequestIds, hasLength(1));

      pendingPositionRequests.single.complete(_grantedResult);
      await tester.pumpAndSettle();
      expect(controller.isLocating, isFalse);
      expect(results, <OneTapLocationResult>[_grantedLocation]);
      expect(fallbackOnPressed(tester), isNotNull);
    }, variant: onAndroid);

    testWidgets('makes one request for taps before the next frame', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      await tester.tap(find.byType(OneTapLocationButton));
      await tester.tap(find.byType(OneTapLocationButton));
      await tester.pumpAndSettle();

      expect(pendingPermissionRequests, hasLength(1));
    }, variant: onAndroid);

    testWidgets(
      'keeps the keyboard focus while a request is in progress',
      (WidgetTester tester) async {
        final FocusNode textField = FocusNode();
        addTearDown(textField.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Material(
              child: Column(
                children: <Widget>[
                  TextField(focusNode: textField),
                  OneTapLocationButton(
                    style: const OneTapLocationButtonStyle(
                      cornerRadius: 12,
                      androidPressedCornerRadius: 4,
                    ),
                    onResult: (OneTapLocationResult result) {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        textField.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final FocusNode? button = FocusManager.instance.primaryFocus;
        expect(button, isNot(textField));

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(pendingPermissionRequests, hasLength(1));
        expect(FocusManager.instance.primaryFocus, same(button));
        // The focus stays visible while the request is in progress, and a key
        // press that the button cannot answer neither presses it nor lights it.
        final ShapeBorder restingShape = fallbackOutline(tester).shape;
        expect(fallbackStateLayer(tester)?.color?.a, closeTo(0.1, 0.001));

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        // Half way through a press, the corners of a button that answered
        // the key would be half way to their pressed shape.
        await tester.pump(const Duration(milliseconds: 100));
        expect(pendingPermissionRequests, hasLength(1));
        expect(fallbackOutline(tester).shape, restingShape);
        expect(fallbackStateLayer(tester)?.color?.a, closeTo(0.1, 0.001));
        await tester.pumpAndSettle();

        pendingPermissionRequests.single.complete('denied');
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, same(button));
      },
      variant: onAndroid,
    );

    testWidgets('reports a denied request', (WidgetTester tester) async {
      final List<OneTapLocationResult> results = <OneTapLocationResult>[];
      await tester.pumpWidget(buildButton(onResult: results.add));
      await tester.pumpAndSettle();

      await tapFallbackButton(tester);
      pendingPermissionRequests.single.complete('denied');
      await tester.pumpAndSettle();

      expect(results, <OneTapLocationResult>[const OneTapLocationDenied()]);
      expect(positionRequestIds, isEmpty);
    }, variant: onAndroid);

    testWidgets('reports an unanswered request through a diagnostic', (
      WidgetTester tester,
    ) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);
      final List<OneTapLocationDiagnostic> diagnostics =
          <OneTapLocationDiagnostic>[];
      final StreamSubscription<OneTapLocationDiagnostic> subscription =
          controller.diagnostics.listen(diagnostics.add);
      addTearDown(subscription.cancel);
      final List<OneTapLocationResult> results = <OneTapLocationResult>[];
      await tester.pumpWidget(
        buildButton(onResult: results.add, controller: controller),
      );
      await tester.pumpAndSettle();

      await tapFallbackButton(tester);
      pendingPermissionRequests.single.complete('cancelled');
      await tester.pumpAndSettle();

      expect(diagnostics, <OneTapLocationDiagnostic>[
        OneTapLocationDiagnostic.tapWithoutAuthorization,
      ]);
      expect(results, isEmpty);
      expect(fallbackOnPressed(tester), isNotNull);
    }, variant: onAndroid);

    testWidgets(
      'answers a page that disposed its controller while locating',
      (WidgetTester tester) async {
        // The pattern the README shows: the page owns the controller and
        // disposes it with its own state. A page left while a request is in
        // progress detaches the button, which defers the notification to a
        // microtask, and disposes the controller in the same frame, so the
        // notification is made to a controller that is already gone.
        final List<OneTapLocationResult> results = <OneTapLocationResult>[];
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: _ControllerOwner(onResult: results.add),
          ),
        );
        await tester.pumpAndSettle();
        await tapFallbackButton(tester);
        pendingPermissionRequests.single.complete('granted');
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox.shrink());
        pendingPositionRequests.single.complete();
        await tester.pumpAndSettle();

        expect(cancelledPositionRequestIds, positionRequestIds);
        expect(results, isEmpty);
      },
      variant: onAndroid,
    );

    testWidgets(
      'answers a controller disposed under a button still on screen',
      (WidgetTester tester) async {
        // Disposing a controller that a button on screen still holds is a
        // mistake, and the two outcomes that reach the controller after it -
        // the end of the progress and a diagnostic - are dropped rather than
        // reported to a disposed notifier and a closed stream.
        final OneTapLocationController controller = OneTapLocationController();
        final List<OneTapLocationResult> results = <OneTapLocationResult>[];
        await tester.pumpWidget(
          buildButton(onResult: results.add, controller: controller),
        );
        await tester.pumpAndSettle();
        await tapFallbackButton(tester);
        pendingPermissionRequests.single.complete('granted');
        await tester.pumpAndSettle();
        expect(controller.isLocating, isTrue);

        controller.dispose();
        pendingPositionRequests.single.complete(_grantedResult);
        await tester.pumpAndSettle();

        expect(results, hasLength(1));
        expect(results.single, isA<OneTapLocationGranted>());

        await tapFallbackButton(tester);
        expect(pendingPermissionRequests, hasLength(2));
        pendingPermissionRequests.last.complete('cancelled');
        await tester.pumpAndSettle();

        expect(results, hasLength(1));
        expect(tester.takeException(), isNull);
      },
      variant: onAndroid,
    );

    testWidgets('reports that location services are turned off', (
      WidgetTester tester,
    ) async {
      final List<OneTapLocationResult> results = <OneTapLocationResult>[];
      await tester.pumpWidget(buildButton(onResult: results.add));
      await tester.pumpAndSettle();

      await tapFallbackButton(tester);
      pendingPermissionRequests.single.complete('granted');
      await tester.pumpAndSettle();
      pendingPositionRequests.single.complete(<String, Object?>{
        'status': 'failed',
        'code': 'locationServicesDisabled',
      });
      await tester.pumpAndSettle();

      expect(results, <OneTapLocationResult>[
        const OneTapLocationFailed(
          OneTapLocationException(
            OneTapLocationErrorCode.locationServicesDisabled,
          ),
        ),
      ]);
    }, variant: onAndroid);

    testWidgets('cancels the position request of a removed button', (
      WidgetTester tester,
    ) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);
      final List<OneTapLocationResult> results = <OneTapLocationResult>[];
      await tester.pumpWidget(
        buildButton(onResult: results.add, controller: controller),
      );
      await tester.pumpAndSettle();
      await tapFallbackButton(tester);
      pendingPermissionRequests.single.complete('granted');
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      expect(cancelledPositionRequestIds, positionRequestIds);

      pendingPositionRequests.single.complete();
      await tester.pumpAndSettle();
      expect(results, isEmpty);
      expect(controller.isLocating, isFalse);
    }, variant: onAndroid);

    testWidgets(
      'requests no position for a button removed during the dialog',
      (WidgetTester tester) async {
        final OneTapLocationController controller = OneTapLocationController();
        addTearDown(controller.dispose);
        final List<OneTapLocationDiagnostic> diagnostics =
            <OneTapLocationDiagnostic>[];
        final StreamSubscription<OneTapLocationDiagnostic> subscription =
            controller.diagnostics.listen(diagnostics.add);
        addTearDown(subscription.cancel);
        final List<OneTapLocationResult> results = <OneTapLocationResult>[];
        await tester.pumpWidget(
          buildButton(onResult: results.add, controller: controller),
        );
        await tester.pumpAndSettle();
        await tapFallbackButton(tester);

        await tester.pumpWidget(const SizedBox.shrink());
        pendingPermissionRequests.single.complete('granted');
        await tester.pumpAndSettle();

        expect(positionRequestIds, isEmpty);
        expect(results, isEmpty);
        expect(diagnostics, isEmpty);
        expect(controller.isLocating, isFalse);
      },
      variant: onAndroid,
    );

    testWidgets('recovers from a position request that fails', (
      WidgetTester tester,
    ) async {
      final OneTapLocationController controller = OneTapLocationController();
      addTearDown(controller.dispose);
      final List<OneTapLocationResult> results = <OneTapLocationResult>[];
      await tester.pumpWidget(
        buildButton(onResult: results.add, controller: controller),
      );
      await tester.pumpAndSettle();
      await tapFallbackButton(tester);
      pendingPermissionRequests.single.complete('granted');
      await tester.pumpAndSettle();

      pendingPositionRequests.single.completeError(
        PlatformException(code: 'error'),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isA<PlatformException>());
      expect(results, isEmpty);
      expect(controller.isLocating, isFalse);
      expect(fallbackOnPressed(tester), isNotNull);
    }, variant: onAndroid);

    testWidgets(
      'reports errors thrown by the app while handling a result',
      (WidgetTester tester) async {
        final OneTapLocationController controller = OneTapLocationController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          buildButton(
            controller: controller,
            onResult: (OneTapLocationResult result) =>
                throw StateError('Failure in the app.'),
          ),
        );
        await tester.pumpAndSettle();
        await tapFallbackButton(tester);
        pendingPermissionRequests.single.complete('granted');
        await tester.pumpAndSettle();

        pendingPositionRequests.single.complete(_grantedResult);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isStateError);
        expect(controller.isLocating, isFalse);
        expect(fallbackOnPressed(tester), isNotNull);
      },
      variant: onAndroid,
    );

    testWidgets('reports an error when access cannot be requested', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(buildButton());
      await tester.pumpAndSettle();

      await tapFallbackButton(tester);
      pendingPermissionRequests.single.completeError(
        PlatformException(
          code: 'missingPermission',
          message:
              'The app must declare android.permission.ACCESS_COARSE_LOCATION '
              'in its AndroidManifest.xml.',
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.takeException(),
        isA<PlatformException>().having(
          (PlatformException exception) => exception.code,
          'code',
          'missingPermission',
        ),
      );
      expect(fallbackOnPressed(tester), isNotNull);
    }, variant: onAndroid);

    testWidgets('keeps its position in a baseline-aligned parent', (
      WidgetTester tester,
    ) async {
      deferAvailabilityChecks = true;
      await tester.pumpWidget(
        buildButton(
          wrap: (Widget button) => Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                const Text('Address'),
                SizedBox(width: 200, child: button),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final Offset buttonOrigin = tester.getTopLeft(
        find.byType(OneTapLocationButton),
      );
      final Offset textOrigin = tester.getTopLeft(find.text('Address'));

      pendingAvailabilityChecks.single.complete(availabilityFor(false));
      await tester.pumpAndSettle();
      final RenderBox row = tester.renderObject(find.byType(Row).first);

      expect(find.byType(FallbackLocationButton), findsOneWidget);
      expect(
        tester.getTopLeft(find.byType(OneTapLocationButton)),
        buttonOrigin,
      );
      expect(tester.getTopLeft(find.text('Address')), textOrigin);
      expect(
        () => row.getDryLayout(const BoxConstraints(maxWidth: 400)),
        returnsNormally,
      );
      expect(tester.takeException(), isNull);
    }, variant: onAndroid);

    testWidgets(
      'keeps the Material 3 label geometry, whatever the script',
      (WidgetTester tester) async {
        // One style for each size of the content, as Material 3 gives them.
        for (final (double height, TextStyle Function(TextTheme) entry)
            in <(double, TextStyle Function(TextTheme))>[
              (48, (TextTheme geometry) => geometry.labelLarge!),
              (64, (TextTheme geometry) => geometry.titleMedium!),
              (104, (TextTheme geometry) => geometry.headlineSmall!),
            ]) {
          await tester.pumpWidget(
            buildButton(
              wrap: (Widget button) => Center(
                child: SizedBox(width: 320, height: height, child: button),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final TextStyle style = fallbackTextStyle(tester);

          expect(
            style,
            entry(Typography.englishLike2021).copyWith(color: style.color),
            reason: 'height $height',
          );
          // The button carries one table rather than choosing between the
          // three geometries, which it can only do while they agree on
          // everything a row that centers its children reads.
          for (final TextTheme geometry in <TextTheme>[
            Typography.dense2021,
            Typography.tall2021,
          ]) {
            expect(
              entry(geometry).copyWith(
                textBaseline: TextBaseline.alphabetic,
                color: style.color,
              ),
              style,
              reason: 'height $height',
            );
          }
        }
      },
      variant: onAndroid,
    );

    testWidgets('reserves its size while the device is checked', (
      WidgetTester tester,
    ) async {
      deferAvailabilityChecks = true;
      await tester.pumpWidget(buildButton());
      await tester.pump();

      expect(
        tester.getSize(find.byType(OneTapLocationButton)),
        const Size(800, 48),
      );
      expect(find.byType(FallbackLocationButton), findsNothing);

      pendingAvailabilityChecks.single.complete(availabilityFor(false));
      await tester.pumpAndSettle();
      expect(find.byType(FallbackLocationButton), findsOneWidget);
    }, variant: onAndroid);
  });
}
