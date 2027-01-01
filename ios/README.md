# SpaceEye for iPhone

Live satellite imagery of the Earth on your iPhone's Home Screen and Lock Screen.

![SpaceEye on an iPhone: the gallery of views in the app, and the widget in its three Home Screen sizes showing the tropical Atlantic](docs/screenshot.jpg)

Pick a view of the Earth in the app, add the widget, and it keeps itself up to date with the
latest image from geostationary weather satellites, every 15 to 20 minutes.

This folder holds the iPhone app. [SpaceEye for Mac](../README.md), which sets the same images as
the desktop wallpaper, is in the rest of this repository, and the original SpaceEye, which also
runs on Windows, is at [KYDronePilot/SpaceEye](https://github.com/KYDronePilot/SpaceEye).

Get it from the App Store:
[SpaceEye for iPhone](https://apps.apple.com/app/id1539851747?platform=iphone). It needs iOS 17 or
later.

## Features

- Views of the Earth from five weather satellites: GOES-East, GOES-West, Himawari-9, Meteosat-12
  and Meteosat-9
- Full disk views of the whole planet, and views of regions such as the continental US, Europe
  and the tropical Atlantic
- Views of your own: crop any full disk view to the part of the Earth you want on your widgets
- The first view is the satellite nearest to you, going by your time zone
- A widget in three Home Screen sizes, and two for the Lock Screen. It also shows in StandBy
- Widgets follow the view chosen in the app, or each can be set to a view of its own
- An optional caption with the name of the view and the time the image was taken
- Backup images are marked as such: when a live image isn't available, the server sends one from the
  same time on an earlier day
- The gallery looks like the Mac app's: tabs for all views, full disks, regions and your own, and a
  bar that says how the view on your widgets is doing and when to expect its next image
- The latest image of every view in the app, to zoom in on
- Touch and hold a view in the list for a larger picture, and to put it on the widgets, or to edit
  or delete one of your own
- A guide to adding the widget, with a mockup of every step as it looks on the version of iOS
  that is installed
- In English and Simplified Chinese
- No account. No access to your photos and no notifications, unless you turn on Photos album
  mode

## Why widgets

iOS has no way for an app to set the wallpaper. This app started out, under the name EarthWatch,
with the one workaround there is: saving every new image to an album in the photo library, and
pointing a Photo Shuffle Lock Screen at that album. It works, but it has two problems that can't
be fixed from inside an app:

- iOS doesn't let an app delete or replace a photo without asking the person each time, so every
  update leaves a photo behind in the library.
- The app only gets to add an image when iOS chooses to run it in the background.

A widget has neither problem. It downloads the image itself when iOS reloads it, and nothing is
left behind. So the widget is now what SpaceEye for iPhone is, and the album is kept as
**Photos album mode**, a legacy option in Settings that is off unless turned on. Someone who set
up their Lock Screen with EarthWatch can turn it on and carry on: SpaceEye uses EarthWatch's
albums if they are there.

## How the widget stays up to date

- The widget extension downloads the image for its view when WidgetKit asks it for a timeline,
  and asks to be reloaded shortly after the next image is due. WidgetKit allows a widget a few
  dozen reloads a day and decides when they happen, so an image can be somewhat behind.
- The image is chosen for the size of the widget, and is asked for with the `ETag` of the one
  already there, so an image that hasn't changed isn't downloaded again.
- If an image can't be downloaded, it is tried once more a second later. After that the widget asks to
  be reloaded in 5 minutes instead of 15, twice in a row at most, to not use up its reloads.
- A custom view is cropped from an image just large enough for the part that is shown. A widget shows
  the region grown to its own shape, so that all of the region is seen.
- Images are kept in the app group container, which the app and the widget share: several widgets
  on the same view, and the app, download an image once.
- In Low Data Mode a widget keeps the image it has.
- iOS stops a widget that uses more than 30 MB of memory, which one of these images read whole
  would do. So an image is read a band of rows at a time, straight into a copy at the size it
  is shown at.

The satellites, their views and the addresses of the images come from the same satellite config
the Mac app reads. A copy ships with the app for before the first download.

## Development

Xcode 26 or later is needed (the app icon is an Icon Composer document).

Open `SpaceEye.xcodeproj` and run the `SpaceEye` scheme. To run on a device, set your own team
and bundle identifiers on both targets, and your own app group in the two `.entitlements` files
and in `Shared/AppGroup.swift`.

| Folder | What is in it |
| --- | --- |
| `SpaceEye` | The app: the gallery of views, the page of a view, the widget guide and Settings |
| `SpaceEye/Views/CustomView` | The page for making a custom view |
| `SpaceEye/Views/WidgetGuide` | The widget guide: its steps for each version of iOS, and the mockups |
| `SpaceEye/Legacy` | Photos album mode |
| `SpaceEyeWidget` | The widget extension: the widget, its timeline, and what can be chosen for it |
| `Shared` | What both are built with: the satellite config, custom views, downloading and reading images |
| `SpaceEyeTests` | Unit tests |

To run the unit tests, choose Product > Test in Xcode, or:

```bash
xcodebuild test \
  -project SpaceEye.xcodeproj \
  -scheme SpaceEye \
  -destination "platform=iOS Simulator,name=iPhone 17"
```

The text of the app is in string catalogs: `Localizable.xcstrings` in `SpaceEye` and in
`SpaceEyeWidget`, and `Shared/Shared.xcstrings`, which also has the names of the views. A view
that is new in the satellite config shows its English name until it is added there. The guide uses
the words iOS itself uses for its buttons in each language.

The app asks for a review with iOS's own prompt, which Apple shows at most three times a year. The
rules for when are in `SpaceEye/Model/ReviewPrompt.swift`.

[`app_store_info.md`](app_store_info.md) has the text of the App Store listing.

The app icon, `SpaceEye/AppIcon.icon`, is an Icon Composer document. Its Earth is the one of the Mac
app's icon, from [space-eye-icons](https://github.com/KYDronePilot/space-eye-icons), without the
display around it. `earth-mono.svg` is the same Earth in light tones, for the tinted and clear looks.

## License

SpaceEye for iPhone is released under the [MIT License](../LICENSE).
