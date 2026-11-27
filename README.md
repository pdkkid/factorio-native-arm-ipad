# Factorio on iPhone and iPad — experimental local port

This fork builds a development-signed **iPhone and iPad** app from **your own
macOS Steam installation of Factorio 2.1**. Simulation, graphics, audio and saves
run locally on the device; a Mac is only needed to build, install and renew the
signing profile.

It extends [the original iPad port](https://github.com/github-e51/factorio-native-arm-ipad)
(Factorio 2.0.77, SDL2) with:

- **Factorio 2.1.25 support**: SDL3 3.4.18 rebuilt for iOS, the new Steamworks
  init, and other platform calls 2.1 introduced
- **iPhone support**, including full-screen layout on the **iPhone Duo** inner display
  and folding/unfolding (any orientation)
- **Space Age-sized loads on phone memory**: texture compression on by default plus
  the increased-memory-limit entitlement
- **iCloud Drive saves**, visible in Files → iCloud Drive → Factorio
- **Game controllers** (DualShock/DualSense, Xbox, Switch Pro, MFi)
- **Over-the-air install** over Wi-Fi or Tailscale, plus optional remote log upload
- The Factorio app icon, taken from your installation

**Factorio, its assets, prebuilt apps, certificates and saves are not included.**
This is not an official client from Wube Software.

## Requirements and tested configuration

| Component | Requirement / tested configuration |
|---|---|
| Mac | Apple Silicon, Terminal running natively (not Rosetta) |
| Xcode | Full Xcode with iOS SDK **27.1 or newer** (needed for full screen on iPhone Duo); tested: Xcode 27.2, SDK 27.2 |
| Python | 3.12 or newer; tested 3.13 |
| CMake | In `PATH`; setup saves its absolute path for Xcode |
| Device | iOS 26 or newer with a GPU that reports BC texture support; tested: **iPhone Duo** (iPhone19,4, A20 Pro) |
| Apple account | **Paid Apple Developer Program** membership: iCloud and the increased memory limit are not available to free Personal Teams |
| Game | **Factorio 2.1.25, build 88022, macOS Steam, unmodified universal executable** |

The executable `factorio.app/Contents/MacOS/factorio` must have this SHA-256:

```text
ce17e29ca6a6431f0af0e9275058e3215219379e08e1f089de04c9ebe098a63a
```

**Do not remove the hash check**: the patches are specific to this executable.
A Steam update changes the hash; a new version needs a new analysis. For 2.0.77,
use the upstream repository.

## 1. Prepare the Mac

```sh
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version   # 27.1 or newer
python3 --version                         # 3.12 or newer
cmake --version
```

With Homebrew: `brew install python cmake`. If `xcodebuild` points at the Command
Line Tools, select the full Xcode under **Xcode → Settings → Locations**.

Clone this repository, change into it, and run setup (standard Steam location):

```sh
python3 tools/setup.py
# or: python3 tools/setup.py --app "/path/to/factorio.app"
```

Setup checks the hash and tools, creates `.venv`, installs PyYAML and writes local
paths to the git-ignored `.local-config.json`. The first build downloads SDL
3.4.18 and checks it against a pinned SHA-256.

## 2. Prepare the device

1. Sign in under **Xcode → Settings → Accounts** with your developer account.
2. Enable **Settings → Privacy & Security → Developer Mode** on the device
   (it restarts once). Development-signed apps do not launch without it, however
   they are installed.
3. For a USB install, connect and unlock the device, trust the Mac and let Xcode
   finish preparing it. Over-the-air installs (step 5) don't need a cable, but the
   device must be registered to your team once (Xcode does this when it is connected,
   or add its UDID in the developer portal).

## 3. First build in Xcode (registers capabilities)

The app uses iCloud Documents and the increased-memory-limit and extended
virtual addressing entitlements (`FactorioProbe.entitlements`). Xcode has to
register these, and the iCloud container `iCloud.<your bundle ID>`, with Apple
once. Do this first build in the Xcode window:

```sh
open FactorioProbe.xcodeproj
```

1. Target **FactorioProbe → Signing & Capabilities**: enable **Automatically
   manage signing**, choose your **Team**, and set your own **Bundle Identifier**
   (for example `com.yourname.factorio`).
2. Choose the run destination **Any iOS Device (arm64)** (or your connected device).
3. **Product → Build** (⌘B). The first build compiles SDL, adapts a copy of the game
   executable and copies ~4 GB of game data; it takes several minutes.

Using a free Personal Team? Remove the entitlements file from the target
(Build Settings → Code Signing Entitlements). The game then keeps saves on the
device and runs under the normal memory limit.

## 4. Later builds from Terminal

Once the profile exists, Terminal builds work too:

```sh
export FACTORIO_TEAM_ID="YOUR_TEAM_ID"
export FACTORIO_BUNDLE_ID="com.yourname.factorio"

xcodebuild -project FactorioProbe.xcodeproj -scheme FactorioProbe \
  -configuration Debug -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build/Xcode \
  DEVELOPMENT_TEAM="$FACTORIO_TEAM_ID" PRODUCT_BUNDLE_IDENTIFIER="$FACTORIO_BUNDLE_ID" \
  -allowProvisioningUpdates build

.venv/bin/python tools/verify.py \
  --signed-app build/Xcode/Build/Products/Debug-iphoneos/FactorioProbe.app \
  --bundle-id "$FACTORIO_BUNDLE_ID"
```

The installable app is `build/Xcode/Build/Products/Debug-iphoneos/FactorioProbe.app`.
(`build/iphoneos/FactorioProbe.app` is only ad hoc signed and cannot be installed.)
If `xcodebuild` reports "No Accounts" while adding a new capability, build once
more in the Xcode window.

## 5. Install

**USB / local network (Xcode can see the device):** run from Xcode (⌘R), or

```sh
xcrun devicectl list devices
export FACTORIO_DEVICE_ID="YOUR_DEVICE_IDENTIFIER"
xcrun devicectl device install app --device "$FACTORIO_DEVICE_ID" \
  build/Xcode/Build/Products/Debug-iphoneos/FactorioProbe.app
xcrun devicectl device process launch --device "$FACTORIO_DEVICE_ID" "$FACTORIO_BUNDLE_ID"
```

**Over the air (Wi-Fi or Tailscale, no cable):** iOS installs development-signed
apps from an HTTPS link with a trusted certificate. With
[Tailscale](https://tailscale.com) on the Mac and the device (HTTPS certificates
enabled for the tailnet):

```sh
# Forward HTTPS on the Mac's tailnet name to a local port (Tailscale app on macOS):
/Applications/Tailscale.app/Contents/MacOS/Tailscale serve --bg --https=8443 http://127.0.0.1:8099

# Package the signed app, write the install page, and serve it:
.venv/bin/python tools/ota.py --url https://YOUR-MAC.YOUR-TAILNET.ts.net:8443
```

On the device, open `https://YOUR-MAC.YOUR-TAILNET.ts.net:8443/` in **Safari** and
tap **Install**. The download is about 4.4 GB; keep the device awake and online
until the icon finishes loading. Re-run `tools/ota.py` after each build; use
`--no-package` to serve an existing package. Stop sharing with
`Tailscale serve --https=8443 off`. Only devices on your tailnet can reach it.

An install with the same bundle ID replaces the app and keeps its data.

## 6. First launch

Startup takes 30–90 seconds while sprites load and compress. Dismiss the Steam
message with **Confirm** (Steam features are unavailable) and close the changelog
if it appears.

## Controls

### Touch

| Control | Function |
|---|---|
| Stick at the bottom left | WASD movement, including diagonals |
| Inventory / Rotate / Clear / pick | E / R / Q |
| Map / Research / Tab | M / T / Tab |
| Pick up / Shoot / Menu | F / Space / Escape |
| + / − / Enter | Zoom (mouse wheel) / confirm |
| Shift / Ctrl / Alt | Toggle modifiers; tap again to release |
| Left / Middle / Right click | Mouse buttons at the cursor |
| Keyboard | Full on-screen keyboard |
| Hide controls / Show controls | Hide the overlay (for controllers or a hardware keyboard and mouse) |

The mode button cycles through:

- **Tap**: a touch moves the cursor there and left-clicks. Use it for menus and building.
- **Mine**: holding a finger acts as holding the right mouse button (mining). Switch back to Tap for menus.
- **Cursor**: a touch only moves the white arrow; then press a click button. To drag,
  hold a click button and slide another finger.

### Game controllers

Pair the controller in iOS Settings → Bluetooth, then in Factorio open
**Settings → Controls → Input method** and choose **Controller**. While the input
method is *keyboard and mouse*, the game ignores almost all controller buttons
(only Start/Options opens the menu). Tap **Hide controls** so the touch overlay is
out of the way. Switch the input method back to use touch again.

## Saves and iCloud

When iCloud Drive is available, saves are stored in the app's iCloud container and
appear in **Files → iCloud Drive → Factorio → Saves** (the folder can take a minute
to show up after the first launch). On the first launch, existing on-device saves
are moved there; a save whose name already exists in iCloud is kept in
`Documents/Factorio/user/saves-local-<timestamp>` instead of being overwritten.
Saves from other devices that are not downloaded yet are fetched at launch and may
appear on the next launch. Without iCloud, saves stay in
`Documents/Factorio/user/saves`.

The app's `Documents` folder (configuration, logs, any local saves) is also visible
in the Files app under **On My iPhone → Factorio Probe**. Configuration is
`Documents/Factorio/config.ini`.

Development profiles expire; rebuild and reinstall with the same bundle ID to
renew without losing data. Uninstalling deletes local (non-iCloud) data.

## Graphics and memory

Uncompressed texture atlases for 2.1 with Space Age exceed an iPhone's memory, and
iOS terminates the app during sprite loading. New configurations use
`texture-compression-level=low-quality` and `high-quality-animations=false`, and a
configuration still at the old `none` is switched to `low-quality` at launch. You
can raise quality in the game's graphics settings; if loading then stops without
an error, iOS ran out of memory.

## Remote logs (optional)

For devices without a cable, a build can send its logs to the Mac:

```sh
export FACTORIO_LOG_UPLOAD_URL=https://YOUR-MAC.YOUR-TAILNET.ts.net:8443/upload
# then build as in step 4 and serve with tools/ota.py
```

The app then posts the previous run's output (`probe-stderr.log`,
`factorio-current.log`) at launch and the current session's output whenever it
goes to the background. `tools/ota.py` stores them in `build/ota/logs/`. Builds
without the variable send nothing. Logs contain paths and device details.

## Troubleshooting

| Problem | Next step |
|---|---|
| Original hash does not match | Provide the exact supported game version; do not bypass the check |
| `.venv/bin/python` is missing | Run `python3 tools/setup.py` |
| `cmake` is missing only in Xcode | Rerun setup in Terminal; it saves the absolute CMake path |
| Download or SDL hash check fails | Check the connection; remove only `build/vendor/SDL3-3.4.18.tar.gz` and rebuild |
| `No Accounts` / profile lacks a capability | Sign in under Xcode → Settings → Accounts and build once in the Xcode window |
| App letterboxed or small on a new screen size | Build with iOS SDK 27.1+; `xcrun vtool -show-build …/FactorioProbe` must show that SDK |
| App closes while loading sprites, no error | Out of memory: keep texture compression on; check the memory entitlement is signed in |
| Controller connected but ignored | Set Settings → Controls → Input method → Controller |
| Over-the-air install fails | Developer Mode on, device in the profile, HTTPS certificate trusted, ~9 GB free |
| Device "unavailable" in Xcode | Unlock it, trust the Mac, enable Developer Mode, let Xcode finish preparing it |
| `FACTORIO_PROBE_UNIMPLEMENTED` / crash | An unimplemented macOS call was reached; the log names it. Fallbacks live in `probe/PlatformFallbacks.m` |

Build logs: Xcode's build log and `reports/sdl-*-iphoneos.log`. Copy the game log
over USB with:

```sh
xcrun devicectl device copy from --device "$FACTORIO_DEVICE_ID" \
  --domain-type appDataContainer --domain-identifier "$FACTORIO_BUNDLE_ID" \
  --source Documents/Factorio/user/factorio-current.log --destination reports/device-current.log
```

More: [Architecture and limitations](docs/ARCHITECTURE.md),
[Development and testing](docs/DEVELOPMENT.md).

## What belongs in the repository?

Sources under `probe/`, `tools/`, `tests/`, `docs/`, the Xcode projects,
`FactorioProbe.entitlements` and `.gitignore`. `build/`, `reports/`, `.venv/`,
`.local-config.json`, signed apps, `.ipa` files, game data, certificates and
profiles are excluded; do not add them manually. Everyone builds from their own
game installation and signing team.

Porting code and documentation: [MIT License](LICENSE).
Factorio, SDL and other components: [Scope and notices](THIRD_PARTY_NOTICES.md).
