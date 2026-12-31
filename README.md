# SpaceEye for Mac and iPhone

Live satellite imagery of the Earth as your Mac's desktop wallpaper, and in widgets on your
iPhone.

![SpaceEye on a Mac desktop: a live view of the continental US as the wallpaper, with the app's window open under its menu bar icon](docs/screenshot.jpg)

SpaceEye lives in the menu bar. Pick a view of the Earth, and it keeps your desktop up to date
with the latest image from geostationary weather satellites, every 15 to 20 minutes.

This repository holds the native apps, written in Swift: the Mac app, which is the SpaceEye on
the Mac App Store, and the iPhone app, which is in the folder [`ios`](ios) with
[a README of its own](ios/README.md). The rest of this page is about the Mac app. The original
SpaceEye, which also runs on Windows, is at
[KYDronePilot/SpaceEye](https://github.com/KYDronePilot/SpaceEye).

## Install

- **Mac App Store**: [SpaceEye on the Mac App Store](https://apps.apple.com/app/id1539851747?platform=mac).
  Updates arrive through the store.
- **Direct download**: zips for Apple Silicon and for Intel Macs are attached to each of the
  [releases](https://github.com/KYDronePilot/SpaceEye-Swift/releases). They are signed and
  notarized, and do not update themselves.

SpaceEye needs macOS 12 (Monterey) or later.

## Features

- Views of the Earth from five weather satellites: GOES-East, GOES-West, Himawari-9, Meteosat-12
  and Meteosat-9
- Full disk views of the whole planet, and views of regions such as the continental US, Europe
  and the tropical Atlantic
- Custom views: crop any full disk view to the part of the Earth you want
- Images up to 7,200 pixels wide, chosen to suit each display
- A choice of how much of the screen a full disk view fills, always clear of the menu bar and
  Dock
- On every display and desktop (Space), or only on the ones you choose
- Backup mode: when a live image isn't available, one from the same time on an earlier day is
  shown instead
- Start at login, light and dark themes
- In English and Simplified Chinese

## Development

Xcode 26 or later is needed (the app icon is an Icon Composer document).

Open `SpaceEyePlus.xcodeproj` and run the `SpaceEyePlus` scheme. The project, its targets and its
folders still carry the app's former name, SpaceEye+.

| Folder | What is in it |
| --- | --- |
| `SpaceEyePlus/Model` | Logic that doesn't depend on the system, covered by unit tests |
| `SpaceEyePlus/Services` | Settings, downloads, composing and setting wallpapers, the app model |
| `SpaceEyePlus/Views` | The SwiftUI pages of the window |
| `SpaceEyePlusLauncher` | Helper that starts SpaceEye at login |
| `SpaceEyePlusTests` | Unit tests |
| `ios` | The iPhone app, an Xcode project of its own |

### Run the unit tests

```bash
xcodebuild test \
  -project SpaceEyePlus.xcodeproj \
  -scheme SpaceEyePlus \
  -destination "platform=macOS" \
  -only-testing:SpaceEyePlusTests \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
```

### Try a build next to an installed SpaceEye

A build made as below has a bundle identifier of its own, so it keeps its settings and files
apart from those of the SpaceEye you have installed. It is signed ad hoc, which needs no
developer account.

```bash
xcodebuild build \
  -project SpaceEyePlus.xcodeproj \
  -scheme SpaceEyePlus \
  -configuration Debug \
  -derivedDataPath build/dev \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  PRODUCT_BUNDLE_IDENTIFIER=com.kydronepilot.spaceeye.dev

open build/dev/Build/Products/Debug/SpaceEye.app
```

### Build the zips

```bash
scripts/build-release.sh arm64    # dist/SpaceEye-<version>-mac-apple-silicon.zip
scripts/build-release.sh x86_64   # dist/SpaceEye-<version>-mac-intel.zip
```

Without a certificate, the app is signed ad hoc: enough to try it on the Mac that built it. The
comment at the top of the script says how to sign and notarize.

## Releases

The [Build workflow](.github/workflows/build.yml) tests the app and builds both zips for every
push and pull request that changes more than the iPhone app. Builds of `main` and of version
tags are signed with the Developer ID certificate and notarized.

To release a version:

1. Set `MARKETING_VERSION` (and raise `CURRENT_PROJECT_VERSION`) in the Xcode project.
2. Push a tag with the version, such as `v3.0.0`.
3. The workflow drafts a GitHub release with the zips attached. Look over its notes, then
   publish it.

The secrets the workflow needs are listed at the top of the workflow file.

## Acknowledgements

Special thanks to [NOAA STAR](https://www.star.nesdis.noaa.gov/star/index.php) and the
[Regional and Mesoscale Meteorology Branch (RAMMB)](http://rammb.cira.colostate.edu) of
NOAA/NESDIS (located at Colorado State University) for providing the satellite imagery.

Contains modified [EUMETSAT](https://www.eumetsat.int) Meteosat data 2026.

## Issues

If you find a bug or have a feature request, please create an issue on the
[SpaceEye issues page](https://github.com/KYDronePilot/SpaceEye/issues).

## License

SpaceEye is released under the [MIT License](LICENSE).
