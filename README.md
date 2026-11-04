# Inspection Photo POC

Flutter spike for Android, iOS and Web. Select an image or take a photo, crop it or draw with freehand, line, arrow, rectangle or ellipse, then preview and export a stamped PNG. The web Camera action opens a live camera preview. Choose photo is available if the browser blocks camera access.

The timestamp uses local device time when the app receives the photo. GPS uses the current device location, including for an imported file. Coordinates appear in decimal degrees. If a location fix is unavailable within eight seconds, the stamp shows Location unavailable. The stamp appears in the result preview and is applied to the final pixels after crop and drawing. The original is left alone. Processing stays on-device. The longest image side is capped at 2048 pixels for the demo.

## Run

Use a current stable Flutter SDK (this project targets Flutter 3.44 and Dart 3.12) and Python 3.9 or newer. The archive contains the app source and a generator for standard Android, iOS and Web scaffolding.

```sh
python setup.py
flutter pub get
flutter analyze
flutter run -d chrome
```

For Android, use `flutter run -d <device-id>` with an Android SDK and an emulator or connected device. For iOS, build on macOS with Xcode and use a physical device to check camera capture and sharing.

```sh
flutter build web --release
```

Publish the contents of `build/web` to an HTTPS static host. Camera and GPS require browser permission and a secure context (HTTPS or localhost). On the web, Export PNG uses the browser share feature if available and falls back to a download. On mobile it opens the system share sheet.

## Demo checks

1. In Chrome, upload a JPG, crop near the original bottom edge, draw a line and an ellipse, then export. Open the PNG and check the two stamp lines are embedded at the bottom of the cropped image.
2. Open Camera on an HTTPS origin with a webcam and grant camera and location permissions. Repeat with location denied and verify the explicit unavailable state.
3. Repeat on Android Chrome, iOS Safari and the native Android/iOS apps. Try a portrait camera photo, a large JPEG and an iPad share action.

The supplied source was reviewed against package documentation. Flutter analyze, release build, live browser testing and native device testing were not run in the delivery environment.
