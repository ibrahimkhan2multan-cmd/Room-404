# ROOM 404

A 3D psychological horror game for Android, built with Godot 4.7. Play alone or with up to 3 friends on the same Wi-Fi.

## Get the APK
Open **Actions**, pick the latest green **Build APK** run, download **ROOM-404-apk**, unzip and install.

## Chapter 1: The Fourth Floor
Your friend Mira says she is in Room 404. Restore the power, work out the safe code from what she painted on the walls, and get into a room that should not exist.

The Tenant listens for running, sees a lit torch from further away and grows suspicious before it is sure (watch the eye at the top of the screen). It opens doors, searches where it lost you, and cannot see into a wardrobe unless it watched you climb in. Three catches ends the game.

## Controls
Left side: move. Right side: drag to look. Right buttons: USE (the label changes with what you look at), torch, run, crouch. Top right: journal and pause.
Desktop: WASD, right-drag, E, F, Shift, C, J, Esc.

## Settings
Look speed, volume, graphics (Low / Medium / High; torch shadows only on High), 30 or 60 fps limit, frame-rate display and vibration. They are remembered.

## Wi-Fi co-op
One player taps **Host Wi-Fi game**; the others tap **Join Wi-Fi game** on the same Wi-Fi or hotspot. If the host is not listed, type the IP it shows. The team shares items, notes and catches. A Wi-Fi game does not pause.

## Status
| Part | State |
|---|---|
| Chapter 1, solo | Tested by an automated playthrough |
| Co-op | Tested with two processes on one computer, **not on two phones** |
| Android build | Installed and run on a virtual Android 14 phone by CI |
| Frame rate and touch feel on a Hot 60i | **Not tested on a real phone** |
| Chapters 2+ | Not started |
| Art | Original models, textures and sounds made by the scripts in `art/`; stylised, not photoreal |
| Saving progress | Not implemented |

## Art
The files in `assets/` are generated. To rebuild them, run the scripts in `art/` with Python 3.11, `bpy`, `numpy`, `scipy` and `pillow`.

## Tests
    godot --headless --path . --import
    godot --headless --path . -s res://tests/test_game.gd
    godot --headless --path . -s res://tests/test_lan.gd -- host &
    godot --headless --path . -s res://tests/test_lan.gd -- join
