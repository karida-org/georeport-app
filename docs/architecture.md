# Architecture overview

Georeport is a cross-platform Flutter app that makes GTT-Redmine practical for
people who work in the field. It serves two workflows and hides the complexity
of Redmine's forms, while it respects workflows, permissions and custom fields.

1. **Capture:** someone notices a problem and takes a photo, or shares one from
   another app (Android). The app suggests the location from the photo's EXIF
   data, and a short form creates a Redmine issue.
2. **Field work:** a worker sees the assigned issues as a list and on a map,
   navigates to the site, updates the status as the workflow allows, comments
   with photos and records working time.

Each screen offers the tools needed in that situation and nothing more. Redmine
stays the system of record.

## Server contract

The app is a client of the `redmine_gtt_sync` plugin, which builds on
`redmine_gtt`.

- The public capabilities request drives onboarding and shows which features
  the server offers.
- The project bundle fills the issue list and the map; a change feed keeps them
  up to date.
- The schema of each project drives the forms.
- The editing contract says what the signed-in user may change, so the app does
  not offer edits that the server would refuse.

## Sign-in and connections

- OAuth 2 (authorization code with PKCE) is the default: the user enters only
  the address of the server. An API key is the fallback.
- Credentials are kept in the secure storage of the platform.
- The app can hold connections to several servers. Every issue carries its
  canonical URL, so links stay unambiguous.

## Offline use

- The issue list and map are stored on the device, and a session can start
  without the server. Opening the details of an issue needs a connection.
- New reports go to an outbox. It sends the reports of the active server
  connection when the network is available; reports for other saved servers wait
  until the user switches to them. A report that the server refused stays in
  the outbox until the user retries or discards it.
- Map areas can be saved for offline use.
- Changes to existing issues need a connection.

## Roadmap

What is left is collected in
[issue #150](https://github.com/karida-org/georeport-app/issues/150).
