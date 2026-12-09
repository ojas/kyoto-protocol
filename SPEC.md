# Kyoto Protocol · prototype specification

## Purpose

Help a business owner or HOA decide whether to trial one change to exterior lighting. Preserve visibility where a person needs it and reduce unnecessary exposure of neighboring homes, vegetation, and wildlife. The deliverable for a pitch is a comparison the decision-maker can take away.

## One-fixture workflow

| Step | Interaction | Result |
| --- | --- | --- |
| Scan | Open a dim live viewfinder. Mark stable bright regions as candidate sources. Tap to select or correct a region manually. Support rear and front cameras where available. | A stable selection as the phone moves slightly and a relative warm/cool comparison in the same frame. |
| Capture | Frame the path at eye level. Mark what must remain visible and an area receiving unwanted spill. | An original photograph, selected region, viewpoint note, camera identity, exposure and white-balance settings. |
| Propose | Adjust apparent warmth, intensity, and beam extent in a local mask. Drag a divider between existing and proposed views. Add a fixture change and operating schedule. | An illustrative simulation. Areas beyond the edited region retain the original image. |
| Pitch | Export through the iOS share sheet. | One page with labeled images, the proposed change, a one-fixture trial request, and tasks to check on site. |
| Revisit | Align the camera with a ghost of the original and reuse the same lens and capture settings where supported. Record weather, ambient changes, and any settings mismatch. | A separately dated installed photograph, observations, and a handoff record for fixture model, aiming, shielding, and schedule. |

## Implementation outline

Use SwiftUI for interaction, AVFoundation for the live feed and still capture, and Core Image for a local preview. Default to the rear camera for a walk-through and provide a camera switch. Run candidate detection on downsampled frames, track selections across frames, and preserve the full-resolution original. Keep captures on-device and share only an explicitly selected export. On camera denial, explain how to enable it and keep saved projects accessible.

Store the original, simulation parameters and optional installed photograph separately. Reopening a project must restore its annotations and comparison. Label simulated images in the viewfinder comparison and in every export.

## Measurement and evidence

Start with relative apparent warmth under a common white balance. Treat through-glass and reflected readings as observations of the visible surface. Suppress numerical readings for clipped highlights, very dim regions, colored signs, or mixed sources. Camera-wide white-balance metadata alone cannot identify the temperature of individual sources. Enable approximate Kelvin ranges only for camera configurations validated against reference measurements. Fixture output in lumens, illuminance at the curb, wildlife mortality, and crime risk cannot be inferred from a photograph.

Test the safety tasks that matter to the people using the space, such as finding the curb, unlocking a gate, or walking back to a car after closing. Record their observations. A lighting professional can supply point measurements when a project needs them.

## Acceptance checks

- Put nominal 2700 K and 5000 K lamps in comparable shades, swap their positions, and check that the relative ordering follows the lamps under locked white balance. Repeat with a diffuser, glass, mixed illumination, and a clipped source. Record device and lens separately.
- On one outdoor fixture, complete capture, local editing, swipe comparison, save, reopen, and export on-device. Confirm the unedited original remains available and “Proposed · simulation” survives export.
- On a second visit, align the viewpoint and record actual conditions. Confirm “Installed · photograph” appears only with a real second capture.
- Walk the route with a resident or employee. Record one required visibility task, one spill observation, and a decision about continuing the trial.

## References

- [Kyoto City outdoor advertising districts](https://www.city.kyoto.lg.jp/tokei/page/0000101621.html) and [sign lighting design guide, p. 41](https://www.city.kyoto.lg.jp/tokei/cmsfiles/contents/0000351/351834/koukoku.pdf#page=41).
- [DarkSky and IES principles for responsible outdoor lighting](https://darksky.org/resources/guides-and-how-tos/lighting-principles/).
- [Boyes et al., field study of street lighting and caterpillar abundance](https://doi.org/10.1126/sciadv.abi8322).
- [Welsh et al., systematic review of street lighting interventions and crime](https://doi.org/10.1111/1745-9133.12585).
- [Apple AVFoundation gray-world white balance](https://developer.apple.com/documentation/avfoundation/avcapturedevice/grayworlddevicewhitebalancegains).
