# How the screenshots were recorded

Recorded for version: 0.2.0

`pubspec.yaml` lists ten images. Nine of them, 01 to 09, are recorded by hand
from the example app, whose header carries the version of the package, so the
nine are recorded again when the minor series moves rather than at every
release. The header is what this costs: through a series the images name the
release they were recorded at, which is the one the line above names, and not
the patch being published. A patch that changes anything else they show is
recorded again regardless. `test/version_test.dart` fails while that line
names a series other than the one the pubspec declares.

The tenth, `doc/cover.png`, is drawn rather than recorded, so no version in it
ages and the stamp above does not cover it. It states the Google Play date in
its own pixels, so check that against the policy section of the README
whenever that date moves.

## Where each one comes from

| Screenshots | Device |
| --- | --- |
| 01, 02, 03, 09 | iOS simulator, iPhone 17 Pro Max, 1320 x 2868 |
| 04, 05 | Android emulator, API 37, 1080 x 2424 |
| 06, 07, 08 | Android emulator, API 36, 1080 x 2400 |

The API level decides which button the widget shows. The system button needs
API 37; an emulator below it draws the fallback button, which is what 06, 07
and 08 are for.

## The status bar

Both platforms are put in their demo state, so that every status bar reads
9:41 and carries the same signal and battery. The demo state reaches the
status bar and nothing further. A result card renders the position's own
timestamp, which on a simulator and on a mocked provider is the clock of the
machine that recorded it, so 03, 08 and 09 carry that clock beside a status
bar that reads 9:41.

```
xcrun simctl status_bar "$UDID" override --time 09:41 \
  --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 \
  --batteryState discharging --batteryLevel 100
```

```
adb shell settings put global sysui_demo_allowed 1
demo() { adb shell am broadcast -a com.android.systemui.demo "$@" > /dev/null; }
demo -e command enter
demo -e command clock -e hhmm 0941
demo -e command network -e wifi show -e level 4 -e fully true
demo -e command network -e mobile hide
demo -e command battery -e level 100 -e plugged false
demo -e command notifications -e visible false
```

Android 17 draws a privacy indicator beside the clock that the demo state does
not hide, which is why 04 and 05 carry one.

## A position to report

The iOS simulator takes one directly:

```
xcrun simctl location "$UDID" set 41.025510,28.975380
```

The Android emulator console accepts `geo fix`, but what it sets does not
reach the provider the plugin reads, so the fused provider is mocked instead:

```
adb shell appops set com.android.shell android:mock_location allow
adb shell cmd location providers add-test-provider fused
adb shell cmd location providers set-test-provider-enabled fused true
adb shell cmd location providers set-test-provider-location fused \
  --location 41.0082,28.9784 --accuracy 12
```

With approximate access the system rounds that position and reports an
accuracy of two kilometres, which is what 08 shows. Clearing the app's data
with `adb shell pm clear` returns it to the state 06 and 07 need.

## The files

Every capture is the whole screen, scaled to 1080 tall with a Lanczos filter
and saved as RGB. The width follows from the device, so the set holds three of
them: 497, 481 and 486.
