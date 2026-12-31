# ROOM 404

A 3D psychological horror game for Android, built with Godot 4.7. Play alone or with up to 3 friends on the same Wi-Fi.

## Get the APK
Open **Actions**, pick the latest green **Build APK** run, download **ROOM-404-apk**, unzip and install.

## Chapter 1: The Fourth Floor
Your friend Mira says she is in Room 404. Restore the power, work out the safe code from what she painted on the walls, and get into a room that should not exist.

The Tenant hears running, sees your torch from further away, and cannot see into a wardrobe unless it watched you climb in. Three catches ends the game.

## Controls
Left side: move. Right side: drag to look. Buttons: USE, LIGHT, RUN (toggle), CROUCH, pause.
Desktop: WASD, right-drag, E, F, Shift, C, Esc.

## Wi-Fi co-op
One player taps **Host Wi-Fi game**; the others tap **Join Wi-Fi game** on the same Wi-Fi or hotspot. If the host is not listed, type the IP it shows (some phones block discovery). The team shares items and catches.

## Status
| Part | State |
|---|---|
| Chapter 1, solo | Tested by an automated playthrough |
| Co-op over ENet | Tested with two processes on one computer, **not yet on two phones** |
| Performance and touch feel | **Not yet tested on a real phone** |
| Chapters 2+ | Not started |
| Art | All textures, models and sounds are generated in code; not photoreal |
| Saving progress | Not implemented |

## Tests
    godot --headless --path . --import
    godot --headless --path . -s res://tests/test_game.gd
    godot --headless --path . -s res://tests/test_lan.gd -- host &
    godot --headless --path . -s res://tests/test_lan.gd -- join
