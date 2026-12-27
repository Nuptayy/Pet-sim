# Egg Opening Simulator (WIP)

*No official name yet, I'll find one someday.*

A small incremental game made with **Godot 4.6** where you open eggs to get pets. Equipped pets give you bonuses, bonuses let you open more eggs faster, and so on. Basically my own take on all those "simulator" games you find on Roblox.

It's a personal project, I'm the only one working on it, and it's not meant to be sold. I'm not a pro dev, so don't expect perfect code, I'm learning as I go.

**The game is online only**: you need an account, and the server rolls the pets and keeps your progress. This repo is the game client, the server code lives in its own private repo. Updates are mandatory: the server refuses older versions of the game, even in the middle of a session.

## Playing

Windows (64-bit) only for now:

1. Download `egg-opening-simulator-x.y.z-windows.zip` from the [latest release](https://github.com/Nuptayy/Pet-sim/releases/latest) (the two `update` files are for the game itself).
2. Open it, run `Egg Opening Simulator.exe` and click *Installer*. The game gets its own folder and a shortcut on your desktop, no admin rights needed. You can also play without installing it.
3. Create an account and open your first egg.

Once installed, the game updates itself: when a new version is out, it downloads it from the releases of this repo, checks that it really comes from me, then restarts. To uninstall it, delete the shortcut and the `%LOCALAPPDATA%\Programs\Egg Opening Simulator` folder.

Windows may show a "Windows protected your PC" warning the first time because the game has no (paid) Windows certificate: click *More info*, then *Run anyway*.

## What's in the game right now

- **Eggs** : open 1, open max, or auto-open. Each egg has its own pet pool and drop chances. When a long auto-open ends, a recap shows the rarest pets you kept.
- **Pets** : every pet has a rarity and a type (Classic, Golden, Rainbow, Glitch, Cosmic). Rarer types have a shader effect and better stats.
- **Team** : equip pets to boost your coins/s, gems/s and luck. Save up to 5 teams and switch between them.
- **Fusion** : 10 pets of the same type make 1 pet of the next type.
- **Index** : keeps track of every pet you discovered, with rewards when you complete an egg. New finds get a badge, and secret pets never count against you.
- **Dust and relics** : every egg you open and every pet you delete gives dust. Spend it in the workshop on permanent relics (coins, gems, rare types, dust) that evolve like the pets do, from Classic to Cosmic.
- **Gem shop** : permanent upgrades (team slots, saved teams, hatch amount, hatch speed, luck, coin multiplier, inventory size, offline rewards).
- **Achievements** : tiers and one-off feats that give gems, a title to show off, and permanent luck for the hardest ones.
- **Leaderboards** : eggs opened (all time and this week), rarest pet, coins, gems, playtime and more. Your username is always listed.
- **Player profiles** : open someone's profile from a leaderboard, the list of online players or a search, and browse their index. Private mode closes your own profile and index to others.
- **Auto-delete** : pick which rarities/types get turned into dust automatically when hatched.
- **Lock** : protect a pet you want to keep. Every copy of it, even the ones you hatch later, can't be deleted (auto-delete included) or fused until you unlock it.
- **Offline rewards** : once unlocked, the game keeps hatching while it's closed.
- **Account** : sign up with a username, an email and a password, then find your progress on any PC. You can change the password or delete the account (and everything with it) from the main menu.
- **Stats page, options, in-game menu**, the usual stuff.

## Content

| Egg | Cost | Pets (common → secret) |
| --- | --- | --- |
| Basic Egg | 10 coins | Cat, Rabbit, Bee, Fox, Phoenix, Dragon, + 1 secret |
| Mystic Egg | 2,500 coins | Owl, Wolf, Golem, Unicorn, Griffin, Hydra, + 1 secret |

Every pet of the Basic Egg has its own 3D model. The ones from the Mystic Egg still use the egg model as a placeholder. Eggs, pets, chances and prices all come from the server when the game starts, so new content (3D models included) shows up without downloading the game again.

## Controls (PC)

| Key | Action |
| --- | --- |
| `E` | Open 1 egg |
| `R` | Open the max amount of eggs |
| `T` | Toggle auto-open |
| `F` | Open / close the inventory |
| `Esc` | Menu (the game keeps running behind it) |

No touch controls yet, so it's keyboard only for the moment.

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
tools/     release script (not part of the game)
```

## Contributing

I would love your help! Contribute by forking the repo and opening pull requests.
