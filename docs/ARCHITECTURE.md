# Architecture and limitations

## How the original executable starts on iPhone and iPad

The tools read the ARM64 slice of the macOS executable identified by the pinned
SHA-256 hash. They create a new file under `build/`, change its Mach-O platform
to iOS, and replace library paths with local facade libraries that refer to iOS
libraries and the compatibility layer.

Before signing, `tools/entrypoint.py` inserts static ARM64 trampolines into
verified unused Mach-O space. Factorio 2.1.25 statically links SDL 3.4.18; its
1,269 public SDL entry points are redirected to the same SDL version, built
separately for iOS. The new entry point runs
through UIKit and reaches the preserved original `main`. There is no JIT and no
runtime modification of executable memory pages.

The facade libraries preserve the original dyld library ordinals. Other missing
symbols receive diagnostic placeholders that abort with an explicit error.
Successful linking therefore does not mean that every game code path has been
implemented on iOS.

| File | Purpose |
|---|---|
| `tools/config.py`, `tools/setup.py` | Local paths, original executable validation, and setup |
| `tools/audit.py` | Check original imports against iOS SDK exports and generate a local report |
| `tools/macho.py` | Read ARM64 Mach-O; change the platform and load paths on a copy |
| `tools/entrypoint.py` | Static branches and documented platform patches |
| `tools/prepare_sdl.py` | Download SDL, verify its hash, and compile it for iOS |
| `tools/build_probe.py` | Build compatibility libraries, the executable, and the app bundle |
| `tools/xcode_build.sh` | Integrate with Xcode, apply its bundle ID, and sign libraries |
| `probe/UIKitEntry.m` | App lifecycle, local data paths, original game startup, and CLI probes |
| `probe/MetalCompat.m` | Supply the missing macOS depth-format query |
| `probe/BitmapCompat.m` | Required NSBitmapImageRep/NSColorSpace operations using ImageIO/RGBA8 |
| `probe/PlatformFallbacks.m` | Report OpenCL and Steam as unavailable |
| `probe/TouchControls.m` | English UIKit buttons, movement, keyboard, and visible touch cursor |
| `probe/SDLInputBridge.c` | Keep events and polled input state consistent through SDL |
| `tools/verify.py` | Check the original hash, patch provenance, platforms, and signatures |

## Additional adaptations

A small patch skips the macOS-specific display-ID suffix in display logging.
The remaining game engine and its Metal renderer are preserved. On the tested
M1 iPad, the compatibility layer implements the missing
`isDepth24Stencil8PixelFormatSupported` method by returning `NO`, causing the
original renderer to select its alternative depth format.

Base-game assets are copied from the local installation into the app bundle.
Configuration and user data are stored under `Documents/Factorio` in the private
app container. Its changing absolute paths are adjusted at startup. Simulation
and rendering require no connection to the Mac.

## Factorio 2.1 / SDL3 adaptations

- `tools/prepare_sdl.py` builds SDL 3.4.18 (the version `SDL_GetVersion` reports
  inside the game) and applies one patch: SDL's iOS 10 orientation workaround reads
  the deprecated `statusBarOrientation` and swapped the view's width and height
  whenever the keyboard opened or closed (for example after naming a save).
- `probe/PlatformFallbacks.m` answers Steamworks 1.58's
  `SteamInternal_SteamAPI_Init` with "no Steam client" and reports macOS
  accessibility zoom (`UAZoomEnabled`, polled every frame) as off.
- libm functions that macOS binds through CoreServices (`modff`, `fesetenv`, …)
  are resolved from iOS libSystem instead of becoming diagnostic traps.
- The executable's `LC_BUILD_VERSION` carries the real iOS SDK version. iOS uses it
  to choose compatibility modes; a stale SDK version letterboxes the game at
  667 × 375 points on iPhone Duo.
- Texture compression defaults to `low-quality`; uncompressed atlases with Space
  Age exceed the iPhone's memory limit. The app also requests the increased
  memory limit entitlement.
- Touch "Tap" mode sends real mouse clicks; Factorio 2.1 ignores SDL's
  touch-synthesized mouse events.
- Saves live in the app's iCloud Drive container; `user/saves` is a symlink to it.

## Verified behavior and remaining gaps

The 2.1.25 port was tested on an iPhone Duo (iPhone19,4, A20 Pro GPU): menu,
loading and saving games from iCloud Drive, full-screen layout on the inner
display, touch input, and a DualShock 4 controller (after switching the in-game
input method to Controller). The notes below describe the original 2.0.77 iPad
baseline.


Baseline as of September 8, 2026: Factorio 2.0.77 / build 84539, 11-inch iPad Pro
M1, iPadOS 26.6.1, Xcode 26.3, and SDK 26.2. Observed behavior includes graphical
startup, the tutorial, the WASD stick, Tab, inventory, mining trees, on-screen
text entry, and saving and reloading a game. Audio was confirmed by the user.
Positioning the cursor alone did not click; pressing the separate Left click
button activated the targeted menu item. The mouse buttons are grouped together.

A shared test save with a 64 × 64 map and seed 12345 produced checksum
`2892897386` (2.0.77 only; `verify.py --benchmark-log` still expects it) after 120 updates on the original Mac version, the simulator, and
the iPad. This is a small simulation probe, not a general compatibility
guarantee. The original test logs and device screenshots are not included;
`verify.py` can check logs generated by your own tests.

Complex factories, many shader and texture paths, color fidelity, the full range
of building actions involving multiple fingers, physical external keyboards and
mice, and long-term behavior remain unverified. Bitmap compatibility reduces
16-bit images to 8 bits. Steam features are unavailable. Multiplayer has not been tested. The iPad app still displays
the original macOS executable's version label; that label does not establish
the build target.

## Simulator

For diagnostics, the GPU-family check can be bypassed only in the simulator
(`--simulator-metal`). The tested simulator then fails on the unsupported
BC3_RGBA format. This exception is forbidden in device builds and rejected
there by verification. The simulator is useful for selected CLI probes here;
it is not a verified environment for graphical gameplay.
