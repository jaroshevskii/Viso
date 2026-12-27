# Viso

An iOS app that labels photos on the device and exports the labels as CSV.

https://github.com/user-attachments/assets/54f08f6b-a5ab-4ed0-b752-99d8cc0f970d

> The project is being rebuilt. This page describes what the code does today.

## What works

- Import several images from the photo library.
- Label each image with Apple's Vision framework.
- Generate a text interpretation of the labels with Foundation Models, if Apple Intelligence is available.
- Export labels and confidence values as CSV.

Photos are processed on the device. The app has no server and makes no network requests of its own.

## Known limits

- The language model sees the labels, not the photo, so its text can include things that are not there.
- Photos and results are lost when the app closes.
- If one image in a selection can't be labelled, the whole selection fails without a message.
- Use a device. In a separate test program, the Vision request used for labelling failed in the iOS 27.2 simulator.
- The app itself has no tests yet. Only the date model in `Packages/VisoKit` does.

## Build

Requires Xcode 27.2. The app runs on iOS 26 or later.

```bash
git clone https://github.com/jaroshevskii/Viso.git
open Viso/Viso.xcodeproj
```

Built with SwiftUI and [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture).

## License

[MIT](LICENSE.md)
