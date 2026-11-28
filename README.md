<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="App icon: a printer with a cyan, magenta and yellow striped page">
</p>

<h1 align="center">Smart Tank 500 for Mac</h1>

<p align="center">
  Full-color printing for the <b>HP Smart Tank 500 series</b> on current macOS, over USB.<br>
  No HP software. One click to set up.
</p>

<p align="center">
  <a href="https://github.com/Siim/smart-tank-500-mac/releases/latest/download/HP-Smart-Tank-500-Color-Setup.dmg"><b>⬇ Download the app (DMG)</b></a>
  &nbsp;·&nbsp;
  <a href="#how-it-works">How it works</a>
  &nbsp;·&nbsp;
  <a href="#set-it-up-without-the-app">Set it up without the app</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/setup-connected-dark.png">
    <img src="docs/images/setup-connected-light.png" width="592" alt="The setup window: printer connected by USB, with a Set Up Printer button">
  </picture>
</p>

## The problem

HP's Mac software (HP Easy Start, HP Smart) doesn't find or install a driver
for the Smart Tank 500 on current macOS. When you plug the printer in, macOS
adds it with a generic driver that **only prints in black and white**.

## The fix

The printer already understands **Apple Raster**, the page format AirPrint
uses, and it says so in the ID it reports over USB. macOS already has
everything it needs to produce that format. This app adds a printer called
**HP Smart Tank 500 (Color)** that sends Apple Raster to it. You get full color
and the usual Quality and Paper Type settings, and nothing from HP is
installed.

## Use it

1. [Download the DMG](https://github.com/Siim/smart-tank-500-mac/releases/latest/download/HP-Smart-Tank-500-Color-Setup.dmg) and open it.
2. Connect the printer with its USB cable and switch it on.
3. Double-click **HP Smart Tank 500 Color Setup**. When macOS asks about an
   app downloaded from the internet, click **Open**.
   The app is signed and notarized by Apple, so macOS won't block it.
4. Click **Set Up Printer**. If you're an administrator, you won't need a
   password. Otherwise macOS asks for an administrator's name and password.
5. Click **Print Test Page**.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/setup-done-dark.png">
    <img src="docs/images/setup-done-light.png" width="592" alt="The setup window after setup: Done, with Print Test Page and Done buttons">
  </picture>
</p>

If the squares on the test page come out in color, you're done. From now on,
choose **HP Smart Tank 500 (Color)** when you print. You can remove the
black-and-white "HP Smart Tank 500 series" printer that macOS added by itself
in **System Settings → Printers & Scanners**.

<p align="center">
  <img src="docs/images/test-page.png" width="300" alt="The color test page: cyan, magenta, yellow, red, green, blue and black squares, a gray ramp and a hue ramp">
</p>

If the printer isn't plugged in, you can still click **Set Up Printer**. It
starts working as soon as you connect it.

### Print settings

These appear in the normal macOS print dialog:

| Setting | Choices |
| --- | --- |
| Color Mode | Color, Grayscale |
| Quality | Draft (300 dpi), Normal (300 dpi), Best (600 dpi) |
| Paper Type | Plain Paper, Glossy Photo Paper, Matte Photo Paper |
| Paper Size | A4, A5, A6, JIS B5, US Letter, US Legal, Executive, 10 × 15 cm, 13 × 18 cm, 5 × 8 in, 8 × 10 in, Envelope #10, DL and C6 |
| Presets | Black and White, Photo on Glossy Photo Paper |

## How it works

```mermaid
flowchart LR
    doc["Your document"] --> cups["macOS printing<br/>(CUPS)"]
    cups -->|"cgpdftoraster<br/>(built into macOS)"| urf["Apple Raster<br/>(URF) pages"]
    urf -->|"USB, sent as is"| printer["HP Smart Tank 500"]
```

Over USB, the printer identifies itself with an IEEE 1284 device ID. Its
`CMD` field lists the page formats it accepts:

```
MFG:HP;MDL:Smart Tank 500 series;CMD:PCL3GUI,PCL3,PJL,Automatic,JPEG,AppleRaster,PWGRaster,PCLM,DW-PCL,DESKJET,DYN;…
```

`AppleRaster` is the format AirPrint printers use. The app installs one small
printer description file,
[`HP_Smart_Tank_500_Color.ppd`](Resources/HP_Smart_Tank_500_Color.ppd). It
tells macOS to produce that format with `cgpdftoraster`, the same converter
AirPrint uses. macOS then sends the pages to the printer's USB print channel
without changing them:

```
*cupsFilter2: "image/urf image/urf 10 -"
```

The Quality setting reaches the printer through the `PrintQuality` field of
each page header (`cupsInteger8` in the PPD). `cgpdftoraster` copies that
field into the Apple Raster output.

That's the whole driver. There's no kernel extension, no background process,
and nothing that talks to the network. The app only runs three standard
commands:

- `lpinfo` finds the printer's USB address.
- `lpadmin` adds the printer queue.
- `lp` prints the test page.

## Set it up without the app

Use this if you'd rather do it in Terminal:

```sh
# 1. Get the printer description file.
curl -LO https://raw.githubusercontent.com/Siim/smart-tank-500-mac/main/Resources/HP_Smart_Tank_500_Color.ppd

# 2. With the printer connected and on, find its USB address
#    (a line like: direct usb://HP/Smart%20Tank%20500%20series?serial=...).
lpinfo --include-schemes usb -v

# 3. Add the color printer. Use the usb:// address from step 2.
sudo lpadmin -p HP_Smart_Tank_500_Color -E \
  -v 'usb://HP/Smart%20Tank%20500%20series?serial=YOUR_SERIAL' \
  -P HP_Smart_Tank_500_Color.ppd \
  -D 'HP Smart Tank 500 (Color)' \
  -o printer-is-shared=false
```

`lpadmin` prints a notice that "printer drivers are deprecated". That's
expected. See [Limitations](#limitations).

## Compatibility

- **Printer:** HP Smart Tank 500 series, which reports itself over USB as
  "Smart Tank 500 series". Other HP printers that list `AppleRaster` in their
  device ID might work with the Terminal method above, but that's untested.
  The app only looks for the Smart Tank 500 series.
- **Mac:** the app is built for macOS 12 Monterey or later, on Apple silicon
  and Intel. It's tested on macOS 27.0.1 with Apple silicon.
- **Connection:** USB.

## Limitations

- **Pauses during printing:** a job sometimes stops for a while partway
  through, then carries on and finishes normally. macOS prepares each page in
  under a second, so the wait is on the printer's side. The printer may be
  working through the full-color page data itself, or pausing to let ink dry.
  The exact cause isn't confirmed yet. If the pauses bother you, try Quality
  **Normal** instead of **Best**: it sends the printer less than half the data.
- **Printing only:** this setup doesn't cover scanning or ink levels.
- **Future macOS:** CUPS, the macOS print system, has deprecated printer
  description files like this one. They still work in macOS 27, but a future
  macOS release could remove support.

## Tips

- **Power:** always switch the printer off with its own Power button, not at
  the socket or a power strip. That lets it park and cap the printheads. If it
  loses power while on, the printheads sit uncovered, dry out and clog.
- **Paper Type:** set it to match the loaded paper. Glossy settings on plain
  paper use more ink and can smear.

## Remove it

Go to **System Settings → Printers & Scanners**, select
**HP Smart Tank 500 (Color)**, and click **−**. In Terminal:

```sh
sudo lpadmin -x HP_Smart_Tank_500_Color
```

## Verify the download

The app and DMG are signed with a Developer ID certificate
(**Haugas Development OU, team 5ZJ9N8WURW**) and notarized by Apple. To check
for yourself after opening the DMG:

```sh
spctl --assess -vv "/Volumes/HP Smart Tank 500 Color Setup/HP Smart Tank 500 Color Setup.app"
# accepted
# source=Notarized Developer ID
# origin=Developer ID Application: Haugas Development OU (5ZJ9N8WURW)
```

Each [release](https://github.com/Siim/smart-tank-500-mac/releases) lists the
DMG's SHA-256 checksum.

## Build it yourself

You need macOS with Xcode or the Xcode Command Line Tools.

```sh
./test.sh                      # logic checks against a throwaway print queue, plus window renders
SIGNING_IDENTITY=- ./build.sh  # unsigned build, for local use only
```

To make a signed, notarized DMG with your own Developer ID:

```sh
xcrun notarytool store-credentials my-notary-profile   # once
SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
  NOTARY_PROFILE=my-notary-profile ./build.sh
```

`test.sh` adds and removes a print queue named `ST500_AppSelfTest`; it never
touches your real printers. `Tools/screenshots.sh` regenerates the images in
this README.

| Path | What it is |
| --- | --- |
| `Sources/Setup.swift` | Finding the printer, adding the queue, the test page |
| `Sources/Views.swift` | The SwiftUI window |
| `Sources/main.swift` | App entry point |
| `Resources/` | The PPD and the color test page |
| `Tests/main.swift` | Test harness (built with `-D SELFTEST`) |
| `Tools/icon.swift` | Draws the app icon |
| `DMG/Read Me.txt` | The read-me shipped inside the DMG |

## Disclaimer

This is an independent project. It's not made by, affiliated with, or endorsed
by HP Inc. HP and Smart Tank are trademarks of HP Inc. or its affiliates. It
comes with no warranty; see the license.

## License

[MIT](LICENSE)
