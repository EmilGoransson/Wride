# Wride

Call a summon like a ride on WoW Forever: see which Warlocks are online, where they are and what they charge, and request one with a click.

Wride is a small, uncluttered version of [Wyft](https://github.com/tidewarden/Wyft), made mainly for riders. Warlocks can still drive with it.
It uses the same network as Wyft and [Wuber](https://www.curseforge.com/wow/addons/wuber), so players of all three can see and book each other.

| Ride | Map |
| :---: | :---: |
| <img src="docs/ride.png" width="340" alt="The Ride tab: a search box and a list of Warlocks, each with a place, a price and a Request button"> | <img src="docs/map.png" width="340" alt="The Map tab: Kalimdor and the Eastern Kingdoms side by side, with a pin for every Warlock"> |
| Every Warlock with their place and price | Where they are, on both continents |

## How it differs from Wuber

Wride is a lightweight Wuber: it clears away the clutter and keeps the part that works like Uber. Find a Warlock, request a ride, follow it and pay.

- **A clean world map.** Nothing is added to the game's own map. The Warlocks are on a Map tab in Wride's window instead.
- **One small window** in a still, dark glass style, with no animations. The minimap button can be hidden.
- **No extras.** Flight comparison, tips, weekly recap, Wrapped, trips and earnings pages, badges, nameplate effects, themes, food delivery (Eats) and Stowaways are gone.
- **No VIG or founder perks.** No VIG badge or place above cheaper drivers, no special founder characters, no starter list of drivers contacted first, and no hidden lists of names.
- **No "newer Wuber" notices.**

It also adds two things that help you choose:

- A numbered pin where several Warlocks stand together. Click it to compare them all, with the cheapest free one marked.
- The reason a Warlock can't take you right now: busy, paused, riders waiting or a full group.

The perks and notices were already removed in Wyft, which Wride is built on.

## Install

1. Download the `Wride` zip from [Releases](https://github.com/EmilGoransson/Wride/releases/latest).
2. Put the `Wride` folder in `World of Warcraft\_forever_\Interface\AddOns\`.
   `Wride.toc` must be directly inside it: `AddOns\Wride\Wride.toc`.
3. Restart the game and tick **Wride** in the AddOns list.
4. Untick **Wyft** and **Wuber**. Only run one of the three at a time. If another one is still on when you log in, Wride offers to turn it off for that character. After "Not now", a line at the bottom of the window reminds you until the next login. "Don't show again" ends both for that addon.

To update, delete the old `Wride` folder and put the new one in its place. Your settings are stored elsewhere and are kept.

**Coming from Wuber?** Log in once with both Wuber and Wride on. Your achievements, ride history, favourites and driver stats are copied. Then turn Wuber off: Wride asks you once the copy is made.

**Coming from Wyft Light or Wuber Light?** Those are Wride's old names. Install Wride beside the old `WyftLight` folder and log in once with both on: your settings and history are copied. Then log out and delete the `WyftLight` folder.

## Use

Type `/wride` (or `/wyft`) or click the minimap button. `/wride <place>` searches for a place. You can also set a key in the game's Key Bindings, under Wride. The round button beside the close button asks every Warlock for fresh details.

- **Ride**: search for a place or a Warlock and click Request. Your ride is then followed here, step by step.
- **Map**: every Warlock on a map of both continents. Point at a zone to see its name and light it up, click it to open it with its roads and towns, right-click to go back. Click a pin to see who is there: one Warlock's row shows on the map, several are listed under it.
- **Drive** (Warlocks and their crews): open or close, your place and price, your advert, crew and riders.
- **Settings**: window size, glass, colours (Wride Blue, WoW Forever, Moonlight or a theme of your own), sounds, minimap button, price limit and automatic whispers. The many-coloured dot is your own theme: click it, click a part in the small picture, then pick a colour.

When your driver opens a trade, Wride shows what to pay. It never puts gold in a trade and never accepts one: you do that yourself.

## Good to know

- Warlocks who can take you now are listed first, then by price. One who recently let you down is listed lower.
- Favourites copied from Wuber are asked first when you request a place instead of a particular Warlock. Wride has no button to add new ones.
- During WUBER HOUR (shown as WRIDE HOUR), drivers can choose to join in with a capped price.
- Players on Wuber still see Wuber's own ranking.
- Some chat lines keep the `[Wuber]` tag, so that the addons recognise each other.

## Credits and license

- Wride (first released as Wyft Light, and briefly as Wuber Light) by EmilGoransson, modified since 30 Dec 2026. It is an independent fork, not made or endorsed by the authors of Wuber or Wyft.
- Based on [Wyft](https://github.com/tidewarden/Wyft) 1.0.6 by tidewarden.
- Which is based on [Wuber](https://www.curseforge.com/wow/addons/wuber) 2.9.31 by Anita Lift.

All three are under GPL-3.0. See [LICENSE](LICENSE).

- The table of zone map details ([Data/MapPieces.lua](Data/MapPieces.lua)) is from [OpenMap](https://github.com/openmap-world/openmap), Copyright (c) 2026 OpenMap contributors, under the MIT license. Its text is in that file. You don't need OpenMap.
