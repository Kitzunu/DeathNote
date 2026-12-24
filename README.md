# DeathNote

A World of Warcraft addon for **WoW Forever** that remembers who killed you in the open world, warns you when they are near, and crosses them out once you get your revenge.

## Install

1. Download `DeathNote-x.y.z.zip` from the [latest release](https://github.com/Kitzunu/DeathNote/releases/latest).
2. Unpack it into `World of Warcraft\_forever_\Interface\AddOns\`, so that you get a folder named `DeathNote` there. When updating, replace the old folder. Your records are stored elsewhere and are kept.
3. Restart the game and tick **DeathNote** under AddOns on the character screen.
4. Turn on enemy nameplates (default key: `V`). Without them you are only warned about players you target, focus or mouse over.

Open the window with the minimap button or `/dn`.

## Features

### The Death Note
- Writes down everyone who kills you in the open world: first and last name, level, number of kills, last kill date and zone.
- Marks **gankers**: players who kill you 3 times in one day, or who are 5 or more levels above you. Both limits can be changed.
- Warns you in chat and puts a skull over their head when someone from the note is nearby.
- Crosses a name out when you kill them, help kill them, or when your group does in the open world, with an on-screen banner and a sound.
- **Titles:** killers rise from Nuisance (2 kills) to Menace (4), Nemesis (6) and Archenemy (10).
- **Last words:** write your own note on a killer. You see it the next time they are near.

### Rivalries and statistics
- **Statistics:** kills, assists and deaths per player, with open world and battlegrounds/arenas counted separately.
- **Rivalry card:** click a player in the window to see the score between you, where and with what they usually kill you, and how often you crossed them out.
- **Avenged:** every name you crossed out, when, and how long revenge took.
- **Kill streaks:** announced at 3, 5, 7 and 10 kills without dying, then every 5. Killing someone who killed you 3 or more times in a row is a **Shutdown**.
- **NPCs:** deaths per creature and per instance, with awards for the worst of them.

- **Classes:** which class kills you most, and which you beat.
- **Tooltips:** hover over a player to see your history with them.

### Showing off
- **Wanted poster:** a poster of a killer, made for screenshots. Open it from their rivalry card or with `/dn poster`.
- **Weekly recap:** your kills, deaths, crossed out names and nemesis of the week. Last week's result is posted in chat when a new week starts.
- **Achievements:** 16 to earn, such as Cold Revenge, Giant Slayer and Clean Slate. See the Trophies tab.
- **Looks:** five window themes and four skulls to choose from in the options.

### The window
- **Search:** type a name, zone or anything else shown in the list.
- **Sorting:** click a column title to sort by it, and click again to reverse.
- **Show all characters:** adds up the records of all your characters.

### Your other characters
Each character keeps its own records, but they work together: you are also warned about players in your other characters' DeathNotes, and killing one crosses them out there too. You can turn this off in the options.

### Friends and bounties
Link with friends who also use DeathNote. Both sides have to agree.

- **Death announcements:** when a player kills a linked friend in the open world, you are told in chat. Deaths in battlegrounds and arenas are not sent.
- **Bounties:** when a linked friend is ganked, you are told, and the killer goes into your DeathNote with a bounty. Kill them and your friend hears about it.
- **Shared sightings:** when a linked friend sees someone from your DeathNote, you are told where.
- **Most wanted:** the player hunted by the most of you gets a golden skull.
- **Leaderboard:** who avenged the most friends this week is the **Top Bounty Hunter**. Weeks start on Monday (UTC).

To link, target your friend and click **Link target** in the Friends tab, or type `/dn link First Last`.

## Commands

| Command | What it does |
|---|---|
| `/dn` | Open or close the window |
| `/dn options` | Open the options |
| `/dn week` | Show the weekly recap |
| `/dn poster` | Wanted poster of your target, or of whoever killed you last |
| `/dn update` | Show the download link |
| `/dn backup` | Export or import your records |
| `/dn add` | Add your target by hand |
| `/dn remove First Last` | Remove a name by hand |
| `/dn note Text` | Set last words for your target, or for whoever killed you last. No text removes them |
| `/dn link First Last` | Ask a friend to link. Without a name: your target |
| `/dn unlink First Last` | Stop sharing with a friend |
| `/dn gankkills N` | Kills in one day that count as ganking (default 3) |
| `/dn ganklevels N` | Levels above you that count as ganking (default 5) |
| `/dn minimap` | Show or hide the minimap button |
| `/dn sound` | Turn the revenge sound on or off |
| `/dn recap` | Print the raw data of your last death, for bug reports |
| `/dn help` | List the commands |

## Options

Open them with the **Options** button in the window, `/dn options`, or the game's own Options > AddOns > DeathNote. They apply to all your characters. You can change:

- the theme and the skull
- what counts as ganking
- whether friends are told about every death, or only about ganks
- whether assists cross a name out, and whether to hunt for your other characters
- the size of the skull, tooltips, the banner, the sound and the minimap button
- which chat messages you see. Kills, deaths and streaks are quiet in battlegrounds and arenas unless you turn that off. They are still recorded.

## Updates

Addons cannot reach the internet, so DeathNote cannot look at GitHub by itself. Instead, copies of DeathNote tell each other their version through your guild, your group and your linked friends. When someone has a newer version, you are told in chat and an **Update!** button appears in the window.

If nobody around you has the new version yet, you will not hear about it. To be sure, choose **Watch > Custom > Releases** on GitHub to get a notification for every release.

## Backup

`/dn backup` turns the records of all your characters and your options into text. Press **Export**, copy the text with `Ctrl+C` and keep it in a file. To restore it, for example on a new PC, paste it in the same window and press **Import**.

Importing replaces the records of the characters in the backup. Characters that are not in it are kept. The text contains your character names, friends and everyone in your DeathNote, so think before you share it.

## What linked friends can see

Linking shares the following with that friend:

- the player IDs of up to 100 people in your DeathNote, so your friend's addon can recognise them
- your open world deaths to players: the killer, their class and level, and the zone. For ganks also the time and how often they killed you
- your zone and map position at the moment you see someone your friend is hunting
- how many bounties you have claimed
- your DeathNote version. Your guild and group can see this too

`/dn unlink First Last` stops it.

## Good to know

- **The skull is only visible to you.** The game does not let addons set real raid markers.
- **Kills** are killing blows by you, your pet, or your totems and guardians. Only these count for streaks and the leaderboard.
- **Assists** are players you were fighting, or got an honorable kill for, when someone else landed the killing blow. A hunter only counts with an honorable kill, because they may be feigning death.
- **Indirect deaths:** if a pet, a fall or your own spell finishes you, the player who did the most damage to you gets the blame.
- **Hidden names:** the game can hide names in battlegrounds, arenas and dungeons. DeathNote tries again afterwards. Battleground and arena kills or deaths that stay hidden are counted as "Names hidden by the game".
- **Offline friends:** gank news waits up to 7 days and is delivered when you are both online.
- **Links are per character:** link again on your other characters.
- **After updating from 1.2 or older,** log in once on each character so its records are included.
- **Trial accounts** cannot send addon messages, so linking does not work for them.

## Reporting a problem

Open an issue with the error text and what you were doing. If a death was recorded wrongly, type `/dn recap` right after it and include what it prints.

## License

[MIT](LICENSE)
