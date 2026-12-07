## 0.2.1

* Fixes a build that fails before it starts, on an application whose Android
  Gradle plugin is older than the 9.3.1 that 0.2.0 named on its own buildscript
  classpath. A Kotlin build script is compiled against that classpath and run
  against the plugin that the application applies, so naming a newer one bound
  this package's script to a type that Android Gradle plugin 9.0.1, 9.1.0 and
  9.1.1 do not carry, and Gradle stopped while it configured the build:

  ```
  class com.android.build.gradle.internal.api.DefaultAndroidSourceSet_Decorated
  cannot be cast to class com.android.build.api.dsl.AndroidLibrarySourceSet
  ```

  An application names its Android Gradle plugin in its own
  `android/settings.gradle.kts`, and upgrading Flutter does not rewrite it, so
  this reached an application created with Flutter 3.44, whose templates write
  9.0.1, and any application that had not raised the version since. The script
  now names no Android Gradle plugin at all, and compiles against whichever one
  the application applies. 0.1.3 and the versions before it named 9.0.1.
* The continuous integration now builds an application created by the lowest
  Flutter the pubspec allows, with the Android Gradle plugin, the Kotlin plugin
  and the Gradle that its templates write. The example in this repository
  carries the versions the current templates write, and against a package that
  names one of them cannot show a mismatch with an older one.
* Says in the Android setup section that `compileSdk` 36 is the floor, not
  only what an application may keep: below it `:app:checkDebugAarMetadata`
  fails and names this package. The paragraph above it already said as much
  about `minSdk`.

## 0.2.0

* Draws the fallback button on Android 7-16 without Material.
  `package:flutter/material.dart` is deprecated in favour of
  `package:material_ui`; a package that imports either of them forces that
  choice on every application that depends on it, and leaves applications on
  the other one to bridge two separate theme worlds.
  The button is drawn from `package:flutter/widgets.dart` alone instead. The
  package still has no dependencies, and still works from Flutter 3.44.
* The button looks the same. Its sizes, its typography, its state layer, its
  outline and the corners it takes while pressed all still follow Material 3,
  which is what the system button on Android follows. All fourteen pixel
  references in the test suite were recorded from the Material button and are
  unchanged.
* A press no longer spreads an ink ripple from where it landed. Material
  draws that with a fragment shader that ships inside the Material library and
  that nothing outside it loads. The button answers a press the way the system
  button does, by taking its pressed corners and lighting a state layer that
  fades with them, and it lights a state layer under a pointer and under the
  keyboard focus as well.
* A pointer resting on the button no longer raises it by a pixel. The shadow
  under a hovered button was elevation of the Material it was drawn on.
* A change to `cornerRadius`, `androidStrokeColor` or `androidStrokeWidth`
  while the button is on screen now takes effect in the frame it is made in.
  Material moved the corners and the outline to their new values over 200
  milliseconds. A press still takes its corners over that time.
* **Breaking.** `backgroundColor` and `foregroundColor`, when null, were the
  `secondaryContainer` and `onSecondaryContainer` of the ambient theme. They
  are now the Material 3 baseline values of those two roles, in their light or
  dark form according to the brightness of the screen. An application that
  names colors in the style sees no change, and neither does one whose color
  scheme is the default and whose theme follows the screen. An application
  with a color scheme of its own, and no colors in the style, now gets the
  baseline colors, and so does one that chooses its own brightness, through a
  theme mode or a switch of its own: the button now takes the form that
  matches the screen rather than the one that matches the application. Both
  should name their own colors:

  ```dart
  final ColorScheme colors = Theme.of(context).colorScheme;

  OneTapLocationButton(
    style: OneTapLocationButtonStyle(
      backgroundColor: colors.secondaryContainer,
      foregroundColor: colors.onSecondaryContainer,
    ),
    onResult: _handleResult,
  )
  ```

* A fallback button with no theme above it followed neither the screen nor the
  application and was always light. It now follows the screen.
* The label no longer changes with the script of the application. The three
  Material 3 geometries agree on every style the button uses apart from the
  baseline they align text on, and a row that centers its children never reads
  that, so there is nothing left for the lookup to change.
* A system button on Android 17 and later now takes a style that changes while
  the button is being created again. The embedding draws a native view at the
  pixel ratio the view was created with, so a change of the pixel ratio creates
  the button again, and the channel of the outgoing view answers until the
  replacement reports in. A style sent in that window went to the outgoing view
  and was recorded as the style the button carries, so a button whose style
  changed while a foldable unfolded, or while the window moved to a display of
  another density, showed the old label or the old colors until something
  changed the style again.
* The plugin no longer keeps an activity that was showing the Android 17
  confirmation when the engine left it. The confirmation pauses the activity
  without stopping it, and what the plugin remembered of that pause was
  cleared only by an event that stops arriving once the engine has detached.
  An app with a cached engine and more than one activity could leave an
  activity behind for the life of the process that way.
* A permission dialog of the fallback button that the user closes without
  answering now reports the same result on every device. Android ends such a
  dialog in one of two ways, depending on the build of its permission dialog,
  which it updates separately from the Android version: reporting the location
  permissions the app holds, or reporting nothing at all. The package read the
  first and passed the second on as
  `OneTapLocationDiagnostic.tapWithoutAuthorization`, so the same gesture gave
  one device `OneTapLocationDenied` and the other no result at all, on the
  callback an application is required to pass. Where Android reports nothing,
  the package now reads those permissions itself, which is what Android does
  where it reports them, so both devices give `OneTapLocationDenied`, or an
  approximate position where approximate access was already granted. The
  diagnostic is now reported for a request that does not reach the user,
  because another permission request is in progress, and for one left
  unanswered when the activity that shows the dialog goes away.

## 0.1.3

* Documents what iOS does at run time, in a section of its own. Once access is
  allowed, the confirmation does not come back when the app is started again.
  Leaving the app while the confirmation is open closes it unanswered, and the
  taps that follow report `tapWithoutAuthorization` without showing it again,
  so the button appears to do nothing until the app is started once more.
* Documents that Precise Location, turned off for the app in the system
  settings, makes the system button report an approximate position, with
  `isPrecise` false and no altitude, whether access was granted before or
  after the setting changed.
* Documents that a tap reports the position the system determined for it,
  which can be one the system already had, so two taps a moment apart can
  report the same position with the same timestamp.
* Says that the placement rules decide whether the system grants access and do
  not apply to access the app already holds: while an earlier tap still grants
  it, a tap on a clipped, faded, scaled or covered button reports a position.

## 0.1.2

* Describes the package as the button that the Google Play location policy
  requires, rather than as required itself: the rules apply to apps that
  target Android 17 and need precise location only for one-time actions.
* Adds a Quick start that shows the whole integration, ahead of the example
  that handles every result.
* Documents the package next to `geolocator` and `permission_handler`: the
  app's own `ACCESS_FINE_LOCATION` declaration stays the only one in the
  merged manifest, the `onlyForLocationButton` flag keeps other packages from
  requesting precise location, and access granted through the system button is
  visible to every package for as long as it lasts.

## 0.1.1

* Documents the `post_install` hook that an app needs in `ios/Podfile` to build
  with Xcode 27, which does not build for the iOS 13 that the Flutter pod still
  targets.

## 0.1.0

* Initial release of `OneTapLocationButton`, backed by `CLLocationButton` on
  iOS and the system location button on Android 17, with a fallback button
  that uses the permission dialog on Android 7 to 16.
* `OneTapLocationButton.checkAvailability()` reports which button the widget
  shows on the device, and whether the app restricts precise location to the
  system button.
* `package:one_tap_location/testing.dart` provides `FakeOneTapLocation`, which
  lets widget tests find, tap and answer the button.
