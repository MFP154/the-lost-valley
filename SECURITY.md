# Secrets policy

Nothing secret is committed to this repository.

- `release.keystore` lives outside the project tree, at `/workspace/secrets/release.keystore`
  (permissions 600). It is never copied into the project and never committed.
- The release keystore password is **not** in `export_presets.cfg`. That line is empty.
  Builds read it from the environment variable `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`
  or from `/workspace/secrets/keystore.env` (not committed, listed in `.gitignore`),
  and `build_release.sh` writes it into the preset only while the export runs.
- `keystore/debug_password="android"` stays in the preset: that is the Android SDK's
  public default debug password, not a secret.
- `.gitignore` blocks `*.keystore`, `*.jks`, `.env`, `secrets/`, `export_credentials.cfg`,
  `build/`, `releases/`, `.godot/`.

Build: `./build_release.sh`
