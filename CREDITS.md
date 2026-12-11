# Credits

## Art and audio — Kenney (CC0)

All of the following packs are by [Kenney](https://kenney.nl) and released under **CC0 1.0 Universal (public domain)**. The license text shipped with each pack is copied into `assets` (`License-*.txt`).

| Pack | Use | Files used | Source |
|---|---|---|---|
| [Furniture Kit](https://kenney.nl/assets/furniture-kit) | room furniture (cabinets, desk, fridge, sink, trashcan, computer, chair, doorway, lamp, plant, bookcase, coat rack, box, books) | `Models/GLTF format/<name>.glb` → `kenney/furniture/<name>.glb` (18 models) | kenney.nl |
| [Interface Sounds](https://kenney.nl/assets/interface-sounds) | clicks, confirmation, error, scan, glass, open/close, switch, analyzer run | `click_003`, `confirmation_003`, `error_006`, `tick_001`, `glass_004`, `glass_005`, `open_003`, `close_003`, `switch_001`, `maximize_007` (`.ogg`) | kenney.nl |
| [RPG Audio](https://kenney.nl/assets/rpg-audio) | footsteps, door | `footstep00`–`footstep03`, `doorOpen_1` (`.ogg`) | kenney.nl |

CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/

`tools/fetch_furniture.sh` downloads the Furniture Kit from the signed Kenney download link and copies only the models listed above; the GLBs are committed so CI and the web build never download anything. Audio was copied from the LabRush (Phaser) project, which fetched it the same way (see `scripts/fetch-assets.sh` at the `phaser-final` tag).

## Fonts

| Font | Use | Files | License | Source |
|---|---|---|---|---|
| [Inter](https://rsms.me/inter/) © 2020 The Inter Project Authors | all interface and in-world text (Regular and Bold) | `assets/fonts/Inter-Regular.ttf`, `Inter-Bold.ttf` — static instances of the variable font (opsz 14, wght 400 / 700), subset to Latin, punctuation, arrows and a few symbols | [SIL Open Font License 1.1](assets/fonts/License-inter-OFL.txt) | [google/fonts `ofl/inter`](https://github.com/google/fonts/tree/main/ofl/inter) |
| [DejaVu Sans](https://dejavu-fonts.github.io/) © Bitstream, Inc.; DejaVu changes public domain | fallback for two symbols Inter lacks (close cross, recollect arrow) | `assets/fonts/dejavu-sans-symbols-subset.ttf` — two glyphs (U+2715, U+27F3) | [Bitstream Vera license](assets/fonts/License-dejavu.txt) | [dejavu-fonts.github.io](https://dejavu-fonts.github.io/) |

## Original work

All lab equipment and consumables are original primitive geometry / code-built visuals made for this project, not third-party art:

- blood tubes (gold SST, lavender EDTA, light blue citrate), balance tube, sample cup, rack
- centrifuge body, lid, rotor and slots
- pipette with plunger and liquid column
- analyzers (chemistry, hematology, coagulation), scanner, printer, microscope
- specimen smear cells, charts, tables, and all interface chrome

No paid asset pack is included or required. Everything third-party is CC0 or under an open font license listed above.