# Admins and mods

These commands work the same on a Linux install (`sudo tes3mpctl ...`) and in Docker (`docker exec tes3mp tes3mpctl ...`).

## Making someone an admin

A player's account is created the first time they log in. After that:

```bash
tes3mpctl players                  # list accounts and ranks
sudo tes3mpctl admin "Player Name"     # make them an admin
sudo tes3mpctl admin "Player Name" 3   # 0 player, 1 moderator, 2 admin, 3 server owner
```

Names aren't case-sensitive. If the player is online, have them log out and back in: the server saves their account when they leave and would undo the change.

Staff can use the in-game chat commands (`/help` lists them), such as `/kick`, `/ban` and `/teleport`.

## Server-side mods (Lua scripts)

TES3MP's server is extended with Lua scripts. Most community scripts are a single `.lua` file. Install one from a link or a file:

```bash
sudo tes3mpctl script add https://github.com/<user>/<repo>/blob/main/someScript.lua
sudo tes3mpctl script add ./myScript.lua --as myScript
sudo tes3mpctl restart             # Docker: docker restart tes3mp
```

`script add` copies the file to `server/scripts/custom/`, adds the `require("custom/<name>")` line to `server/scripts/customScripts.lua`, and refuses files with Lua syntax errors or web pages saved by mistake. GitHub page links are turned into raw file links for you.

```bash
tes3mpctl script list
sudo tes3mpctl script remove someScript
```

Scripts made of several files, or that need their own config, are installed by hand: copy them into `server/scripts/custom/` and add their `require` line to `customScripts.lua` as their instructions say. Only install scripts you trust: they run with the server's permissions.

Some scripts are written for a particular TES3MP version. Check that a script supports 0.8.x before installing it, and look at `tes3mpctl logs` after restarting.

## Content files (.esp / .esm)

Plugins that change the game world must be installed by every player, and the server must allow them in `server/data/requiredDataFiles.json` (each file with its checksum, in load order). See the comments at the top of that file.

## Backups cover all of it

`tes3mpctl backup` saves world data, player accounts, the config, `scripts/custom/` and `customScripts.lua`. `tes3mpctl restore` puts all of them back.
