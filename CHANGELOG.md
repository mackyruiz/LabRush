# Changes

## First-person port

- Rebuilt test, shift, quiz, and law content directly from original TypeScript; shift quiz references the shared quiz constant.
- Rebuilt laboratory rules and original consumer assertions; numeric formatting removes trailing `.0`, including negative integers.
- Added title, introduction, HUD, scorecard with persisted knowledge check, journal with unlocks/source links, pause confirmation, and persisted audio settings.
- UI overlays own focus release and reference-count timer pauses independently of application focus. Closing a nested overlay preserves its underlying task.
- Rotor slots are easy to aim at: the centrifuge drum, rotor and lid are tipped toward the player, the slot ring is larger, and an aim assist (`AimAssist`) selects the slot nearest to where the view ray meets the rotor. The snapped slot lights a ring and its prompt names it ("Rotor slot 1"); placement rules are unchanged.
- Text is set in Inter (SIL OFL) instead of the Kenney pixel fonts: mixed case at 20 px body, bold headings and buttons, tabular figures in result tables and HUD chips, and sentence-case prompts, panel titles and screen readouts. The theme is installed on the window (tooltips and popups too) and Inter is the engine's last-resort font.
- Crisper rendering at any resolution: 4x MSAA on the 3D view (jagged edges were the main source of the pixelated look), 16x anisotropic filtering, and in-world labels (signs, screens, slot numbers, tube labels) rasterised up to 4x larger than their design size with a 25% outline, so they stay sharp close up on 1440p and 4K displays and no longer clot together at a distance. Vector shapes in the HUD are anti-aliased. HiDPI and fractional stretch scaling are explicit project settings.
- Mouse look is always on in the lab (`PointerLock`, `LookCapture`): the pointer is captured on entering the lab and whenever the panel stack empties, on desktop unconditionally (while the window has focus and pause is not open) and on the web inside the click or key press that closes the panel, or on the next key press or click otherwise. The first click is no longer swallowed, and the "look around" hint shows only while capture is genuinely missing.
- Journal uses J, pause uses Esc, and station help uses H. The pipette overlay supports bottom docking without obscuring its physical station.