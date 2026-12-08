# TGIANN Hold Hands

[![TGIANN Hold Hands](https://dunb17ur4ymx4.cloudfront.net/packages/images/6712de7aa1257455836f840a636c68ca52a859c8.gif)](https://www.youtube.com/watch?v=4tCCMfxXSnU)

[Watch the video](https://www.youtube.com/watch?v=4tCCMfxXSnU) · [tgiann.com](https://www.tgiann.com/package/fivem-hold-hands) · [Documentation](https://tgiann.gitbook.io/tgiann/scripts/tgiann-hold-hands) · [Discord (support)](https://dc.tgiann.com/)

Hold hands and walk arm in arm on a FiveM roleplay server. A player holds a hand out, another one takes it, and the
two walk together: the one who stands still walks along at the partner's pace, the hands let go when the two walk
apart and are taken again when they come close side by side. The arms are custom clips corrected every frame by the
game's arm IK, so the hands meet on any walk style and on both freemode models.

Licensed under the [GPL-3.0](LICENSE). Free to use, change and share, also on paid servers.

## Features

- **Hold a hand out:** the right, the left or both (face to face). The player next to you sees "Take hand" and takes
  it with the other hand.
- **Arm in arm:** hold an arm out and the other one takes it, or switch a pair holding hands to arm in arm from the
  menu. While walking, the one led is attached beside the partner, so the two never drift apart.
- **Walking along:** the partner who stands still follows at the leader's pace: walk, run and sprint, also round corners.
- **Let go and take hold again:** the hands let go when the wrists get too far apart (or one goes round to the other
  side), and are taken again on their own when the two come close side by side within a few seconds. A ring shows
  the time left.
- **Always let go** in a vehicle, in water, while falling, ragdolled or dead, and (optionally) when a weapon is drawn.
- **Hand menu:** a short press of the hand key holds out the hand facing the nearest player; holding it opens a menu
  with every action. The hand key shows at the bottom right always, or only while holding hands (admin panel).
- **In-game admin panel** (`/handsadmin`): distances (set with rings around you), walking together, letting go, the
  arm IK, keys and the chat command. Changes reach every player at once.
- **Light on the network:** pairs and held out hands are player statebags; every client aims the arms itself, so
  nothing about the arms goes over the network.
- English and Turkish.

## Requirements

- OneSync.
- [ox_lib](https://github.com/overextended/ox_lib).
- [tgiann-lib](https://github.com/TGIANN/tgiann-lib) (free and open source, LGPL-3.0).

## Installation

1. Download `tgiann-hold-hands.zip` from the [latest release](../../releases/latest) (or get it free on
   [tgiann.com](https://www.tgiann.com/package/fivem-hold-hands), which sends it to your Cfx.re Portal) and put
   `tgiann-hold-hands` in your resources folder.
2. Add to `server.cfg`, after its dependencies:

   ```cfg
   ensure ox_lib
   ensure tgiann-lib
   ensure tgiann-hold-hands
   ```

3. In game, `/handsadmin` opens the admin panel (ace `command.handsadmin`, `group.admin` by default).

The full guide (admin panel settings, common problems, the language file) is in the
[documentation](https://tgiann.gitbook.io/tgiann/scripts/tgiann-hold-hands).

## Controls

| Default key | Does |
|---|---|
| `K` (press) | Holds out the hand facing the nearest player, or lowers it |
| `K` (hold) | Opens the hand menu: scroll to pick, let go of the key to do it |
| `E` | Takes the hand held out to you |
| `X` | Lets go of every hand and lowers a held out one |

Players can change the keys in the GTA settings (FiveM key bindings). The chat command `/hand` does the same:
`/hand`, `/hand left`, `/hand right`, `/hand both`, `/hand arm`, `/hand release [left | right]`.

## For developers

- `LocalPlayer.state.holdingHands` is `true` on the client while the player holds or holds out a hand (local only,
  not sent over the network).
- With [tgiann-emotes](https://www.tgiann.com) running, hands up and pointing are blocked meanwhile, and a player with
  their hands up cannot take a hand.
- `config.debug` in `configs/config.lua` prints the pair changes and draws the IK targets.

## Contributing

Issues and pull requests are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Code: [GPL-3.0](LICENSE). You may use, change and share it, also on paid servers; a version you share must stay open
source under the same license.
