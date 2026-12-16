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
| Notes, self-review and fixes | from 16:40 |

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
   `X-Redmine-API-Key` is sent on. Refuse cross-origin redirects or strip
   the header. (Q13.)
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
    connection still exists, unlike the re-authentication paths. Check
    before writing, as those paths do. (Model:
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

Checked and not an issue:

- PKCE and `state` use `Random.secure()`.
- Authenticated attachment fetches cannot be pointed at another origin by
  the URL the server names: `fetchBytes` keeps only the path.
- Advertised OAuth endpoints on another origin are replaced by the derived
  ones.
- The signing secrets are not available to pull-request CI.

## Answers

Wave 1 (Q1 to Q6) was answered on 2026-12-16 with the proposed answers.
For Q4 the maintainer added the detail that e-mail is the alternative
channel next to GitHub private vulnerability reporting; `SECURITY.md`
follows that. Tags citing Q1 to Q6 are now *(maintainer, 2026-12)*.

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

22 items, 4 real (fix commits `85621b1`, `38c990b`, `729eac0` and issue
#93) and 18 synthesized. The routing table is in the ignored
`.threat-model/` folder; the aggregate figures are in §1.1. No item covered
recursive topology or resource complexity: there is no history there, and
the size disclaimers are correctness-only.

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
