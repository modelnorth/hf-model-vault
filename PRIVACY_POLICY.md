# Privacy Policy — HF Vault

**Effective Date:** December 13, 2026  
**Developer:** ModelNorth

HF Vault is an open-source, offline-first utility for downloading public and authorized model repositories from Hugging Face.

## Data Collection
- **We collect zero personal data, analytics, telemetry, crash reports, or usage tracking.**
- HF Vault contains **no** advertising SDKs, third-party trackers, or analytics libraries.

## Network Requests
- The app communicates **only** over HTTPS with `huggingface.co` (and Hugging Face's official CDN endpoints for file downloads) when you search models, inspect repository file trees, or download files.

## Local Storage & Credentials
- If you optionally enter a Hugging Face Read Token (`hf_...`) for gated/private repositories, it is stored **locally on your device** in private app preferences (`SharedPreferences`) and is transmitted **only** to `huggingface.co` over HTTPS.
- `android:allowBackup` is disabled (`false`) so local preferences are not included in Android cloud/ADB backups.
- Downloaded model files are saved directly to the storage directory you choose (default: `/storage/emulated/0/Download/Models`).

## Contact
For questions or security disclosures, open an issue at `https://github.com/ModelNorth/hf-model-vault`.
