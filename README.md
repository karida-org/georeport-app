# Georeport

A cross-platform mobile app for [GTT-Redmine](https://github.com/gtt-project):
capture issues from photos in the field and work on assigned issues with a
map, status updates, and time tracking.

Status: early development. See the [architecture overview](docs/architecture.md)
and the [roadmap](https://github.com/karida-org/georeport-app/issues/150).

## What it talks to

The app is a client of the `redmine_gtt_sync` server plugin contract (which
builds on `redmine_gtt`). A Redmine instance needs both plugins installed,
the GTT Sync module enabled on a project, and the Use GTT Sync permission
granted, for the app to connect.

The server has to offer https, also on a local network. Released versions of
the app never connect without encryption. The certificate has to come from a
public certificate authority: on Android the app does not use authorities
that were installed on the phone by hand. For a server without public access,
some authorities issue certificates after a check through DNS.

A connection saved with an `http` address by an earlier version is tried
over https at the same host and port. If the https address is a different
one, change it in the menu of the saved connection. Unsent reports stay on
the phone until one of the two works.

## Development

Requirements: Flutter 3.50 or newer on the stable channel (the CI pin is in
`.github/workflows/ci.yml`).

```sh
flutter pub get
flutter run
```

Without a phone or simulator, `flutter run -d chrome` works for day-to-day
development (the web target exists for that purpose; mobile stays the
product). To try it against a live instance, run
`dart run tool/live_check.dart <base-url> <api-key>` first to confirm the
server side, and note that browsers need the Redmine instance to send CORS
headers, which stock Redmine does not; a phone or simulator has no such
restriction.

Only debug builds (`flutter run`) accept `http` addresses, for a Redmine on
your own computer. Release and profile builds refuse them in the app code
and in the platform settings, and no option turns that off.

Checks, as run by CI:

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

Localization: user-facing strings live in `lib/l10n/app_en.arb` (template)
and `lib/l10n/app_ja.arb`. Add every new key to both files; a test enforces
key parity. The generated Dart bindings under `lib/l10n/generated/` are
created by `flutter pub get` and are not committed.

## Releases

`version` in `pubspec.yaml` is the only source of the version, for GitHub
releases and for Google Play alike. The number after the `+` is the Android
version code. Google Play accepts each code once and phones update only to a
higher one, so raise it by at least one, in a pull request, before every
upload and every release. Codes 1 to 3 are used up by earlier releases.

Pushing a tag matching `v*.*.*` builds release artifacts and publishes them
on a GitHub Release (`.github/workflows/release.yml`): an Android APK for
direct installation, an AAB, an unsigned iOS archive, and a `SHA256SUMS`
file. The tag has to match the version in `pubspec.yaml`; a suffix such as
`-rc1` is allowed.

Android release signing is optional and configured through repository
secrets (`ANDROID_KEYSTORE` as base64, `ANDROID_KEYSTORE_PASSWORD`,
`ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`). Without them the APK/AAB are
debug-signed: fine for early testers, not accepted by app stores.

### Google Play

Test builds for the internal testing track of `org.georeport` are built and
uploaded from a maintainer's computer. The scripts are for the maintainers;
they hold no secrets and name no accounts.

**Set up once**

1. Put the upload keystore on your computer, outside the repository, and
   name it in `android/key.properties` (git-ignored). Leave the passwords
   out:

   ```properties
   storeFile=/absolute/path/to/upload-keystore.jks
   keyAlias=your-key-alias
   ```

2. Set these in your shell profile:

   | Variable | Value |
   |---|---|
   | `GEOREPORT_UPLOAD_PASSWORD_REF` | 1Password secret reference of the keystore password, `op://<vault>/<item>/<field>` |
   | `GEOREPORT_PLAY_SERVICE_ACCOUNT` | address of the service account that uploads |
   | `CLOUDSDK_ACTIVE_CONFIG_NAME` | the gcloud configuration to use; set it only for this command if your default differs |

3. In Google Cloud, enable the Google Play Android Developer API and the IAM
   Service Account Credentials API, and give your own account the role
   Service Account Token Creator on the service account. No key file is
   needed.
4. In Play Console, invite the service account as a user, for this app only,
   with the permissions to view app information, edit and delete draft apps,
   and release to testing tracks.

**Build**

```sh
tool/build_android_release.sh
```

This writes `dist/georeport-<version>.aab` and fails unless the bundle is
signed with the upload key. `--check` only checks the setup.

**Upload**

The very first bundle of a new app has to be uploaded by hand in Play
Console; the API accepts the ones after it:

```sh
tool/play_upload.sh --notes-ja "..." --notes-en "..."
```

The release is saved as a draft. Publish it in Play Console or with
`tool/play_upload.sh --publish-draft`, or add `--publish` to send it to the
internal testers right away.

Google Play signs what it delivers with its own key. An app installed from a
GitHub Release therefore cannot be updated from Google Play, or the other
way round: uninstall it first, after sending what is in the outbox.

## Contributing

Issue-first: every change starts as a GitHub issue and lands via pull
request. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

Distribution through app stores whose terms conflict with the plain GPL
(notably the Apple App Store) is covered by an additional permission under
GPLv3 section 7: see
[LICENSE-APPSTORE-EXCEPTION](LICENSE-APPSTORE-EXCEPTION). Contributions
are accepted under GPL-3.0-or-later including this additional permission.
