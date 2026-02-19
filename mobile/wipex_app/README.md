# wipeX Mobile App (Flutter + Rust)

This directory will contain the Flutter app that uses `wipex_ffi` (Rust, flutter_rust_bridge) for core scanning.

Prereqs:
- Install Flutter SDK
- Install Rust toolchains and targets (Android/iOS) and `cargo-ndk`
- `dart pub global activate flutter_rust_bridge_codegen`

Steps:
1. Create the Flutter app here:
   - `flutter create .`
   - `flutter pub add flutter_rust_bridge ffi permission_handler`
2. Generate bindings:
   - `flutter_rust_bridge_codegen generate --rust-input ../../wipex_ffi/src/lib.rs --dart-output lib/bridge_generated.dart`
3. Build Rust libs for Android:
   - `cargo ndk -t arm64-v8a -t armeabi-v7a -t x86_64 -o android/app/src/main/jniLibs build -p wipex_ffi --release`
4. Run:
   - `flutter run`



