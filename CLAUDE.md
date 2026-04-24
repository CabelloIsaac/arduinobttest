# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a Flutter application (`arduinobttest`) intended for Bluetooth communication with Arduino devices. It is currently at the scaffolded starter stage (default Flutter counter app).

## Commands

```bash
# Run the app (choose a target device)
flutter run

# Run on a specific device
flutter run -d <device-id>

# List available devices
flutter devices

# Run tests
flutter test

# Run a single test file
flutter test test/widget_test.dart

# Analyze code
flutter analyze

# Get dependencies
flutter pub get

# Build for Android
flutter build apk

# Build for iOS
flutter build ios
```

## Architecture

- `lib/main.dart` — app entry point; currently contains `MyApp` (root widget) and `MyHomePage` (stateful counter widget)
- `test/widget_test.dart` — widget tests using `flutter_test`

The app uses Material Design (`uses-material-design: true`) with no additional packages beyond `cupertino_icons` and `flutter_lints`.

## Linting

Lint rules are configured via `analysis_options.yaml`, inheriting from `package:flutter_lints/flutter.yaml`. Run `flutter analyze` to check for issues.
