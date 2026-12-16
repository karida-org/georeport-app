# Security policy

## Reporting a vulnerability

Please do not report a suspected vulnerability in a public issue or pull
request.

Use GitHub's private vulnerability reporting for this repository: open the
Security tab and choose "Report a vulnerability". If you cannot use it,
send the report by e-mail to <support@karida.info> and start the subject
with "Security".

Please include the app version (or the commit you built), the platform and
its version (Android or iOS), the kind of instance you tested against
(Redmine and redmine_gtt_sync versions), whether you signed in with an API
key or OAuth, and the steps to reproduce. Never include an API key, token
or other credential in the report.

The app is a client of the redmine_gtt_sync server plugin. What a server
accepts, stores or authorizes belongs to that project and its own threat
model; please report it there.

## What the project considers in scope

The threat model at the repository root, [`threat-model.md`](threat-model.md),
is this project's security contract. It lists the components in scope, the
inputs the app treats as untrusted, the protections it claims, and the
protections it deliberately does not provide. It is tied to a specific
commit, and a report is judged against the model for the version it was
found in.

Two machine-readable companions sit beside it: `threat-model.yaml` and
`threat-model.json`. If they ever disagree with the prose, the prose wins.

## How a report is handled

Every report ends up with exactly one of the outcomes below. Section 1.17 of
the model gives the order in which they are checked.

- **A real vulnerability.** The report breaks a protection the model claims
  in section 1.11, for example a credential stored outside the platform
  secure storage, a credential or OAuth grant sent to another origin, or a
  draft or position sent to the wrong instance. If section 1.11 marks a
  protection as not met yet, a report that confirms it is still welcome.
- **A hardening suggestion.** No claimed protection is broken, but the app
  makes a mistake from section 1.14 easy to make. The maintainers decide
  whether to change it.
- **Intended behaviour.** The report is about something the model says the
  app does not protect against (section 1.12), such as `http` instance
  addresses, certificate pinning, or the location data kept in photo EXIF.
  The reply cites the model, and section 1.13 says who is responsible
  instead. A few disclaimers rest on nothing being promised rather
  than on a stated limit (for example very large issue text written by
  another account); a serious report against one of those is passed to the
  maintainers instead of being closed.
- **Outside the project.** The report concerns code or services the model
  places out of scope (section 1.3): the server, the basemap provider, the
  platform, the web build used for development, or development tooling. It
  is forwarded to the right project where possible.
- **A dependency's own bug.** The app uses a library correctly and the
  library fails its own promise (section 1.9). It is forwarded upstream.
- **Outside the assumptions.** The report needs a configuration the model
  marks unsupported (section 1.6), control over something the app trusts
  (section 1.7), or an attacker the model excludes, such as someone holding
  the unlocked device (section 1.10). The reply cites the section.
- **A known false alarm.** The report matches one of the recurring scanner
  findings listed in section 1.15, such as the cleartext setting in the
  Android network configuration.
- **Not covered yet.** The report fits none of the above. The model is
  revised first (section 1.16), and then the report is answered.

The model's header records that the maintainers have accepted it and the
commit it is bound to.
