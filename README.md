# Wyft Light

Call a summon like a ride on WoW Forever: see which Warlocks are online, where they are and what they charge, and request one with a click.

Wyft Light is a small, uncluttered version of [Wyft](https://github.com/tidewarden/Wyft), made mainly for riders. Warlocks can still drive with it.
It uses the same network as Wyft and [Wuber](https://www.curseforge.com/wow/addons/wuber), so players of all three can see and book each other.

| Ride | Map |
| :---: | :---: |
| <img src="docs/ride.png" width="340" alt="The Ride tab: a search box and a list of Warlocks, each with a place, a price and a Request button"> | <img src="docs/map.png" width="340" alt="The Map tab: Kalimdor and the Eastern Kingdoms side by side, with a pin for every Warlock"> |
| Every Warlock with their place and price | Where they are, on both continents |

## Install

1. Download the `WyftLight` zip from [Releases](https://github.com/EmilGoransson/Wyft-Light/releases/latest).
2. Put the `WyftLight` folder in `World of Warcraft\_forever_\Interface\AddOns\`.
   `WyftLight.toc` must be directly inside it: `AddOns\WyftLight\WyftLight.toc`.
3. Restart the game and tick **Wyft Light** in the AddOns list.
4. Untick **Wyft** and **Wuber**. Only run one of the three at a time.

To update, delete the old `WyftLight` folder and put the new one in its place. Your settings are stored elsewhere and are kept.

**Coming from Wuber?** Log in once with both Wuber and Wyft Light on. Your achievements, ride history, favourites and driver stats are copied. Then turn Wuber off.

## Use

Type `/wyft` or click the minimap button. `/wyft <place>` searches for a place. You can also set a key in the game's Key Bindings, under Wyft Light.

- **Ride**: search for a place or a Warlock and click Request. Your ride is then followed here, step by step.
- **Map**: every Warlock on a map of both continents. Click a zone to open it, right-click to go back. Click a pin to see who is there.
- **Drive** (Warlocks and their crews): open or close, your place and price, your advert, crew and riders.
- **Settings**: window size, glass, sounds, minimap button, price limit and automatic whispers.

When your driver opens a trade, Wyft Light shows what to pay. It never puts gold in a trade and never accepts one: you do that yourself.

## What Wyft Light adds to Wyft

- One small window in a still, dark glass style, with no animations.
- A Map tab in that window. Nothing is added to the game's own map or minimap, apart from the minimap button, which you can hide.
- A numbered pin where several Warlocks stand together. Click it to compare them all, with the cheapest free one marked.
- The reason a Warlock can't take you right now: busy, paused, riders waiting or a full group.

To stay small, it leaves out much of Wyft's old interface: pins on the game's own maps, flight comparison, tips, weekly recap, Wrapped, trips and earnings pages, badges, nameplate effects, themes, Wyft Eats and Stowaways.

## What Wyft had already changed from Wuber

- No VIG: the signed key, its badge and its place above cheaper drivers are gone.
- No founder perks: no special characters, crown, tie-break or private directory.
- No starter list of driver names that are contacted first.
- No hidden lists: the lists that hid named characters or their summon counts are gone.
- No "newer Wuber" notices.

## Good to know

- Warlocks who can take you now are listed first, then by price. One who recently let you down is listed lower.
- Favourites copied from Wuber are asked first when you request a place instead of a particular Warlock. Wyft Light has no button to add new ones.
- During WUBER HOUR (shown as WYFT HOUR), drivers can choose to join in with a capped price.
- Players on Wuber still see Wuber's own ranking.
- Some chat lines keep the `[Wuber]` tag, so that the addons recognise each other.

## Credits and license

- Wyft Light by EmilGoransson, modified since 30 Dec 2026.
- Based on [Wyft](https://github.com/tidewarden/Wyft) 1.0.6 by tidewarden.
- Which is based on [Wuber](https://www.curseforge.com/wow/addons/wuber) 2.9.31 by Anita Lift.

All three are under GPL-3.0. See [LICENSE](LICENSE).
