# Bellwright Mods

Two mods for Bellwright dedicated servers. Both are installed on the server only: players install nothing.

| Mod | What it does |
|---|---|
| **Companion Fast Travel** (`Companion_Fast_Travel`) | Your companions come with you when you fast travel from an ordinary signpost. |
| **Villager Fast Travel** (`Villager_Fast_Travel`) | Villagers in your settlements use the signposts on long walks. |

They are independent, so you can use either or both. Both are in beta. They edit no game files.

## What you need

- A Bellwright dedicated server on Windows, and access to its files.
- [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases) (`UE4SS_v4.0.0.zip`).

Tested with server build 27321486 (Unreal Engine 5.7.4, December 2026).
Not tested: Linux/Proton servers, single player, or co-op hosted from inside the game.

## Install

1. Stop the server and back up your world (the `Saved\SaveGames` folder).
2. Extract `UE4SS_v4.0.0.zip` into the server's `Bellwright\Binaries\Win64` folder. You should now have `dwmapi.dll` and a `ue4ss` folder there.
3. In `ue4ss\UE4SS-settings.ini`, under `[EngineVersionOverride]`, set:
   ```ini
   MajorVersion = 5
   MinorVersion = 7
   ```
4. Copy the `Companion_Fast_Travel` and/or `Villager_Fast_Travel` folder from this repository into `ue4ss\Mods`.
5. Replace the contents of `ue4ss\Mods\mods.txt` with a line for each mod you copied:
   ```
   Companion_Fast_Travel : 1
   Villager_Fast_Travel : 1
   ```
   The other mods listed there come with UE4SS and are not needed on a server. If you already use UE4SS mods, keep your list and add these lines.
6. Start the server. `ue4ss\UE4SS.log` should contain `[Companion_Fast_Travel] Loaded` and/or `[Villager_Fast_Travel] Loaded`.

On a rented server, do the same through your host's file manager or SFTP. Some hosts do not allow extra DLL files.

## Companion Fast Travel

The folder and log name for this mod is `Companion_Fast_Travel`.

Stand by a signpost with your squad beside you and fast travel as usual. Living members of a player squad within signpost range (normally 15 m) are brought along. They appear as the loading screen closes, or just after.

- The map still says "Will travel alone". That text comes from each player's own game, which the mod does not touch.
- Companions who have wandered off, for example to find food, are left behind.
- Any player's squad members within range come along, including a friend's.
- The mod never asks the game to move other players.

## Villager Fast Travel

The folder and log name for this mod is `Villager_Fast_Travel`.

When signposts would make a villager's trip at least 75 m shorter, the villager first walks as far as the nearest signpost would be, then continues from the signpost nearest the destination.

- Only workers, villagers and transporters from player settlements, alone and on foot. Squads, guards, riders, and anyone with a cart or led animal walk as normal.
- Only signposts that players can currently use.
- Villagers near a player walk as normal, and nobody arrives at a signpost with a player within 150 m, so you should not see anyone vanish or appear.
- The mod switches itself off, and says so in the log, if the game's signpost data looks different after an update or if it hits repeated errors.

Each trip is logged, for example:

```
[Villager_Fast_Travel] <name> took the signposts: 1779 m left to walk is now 309 m
```

## Switch off or remove

Stop the server first.

- One mod: delete its line from `ue4ss\Mods\mods.txt`.
- Everything: delete `dwmapi.dll` and the `ue4ss` folder. This also removes any other UE4SS mods.

A game update can stop the mods working, or stop the server starting. If that happens, switch them off as above.

## Reporting a problem

Include what happened, how many players were online, and the mod's lines from `ue4ss\UE4SS.log`. The full server log can contain player names and addresses, so do not post it publicly.

## Licence

Made by Tristan Lashmar and released under the [MIT License](LICENSE). You may use, change and share these mods, as long as you keep the copyright and licence notice.
