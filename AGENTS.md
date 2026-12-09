# Working in Kyoto Protocol

Read README.md for the purpose and SPEC.md for the active milestone. Keep the first build focused on a single fixture from capture through proposal export and a matched return visit.

- Use native Swift and Apple frameworks. Keep camera capture, analysis, rendering, and project storage independently testable where practical.
- Keep the viewfinder dim and legible. Use text labels as well as color for source selection, measurement quality, and comparison states.
- Preserve original captures. Keep every proposed view visibly labeled as a simulation, including in shared output. Use installed-photo labels only for a real follow-up capture.
- Record the device, lens, capture settings, and reference method when changing measurement logic. Run the relevant field checks in SPEC.md and report which checks actually ran. Simulator results cover interaction only.
- Keep field images and location details local unless the owner explicitly selects them for export. Use synthetic or consented sample scenes in this public repository.
- When the first runnable target lands, add its actual Xcode, signing, build, and test instructions to README.md. Keep planned behavior identified as such until verified.
