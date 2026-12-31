# Egg Opening Simulator (WIP)

*No official name yet, I'll find one someday.*

A small incremental game made with **Godot 4.6** where you open eggs to get pets. Equipped pets give you bonuses, bonuses let you open more eggs faster, and so on. Basically my own take on all those "simulator" games you find on Roblox.

It's a personal project, I'm the only one working on it, and it's not meant to be sold. I'm not a pro dev, so don't expect perfect code, I'm learning as I go.

**The game is online only**: you need an account, and the server rolls the pets and keeps your progress. This repo is the game client, the server code lives in its own private repo. Updates are mandatory: the server refuses older versions of the game, even in the middle of a session.

## Playing

Windows (64-bit) only for now:

1. Download `egg-opening-simulator-x.y.z-windows.zip` from the [latest release](https://github.com/Nuptayy/Pet-sim/releases/latest) (the two `update` files are for the game itself).
2. Open it, run `Egg Opening Simulator.exe` and click *Install*. The game gets its own folder and a shortcut on your desktop, no admin rights needed. You can also play without installing it.
3. Create an account and open your first egg.

Once installed, the game updates itself: when a new version is out, it downloads it from the releases of this repo, checks that it really comes from me, then restarts. To uninstall it, delete the shortcut and the `%LOCALAPPDATA%\Programs\Egg Opening Simulator` folder.

Windows may show a "Windows protected your PC" warning the first time because the game has no (paid) Windows certificate: click *More info*, then *Run anyway*.

## What's in the game right now

- **Eggs** : 15 of them, 8 open from the start and one more with each rebirth. Open 1, open max, or auto-open. Each egg has its own pet pool and drop chances. When a long auto-open ends, a recap shows the best pets you kept, secret ones first.
- **Pets** : every pet has a rarity and a type (Classic, Golden, Rainbow, Glitch, Cosmic). Rarer types have a shader effect and better stats.
- **Team** : equip pets to boost your coins/s, gems/s and luck. Save up to 5 teams and switch between them.
- **Fusion** : 10 pets of the same type make 1 pet of the next type, and a lucky fusion skips one.
- **Index** : keeps track of every pet you discovered, type by type, framed in the color of its rarity, with a reward when you complete an egg: gems, luck, rare type luck or secret luck. New finds get a badge, and secret pets never count against you. Only the eggs you open and the fusions you make fill it, not the pets you get in a trade.
- **Secret pets** : absurdly rare, never lost, and as strong as a multiple of the best normal pet in your team, so they never get old. Every copy is numbered across all players and remembers who found it.
- **Trades** : invite an online player, pick the pets you give (secret ones too), and watch the other side update live. Both have to confirm, then you still have 5 seconds to change your mind, and any change cancels both confirmations. If a game closes or crashes before the end, the trade is cancelled on the spot and nothing is exchanged. Every trade you ever made stays in your history.
- **Dust and relics** : every egg you open and every pet you delete gives dust, one kind per pet type. Spend it in the workshop on permanent relics (coins, gems, rare types, dust) that evolve like the pets do, from Classic to Cosmic. Five more, one per kind of dust, never stop leveling up.
- **Gem Tree** : 19 linked permanent upgrades paid with gems (team slots, hatch amount, hatch speed, luck, secret luck, coins, gems, dust, inventory size, offline rewards, hatch streaks, lucky eggs, mega criticals, lucky fusions, a coin bonus for your index...). Each one opens the next.
- **Prestige** : trade your coins and normal pets for prestige points, and spend them in a tree that keeps growing: 10 nodes, then a tier you can buy once you have 5 of them, which opens the next 10.
- **Rebirth** : the last step, at the very top of the tree. It resets the prestige tree too, for coin and secret luck multipliers you keep forever, a new egg, one more tier with its 10 nodes, and automation (best team, fusions, the relics you tick, prestiges, then the prestige tree itself, starting with the nodes you tick). The last ones let you open 4 more eggs at once, track the secret pet of your choice (it drops more often), equip 5 more pets, earn more while you're away, then keep all your pets when you prestige.
- **Achievements** : tiers and one-off feats that give gems, a title to show off, and permanent luck for the hardest ones.
- **Egg mastery** : each egg has 4 tiers, at 1K, 10K, 100K and 1M opened. They give +1% coins, gems, prestige points, then secret luck, forever and whatever egg you open next, so the old eggs stay worth opening.
- **Leaderboards** : eggs opened (all time and this week), rarest pet, coins, gems, playtime and more. Your username is always listed.
- **Player profiles** : open someone's profile from a leaderboard, the list of online players or a search, and browse their index. Private mode closes your own profile and index to others.
- **Auto-delete** : for each egg, pick which pets (and which types of them) get turned into dust automatically when hatched.
- **Lock** : protect a pet you want to keep. Every copy of it, even the ones you hatch later, can't be deleted (auto-delete included) or fused until you unlock it.
- **Offline rewards** : once unlocked, the game keeps hatching while it's closed.
- **Account** : sign up with a username, an email and a password, then find your progress on any PC. You can change the password or delete the account (and everything with it) from the main menu.
- **Languages** : the game is in English. French is one click away in the options, and it switches without losing what you were doing.
- **Stats page, options, in-game menu**, the usual stuff.

## Content

| Egg | Cost | Pets (common → secret) |
| --- | --- | --- |
| Basic Egg | 10 coins | Cat, Rabbit, Bee, Fox, Phoenix, Dragon, + 2 secrets |
| Farm Egg | 100 coins | Chicken, Duck, Pig, Sheep, Cow, Horse, + 1 secret |
| Forest Egg | 1K coins | Squirrel, Hedgehog, Raccoon, Deer, Boar, Bear, + 1 secret |
| Jungle Egg | 10K coins | Frog, Parrot, Monkey, Boa, Tiger, Gorilla, + 1 secret |
| Ocean Egg | 100K coins | Crab, Clownfish, Turtle, Octopus, Dolphin, Shark, + 1 secret |
| Mystic Egg | 1M coins | Owl, Wolf, Golem, Unicorn, Griffin, Hydra, + 1 secret |
| Ice Egg | 10M coins | Penguin, Seal, Snow Fox, Walrus, Polar Bear, Mammoth, + 1 secret |
| Dinosaur Egg | 100M coins | Dodo, Triceratops, Stegosaurus, Pterodactyl, Raptor, T-Rex, + 1 secret |

The 7 others open one rebirth at a time, I'm not spoiling them here.

Every pet and every egg has its own 3D model. Eggs, pets, chances and prices all come from the server when the game starts, so new content (3D models included) shows up without downloading the game again.

## Controls (PC)

| Key | Action |
| --- | --- |
| `E` | Open 1 egg |
| `R` | Open the max amount of eggs |
| `T` | Toggle auto-open |
| `F` | Open / close the inventory |
| `Esc` | Close the open menu, or open the pause menu (the game keeps running behind it) |

No touch controls yet, so it's keyboard only for the moment.

## Known issues

- the UI fits any landscape screen, but everything is tiny in portrait
- no touch controls at all
- no way to get a forgotten password back by yourself
- no sound at all

## Roadmap

Already done: the server that rolls the pets and keeps your progress, 15 eggs with a 3D model for each of their pets, prestige and rebirth, relics, achievements, leaderboards, trades.

Next, roughly in this order:

1. **Reasons to come back every day** : a daily wheel, a login reward, hatching effects.
2. **Your own pets** : give them a name.
3. **Combat** : your team against others, world after world, with a boss and a chest at the end of each one.
4. **Ready for more players** : a real name for the game, a chat, gift codes.
5. **1.0** : an Android build with touch controls, played in landscape.

## Project layout

```
Assets/        3D models and textures
Scenes/        Godot scenes (.tscn)
Scripts/       GDScript (.gd)
Shaders/       pet type effects (.gdshader)
tools/         release script (not part of the game)
Translations/  the game in French (.po)
```

## Contributing

I would love your help! Contribute by forking the repo and opening pull requests.
