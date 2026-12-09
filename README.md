# Kyoto Protocol

Kyoto Protocol is an iPhone field tool for a one-fixture lighting trial. Stand where you can see the original warm courtyard light and the newer cool-white post, compare their apparent warmth, and make a one-page proposal for the board. After installation, reopen the study at the same viewpoint to document the result.

## Run on your iPhone

1. Open **KyotoProtocol.xcodeproj** in Xcode. The project includes the shared **KyotoProtocol** scheme, all Swift sources, and the sample scene. The build was checked with Xcode 27.2 (27B52). The deployment target is iOS 17.0.
2. Select the blue **KyotoProtocol** project, then **Targets → KyotoProtocol → Signing & Capabilities**. Choose your **Team**. Automatic signing is enabled and the app’s bundle identifier incorporates the team ID.
3. Select your connected, unlocked iPhone as the run destination. Press **⌘R**, then allow camera access. On a phone being used for development for the first time, follow Xcode’s pairing and Developer Mode prompts.

For the simulator, select an iPhone simulator and press **⌘R**. It opens directly on the bundled synthetic courtyard. The same scene is available on the phone under **Camera options (…) → Open sample courtyard**. If camera access is off, the viewfinder offers Settings and the sample, and the folder button opens saved projects.

## Tonight’s courtyard trial

1. **Compare.** Hold the phone upright at eye level, with both lights in the same frame. Wait for **WB locked** where supported. Tap the original warm fixture for **A**, then the cool post for **B**. A dashed ring marks a candidate. Tapping the image also samples an unmarked region. To correct a selection, tap its A/B quality chip, then the intended spot. **Clear** resets both. The camera menu switches lenses between front and rear wide cameras when both are available.
2. **Propose.** Tap **Capture scene**. The last selected source starts as the editable fixture. Choose **Use source B**, or tap the post on the still. Adjust warmth, intensity, and spill reduction. Drag the divider to see the change against the original. Enter the fixture change and operating schedule below the sliders.
3. **Record the site.** Under **Field notes**, select **Visibility** or **Spill**, then tap the corresponding area of the photograph. Enter the standing position, a task such as finding the curb, and where the light reaches a bedroom window or planting bed. The capture record is available here.
4. **Pitch.** Tap **Export proposal PDF** on the Proposal tab. Choose **Save to Files** or a share destination. The one-page sheet includes both views, the circled post, the proposed change, operating hours, on-site checks, and a request to trial one post. **Save & close** returns to the viewfinder. Tap the folder to reopen the project. Capture saves the baseline immediately. Save & close, export, and entering a return capture also save the current edits.
5. **Revisit after installation.** Reopen the live-camera study, choose **Return visit → Align return photograph**, and match the curb, building edges, and post against the adjustable ghost. Tap **Photograph installation**. Review the dated **Installed · photograph** and settings comparison. Enter weather or ambient changes, the resident’s route observation and trial decision, and the fixture model, aim, shielding, and schedule. Tap **Save visit**. Synthetic projects end at the proposal.

## What the comparison represents

Both readings use pixels from the same frame. The app requests a white-balance lock after initial metering. If locking is unavailable, the view reports same-frame automatic white balance. Candidate markers follow small movements. Manually placed points remain at their image coordinates. A lost tracked source is identified in the comparison. Clipped highlights, dim regions, and detected mixed or strongly colored regions suppress the ordering. Through glass or in a reflection, the reading describes the visible surface.

The camera records device model, camera identity, lens, zoom, aperture, exposure time, ISO, focus, white-balance mode and gains, photo dimensions, time, and reference method. Exposure time and ISO use still-photo EXIF when supplied. On return, the app requests the original camera, zoom, exposure, focus, and gains where supported. It compares the delivered values and reports differences or unavailable controls. Similar settings still require checking viewpoint, weather, and ambient lighting on site.

The proposal applies a feathered local Core Image edit. Its controls describe the illustration. There is no device/lens calibration against reference lamps in this repository, so the app displays relative warmth only. It does not estimate Kelvin, lumens, or curb illuminance.

## Storage and export

Each study lives in the app’s Application Support directory, excluded from backup. The original camera JPEG is stored as delivered. An atomic JSON manifest stores source positions, annotations, simulation settings, and field notes. A return photograph has its own file and capture record. The share sheet receives only the explicitly requested PDF, rendered from image pixels and proposal text. The app requests camera permission and does not request location, photo library, or microphone access.

## Build and checks

Use **⌘U** with an iPhone simulator selected to run the unit and UI tests. These commands reproduce the simulator checks and unsigned device build from the repository root on the verified Xcode installation.

```sh
xcodebuild -project KyotoProtocol.xcodeproj -scheme KyotoProtocol \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.4' \
  -derivedDataPath DerivedData/Simulator -parallel-testing-enabled NO test

xcodebuild -project KyotoProtocol.xcodeproj -scheme KyotoProtocol \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build
```

| Check | Verification |
| --- | --- |
| Two lamps and source quality | The bundled scene exercises candidate detection and apparent-warmth ordering. Unit tests use synthetic clipped, dim, colored, and mixed patches and check tracking. The physical 2700 K / 5000 K lamp swap, diffuser, glass, mixed illumination, and clipping sequence is pending per device and lens. |
| Capture through proposal | The simulator walkthrough selects A and B, captures the sample, edits B, drags the divider, opens the share sheet, closes, relaunches, and reopens the saved study. Unit checks cover original byte preservation, a finite edit mask, and the one-page PDF with its simulation label and trial request. The outdoor iPhone capture and export check is pending. |
| Return visit | Storage and mismatch checks use mock metadata. The simulator verifies that a sample study cannot record an installation. A physical second visit must check alignment, actual settings reuse, and the dated installed photograph. |
| Resident walk | Pending on site. Record a visibility task, spill observation, and decision with a resident or employee. |

Xcode 27.2 built the unsigned arm64 iPhone app. Five unit tests and two UI tests passed on an iPhone 17 Pro simulator running iOS 26.4. The text-entry test taps the padding in **Fixture change**, checks that the keyboard appears, types an edit, and verifies it after saving and relaunching. No physical field checks have run.

The app target separates AVFoundation capture, frame analysis, Core Image rendering, project storage, PDF output, and SwiftUI interaction. The test targets are **KyotoTests** and **KyotoUITests**. The UI test attaches screenshots and the PDF unit test attaches a synthetic board sheet to the Xcode test report.

<details>
<summary>Synthetic scene provenance</summary>

The bundled asset is `Kyoto/Resources/Courtyard.jpg`, generated with the built-in imagegen tool. It depicts a fictional location. Generation prompt:

> Photorealistic-natural. A fictional condo courtyard at blue hour, viewed standing at eye level on a garden path, portrait 3:4 composition. Exactly two clearly separated illuminated fixtures dominate: on the left an old amber-glowing lantern on a brick gate pillar and on the right a newer cool-white lamppost. Both diffusers visible at mid-height, textured, restrained exposure, retain color in the light sources with no blown white cores. Show the walkway, planting beds and distant dark apartment balconies, no other lights, no people or identifiable place, no text. Quiet architectural field photograph, soft dusk sky, legible shadows.

</details>

The name draws on Kyoto’s approach to outdoor advertising and the character of individual streets. [Kyoto permit guide](https://www.city.kyoto.lg.jp/tokei/page/0000101621.html) · [Design guidance, p. 41](https://www.city.kyoto.lg.jp/tokei/cmsfiles/contents/0000351/351834/koukoku.pdf#page=41)

See the [product and engineering specification](SPEC.md) for field checks and the [contributor guide](AGENTS.md) for repository conventions.
