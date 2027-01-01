# Changelog

Each version's part of this file becomes the text of its release on GitHub.

## Unreleased

**Fixes**
- Ride, Drive and Settings have the same margins as the Map tab, and so has the row of buttons at the top. The list of Warlocks ends where the map does

## 1.2.0

**New**
- On the Map tab, the zone under the pointer lights up and a tooltip shows its name
- An opened zone shows its roads, towns and place names, also where you haven't been, and is zoomed in to fill the map. With a list of Warlocks open under it too, as far as the whole zone still fits
- Three colour themes, under "Colours" in Settings: Wride Blue (as before), WoW Forever and Moonlight
- My theme, the last dot under "Colours": pick the colours of the panels, buttons, text, map, pins and more yourself. Click a part in the small picture, then a colour. "More colours" opens the game's colour wheel, and "Start from" copies one of the three themes. It is saved for all your characters
- A notice when you log in with Wuber, Wyft, Wyft Light or Wyft Lightweight on too, since Wride can't work properly beside them. One click turns them off for that character. It waits until your old data is copied, and until you are out of combat and have no ride under way
- After "Not now" on that notice, a banner at the bottom of the window says the other addon is still on, with a button to turn it off. "Don't show again" ends both for the addons that are on

**Changed**
- The map is larger, with the same narrow room round it as over the tabs, and both continents have the same scale. An opened zone has the larger room too
- Click a single Warlock's pin and their row shows on the map, which keeps its size. The row moves to the top when it would cover the pin or your own dot
- "Pick a driver" is gone. When there is nobody to show, or you have a ride under way, a small label on the map says so

## 1.1.3

**New**
- A round refresh button beside the close button, at the same place on every tab. It asks every Warlock for their place, price and state

**Fixes**
- The cross of the close button, and the - and + in Settings, sit in the middle

## 1.1.2

**Changed**
- The addon is now called Wride, and its folder is `Wride`. Coming from Wyft Light or Wuber Light: install Wride beside the old `WyftLight` folder and log in once with both on, so your settings and history are copied. Then log out and delete the `WyftLight` folder
- `/wride` opens the window. `/wyft` and `/ride` still work
- You still see and book everyone on Wyft and Wuber
- It is an independent fork, not made or endorsed by the authors of Wuber or Wyft

**New**
- A new icon for the AddOns list and the minimap button, in the same style as the window

## 1.1.1

**Fixes**
- "Accept summon" goes away once you accept, and the window notices when you've landed
- Your first click on Request after a search now counts
- `/wyft <place>` shows the list during and after a ride
- The Wyft window comes to the front when you open the world map
- No more error on the Map tab with a Warlock near the edge of a continent
- The Map tab shows the whole southern coast of both continents
- Two raincheck offers are shown one after the other
- The Glass setting is kept after a reload
- Warlocks: no invisible Advertise button, and rainchecks have their own button

**New**
- Warlocks who can't take you now say why: On a ride, In a group or Offline

## 1.1.0

First release of Wyft Light: a small, still, glass-style window for getting a summon, with a Map tab that shows where each Warlock's ride lands.
