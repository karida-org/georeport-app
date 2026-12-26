# Georeport brand assets

The logo is a hill drawn as contours, with a coral spot near its top: the
place of a report.

| Where | What |
|---|---|
| `assets/brand/` | symbol and name as SVG, bundled with the app |
| `lib/src/brand/` | colors, and the contour artwork as code |
| `lib/src/theme.dart` | the light and dark theme |
| `brand/icons/` | sources of the launcher icons and the start screen |

## Regenerating icons and the start screen

Both generators read their configuration from `pubspec.yaml`:

```bash
flutter pub get
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

They also change things they should not. Check the diff and undo these:

- `ios/Runner.xcodeproj/project.pbxproj`: the build setting
  `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` must stay
  `YES`.
- `ios/Runner/Info.plist`: only the indentation changes.
- `web/index.html`: a second `viewport` tag that stops people from zooming.

The images in `web/icons/`, `app-icon-play-512.png` (the icon of the Play Store
listing) and the notification icon (`drawable/ic_notification.xml`) do not come
from the generators.

## The start screen

The system shows only the coral spot on dark green, the same in both themes.
`StartScreen` begins with the same picture and lets the contours grow from the
spot. The finished picture stays for a moment; a tap skips it. If the size of the spot in `splash-spot.png` changes, change
`_systemSpotRadius` in `lib/src/brand/contours.dart` as well.

## Usage rules

- Coral means "a report". Apart from the contour artwork, use it only for the
  Report button and for the place of a report. Errors have their own red.
- Buttons, links and selected items are green in the light theme and lime in
  the dark theme.
- `symbol-small.svg` is a simpler drawing for up to about 30 pixels. For larger
  sizes start from `brand/icons/app-icon-ios-1024.png`.
- Do not write the name in a font; use the wordmark files. They are drawn from
  M PLUS Rounded 1c (SIL OFL) and converted to outlines, so the app does not
  bundle that font.
- `wordmark-ja*.svg` has ジオレポート below the name. `Wordmark` uses it in
  Japanese where there is room (`withKatakana`). The app bar and other small
  places show the name alone.
- Text in the app is IBM Plex Sans with IBM Plex Sans JP as the fallback (both
  SIL OFL, bundled under `fonts/` with the license).
