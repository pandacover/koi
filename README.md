# Still

A Swift menu bar app for macOS 14 and later. Eleven illustrated worlds share a live desktop, a play shortcut and a focus timer. The artwork and stereo sound are generated in Swift.

![Eleven daylight scenes from the Swift renderer](Docs/Day.png)

[See the night scenes](Docs/Night.png) · [Read the game controls and rewards](Docs/Guide.md)

## Using Still

Launch Still and open the mountain icon in the menu bar. Pick a scene to show it across your displays. The wallpaper is a click-through window behind desktop icons. Quitting removes it and leaves the system wallpaper unchanged.

Use **⌥⌘P** or **Play** to bring the scene forward on the display under the pointer. Click or drag to interact. Press **Esc**, click **Done** or switch away to return to work. If another application owns the shortcut, the menu still works.

Start a 5–60 minute focus session from the menu. The world where you started receives the reward when the clock reaches the deadline, including across a relaunch. Ending early has no penalty. The progress file lives in `~/Library/Application Support/Still/Journal.json`. If the app cannot read that file, it uses a new recovery file and leaves the original intact.

The settings panel offers daylight, night and automatic lighting with dawn and dusk based on the Mac’s local clock. Sound starts muted. Low Power Mode and the energy option reduce frame rates. Reduce Motion pauses ambient animation. The pause control also silences ambient sound. Play remains available while paused.

Weather presets work offline. **Use city** opts into geocoding and current weather from [Open-Meteo](https://open-meteo.com/) using [GeoNames](https://www.geonames.org/) place data. Still sends the typed city and the matched coordinates to those Open-Meteo endpoints at lookup and every 30 minutes while active. Choose a preset to stop and remove the saved city. No GPS permission or account is required. Weather effects are artistic interpretations of the current code. Weather data attribution [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

## Build on a Mac

Use Xcode 15.3 or later with its command line tools selected. The package has no third-party dependencies.

```sh
swift test
bash Scripts/build.sh
open dist/Still.app
```

For a universal Apple silicon and Intel bundle, run `bash Scripts/build.sh --universal`. The script renders the icon, packages the bundle, signs it, verifies the signature, checks the gallery renderer and writes `dist/Still.zip` and `dist/SHA256SUMS.txt`. The default signature is ad hoc. An installed signing identity can be selected via `STILL_SIGN_IDENTITY`. Notarization is separate. Downloaded builds may be blocked by Gatekeeper.

The GitHub workflow runs tests and builds on pull requests, main or master pushes, and manual runs. Pushing a tag like `v0.1.0` builds and publishes a release with the ZIP and checksum. Other triggers only upload an artifact. Release versions must contain three numeric components.

## Verification

On Linux, `swift test` checks the portable engine, scene interactions, drawing commands, audio samples, persistence, focus and mocked weather responses. `swift run Proof proofs` renders each scene at day and night as SVG. These renders use the scene drawing commands. Desktop composition, audio output, hotkeys and energy use require a Mac.

For a Mac smoke test, launch the packaged app and check Finder file selection, Play and Escape from a second app, switching Spaces, an external display reconnect, sleep and wake, and a focus session that spans a relaunch. Listen for the audio fade between two scenes and confirm that mute silences it.
