# wipeX

wipeX is a mobile-first storage cleanup project that combines a Flutter app with Rust scanning/deletion logic.

## Current Status

This repository is in active development.

- Rust workspace crates (`wipex_core`, `wipex_core_mobile`, `wipex_ffi`) are present.
- Flutter app is under `mobile/wipex_app`.
- `flutter_rust_bridge` bindings are generated, but the app currently uses a Dart-side `RustApi` implementation in `mobile/wipex_app/lib/rust_api.dart` for scanning/deletion flows.

## What It Can Do Today

- Scan for duplicate files (size + hash based in core logic)
- Scan for large files
- Delete selected files
- Secure delete selected files (multi-pass overwrite in Rust core mobile crate)

## Repository Layout

```text
wipeX/
  wipex_core/          # Main Rust core (derived from Czkawka-style architecture)
  wipex_core_mobile/   # Mobile-focused scanning/deletion functions
  wipex_ffi/           # Flutter Rust Bridge crate (cdylib/rlib)
  mobile/wipex_app/    # Flutter application
  instructions/        # Upstream/inherited docs
  misc/                # Utility scripts and experiments
```

## Prerequisites

- Rust `1.86.0` or newer (workspace targets edition 2024 in `wipex_core`)
- Flutter SDK (Dart `>=3.0.0 <4.0.0` per `pubspec.yaml`)
- Android toolchain for mobile builds:
  - Android SDK + NDK
  - `cargo-ndk` for Rust Android artifacts
- Optional FRB codegen tool:
  - `dart pub global activate flutter_rust_bridge_codegen`

## Quick Start

### 1. Validate Rust workspace

```bash
cargo check -p wipex_core_mobile
cargo check -p wipex_ffi
```

### 2. Run Flutter app

```bash
cd mobile/wipex_app
flutter pub get
flutter run
```

## Building Rust FFI Libraries for Android

From repository root:

```bash
cargo install cargo-ndk
cargo ndk -t arm64-v8a -t armeabi-v7a -t x86_64 \
  -o mobile/wipex_app/android/app/src/main/jniLibs \
  build -p wipex_ffi --release
```

Then run Flutter:

```bash
cd mobile/wipex_app
flutter run
```

## Regenerating Flutter Rust Bridge Bindings

If you change FFI-exposed Rust APIs in `wipex_ffi/src/lib.rs`, regenerate bindings:

```bash
flutter_rust_bridge_codegen generate \
  --rust-input wipex_ffi/src/lib.rs \
  --dart-output mobile/wipex_app/lib/frb_generated.dart
```

Note: the generated files exist, but app runtime integration is still being finalized.

## Development Notes

- Workspace members are currently:
  - `wipex_core_mobile`
  - `wipex_ffi`
- `wipex_core` exists as a standalone crate and is used by `wipex_ffi`, but is not listed in workspace `members` yet.
- Existing `justfile` and some docs were inherited from upstream Czkawka and may contain tasks not directly applicable to wipeX.

## Roadmap (Near-Term)

- Wire Flutter screens to FRB-generated API end-to-end
- Unify duplicate-scan logic between Dart and Rust paths
- Improve Android storage-permission UX
- Add reproducible CI build/test pipeline for Rust + Flutter

## Changelog

Historical changelog content currently reflects upstream Czkawka history:

- `Changelog.md`

Project-specific wipeX release notes should be tracked separately going forward.

## Licenses

- Rust core license: MIT (`wipex_core/LICENSE_MIT`)
- Icons license: CC BY 4.0 (`LICENSE_CC_BY_4_ICONS`)

