# Threat model: Georeport app

## 1.1 Header

- **Project**: Georeport, the mobile app for GTT-Redmine, version 0.2.0
  in `pubspec.yaml` (release tags `v0.1.0` and `v0.1.1`), repository
  <https://github.com/karida-org/georeport-app>.
- **Version binding**: commit `90af3c3fcc10aec80e0343657b66811e2c66b54f`
  (2026-12-24). A report against version *N* is triaged against the
  model as it stood at *N*, not HEAD. Uncommitted work and unmerged branches
  are not modeled. One addition was made later: the file of time
  entries the server has not confirmed, as of commit `83bd482` (2026-12-25).
- **Date**: 2026-12-16, corrected 2026-12-24 and 2026-12-25.
- **Authors**: first draft produced for the maintainers with AI assistance,
  from the repository alone (draft-first mode). The maintainer answered
  all 24 questions of the draft on 2026-12-16 and accepted the result. The
  correction of 2026-12-24 follows the code: gaps recorded at acceptance are
  closed, and the two properties that the answers to Q7 and Q8 promised
  after a fix are now claimed.
- **Generation metadata**:
  - Model/agent: Claude Opus 5.5 (`claude-opus-5-5`), run inside Claude Code.
  - Effort level: session default (not pinned by the run).
  - Plugins/skills: the Alpha-Omega `threat-model` plugin, version 1.2.1 at
    commit `192fd60cd0afe8851128ce4c68ed68c174c11948`, with the specialists
    `threat-model-recon`, `threat-model-surface`, `threat-model-interview`
    (draft-first mode), `threat-model-authoring`, `threat-model-backtest` and
    `threat-model-sidecar`; the plugin validator and exporter were run from
    the same checkout. An unpublished question bank extension was also used, for its sections on hosted services (applied to the client of one), multi-tenant services (applied to one app that serves many unrelated instances) and meta questions. No other MCP server or tool fed
    content into the model.
- **Related models**: the server side this app relies on,
  [redmine_gtt_sync](https://github.com/karida-org/redmine_gtt_sync), has
  its own threat model in that repository. This model covers only the app;
  a report about what the server accepts, stores or authorizes belongs to
  that model.
- **Reporting cross-reference**: §1.11 (claimed-property) findings go
  privately, as `SECURITY.md` says: GitHub private vulnerability reporting
  on this repository, or e-mail as the alternative. §1.3 / §1.12 findings are closed by citing this
  document.
- **Status**: accepted, ratified by the maintainer on 2026-12-16; no open
  questions. Any
  disposition that closes a report against the reporter must be licensed by
  a **documented** or **maintainer** claim; an **inferred** claim may
  escalate a report but never close it, and an **assumption** closes only
  what the triage policy below permits.
- **Triage policy**: `strict`. An **assumption** behaves like an
  **inferred** claim: it escalates and never closes.
- **Provenance legend**: *(documented, source)* = stated in the named
  maintainer-authored source (the README, `CONTRIBUTING.md`, a doc comment
  in the source, a comment in a shipped configuration file or workflow);
  *(maintainer, YYYY-MM)* = confirmed by a maintainer in answer to a
  question from this process; *(assumption, QN)* = a conservative default
  awaiting a maintainer answer; *(inferred, QN)* = reasoned from code or the
  absence of a feature and awaiting a maintainer answer. At acceptance no
  claim in this model carries either of the last two tags.
- **Glossary**: a short plain-language key is at the end of this document
  (see "Glossary" after §1.19).
- **Confidence**: 177 documented / 84 maintainer / 0 inferred / 0 assumption. Counting rule: one tag per parenthesized provenance marker in the body (§1.2 onward, header excluded), table cells and bullets alike; the plugin validator counts the same way.
- **Backtest note**: routed a 26-item corpus (4 items with a real historical outcome from this repository's fix commits and closed issues, 22 synthesized) in 13 clusters across 7 of the 8 contract dimensions (no item for recursive topology), first against the draft and again after ratification for the areas the answers changed. Dispositions: 13 `VALID`, 1 `VALID-HARDENING`, 6 `BY-DESIGN: property-disclaimed`, 4 `KNOWN-NON-FINDING`, 1 `OUT-OF-MODEL: adversary-not-in-scope`, 1 `OUT-OF-MODEL: unsupported-component`, 0 `OUT-OF-MODEL: non-default-build`, 0 `OUT-OF-MODEL: dependency-contract`, 0 `MODEL-GAP`. Fail-safe figure: 0 of the 4 historically-fixed items routed to a closing disposition (3 `VALID`, 1 `VALID-HARDENING`). 11 of 26 close outright; 1 escalates, because its licensing disclaimer (`author-content-size-limit`) is absence-based and security-critical, so the silence floor stops it from closing. Ten synthesized items route `VALID`; five of them described gaps in claimed properties at the first modeled commit, which are closed at this one; the same reports would be `VALID` again if a gap came back. Re-routed on 2026-12-24 for the changed areas: the reports about a tracking image in issue text and about a shared `file://` address moved from `BY-DESIGN` to `VALID`, because both are now claimed; so did the report about an API key read on the way to an `http` instance, because release builds now require `https` (the figures above include this). The routing table stays producer-side in an ignored file; only these aggregate figures are published.

Georeport is a cross-platform mobile app, written in Flutter, for people who
work on issues of a GTT-Redmine instance in the field. The user enters the
address of an instance, signs in with a Redmine API key or through OAuth in
the system browser, and then captures new issues from photos with a
location, works on assigned issues on a map, updates their status, logs
time and, if they opt in, shares their position with the instance. It talks
to the instance through the `redmine_gtt_sync` server plugin contract, plus
a few stock Redmine REST endpoints, and keeps an offline outbox and caches on
the device. The person using the app, and the organisation that runs the
instance, are the integrators.

> **Triager quick-start.** Given an inbound finding:
>
> 1. Read the triage policy above (`strict`). It decides what an
>    **assumption** may do in step 9.
> 2. Locate the sink: look up its row in the §1.7 input-trust table, or the
>    §1.8 output table for "downstream may assume X" findings.
> 3. Locate the contract dimension (numeric domain, failure atomicity,
>    topology, callback execution, serialization, lifecycle, concurrency,
>    resource complexity) and follow the component's matrix row in §1.7 to
>    the owning claim.
> 4. Check the attacker capability and the control kind against §1.7 and
>    §1.10. Tell apart content an instance user wrote, content the instance
>    itself serves, and what another app on the device sends.
> 5. Check the affected component against §1.2 / §1.3, and any required
>    configuration or build against §1.6.
> 6. If the root cause is in a dependency or the platform, apply §1.9.
> 7. Apply the §1.17 precedence order, beginning with an exact §1.15 match.
> 8. Assign exactly one §1.17 disposition and cite the licensing section. If
>    none fits, assign `MODEL-GAP` and trigger §1.16; do not improvise.
> 9. **Before closing, check the provenance of the licensing claim.** This
>    applies to every `OUT-OF-MODEL: *`, `BY-DESIGN: *` and
>    `KNOWN-NON-FINDING` route; `VALID` and `MODEL-GAP` are unaffected.
>    - **documented** or **maintainer**: close.
>    - **inferred**: escalate, never close, under either policy.
>    - **assumption**: escalate under `strict` (this model). Under `relaxed`
>      it could provisionally close a low-blast-radius route, never
>      `KNOWN-NON-FINDING`, a security-critical `property-disclaimed`, or
>      `dependency-contract`.
>    - A disclaimer resting only on the docs being **silent** never closes a
>      security-critical report, a `KNOWN-NON-FINDING`, or a
>      `dependency-contract` route.
>    Record the outcome as `closed`, `provisional` or `escalated`. An
>    escalated finding keeps its disposition; it is not a `MODEL-GAP`.

## 1.2 Scope and intended use

The app is a client of one contract: it feature-detects an instance through
the public capabilities probe and talks to the `redmine_gtt_sync` endpoints,
using stock Redmine REST only where the contract has no write endpoint
*(documented, README.md section What it talks to)* *(documented, CONTRIBUTING.md section Conventions)*. Mobile (Android and iOS) is the product; the web target
exists for day-to-day development only *(documented, README.md section Development)*. One installed app can hold several saved connections to
unrelated instances and switches between them *(documented,
`lib/src/connections/connection_manager.dart` `ConnectionManager` doc
comment)*. Distribution today is a GitHub Release with an Android APK and
AAB and an unsigned iOS archive; test builds for the internal testing
track of Google Play are built and uploaded from a maintainer's computer
*(documented, README.md section Releases)*. On that path Google holds the app
signing key; the upload key only proves who uploads.

Roles, as the client of a hosted service needs them:

- **User (trusted for their own session)**: the person holding the device
  and the credentials they entered. The app acts with the full rights of
  their Redmine account or of their OAuth grant *(maintainer, 2026-12)*.
- **Configured instance (trusted for content, not for moving credentials)**:
  the Redmine instance at the address the user entered, its operator and its
  administrators. Its responses are trusted for meaning and checked for
  shape; it is not trusted to send the app's credentials or OAuth grant to
  another origin *(maintainer, 2026-12)* *(documented,
  `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)*.
- **State author (untrusted)**: any other account on the same instance that
  can write what this user later sees: issue subjects and descriptions,
  journal notes, custom field values, attachment names *(maintainer, 2026-12)*.
- **Other apps on the device (untrusted)**: they can send images to the
  share target and open `georeport://` links *(maintainer, 2026-12)*.
- **Release maintainer (trusted)**: whoever can push to the repository, push
  a `v*.*.*` tag or run the release workflow by hand *(maintainer, 2026-12)*, and
  whoever can use the upload key or the service account that uploads to
  Google Play *(documented, README.md section Google Play)*.

| Component family | Representative entry point | Touches outside the process? | In model? | Provenance |
| --- | --- | --- | --- | --- |
| `connection-onboarding` | `normalizeBaseUrl` and `isUsableBaseUrl` in `lib/src/api/base_url.dart`, `ConnectionManager.probe` and `connectWithApiKey` | network (probe, credential check) | in | *(documented, `lib/src/api/base_url.dart` `normalizeBaseUrl` doc comment)* |
| `oauth-signin` | `oauthConfigFor` in `lib/src/auth/oauth_config.dart`, `OAuthFlow.authorize`, `TokenManager`, the `georeport://oauth/callback` intent filter and URL type | system browser, deep links, network (token endpoint) | in | *(documented, `lib/src/auth/oauth_flow.dart` `OAuthFlow` doc comment)* |
| `credential-storage` | `ConnectionStore` and `SecureSecretStore` in `lib/src/connections/connection_store.dart`, `ConnectionSessions`, `ConnectionManager.remove` | platform secure storage, network (revocation) | in | *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)* |
| `gtt-sync-client` | `GttSyncClient` in `lib/src/api/gtt_sync_client.dart`, `OriginGuard` in `lib/src/api/origin_guard.dart`, the response models in `lib/src/api/models/`, location publishing in `lib/src/features/location/location_sharing.dart`, the Android network security config | network (the instance) | in | *(documented, `lib/src/api/gtt_sync_client.dart` `GttSyncClient` doc comment)* |
| `content-rendering` | `RichTextBody`, `AuthedImage`, tracker icons in `lib/src/map/`, the issue map, the timer notification, share-out and maps hand-off | network (tiles, attachment images), notifications, other apps | in | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| `capture-outbox` | the capture flow, `exifLocationOf`, `shrinkForUpload`, `DraftStore`, `UploadQueue`, `DraftSubmitter` | camera, photo library, filesystem, network | in | *(documented, `lib/src/capture/queue/draft_store.dart` `DraftStore` doc comment)* |
| `share-intake` | `MainActivity` in `android/app/src/main/kotlin/org/georeport/MainActivity.kt` and `ShareIntake` in `lib/src/share/share_intake.dart` | other apps' content providers, filesystem (cache) | in | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` class comment)* |
| `on-device-data` | `IssuesCache`, `ConnectionMetaCache`, `SchemaCache`, `UnansweredTimeEntryStore`, the timers file, the shared preferences, offline map regions, the Android backup rules | filesystem, preferences | in | *(documented, `lib/src/issues/issues_cache.dart` `IssuesCache` doc comment)* |
| `release-pipeline` | `.github/workflows/ci.yml`, `.github/workflows/release.yml`, `android/app/build.gradle.kts` signing config, `tool/build_android_release.sh`, `tool/play_upload.sh` | GitHub Actions, repository secrets, GitHub Releases, Google Play | in | *(documented, README.md section Releases)* |
| `redmine-server` | Redmine with `redmine_gtt` and `redmine_gtt_sync` | network | out (see §1.3) | *(documented, README.md section What it talks to)* |
| `basemap-provider` | the MapLibre style at `https://tiles.openfreemap.org/styles/liberty` and its tiles | network | out (see §1.3) | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |
| `platform-and-browser` | Android and iOS, the Keystore and Keychain, the system browser, maps apps | device | out (see §1.3) | *(maintainer, 2026-12)* |
| `web-target` | `web/`, `flutter run -d chrome` | browser | out (see §1.3) | *(documented, README.md section Development)* |
| `dev-tooling` | `tool/live_check.dart`, `test/` | n/a | out (see §1.3) | *(documented, README.md section Development)* |

## 1.3 Out of scope (explicit non-goals)

- **Not the server.** What an instance accepts, stores, authorizes or
  returns is the server's contract, modeled in the `redmine_gtt_sync`
  repository. The app relies on Redmine for workflow and permissions and
  sends its writes through stock REST on purpose *(documented,
  `lib/src/api/gtt_sync_client.dart` `createIssue` doc comment)*. Findings
  there are `OUT-OF-MODEL: unsupported-component` here.
- **Not a browser for untrusted sites.** The app talks to the one instance
  the user chose, plus the basemap provider. It is not meant to be pointed at
  an address the user does not trust *(maintainer, 2026-12)*.
- **The basemap provider** serves the style and tiles that every map in the
  app loads, from a third party by default *(documented,
  `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)*. Its own defects
  are upstream; what the app discloses to it is in §1.8.
- **The platform** (Android, iOS, the Keystore and Keychain behind the
  secure storage, the system browser, the maps apps the app hands a
  destination to) is trusted to keep the app's sandbox and to show the right
  sign-in page *(maintainer, 2026-12)*.
- **The web target** exists for development; stock Redmine sends no CORS
  headers, so it does not reach a real instance without changes on the
  server *(documented, README.md section Development)*. Findings that need the web
  build are `OUT-OF-MODEL: unsupported-component` *(maintainer, 2026-12)*.
- **Development tooling.** `tool/live_check.dart` takes an API key on the
  command line to check a server; it and `test/` are not shipped in the app
  *(maintainer, 2026-12)*.
- **The iOS archive** is built without signing and cannot be installed as
  published; it is proof that the iOS build compiles *(documented,
  `.github/workflows/release.yml` iOS build comment)*. iOS distribution is
  out of scope until it exists *(maintainer, 2026-12)*.
- **Threats not defended against**, each with a reason: a person who holds
  the unlocked device (they hold the session); malware with root or
  accessibility control of the device (it can read any app); a malicious or
  compromised instance acting within its own data (it is the user's chosen
  server, see the roles in §1.2); and the release maintainer *(maintainer, 2026-12)*.

## 1.4 Trust boundaries and data flow

```mermaid
flowchart LR
  subgraph device["Device (app sandbox = trust boundary)"]
    User["User"]
    Onb["connection-onboarding"]
    OAuth["oauth-signin"]
    Cred[("credential-storage: secure storage")]
    Client["gtt-sync-client"]
    Render["content-rendering"]
    Cap["capture-outbox"]
    Share["share-intake (Android)"]
    Data[("on-device-data: caches, outbox files, prefs")]
  end
  subgraph untrusted["Untrusted (§1.10 in-scope actors)"]
    Apps["Other apps on the device"]
    Net["On-path network"]
    Author["State authors on the instance"]
  end
  subgraph remote["Remote"]
    Inst["Configured instance (Redmine + redmine_gtt_sync)"]
    Browser["System browser"]
    Tiles["Basemap provider"]
  end
  User -->|"instance address, API key"| Onb
  Onb --> Client
  OAuth -->|"authorize URL"| Browser
  Browser -->|"georeport://oauth/callback"| OAuth
  Apps -->|"share intents, georeport:// links"| Share
  Apps -.->|"georeport:// links"| OAuth
  OAuth --> Cred
  Onb --> Cred
  Cred --> Client
  Client <-->|"HTTPS or HTTP"| Inst
  Net -.-> Client
  Author -->|"issue text, names"| Inst
  Client --> Render
  Client --> Data
  Cap --> Data
  Share --> Cap
  Cap --> Client
  Render -->|"style, tiles"| Tiles
```

Trust transitions:

- **The instance address** is trusted configuration that is also a URL. The
  user types it; the app adds `https://` when no scheme is given
  (`lib/src/api/base_url.dart:11`) *(documented, `lib/src/api/base_url.dart` `normalizeBaseUrl` doc comment)*.
  Release and profile builds refuse an `http` address, and try one saved by
  an earlier version over `https` at the same host and port
  (§1.11 `transport-security-enforced`). Everything the app later sends with
  credentials goes to this origin, also after a redirect
  (§1.11 `credentials-confined-to-instance-origin`).
- **The capabilities probe** is public and unauthenticated; it decides
  whether OAuth is offered. Its OAuth endpoints are accepted only when they
  are same-origin with the address, and its redirect URI only when it uses
  the app's own scheme *(documented, `lib/src/auth/oauth_config.dart`
  `oauthConfigFor` doc comment)*.
- **An API key** becomes "saved" only after the instance accepts it on an
  authenticated call that asks who the user is *(documented,
  `lib/src/api/gtt_sync_client.dart` `validateAuth` doc comment)*. OAuth
  tokens are saved right after a successful token exchange, before the
  optional current-user lookup, whose failure does not reject the session
  (`lib/src/connections/connection_manager.dart:143`).
- **Responses** from the instance are trusted for meaning once the request
  went to the configured origin; content inside them that other accounts
  wrote stays untrusted text *(maintainer, 2026-12)*.
- **Shared images** cross from another app's content provider into the
  app's cache directory as soon as the intent arrives, and are deleted there
  once the app has read them *(documented,
  `android/app/src/main/kotlin/org/georeport/MainActivity.kt` class comment)*.

Reachability precondition per component:

- `connection-onboarding`: reachable from the address and key the user types,
  and from the probe response of that address.
- `oauth-signin`: reachable from the probe response, from any
  `georeport://oauth/callback` link while a sign-in is pending, and from the
  token endpoint's response.
- `credential-storage`: reachable from the onboarding and refresh paths that
  write secrets, and from connection removal.
- `gtt-sync-client`: reachable from any response of the configured instance,
  including redirects, and from the network path to it.
- `content-rendering`: reachable from text, geometry, icons and attachment
  references in instance responses.
- `capture-outbox`: reachable from photos the user takes or picks, their
  EXIF, the user's form input, and the instance's answers to submissions.
- `share-intake`: reachable from an `ACTION_SEND` or `ACTION_SEND_MULTIPLE`
  intent with an `image/*` type from any app (Android only).
- `on-device-data`: reachable from what the other components write; direct
  access to the files needs the device or a backup of it.
- `release-pipeline`: reachable from a pull request (CI), a tag push or a
  manual dispatch (release). The Google Play scripts run only on a
  maintainer's computer.

## 1.5 Assumptions about the environment

- **Runtime**: Flutter 3.50 on the stable channel, pinned to 3.50.3 in CI
  *(documented, README.md section Development)*. Android `compileSdk` 37 with
  Flutter's default `minSdk` and `targetSdk` *(documented,
  `android/app/build.gradle.kts` compileSdk comment)*. Dart code runs on one
  isolate; concurrency is asynchronous, not parallel *(maintainer, 2026-12)*.
- **Sandbox**: on-device data lives in the app's private documents and cache
  directories and in the platform secure storage; the model relies on the
  operating system to keep other apps out *(maintainer, 2026-12)*.
- **Backup**: on Android, cloud backup and device transfer exclude the
  root, file, database, shared-preference and external domains, and `android:allowBackup` is false at
  `android/app/src/main/AndroidManifest.xml:17` *(documented, `android/app/src/main/res/xml/data_extraction_rules.xml`
  header comment)*. On iOS no file is excluded from device backup
  *(maintainer, 2026-12)*.
- **Network**: release and profile builds refuse cleartext in three places:
  the app's own requests, every Dart socket (`lib/main.dart:16`), and the platform
  settings, which cover native code such as the map. Android sets
  `cleartextTrafficPermitted` to false; iOS keeps App Transport Security
  without an exception in `ios/Runner/Info.plist`. The platform settings do
  not reach Dart sockets, so neither half replaces the other
  *(documented, `lib/src/api/https_only_sockets.dart` `HttpsOnlySockets` doc comment)*.
  User-installed certificate authorities are trusted by native code on
  Android, and not by the app's own requests there
  *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)*.
- **Clock**: OAuth expiry is computed from the device clock at the time of
  the token response; a wrong clock causes early or late refreshes, and a
  401 still triggers one forced refresh *(documented,
  `lib/src/auth/oauth_tokens.dart` `isExpiring` doc comment)*.

No-surprise side-effects inventory. These are negative claims about the
app's own sources (`lib/src/`)
and its Android activity. The plugins named in §1.9 could do more on the
app's behalf.

- **No child processes and no dynamic code loading** in `lib/src/` or
  `MainActivity.kt` *(maintainer, 2026-12)*.
- **Network destinations**: the configured instance; its token and revoke
  endpoints; the basemap style and tile hosts; for an attachment download only, the host the instance redirects it to, without credentials; the platform maps apps through a
  directions URL *(maintainer, 2026-12)*.
- **Filesystem writes**: the outbox under the documents directory, the
  issues, session and schema caches, the timers file and the file of time entries the server has not confirmed there, MapLibre's offline region store,
  and copies of shared and picked photos under the cache directory, deleted
  once read (a picked copy that the app never got to read stays there until
  the system clears the cache)
  *(maintainer, 2026-12)*.
- **Secure storage**: the connection list, the active connection id, one
  secret record per connection and the ids of removals still to be finished *(documented,
  `lib/src/connections/connection_store.dart` `ConnectionStore` doc
  comment)*.
- **System log**: `debugPrint` lines in release builds carry instance
  addresses, connection labels and error texts; no API key or token is
  printed. An address with a user name or password in it is refused
  (`lib/src/api/base_url.dart:50`), and the app leaves both out when it prints the address of a connection saved by an earlier version (`lib/src/connections/connection_manager.dart:90`) *(maintainer, 2026-12)*.
- **Location**: read only when the user captures a photo or has turned on
  location sharing for the active connection, and only in the foreground
  *(documented, `lib/src/features/location/location_sharing.dart`
  `locationSharingProvider` doc comment)*.
- **Notifications**: one ongoing notification while a time tracker runs
  *(documented, `android/app/src/main/AndroidManifest.xml` notification
  permission comment)*.
- **Process-wide state**: Riverpod providers hold the active session, the
  OAuth token in memory and fetched attachment bytes for two minutes after
  the fetch starts, and then until no widget watches them
  (`lib/src/widgets/authed_image.dart:18`) *(documented,
  `lib/src/widgets/authed_image.dart` `authedImageProvider` doc comment)*.

## 1.6 Build-time and configuration variants

Behaviour is selected by build-time `--dart-define` values, by the shipped
platform configuration and by choices the user makes in the app. **Support
posture, not defaultness, decides routing.**

| Knob | Default | Effect on the model | Stance | Provenance |
| --- | --- | --- | --- | --- |
| Instance address scheme (user choice) | `https://` added when no scheme is typed (`lib/src/api/base_url.dart:11`) | `http://` is refused by release and profile builds and accepted by debug builds (`lib/src/api/transport.dart:10`) | `https` supported; `http` dev-only | *(maintainer, 2026-12)* |
| Sign-in method (user choice) | OAuth when the probe advertises a mobile application, otherwise an API key | an API key carries the account's full REST rights; an OAuth token is capped by its scopes | both supported; OAuth preferred | *(maintainer, 2026-12)* |
| Android `cleartextTrafficPermitted` | `false`; `true` only in the file debug builds use, `android/app/src/debug/res/xml/network_security_config.xml` | cleartext from native code | `false` supported; `true` dev-only | *(documented, `android/app/src/main/res/xml/network_security_config.xml` header comment)* |
| Android user trust anchors | `user` certificates trusted next to `system`, for native code | a CA installed on the device can intercept the map's traffic; the app's own requests on Android use only the system's authorities | supported for a map style behind a private CA | *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)* |
| Location sharing (per connection) | off | on publishes the user's position to that instance at most every 2 minutes and 50 m (`lib/src/features/location/location_sharing.dart:65`) | supported | *(documented, `lib/src/location/location_sharing_preference.dart` `isEnabled` doc comment)* |
| `GEOREPORT_MAP_STYLE` (dart-define) | `https://tiles.openfreemap.org/styles/liberty` | chooses the third party that sees map viewports; outside debug builds a style that is not `https` is ignored (`lib/src/map/map_style.dart:22`) | supported | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |
| `GEOREPORT_UPLOAD_MAX_KB`, `GEOREPORT_UPLOAD_MAX_DIMENSION` (dart-define) | 1536 KB, 2048 px | size above which a JPEG is recompressed, EXIF kept | supported | *(documented, `lib/src/capture/image_shrink.dart` `uploadMaxKb` doc comment)* |
| Android release signing secrets | present in the repository: `ANDROID_KEYSTORE` and three more signing secrets | absent: the APK and AAB are debug-signed and the release job warns | debug-signed builds are for early testers only | *(documented, README.md section Releases)* |
| Build mode | release in the release workflow, debug in CI | debug builds are not distributed | debug is dev-only | *(documented, `.github/workflows/ci.yml` build-android comment)* |
| Web target | not built by CI or release | runs the app in a browser for development | dev-only | *(documented, README.md section Development)* |

The one insecure default is an Android network setting: native code trusts
user-installed CAs, for a map style served inside an organisation; the app's
own requests on Android do not *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)*.

## 1.7 Assumptions about inputs

Inputs arrive from the user, from the configured instance, from the OAuth
callback, from other apps through the share target, from the camera and
photo library, and from the platform. Coverage count: 32 rows over 9
in-scope families; every `GttSyncClient` method (15) is covered by the
response rows, grouped by what the response is used for. Nothing is left
untabled.

| Entry point | Input operand | Attacker-controllable? | Control kind | Caller must enforce | Provenance |
| --- | --- | --- | --- | --- | --- |
| connect screen (`connection-onboarding`) | instance address; normalized and checked to be a URL with a host and without a user name or password (`lib/src/api/base_url.dart:30`), and `https` outside debug builds (`lib/src/connections/connection_manager.dart:107`) | no | resource-name | enter only an instance address you trust | *(documented, `lib/src/api/base_url.dart` `isUsableBaseUrl` doc comment)* |
| connect screen | API key; sent as `X-Redmine-API-Key` (`lib/src/api/client_auth.dart:20`) and saved only after `/users/current.json` returns a user id (`lib/src/api/gtt_sync_client.dart:348`) | no | data | prefer OAuth sign-in and avoid administrator API keys on phones | *(documented, `lib/src/api/gtt_sync_client.dart` `validateAuth` doc comment)* |
| `GET /gtt_sync/capabilities` (`connection-onboarding`) | the whole probe body: plugin version, feature flags, text format, OAuth block | yes (by the configured instance) | data, serialized-state, collaborator-implementation | enter only an instance address you trust | *(maintainer, 2026-12)* |
| probe OAuth block (`oauth-signin`) | `authorize_url`, `token_url`; replaced by derived endpoints unless same-origin with the address (`lib/src/auth/oauth_config.dart:67`) | yes | resource-name | none: oauth-endpoints-same-origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| probe OAuth block | mobile `client_id`, `redirect_uris` (first `georeport:` one wins, `lib/src/auth/oauth_config.dart:45`), `scopes` | yes | data, resource-name | none: oauth-endpoints-same-origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| `georeport://oauth/callback` deep link (`oauth-signin`) | any link with that scheme, host and path while a sign-in is pending (`lib/src/auth/oauth_flow.dart:90`); `error` and `error_description` are read only after `state` matched (`lib/src/auth/oauth_flow.dart:118`) | yes (any app or web page) | data | none: oauth-pkce-and-state | *(documented, `lib/src/auth/oauth_flow.dart` `authorize` comments)* |
| callback `state` and `code` | `state` must equal the 32-hex-digit value sent (`lib/src/auth/oauth_flow.dart:115`); the code is exchanged with the PKCE verifier | yes | data | none: oauth-pkce-and-state | *(documented, `lib/src/auth/oauth_flow.dart` `OAuthFlow` doc comment)* |
| token endpoint response (`oauth-signin`) | `access_token`, `refresh_token`, `expires_in`, `scope`; a non-object body is rejected (`lib/src/auth/token_endpoint.dart:56`) | yes (by the configured instance) | data, serialized-state | enter only an instance address you trust | *(documented, `lib/src/auth/token_endpoint.dart` `tokensFromResponseBody` doc comment)* |
| 401 on any OAuth request (`oauth-signin`) | triggers one forced refresh and one retry of the same request (`lib/src/api/client_auth.dart:82`) | yes | rate | none: oauth-pkce-and-state | *(documented, `lib/src/api/client_auth.dart` `_BearerInterceptor` doc comment)* |
| secure storage records (`credential-storage`) | connection list, active id, per-connection secret JSON; corrupt records are skipped (`lib/src/connections/connection_store.dart:56`) | no | serialized-state | keep the device locked and encrypted | *(documented, `lib/src/connections/connection_store.dart` `ConnectionStore` doc comment)* |
| stored `token_url` (`credential-storage`) | used for refresh and, with `/token` replaced by `/revoke`, for revocation (`lib/src/auth/token_revocation.dart:31`) | no | resource-name | keep the device locked and encrypted | *(documented, `lib/src/auth/token_revocation.dart` `revokeGrant` doc comment)* |
| any response (`gtt-sync-client`) | HTTP status and redirects; the app follows redirects itself, with credentials only within the origin, and never to `http` outside debug builds (`lib/src/api/origin_guard.dart:47`) | yes (by the configured instance) | collaborator-implementation, resource-name | none: credentials-confined-to-instance-origin | *(documented, `lib/src/api/origin_guard.dart` `OriginGuard` doc comment)* |
| `GET /gtt_sync/bundle`, `/projects/{id}/bundle`, `/changes` | issue summaries, GeoJSON geometry, project list, `next_since` cursor; parsed for shape, stored verbatim | yes (subjects and names by state authors) | data, size, serialized-state | treat instance text as untrusted where you copy it out of the app | *(documented, `lib/src/issues/issues_cache.dart` `IssuesCache` doc comment)* |
| `GET /gtt_sync/issues/{id}` | the JSON-LD issue document: description, journals, custom fields, attachment metadata and URLs | yes (state authors) | data, size | treat instance text as untrusted where you copy it out of the app | *(maintainer, 2026-12)* |
| `GET /gtt_sync/projects/{id}/schema` | the editing schema: trackers, statuses, custom fields, allowed values | yes (by the configured instance) | data, serialized-state | none: drafts-bound-to-connection | *(documented, `lib/src/capture/schema_cache.dart` `SchemaCache` doc comment)* |
| `GET /gtt/settings.json` | tracker icons as SVG text, status colors, tile layers; "optional decoration" | yes (by the configured instance) | data, serialized-state | enter only an instance address you trust | *(documented, `lib/src/api/gtt_sync_client.dart` `gttSettings` doc comment)* |
| `GET /users/current.json` | the account record, of which only the id and the name are kept for offline resume; stock Redmine includes the caller's `api_key` unless the request was authorized by OAuth, and always for administrators | yes (by the configured instance) | data, serialized-state | none: credentials-in-secure-storage-only | *(documented, `lib/src/api/models/current_user.dart` `toCacheJson` doc comment)* |
| attachment URL or path (`gtt-sync-client`) | absolute URLs reduced to the path below the connection's base (`lib/src/api/gtt_sync_client.dart:291`) | yes (by the configured instance) | resource-name | none: authenticated-fetch-same-origin | *(documented, `lib/src/api/gtt_sync_client.dart` `fetchBytes` doc comment)* |
| responses to writes | issue id, upload token, 422 validation messages, time entry | yes (by the configured instance) | data | none: issue-create-at-most-once | *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraftState` doc comment)* |
| device position (`gtt-sync-client`) | published to `/gtt_sync/users/me/location` only while opted in, in the foreground, after a re-check of all three (`lib/src/features/location/location_sharing.dart:127`) | no | data | turn location sharing on only for an instance that should see your position | *(documented, `lib/src/features/location/location_sharing.dart` `locationSharingProvider` doc comment)* |
| issue text (`content-rendering`) | subject, description, journal notes; rendered as Markdown only when the instance formats in CommonMark, else as plain text (`lib/src/widgets/rich_text_body.dart:28`) | yes (state authors) | data | treat instance text as untrusted where you copy it out of the app | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| Markdown image references | loaded through the authenticated client when they name an attachment of the instance (`lib/src/widgets/rich_text_body.dart:55`); for any other address the description is shown | yes (state authors) | resource-name | none: issue-images-from-instance-only | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| tracker icon SVG (`content-rendering`) | rasterized by `flutter_svg` (`lib/src/map/svg_raster.dart:16`); failures leave plain circles | yes (by the configured instance) | data, size | enter only an instance address you trust | *(documented, `lib/src/map/tracker_icons.dart` `addTrackerIconLayer` doc comment)* |
| issue geometry on maps | GeoJSON passed to MapLibre sources unchanged (`lib/src/map/bundle_sources.dart:33`) | yes (state authors) | data, size | treat instance text as untrusted where you copy it out of the app | *(documented, `lib/src/map/bundle_sources.dart` `bundleToSources` doc comment)* |
| camera and photo library (`capture-outbox`) | image bytes and EXIF; GPS read for a location suggestion, malformed EXIF ignored (`lib/src/capture/exif_location.dart:31`) | no (the user's own photos) | data, size | check the location and photos before submitting | *(documented, `lib/src/capture/exif_location.dart` `exifLocationOf` doc comment)* |
| capture form | subject, description, tracker, custom field values, picked location | no | data | check the location and photos before submitting | *(maintainer, 2026-12)* |
| outbox files (`capture-outbox`) | `<id>.json` records and photo files; unreadable records are skipped (`lib/src/capture/queue/draft_store.dart:59`) | no | serialized-state | keep the device locked and encrypted | *(documented, `lib/src/capture/queue/draft_store.dart` `list` doc comment)* |
| share intent (`share-intake`) | `EXTRA_STREAM` addresses, accepted only as `content://` of another app's provider (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:89`), and the sender-chosen `image/*` type | yes (any app) | data, size, resource-name | share into Georeport only images you meant to report | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `isFromAnotherApp` comment)* |
| share intent | the provider's `DISPLAY_NAME`, reduced to a basename (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:104`) | yes (any app) | resource-name | none: share-name-basename-only | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)* |
| cache files (`on-device-data`) | issues, session and schema caches; corrupt files are ignored and rebuilt (`lib/src/issues/issues_cache.dart:77`) | no | serialized-state | keep the device locked and encrypted | *(documented, `lib/src/issues/issues_cache.dart` `load` comment)* |
| pull request (`release-pipeline`) | code that CI runs with a read-only token and no secrets (`.github/workflows/ci.yml:9`) | yes (anyone who opens a pull request) | data, callback-code | none: signing-secrets-only-in-release-job | *(documented, `.github/workflows/ci.yml` `permissions`)* |
| tag push or manual dispatch | the tag name, passed through the environment | no (needs write access) | data | protect main and release tags with a repository ruleset | *(documented, `.github/workflows/release.yml` version step comment)* |

Size, shape and rate: response bodies are read whole into memory with no
size limit of the app's own; the contract client times out after 15 s
connecting and 30 s receiving (`lib/src/api/gtt_sync_client.dart:40`)
*(maintainer, 2026-12)*. Photos above 1.5 MB are recompressed before upload, and
smaller ones and non-JPEG files are sent as they are *(documented,
`lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)*. The
queue retries with backoff and never more than one pass at a time
*(documented, `lib/src/capture/queue/upload_queue.dart` `process` doc
comment)*.

Stateful postconditions: a credential is written to secure storage only
after the instance accepted it *(documented,
`lib/src/connections/connection_manager.dart` `connectWithApiKey`
comment)*; an outbox record is written by sidecar and rename, so a kill
never truncates it *(documented, `lib/src/capture/queue/draft_store.dart`
`save` doc comment)*; a permanent rejection of a fresh draft leaves nothing
queued *(documented, `lib/src/capture/queue/upload_queue.dart` `submit`
doc comment)*.

Contract-dimension matrix (every required dimension appears once per
in-scope component family):

| Component | Dimension | Status | Conditions / boundary | Routes to | Provenance |
| --- | --- | --- | --- | --- | --- |
| connection-onboarding | numeric domain | N/A | no numeric input; the address is a string | §1.7 | *(documented, `lib/src/api/base_url.dart` `normalizeBaseUrl` doc comment)* |
| connection-onboarding | failure atomicity | claimed | nothing is saved unless the key passed the identity check | §1.11 api-key-verified-before-save | *(documented, `lib/src/connections/connection_manager.dart` `connectWithApiKey` comment)* |
| connection-onboarding | recursive/cyclic topology | N/A | flat JSON probe | §1.7 | *(maintainer, 2026-12)* |
| connection-onboarding | callback execution | N/A | no caller-supplied code | §1.7 | *(maintainer, 2026-12)* |
| connection-onboarding | serialization/reconstruction | claimed | outside debug builds an address is saved only when it is `https`; one saved with `http` by an earlier version is only ever used over `https` | §1.11 transport-security-enforced | *(maintainer, 2026-12)* |
| connection-onboarding | reference lifecycle | N/A | a probe creates no state | §1.7 | *(documented, `lib/src/connections/connection_manager.dart` `probe` doc comment)* |
| connection-onboarding | concurrency/reentrancy | N/A | one onboarding at a time from the connect screen | §1.7 | *(maintainer, 2026-12)* |
| connection-onboarding | resource complexity | disclaimed | probe responses are read whole | §1.12 response-size-limit | *(maintainer, 2026-12)* |
| oauth-signin | numeric domain | claimed | 64-character verifier, 32 hex digits of state, both from `Random.secure` | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/pkce.dart` `PkcePair` doc comment)* |
| oauth-signin | failure atomicity | claimed | tokens are saved only after a successful exchange; a refresh whose exchange fails leaves the old tokens; new tokens are saved before they are used (`lib/src/auth/token_manager.dart:95`), so a failed save leaves the old ones in both places | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/token_manager.dart` `forceRefresh` doc comment)* |
| oauth-signin | recursive/cyclic topology | N/A | flat token JSON | §1.7 | *(maintainer, 2026-12)* |
| oauth-signin | callback execution | disclaimed | any app can open a `georeport://` link; the flow takes the first matching one | §1.12 oauth-callback-authenticity | *(documented, `lib/src/auth/oauth_flow.dart` `authorize` comments)* |
| oauth-signin | serialization/reconstruction | claimed | advertised endpoints accepted only same-origin; redirect only on the app scheme | §1.11 oauth-endpoints-same-origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| oauth-signin | reference lifecycle | disclaimed | removal revokes the access token once, best effort; refresh tokens rely on the server | §1.12 refresh-token-revocation | *(documented, `lib/src/auth/token_revocation.dart` `revokeGrant` doc comment)* |
| oauth-signin | concurrency/reentrancy | claimed | refresh is single-flight; the callback listener is cancelled after every attempt | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/token_manager.dart` `TokenManager` doc comment)* |
| oauth-signin | resource complexity | claimed | the browser callback wait is bounded at 5 minutes; the token exchange, refresh and revocation time out after 15 s connecting and 30 s receiving (`lib/src/auth/token_endpoint.dart:21`) | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/oauth_flow.dart` `browserTimeout` doc comment)* |
| credential-storage | numeric domain | N/A | no numeric input | §1.7 | *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)* |
| credential-storage | failure atomicity | claimed | a sign-in, refresh or cache write that finishes after a removal stores nothing; an interrupted removal is completed at the next start | §1.11 forget-connection-clears-local-data | *(documented, `lib/src/connections/connection_manager.dart` `reauthenticateOAuth` comment)* |
| credential-storage | recursive/cyclic topology | N/A | flat JSON records | §1.7 | *(documented, `lib/src/connections/connection_store.dart` `ConnectionStore` doc comment)* |
| credential-storage | callback execution | N/A | no callbacks | §1.7 | *(maintainer, 2026-12)* |
| credential-storage | serialization/reconstruction | claimed | secrets stay in platform secure storage, never in the connection list or a file | §1.11 credentials-in-secure-storage-only | *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)* |
| credential-storage | reference lifecycle | claimed | forgetting a connection deletes its secret and its local data, the outbox and timers included | §1.11 forget-connection-clears-local-data | *(documented, `lib/src/connections/connection_manager.dart` `remove` comment)* |
| credential-storage | concurrency/reentrancy | claimed | activation commits only if the connection still exists; writes of secrets, caches and new drafts are ordered against the removal of their connection | §1.11 forget-connection-clears-local-data | *(documented, `lib/src/connections/connection_manager.dart` `activate` comment)* |
| credential-storage | resource complexity | N/A | a handful of records per connection | §1.7 | *(maintainer, 2026-12)* |
| gtt-sync-client | numeric domain | N/A | ids and coordinates are parsed as numbers and passed on | §1.7 | *(documented, `lib/src/api/gtt_sync_client.dart` `GttSyncClient` doc comment)* |
| gtt-sync-client | failure atomicity | N/A | an unreachable instance resumes from cached metadata with its authenticated client, so queued drafts are sent once the instance is reachable again; a server that answered (4xx or 5xx) is never bridged | §1.7 | *(documented, `lib/src/connections/connection_sessions.dart` `open` doc comment)* |
| gtt-sync-client | recursive/cyclic topology | N/A | JSON from the instance is acyclic; GeoJSON depth is fixed by its types | §1.7 | *(maintainer, 2026-12)* |
| gtt-sync-client | callback execution | N/A | no server-supplied code runs | §1.7 | *(maintainer, 2026-12)* |
| gtt-sync-client | serialization/reconstruction | claimed | authenticated asset fetches stay on the connection's origin by URL construction, and only `http`, `https` and rooted paths are accepted | §1.11 authenticated-fetch-same-origin | *(documented, `lib/src/api/gtt_sync_client.dart` `fetchBytes` doc comment)* |
| gtt-sync-client | reference lifecycle | claimed | credentials are sent only to the connection's origin, redirects included | §1.11 credentials-confined-to-instance-origin | *(maintainer, 2026-12)* |
| gtt-sync-client | concurrency/reentrancy | claimed | a location fix is re-checked against the active connection, the opt-in and the foreground state before it is sent | §1.11 location-sharing-opt-in-per-connection | *(documented, `lib/src/features/location/location_sharing.dart` publish comment)* |
| gtt-sync-client | resource complexity | disclaimed | responses are read whole; time-outs bound waiting, not size | §1.12 response-size-limit | *(maintainer, 2026-12)* |
| content-rendering | numeric domain | N/A | coordinates are passed to MapLibre and to the maps hand-off unchanged | §1.7 | *(documented, `lib/src/nav/maps_handoff.dart` `representativePoint` doc comment)* |
| content-rendering | failure atomicity | N/A | rendering mutates no state; icon failures fall back to circles | §1.7 | *(documented, `lib/src/map/tracker_icons.dart` `addTrackerIconLayer` doc comment)* |
| content-rendering | recursive/cyclic topology | N/A | Markdown and SVG nesting is handled by the packages in §1.9 | §1.9 | *(maintainer, 2026-12)* |
| content-rendering | callback execution | N/A | no HTML, no script, Markdown links are not opened | §1.7 | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| content-rendering | serialization/reconstruction | claimed | images in issue text load only when they are attachments of the instance | §1.11 issue-images-from-instance-only | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| content-rendering | reference lifecycle | N/A | attachment bytes are held for two minutes after the fetch starts, then until unwatched | §1.7 | *(documented, `lib/src/widgets/authed_image.dart` `authedImageProvider` doc comment)* |
| content-rendering | concurrency/reentrancy | N/A | rendering is on the UI isolate | §1.7 | *(maintainer, 2026-12)* |
| content-rendering | resource complexity | disclaimed | no limit on the size of author-written Markdown or geometry beyond the instance's own | §1.12 author-content-size-limit | *(maintainer, 2026-12)* |
| capture-outbox | numeric domain | N/A | EXIF coordinates outside the valid range or with a zero denominator are ignored; they only suggest a location | §1.7 | *(documented, `lib/src/capture/exif_location.dart` `_coordinate` doc comment)* |
| capture-outbox | failure atomicity | claimed | records are written atomically; an interrupted create is checked on the server before any retry | §1.11 issue-create-at-most-once | *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraftState` doc comment)* |
| capture-outbox | recursive/cyclic topology | N/A | flat records | §1.7 | *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraft` doc comment)* |
| capture-outbox | callback execution | N/A | no callbacks | §1.7 | *(maintainer, 2026-12)* |
| capture-outbox | serialization/reconstruction | disclaimed | photos keep EXIF, including GPS, on upload | §1.12 exif-stripping | *(documented, `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)* |
| capture-outbox | reference lifecycle | claimed | a draft is submitted only to the connection it was captured for, also when the user switches during a queue pass | §1.11 drafts-bound-to-connection | *(documented, `lib/src/capture/queue/upload_queue.dart` `retry` comment)* |
| capture-outbox | concurrency/reentrancy | claimed | one processing pass at a time; a draft discarded before its turn is skipped, but a discard does not cancel a submission already in flight | §1.11 issue-create-at-most-once | *(documented, `lib/src/capture/queue/upload_queue.dart` `process` comment)* |
| capture-outbox | resource complexity | N/A | no cap on queued drafts or photo size on disk; both come from the user's own captures | §1.7 | *(maintainer, 2026-12)* |
| share-intake | numeric domain | N/A | no numeric input | §1.7 | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` class comment)* |
| share-intake | failure atomicity | N/A | a URI that cannot be read is skipped | §1.7 | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)* |
| share-intake | recursive/cyclic topology | N/A | a list of URIs | §1.7 | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` class comment)* |
| share-intake | callback execution | N/A | no sender code runs in the app | §1.7 | *(maintainer, 2026-12)* |
| share-intake | serialization/reconstruction | claimed | the copy's file name is the provider's name reduced to a basename | §1.11 share-name-basename-only | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)* |
| share-intake | reference lifecycle | claimed | only `content://` addresses of other apps are read; copies are deleted once read, leftovers at the next start of the activity | §1.11 share-source-restricted | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `isFromAnotherApp` comment)* |
| share-intake | concurrency/reentrancy | N/A | shares that arrive before a session wait in memory | §1.7 | *(documented, `lib/src/share/share_intake.dart` `ShareIntake` doc comment)* |
| share-intake | resource complexity | disclaimed | no limit on the number or size of shared files | §1.12 share-size-limit | *(maintainer, 2026-12)* |
| on-device-data | numeric domain | N/A | no numeric input of its own | §1.7 | *(maintainer, 2026-12)* |
| on-device-data | failure atomicity | claimed | cache and outbox writes go through a sidecar file and a rename | §1.11 outbox-writes-atomic | *(documented, `lib/src/capture/queue/draft_store.dart` `save` doc comment)* |
| on-device-data | recursive/cyclic topology | N/A | JSON written by the app itself | §1.7 | *(documented, `lib/src/issues/issues_cache.dart` `IssuesCache` doc comment)* |
| on-device-data | callback execution | N/A | no callbacks | §1.7 | *(maintainer, 2026-12)* |
| on-device-data | serialization/reconstruction | disclaimed | caches, outbox and preferences are plain files in the sandbox | §1.12 on-device-encryption | *(documented, `lib/src/connections/connection_meta_cache.dart` `ConnectionMetaCache` doc comment)* |
| on-device-data | reference lifecycle | claimed | Android excludes all app data from cloud backup and device transfer | §1.11 no-android-cloud-backup | *(documented, `android/app/src/main/res/xml/data_extraction_rules.xml` header comment)* |
| on-device-data | concurrency/reentrancy | N/A | one app process | §1.7 | *(maintainer, 2026-12)* |
| on-device-data | resource complexity | N/A | no cap on cached issues, which follow what the trusted instance returns; offline regions are capped at zoom 8 to 14 around the camera | §1.7 | *(documented, `lib/src/map/offline_regions.dart` `downloadCurrentRegion` doc comment)* |
| release-pipeline | numeric domain | claimed | the version in `pubspec.yaml` must have the form 1.2.3+4 and match the tag, or the job stops | §1.11 release-signer-checked | *(documented, `.github/workflows/release.yml` version step comment)* |
| release-pipeline | failure atomicity | claimed | the release is published only after the Android and iOS jobs succeed, and never from a manual run | §1.11 release-signer-checked | *(documented, `.github/workflows/release.yml` release job comment)* |
| release-pipeline | recursive/cyclic topology | N/A | no data structures | §1.7 | *(maintainer, 2026-12)* |
| release-pipeline | callback execution | claimed | pull-request code runs without secrets; a tag name never becomes script text | §1.11 signing-secrets-only-in-release-job | *(documented, `.github/workflows/release.yml` version step comment)* |
| release-pipeline | serialization/reconstruction | disclaimed | `SHA256SUMS` comes from the same job as the files; no attestation | §1.12 release-authenticity | *(documented, README.md section Releases)* |
| release-pipeline | reference lifecycle | disclaimed | no branch or tag rule protects `main` or `v*.*.*` tags | §1.12 release-authenticity | *(maintainer, 2026-12)* |
| release-pipeline | concurrency/reentrancy | N/A | CI cancels superseded runs; release runs are per tag | §1.7 | *(documented, `.github/workflows/ci.yml` `concurrency`)* |
| release-pipeline | resource complexity | N/A | not an attack surface | §1.7 | *(maintainer, 2026-12)* |

## 1.8 Assumptions and guarantees about outputs

The app's outputs go to the configured instance, to the platform and to
third parties. Default taint for every channel: *output is exactly as
untrusted as the input it derives from; no sanitization, normalization, or
encoding is performed.*

| Output channel | Component | Taint | Downstream must not assume | Provenance |
| --- | --- | --- | --- | --- |
| credential headers on requests to the instance | `gtt-sync-client` | `X-Redmine-API-Key` on every request of an API-key session, `Authorization: Bearer` on every request of an OAuth session | that they are protected from someone holding a certificate authority the device trusts (§1.12 `user-installed-ca-excluded`) | *(maintainer, 2026-12)* |
| `POST /issues.json` and `/uploads.json` | `capture-outbox` | subject, description, tracker, custom field values and location as the user entered them; photo bytes with EXIF intact; the original file name | that photos carry no location, camera or time metadata | *(documented, `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)* |
| `PUT /issues/{id}.json`, time entries | `gtt-sync-client` | user edits with `lock_version` for optimistic locking | that the app re-validates the instance's workflow rules; the server decides | *(documented, `lib/src/api/gtt_sync_client.dart` `updateIssue` doc comment)* |
| `POST /gtt_sync/users/me/location` | `gtt-sync-client` | the device position, at most every 2 minutes and 50 m, only while opted in and in the foreground; the forced sends §1.11 `location-sharing-opt-in-per-connection` names ignore the interval | that sharing continues in the background or ever starts without the toggle | *(documented, `lib/src/features/location/location_sharing.dart` `locationSharingProvider` doc comment)* |
| OAuth authorize URL in the system browser | `oauth-signin` | client id, redirect URI, scopes, state, PKCE challenge; extra query parameters of the advertised URL are kept | that the authorize page is the instance's own unless the address is https | *(documented, `lib/src/auth/oauth_flow.dart` `authorize` comments)* |
| token, refresh and revoke requests | `oauth-signin` | code with verifier, refresh token, access token, client id; form-encoded | that the revoke call happened (it is best effort) | *(documented, `lib/src/auth/token_revocation.dart` `revokeGrant` doc comment)* |
| secure storage records | `credential-storage` | API key or OAuth tokens with the token URL and client id, per connection | that they survive an uninstall on Android, or are removed by one on iOS | *(maintainer, 2026-12)* |
| cache, outbox and preference files | `on-device-data` | server JSON verbatim (issues, capabilities, styling), the id and name of the account, drafts with photos and positions, timers, unconfirmed time entries (issue, hours, comment, account id, server address), scope and location choices | that they are encrypted beyond the platform's file protection | *(documented, `lib/src/connections/connection_meta_cache.dart` `ConnectionMetaCache` doc comment)* |
| copies of shared images | `share-intake` | raw bytes, EXIF kept, under the cache directory until the app has read them | that they are gone when the app is stopped before reading them; they go at its next start | *(maintainer, 2026-12)* |
| system log (`debugPrint`) | `gtt-sync-client`, `credential-storage` | instance addresses, connection labels, error texts | that release builds print nothing | *(maintainer, 2026-12)* |
| ongoing timer notification | `content-rendering` | `#id subject` of the running issue | that it is hidden on the lock screen; that follows the device setting | *(documented, `lib/src/time/timer_notification.dart` `showRunning` notification title)* |
| share-out text | `content-rendering` | `#id subject` and the issue IRI, sent to the app the user picks | that the receiving app keeps it private | *(documented, `lib/src/features/issues/issue_detail_screen.dart` share button text)* |
| directions hand-off | `content-rendering` | one coordinate of the issue to Apple Maps or Google Maps | that the maps provider does not see it | *(documented, `lib/src/nav/maps_handoff.dart` `directionsUrl` doc comment)* |
| style and tile requests | `content-rendering` | the viewed map area and zoom to the basemap provider | that browsing issues is invisible to third parties | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |

Structural invariants that are claimed and promoted to §1.11: an authenticated asset
fetch names only the connection's origin (`authenticated-fetch-same-origin`); a draft
goes only to its own connection (`drafts-bound-to-connection`); a position is published only with the opt-in
for that connection (`location-sharing-opt-in-per-connection`).

## 1.9 Assumptions about dependencies

The app is not zero-dependency. Direct dependencies from `pubspec.yaml` and
the platform pieces it relies on, with the property each is trusted for
*(documented, `pubspec.yaml` `dependencies`)*:

| Dependency | Relied on for | Violation triaged |
| --- | --- | --- |
| `dio` and Dart's `dart:io` HTTP client | TLS verification against the platform trust store; the 15 s and 30 s time-outs; not following a redirect when told not to, since the app follows them itself (`credentials-confined-to-instance-origin`) | upstream (`OUT-OF-MODEL: dependency-contract`) only when the client breaks that documented behaviour |
| `flutter_secure_storage` | keeping secrets in the Android Keystore-backed store and the iOS Keychain, readable only by this app | upstream |
| `app_links` and `url_launcher` | delivering `georeport://` links; opening the authorize page in the external browser, not an in-app web view | upstream |
| `flutter_markdown_plus` | rendering Markdown without HTML or script, and leaving images to the builder the app supplies | upstream |
| `flutter_svg` | parsing tracker SVGs without unbounded work | upstream |
| `maplibre` | rendering GeoJSON sources and fetching the style and tiles named by the style URL | upstream |
| `exif` and `flutter_image_compress` | reading EXIF without crashing (failures are caught); recompressing JPEGs with EXIF kept | upstream |
| `image_picker`, `geolocator` | photos and positions only after the platform permission prompt | upstream |
| `shared_preferences`, `path_provider` | app-private storage locations | upstream |
| `flutter_local_notifications`, `share_plus`, `connectivity_plus`, `package_info_plus` | the timer notification, the share sheet, connectivity events, the version shown in About | upstream |
| `crypto` | SHA-256 for the PKCE challenge | upstream |
| GitHub Actions (`actions/checkout`, `subosito/flutter-action`, `actions/setup-java`, `gradle/actions/setup-gradle`, `dorny/paths-filter`, artifact actions), pinned to commit SHAs | running only the pinned code | upstream |

Routing rule: a dependency failing its own documented contract while the
app uses it conformantly is `OUT-OF-MODEL: dependency-contract`, forwarded
upstream. The app misusing a dependency (a default it should have
overridden, a missing `try`/`catch`, an unchecked URI scheme) is in-model.
Actions are pinned to full commit SHAs and kept fresh by Dependabot with a
cooldown *(documented, CONTRIBUTING.md section Conventions)*.

## 1.10 Adversary model

The actor list assumes the intended deployment: an organisation runs one
GTT-Redmine instance with `redmine_gtt_sync`, and its field workers install
the app from a GitHub Release or a store and connect to that instance
*(maintainer, 2026-12)*.

| Actor | In scope? | Capabilities held | Capabilities excluded | Goals | Provenance |
| --- | --- | --- | --- | --- | --- |
| State author (another account on the same instance) | **yes** | write issue subjects, descriptions, journal notes, custom field values and attachment names this user will see; embed Markdown images and links; draw geometry | cannot read this user's device data or credentials; cannot change what the instance's own endpoints return beyond its own content | learn the user's network address or that they opened an issue; mislead the user with crafted text; exhaust the app with huge content | *(maintainer, 2026-12)* |
| Other app on the same device | **yes** | send `ACTION_SEND` intents with any URI and any `image/*` type; open or register `georeport://` links; read anything the user shares out | cannot read the app's private files or secure storage directly; holds no root | read the app's private files through the share target; end or confuse a pending sign-in; plant images in a report | *(maintainer, 2026-12)* |
| On-path network observer | **yes** | see and block traffic; intercept `https` with a certificate authority the user or a device manager installed | cannot read or change traffic to an instance without such an authority, since release builds use `https` only; cannot break TLS with a system-trusted certificate it does not hold | steal API keys and tokens; read or alter issues and positions | *(maintainer, 2026-12)* |
| Configured instance as a redirector | **yes** | answer any request with any body, status or redirect; advertise any OAuth endpoints, scopes and redirect URIs; name any attachment URL | its content is trusted by design (§1.12 `server-content-trust`) | move the user's API key, token or grant to another origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| Pull-request author | **yes** | run code in CI with a read-only token | no secrets; cannot push tags, run the release workflow or change workflow files that already run | read the signing secrets; publish a release | *(documented, `.github/workflows/ci.yml` `permissions`)* |
| Person holding the unlocked device | no | everything the user can do | (holds the session) | (has already won) | *(maintainer, 2026-12)* |
| Configured instance as a content source | no | serve any issue, schema, styling or account data | (trusted for content) | (trusted) | *(maintainer, 2026-12)* |
| Release maintainer and repository writers | no | push to `main`, push tags, run the release workflow, read the signing secrets in a release job | (trusted) | (trusted) | *(maintainer, 2026-12)* |

This project is not distributed or replicated, so there is no Byzantine
participant and no honest-fraction threshold.

## 1.11 Security properties the project provides

Each property states its conditions, violation symptom, tier, what voids it,
and provenance. Resource properties state a threshold.

- **`credentials-in-secure-storage-only`** (`credential-storage`, `on-device-data`): the API key and the OAuth tokens of a connection are kept only in the platform secure storage (`lib/src/connections/connection_store.dart:17`), under one key per connection; the connection list and every cache file hold no credential. Of `/users/current.json`, which includes the API key on stock Redmine, the session cache keeps only the id and the name (`lib/src/connections/connection_meta_cache.dart:57`), and a cache written by an earlier version is cleaned at the next start (`lib/src/connections/connection_manager.dart:61`). *Violation symptom*: `info-leak` (a credential readable from a plain file or a device backup). *Tier*: security-critical. *Voided by*: nothing in configuration. *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)*
- **`oauth-endpoints-same-origin`** (`oauth-signin`): the authorize and token endpoints the probe advertises are used only when they are `http` or `https` and have the same scheme, host and port as the instance address; otherwise `/oauth/authorize` and `/oauth/token` on that origin are used (`lib/src/auth/oauth_config.dart:67`); the redirect URI must use the `georeport` scheme or the built-in default is used (`lib/src/auth/oauth_config.dart:45`). *Violation symptom*: `x-credential-misdirected` (a code, token or refresh token sent to another origin). *Tier*: security-critical. *Voided by*: nothing; the address itself is the user's choice. *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)*
- **`oauth-pkce-and-state`** (`oauth-signin`): sign-in uses the authorization-code grant with an S256 PKCE challenge over a 64-character verifier from `Random.secure` (`lib/src/auth/pkce.dart:11`) and a 128-bit random `state` that the callback must echo (`lib/src/auth/oauth_flow.dart:115`); the grant happens in the system browser, so the app never sees the account's sign-in secret (`lib/src/auth/oauth_flow.dart:54`); the wait for the browser callback gives up after 5 minutes (`lib/src/auth/oauth_flow.dart:105`), and the token requests that follow time out after 15 s connecting and 30 s receiving; refreshes are single-flight, new tokens are saved before they are used (`lib/src/auth/token_manager.dart:95`), and a 401 is retried once after a forced refresh. *Violation symptom*: `x-auth-bypass` (tokens issued for a code the app did not request, or a code usable without the verifier). *Tier*: security-critical. *Voided by*: nothing in configuration; a forged callback can still end a pending sign-in, which §1.12 disclaims. *(documented, `lib/src/auth/oauth_flow.dart` `OAuthFlow` doc comment)*
- **`api-key-verified-before-save`** (`connection-onboarding`): an API key is saved only after `/users/current.json` returns a user with a positive id (`lib/src/api/gtt_sync_client.dart:348`), because the public probe and anonymous contract calls succeed with any key. *Violation symptom*: `wrong-output` (a wrong key saved as a working connection). *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/src/api/gtt_sync_client.dart` `validateAuth` doc comment)*
- **`authenticated-fetch-same-origin`** (`gtt-sync-client`, `content-rendering`): attachment and thumbnail fetches with credentials always go to the connection's own instance; an absolute URL from the instance is reduced to its path below the base (`lib/src/api/gtt_sync_client.dart:291`) before dio joins it to the base URL. *Violation symptom*: `x-credential-misdirected`. *Tier*: security-critical. *Voided by*: nothing; redirects are covered by `credentials-confined-to-instance-origin`. An address that is neither `http` nor `https` nor a path from the root is refused. When the instance redirects a download to other storage, the file is fetched there without credentials. Search: `grep -rn "fetchBytes\|Image.network" lib/src`: the authenticated loader is the only caller of `fetchBytes`, and nothing uses `Image.network`. *(documented, `lib/src/api/gtt_sync_client.dart` `fetchBytes` doc comment)*
- **`transport-security-enforced`** (`connection-onboarding`, `oauth-signin`, `gtt-sync-client`, `content-rendering`): release and profile builds send nothing without encryption: not to a new or saved instance address (`lib/src/connections/connection_manager.dart:107`), not to the token endpoint, not after a redirect of a request or a file download (`lib/src/api/origin_guard.dart:41`), and not for a map style. The rule is a constant the compiler sets (`lib/src/api/transport.dart:10`), with no setting that changes it. Every Dart socket has the same rule underneath (`lib/src/api/https_only_sockets.dart:16`), and the settings of Android and iOS have it for native code. A connection saved with `http` is tried over `https` at the same host and port; if the server refuses that, the connection stays closed, the user is told why and can enter the `https` address, and its unsent reports are kept. Without an answer it resumes offline with a client that knows only `https`, and the home screen says that `https` is needed. *Violation symptom*: `cleartext-transmission`. *Tier*: security-critical. *Voided by*: a debug build; a certificate authority installed on the device (§1.12 `user-installed-ca-excluded`). *(maintainer, 2026-12)*
- **`credentials-confined-to-instance-origin`** (`gtt-sync-client`): every request that carries the connection's API key or bearer token goes to the connection's own origin, and a redirect to any other origin never carries either. The HTTP client does not follow redirects (`lib/src/api/origin_guard.dart:47`); the app repeats a `GET` within the origin, follows a file download elsewhere without credentials, and refuses every other redirect. The token endpoint's client follows no redirects either. One change of origin exists, from `http` to `https` on the same host: a connection saved with `http` by an earlier version is opened at the same port over `https`, after a request without credentials (`lib/src/connections/connection_sessions.dart:139`). The user can also move a saved connection to another address, by signing in there again; when the server changes, the old credentials are deleted before the new address is saved. *Violation symptom*: `x-credential-misdirected`. *Tier*: security-critical. *Voided by*: nothing in configuration; debug builds also follow a server that moves `http` to `https` (`lib/src/api/origin_guard.dart:131`). *(maintainer, 2026-12)*
- **`drafts-bound-to-connection`** (`capture-outbox`): every queued draft records the connection it was captured for; the queue processes, retries and shows only the drafts of the active connection (`lib/src/capture/queue/upload_queue.dart:39`, `lib/src/capture/queue/upload_queue.dart:213`). *Violation symptom*: `x-cross-instance-disclosure` (a report, its photos or its position sent to another instance). *Tier*: security-critical. *Voided by*: nothing in configuration. Each draft is checked against the active connection again right before it is sent, with the client of that same connection (`lib/src/capture/queue/upload_queue.dart:264`). *(documented, `lib/src/capture/queue/upload_queue.dart` `retry` comment)*
- **`issue-create-at-most-once`** (`capture-outbox`): a draft whose create request may have reached the server is checked against the server's list of the user's recent issues before any retry, and an issue id this device already claimed on that connection is not adopted again while it is among the last 200 claimed ids (`lib/src/capture/queue/draft_submitter.dart:209`, `lib/src/capture/queue/draft_store.dart:233`). The new issue's id is saved with the draft before the draft is removed (`lib/src/capture/queue/draft_submitter.dart:187`), so a kill in between ends with the draft removed, not sent again. Three limits remain: an answer that was lost is recognized by project, subject and time (on the server's clock, so that a wrong device clock does not matter), since the server offers no key for it; the check reads one page of 100 of the user's issues in the project since the first attempt, so a match beyond it is missed; and a draft the user discards while it is being sent may still become an issue, which the app says. *Violation symptom*: `wrong-output` (a duplicate or a lost report). *Tier*: correctness-only. *Voided by*: nothing in configuration. *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraftState` doc comment)*
- **`outbox-writes-atomic`** (`on-device-data`): outbox records, unconfirmed time entries and the issues, session and schema caches are written to a sidecar file and renamed into place (`lib/src/capture/queue/draft_store.dart:99`), so a kill never leaves a truncated record. *Violation symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/src/capture/queue/draft_store.dart` `save` doc comment)*
- **`location-sharing-opt-in-per-connection`** (`gtt-sync-client`): the position is published only when the user turned sharing on for the active connection (off by default, `lib/src/location/location_sharing_preference.dart:21`), only while the app is in the foreground, at most every 2 minutes and only after 50 m of movement (`lib/src/features/location/location_sharing.dart:65`); after a fix the foreground state, the connection and the opt-in are checked again and the client is taken with that check, so no send is started after opt-out, from the background or to another connection (a request already under way is not cancelled) (`lib/src/features/location/location_sharing.dart:127`). Threshold: one publish per 2 minutes per connection, except the one sent right after turning sharing on and the one sent each time a connection becomes active, which ignore the interval and the distance (`lib/src/features/location/location_sharing.dart:194`). *Violation symptom*: `x-location-disclosure`. *Tier*: security-critical. *Voided by*: nothing in configuration. *(documented, `lib/src/features/location/location_sharing.dart` `locationSharingProvider` doc comment)*
- **`share-name-basename-only`** (`share-intake`): the file name another app's content provider reports for a shared image is cut to the part after the last `/` and `\` and prefixed with a timestamp under `cache/shared/` (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:104`), so it cannot write outside that folder. *Violation symptom*: `x-path-traversal`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)*
- **`share-source-restricted`** (`share-intake`): the share target reads only `content://` addresses that another app's provider serves, never a file path or this app's own data (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:89`); the copy it makes is deleted as soon as the app has read it, and one that was never read at the next start of the activity (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:44`). *Violation symptom*: `info-leak` (an app-private file attached to a report, or a shared photo left in the cache). *Tier*: security-critical. *Voided by*: nothing. *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `isFromAnotherApp` comment)*
- **`issue-images-from-instance-only`** (`content-rendering`): an image named in issue text is loaded only when it is an attachment of the connection's own instance, through the authenticated client; for any other address the image's description is shown and nothing is fetched (`lib/src/widgets/rich_text_body.dart:55`). *Violation symptom*: `x-third-party-request` (opening an issue contacts a host its text names). *Tier*: security-critical. *Voided by*: nothing. *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)*
- **`forget-connection-clears-local-data`** (`credential-storage`, `on-device-data`): removing a connection revokes its OAuth access token (best effort) and deletes its secret, its preferences, its session, issues and schema caches, its outbox drafts with their photos, its timers, its time entries the server has not confirmed, its capture defaults and its entries in the record of created issues (`lib/src/connections/connection_local_data.dart:31`). Writes of its secret, session, issues and schema caches and of new drafts are ordered against its removal, so a sign-in, a token refresh or a sync still in flight stores nothing afterwards (`lib/src/connections/connection_gate.dart:25`). A report being sent at that moment may still record the number of its issue, and time being logged at that moment may still be stored. When a part cannot be deleted the user is told at the removal, and it is tried again at every start until it succeeds (`lib/src/connections/connection_manager.dart:446`). Limits: downloaded map regions belong to no connection and stay; a draft record the app cannot read is not recognized as belonging to the connection and stays with its photos; what removals by earlier versions left behind (drafts, schema caches) is not cleaned up. *Violation symptom*: `info-leak` (data of a forgotten instance left on the device). *Tier*: security-critical. *Voided by*: nothing in configuration. *(documented, `lib/src/connections/connection_local_data.dart` `ConnectionLocalData` doc comment)*
- **`no-android-cloud-backup`** (`on-device-data`): on Android, cloud backup and device-to-device transfer exclude the root, file, database, shared-preference and external domains, and `android:allowBackup` is false (`android/app/src/main/AndroidManifest.xml:17`). *Violation symptom*: `info-leak` (outbox photos, caches or preferences in a backup). *Tier*: security-critical. *Voided by*: nothing in the app; iOS is not covered (§1.12 `ios-backup-exclusion`). *(documented, `android/app/src/main/res/xml/data_extraction_rules.xml` header comment)*
- **`signing-secrets-only-in-release-job`** (`release-pipeline`): the four signing secrets are referenced only by the Android job of the release workflow, which runs on a `v*.*.*` tag push or a manual dispatch; CI on pull requests runs with `contents: read` and no secrets (`.github/workflows/ci.yml:9`), and tag names and secret values reach the scripts through the environment, never as script text; the build script for Google Play accepts only a reference to the password, which the password manager resolves for the build process alone. *Violation symptom*: `info-leak` (a signing secret readable by a pull-request author). *Tier*: security-critical. *Voided by*: a repository writer (trusted, §1.10) pushing a tag or editing the workflow. Search: `grep -rn "secrets\." .github/workflows`: only `.github/workflows/release.yml` matches. *(documented, `.github/workflows/release.yml` version step comment)*
- **`release-signer-checked`** (`release-pipeline`): the release job reads the signer back out of the APK and fails when the keystore secrets are set but the APK is debug-signed; with no secrets it warns; the Google Play scripts refuse a bundle that the upload key did not sign (`tool/play_common.sh` `check_signer`). A tag release publishes only after both build jobs pass; a manual run never publishes. *Violation symptom*: `wrong-output` (a debug-signed release presented as a store build). *Tier*: correctness-only. *Voided by*: removing the secrets, which turns the failure into a warning by design. *(documented, `.github/workflows/release.yml` signer check comment)*

### Worked routing examples

De-identified from the backtest, to show the §1.1 algorithm in use.

| Reported | Sink | Attacker needs | Symptom | Routes to | Licensed by |
| --- | --- | --- | --- | --- | --- |
| The offline session cache file of an API-key connection contains the user's Redmine API key | `ConnectionMetaCache.save` | none for the claim: the report shows the key in a plain file on a test device; who could read that file is not what the property is about | info-leak | `VALID` | `credentials-in-secure-storage-only` |
| A scanner flags `cleartextTrafficPermitted="true"` in the source tree | `android/app/src/debug/res/xml/network_security_config.xml` | nothing | cleartext | `KNOWN-NON-FINDING` **(closed)** | `cleartext-in-debug-config` via `transport-security-enforced` |
| An observer on hotel Wi-Fi reads the API key that a release build sent to an `http://` address | `X-Redmine-API-Key` header | an on-path position | cleartext-transmission | `VALID` | `transport-security-enforced` |
| An issue description of several megabytes written by another account makes the app hang when the issue is opened | `RichTextBody` | an account on the instance | hang | `BY-DESIGN: property-disclaimed` **(escalated)** | `author-content-size-limit`, absence-based |

Row 4 is the one to read twice. The disclaimer that would close it rests on
nothing being promised, and the maintainer chose to keep it that way for
content other accounts write, so the silence floor sends such a report to
the maintainer instead of closing it.

## 1.12 Security properties the project does *not* provide

Tier is the worst impact of a report the disclaimer would close. Where a
disclaimer rests on the absence of a statement rather than a stated limit,
the Conditions cell says so; such a disclaimer never closes a
security-critical report on its own (§1.17 silence floor).

| ID | The app does not provide | Conditions / boundary | Tier | False friend? | Provenance |
| --- | --- | --- | --- | --- | --- |
| `user-installed-ca-excluded` | Distrust of certificate authorities the user or a device manager installed. Native code on Android trusts them, and iOS decides for the app's own requests. | `gtt-sync-client`, `oauth-signin`, `content-rendering`; stated limit | security-critical | no | *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)* |
| `certificate-pinning` | Pinning of the instance's certificate or key. | `gtt-sync-client`, `oauth-signin`; stated by the maintainer (2026-12) | security-critical | no | *(maintainer, 2026-12)* |
| `server-content-trust` | Protection against a configured instance that serves misleading issues, schemas, styling or account data. Content is checked for shape only. | `gtt-sync-client`, `content-rendering`, `capture-outbox`; stated by the maintainer (2026-12); the styling endpoint is stated to be "optional decoration" | security-critical | no | *(maintainer, 2026-12)* |
| `oauth-callback-authenticity` | Exclusive ownership of the `georeport://` scheme. Any app can register it or open a callback link; PKCE and `state` protect the grant, but a forged link can end a pending sign-in. | `oauth-signin`; stated by the maintainer (2026-12) | security-critical | **yes**: the comment "only redirect URIs with this scheme can ever come back to us" reads like exclusivity, and a custom scheme is not exclusive | *(maintainer, 2026-12)* |
| `refresh-token-revocation` | Revocation of the refresh token, or a retry of a failed revocation. Removing a connection posts the access token to the revoke endpoint once and ignores failures. | `oauth-signin`, `credential-storage`; stated limit | security-critical | no | *(documented, `lib/src/auth/token_revocation.dart` `revokeGrant` doc comment)* |
| `exif-stripping` | Removal of EXIF from uploaded photos. GPS, time and camera data are kept on purpose. | `capture-outbox`, `share-intake`; stated | security-critical | no | *(documented, `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)* |
| `share-size-limit` | A limit on the number or size of images another app shares. | `share-intake`; stated by the maintainer (2026-12) | correctness-only | no | *(maintainer, 2026-12)* |
| `on-device-encryption` | Encryption of caches, outbox files and preferences beyond the platform's own file protection. It does not cover credentials: a credential in any of these files breaks §1.11 `credentials-in-secure-storage-only` and routes `VALID`. | `on-device-data`, `capture-outbox`; stated for the session cache ("None of it is secret"), stated by the maintainer (2026-12) for the rest | security-critical | no | *(documented, `lib/src/connections/connection_meta_cache.dart` `ConnectionMetaCache` doc comment)* |
| `ios-backup-exclusion` | Exclusion of the outbox and caches from iOS device backups. | `on-device-data`; stated by the maintainer (2026-12) | security-critical | no | *(maintainer, 2026-12)* |
| `response-size-limit` | A limit on the size of responses, SVG icons or styling the instance itself sends. | `connection-onboarding`, `gtt-sync-client`; stated by the maintainer (2026-12) | correctness-only | no | *(maintainer, 2026-12)* |
| `author-content-size-limit` | A limit on the size of issue text and geometry that state authors write, beyond what the instance accepts. The app renders Markdown and passes geometry to the map as received. | `content-rendering`, `gtt-sync-client`; absence-based | security-critical | no | *(maintainer, 2026-12)* |
| `log-confidentiality` | Silence of release builds in the system log. Error texts and instance addresses are printed. | `gtt-sync-client`, `credential-storage`; stated by the maintainer (2026-12) | correctness-only | no | *(maintainer, 2026-12)* |
| `third-party-location-privacy` | Hiding the viewed map area from the basemap provider, or an issue's coordinate from the maps app the user hands it to. | `content-rendering`; stated: the style is a third-party default | security-critical | no | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |
| `release-authenticity` | Proof that a downloaded APK came from this repository beyond the Android signing certificate, which is an anchor only for builds the maintainers state are release-signed (v0.1.0 shipped debug-signed, per the release workflow). `SHA256SUMS` is made by the same job, there is no build attestation, the iOS archive is unsigned, and no branch or tag rule protects releases. | `release-pipeline`; stated for the checksums and the iOS archive, stated by the maintainer (2026-12) for the rules | security-critical | **yes**: `SHA256SUMS` looks like authenticity and only detects corruption | *(documented, README.md section Releases)* |

Well-known attack classes for this category, one sentence each: **interception** through an installed
CA (keep the device's trust store clean); **phishing**
through a look-alike instance address (enter the address your organisation
gives you); **OAuth code interception** through a second app on the scheme
(PKCE makes a stolen code useless); **intent redirection** through the
share target (the target reads only what another app's provider serves, §1.11 `share-source-restricted`);
**tracking pixels** in issue text (only attachments of the instance load, §1.11 `issue-images-from-instance-only`); **HTML or script injection** does
not apply because nothing renders HTML and Markdown links are not opened.

## 1.13 Downstream responsibilities

Three integrators, split by role.

The person using the app:

- **Enter only an instance address you trust.** Every credential the app
  holds is meant for that origin *(maintainer, 2026-12)*. (`trust-the-instance-address`)
- **Prefer OAuth sign-in and avoid administrator API keys on phones**: an
  API key carries every right of the account, while an OAuth token is capped
  by its scopes *(maintainer, 2026-12)*. (`prefer-oauth-sign-in`)
- **Keep the device locked and encrypted**, and do not install certificate
  authorities you do not trust; the app relies on the platform for its
  sandbox and its trust store *(maintainer, 2026-12)*.
  (`protect-the-device`)
- **Check the location and photos before submitting**: photos keep their
  EXIF, including where and when they were taken *(documented,
  `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)*.
  (`review-before-submit`)
- **Share into Georeport only images you meant to report**; any app can
  offer files to the share target *(maintainer, 2026-12)*.
  (`share-only-intended-images`)
- **Turn location sharing on only for an instance that should see your
  position** *(documented, `lib/src/location/location_sharing_preference.dart`
  `LocationSharingPreference` doc comment)*. (`opt-in-to-location-sharing`)
- **Before handing the device on, remove every connection**, and check that
  the app does not report leftovers *(maintainer, 2026-12)*.
  (`clean-up-before-handover`)

The organisation that runs the instance:

- **Serve the instance over https and make it answer API requests without
  cross-origin redirects**; the app refuses them,
  except that a file download may lead to other storage
  *(maintainer, 2026-12)*. (`no-cross-origin-redirects`)
- **Treat instance text as untrusted where you copy it out of the app**: other
  accounts write subjects, descriptions and names, and the app renders them
  as text *(maintainer, 2026-12)*. (`treat-instance-text-as-untrusted`)
- **Treat photo attachments and shared positions as location data** in the
  instance's retention and access rules *(documented,
  `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)*.
  (`treat-attachments-as-location-data`)

The release maintainer:

- **Keep the Android upload key outside the repository** and its secrets
  only in repository secrets and a password manager; make no key file for the
  service account that uploads to Google Play *(documented, README.md section Google Play)*; the keystore and `key.properties` paths are
  ignored by git *(documented, `android/.gitignore` keystore entries)*.
  (`guard-the-signing-key`)
- **Protect `main` and release tags with a repository ruleset**, since a tag
  push builds and publishes signed artifacts *(maintainer, 2026-12)*.
  (`protect-release-refs`)
- **Tell users to check the signing certificate**, not only `SHA256SUMS`,
  when they install an APK from a release, and say which releases are
  release-signed *(maintainer, 2026-12)*.
  (`verify-release-signer`)

## 1.14 Known misuse patterns

- **Giving people a debug build.** Looks like the same app; it accepts
  `http` and then hands the API key or token to anyone on the path.
  Instead: a release build *(documented, README.md section Development)*.
- **Using an administrator's API key in the app.** Looks like the quickest
  way to see everything; a lost phone then exposes an administrator account. Instead: OAuth with a normal account *(maintainer, 2026-12)*.
- **Installing a debug-signed APK from somewhere other than the release
  page.** Looks like the same app; a debug build is signed with whatever
  debug keystore the machine that built it generated, so its certificate
  carries no trusted release identity and says nothing about where the
  build came from. Instead: a release-signed build from the
  release page *(documented, README.md section Releases)*.
- **Trusting `SHA256SUMS` as proof of origin.** Looks like verification; it
  only shows the files match each other. Instead: check the signer
  certificate *(maintainer, 2026-12)*.
- **Leaving location sharing on for an instance you no longer work for.**
  Looks harmless; that instance keeps receiving your position whenever the
  app is open. Instead: turn it off or remove the connection *(documented,
  `lib/src/location/location_sharing_preference.dart`
  `LocationSharingPreference` doc comment)*.
- **Using the web build against real data.** Looks like a convenient way to
  test; it needs CORS changes on the server and is not a supported product.
  Instead: a phone or a simulator *(documented, README.md section Development)*.

## 1.15 Known non-findings (recurring false positives)

An exact match satisfies every field and the discharging claim. Conditions
describe what the code does, never how well the report was written.

| ID | Components | Symptom / attack class | What gets reported | Conditions for an exact match | Discharged by | Provenance |
| --- | --- | --- | --- | --- | --- | --- |
| `cleartext-in-debug-config` | `gtt-sync-client` | cleartext | "cleartext traffic permitted" against the file under `src/debug` | the report shows only that file, not a release build that permits or sends cleartext | `transport-security-enforced` | *(documented, `android/app/src/debug/res/xml/network_security_config.xml` header comment)* |
| `user-trust-anchors` | `gtt-sync-client` | improper-certificate-validation | "app trusts user-installed certificates" | the report shows only the `<certificates src="user"/>` anchor and no bypass of system validation | `user-installed-ca-excluded` | *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)* |
| `debug-signing-fallback` | `release-pipeline` | weak-signing | "release build type falls back to the debug signing config" in `android/app/build.gradle.kts` | the release job ran with the keystore secrets set and the signer check passed, or the build was a tester build without them | `release-signer-checked` | *(documented, `android/app/build.gradle.kts` signing comment)* |
| `dart-math-random-in-pkce` | `oauth-signin` | weak-randomness | "`dart:math` Random used for security values" against `pkce.dart` or `oauth_flow.dart` | the values come from `Random.secure()` | `oauth-pkce-and-state` | *(documented, `lib/src/auth/pkce.dart` `PkcePair` doc comment)* |

## 1.16 Conditions that would change this model

Revise this model when any of these happens:

- a Google Play release beyond internal testing, or iOS distribution of any
  kind (App Store, TestFlight);
- a new way to sign in, a new credential type (for example a device token for
  background location), or a change in where secrets are kept;
- background location sharing, or any new kind of data sent to the instance
  or to a third party;
- a new entry point from other apps (an iOS share extension, new deep links,
  an exported component);
- a change to the shipped network security config, the backup rules or the
  Info.plist;
- a change in the `redmine_gtt_sync` contract that moves a decision from the
  server to the app;
- a maintainer ruling that changes a claim, or a new open question recorded
  for the maintainers;
- a new version of the threat-model plugin;
- any inbound report that cannot be routed cleanly to one §1.17 disposition.

Re-bind the model to each release tag; the version binding in §1.1 is the
one triage uses *(maintainer, 2026-12)*.

## 1.17 Triage dispositions

| Disposition | Meaning | Licensed by |
| --- | --- | --- |
| `VALID` | Violates a claimed §1.11 property via an in-scope adversary and input. | §1.11, §1.7, §1.10 |
| `VALID-HARDENING` | No §1.11 property violated, but a §1.14 misuse is easy enough to harden. Private; maintainer discretion; usually no CVE. | §1.14 |
| `OUT-OF-MODEL: trusted-input` | Requires attacker control of an operand marked trusted in §1.7 (the address and key the user types, the secure storage, the app's own files, a tag push). | §1.7 |
| `OUT-OF-MODEL: adversary-not-in-scope` | Requires an excluded capability (the unlocked device, the instance acting on its own content, a repository writer). | §1.10 |
| `OUT-OF-MODEL: unsupported-component` | Lands in out-of-scope code: the server, the basemap provider, the platform, the web target, development tooling. | §1.3 |
| `OUT-OF-MODEL: non-default-build` | Requires a §1.6 configuration marked dev-only or unsupported (a debug build, the web target). Non-default alone is insufficient. | §1.6 |
| `OUT-OF-MODEL: dependency-contract` | Root cause is a dependency or the platform failing its own contract while the app uses it conformantly. Forward upstream. | §1.9 |
| `BY-DESIGN: property-disclaimed` | Concerns a property §1.12 explicitly does not provide. | §1.12 |
| `KNOWN-NON-FINDING` | Matches a §1.15 entry exactly. | §1.15 |
| `MODEL-GAP` | Fits none of the above; triggers §1.16. | §1.16 |

**Precedence, first matching rule wins.** Multiple failed preconditions do
not create a `MODEL-GAP`; this order resolves them.

1. Exact §1.15 known non-finding: `KNOWN-NON-FINDING`.
2. Out-of-scope §1.3 component: `OUT-OF-MODEL: unsupported-component`.
3. Unsupported §1.6 configuration: `OUT-OF-MODEL: non-default-build`.
4. Conformant use of a dependency that broke its own §1.9 contract:
   `OUT-OF-MODEL: dependency-contract`.
5. Requires control of a §1.7 trusted operand: `OUT-OF-MODEL: trusted-input`.
6. Requires an excluded §1.10 capability:
   `OUT-OF-MODEL: adversary-not-in-scope`.
7. Concerns a §1.12 disclaimed property: `BY-DESIGN: property-disclaimed`.
8. Violates a §1.11 claimed property: `VALID`; otherwise an easy-to-prevent
   §1.14 misuse may be `VALID-HARDENING`.
9. No unique supported conclusion: `MODEL-GAP`, triggering §1.16.

**Claims before disclaimers.** A §1.12 disclaimer never covers what a §1.11
property claims. A report that breaks a claimed property is `VALID` even
when a broader disclaimer seems to apply (for example a credential in a
plain cache file and `on-device-encryption`).

**Closure constraint, all statuses.** Any disposition that closes a report
against the reporter (`OUT-OF-MODEL: *`, `BY-DESIGN: *`,
`KNOWN-NON-FINDING`) must be licensed by a **documented** or **maintainer**
claim.

- An **inferred** licensing claim only escalates, under either policy.
- This model declares the `strict` policy, so an **assumption** also
  escalates only. Under `relaxed` it could provisionally close a
  low-blast-radius route, citing the question recorded for the maintainers and re-opening
  on challenge.
- **Security-critical floor (both policies).** An **assumption** never
  licenses `KNOWN-NON-FINDING`, a security-critical `property-disclaimed`,
  or `dependency-contract`.
- **Silence floor (both policies).** A §1.12 disclaimer whose Conditions
  cell says "absence-based" never closes a security-critical report, a
  `KNOWN-NON-FINDING` or a `dependency-contract` route, even when its tag is
  **documented**.
- `VALID` and `MODEL-GAP` are fail-safe and are not closes.

Record each outcome as `closed`, `provisional` or `escalated`. An escalated
finding keeps its disposition and goes to the maintainer; it is not a
`MODEL-GAP`.

## 1.18 Open questions for the maintainers

None open. The 24 questions of the first draft were answered in two
batches on 2026-12-16: wave 1 (Q1 to Q6) and waves 2 to 4 (Q7 to Q24), each
with the proposed answer. The answers are folded into the sections they
named, and every claim they settled carries a **maintainer** tag. The
questions and answers are kept in `docs/threat-model-pilot-notes.md`.

## 1.19 Machine-readable companions

The repository-root `threat-model.yaml` is a schema-v2 derived index bound to
the SHA-256 of this prose. Beside it, `threat-model.json` is a flat export of
the same model for consumers of the plugin's report schema. Authority order:
prose, then YAML, then JSON. Both companions are regenerated after every
prose change.

Known limits of the export at the plugin version used: the JSON schema has
only nine disposition labels, so `OUT-OF-MODEL: dependency-contract` has no
JSON value and a JSON-only consumer falls through to `model_gap`, which
escalates; the JSON folds **maintainer** into `documented` and
**assumption** into `inferred`, so it carries no triage policy and no
disclaimed-property tiers; and citations containing parentheses or quotes
were reworded before export, because the exporter cuts them. Triage reads
the prose and the YAML, never the JSON alone.

## Glossary

- **Threat model**: the written security contract between the app and the
  people who use it and run the instance it talks to. Not a bug list.
- **Integrator**: the user, the organisation that runs the instance, and
  the release maintainer. The model tells each which risks they own.
- **Instance**: one Redmine server with `redmine_gtt` and
  `redmine_gtt_sync`, at the address the user entered.
- **State author**: another account on the same instance whose text this
  user later sees in the app.
- **Triager**: whoever decides what an inbound report is. §1.17 gives the
  closed set of answers.
- **Disposition**: the single bucket a report lands in (§1.17).
- **Provenance tag**: who said so. Only **documented** and **maintainer**
  claims can close a report; **assumption** and **inferred** claims escalate
  under this model's `strict` policy.
- **Sink**: the exact place attacker data enters: a response field, a deep
  link, a share intent.
- **Taint**: how untrusted an output is. Every output here is as untrusted
  as what it came from.
- **Disclaimed property**: something the app openly does not promise, so a
  report about it closes `BY-DESIGN`.
- **False friend**: a feature that looks like protection and is not (the
  custom URL scheme, `SHA256SUMS`).
- **Absence-based disclaimer**: a disclaimer written because nothing
  promises the property, rather than because a limit is stated. It never
  closes a security-critical report on its own.
- **Escalate**: hand a report to the maintainer with its intended
  disposition because the licensing claim is not confirmed enough to close.
