# Canveso

Drawing and coloring for iPhone, iPad and Android.

- **ios-native**: original SwiftUI iPhone and iPad application.
- **android-flutter**: Flutter Android application, under active development.

## Building

The public repository contains source code only. Proprietary third-party brush and paper resources, personal test images, signing credentials, API secrets and build products are excluded. Supply the required resource bundles separately with appropriate redistribution rights before building. Open `ios-native/ColorStudio.xcodeproj` for native iOS. For Android, configure Flutter and the Android SDK, supply assets referenced in pubspec.yaml, then run `flutter pub get` and `flutter run` from `android-flutter`.

Billing and production deployment require separate configuration.

## Rights

All rights reserved. Public visibility does not grant an open-source license.
