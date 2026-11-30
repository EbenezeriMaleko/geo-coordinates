# geo_coordinates

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Google Maps on iOS

Copy `ios/Flutter/GoogleMaps.local.xcconfig.example` to
`ios/Flutter/GoogleMaps.local.xcconfig` and set `GOOGLE_MAPS_IOS_API_KEY` to your
iOS Maps key. Enable Maps SDK for iOS and authorize the app's bundle identifier
in Google Cloud. The local file is ignored by Git.

Debug, Profile and Release use the Flutter configuration files, which include
both CocoaPods settings and the local Maps key. Keep these as the Runner target's
base configurations when updating CocoaPods. The build checks that the key
reaches the app's Info.plist before packaging.

After changing native configuration, stop the app and perform a full rebuild;
hot reload and hot restart cannot update the iOS app's Info.plist.
