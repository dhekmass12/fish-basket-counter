# FishCount AI — Flutter Mobile App

A mobile application that counts fish baskets in photos using AI-powered detection.

## Features

- **Camera capture** — take a photo directly with the device camera
- **Gallery import** — pick an existing photo from the gallery
- **AI analysis simulation** — animated loading flow simulating neural network inference
- **Result display** — basket count with per-detection confidence scores
- **Modern UI** — ocean-teal color theme, smooth animations, bottom sheets

## App Flow

```
HomeScreen  →  PreviewScreen  →  ResultScreen
   │                │                 │
Take photo /   Review image /    See basket
Pick image     Trigger analysis   count & details
```

## Project Structure

```
flutter_app/
├── pubspec.yaml                        # Dependencies
├── lib/
│   ├── main.dart                       # App entry point
│   ├── app.dart                        # MaterialApp root
│   ├── theme/
│   │   └── app_theme.dart             # Colors, typography, button styles
│   └── screens/
│       ├── home_screen.dart           # Image source selection
│       ├── preview_screen.dart        # Image preview + analyze trigger
│       └── result_screen.dart         # Count result display
├── android/
│   ├── app/src/main/AndroidManifest.xml   # Camera/storage permissions
│   └── ...
└── ios/
    ├── Runner/Info.plist              # NSCamera/NSPhotoLibrary permissions
    └── Podfile
```

## Setup & Run

### Prerequisites

Install Flutter SDK: https://docs.flutter.dev/get-started/install

### Steps

```bash
# 1. Navigate to the app directory
cd flutter_app

# 2. Install dependencies
flutter pub get

# 3. Run on a connected device or emulator
flutter run
```

### Build APK (Android)

```bash
flutter build apk --release
```

### Build IPA (iOS)

```bash
flutter build ios --release
```

## Connecting the Neural Network (Back End)

The `PreviewScreen` contains a `_analyzeImage()` method with a simulated delay.
Replace this with a real API call:

```dart
Future<void> _analyzeImage() async {
  setState(() => _isAnalyzing = true);

  // Replace the lines below with your actual API call:
  final response = await http.post(
    Uri.parse('https://your-api.example.com/count'),
    body: await widget.imageFile.readAsBytes(),
  );
  final result = jsonDecode(response.body);
  final count = result['basket_count'] as int;
  final confidence = result['confidence'] as double;

  Navigator.pushReplacement(context, MaterialPageRoute(
    builder: (_) => ResultScreen(
      imageFile: widget.imageFile,
      basketCount: count,
      confidence: confidence,
    ),
  ));
}
```

## Dependencies

| Package | Version | Purpose |
|---------|---------|---------|
| `image_picker` | ^1.1.2 | Camera & gallery access |
| `cupertino_icons` | ^1.0.6 | iOS-style icons |
