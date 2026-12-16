# Threat model: Georeport app

## 1.1 Header

- **Project**: Georeport, the mobile app for GTT-Redmine, version 0.1.0
  in `pubspec.yaml` (release tags `v0.1.0` and `v0.1.1`), repository
  <https://github.com/karida-org/georeport-app>.
- **Version binding**: commit `bb26bc2659124b5573e6b3e3a3fb712a54eafaec` on
  `main` (2026-10-29). A report against version *N* is triaged against the
  model as it stood at *N*, not HEAD. Uncommitted work and unmerged branches
  are not modeled.
- **Date**: 2026-12-16.
- **Authors**: first draft produced for the maintainers with AI assistance,
  from the repository alone (draft-first mode). Not yet reviewed by a
  maintainer.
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
  privately, through GitHub private vulnerability reporting on this
  repository (enabled) or the organisation's security contact named in its
  default `SECURITY.md`. §1.3 / §1.12 findings are closed by citing this
  document.
- **Status**: draft, not yet ratified; 24 open questions in §1.18. Any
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
  the author applied, pending ratification through question `QN` in §1.18;
  *(inferred, QN)* = reasoned from code or the absence of a feature, left
  open as question `QN`.
- **Glossary**: a short plain-language key is at the end of this document
  (see "Glossary" after §1.19).
- **Confidence**: 170 documented / 0 maintainer / 19 inferred / 68 assumption. Counting rule: one tag per parenthesized provenance marker in the body (§1.2 onward, header excluded), table cells and bullets alike; the plugin validator counts the same way.
- **Backtest note**: routed a 22-item corpus (4 items with a real historical outcome from this repository's fix commits and closed issues, 18 synthesized) in 11 clusters across 6 of the 8 contract dimensions (no item for recursive topology or resource complexity). Dispositions: 7 `VALID`, 1 `VALID-HARDENING`, 8 `BY-DESIGN: property-disclaimed`, 4 `KNOWN-NON-FINDING`, 1 `OUT-OF-MODEL: adversary-not-in-scope`, 1 `OUT-OF-MODEL: unsupported-component`, 0 `OUT-OF-MODEL: non-default-build`, 0 `OUT-OF-MODEL: dependency-contract`, 0 `MODEL-GAP`. Fail-safe figure: 0 of the 4 historically-fixed items routed to a closing disposition (3 `VALID`, 1 `VALID-HARDENING`). 7 of 22 close outright; 7 escalate, because their licensing claim is an **assumption** under `strict` or an absence-based disclaimer that the silence floor stops from closing a security-critical report. Two synthesized items route `VALID` against claimed properties that the code does not meet at the modeled commit (`credentials-in-secure-storage-only` and `forget-connection-clears-local-data`, see §1.11). The routing table stays producer-side in an ignored file; only these aggregate figures are published.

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
AAB and an unsigned iOS archive; the AAB is for a future Play Store track
*(documented, README.md section Releases)*.

Roles, as the client of a hosted service needs them:

- **User (trusted for their own session)**: the person holding the device
  and the credentials they entered. The app acts with the full rights of
  their Redmine account or of their OAuth grant *(assumption, Q1)*.
- **Configured instance (trusted for content, not for moving credentials)**:
  the Redmine instance at the address the user entered, its operator and its
  administrators. Its responses are trusted for meaning and checked for
  shape; it is not trusted to send the app's credentials or OAuth grant to
  another origin *(assumption, Q5)* *(documented,
  `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)*.
- **State author (untrusted)**: any other account on the same instance that
  can write what this user later sees: issue subjects and descriptions,
  journal notes, custom field values, attachment names *(assumption, Q6)*.
- **Other apps on the device (untrusted)**: they can send images to the
  share target and open `georeport://` links *(assumption, Q1)*.
- **Release maintainer (trusted)**: whoever can push to the repository, push
  a `v*.*.*` tag or run the release workflow by hand *(assumption, Q19)*.

| Component family | Representative entry point | Touches outside the process? | In model? | Provenance |
| --- | --- | --- | --- | --- |
| `connection-onboarding` | `normalizeBaseUrl` and `isUsableBaseUrl` in `lib/src/api/base_url.dart`, `ConnectionManager.probe` and `connectWithApiKey` | network (probe, credential check) | in | *(documented, `lib/src/api/base_url.dart` `normalizeBaseUrl` doc comment)* |
| `oauth-signin` | `oauthConfigFor` in `lib/src/auth/oauth_config.dart`, `OAuthFlow.authorize`, `TokenManager`, the `georeport://oauth/callback` intent filter and URL type | system browser, deep links, network (token endpoint) | in | *(documented, `lib/src/auth/oauth_flow.dart` `OAuthFlow` doc comment)* |
| `credential-storage` | `ConnectionStore` and `SecureSecretStore` in `lib/src/connections/connection_store.dart`, `ConnectionManager.remove` | platform secure storage, network (revocation) | in | *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)* |
| `gtt-sync-client` | `GttSyncClient` in `lib/src/api/gtt_sync_client.dart`, the response models in `lib/src/api/models/`, location publishing in `lib/src/features/location/location_sharing.dart`, the Android network security config | network (the instance) | in | *(documented, `lib/src/api/gtt_sync_client.dart` `GttSyncClient` doc comment)* |
| `content-rendering` | `RichTextBody`, `AuthedImage`, tracker icons in `lib/src/map/`, the issue map, the timer notification, share-out and maps hand-off | network (tiles, Markdown images), notifications, other apps | in | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| `capture-outbox` | the capture flow, `exifLocationOf`, `shrinkForUpload`, `DraftStore`, `UploadQueue`, `DraftSubmitter` | camera, photo library, filesystem, network | in | *(documented, `lib/src/capture/queue/draft_store.dart` `DraftStore` doc comment)* |
| `share-intake` | `MainActivity` in `android/app/src/main/kotlin/org/georeport/MainActivity.kt` and `ShareIntake` in `lib/src/share/share_intake.dart` | other apps' content providers, filesystem (cache) | in | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` class comment)* |
| `on-device-data` | `IssuesCache`, `ConnectionMetaCache`, `SchemaCache`, the shared preferences, offline map regions, the Android backup rules | filesystem, preferences | in | *(documented, `lib/src/issues/issues_cache.dart` `IssuesCache` doc comment)* |
| `release-pipeline` | `.github/workflows/ci.yml`, `.github/workflows/release.yml`, `android/app/build.gradle.kts` signing config | GitHub Actions, repository secrets, GitHub Releases | in | *(documented, README.md section Releases)* |
| `redmine-server` | Redmine with `redmine_gtt` and `redmine_gtt_sync` | network | out (see §1.3) | *(documented, README.md section What it talks to)* |
| `basemap-provider` | the MapLibre style at `https://tiles.openfreemap.org/styles/liberty` and its tiles | network | out (see §1.3) | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |
| `platform-and-browser` | Android and iOS, the Keystore and Keychain, the system browser, maps apps | device | out (see §1.3) | *(assumption, Q1)* |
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
  an address the user does not trust *(assumption, Q5)*.
- **The basemap provider** serves the style and tiles that every map in the
  app loads, from a third party by default *(documented,
  `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)*. Its own defects
  are upstream; what the app discloses to it is in §1.8.
- **The platform** (Android, iOS, the Keystore and Keychain behind the
  secure storage, the system browser, the maps apps the app hands a
  destination to) is trusted to keep the app's sandbox and to show the right
  sign-in page *(assumption, Q1)*.
- **The web target** exists for development; stock Redmine sends no CORS
  headers, so it does not reach a real instance without changes on the
  server *(documented, README.md section Development)*. Findings that need the web
  build are `OUT-OF-MODEL: unsupported-component` *(assumption, Q23)*.
- **Development tooling.** `tool/live_check.dart` takes an API key on the
  command line to check a server; it and `test/` are not shipped in the app
  *(assumption, Q23)*.
- **The iOS archive** is built without signing and cannot be installed as
  published; it is proof that the iOS build compiles *(documented,
  `.github/workflows/release.yml` iOS build comment)*. iOS distribution is
  out of scope until it exists *(assumption, Q20)*.
- **Threats not defended against**, each with a reason: a person who holds
  the unlocked device (they hold the session); malware with root or
  accessibility control of the device (it can read any app); a malicious or
  compromised instance acting within its own data (it is the user's chosen
  server, see the roles in §1.2); and the release maintainer *(assumption,
  Q1)*.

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
  Render -->|"style, tiles, Markdown images"| Tiles
```

Trust transitions:

- **The instance address** is trusted configuration that is also a URL. The
  user types it; the app adds `https://` when no scheme is given and accepts
  `http` as typed (`lib/src/api/base_url.dart:11`, `lib/src/api/base_url.dart:46`)
  *(documented, `lib/src/api/base_url.dart` `isUsableBaseUrl` doc comment)*.
  Everything the app later sends with credentials goes to this origin.
- **The capabilities probe** is public and unauthenticated; it decides
  whether OAuth is offered. Its OAuth endpoints are accepted only when they
  are same-origin with the address, and its redirect URI only when it uses
  the app's own scheme *(documented, `lib/src/auth/oauth_config.dart`
  `oauthConfigFor` doc comment)*.
- **A credential** becomes "saved" only after the instance accepts it on an
  authenticated call that asks who the user is *(documented,
  `lib/src/api/gtt_sync_client.dart` `validateAuth` doc comment)*.
- **Responses** from the instance are trusted for meaning once the request
  went to the configured origin; content inside them that other accounts
  wrote stays untrusted text *(assumption, Q6)*.
- **Shared images** cross from another app's content provider into the
  app's cache directory as soon as the intent arrives *(documented,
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
  manual dispatch (release).

## 1.5 Assumptions about the environment

- **Runtime**: Flutter 3.44 on the stable channel, pinned to 3.44.7 in CI
  *(documented, README.md section Development)*. Android `compileSdk` 37 with
  Flutter's default `minSdk` and `targetSdk` *(documented,
  `android/app/build.gradle.kts` compileSdk comment)*. Dart code runs on one
  isolate; concurrency is asynchronous, not parallel *(assumption, Q3)*.
- **Sandbox**: on-device data lives in the app's private documents and cache
  directories and in the platform secure storage; the model relies on the
  operating system to keep other apps out *(assumption, Q16)*.
- **Backup**: on Android, cloud backup and device transfer exclude the
  root, file, database, shared-preference and external domains, and `android:allowBackup` is false at
  `android/app/src/main/AndroidManifest.xml:14` *(documented, `android/app/src/main/res/xml/data_extraction_rules.xml`
  header comment)*. On iOS no file is excluded from device backup
  *(inferred, Q15)*.
- **Network**: Android permits cleartext HTTP and trusts user-installed
  certificate authorities in release builds *(documented,
  `android/app/src/main/res/xml/network_security_config.xml` header
  comment)*. iOS ships no App Transport Security exception in
  `ios/Runner/Info.plist`, so the platform default applies there
  *(inferred, Q2)*.
- **Clock**: OAuth expiry is computed from the device clock at the time of
  the token response; a wrong clock causes early or late refreshes, and a
  401 still triggers one forced refresh *(documented,
  `lib/src/auth/oauth_tokens.dart` `isExpiring` doc comment)*.

No-surprise side-effects inventory. These are negative claims about the
app's own sources (`lib/src/`, 117 Dart files, about 12,200 lines, all read)
and its Android activity. The plugins named in §1.9 could do more on the
app's behalf.

- **No child processes and no dynamic code loading** in `lib/src/` or
  `MainActivity.kt` *(assumption, Q3)*.
- **Network destinations**: the configured instance; its token and revoke
  endpoints; the basemap style and tile hosts; any `http(s)` image URL that
  appears in Markdown issue text; the platform maps apps through a
  directions URL *(assumption, Q3)*.
- **Filesystem writes**: the outbox under the documents directory, the
  issues, session and schema caches there, MapLibre's offline region store,
  and copies of shared images under the cache directory's `shared/` folder
  *(assumption, Q3)*.
- **Secure storage**: the connection list, the active connection id and one
  secret record per connection *(documented,
  `lib/src/connections/connection_store.dart` `ConnectionStore` doc
  comment)*.
- **System log**: `debugPrint` lines in release builds carry instance
  addresses, connection labels and error texts; no credential is printed
  *(assumption, Q17)*.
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
| Instance address scheme (user choice) | `https://` added when no scheme is typed (`lib/src/api/base_url.dart:11`) | `http://` sends credentials and data in clear text; accepted on purpose for LAN instances | `https` supported; `http` accepted for LAN instances, with no warning in the app; supported only on a trusted local network (open) | *(assumption, Q2)* |
| Sign-in method (user choice) | OAuth when the probe advertises a mobile application, otherwise an API key | an API key carries the account's full REST rights; an OAuth token is capped by its scopes | both supported; OAuth preferred | *(assumption, Q1)* |
| Android `cleartextTrafficPermitted` | `true` in the shipped `network_security_config.xml` | allows `http` instances on release builds | supported for LAN instances | *(documented, `android/app/src/main/res/xml/network_security_config.xml` header comment)* |
| Android user trust anchors | `user` certificates trusted next to `system` | a CA installed on the device can intercept HTTPS to the instance | supported for private CAs | *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)* |
| Location sharing (per connection) | off | on publishes the user's position to that instance at most every 2 minutes and 50 m (`lib/src/features/location/location_sharing.dart:65`) | supported | *(documented, `lib/src/location/location_sharing_preference.dart` `isEnabled` doc comment)* |
| `GEOREPORT_MAP_STYLE` (dart-define) | `https://tiles.openfreemap.org/styles/liberty` | chooses the third party that sees map viewports | supported | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |
| `GEOREPORT_UPLOAD_MAX_KB`, `GEOREPORT_UPLOAD_MAX_DIMENSION` (dart-define) | 1536 KB, 2048 px | size above which a JPEG is recompressed, EXIF kept | supported | *(documented, `lib/src/capture/image_shrink.dart` `uploadMaxKb` doc comment)* |
| Android release signing secrets | present in the repository: `ANDROID_KEYSTORE` and three more signing secrets | absent: the APK and AAB are debug-signed and the release job warns | debug-signed builds are for early testers only | *(documented, README.md section Releases)* |
| Build mode | release in the release workflow, debug in CI | debug builds are not distributed | debug is dev-only | *(documented, `.github/workflows/ci.yml` build-android comment)* |
| Web target | not built by CI or release | runs the app in a browser for development | dev-only | *(documented, README.md section Development)* |

The insecure defaults are the two Android network settings: cleartext is
allowed and user CAs are trusted, both so that self-hosted instances on a
LAN or behind a private CA work without repackaging the app *(documented,
`android/app/src/main/res/xml/network_security_config.xml` header comment)*.

## 1.7 Assumptions about inputs

Inputs arrive from the user, from the configured instance, from the OAuth
callback, from other apps through the share target, from the camera and
photo library, and from the platform. Coverage count: 32 rows over 9
in-scope families; every `GttSyncClient` method (15) is covered by the
response rows, grouped by what the response is used for. Nothing is left
untabled.

| Entry point | Input operand | Attacker-controllable? | Control kind | Caller must enforce | Provenance |
| --- | --- | --- | --- | --- | --- |
| connect screen (`connection-onboarding`) | instance address; normalized and checked to be an `http` or `https` URL with a host (`lib/src/api/base_url.dart:46`) | no | resource-name | enter only an instance address you trust, over https | *(documented, `lib/src/api/base_url.dart` `isUsableBaseUrl` doc comment)* |
| connect screen | API key; sent as `X-Redmine-API-Key` (`lib/src/api/client_auth.dart:20`) and saved only after `/users/current.json` returns a user id (`lib/src/api/gtt_sync_client.dart:280`) | no | data | prefer OAuth sign-in and avoid administrator API keys on phones | *(documented, `lib/src/api/gtt_sync_client.dart` `validateAuth` doc comment)* |
| `GET /gtt_sync/capabilities` (`connection-onboarding`) | the whole probe body: plugin version, feature flags, text format, OAuth block | yes (by the configured instance or an on-path observer over http) | data, serialized-state, collaborator-implementation | enter only an instance address you trust, over https | *(assumption, Q5)* |
| probe OAuth block (`oauth-signin`) | `authorize_url`, `token_url`; replaced by derived endpoints unless same-origin with the address (`lib/src/auth/oauth_config.dart:65`) | yes | resource-name | none: oauth-endpoints-same-origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| probe OAuth block | mobile `client_id`, `redirect_uris` (first `georeport:` one wins, `lib/src/auth/oauth_config.dart:45`), `scopes` | yes | data, resource-name | none: oauth-endpoints-same-origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| `georeport://oauth/callback` deep link (`oauth-signin`) | any link with that scheme, host and path while a sign-in is pending (`lib/src/auth/oauth_flow.dart:98`); `error` and `error_description` are read before `state` (`lib/src/auth/oauth_flow.dart:121`) | yes (any app or web page) | data | none: oauth-pkce-and-state | *(documented, `lib/src/auth/oauth_flow.dart` `authorize` comments)* |
| callback `state` and `code` | `state` must equal the 32-hex-digit value sent (`lib/src/auth/oauth_flow.dart:124`); the code is exchanged with the PKCE verifier | yes | data | none: oauth-pkce-and-state | *(documented, `lib/src/auth/oauth_flow.dart` `OAuthFlow` doc comment)* |
| token endpoint response (`oauth-signin`) | `access_token`, `refresh_token`, `expires_in`, `scope`; a non-object body is rejected (`lib/src/auth/oauth_flow.dart:184`) | yes (by the configured instance) | data, serialized-state | enter only an instance address you trust, over https | *(documented, `lib/src/auth/oauth_flow.dart` `tokensFromResponseBody` doc comment)* |
| 401 on any OAuth request (`oauth-signin`) | triggers one forced refresh and one retry of the same request (`lib/src/api/client_auth.dart:62`) | yes | rate | none: oauth-pkce-and-state | *(documented, `lib/src/api/client_auth.dart` `_BearerInterceptor` doc comment)* |
| secure storage records (`credential-storage`) | connection list, active id, per-connection secret JSON; corrupt records are skipped (`lib/src/connections/connection_store.dart:53`) | no | serialized-state | keep the device locked and encrypted | *(documented, `lib/src/connections/connection_store.dart` `ConnectionStore` doc comment)* |
| stored `token_url` (`credential-storage`) | used for refresh and, with `/token` replaced by `/revoke`, for revocation (`lib/src/connections/connection_manager.dart:501`) | no | resource-name | keep the device locked and encrypted | *(documented, `lib/src/connections/connection_manager.dart` `_revokeBestEffort` doc comment)* |
| any response (`gtt-sync-client`) | HTTP status and redirects; dio follows redirects by default and the API-key header is a custom header | yes (by the configured instance, or on-path over http) | collaborator-implementation, resource-name | make the instance answer API requests without cross-origin redirects | *(inferred, Q13)* |
| `GET /gtt_sync/bundle`, `/projects/{id}/bundle`, `/changes` | issue summaries, GeoJSON geometry, project list, `next_since` cursor; parsed for shape, stored verbatim | yes (subjects and names by state authors) | data, size, serialized-state | treat instance text as untrusted where you copy it out of the app | *(documented, `lib/src/issues/issues_cache.dart` `IssuesCache` doc comment)* |
| `GET /gtt_sync/issues/{id}` | the JSON-LD issue document: description, journals, custom fields, attachment metadata and URLs | yes (state authors) | data, size | treat instance text as untrusted where you copy it out of the app | *(assumption, Q6)* |
| `GET /gtt_sync/projects/{id}/schema` | the editing schema: trackers, statuses, custom fields, allowed values | yes (by the configured instance) | data, serialized-state | none: drafts-bound-to-connection | *(documented, `lib/src/features/capture/schema_cache.dart` `SchemaCache` doc comment)* |
| `GET /gtt/settings.json` | tracker icons as SVG text, status colors, tile layers; "optional decoration" | yes (by the configured instance) | data, serialized-state | enter only an instance address you trust, over https | *(documented, `lib/src/api/gtt_sync_client.dart` `gttSettings` doc comment)* |
| `GET /users/current.json` | the account record, kept verbatim for offline resume; stock Redmine includes the caller's `api_key` unless the request was authorized by OAuth, and always for administrators | yes (by the configured instance) | data, serialized-state | none: credentials-in-secure-storage-only | *(documented, `lib/src/api/models/current_user.dart` `raw` doc comment)* |
| attachment URL or path (`gtt-sync-client`) | absolute URLs reduced to the path below the connection's base (`lib/src/api/gtt_sync_client.dart:249`) | yes (by the configured instance) | resource-name | none: authenticated-fetch-same-origin | *(documented, `lib/src/api/gtt_sync_client.dart` `fetchBytes` doc comment)* |
| responses to writes | issue id, upload token, 422 validation messages, time entry | yes (by the configured instance) | data | none: issue-create-at-most-once | *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraftState` doc comment)* |
| device position (`gtt-sync-client`) | published to `/gtt_sync/users/me/location` only while opted in, foreground, after a re-check of the connection (`lib/src/features/location/location_sharing.dart:120`) | no | data | turn location sharing on only for an instance that should see your position | *(documented, `lib/src/features/location/location_sharing.dart` `locationSharingProvider` doc comment)* |
| issue text (`content-rendering`) | subject, description, journal notes; rendered as Markdown only when the instance formats in CommonMark, else as plain text (`lib/src/widgets/rich_text_body.dart:18`) | yes (state authors) | data | treat instance text as untrusted where you copy it out of the app | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| Markdown image references | loaded by the Markdown package's default image builder: `http(s)` from the network, other schemes as local files | yes (state authors) | resource-name | treat instance text as untrusted where you copy it out of the app | *(inferred, Q7)* |
| tracker icon SVG (`content-rendering`) | rasterized by `flutter_svg` (`lib/src/map/svg_raster.dart:16`); failures leave plain circles | yes (by the configured instance) | data, size | enter only an instance address you trust, over https | *(documented, `lib/src/map/tracker_icons.dart` `addTrackerIconLayer` doc comment)* |
| issue geometry on maps | GeoJSON passed to MapLibre sources unchanged (`lib/src/map/bundle_sources.dart:33`) | yes (state authors) | data, size | treat instance text as untrusted where you copy it out of the app | *(documented, `lib/src/map/bundle_sources.dart` `bundleToSources` doc comment)* |
| camera and photo library (`capture-outbox`) | image bytes and EXIF; GPS read for a location suggestion, malformed EXIF ignored (`lib/src/capture/exif_location.dart:31`) | no (the user's own photos) | data, size | check the location and photos before submitting | *(documented, `lib/src/capture/exif_location.dart` `exifLocationOf` doc comment)* |
| capture form | subject, description, tracker, custom field values, picked location | no | data | check the location and photos before submitting | *(assumption, Q1)* |
| outbox files (`capture-outbox`) | `<id>.json` records and photo files; unreadable records are skipped (`lib/src/capture/queue/draft_store.dart:46`) | no | serialized-state | keep the device locked and encrypted | *(documented, `lib/src/capture/queue/draft_store.dart` `list` doc comment)* |
| share intent (`share-intake`) | `EXTRA_STREAM` URIs of any scheme the content resolver opens, the sender-chosen `image/*` type (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:60`) | yes (any app) | data, size, resource-name | share into Georeport only images you meant to report | *(inferred, Q8)* |
| share intent | the provider's `DISPLAY_NAME`, reduced to a basename (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:84`) | yes (any app) | resource-name | none: share-name-basename-only | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)* |
| cache files (`on-device-data`) | issues, session and schema caches; corrupt files are ignored and rebuilt (`lib/src/issues/issues_cache.dart:77`) | no | serialized-state | keep the device locked and encrypted | *(documented, `lib/src/issues/issues_cache.dart` `load` comment)* |
| pull request (`release-pipeline`) | code that CI runs with a read-only token and no secrets (`.github/workflows/ci.yml:9`) | yes (anyone who opens a pull request) | data, callback-code | none: signing-secrets-only-in-release-job | *(documented, `.github/workflows/ci.yml` `permissions`)* |
| tag push or manual dispatch | the tag name or the `build-name` input, passed through the environment (`.github/workflows/release.yml:39`) | no (needs write access) | data | protect main and release tags with a repository ruleset | *(documented, `.github/workflows/release.yml` version step comment)* |

Size, shape and rate: response bodies are read whole into memory with no
size limit of the app's own; the contract client times out after 15 s
connecting and 30 s receiving (`lib/src/api/gtt_sync_client.dart:30`)
*(inferred, Q11)*. Photos above 1.5 MB are recompressed before upload, and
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
| connection-onboarding | recursive/cyclic topology | N/A | flat JSON probe | §1.7 | *(assumption, Q3)* |
| connection-onboarding | callback execution | N/A | no caller-supplied code | §1.7 | *(assumption, Q3)* |
| connection-onboarding | serialization/reconstruction | disclaimed | an `http` address is accepted; nothing upgrades or pins the transport | §1.12 transport-security-enforced | *(documented, `lib/src/api/base_url.dart` `isUsableBaseUrl` doc comment)* |
| connection-onboarding | reference lifecycle | N/A | a probe creates no state | §1.7 | *(documented, `lib/src/connections/connection_manager.dart` `probe` doc comment)* |
| connection-onboarding | concurrency/reentrancy | N/A | one onboarding at a time from the connect screen | §1.7 | *(assumption, Q3)* |
| connection-onboarding | resource complexity | disclaimed | probe responses are read whole | §1.12 response-size-limit | *(inferred, Q11)* |
| oauth-signin | numeric domain | claimed | 64-character verifier, 32 hex digits of state, both from `Random.secure` | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/pkce.dart` `PkcePair` doc comment)* |
| oauth-signin | failure atomicity | claimed | tokens are saved only after a successful exchange; a refresh that fails leaves the old tokens | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/token_manager.dart` `forceRefresh` doc comment)* |
| oauth-signin | recursive/cyclic topology | N/A | flat token JSON | §1.7 | *(assumption, Q3)* |
| oauth-signin | callback execution | disclaimed | any app can open a `georeport://` link; the flow takes the first matching one | §1.12 oauth-callback-authenticity | *(documented, `lib/src/auth/oauth_flow.dart` `authorize` comments)* |
| oauth-signin | serialization/reconstruction | claimed | advertised endpoints accepted only same-origin; redirect only on the app scheme | §1.11 oauth-endpoints-same-origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| oauth-signin | reference lifecycle | disclaimed | removal revokes the access token once, best effort; refresh tokens rely on the server | §1.12 refresh-token-revocation | *(documented, `lib/src/connections/connection_manager.dart` `_revokeBestEffort` doc comment)* |
| oauth-signin | concurrency/reentrancy | claimed | refresh is single-flight; the callback listener is cancelled after every attempt | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/token_manager.dart` `TokenManager` doc comment)* |
| oauth-signin | resource complexity | claimed | the browser wait is bounded at 5 minutes | §1.11 oauth-pkce-and-state | *(documented, `lib/src/auth/oauth_flow.dart` `browserTimeout` doc comment)* |
| credential-storage | numeric domain | N/A | no numeric input | §1.7 | *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)* |
| credential-storage | failure atomicity | claimed | a re-authentication that finishes after removal writes no credentials; the refresh path is not guarded (see the property) | §1.11 forget-connection-clears-local-data | *(documented, `lib/src/connections/connection_manager.dart` `reauthenticateOAuth` comment)* |
| credential-storage | recursive/cyclic topology | N/A | flat JSON records | §1.7 | *(documented, `lib/src/connections/connection_store.dart` `ConnectionStore` doc comment)* |
| credential-storage | callback execution | N/A | no callbacks | §1.7 | *(assumption, Q3)* |
| credential-storage | serialization/reconstruction | claimed | secrets stay in platform secure storage, never in the connection list or a file; not met at the modeled commit (see the property) | §1.11 credentials-in-secure-storage-only | *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)* |
| credential-storage | reference lifecycle | claimed | forgetting a connection deletes its secret and its local data; not met for the outbox and schema cache at the modeled commit | §1.11 forget-connection-clears-local-data | *(documented, `lib/src/connections/connection_manager.dart` `remove` comment)* |
| credential-storage | concurrency/reentrancy | claimed | activation commits only if the connection still exists | §1.11 forget-connection-clears-local-data | *(documented, `lib/src/connections/connection_manager.dart` `activate` comment)* |
| credential-storage | resource complexity | N/A | a handful of records per connection | §1.7 | *(assumption, Q3)* |
| gtt-sync-client | numeric domain | N/A | ids and coordinates are parsed as numbers and passed on | §1.7 | *(documented, `lib/src/api/gtt_sync_client.dart` `GttSyncClient` doc comment)* |
| gtt-sync-client | failure atomicity | disclaimed | an unreachable instance resumes from cached metadata; a server that answered is never bridged | §1.12 response-size-limit | *(documented, `lib/src/connections/connection_manager.dart` `_activate` comment)* |
| gtt-sync-client | recursive/cyclic topology | N/A | JSON from the instance is acyclic; GeoJSON depth is fixed by its types | §1.7 | *(assumption, Q3)* |
| gtt-sync-client | callback execution | N/A | no server-supplied code runs | §1.7 | *(assumption, Q5)* |
| gtt-sync-client | serialization/reconstruction | claimed | authenticated asset fetches stay on the connection's origin by URL construction | §1.11 authenticated-fetch-same-origin | *(documented, `lib/src/api/gtt_sync_client.dart` `fetchBytes` doc comment)* |
| gtt-sync-client | reference lifecycle | unresolved | whether the API-key header may follow a redirect to another origin | §1.18 Q13 | *(inferred, Q13)* |
| gtt-sync-client | concurrency/reentrancy | claimed | a location fix is re-checked against the active connection and the opt-in before it is sent | §1.11 location-sharing-opt-in-per-connection | *(documented, `lib/src/features/location/location_sharing.dart` publish comment)* |
| gtt-sync-client | resource complexity | disclaimed | responses are read whole; time-outs bound waiting, not size | §1.12 response-size-limit | *(inferred, Q11)* |
| content-rendering | numeric domain | N/A | coordinates are passed to MapLibre and to the maps hand-off unchanged | §1.7 | *(documented, `lib/src/nav/maps_handoff.dart` `representativePoint` doc comment)* |
| content-rendering | failure atomicity | N/A | rendering mutates no state; icon failures fall back to circles | §1.7 | *(documented, `lib/src/map/tracker_icons.dart` `addTrackerIconLayer` doc comment)* |
| content-rendering | recursive/cyclic topology | N/A | Markdown and SVG nesting is handled by the packages in §1.9 | §1.9 | *(assumption, Q11)* |
| content-rendering | callback execution | N/A | no HTML, no script, Markdown links are not opened | §1.7 | *(documented, `lib/src/widgets/rich_text_body.dart` `RichTextBody` doc comment)* |
| content-rendering | serialization/reconstruction | disclaimed | Markdown images load from any host the text names | §1.12 remote-markdown-images-blocked | *(inferred, Q7)* |
| content-rendering | reference lifecycle | N/A | attachment bytes are held for two minutes after the fetch starts, then until unwatched | §1.7 | *(documented, `lib/src/widgets/authed_image.dart` `authedImageProvider` doc comment)* |
| content-rendering | concurrency/reentrancy | N/A | rendering is on the UI isolate | §1.7 | *(assumption, Q3)* |
| content-rendering | resource complexity | disclaimed | no limit on SVG, Markdown or geometry size from the instance | §1.12 response-size-limit | *(assumption, Q11)* |
| capture-outbox | numeric domain | claimed | EXIF coordinates outside the valid range or with a zero denominator are ignored | §1.11 issue-create-at-most-once | *(documented, `lib/src/capture/exif_location.dart` `_coordinate` doc comment)* |
| capture-outbox | failure atomicity | claimed | records are written atomically; an interrupted create is checked on the server before any retry | §1.11 issue-create-at-most-once | *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraftState` doc comment)* |
| capture-outbox | recursive/cyclic topology | N/A | flat records | §1.7 | *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraft` doc comment)* |
| capture-outbox | callback execution | N/A | no callbacks | §1.7 | *(assumption, Q3)* |
| capture-outbox | serialization/reconstruction | disclaimed | photos keep EXIF, including GPS, on upload | §1.12 exif-stripping | *(documented, `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)* |
| capture-outbox | reference lifecycle | claimed | a draft is submitted only to the connection it was captured for | §1.11 drafts-bound-to-connection | *(documented, `lib/src/capture/queue/upload_queue.dart` `retry` comment)* |
| capture-outbox | concurrency/reentrancy | claimed | one processing pass at a time; a discard during a pass is honored | §1.11 issue-create-at-most-once | *(documented, `lib/src/capture/queue/upload_queue.dart` `process` comment)* |
| capture-outbox | resource complexity | disclaimed | no cap on queued drafts or photo size on disk | §1.12 on-device-encryption | *(assumption, Q16)* |
| share-intake | numeric domain | N/A | no numeric input | §1.7 | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` class comment)* |
| share-intake | failure atomicity | N/A | a URI that cannot be read is skipped | §1.7 | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)* |
| share-intake | recursive/cyclic topology | N/A | a list of URIs | §1.7 | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` class comment)* |
| share-intake | callback execution | N/A | no sender code runs in the app | §1.7 | *(assumption, Q8)* |
| share-intake | serialization/reconstruction | claimed | the copy's file name is the provider's name reduced to a basename | §1.11 share-name-basename-only | *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)* |
| share-intake | reference lifecycle | disclaimed | the URI scheme is not checked; copies are never deleted by the app | §1.12 share-source-restricted | *(inferred, Q8)* |
| share-intake | concurrency/reentrancy | N/A | shares that arrive before a session wait in memory | §1.7 | *(documented, `lib/src/share/share_intake.dart` `ShareIntake` doc comment)* |
| share-intake | resource complexity | disclaimed | no limit on the number or size of shared files | §1.12 share-source-restricted | *(inferred, Q8)* |
| on-device-data | numeric domain | N/A | no numeric input of its own | §1.7 | *(assumption, Q16)* |
| on-device-data | failure atomicity | claimed | cache and outbox writes go through a sidecar file and a rename | §1.11 outbox-writes-atomic | *(documented, `lib/src/capture/queue/draft_store.dart` `save` doc comment)* |
| on-device-data | recursive/cyclic topology | N/A | JSON written by the app itself | §1.7 | *(documented, `lib/src/issues/issues_cache.dart` `IssuesCache` doc comment)* |
| on-device-data | callback execution | N/A | no callbacks | §1.7 | *(assumption, Q3)* |
| on-device-data | serialization/reconstruction | disclaimed | caches, outbox and preferences are plain files in the sandbox | §1.12 on-device-encryption | *(documented, `lib/src/connections/connection_meta_cache.dart` `ConnectionMetaCache` doc comment)* |
| on-device-data | reference lifecycle | claimed | Android excludes all app data from cloud backup and device transfer | §1.11 no-android-cloud-backup | *(documented, `android/app/src/main/res/xml/data_extraction_rules.xml` header comment)* |
| on-device-data | concurrency/reentrancy | N/A | one app process | §1.7 | *(assumption, Q3)* |
| on-device-data | resource complexity | disclaimed | no cap on cached issues; offline regions are capped at zoom 8 to 14 around the camera | §1.12 on-device-encryption | *(documented, `lib/src/map/offline_regions.dart` `downloadCurrentRegion` doc comment)* |
| release-pipeline | numeric domain | claimed | the version must be one to three dot-separated numbers or the job stops | §1.11 release-signer-checked | *(documented, `.github/workflows/release.yml` version step comment)* |
| release-pipeline | failure atomicity | claimed | the release is published only after the Android and iOS jobs succeed, and never from a manual run | §1.11 release-signer-checked | *(documented, `.github/workflows/release.yml` release job comment)* |
| release-pipeline | recursive/cyclic topology | N/A | no data structures | §1.7 | *(assumption, Q19)* |
| release-pipeline | callback execution | claimed | pull-request code runs without secrets; the dispatch input never becomes script text | §1.11 signing-secrets-only-in-release-job | *(documented, `.github/workflows/release.yml` version step comment)* |
| release-pipeline | serialization/reconstruction | disclaimed | `SHA256SUMS` comes from the same job as the files; no attestation | §1.12 release-authenticity | *(documented, README.md section Releases)* |
| release-pipeline | reference lifecycle | disclaimed | no branch or tag rule protects `main` or `v*.*.*` tags | §1.12 release-authenticity | *(assumption, Q19)* |
| release-pipeline | concurrency/reentrancy | N/A | CI cancels superseded runs; release runs are per tag | §1.7 | *(documented, `.github/workflows/ci.yml` `concurrency`)* |
| release-pipeline | resource complexity | N/A | not an attack surface | §1.7 | *(assumption, Q19)* |

## 1.8 Assumptions and guarantees about outputs

The app's outputs go to the configured instance, to the platform and to
third parties. Default taint for every channel: *output is exactly as
untrusted as the input it derives from; no sanitization, normalization, or
encoding is performed.*

| Output channel | Component | Taint | Downstream must not assume | Provenance |
| --- | --- | --- | --- | --- |
| credential headers on requests to the instance | `gtt-sync-client` | `X-Redmine-API-Key` on every request of an API-key session, `Authorization: Bearer` on every request of an OAuth session | that the API-key header is withheld from a cross-origin redirect (open question) | *(inferred, Q13)* |
| `POST /issues.json` and `/uploads.json` | `capture-outbox` | subject, description, tracker, custom field values and location as the user entered them; photo bytes with EXIF intact; the original file name | that photos carry no location, camera or time metadata | *(documented, `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)* |
| `PUT /issues/{id}.json`, time entries | `gtt-sync-client` | user edits with `lock_version` for optimistic locking | that the app re-validates the instance's workflow rules; the server decides | *(documented, `lib/src/api/gtt_sync_client.dart` `updateIssue` doc comment)* |
| `POST /gtt_sync/users/me/location` | `gtt-sync-client` | the device position, at most every 2 minutes and 50 m, only while opted in and in the foreground | that sharing continues in the background or ever starts without the toggle | *(documented, `lib/src/features/location/location_sharing.dart` `locationSharingProvider` doc comment)* |
| OAuth authorize URL in the system browser | `oauth-signin` | client id, redirect URI, scopes, state, PKCE challenge; extra query parameters of the advertised URL are kept | that the authorize page is the instance's own unless the address is https | *(documented, `lib/src/auth/oauth_flow.dart` `authorize` comments)* |
| token, refresh and revoke requests | `oauth-signin` | code with verifier, refresh token, access token, client id; form-encoded | that the revoke call happened (it is best effort) | *(documented, `lib/src/connections/connection_manager.dart` `_revokeBestEffort` doc comment)* |
| secure storage records | `credential-storage` | API key or OAuth tokens with the token URL and client id, per connection | that they survive an uninstall on Android, or are removed by one on iOS | *(assumption, Q16)* |
| cache, outbox and preference files | `on-device-data` | server JSON verbatim (issues, capabilities, styling, the current-user record), drafts with photos and positions, scope and location choices | that they are encrypted beyond the platform's file protection, or free of credentials (see §1.11) | *(documented, `lib/src/connections/connection_meta_cache.dart` `ConnectionMetaCache` doc comment)* |
| copies of shared images | `share-intake` | raw bytes, EXIF kept, under the cache directory | that they are deleted after capture | *(inferred, Q8)* |
| system log (`debugPrint`) | `gtt-sync-client`, `credential-storage` | instance addresses, connection labels, error texts | that release builds print nothing | *(assumption, Q17)* |
| ongoing timer notification | `content-rendering` | `#id subject` of the running issue | that it is hidden on the lock screen; that follows the device setting | *(documented, `lib/src/time/timer_notification.dart` `showRunning` notification title)* |
| share-out text | `content-rendering` | `#id subject` and the issue IRI, sent to the app the user picks | that the receiving app keeps it private | *(documented, `lib/src/features/issues/issue_detail_screen.dart` share button text)* |
| directions hand-off | `content-rendering` | one coordinate of the issue to Apple Maps or Google Maps | that the maps provider does not see it | *(documented, `lib/src/nav/maps_handoff.dart` `directionsUrl` doc comment)* |
| style, tile and Markdown image requests | `content-rendering` | the viewed map area and zoom to the basemap provider; the device address to any host named in Markdown images | that browsing issues is invisible to third parties | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |

Structural invariants that are guaranteed and promoted to §1.11: an
authenticated asset fetch never names another origin
(`authenticated-fetch-same-origin`); a draft never goes to another
connection (`drafts-bound-to-connection`); a position is never published
without the opt-in for that connection
(`location-sharing-opt-in-per-connection`).

## 1.9 Assumptions about dependencies

The app is not zero-dependency. Direct dependencies from `pubspec.yaml` and
the platform pieces it relies on, with the property each is trusted for
*(documented, `pubspec.yaml` `dependencies`)*:

| Dependency | Relied on for | Violation triaged |
| --- | --- | --- |
| `dio` and Dart's `dart:io` HTTP client | TLS verification against the platform trust store; the 15 s and 30 s time-outs; dropping `Authorization` on cross-origin redirects (the SDK does this for that header, not for custom ones) | upstream (`OUT-OF-MODEL: dependency-contract`) |
| `flutter_secure_storage` | keeping secrets in the Android Keystore-backed store and the iOS Keychain, readable only by this app | upstream |
| `app_links` and `url_launcher` | delivering `georeport://` links; opening the authorize page in the external browser, not an in-app web view | upstream |
| `flutter_markdown_plus` | rendering Markdown without HTML or script; its default image builder loads remote and local images | upstream |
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
*(assumption, Q1)*.

| Actor | In scope? | Capabilities held | Capabilities excluded | Goals | Provenance |
| --- | --- | --- | --- | --- | --- |
| State author (another account on the same instance) | **yes** | write issue subjects, descriptions, journal notes, custom field values and attachment names this user will see; embed Markdown images and links; draw geometry | cannot read this user's device data or credentials; cannot change what the instance's own endpoints return beyond its own content | learn the user's network address or that they opened an issue; mislead the user with crafted text; exhaust the app with huge content | *(assumption, Q6)* |
| Other app on the same device | **yes** | send `ACTION_SEND` intents with any URI and any `image/*` type; open or register `georeport://` links; read anything the user shares out | cannot read the app's private files or secure storage directly; holds no root | read the app's private files through the share target; end or confuse a pending sign-in; plant images in a report | *(assumption, Q1)* |
| On-path network observer | **yes** | read and change traffic to an `http` instance; intercept `https` with a certificate authority the user or a device manager installed | cannot break TLS with a system-trusted certificate it does not hold | steal API keys and tokens; read or alter issues and positions | *(documented, `android/app/src/main/res/xml/network_security_config.xml` header comment)* |
| Configured instance as a redirector | **yes** | answer any request with any body, status or redirect; advertise any OAuth endpoints, scopes and redirect URIs; name any attachment URL | its content is trusted by design (§1.12 `server-content-trust`) | move the user's API key, token or grant to another origin | *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)* |
| Pull-request author | **yes** | run code in CI with a read-only token | no secrets; cannot push tags, run the release workflow or change workflow files that already run | read the signing secrets; publish a release | *(documented, `.github/workflows/ci.yml` `permissions`)* |
| Person holding the unlocked device | no | everything the user can do | (holds the session) | (has already won) | *(assumption, Q1)* |
| Configured instance as a content source | no | serve any issue, schema, styling or account data | (trusted for content) | (trusted) | *(assumption, Q5)* |
| Release maintainer and repository writers | no | push to `main`, push tags, run the release workflow, read the signing secrets in a release job | (trusted) | (trusted) | *(assumption, Q19)* |

This project is not distributed or replicated, so there is no Byzantine
participant and no honest-fraction threshold.

## 1.11 Security properties the project provides

Each property states its conditions, violation symptom, tier, what voids it,
and provenance. Resource properties state a threshold.

- **`credentials-in-secure-storage-only`** (`credential-storage`, `on-device-data`): the API key and the OAuth tokens of a connection are kept only in the platform secure storage (`lib/src/connections/connection_store.dart:17`), under one key per connection; the connection list and every cache file hold no credential. *Violation symptom*: `info-leak` (a credential readable from a plain file or a device backup). *Tier*: security-critical. *Voided by*: nothing in configuration. At the modeled commit the guarantee is not met: the offline session cache writes the `/users/current.json` payload verbatim (`lib/src/connections/connection_meta_cache.dart:54`), and stock Redmine (`app/views/users/show.api.rsb` on its `master` branch, read 2026-12-16) puts the caller's `api_key` in that payload for an API-key session, and for an administrator even under OAuth. A report that shows the key in `connection-meta-<id>.json` routes `VALID` (candidate issue 1 in `docs/threat-model-pilot-notes.md`). *(documented, `lib/src/connections/connection.dart` `Connection` doc comment)*
- **`oauth-endpoints-same-origin`** (`oauth-signin`): the authorize and token endpoints the probe advertises are used only when they are `http` or `https` and have the same scheme, host and port as the instance address; otherwise `/oauth/authorize` and `/oauth/token` on that origin are used (`lib/src/auth/oauth_config.dart:65`); the redirect URI must use the `georeport` scheme or the built-in default is used (`lib/src/auth/oauth_config.dart:45`). *Violation symptom*: `x-credential-misdirected` (a code, token or refresh token sent to another origin). *Tier*: security-critical. *Voided by*: nothing; the address itself is the user's choice, and an `http` address makes the origin only as trustworthy as the network (§1.12). *(documented, `lib/src/auth/oauth_config.dart` `oauthConfigFor` doc comment)*
- **`oauth-pkce-and-state`** (`oauth-signin`): sign-in uses the authorization-code grant with an S256 PKCE challenge over a 64-character verifier from `Random.secure` (`lib/src/auth/pkce.dart:11`) and a 128-bit random `state` that the callback must echo (`lib/src/auth/oauth_flow.dart:124`); the grant happens in the system browser, so the app never sees the account's sign-in secret (`lib/src/auth/oauth_flow.dart:62`); a pending sign-in gives up after 5 minutes; refreshes are single-flight and a 401 is retried once after a forced refresh. *Violation symptom*: `x-auth-bypass` (tokens issued for a code the app did not request, or a code usable without the verifier). *Tier*: security-critical. *Voided by*: nothing in configuration; a forged callback can still end a pending sign-in or show its own error text, which §1.12 disclaims. *(documented, `lib/src/auth/oauth_flow.dart` `OAuthFlow` doc comment)*
- **`api-key-verified-before-save`** (`connection-onboarding`): an API key is saved only after `/users/current.json` returns a user with a positive id (`lib/src/api/gtt_sync_client.dart:280`), because the public probe and anonymous contract calls succeed with any key. *Violation symptom*: `wrong-output` (a wrong key saved as a working connection). *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/src/api/gtt_sync_client.dart` `validateAuth` doc comment)*
- **`authenticated-fetch-same-origin`** (`gtt-sync-client`, `content-rendering`): attachment and thumbnail fetches with credentials always go to the connection's own instance; an absolute URL from the instance is reduced to its path below the base (`lib/src/api/gtt_sync_client.dart:249`) before dio joins it to the base URL. *Violation symptom*: `x-credential-misdirected`. *Tier*: security-critical. *Voided by*: an HTTP redirect from the instance, which this property does not cover; whether the API-key header may follow one is open (Q13). Search: `grep -rn "fetchBytes\|Image.network" lib/src`: the authenticated loader is the only caller of `fetchBytes`, and no credentialed request uses `Image.network`. *(documented, `lib/src/api/gtt_sync_client.dart` `fetchBytes` doc comment)*
- **`drafts-bound-to-connection`** (`capture-outbox`): every queued draft records the connection it was captured for; the queue processes, retries and shows only the drafts of the active connection (`lib/src/capture/queue/upload_queue.dart:44`, `lib/src/capture/queue/upload_queue.dart:184`). *Violation symptom*: `x-cross-instance-disclosure` (a report, its photos or its position sent to another instance). *Tier*: security-critical. *Voided by*: nothing in configuration. *(documented, `lib/src/capture/queue/upload_queue.dart` `retry` comment)*
- **`issue-create-at-most-once`** (`capture-outbox`): a draft whose create request may have reached the server is checked against the server's list of the user's recent issues before any retry, and an issue id this device already claimed is never adopted again (`lib/src/capture/queue/draft_store.dart:151`). *Violation symptom*: `wrong-output` (a duplicate or a lost report). *Tier*: correctness-only. *Voided by*: nothing in configuration. *(documented, `lib/src/capture/queue/queued_draft.dart` `QueuedDraftState` doc comment)*
- **`outbox-writes-atomic`** (`on-device-data`): outbox records and the issues, session and schema caches are written to a sidecar file and renamed into place (`lib/src/capture/queue/draft_store.dart:87`), so a kill never leaves a truncated record. *Violation symptom*: `wrong-output`. *Tier*: correctness-only. *Voided by*: nothing. *(documented, `lib/src/capture/queue/draft_store.dart` `save` doc comment)*
- **`location-sharing-opt-in-per-connection`** (`gtt-sync-client`): the position is published only when the user turned sharing on for the active connection (off by default, `lib/src/location/location_sharing_preference.dart:21`), only while the app is in the foreground, at most every 2 minutes and only after 50 m of movement (`lib/src/features/location/location_sharing.dart:65`); after a fix the connection and the opt-in are checked again, so no position goes out after opt-out or to another connection (`lib/src/features/location/location_sharing.dart:120`). Threshold: one publish per 2 minutes per connection, except the one sent right after turning sharing on. *Violation symptom*: `x-location-disclosure`. *Tier*: security-critical. *Voided by*: nothing in configuration. *(documented, `lib/src/features/location/location_sharing.dart` `locationSharingProvider` doc comment)*
- **`share-name-basename-only`** (`share-intake`): the file name another app's content provider reports for a shared image is cut to the part after the last `/` and `\` and prefixed with a timestamp under `cache/shared/` (`android/app/src/main/kotlin/org/georeport/MainActivity.kt:84`), so it cannot write outside that folder. *Violation symptom*: `x-path-traversal`. *Tier*: security-critical. *Voided by*: nothing. *(documented, `android/app/src/main/kotlin/org/georeport/MainActivity.kt` `copyToCache` comment)*
- **`forget-connection-clears-local-data`** (`credential-storage`, `on-device-data`): removing a connection revokes its OAuth access token (best effort), deletes its secret, its scope and location choices, its session cache and its issues cache, and a re-authentication that finishes after the removal writes no credentials (`lib/src/connections/connection_manager.dart:232`, `lib/src/connections/connection_manager.dart:251`). *Violation symptom*: `info-leak` (data of a forgotten instance left on the device). *Tier*: security-critical. *Voided by*: nothing in configuration. At the modeled commit the guarantee is not met in three places: the outbox drafts and photos of that connection and its schema cache are not deleted, and a token refresh still in flight during the removal persists its tokens without checking that the connection exists (`lib/src/connections/connection_manager.dart:445`); a report showing any of these routes `VALID` (candidate issues 2 and 14 in the notes). *(documented, `lib/src/issues/issues_cache.dart` `clear` doc comment)*
- **`no-android-cloud-backup`** (`on-device-data`): on Android, cloud backup and device-to-device transfer exclude the root, file, database, shared-preference and external domains, and `android:allowBackup` is false (`android/app/src/main/AndroidManifest.xml:14`). *Violation symptom*: `info-leak` (outbox photos, caches or preferences in a backup). *Tier*: security-critical. *Voided by*: nothing in the app; iOS is not covered (§1.12 `ios-backup-exclusion`). *(documented, `android/app/src/main/res/xml/data_extraction_rules.xml` header comment)*
- **`signing-secrets-only-in-release-job`** (`release-pipeline`): the four signing secrets are referenced only by the Android job of the release workflow, which runs on a `v*.*.*` tag push or a manual dispatch; CI on pull requests runs with `contents: read` and no secrets (`.github/workflows/ci.yml:9`), and the dispatch input reaches the script through the environment, never as script text (the secret values themselves are interpolated into a heredoc, see Q21). *Violation symptom*: `info-leak` (a signing secret readable by a pull-request author). *Tier*: security-critical. *Voided by*: a repository writer (trusted, §1.10) pushing a tag or editing the workflow. Search: `grep -rn "secrets\." .github/workflows`: only `.github/workflows/release.yml` matches. *(documented, `.github/workflows/release.yml` version step comment)*
- **`release-signer-checked`** (`release-pipeline`): the release job reads the signer back out of the APK and fails when the keystore secrets are set but the APK is debug-signed; with no secrets it warns. A tag release publishes only after both build jobs pass; a manual run never publishes. *Violation symptom*: `wrong-output` (a debug-signed release presented as a store build). *Tier*: correctness-only. *Voided by*: removing the secrets, which turns the failure into a warning by design. *(documented, `.github/workflows/release.yml` signer check comment)*

### Worked routing examples

De-identified from the backtest, to show the §1.1 algorithm in use.

| Reported | Sink | Attacker needs | Symptom | Routes to | Licensed by |
| --- | --- | --- | --- | --- | --- |
| The offline session cache file of an API-key connection contains the user's Redmine API key | `ConnectionMetaCache.save` | read access to the app's files, for example through a backup or a rooted device | info-leak | `VALID` | `credentials-in-secure-storage-only` |
| A scanner flags `cleartextTrafficPermitted="true"` in the network security config | Android network config | nothing | cleartext | `KNOWN-NON-FINDING` **(closed)** | `cleartext-for-lan-instances` via `transport-security-enforced` |
| An observer on hotel Wi-Fi reads the API key of a user who connected to an `http://` instance | `X-Redmine-API-Key` header | an on-path position | info-leak | `BY-DESIGN: property-disclaimed` **(closed)** | `transport-security-enforced` |
| An issue description embeds a Markdown image on an attacker's host, which logs who opened the issue | `RichTextBody` | an account on the instance | info-leak | `BY-DESIGN: property-disclaimed` **(escalated)** | `remote-markdown-images-blocked`, absence-based |

Row 4 is the one to read twice. The disclaimer that would close it rests on
the docs being silent, so the silence floor sends it to the maintainer;
Q7 asks whether to keep it disclaimed or to claim the opposite.

## 1.12 Security properties the project does *not* provide

Tier is the worst impact of a report the disclaimer would close. Where a
disclaimer rests on the absence of a statement rather than a stated limit,
the Conditions cell says so; such a disclaimer never closes a
security-critical report on its own (§1.17 silence floor).

| ID | The app does not provide | Conditions / boundary | Tier | False friend? | Provenance |
| --- | --- | --- | --- | --- | --- |
| `transport-security-enforced` | Refusal of `http` instance addresses, or any upgrade of them. Credentials and data go in clear text to an `http` instance. | `connection-onboarding`, `oauth-signin`, `gtt-sync-client`; stated limit: `http` is accepted on purpose for LAN instances and Android allows cleartext | security-critical | no | *(documented, `android/app/src/main/res/xml/network_security_config.xml` header comment)* |
| `user-installed-ca-excluded` | Distrust of certificate authorities the user or a device manager installed. Android release builds trust them. | `gtt-sync-client`, `oauth-signin`; stated limit | security-critical | no | *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)* |
| `certificate-pinning` | Pinning of the instance's certificate or key. | `gtt-sync-client`, `oauth-signin`; absence-based | security-critical | no | *(assumption, Q2)* |
| `server-content-trust` | Protection against a configured instance that serves misleading issues, schemas, styling or account data. Content is checked for shape only. | `gtt-sync-client`, `content-rendering`, `capture-outbox`; absence-based; the styling endpoint is stated to be "optional decoration" | security-critical | no | *(assumption, Q5)* |
| `api-key-confined-across-redirects` | A guarantee that the `X-Redmine-API-Key` header is not sent along a redirect to another origin. Dart's HTTP client drops only standard credential headers on such a redirect. | `gtt-sync-client`; absence-based; open as Q13 | security-critical | no | *(inferred, Q13)* |
| `oauth-callback-authenticity` | Exclusive ownership of the `georeport://` scheme. Any app can register it or open a callback link; PKCE and `state` protect the grant, but a forged link can end a pending sign-in or show attacker-chosen error text, which is read before `state` is checked. | `oauth-signin`; absence-based | security-critical | **yes**: the comment "only redirect URIs with this scheme can ever come back to us" reads like exclusivity, and a custom scheme is not exclusive | *(assumption, Q9)* |
| `refresh-token-revocation` | Revocation of the refresh token, or a retry of a failed revocation. Removing a connection posts the access token to the revoke endpoint once and ignores failures. | `oauth-signin`, `credential-storage`; stated limit | security-critical | no | *(documented, `lib/src/connections/connection_manager.dart` `_revokeBestEffort` doc comment)* |
| `remote-markdown-images-blocked` | Blocking of images named in Markdown issue text. The default image builder loads `http(s)` images from any host without credentials and renders other schemes as local files. | `content-rendering`; absence-based | security-critical | no | *(inferred, Q7)* |
| `exif-stripping` | Removal of EXIF from uploaded photos. GPS, time and camera data are kept on purpose. | `capture-outbox`, `share-intake`; stated | security-critical | no | *(documented, `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)* |
| `share-source-restricted` | A check of where shared images come from. Any app can share; the URI scheme is not checked, so a `file://` URI is read with the app's own permissions; copies under `cache/shared/` are not deleted by the app. | `share-intake`; absence-based | security-critical | no | *(inferred, Q8)* |
| `on-device-encryption` | Encryption of caches, outbox files and preferences beyond the platform's own file protection. | `on-device-data`, `capture-outbox`; stated for the session cache ("None of it is secret"), absence-based for the rest | security-critical | no | *(documented, `lib/src/connections/connection_meta_cache.dart` `ConnectionMetaCache` doc comment)* |
| `ios-backup-exclusion` | Exclusion of the outbox and caches from iOS device backups. | `on-device-data`; absence-based | security-critical | no | *(assumption, Q15)* |
| `response-size-limit` | A limit on the size of responses, SVG icons, Markdown or geometry from the instance. | `connection-onboarding`, `gtt-sync-client`, `content-rendering`; absence-based | correctness-only | no | *(assumption, Q11)* |
| `log-confidentiality` | Silence of release builds in the system log. Error texts and instance addresses are printed. | `gtt-sync-client`, `credential-storage`; absence-based | correctness-only | no | *(assumption, Q17)* |
| `third-party-location-privacy` | Hiding the viewed map area from the basemap provider, or an issue's coordinate from the maps app the user hands it to. | `content-rendering`; stated: the style is a third-party default | security-critical | no | *(documented, `lib/src/map/map_style.dart` `mapStyleUrl` doc comment)* |
| `release-authenticity` | Proof that a downloaded APK came from this repository beyond the Android signing certificate, which is an anchor only for builds the maintainers state are release-signed (v0.1.0 shipped debug-signed, per the release workflow). `SHA256SUMS` is made by the same job, there is no build attestation, the iOS archive is unsigned, and no branch or tag rule protects releases. | `release-pipeline`; stated for the checksums and the iOS archive, absence-based for the rules | security-critical | **yes**: `SHA256SUMS` looks like authenticity and only detects corruption | *(documented, README.md section Releases)* |

Well-known attack classes for this category, each left to the integrator in
one sentence: **interception** of an `http` instance or through an installed
CA (use `https` and keep the device's trust store clean); **phishing**
through a look-alike instance address (enter the address your organisation
gives you); **OAuth code interception** through a second app on the scheme
(PKCE makes a stolen code useless); **intent redirection** through the
share target (share only what you meant to report; the scheme gap is Q8);
**tracking pixels** in issue text (Q7); **HTML or script injection** does
not apply because nothing renders HTML and Markdown links are not opened.

## 1.13 Downstream responsibilities

Three integrators, split by role.

The person using the app:

- **Enter only an instance address you trust, over https.** Every credential
  the app holds goes to that origin, and `http` is only safe on a network
  you control; the app shows no warning for an `http` address *(assumption,
  Q2)*. (`trust-the-instance-address`)
- **Prefer OAuth sign-in and avoid administrator API keys on phones**: an
  API key carries every right of the account, while an OAuth token is capped
  by its scopes *(assumption, Q1)*. (`prefer-oauth-sign-in`)
- **Keep the device locked and encrypted**, and do not install certificate
  authorities you do not trust; the app relies on the platform for its
  sandbox and its trust store *(assumption, Q16)*.
  (`protect-the-device`)
- **Check the location and photos before submitting**: photos keep their
  EXIF, including where and when they were taken *(documented,
  `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)*.
  (`review-before-submit`)
- **Share into Georeport only images you meant to report**; any app can
  offer files to the share target *(inferred, Q8)*.
  (`share-only-intended-images`)
- **Turn location sharing on only for an instance that should see your
  position** *(documented, `lib/src/location/location_sharing_preference.dart`
  `LocationSharingPreference` doc comment)*. (`opt-in-to-location-sharing`)
- **Remove connections and discard outbox drafts before handing the device
  on**; drafts of a removed connection stay on the device today *(assumption,
  Q14)*. (`clean-up-before-handover`)

The organisation that runs the instance:

- **Serve the instance over https and make it answer API requests without
  cross-origin redirects**, so that no credential leaves its origin
  *(inferred, Q13)*. (`no-cross-origin-redirects`)
- **Treat instance text as untrusted where you copy it out of the app**, and
  tell users that images in issue text load from their source host: other
  accounts write subjects, descriptions and names, and the app renders them
  as text *(assumption, Q6)*. (`treat-instance-text-as-untrusted`)
- **Treat photo attachments and shared positions as location data** in the
  instance's retention and access rules *(documented,
  `lib/src/capture/image_shrink.dart` `shrinkForUpload` doc comment)*.
  (`treat-attachments-as-location-data`)

The release maintainer:

- **Keep the Android upload key outside the repository** and its secrets
  only in repository secrets; the keystore and `key.properties` paths are
  ignored by git *(documented, `android/.gitignore` keystore entries)*.
  (`guard-the-signing-key`)
- **Protect `main` and release tags with a repository ruleset**, since a tag
  push builds and publishes signed artifacts *(assumption, Q19)*.
  (`protect-release-refs`)
- **Tell users to check the signing certificate**, not only `SHA256SUMS`,
  when they install an APK from a release, and say which releases are
  release-signed *(assumption, Q20)*.
  (`verify-release-signer`)

## 1.14 Known misuse patterns

- **Connecting to an `http` instance over a public network.** Looks like it
  works the same; it hands the API key or token to anyone on the path.
  Instead: `https` *(documented, `android/app/src/main/res/xml/network_security_config.xml`
  header comment)*.
- **Using an administrator's API key in the app.** Looks like the quickest
  way to see everything; a lost phone or a leaked cache file then exposes an
  administrator account. Instead: OAuth with a normal account *(assumption,
  Q1)*.
- **Installing a debug-signed APK from somewhere other than the release
  page.** Looks like the same app; the debug key is public, so anyone can
  sign a modified build with it. Instead: a release-signed build from the
  release page *(documented, README.md section Releases)*.
- **Trusting `SHA256SUMS` as proof of origin.** Looks like verification; it
  only shows the files match each other. Instead: check the signer
  certificate *(assumption, Q20)*.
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
| `cleartext-for-lan-instances` | `gtt-sync-client` | cleartext | "cleartext traffic permitted" against `network_security_config.xml` | the report shows only the setting, not a path that sends credentials over `http` to an `https` address | `transport-security-enforced` | *(documented, `android/app/src/main/res/xml/network_security_config.xml` header comment)* |
| `user-trust-anchors` | `gtt-sync-client` | improper-certificate-validation | "app trusts user-installed certificates" | the report shows only the `<certificates src="user"/>` anchor and no bypass of system validation | `user-installed-ca-excluded` | *(documented, `android/app/src/main/res/xml/network_security_config.xml` trust-anchor comment)* |
| `debug-signing-fallback` | `release-pipeline` | weak-signing | "release build type falls back to the debug signing config" in `android/app/build.gradle.kts` | the release job ran with the keystore secrets set and the signer check passed, or the build was a tester build without them | `release-signer-checked` | *(documented, `android/app/build.gradle.kts` signing comment)* |
| `dart-math-random-in-pkce` | `oauth-signin` | weak-randomness | "`dart:math` Random used for security values" against `pkce.dart` or `oauth_flow.dart` | the values come from `Random.secure()` | `oauth-pkce-and-state` | *(documented, `lib/src/auth/pkce.dart` `PkcePair` doc comment)* |

## 1.16 Conditions that would change this model

Revise this model when any of these happens:

- a store release (Play Store, App Store, TestFlight) or iOS distribution of
  any kind;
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
- a maintainer ruling that changes a claim, or a new open question added to
  §1.18;
- any inbound report that cannot be routed cleanly to one §1.17 disposition.

Re-bind the model to each release tag; the version binding in §1.1 is the
one triage uses *(assumption, Q22)*.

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

**Closure constraint, all statuses.** Any disposition that closes a report
against the reporter (`OUT-OF-MODEL: *`, `BY-DESIGN: *`,
`KNOWN-NON-FINDING`) must be licensed by a **documented** or **maintainer**
claim.

- An **inferred** licensing claim only escalates, under either policy.
- This model declares the `strict` policy, so an **assumption** also
  escalates only. Under `relaxed` it could provisionally close a
  low-blast-radius route, citing the open question behind it and re-opening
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

Proposed answers first; answer in one batch ("Q3 yes, Q7 no, because ...").
Each answer promotes the tags that cite it to **maintainer** and lands where
the question says.

Wave 1: scope, configuration, side effects, coexistence.

- **Q1**: Is the intended use "field workers of an organisation that runs
  its own GTT-Redmine instance with `redmine_gtt_sync`, installing the app
  from a GitHub Release today and a store later", with the user trusted for
  their own session, the platform trusted for its sandbox and browser, and
  other apps on the device untrusted?
  - Proposed answer: yes. OAuth is the preferred sign-in; an API key is
    supported, and an administrator's key on a phone is a misuse. A person
    with the unlocked device, root malware and the release maintainer are
    out of scope.
  - Lands in: §1.2 roles, §1.3 threats not defended, §1.6 sign-in row,
    §1.10, §1.13 `prefer-oauth-sign-in`, §1.14.
- **Q2**: Are `http` instance addresses and the Android cleartext and
  user-CA settings supported only for instances on a network the user
  controls, and is the absence of an iOS App Transport Security exception
  intended (so `http` instances do not work on iOS)?
  - Proposed answer: yes to both; no certificate pinning is offered,
    because the app connects to whichever instance the user names.
  - Lands in: §1.5 network, §1.6, §1.12 `certificate-pinning`.
- **Q3**: Is the §1.5 side-effects inventory complete for the app's own
  code: no child processes or dynamic code, the listed network destinations
  and file locations, and no other callbacks into app code?
  - Proposed answer: yes, with the caveat that the plugins in §1.9 may do
    more on the app's behalf.
  - Lands in: §1.5, and the N/A matrix rows that cite it.
- **Q4**: There is no `SECURITY.md` in this repository; the organisation's
  default one names an e-mail contact, and private vulnerability reporting
  is enabled here. Should this repository get its own `SECURITY.md` that
  points to private vulnerability reporting and links this model, once this
  wave is answered?
  - Proposed answer: yes; the organisation's shared security workflows stay
    outside the model.
  - Lands in: §1.1 reporting cross-reference, a new `SECURITY.md`.
- **Q5**: Is the configured instance trusted for content (issues, schemas,
  styling, account data) but not trusted to move the user's credentials or
  OAuth grant to another origin, so that content reports route `BY-DESIGN`
  and credential-moving reports route `VALID`?
  - Proposed answer: yes, the split as written in §1.2 and §1.10; the
    instance is the user's own choice and the app is not a browser for
    untrusted sites.
  - Lands in: §1.2, §1.3, §1.7 probe row, §1.10, §1.12
    `server-content-trust`.
- **Q6**: Are other accounts on the same instance (state authors) an
  in-scope adversary whose text the app renders as untrusted plain text or
  Markdown without HTML, and whose content the organisation must also treat
  as untrusted when it copies it out?
  - Proposed answer: yes; the app opens no links from issue text and
    renders no HTML.
  - Lands in: §1.2, §1.4, §1.7, §1.10, §1.13
    `treat-instance-text-as-untrusted`.

Wave 2: inputs and parsers.

- **Q7**: Images named in Markdown issue text are loaded by the Markdown
  package's default image builder, from any host and, for other schemes, as
  local files. Keep this disclaimed, or claim that issue text loads no
  remote content?
  - Proposed answer: keep it disclaimed for now and file a hardening issue
    (a custom image builder that loads only same-origin images through the
    authenticated client); then claim it.
  - Lands in: §1.7, §1.12 `remote-markdown-images-blocked`, §1.13.
- **Q8**: The share target accepts any URI the content resolver can open,
  including `file://` URIs that are read with the app's own permissions, and
  never deletes the copies. Claim that only `content://` URIs are accepted
  and copies are cleaned up, or keep it disclaimed?
  - Proposed answer: claim it after a fix (accept `content://` only, delete
    copies once the capture is saved or discarded); disclaimed until then.
  - Lands in: §1.7, §1.8, §1.12 `share-source-restricted`, §1.13.
- **Q9**: A forged `georeport://oauth/callback` link can end a pending
  sign-in, and its `error_description` is shown before `state` is checked.
  Is that an accepted limit of custom-scheme redirects, with PKCE and
  `state` as the guard?
  - Proposed answer: yes, disclaimed; checking `state` before showing any
    error text is a hardening candidate.
  - Lands in: §1.12 `oauth-callback-authenticity`.
- **Q10**: Photos are uploaded with their EXIF on purpose. Is that the
  stated contract, with the user and the organisation responsible for
  treating attachments as location data?
  - Proposed answer: yes; the location is what the report needs.
  - Lands in: §1.12 `exif-stripping`, §1.13.
- **Q11**: The app sets no size limit on responses, SVG icons, Markdown or
  geometry from the instance; time-outs bound waiting only. Is a large
  response from the configured instance a correctness matter, not a
  vulnerability?
  - Proposed answer: yes, disclaimed as correctness-only, because only the
    trusted instance can send it.
  - Lands in: §1.7 size paragraph, §1.12 `response-size-limit`.
- **Q12**: The offline session cache stores the `/users/current.json`
  payload verbatim, which includes the user's API key for API-key sessions
  on stock Redmine (and for administrators under OAuth). Is
  `credentials-in-secure-storage-only` the intended guarantee, so that this
  is a defect to fix rather than a disclaimer?
  - Proposed answer: yes, a defect; keep only the fields the app uses.
  - Lands in: §1.11 `credentials-in-secure-storage-only`, notes candidate
    issue 1.

Wave 3: network, integrity, data at rest.

- **Q13**: dio follows redirects, and Dart's HTTP client keeps custom
  headers such as `X-Redmine-API-Key` on a redirect to another origin
  (it drops only `Authorization`, cookies and similar). Claim that
  credentials never leave the connection's origin, and fix the client, or
  disclaim it?
  - Proposed answer: claim it and fix it (refuse cross-origin redirects, or
    strip the key); until then the matrix row stays unresolved.
  - Lands in: §1.7 matrix, §1.8, §1.11 or §1.12
    `api-key-confined-across-redirects`, §1.13.
- **Q14**: Removing a connection leaves its outbox drafts and photos and its
  schema cache on the device, and a token refresh in flight during the
  removal can write its secret back. Is `forget-connection-clears-local-data` meant
  to cover them?
  - Proposed answer: yes, a defect; until it is fixed, users should discard
    drafts before removing a connection.
  - Lands in: §1.11, §1.13 `clean-up-before-handover`, notes candidate
    issue 2.
- **Q15**: On iOS the documents directory, where the outbox and caches
  live, is included in device backups unless excluded. Disclaim that, or
  exclude it?
  - Proposed answer: disclaim it until iOS distribution exists; exclude the
    outbox and caches before an App Store release.
  - Lands in: §1.5 backup, §1.12 `ios-backup-exclusion`.
- **Q16**: Are caches, outbox files and preferences protected only by the
  platform sandbox and the device's own encryption, with the user
  responsible for locking the device?
  - Proposed answer: yes, disclaimed; no app-level encryption.
  - Lands in: §1.5 sandbox, §1.12 `on-device-encryption`, §1.13
    `protect-the-device`.
- **Q17**: Release builds print instance addresses, connection labels and
  error texts to the system log through `debugPrint`, and never a
  credential. Is that acceptable?
  - Proposed answer: yes, disclaimed as correctness-only; a credential in a
    log line would be `VALID` under `credentials-in-secure-storage-only`.
  - Lands in: §1.5 system log, §1.8, §1.12 `log-confidentiality`.
- **Q18**: Removing a connection revokes only the access token, once and
  best effort, and relies on the server (Doorkeeper) to make the refresh
  token unusable with it. Is that the intended contract?
  - Proposed answer: yes, disclaimed; the server model owns what a revoked
    access token does to its refresh token.
  - Lands in: §1.12 `refresh-token-revocation`.

Wave 4: release path, supply chain, meta.

- **Q19**: `main` has no branch protection and there is no ruleset for
  `main` or for `v*.*.*` tags (read from the GitHub API on 2026-12-16), so
  any repository writer can push a tag that builds and publishes signed
  artifacts. Are repository writers trusted, and is a ruleset an operator
  setting rather than model content?
  - Proposed answer: yes to both; adding a ruleset that requires pull
    requests on `main` and restricts tag creation is a candidate issue.
  - Lands in: §1.2 roles, §1.10, §1.12 `release-authenticity`, §1.13
    `protect-release-refs`.
- **Q20**: The Android upload key is kept outside the repository (in a
  password manager) and only in repository secrets for CI; `SHA256SUMS` is
  for corruption, not origin; the iOS archive is not distributed. Is that
  the release contract?
  - Proposed answer: yes; users verify the signer certificate, and store
    releases will add store signing on top.
  - Lands in: §1.3, §1.12 `release-authenticity`, §1.13, §1.14.
- **Q21**: The release job writes the signing secrets into
  `key.properties` through an unquoted heredoc, so a secret value containing `$`
  or a backtick would be expanded by the shell. Is that a correctness
  matter for the maintainer, not a vulnerability?
  - Proposed answer: yes; it needs control of the secrets, which only
    repository administrators have. A hardening candidate in the notes.
  - Lands in: §1.7 `release-pipeline` matrix (no change expected) and
    the notes.
- **Q22**: Is the model bound to a commit on `main` and re-run at each
  release tag, at a §1.16 trigger and at a plugin upgrade, with triage
  policy `strict`, and is the `redmine_gtt_sync` model the related model
  for everything the server decides?
  - Proposed answer: yes.
  - Lands in: §1.1, §1.16.
- **Q23**: Are the web target and `tool/live_check.dart` unsupported
  components, so that reports needing them route
  `OUT-OF-MODEL: unsupported-component`?
  - Proposed answer: yes; the web target is for development only.
  - Lands in: §1.3.
- **Q24**: The default basemap is a third-party service that sees every
  viewed map area, and the directions hand-off gives one issue coordinate
  to Apple or Google. Is that an accepted, stated disclosure, with
  `GEOREPORT_MAP_STYLE` as the way to self-host?
  - Proposed answer: yes, disclaimed.
  - Lands in: §1.6, §1.8, §1.12 `third-party-location-privacy`.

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
