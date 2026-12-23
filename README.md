# Egg Opening Simulator (WIP)

*No official name yet, I'll find one someday.*

A small incremental game made with **Godot 4.6** where you open eggs to get pets. Equipped pets give you bonuses, bonuses let you open more eggs faster, and so on. Basically my own take on all those "simulator" games you find on Roblox.

It's a personal project, I'm the only one working on it, and it's not meant to be sold. I'm not a pro dev, so don't expect perfect code, I'm learning as I go.

**The game is online only**: you need an account, and the server rolls the pets and keeps your progress. This repo is the game client, the server code lives in its own private repo. Updates are mandatory: the server refuses older versions of the game, even in the middle of a session.

## What's in the game right now

- **Eggs** : open 1, open max, or auto-open. Each egg has its own pet pool and drop chances. When a long auto-open ends, a recap shows the rarest pets you kept.
- **Pets** : every pet has a rarity and a type (Classic, Golden, Rainbow, Glitch, Virus). Rarer types have a shader effect and better stats.
- **Team** : equip pets to boost your coins/s, gems/s and luck. Save up to 5 teams and switch between them.
- **Fusion** : 10 pets of the same type make 1 pet of the next type.
- **Index** : keeps track of every pet you discovered, with rewards when you complete an egg. New finds get a badge, and secret pets never count against you.
- **Gem shop** : permanent upgrades (team slots, saved teams, hatch amount, hatch speed, luck, coin multiplier, inventory size, offline rewards).
- **Achievements** : tiers and one-off feats that give gems, a title to show off, and permanent luck for the hardest ones.
- **Auto-delete** : pick which rarities/types get deleted automatically when hatched.
- **Lock** : protect a pet you want to keep. Every copy of it, even the ones you hatch later, can't be deleted (auto-delete included) or fused until you unlock it.
- **Offline rewards** : once unlocked, the game keeps hatching while it's closed.
- **Account** : sign up with a username, an email and a password, then find your progress on any PC. You can change the password or delete the account (and everything with it) from the main menu.
- **Stats page, options, in-game menu**, the usual stuff.

## Content

| Egg | Cost | Pets (common → secret) |
| --- | --- | --- |
| Basic Egg | 10 coins | Cat, Rabbit, Bee, Fox, Phoenix, Dragon, + 1 secret |
| Mystic Egg | 2,500 coins | Owl, Wolf, Golem, Unicorn, Griffin, Hydra, + 1 secret |

Only Cat, Rabbit and Bee have a real 3D model so far. Every other pet uses the egg model as a placeholder until I make (or find) proper ones. Eggs, pets, chances and prices all come from the server when the game starts, so new content (3D models included) shows up without downloading the game again.

## Controls (PC)

| Key | Action |
| --- | --- |
| `E` | Open 1 egg |
| `R` | Open the max amount of eggs |
| `T` | Toggle auto-open |
| `F` | Open / close the inventory |
| `Esc` | Menu (the game keeps running behind it) |

No touch controls yet, so it's keyboard only for the moment.

## Running it

1. Install [Godot 4.6](https://godotengine.org/download) (standard version, no .NET needed).
2. Clone the repo and open `project.godot` in the editor.
3. Tell the game which server to use: create a `server_address.json` file next to `project.godot` (it's git-ignored, and exported with the game):
   ```json
   {"address": "https://your-server.example"}
   ```
   Without it, the game looks for a server on your own PC (`http://127.0.0.1:8080`). You can also start the game with `--server=<address>`. Only `https://` is accepted, except for a server on the same PC.
4. Press F5.

Builds are not stored in the repo anymore. When there's something worth sharing I'll put it in the GitHub Releases.

## Known issues

The game is playable but far from clean. A full audit was done recently and the worst gameplay bugs are fixed now (unequipping pets, "Fuse All" breaking the team, the empty screen when auto-open ran out of coins, saves getting corrupted on a crash). What's still not great:

- the UI is only made for 16:9 landscape, portrait is unusable
- no touch controls at all
- no way to get a forgotten password back by yourself
- most pets still use a placeholder model

## Roadmap

Roughly in this order:

1. ~~**Bug fixes** on the current local version.~~ Done.
2. ~~**Code cleanup** so the game logic is separated from the UI (needed for the server part).~~ Done, every player action goes through a `Backend` layer.
3. **Responsive UI + mobile** : landscape and portrait, touch controls, Android build. *(on hold for now)*
4. ~~**Authoritative server** : pet rolls and saves handled by a server (Python / FastAPI + SQLite) so nothing can be cheated or lost client-side.~~ Done, the old local saves are not used anymore.
5. **Actual content** : real pets, more eggs, balancing. *(in progress: second egg and named pets are in, 3D models still missing)*

## Project layout

```
Assets/    3D models and textures
Scenes/    Godot scenes (.tscn)
Scripts/   GDScript (.gd)
Shaders/   pet type effects (.gdshader)
style/     UI style resources
```

## Contributing

I would love your help! Contribute by forking the repo and opening pull requests.
