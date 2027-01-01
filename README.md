## Overview

The Epsilon Package ( short: ɛ ) is plug-in package for the Natural Selection 2 mod [Shine](https://github.com/Person8880/Shine/wiki)

It is "something" and "almost nothing" at the same time.

It bundles a set of shine plug-ins you might find useful or useless. Decide yourself ;)

The Steam Workshop ID is: **[c6fbbb0](http://steamcommunity.com/sharedfiles/filedetails/?id=208649136)**

## Latest changes
The latest changes to the mod will be listed on the [workshop's change notes page](http://steamcommunity.com/sharedfiles/filedetails/changelog/208649136).

## Installation:
1. Download the mod from the workshop (via subscribing to it)
2. Add the Steam Workshop ID to your MapCycle.json under mods field. For more details visit the [NS2 Wiki](http://wiki.unknownworlds.com/ns2/Dedicated_Server)
3. Change the map or restart your server
4. Set up your configs

## Setting up
All Settings are stored in the config/shine/plugins folder beside all other shine plug-ins.

Details about each plug-in included in this package can be found at the given project's wiki page (see below).

### Steam API key
VACPlus, NoRookies, HiveTeamRestriction and EpsilonBadges need your own Steam API key to look up the Steam bans, playtime and badges of players. Without a key these checks are skipped. If you do not want to use a key, set `UseSteamTime` (NoRookies) or `UseSteamPlayTime` (HiveTeamRestriction) to `false`, so that the playtime counted by the game is checked instead.
1. Get a key at https://steamcommunity.com/dev/apikey
2. Set it in Shine's BaseConfig.json: `"APIKeys": { "Steam": "<your key>" }`
3. Change the map or restart your server

For details about Shine in general please visit the [Shine Wiki](https://github.com/Person8880/Shine/wiki)

## Plug-in information
These are all the plug-ins that are shipped with Epsilon Package. Use the name in brackets to enable a plug-in in the `ActiveExtensions` list of Shine's BaseConfig.json.

### Gameplay
* [Bot Manager](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Bot-Manager) (`botmanager`)
* [Custom Spawns](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/CustomSpawns) (`customspawns`)
* [Extra IPs](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/ExtraIps) (`extraips`)
* [Killstreak](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Killstreak) (`killstreak`)
* [PregamePlus](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/PregamePlus) (`pregameplus`)

### Teams and player slots
* [Enforce Team Sizes](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Enforce-Team-Sizes) (`enforceteamsizes`)
* Epsilon Shuffle (`epsilonshuffle`): corrects how the shuffle of Shine (`voterandom`) searches for balanced teams, so a shuffle on a full server no longer makes it stand still for a moment. Keep `voterandom` enabled. Its settings stay in use, nothing has to be copied. `sh_teamstats` tells players that the shuffle was changed. Set `AverageSkillFirst` to `true` to keep the difference in average skill below about 75 where possible, even if that leaves the teams mixed differently. This matters most on small servers with one very good player, and is not tested in real rounds yet. On bootcamp servers that shuffle also skips everybody who is not a rookie. With this plugin it handles everybody who can play there. Needs NS2 build 348
* [Hive Team Restriction](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Hive-Team-Restriction) (`hiveteamrestriction`)
* [NoRookies](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/NoRookies) (`norookies`)
* [Ready Room Queue](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Ready-Room-Queue) (`readyroomqueue`)

### Administration
* [Custom Text Commands](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Custom-Text-Commands) (`customtextcommands`)
* [Disable Vanilla Votes](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Disable-Vanilla-Votes) (`disablevanillavotes`)
* Discord Relay (`discordrelay`): mirrors chat between the server and a Discord channel. Needs the ns2-discord-relay service, its readme explains the setup
* [Epsilon Badges](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Epsilon-Badges) (`epsilonbadges`)
* [Password Reset](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/PasswordReset) (`passwordreset`)
* [User Report](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/User-Report) (`userreport`)
* [VACPlus](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/VACPlus) (`vacplus`)

### Stats and logging
* [Auto Perf Profile](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Auto-Perf-Profile) (`autoperfprofile`)
* [Map Stats](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Map-Stats) (`mapstats`)
* [NS2Panel](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/NS2Panel) (`ns2panel`)
* [Verbose Logging](https://github.com/GhoulofGSG9/Shine-Epsilon/wiki/Verbose-Logging) (`verboselogging`)

## Source Code and Issue tracker

Both can be found at the project's [Github repo](https://github.com/GhoulofGSG9/Shine-Epsilon). Any kind of issue reports or pull request are welcomed.

How to test a change is described in [TESTING.md](test/TESTING.md).
