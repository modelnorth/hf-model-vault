# HF Vault (The Hugging Bay)

**HF Vault** is a minimal, open-source Android client by **ModelNorth** for browsing, inspecting, and archiving complete open-weight AI model repositories from **Hugging Face** directly to internal storage or an external `exFAT` USB-C drive for GPU use.

## Features
- **Zero-CLI Repo Archiving:** Search Hugging Face models, paste any `org/model` or URL, and queue the entire repository (`model*.safetensors`, `.gguf`, `config.json`, `tokenizer.json`, `README.md`, `LICENSE`) in one tap.
- **Abliterated Filter & Exact Repo Sizes:** Filter specifically for abliterated models and inspect total repository byte size + file count before downloading.
- **Unified Process Queue:** Groups all shards/configs of a model into one process card with smoothed live **MB/s** speed, **ETA**, and tap-to-inspect per-file controls.
- **Resumable HTTP Range Transfers:** Uses `Accept-Encoding: identity` and `.part` staging so multi-GB downloads survive mobile data drops and resume cleanly.
- **Internal & External Storage:** Save to `/storage/emulated/0/Download/Models` or auto-detected external USB/SD volumes (`/storage/<id>/Models`).
- **Optional Hugging Face Token:** No token needed for public models; add a Read token (`hf_...`) in Vault Settings only for gated/private repos.

## Security & Privacy
- **100% FOSS:** Zero ads, zero analytics, zero Google Play Services / Firebase.
- **HTTPS Only:** `usesCleartextTraffic="false"` and strict HTTPS redirect enforcement.
- **Path Traversal Protection:** Validates repository IDs and rejects `..` or absolute paths in file trees.
- **No Backup Leakage:** `android:allowBackup="false"` prevents `adb backup` from extracting stored tokens.
- See [PRIVACY_POLICY.md](PRIVACY_POLICY.md).

## Building from Source
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

## Distribution (F-Droid, Obtainium & Play Store)
- **Obtainium:** Add `https://github.com/ModelNorth/hf-model-vault` and track GitHub Releases (`app-release.apk`).
- **F-Droid:** Fastlane metadata is in `fastlane/metadata/android/en-US/` and a starter recipe is in `fdroid/com.hfvault.hf_model_vault.yml`.
- **Google Play Store:**
  1. Replace `signingConfigs.getByName("debug")` in `android/app/build.gradle.kts` with your release upload keystore (`key.properties`).
  2. Build an App Bundle: `flutter build appbundle --release`.
  3. Note: Google Play restricts `MANAGE_EXTERNAL_STORAGE`; if targeting Play Store without an All Files Access declaration, scope downloads to app-external/MediaStore `Downloads` and remove `MANAGE_EXTERNAL_STORAGE` from `AndroidManifest.xml`.

## License
[MIT](LICENSE) — © 2026 ModelNorth
