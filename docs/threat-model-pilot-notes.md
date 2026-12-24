# Threat model: pilot notes

Notes from writing the first draft of [threat-model.md](../threat-model.md)
for this app. They record how the model was made, what did not fit, and the
improvements found on the way. Improvements stay out of the model, which
describes the app as it is; they are listed below as issues to file.

## How it was made

- Plugin: Alpha-Omega `threat-model` 1.2.1 at commit `192fd60`, run
  draft-first from the repository alone, with an unpublished question bank
  extension for hosted services.
- Bound to `main` at `bb26bc2` (2026-10-29).
- Read: all 117 Dart files under `lib/src/` (about 12,200 lines), the
  Android activity, manifest and XML resources, `ios/Runner/Info.plist`,
  both workflows, `pubspec.yaml`, the README and `CONTRIBUTING.md`, the git
  history, and the repository settings from the GitHub API (rulesets,
  branch protection, Actions permissions, secret names, security features).
- Checked outside the repository: what stock Redmine puts in
  `/users/current.json` (its `show.api.rsb` view), how dio joins a path to
  its base URL, and which headers Dart's HTTP client drops on a
  cross-origin redirect.
- Not done: no build, no run on a device. There is no Android SDK or Xcode
  on the machine used, so every claim comes from reading the source.

| Phase | Time (JST, 2026-12-16) |
| --- | --- |
| Setup, recon and surface pass | 15:30 to 16:26 |
| Prose draft | 16:26 to 16:30 |
| Sidecar, JSON, validator, backtest | 16:30 to 16:40 |
| Notes, self-review and fixes | 16:40 to 16:43 |
| Wave 1 answers and Copilot fixes | about 15 minutes |
| Waves 2 to 4, acceptance, second self-review | from about 20:20 |

The YAML sidecar is generated from the prose tables by a short script kept
outside the repository; it maps the words in the prose (kinds, symptoms,
capability ids) through small lookup tables. The JSON export is completed
by a second script that writes the `description` and fixes the
`trust_boundaries` provenance the exporter leaves as `inferred`.

## Question bank sections used

- Hosted service questions, applied to the client of one: the state author
  became Q6, trusted configuration that is also a URL became Q5, and
  repository writers and rulesets became Q19.
- Multi-tenant questions, partly: one app holds connections to unrelated
  instances, so cross-instance isolation (drafts, location, credentials)
  became claimed properties.
- Meta questions: Q22 (binding, policy, related model).
- The plugin's required wave 1: Q1 to Q4.

## Questions the bank lacked

Written in the bank's style, for a future "mobile app" section:

- **Deep links and custom schemes.** Which URL schemes and paths does the
  app register, and does any of them carry a credential or end a flow?
  Proposed answer: list them; treat any app on the device as able to open
  them; a custom scheme is never exclusive.
- **Share targets and intents.** Which intents does the app accept from
  other apps, which URI schemes does it read, and what happens to the
  copies? Proposed answer: accept `content://` only, copy into the cache,
  delete after use.
- **On-device storage.** What is kept outside the platform secure storage,
  and does any of it contain a credential, personal data or location?
  Proposed answer: credentials only in secure storage; caches hold server
  data verbatim and are protected by the sandbox only.
- **Device backup.** Which app data reaches cloud backup or device transfer
  on each platform? Proposed answer: excluded on Android; state the iOS
  position explicitly.
- **Store release path.** Where does the signing key live, who can trigger
  a signed build, and what tells a user that a download is genuine?
  Proposed answer: key outside the repository, signer checked in CI, users
  verify the certificate.
- **Remote content in rendered text.** Does rendering server text fetch
  anything from a third party? Proposed answer: no, or state it.

## What did not fit

- The plugin's dimensions are written for libraries. Recursive topology,
  callback execution and concurrency were mostly "not applicable" here.
  Reference lifecycle worked well for connection removal, revocation and
  outbox files.
- "Configured instance" is both trusted (content) and untrusted (moving
  credentials to another origin). The adversary table needs two rows for
  it, one in scope and one out.
- The app has three integrators: the person using it, the organisation that
  runs the instance, and the release maintainer. §1.13 is split by role.
- The validator's length warning (about 14,000 words against 3 to 8 pages)
  remains. The input table and the 72-row matrix are most of it.
- The JSON exporter, at this plugin version, cuts citations with quotes, so
  README section names are written as "README.md section X". Q4 and Q22
  land in §1.1, which has no JSON field.

## Candidate issues (kept out of the model)

Status on 2026-12-24. The descriptions below are kept as they were written;
they describe the code of the first model.

| Candidate | Status |
|---|---|
| 1 to 7, 10, 11, 14 to 18, 20 to 22 | fixed, with tests where the code can be tested without a device |
| 19 | the draft is checked again right before the create request; a discard after that point cannot be undone, and the app says so |
| 8 | open: iOS backups. Decide before an App Store release (Q15) |
| 9 | open: repository rulesets, a setting for the maintainer (Q19) |
| 12, 13 | accepted limits, disclaimed in the model (Q17, Q18) |

Confirmed by reading the code:

1. **The offline session cache stores the API key.**
   `ConnectionMetaCache.save` writes the `/users/current.json` payload
   verbatim to a plain file. Stock Redmine includes the caller's `api_key`
   there for API-key sessions and for administrators under OAuth (its
   `app/views/users/show.api.rsb`, `master` branch, read 2026-12-16). Keep only
   the fields the app uses. (Model: `credentials-in-secure-storage-only`
   routes `VALID`; Q12.)
2. **Removing a connection leaves its outbox and schema cache.** `remove()`
   clears the secret, preferences, session and issues caches, but not the
   drafts and photos of that connection or its schema cache. (Model:
   `forget-connection-clears-local-data` routes `VALID`; Q14.)
3. **The API-key header follows cross-origin redirects.** dio follows
   redirects by default, and Dart's HTTP client drops only standard
   credential headers on a redirect to another origin, so
   `X-Redmine-API-Key` is sent on. With the Dart SDK of the pinned Flutter
   3.44.7 the `Authorization` header is also kept on a redirect to a
   same-scheme, same-port subdomain of the instance host (newer SDKs keep it
   only for the same origin). Refuse cross-origin redirects, or strip both
   headers when the origin changes. (Model: `credentials-confined-to-instance-origin` routes
   `VALID`; Q13.)
4. **Markdown images load from any host.** The default image builder of the
   Markdown package fetches `http(s)` images and reads other schemes as
   local files. Use a builder that loads only same-origin images through
   the authenticated client. (Q7.)
5. **The share target accepts `file://` URIs.** `MainActivity` opens any URI
   the content resolver accepts, with the app's own permissions. Accept
   `content://` only. (Q8.)
6. **Shared image copies are never deleted.** Files under `cache/shared/`
   stay until the system clears the cache. (Q8.)
7. **The OAuth error is shown before `state` is checked.** A forged
   callback can show its own error text. Check `state` first. (Q9.)
8. **iOS data reaches device backups, and a comment says otherwise about
   uninstall.** The documents directory is not excluded from backup, and the
   `ConnectionStore` comment that nothing is left behind on iOS uninstall is
   likely wrong, because Keychain items can survive an uninstall. (Q15.)
9. **No ruleset protects `main` or release tags.** Any writer can push a
   `v*.*.*` tag that builds and publishes signed artifacts. (Q19.)
10. **Unquoted heredoc in the release job.** Signing secrets are written
    to `key.properties` through an unquoted heredoc, so a `$` or a backtick
    in a value would be expanded. Quote the heredoc or write the values from
    environment variables. (Q21.)
11. **No time-outs on token exchange and refresh.** The Dio used for the
    token endpoint has no connect or receive time-out.
12. **`debugPrint` in release builds.** Instance addresses and error texts
    reach the system log. (Q17.)
13. **Revocation covers the access token only.** Consider also revoking the
    refresh token. (Q18.)

14. **A token refresh can write back a removed connection's secret.** The
    refresh callback persists new tokens without checking that the
    connection still exists. A check before the write would not be enough:
    `remove()` deletes the secret before it updates the state the check
    reads, and a refresh can check before the deletion and write after it.
    Serialize token writes and `remove()` for the same connection (one lock),
    so no token write persists after `remove()` completes. The same
    window affects the re-authentication paths: `remove()` keeps the
    connection in its state until cleanup has finished, so their existence
    check passes during the cleanup. (Model:
    `forget-connection-clears-local-data` routes `VALID`; Q14.)

15. **A draft can reach another instance after a switch mid-pass.**
    `UploadQueue.process` filters drafts by the connection active when the
    pass started, but `_processOne` sends each one with the client active
    now. Check the draft's connection against the client it is about to
    use. (Model: `drafts-bound-to-connection` routes `VALID`.)
16. **A crash after claiming the new issue id can duplicate it.** If the
    app dies between `claimIssue` and removing the draft, the next pass sees
    the draft in `creating`, skips its own issue because the id is claimed,
    and creates it again. Treat a claimed id that matches the draft as the
    draft's own result. (Model: `issue-create-at-most-once`.)

17. **A position can be sent after the app leaves the foreground.**
    `publish` checks the app lifecycle before asking for a fix but not again
    before sending it, so a fix that arrives after the app went to the
    background is still published. Re-check the lifecycle after the await,
    next to the connection and opt-in checks. In the same function the
    client is read after an await that follows the connection check, so a
    switch away and back during that await can send the position through
    the other connection's client; read the client together with the
    connection id after the last await.
    (Model: `location-sharing-opt-in-per-connection` routes `VALID`.)
18. **Release logs print a user name and password typed into the address.**
    The address check accepts `https://user:secret@host`, and the reconnect
    `debugPrint` prints the saved address in full. Reject user-info in the
    address, or strip it before logging.
19. **Discarding a draft does not cancel a submission in flight.** A draft
    discarded while its photos are uploading can still be created on the
    server from the submitter's in-memory copy. Check for the record again
    before creating the issue, or tell the user the discard came too late.
20. **Removal goes on when deleting the issues cache fails.** The error is
    logged and the connection is removed anyway, leaving the cache file.
    Retry, or keep a list of caches still to delete.
21. **An attachment URL with an unusual scheme can send credentials to
    another origin.** `fetchBytes` keeps the path of any URL with a scheme;
    for `x:https://other.example/a.jpg` that path is itself an absolute URL,
    and dio sends it there with the connection's credentials. Accept only
    `http` and `https` URLs on the connection's origin, and relative paths.
22. **A refresh whose save fails keeps the new tokens only in memory.**
    `TokenManager._refresh()` sets the new tokens before it awaits the save,
    so when the save fails, memory and storage disagree and the next start
    uses the stored, older refresh token. Save first, then update memory.

Checked and not an issue:

- PKCE and `state` use `Random.secure()`.
- Advertised OAuth endpoints on another origin are replaced by the derived
  ones.
- The signing secrets are not available to pull-request CI.

## Questions asked and their answers

The maintainer answered in two batches on 2026-12-16: wave 1 first, then
waves 2 to 4, accepting every proposed answer as written. For Q4 they added
that e-mail is the alternative channel next to GitHub private vulnerability
reporting; `SECURITY.md` follows that. Q12, Q13 and Q14 are defects the
model now claims against (the code does not meet them yet); Q7 and Q8 stay
disclaimed until they are fixed. Q13 created the claimed property
`credentials-confined-to-instance-origin`, which replaced the disclaimer
`api-key-confined-across-redirects`. Every tag that cited a question is now
*(maintainer, 2026-12)*, and the model is accepted.

Wave 1: scope, configuration, side effects, coexistence.

- **Q1**: Is the intended use "field workers of an organisation that runs
  its own GTT-Redmine instance with `redmine_gtt_sync`, installing the app
  from a GitHub Release today and a store later", with the user trusted for
  their own session, the platform trusted for its sandbox and browser, and
  other apps on the device untrusted?
  - Proposed answer (accepted): yes. OAuth is the preferred sign-in; an API key is
    supported, and an administrator's key on a phone is a misuse. A person
    with the unlocked device, root malware and the release maintainer are
    out of scope.
  - Lands in: §1.2 roles, §1.3 threats not defended, §1.6 sign-in row,
    §1.10, §1.13 `prefer-oauth-sign-in`, §1.14.
- **Q2**: Are `http` instance addresses and the Android cleartext and
  user-CA settings supported only for instances on a network the user
  controls, and is the absence of an iOS App Transport Security exception
  intended (so `http` instances do not work on iOS)?
  - Proposed answer (accepted): yes to both; no certificate pinning is offered,
    because the app connects to whichever instance the user names.
  - Lands in: §1.5 network, §1.6, §1.12 `certificate-pinning`.
- **Q3**: Is the §1.5 side-effects inventory complete for the app's own
  code: no child processes or dynamic code, the listed network destinations
  and file locations, and no other callbacks into app code?
  - Proposed answer (accepted): yes, with the caveat that the plugins in §1.9 may do
    more on the app's behalf.
  - Lands in: §1.5, and the N/A matrix rows that cite it.
- **Q4**: There is no `SECURITY.md` in this repository; the organisation's
  default one names an e-mail contact, and private vulnerability reporting
  is enabled here. Should this repository get its own `SECURITY.md` that
  points to private vulnerability reporting and links this model, once this
  wave is answered?
  - Proposed answer (accepted): yes; the organisation's shared security workflows stay
    outside the model.
  - Lands in: §1.1 reporting cross-reference, a new `SECURITY.md`.
- **Q5**: Is the configured instance trusted for content (issues, schemas,
  styling, account data) but not trusted to move the user's credentials or
  OAuth grant to another origin, so that content reports route `BY-DESIGN`
  and credential-moving reports route `VALID`?
  - Proposed answer (accepted): yes, the split as written in §1.2 and §1.10; the
    instance is the user's own choice and the app is not a browser for
    untrusted sites.
  - Lands in: §1.2, §1.3, §1.7 probe row, §1.10, §1.12
    `server-content-trust`.
- **Q6**: Are other accounts on the same instance (state authors) an
  in-scope adversary whose text the app renders as untrusted plain text or
  Markdown without HTML, and whose content the organisation must also treat
  as untrusted when it copies it out?
  - Proposed answer (accepted): yes; the app opens no links from issue text and
    renders no HTML.
  - Lands in: §1.2, §1.4, §1.7, §1.10, §1.13
    `treat-instance-text-as-untrusted`.

Wave 2: inputs and parsers.

- **Q7**: Images named in Markdown issue text are loaded by the Markdown
  package's default image builder, from any host and, for other schemes, as
  local files. Keep this disclaimed, or claim that issue text loads no
  remote content?
  - Proposed answer (accepted): keep it disclaimed for now and file a hardening issue
    (a custom image builder that loads only same-origin images through the
    authenticated client); then claim it.
  - Lands in: §1.7, §1.12 `remote-markdown-images-blocked`, §1.13.
- **Q8**: The share target accepts any URI the content resolver can open,
  including `file://` URIs that are read with the app's own permissions, and
  never deletes the copies. Claim that only `content://` URIs are accepted
  and copies are cleaned up, or keep it disclaimed?
  - Proposed answer (accepted): claim it after a fix (accept `content://` only, delete
    copies once the capture is saved or discarded); disclaimed until then.
  - Lands in: §1.7, §1.8, §1.12 `share-source-restricted`, §1.13.
- **Q9**: A forged `georeport://oauth/callback` link can end a pending
  sign-in, and its `error_description` is shown before `state` is checked.
  Is that an accepted limit of custom-scheme redirects, with PKCE and
  `state` as the guard?
  - Proposed answer (accepted): yes, disclaimed; checking `state` before showing any
    error text is a hardening candidate.
  - Lands in: §1.12 `oauth-callback-authenticity`.
- **Q10**: Photos are uploaded with their EXIF on purpose. Is that the
  stated contract, with the user and the organisation responsible for
  treating attachments as location data?
  - Proposed answer (accepted): yes; the location is what the report needs.
  - Lands in: §1.12 `exif-stripping`, §1.13.
- **Q11**: The app sets no size limit on responses; time-outs bound
  waiting only. Two cases differ: a large response the instance itself
  builds (styling, SVG icons, schema), and large issue text or geometry
  that another account wrote and the app renders. Is the first a
  correctness matter, and the second an accepted limit that the instance's
  own size limits bound?
  - Proposed answer (accepted): yes to both: `response-size-limit` is correctness-only
    because only the trusted instance controls it; `author-content-size-limit`
    stays disclaimed but security-critical, so a report of a crash from
    author-written content is escalated, not closed.
  - Lands in: §1.7 size paragraph and matrix, §1.12 `response-size-limit`
    and `author-content-size-limit`.
- **Q12**: The offline session cache stores the `/users/current.json`
  payload verbatim, which includes the user's API key for API-key sessions
  on stock Redmine (and for administrators under OAuth). Is
  `credentials-in-secure-storage-only` the intended guarantee, so that this
  is a defect to fix rather than a disclaimer?
  - Proposed answer (accepted): yes, a defect; keep only the fields the app uses.
  - Lands in: §1.11 `credentials-in-secure-storage-only`, notes candidate
    issue 1.

Wave 3: network, integrity, data at rest.

- **Q13**: dio follows redirects, and Dart's HTTP client keeps custom
  headers such as `X-Redmine-API-Key` on a redirect to another origin
  (it drops only `Authorization`, cookies and similar). Claim that
  credentials never leave the connection's origin, and fix the client, or
  disclaim it?
  - Proposed answer (accepted): claim it and fix it (refuse cross-origin redirects, or
    strip the key); until then the matrix row stays unresolved.
  - Lands in: §1.7 matrix, §1.8, §1.11 or §1.12
    `api-key-confined-across-redirects`, §1.13.
- **Q14**: Removing a connection leaves its outbox drafts and photos and its
  schema cache on the device, and a token refresh in flight during the
  removal can write its secret back. Is `forget-connection-clears-local-data` meant
  to cover them?
  - Proposed answer (accepted): yes, a defect; until it is fixed, users should discard
    drafts before removing a connection.
  - Lands in: §1.11, §1.13 `clean-up-before-handover`, notes candidate
    issue 2.
- **Q15**: On iOS the documents directory, where the outbox and caches
  live, is included in device backups unless excluded. Disclaim that, or
  exclude it?
  - Proposed answer (accepted): disclaim it until iOS distribution exists; exclude the
    outbox and caches before an App Store release.
  - Lands in: §1.5 backup, §1.12 `ios-backup-exclusion`.
- **Q16**: Are caches, outbox files and preferences protected only by the
  platform sandbox and the device's own encryption, with the user
  responsible for locking the device?
  - Proposed answer (accepted): yes, disclaimed; no app-level encryption.
  - Lands in: §1.5 sandbox, §1.12 `on-device-encryption`, §1.13
    `protect-the-device`.
- **Q17**: Release builds print instance addresses, connection labels and
  error texts to the system log through `debugPrint`, and never a
  credential. Is that acceptable?
  - Proposed answer (accepted): yes, disclaimed as correctness-only; a credential in a
    log line would be `VALID` under `credentials-in-secure-storage-only`.
  - Lands in: §1.5 system log, §1.8, §1.12 `log-confidentiality`.
- **Q18**: Removing a connection revokes only the access token, once and
  best effort, and relies on the server (Doorkeeper) to make the refresh
  token unusable with it. Is that the intended contract?
  - Proposed answer (accepted): yes, disclaimed; the server model owns what a revoked
    access token does to its refresh token.
  - Lands in: §1.12 `refresh-token-revocation`.

Wave 4: release path, supply chain, meta.

- **Q19**: `main` has no branch protection and there is no ruleset for
  `main` or for `v*.*.*` tags (read from the GitHub API on 2026-12-16), so
  any repository writer can push a tag that builds and publishes signed
  artifacts. Are repository writers trusted, and is a ruleset an operator
  setting rather than model content?
  - Proposed answer (accepted): yes to both; adding a ruleset that requires pull
    requests on `main` and restricts tag creation is a candidate issue.
  - Lands in: §1.2 roles, §1.10, §1.12 `release-authenticity`, §1.13
    `protect-release-refs`.
- **Q20**: The Android upload key is kept outside the repository (in a
  password manager) and only in repository secrets for CI; `SHA256SUMS` is
  for corruption, not origin; the iOS archive is not distributed. Is that
  the release contract?
  - Proposed answer (accepted): yes; users verify the signer certificate, and store
    releases will add store signing on top.
  - Lands in: §1.3, §1.12 `release-authenticity`, §1.13, §1.14.
- **Q21**: The release job writes the signing secrets into
  `key.properties` through an unquoted heredoc, so a secret value containing `$`
  or a backtick would be expanded by the shell. Is that a correctness
  matter for the maintainer, not a vulnerability?
  - Proposed answer (accepted): yes; it needs control of the secrets, which only
    repository administrators have. A hardening candidate in the notes.
  - Lands in: §1.7 `release-pipeline` matrix (no change expected) and
    the notes.
- **Q22**: Is the model bound to a commit on `main` and re-run at each
  release tag, at a §1.16 trigger and at a plugin upgrade, with triage
  policy `strict`, and is the `redmine_gtt_sync` model the related model
  for everything the server decides?
  - Proposed answer (accepted): yes.
  - Lands in: §1.1, §1.16.
- **Q23**: Are the web target and `tool/live_check.dart` unsupported
  components, so that reports needing them route
  `OUT-OF-MODEL: unsupported-component`?
  - Proposed answer (accepted): yes; the web target is for development only.
  - Lands in: §1.3.
- **Q24**: The default basemap is a third-party service that sees every
  viewed map area, and the directions hand-off gives one issue coordinate
  to Apple or Google. Is that an accepted, stated disclosure, with
  `GEOREPORT_MAP_STYLE` as the way to self-host?
  - Proposed answer (accepted): yes, disclaimed.
  - Lands in: §1.6, §1.8, §1.12 `third-party-location-privacy`.

## Copilot review

Copilot reviewed the first commit and raised seven points. All were right
and are fixed in the model or the generators:

- two claimed properties (`drafts-bound-to-connection`,
  `issue-create-at-most-once`) had gaps in the code, now recorded as not
  met and as candidate issues 15 and 16;
- location sharing also publishes, outside the rate limit, each time a
  connection becomes active; the threshold now says so;
- a worked example named root access as what the attacker needs, which
  §1.10 excludes; the example now shows the property breach itself;
- size limits: issue text and geometry come from state authors, not only
  from the trusted instance, so Q11 and §1.12 now separate
  `response-size-limit` (correctness-only) from
  `author-content-size-limit` (security-critical);
- the YAML generator kept only the first line of multi-line §1.4 bullets,
  and the JSON exporter put positive §1.5 statements under `does_not`;
  both are fixed in the scripts.

## Backtest

26 items, 4 real (fix commits `85621b1`, `38c990b`, `729eac0` and issue
#93) and 22 synthesized. The first run routed 22 items against the draft.
After the answers it was re-run on the changed areas: the seven items that
had escalated on assumptions now close on maintainer answers, and four
items were added for redirects, author-written content size and the two
gaps Copilot found. The routing table is in the ignored `.threat-model/`
folder; the aggregate figures are in §1.1. No item covers recursive
topology.

## Self-review

A fresh subagent on a different model (Claude Sonnet) reviewed the model and
these notes against the source, report-only. It found no blocking problem
and eight corrections, all applied:

- the attachment cache timing (two minutes from the fetch, not from last
  use);
- the citation for "no credentials for a removed connection" pointed at the
  wrong line and reached less far than the claim; the token refresh path is
  not guarded, now a third gap of `forget-connection-clears-local-data` and
  candidate issue 14;
- "`http` only on a trusted network" was cited to a comment that does not
  say so; it is now an assumption under Q2, and the model notes that the
  app shows no warning for `http`;
- the location rate limit was cited to the wrong file;
- the Android backup rules list five domains, not "every domain";
- the signing certificate is an authenticity anchor only for builds stated
  to be release-signed (v0.1.0 shipped debug-signed);
- the secrets interpolation in the release job is now mentioned next to the
  property about workflow inputs;
- the name of the unpublished question bank and its question numbers were
  removed from the public files.

It also suggested pinning the Redmine version behind the `api_key` claim;
the claim now names the file and branch read and the date.

## Second self-review

After the answers were applied, a second fresh subagent (Claude Sonnet)
reviewed the final diff, report-only. No blocking problem; seven
corrections, all applied: the provenance legend and two §1.16/§1.17
sentences still pointed at §1.18; a plugin upgrade was missing from the
§1.16 triggers (Q22); the backtest note miscounted the synthesized `VALID`
items; the `dio` row in §1.9 could have routed the API-key redirect gap to
a dependency instead of `VALID`; and `issue-create-at-most-once` cited the
wrong line and overstated "never" (the claimed-id list keeps 200 ids).
`SECURITY.md` now asks reporters not to include credentials.

## Copilot review of the accepted model

Copilot reviewed the accepted head and raised four points, all checked
against the code, the SDK and the docs:

- the JSON export bound the model to the commit it was generated at instead
  of the modeled commit `bb26bc2`; the export script now passes the modeled
  commit;
- **a correction to the premise of the Q2 answer**: App Transport Security
  does not apply to the Dart sockets the app uses through dio, so `http`
  instances work on iOS too and nothing on iOS stops cleartext. The answer's
  substance stands (`http` is supported only on a network the user
  controls); §1.5 and `transport-security-enforced` now say iOS as well;
- at the pinned Flutter 3.44.7, Dart keeps `Authorization` on a redirect to
  a same-scheme, same-port subdomain, so the bearer token is also not fully
  confined; a different port drops it (this part of the comment did not
  hold for the pinned SDK). Recorded under
  `credentials-confined-to-instance-origin` and candidate issue 3; the §1.9
  `dio` row now states the contract as documented;
- the foreground-only condition of location sharing is not re-checked
  before the send; recorded as not met and as candidate issue 17.

Copilot's next review raised two more points, both right and fixed: the
debug-signing misuse said the debug key is public, while a debug build is
signed with a keystore generated on the machine that built it (the point is
that it carries no trusted release identity); and the YAML dependency entry
for dio still claimed blanket `Authorization` stripping, because the
generator had it hard-coded. It now states the same contract as §1.9.

## CodeRabbit review

CodeRabbit reviewed the accepted model and raised 17 points. All were
checked against the code; all but one led to a change (the dependency entry
for dio had already been fixed in the next commit):

- new gaps in claimed properties, recorded as not met and as candidate
  issues: the refresh/removal race needs serialization, not a check
  (issue 14); a connection switch during a location publish (issue 17);
  user-info in an address reaches the release log (issue 18); a discard
  does not cancel an in-flight submission (issue 19); removal goes on when
  the issues cache cannot be deleted (issue 20);
- the YAML and JSON now carry the "not met" exceptions in the conditions of
  the claimed properties, and the output records and §1.4, §1.5, §1.7,
  §1.8 and §1.13 statements no longer read as unconditional;
- §1.17 now states that a disclaimer never covers what §1.11 claims, so a
  credential in a plain cache cannot be closed through `on-device-encryption`;
- matrix rows that pointed at properties not about that behaviour are now
  "not applicable" or point at a disclaimer that names it;
- the user duties in §1.13 no longer claim to enforce controls they do not
  enforce, and the hand-over duty now says to discard each connection's
  drafts while it is active, before removing it;
- the host side effects no longer list the release pipeline, which does
  run other programs;
- `SECURITY.md` says that some disclaimed reports are escalated rather
  than closed.

Copilot's review of the CodeRabbit fixes raised four more points, all
confirmed in the code and recorded: the five-minute OAuth bound covers only
the callback wait, not the token exchange; an unusual-scheme attachment URL
can reach another origin without a redirect (candidate issue 21); the
re-authentication guard has the same removal window as the refresh path
(issue 14); and the YAML side-effect record for the system log still said
"no credential", which now matches §1.5.

The next Copilot round raised four more points, all confirmed: a stale
"not an issue" entry contradicted candidate issue 21 and is removed; the
identity check before saving applies to API keys only, since OAuth tokens
are saved before the optional current-user lookup; a refresh whose save
fails keeps the new tokens in memory (candidate issue 22); and the §1.8
summary of structural invariants now carries the §1.11 exceptions. A
sweep afterwards qualified seven contract-matrix rows and the credential
output record in the same way, so no statement outside §1.11 presents a
property with a recorded exception as unconditional.

Copilot then noted that the offline resume is not read-only: it keeps the
authenticated client, and the outbox sends queued drafts once the instance
is reachable again. That is intended behaviour, so the matrix row was
corrected and no candidate issue was added.

## Correction of 2026-12-24

The model was compared with the code again after the fixes. No answer of the
maintainer changed; what changed is what the code does:

- the "not met" exceptions of `credentials-in-secure-storage-only`,
  `credentials-confined-to-instance-origin`, `authenticated-fetch-same-origin`,
  `drafts-bound-to-connection`, `issue-create-at-most-once`,
  `location-sharing-opt-in-per-connection` and
  `forget-connection-clears-local-data` are gone, because the gaps are closed;
- as the answers to Q7 and Q8 said, two disclaimers became claims after their
  fixes: `issue-images-from-instance-only` and `share-source-restricted`. The
  size of shared images stays disclaimed, as `share-size-limit`;
- `clean-up-before-handover` asks only for removing every connection, since a
  removal now takes the drafts along.

Two limits are now stated in the model: a lost answer to a create request is
recognized by project, subject and time, since the server offers no key for
it; and what removals by earlier versions left on a device is not cleaned up.

The fixes had their own review by fresh subagents, report-only. It found that
the first version deleted no photo copies on Android, because they are not in
the system's temporary folder there, and that a wrong device clock could still
hide a created issue from the check. Both are fixed.
