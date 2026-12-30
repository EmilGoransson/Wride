-- Runs the window in a small mock client (tools/mock.lua): the Ride list, a ride from request to rating, the Drive tab with a crew and a
-- queue, the Map tab, Settings, and what combat allows. usage: lua5.1 tools/test_glass.lua [addonDir] [tocName]
local dir, toc = arg[1] or ".", arg[2] or "WyftLight.toc"
local failed = 0
local function ok(name, good, got)
	if not good then failed = failed + 1 end
	print((good and "ok   " or "FAIL ") .. name .. ((not good and got ~= nil) and ("  got: " .. tostring(got)) or ""))
end
local function eq(name, got, want) ok(name, got == want, tostring(got) .. ", want " .. tostring(want)) end

local M, W, UI, ui
-- a fresh client; class: the player's; locale: the client's language
local function start(class, locale, saved)
	for _, k in ipairs({ "WuberFrame", "WuberDriveButton", "WyftLightDB", "WuberDB" }) do rawset(_G, k, nil) end
	M = dofile(dir .. "/tools/mock.lua")
	M.me.class = class
	if locale then GetLocale = function() return locale end end
	WyftLightDB = saved
	W = M.load(dir, toc)
	M.fire("ADDON_LOADED", "WyftLight") M.fire("PLAYER_LOGIN") M.fire("PLAYER_ENTERING_WORLD", true, false)
	M.run(5)
	UI, ui = W.UI, W.Mod("Glass.State").ui
end
-- no error in the new files or the big button, no blocked protected call, no method the game lacks
local function clean(name)
	local bad = {}
	for _, e in ipairs(M.errors) do if e:find("Glass/", 1, true) or e:find("Drive/Button.lua", 1, true) then bad[#bad + 1] = e end end
	for _, b in ipairs(M.blocked) do bad[#bad + 1] = "blocked: " .. b end
	for k in pairs(M.unknown) do bad[#bad + 1] = "no such method: " .. k end
	if M.animated then bad[#bad + 1] = "an animation group was made" end
	M.errors, M.blocked, M.unknown = {}, {}, {}
	ok(name .. ": no errors, nothing blocked", #bad == 0, table.concat(bad, "\n"))
end
local function driver(name, price, dest, o)
	local d = { key = W.Key(name), name = name, addr = name, price = price, state = "open", queue = 0, ahead = 0, seats = 4, team = 3, dest = dest, service = "",
		heard = M.now, at = M.now, last = M.now }
	for k, v in pairs(o or {}) do d[k] = v end
	W.drivers[d.key] = d
	return d
end
local function rows()
	local out = {}
	for _, f in ipairs(M.frames) do if rawget(f, "request") and M.visible(f) then out[#out + 1] = f end end
	return out
end
local function names() local t = {} for i, r in ipairs(rows()) do t[i] = r.name.text end return table.concat(t, ", ") end
-- the visible plain button with this label
local function button(label)
	for _, f in ipairs(M.frames) do if rawget(f, "label") and f.kind == "Button" and M.visible(f) and f.label.text == label then return f end end
end
local function shows(text)
	for _, f in ipairs(M.frames) do if f.kind == "font" and M.visible(f) and f.text and f.text:find(text, 1, true) then return f end end
end
local function redraw(event) W.Fire(event or "DRIVERS") M.run(0.5) end

---------------------------------------------------------------------------
-- The files
---------------------------------------------------------------------------

M = dofile(dir .. "/tools/mock.lua")
local moving, lines, missing = {}, 0, {}
for _, file in ipairs(M.files(dir, toc)) do
	local h = io.open(dir .. "/" .. file, "rb")
	if not h then missing[#missing + 1] = file else
		local n = 0
		for line in h:lines() do
			n = n + 1
			local code = line:gsub("%-%-.*", "")
			if code:find("CreateAnimation", 1, true) or code:find("OnUpdate", 1, true) or code:find("UIFrameFade", 1, true) then moving[#moving + 1] = file .. ":" .. n end
			for path in code:gmatch('Media\\\\([%w_\\]+)"') do
				local p = dir .. "/Media/" .. path:gsub("\\\\", "/")
				if file:find("^Glass/") and not path:find("\\$") and not io.open(p .. ".tga") then missing[#missing + 1] = p end
			end
		end
		h:close()
		if file:find("^Glass/") then lines = lines + n end
	end
end
ok("files: every file of the toc and its media exists", #missing == 0, table.concat(missing, ", "))
ok("files: no animation or OnUpdate code is loaded", #moving == 0, table.concat(moving, ", "))
ok("files: the new UI is under 6,000 lines (" .. lines .. ")", lines < 6000)

---------------------------------------------------------------------------
-- A rider: the list
---------------------------------------------------------------------------

start("MAGE")
driver("Dear", 90000, "Ratchet") driver("Cheap", 5000, "Ratchet") driver("Gratis", 0, "Booty Bay") driver("Busy", 100, "Gadgetzan", { state = "busy" })
driver("Risky", 30000, "Gadgetzan")
local danger = UI.DangerOf
UI.DangerOf = function(d) if d and d.name == "Risky" then return 2, 120 end return danger(d) end
eq("slash: /wyft opens the window", (SlashCmdList.WYFT("") or UI.IsShown()), true)
SlashCmdList.WYFT("")
eq("slash: and closes it", UI.IsShown(), false)
ok("keys: the names of both bindings are set", BINDING_NAME_WUBER_TOGGLE and _G["BINDING_NAME_CLICK WuberDriveButton:LeftButton"] and BINDING_HEADER_WUBER == "Wyft Light")
UI.Toggle(true) redraw()
eq("list: cheapest free Warlock first, busy last", names(), "Gratis, Cheap, Risky, Dear, Busy")
local r = rows()
eq("list: a fare of 0 says FREE", r[1].price.text, "FREE")
eq("list: Busy is said", r[5].state.text, "Busy")
ok("list: ... in red", r[5].state.color[1] > 0.8 and r[5].state.color[2] < 0.6)
ok("list: the Danger badge shows on that row only", r[3].danger:IsVisible() and not r[1].danger:IsVisible())
ok("list: ... under the name", r[3].danger:GetTop() <= r[3].name:GetBottom())
ok("list: a rider sees no Drive tab", not button("Drive"))
clean("list")
SlashCmdList.WYFT("ratchet") M.run(1)
eq("search: the place first, then who goes there", names(), W.PlaceLabel("Ratchet") .. ", Cheap, Dear")
UI.SetSearch("grat") M.run(1)
eq("search: by name", names(), "Gratis")
UI.SetSearch("") M.run(1)
driver("Cheap", 200, "Ratchet") driver("Gratis", 60000, "Booty Bay") redraw()
eq("list: a new price moves the row", names(), "Cheap, Risky, Gratis, Dear, Busy")
driver("Cheap", 5000, "Ratchet") driver("Gratis", 0, "Booty Bay") redraw()
clean("search")

---------------------------------------------------------------------------
-- A rider: request and cancel, out of combat and in it
---------------------------------------------------------------------------

M.run(3)
local hit, did = M.click(rows()[2].request)
eq("request: the secure button takes the click", hit.name, "WuberRequestButton")
eq("request: its whisper goes to that driver", did, "/w Cheap WTB summon to Ratchet for 50s")
eq("request: the ride is asked for", W.ride and W.ride.state, "requesting")
eq("request: nothing is left on the button after it", hit.attrs.macrotext or "", "")
M.run(2)
ok("request: the ride replaces the list", #rows() == 0 and shows("Finding your driver"))
local before = shows("Waiting for Cheap").text
M.run(3)
ok("request: the countdown is plain text that counts", shows("Waiting for Cheap").text ~= before)
hit, did = M.click(button("Cancel request"))
eq("cancel: the secure button takes the click", hit.name, "WuberCancelButton")
ok("cancel: the driver is told", did and did:find("^/w Cheap "), did)
ok("cancel: the ride is over", not W.ride or W.ride.state == "cancelled")
W.ClearRide() redraw("RIDE")
clean("request")

M.mouse = nil M.run(30)
M.combat(true) M.run(1)
hit = M.click(rows()[2].request)
ok("combat: Request still works, on the plain button", not hit.name and W.ride and W.ride.state == "requesting", hit.name)
M.run(2)
hit = M.click(button("Cancel request"))
ok("combat: so does Cancel", not hit.name and (not W.ride or W.ride.state == "cancelled"), hit.name)
UI.SelectTab("Settings") UI.Toggle(false) UI.Toggle(true) UI.SelectTab("Ride")
WuberFrame.scripts.OnDragStart(WuberFrame) WuberFrame.scripts.OnDragStop(WuberFrame)
M.run(2) M.combat(false) M.run(2)
if W.ride then W.ClearRide() end
clean("combat")
-- a fight that begins while the secure button lies under the pointer: it is put away and holds nothing
UI.Toggle(true) redraw()
M.run(30) M.mouse = nil
local req = rows()[2].request
M.mouse = req M.script(req, "OnEnter") M.run(1)
ok("combat: (the secure button is up)", WuberRequestButton:IsVisible())
M.combat(true)
ok("combat: a fight takes it away, empty", not WuberRequestButton:IsVisible() and (WuberRequestButton.attrs.macrotext or "") == "")
M.run(2) M.combat(false) M.mouse = nil
clean("combat begins")
-- the list moves under the pointer: a click at that moment asks nobody it was not meant for
UI.Toggle(true) M.run(2)
req = rows()[2].request
M.mouse = req M.script(req, "OnEnter") M.run(1)
driver("Newcomer", 300, "Everlook") UI.RefreshNow()
eq("moved: (another driver is under the pointer)", rows()[2].name.text, "Newcomer")
local top = M.top((function(l, b, w, h) return l + w / 2, b + h / 2 end)(M.rect(req)))
M.script(top, "PreClick", "LeftButton", false)
local sent = top.attrs.macrotext or ""
M.script(top, "OnClick", "LeftButton", false) M.script(top, "PostClick", "LeftButton", false)
ok("moved: a click that very moment asks nobody", sent == "" and not W.ride, sent)
W.drivers.newcomer = nil M.mouse = nil redraw()
clean("moved")

-- a search makes the list jump to its top: no secure button is left lying where a row was, nor laid there when a fight ends
do
	local kept = W.drivers
	local function fresh()
		W.drivers = {}
		for i = 1, 12 do driver("Lock" .. ("abcdefghijkl"):sub(i, i), i * 1000, "Ratchet") end
		UI.SetSearch("") UI.RefreshNow()
		for _ = 1, 20 do ui.onWheel(-1) end
	end
	local function hoverLast() local b = rows()[12].request M.mouse = b M.script(b, "OnEnter") M.run(1) return b end
	local function strayed()
		local b = WuberRequestButton
		if not b:IsVisible() then return false end
		local s2 = b.pill.parent.parent.parent
		return b:GetTop() * b:GetEffectiveScale() > s2:GetTop() * s2:GetEffectiveScale() + 1 or b:GetBottom() * b:GetEffectiveScale() < s2:GetBottom() * s2:GetEffectiveScale() - 1
	end
	fresh() hoverLast()
	ok("jump: (the secure button is up, over a row in sight)", WuberRequestButton:IsVisible() and not strayed())
	UI.SetSearch("lock") M.run(1)
	ok("jump: a search leaves no button for a row out of sight", #rows() == 12 and not strayed() and not WuberRequestButton:IsVisible())
	fresh() M.combat(true) M.run(1) hoverLast()
	UI.SetSearch("lock") M.run(1)
	M.combat(false) M.run(1)
	ok("jump: nor one after a fight in which it was searched", not strayed() and not WuberRequestButton:IsVisible())
	fresh() M.combat(true) M.run(1) hoverLast()
	for _ = 1, 20 do ui.onWheel(1) end
	M.combat(false) M.run(1)
	ok("jump: nor one after a fight in which it was scrolled", not strayed() and not WuberRequestButton:IsVisible())
	hit, did = M.click(rows()[1].request)
	ok("jump: Request works as before after it", hit.name == "WuberRequestButton" and did and did:find("^/w Locka "), did)
	W.ClearRide() M.mouse = nil UI.SetSearch("") W.drivers = kept
	for _, d in pairs(kept) do d.heard, d.at, d.last = M.now, M.now, M.now end
	M.run(30) redraw("RIDE")
	clean("jump")
end

---------------------------------------------------------------------------
-- A rider: every step of a ride
---------------------------------------------------------------------------

local function ride(state, o)
	W.ride = { id = "ride-" .. state .. tostring(o and o.id or ""), state = state, driver = "Cheap", driverKey = "cheap", addr = "Cheap", dest = "Ratchet", price = 5000, at = M.now,
		changed = M.now, startedAt = M.now, stage = state }
	for k, v in pairs(o or {}) do W.ride[k] = v end
	redraw("RIDE")
end
for _, s in ipairs({ { "accepted", "Cheap accepted", "Cancel ride" }, { "invited", "Cheap invited you", "Cancel ride" }, { "ingroup", "You're in the group", "Cancel ride" },
	{ "summoning", "Your summon is under way", "Cancel ride" }, { "arrived", "You've arrived", "Pay 50s" }, { "paying", "Time to pay", "Pay 50s" },
	{ "done", "Welcome to", "Done", { paid = 5000 } }, { "declined", "can't take this ride", "Try another driver" }, { "timeout", "No answer from Cheap", "Try another driver" },
	{ "failed", "The ride didn't work out", "Try another driver" } }) do
	ride(s[1], s[4])
	ok("ride: " .. s[1], shows(s[2]) and button(s[3]) and #rows() == 0, tostring(shows(s[2]) ~= nil) .. "/" .. tostring(button(s[3]) ~= nil))
end
ride("arrived", { id = 2, price = 0 })
ok("ride: a free ride asks for no gold", not button("Pay 50s") and shows("Nothing to pay") and button("End ride"))
ride("arrived", { id = 3 })
M.click(button("+20%")) M.run(1)
ok("ride: a tip is on top of the fare", button("Pay 60s"))
M.click(button("No tip")) M.run(1)
ride("declined", { id = 4 })
M.run(1) M.click(button("Try another driver")) M.run(1)
ok("ride: Try another driver goes back to the list", #rows() > 0)
clean("ride")
ride("arrived", { id = 5 })
M.units = { npc = { name = "Stranger" }, NPC = { name = "Stranger" } }
TradeFrame:Show() M.fire("TRADE_SHOW") M.run(1)
clean("trade")
TradeFrame:Hide() M.fire("TRADE_CLOSED") M.units = {} W.ride = nil redraw("RIDE")

-- the driver opens the trade while the window is shut (the game shuts it on a loading screen, for one), at any step from the group on
do
	local function strip() -- the words under the trade window
		for _, k in ipairs(TradeFrame.kids) do if k.text and type(k.text) == "table" and M.visible(k) then return k.text:GetText() end end
	end
	local function trade(state, who, o)
		UI.Toggle(false)
		ride(state, o)
		UI.Toggle(false)
		M.units = { npc = { name = who }, NPC = { name = who } }
		TradeFrame:Show() M.fire("TRADE_SHOW") M.run(1)
		return strip() or ""
	end
	local function over() TradeFrame:Hide() M.fire("TRADE_CLOSED") M.units = {} W.ride = nil redraw("RIDE") end
	for n, state in ipairs({ "ingroup", "summoning", "portal", "arrived", "paying" }) do
		local early = n <= 3
		local said = trade(state, "Cheap", { id = "t" .. n })
		ok("pay (" .. state .. "): the sum stands under the driver's trade", said:find("50 in silver", 1, true), said)
		ok("pay (" .. state .. "): ... and that you pay on arrival, only until then", (said:find("once you've arrived", 1, true) ~= nil) == early, said)
		ok("pay (" .. state .. "): the window opens again, on the ride, with the price", UI.IsShown() and ui.tab == "Ride" and (shows("50s") or button("Pay 50s")))
		over()
		ok("pay (" .. state .. "): the strip goes with the trade", not strip())
	end
	for n, state in ipairs({ "requesting", "accepted", "invited" }) do
		ok("pay (" .. state .. "): nothing is asked before you are in the group", trade(state, "Cheap", { id = "u" .. n }) == "" and not UI.IsShown())
		over()
	end
	local said = trade("summoning", "Stranger", { id = "v" })
	ok("pay: a stranger's trade names no sum and opens nothing", not said:find("50 in silver", 1, true) and not UI.IsShown(), said)
	over()
	ok("pay: a free ride asks for nothing", trade("summoning", "Cheap", { id = "w", price = 0 }) == "" and not UI.IsShown())
	over()
	M.combat(true)
	said = trade("summoning", "Cheap", { id = "x" })
	ok("pay: in a fight the sum shows, the window waits", said:find("50 in silver", 1, true) and not UI.IsShown(), said)
	M.combat(false) M.run(2)
	ok("pay: ... and opens after it", UI.IsShown())
	over()
	UI.Toggle(true) UI.SelectTab("Ride") M.run(1)
	clean("pay")
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

UI.Show("settings") M.run(1)
for _, text in ipairs({ "Window size", "Glass", "Sounds", "Minimap button", "one-tap ride", "Whisper back" }) do ok("settings: " .. text, shows(text)) end
M.click(shows("Minimap button").parent) M.run(1)
ok("settings: the minimap button goes and the choice is kept", W.db.minimapHidden == true and not WuberMinimapButton:IsShown())
M.click(shows("Minimap button").parent) M.run(1)
local sound = W.db.sound
M.click(shows("Sounds").parent)
eq("settings: sounds", W.db.sound, not sound)
local size = shows("Window size").parent
M.click(size.less) M.run(1)
eq("settings: window size", W.db.scale, 0.9)
eq("settings: ... is used", WuberFrame:GetScale(), 0.9)
clean("settings")
WuberFrame.scripts.OnDragStart(WuberFrame) WuberFrame.scripts.OnDragStop(WuberFrame)
local x = WuberFrame:GetLeft()
UI.Toggle(false) UI.Toggle(true)
ok("window: opens where it was left", math.abs(WuberFrame:GetLeft() - x) < 1)
WuberMinimapButton.scripts.OnClick(WuberMinimapButton, "LeftButton")
eq("minimap: a click closes the window", UI.IsShown(), false)
WuberMinimapButton.scripts.OnDragStart(WuberMinimapButton) WuberMinimapButton.scripts.OnDragStop(WuberMinimapButton)
ok("minimap: a drag is kept", type(W.db.minimapAngle) == "number")
clean("window")

---------------------------------------------------------------------------
-- A Warlock: crew, queue, the big button
---------------------------------------------------------------------------

start("WARLOCK")
local DR, D, B = W.Drive, W.Driver, W.Drive.Button
UI.ShowDrive("console") M.run(2)
ok("drive: closed, with Open", shows("Closed") and button("Open"))
ok("drive: the big button is docked in the tab", B.Docked() and WuberDriveButton:IsVisible())
M.click(button("Open")) M.run(1)
ok("drive: Open is refused without a crew", not DR.IsOpen() and shows("Open needs 2 others"))
M.click(button("Crew 1/3")) M.run(1)
ok("crew: its page", shows("Your crew") and button("Back"))
DR.AddPlainHelper("Clickone", "H") DR.AddPlainHelper("Locktwo", "L")
W.Mod("Glass.Drive").Offer("Waity") M.run(1)
ok("crew: members and offers are listed", shows("Clickone") and shows("Locktwo"))
M.units = { party1 = { name = "Clickone" }, party2 = { name = "Locktwo", class = "WARLOCK" } }
M.fire("GROUP_ROSTER_UPDATE") M.run(3)
M.click(button("Back")) M.run(1)
DR.SetDest("Ratchet") DR.SetPrice(20000) M.run(1)
M.click(button("Open")) M.run(1)
ok("drive: opens with a crew of three", DR.IsOpen() and button("Close") and button("Pause"))
for _, n in ipairs({ "Rideone", "Ridetwo", "Ridethree" }) do DR.Request(n, "Ratchet") end
M.run(2)
ok("queue: the riders are listed", shows("Rideone") and shows("Ridetwo") and shows("Ridethree"))
local n = 0
for _, c in pairs(DR.customers) do if c then n = n + 1 end end
eq("queue: (three of them)", n, 3)
D.RowAction(DR.customers["ridethree"], "drop") M.run(1)
ok("queue: x takes a rider off", not DR.customers["ridethree"] and not shows("Ridethree"))
M.units.party3 = { name = "Rideone" } M.fire("GROUP_ROSTER_UPDATE") M.run(3)
local plan = DR.button.plan
clean("drive")

M.combat(true)
ok("combat: the big button is emptied", WuberDriveButton.attrs.type == nil and WuberDriveButton.attrs.macrotext == nil)
M.run(1)
UI.SelectTab("Ride") M.run(1)
eq("combat: its look goes with the tab", WuberDriveButton:GetAlpha(), 0)
ok("combat: the window lies above what is left of it", WuberFrame:GetFrameStrata() == "FULLSCREEN_DIALOG" or WuberFrame:GetFrameStrata() == "TOOLTIP")
UI.SelectTab("Drive") M.run(1)
eq("combat: and comes back with it", WuberDriveButton:GetAlpha(), 1)
WuberFrame.scripts.OnDragStart(WuberFrame) M.run(1) WuberFrame.scripts.OnDragStop(WuberFrame)
D.SetPaused(true) D.SetPaused(false)
UI.Toggle(false) M.run(2) UI.Toggle(true) M.run(1) UI.Toggle(false) M.run(1)
M.combat(false) M.run(2)
ok("combat: afterwards it floats and works again", not B.Docked() and WuberDriveButton:IsVisible() and WuberDriveButton:GetAlpha() == 1)
clean("drive in combat")

-- a fight that begins in the middle of a drag of the window
UI.ShowDrive("console") M.run(2)
WuberFrame.scripts.OnDragStart(WuberFrame) M.combat(true) M.run(1) WuberFrame.scripts.OnDragStop(WuberFrame) M.run(1) M.combat(false) M.run(2)
clean("drag into combat")
UI.SelectTab("Ride") M.run(2)
local function apart(a, b) return a:GetRight() * a:GetEffectiveScale() <= b:GetLeft() * b:GetEffectiveScale() + 1 or b:GetRight() * b:GetEffectiveScale() <= a:GetLeft() * a:GetEffectiveScale() + 1
	or a:GetTop() * a:GetEffectiveScale() <= b:GetBottom() * b:GetEffectiveScale() + 1 or b:GetTop() * b:GetEffectiveScale() <= a:GetBottom() * a:GetEffectiveScale() + 1 end
ok("big button: floats clear of the window", not B.Docked() and apart(WuberDriveButton, WuberFrame))
DR.SetKey("F5") M.run(1)
eq("big button: its key is a click on it", M.override.F5, "WuberDriveButton:LeftButton")
UI.ShowDrive("console") M.run(1)
D.SetOnline(false) M.run(1)
ok("drive: closing with riders asks first", DR.IsOpen() and M.popups.WUBER_CLOSE_RIDERS)
D.SetOnline(false, nil, true) M.run(1)
ok("drive: closes", not DR.IsOpen())
-- somebody else's crew asks
DR.pendingOffers[W.Key("Captain")] = { name = "Captain", service = "Taxi" } redraw("DRIVE_CREW")
ok("crew: an offer is asked about", shows("Join Captain's summoning crew?") and button("Yes") and button("No thanks"))
M.click(button("No thanks")) M.run(1)
ok("crew: No thanks clears it", next(DR.pendingOffers) == nil)
clean("crew offer")

---------------------------------------------------------------------------
-- Saved data, and the other languages
---------------------------------------------------------------------------

local saved = WyftLightDB
saved.trips = saved.trips or {}
saved.theme, saved.fx, saved.eatsOff = "frost", "light", true
saved.trips[#saved.trips + 1] = { dest = "Ratchet", price = 5000, at = 1 }
local trips = #saved.trips
start("WARLOCK", nil, saved)
ok("saved: trips and old choices stay as they were", #WyftLightDB.trips == trips and WyftLightDB.theme == "frost" and WyftLightDB.fx == "light" and WyftLightDB.eatsOff == true)
for _, l in ipairs({ "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
	start("WARLOCK", l)
	driver("Cheap", 5000, "Ratchet") driver("Gratis", 0, "Booty Bay")
	UI.Toggle(true) redraw() UI.ShowDrive("crew") M.run(1) UI.ShowDrive("console") M.run(1) UI.Show("settings") M.run(1)
	M.map() C_Map.GetMapInfo = function() return nil end UI.SelectTab("Map") M.run(2)
	do -- the continents' names, from the addon's own words where the game gives none
		local m, wrong = W.Mod("Glass.Window").PageOf("Map").frame, nil
		for i, word in ipairs({ "Kalimdor", "Eastern Kingdoms" }) do
			local fs = m.names[i]
			if fs:GetText() ~= W.L[word] or not fs:IsVisible() or fs:IsTruncated() or fs:GetStringWidth() > m.panes[i].w then wrong = fs:GetText() end
		end
		ok(l .. ": both continents are named in this language, each whole over its box", not wrong and m.names[2]:GetText() ~= "Eastern Kingdoms", wrong)
	end
	do -- why a Warlock can't take the player, beside the longest names, with Danger and a place on the row
		local DangerOf, wrong, seen = UI.DangerOf, nil, 0
		UI.DangerOf = function() return 2, 60 end
		W.drivers = {}
		local spot = { mapID = 1446, x = 0.5, y = 0.5 }
		local function long(name, dest, o) o.mapID, o.x, o.y = spot.mapID, spot.x, spot.y driver(name, 125000, dest, o) end
		long("Wwwwwwwwwwww", "Gadgetzan", { ahead = 1, queue = 11 }) long("Mmmmmmmmmmmm", "Tanaris", { seats = 0 })
		long("Oooooooooooo", "Gadgetzan", { state = "busy" }) long("Qqqqqqqqqqqq", "Tanaris", { state = "paused" })
		redraw()
		local function ends(fs) return fs:GetLeft() + math.min(fs:GetWidth(), fs:GetStringWidth()) end
		local function starts(fs) return fs:GetRight() - math.min(fs:GetWidth(), fs:GetStringWidth()) end
		for _, tab in ipairs({ "Map", "Ride" }) do
			UI.SelectTab(tab) M.run(1)
			if tab == "Map" then M.script(W.Mod("Glass.Window").PageOf("Map").frame.pins[1], "OnClick", "LeftButton") M.run(1) end
			for _, r in ipairs(rows()) do
				seen = seen + 1
				if not r.state:IsVisible() or r.state:GetText() == "" or r.state:IsTruncated() then wrong = tab .. " state " .. r.state:GetText() end
				if r.name:IsTruncated() then wrong = tab .. " name beside " .. r.state:GetText() end
				if r.low and (ends(r.name) > r.state:GetLeft() or ends(r.state) > starts(r.price)) then wrong = tab .. " touching " .. r.state:GetText() end
				if not r.low and ends(r.place) > starts(r.state) then wrong = tab .. " place touching " .. r.state:GetText() end
			end
		end
		UI.DangerOf = DangerOf
		ok(l .. ": the reason fits beside the longest names, with Danger and a place", not wrong and seen == 8, tostring(wrong) .. " " .. seen)
	end
	local tabs, bad = WuberFrame.tabs, nil
	for tab, b in pairs(tabs) do if not b:IsVisible() or b.label:GetStringWidth() > b:GetWidth() - 12 then bad = tab .. " " .. b.label.text end end
	ok(l .. ": Cheapest is translated", W.L["Cheapest"] ~= "Cheapest")
	ok(l .. ": all four tabs show, each with its word whole", not bad, bad)
	ok(l .. ": ... clear of the close button", tabs.Settings:GetRight() <= WuberFrame.close:GetLeft())
	clean(l)
end

---------------------------------------------------------------------------
-- The Map tab
---------------------------------------------------------------------------

local function mapPage() return W.Mod("Glass.Window").PageOf("Map").frame end
local function pins() local t = {} for _, p in ipairs(mapPage().pins) do if M.visible(p) then t[#t + 1] = p end end return t end
local function pinOf(name) for _, p in ipairs(pins()) do for _, d in ipairs(p.list) do if d.name == name then return p end end end end
-- a frame's middle, or a point of the panel, on the screen
local function middle(f) local l, b, w, h = M.rect(f) return l + w / 2, b + h / 2 end
local function onScreen(x, y) local l, b, _, h = M.rect(mapPage().map) local s = mapPage().map:GetEffectiveScale() return l + x * s, b + h - y * s end
-- where a world position belongs in a pane, worked out from the map's own bounds
local function expect(id, wx, wy)
	for _, p in ipairs(mapPage().panes) do
		if p.mapID == id then
			local m = M.maps[id]
			local u, v = (m[5] - wy) / (m[5] - m[6]), (m[7] - wx) / (m[7] - m[8])
			return onScreen(p.x + (u - p.u0) / (p.u1 - p.u0) * p.w, p.y + (v - p.v0) / (p.v1 - p.v0) * p.h)
		end
	end
end
local function world(id, x, y) local m = M.maps[id] return m[7] + (m[8] - m[7]) * y, m[5] + (m[6] - m[5]) * x end
local function near(name, f, x, y)
	if not (f and x and f:IsVisible()) then ok(name, false, "not there") return end
	local fx, fy = middle(f)
	ok(name, math.abs(fx - x) < 0.6 and math.abs(fy - y) < 0.6, ("%.1f %.1f, want %.1f %.1f"):format(fx, fy, x, y))
end
local function tiles() local n = 0 for _, t in ipairs(mapPage().tiles) do if t:IsVisible() then n = n + 1 end end return n end
-- both continents in halves of one size, out to the panel's edges, with every place in sight and none of the art's black edge
local function equalBoxes(name)
	local m = mapPage()
	local a, b = m.panes[1], m.panes[2]
	ok(name .. ": ... side by side, out to the panel's edges", a.x == 0 and b.x == a.x + a.w and b.x + b.w == 348 and a.y <= 24 and a.y + a.h == m.map:GetHeight())
	ok(name .. ": ... in halves of exactly one size and height", a.w == b.w and a.h == b.h and a.y == b.y and a.w > 0, ("%.2f x %.2f, %.2f x %.2f"):format(a.w, a.h, b.w, b.h))
	local l, _, w = M.rect(m.bar)
	local pl, _, pw = M.rect(m.map)
	ok(name .. ": ... with a bar between them", m.bar:IsVisible() and math.abs(l + w / 2 - pl - pw / 2) < 0.01 and m.bar:GetHeight() > m.map:GetHeight() - 4)
	local scales, off = {}, nil
	for i, p in ipairs({ a, b }) do
		local g = M.maps[p.mapID]
		scales[i] = p.w / ((p.u1 - p.u0) * (g[5] - g[6]))
		if math.abs(p.h / ((p.v1 - p.v0) * (g[7] - g[8])) / scales[i] - 1) > 0.0001 then off = p.mapID .. " stretched" end
		if p.art and (p.u0 < 0.0199 or p.u1 > 0.9801 or p.v0 < 0.0199 or p.v1 > 0.9451) then off = p.mapID .. " shows the art's black edge" end
		for _, place in ipairs(W.PLACES) do
			local c, wx, wy = W.PlaceWorld(place)
			local u, v = (g[5] - (wy or 0)) / (g[5] - g[6]), (g[7] - (wx or 0)) / (g[7] - g[8])
			if c == g[4] and (u < p.u0 or u > p.u1 or v < p.v0 or v > p.v1) then off = place.name .. " is out of sight" end
		end
	end
	ok(name .. ": ... every place in sight, no black edge, nothing stretched", not off, off)
	ok(name .. ": ... at nearly the same scale", math.abs(scales[1] / scales[2] - 1) < 0.06, scales[1] / scales[2])
	-- the names over them
	local over
	for i, p in ipairs({ a, b }) do
		local fs = m.names[i]
		local l, _, w = fs:GetLeft() - m.map:GetLeft(), nil, fs:GetWidth()
		if not fs:IsVisible() or l < p.x or l + w > p.x + p.w or m.map:GetTop() - fs:GetBottom() > p.y or fs:GetTop() > m.map:GetTop() then over = fs:GetText() end
		for _, place in ipairs(W.PLACES) do
			local c, wx, wy = W.PlaceWorld(place)
			if c == M.maps[p.mapID][4] then
				local _, y = expect(p.mapID, wx, wy)
				if y / m.map:GetEffectiveScale() + 10.4 > fs:GetBottom() then over = "a pin at " .. place.name end
			end
		end
	end
	ok(name .. ": ... each with its name over it, clear of the pins", not over and m.names[1]:GetText() == "Kalimdor" and m.names[2]:GetText() == "Eastern Kingdoms", over)
end
-- the pixel of a map's art that shows at a point of a pane (u, v: the map's own 0..1), or nil
local function artAt(p, u, v)
	local m = mapPage()
	local x, y = onScreen(p.x + (u - p.u0) / (p.u1 - p.u0) * p.w, p.y + (v - p.v0) / (p.v1 - p.v0) * p.h)
	for _, t in ipairs(m.tiles) do
		local l, b, w, h = M.rect(t)
		if t:IsVisible() and x >= l and x <= l + w and y >= b and y <= b + h then
			local i = t.file - p.mapID * 100 - 1
			return (i % 4 + t.coord[1] + (t.coord[2] - t.coord[1]) * (x - l) / w) * 256, (math.floor(i / 4) + t.coord[3] + (t.coord[4] - t.coord[3]) * (b + h - y) / h) * 256
		end
	end
end
local function openMap(opts)
	M.map(opts)
	M.here = { 1411, 0.5, 0.5 }
	GetZoneText, GetRealZoneText = function() return "Durotar" end, function() return "Durotar" end
	driver("Orgy", 9000, "Orgrimmar", { mapID = 1454, x = 0.5, y = 0.6 })
	driver("Tana", 5000, "Tanaris", { mapID = 1446, x = 0.51, y = 0.29 })
	driver("Tanb", 2000, "Gadgetzan", { mapID = 1446, x = 0.515, y = 0.285 })
	driver("Tanc", 100, "Gadgetzan", { mapID = 1446, x = 0.512, y = 0.288, state = "busy" })
	driver("Boot", 7000, "Booty Bay", { mapID = 1434, x = 0.27, y = 0.77, state = "paused" })
	driver("Nopos", 8000, "Ratchet")
	driver("Nowhere", 50, "Unknown")
	UI.Toggle(true) UI.SelectTab("Map") M.run(1.5)
end

for _, shape in ipairs({ "fields", "getxy" }) do
	start("MAGE")
	openMap({ getxy = shape == "getxy", nokids = shape == "getxy" })
	local f = mapPage()
	eq("map (" .. shape .. "): it opens on both continents", #f.panes .. " " .. f.panes[1].mapID .. " " .. f.panes[2].mapID, "2 1414 1415")
	equalBoxes("map")
	ok("map: ... at one scale", math.abs(f.panes[1].h / f.panes[1].w * (f.panes[1].u1 - f.panes[1].u0) * 36799.8 / ((f.panes[1].v1 - f.panes[1].v0) * 24533.2) - 1) < 0.001)
	ok("map: the game's art is laid", tiles() > 8)
	local inside = true
	for _, t in ipairs(f.tiles) do if t:IsVisible() then
		if t:GetLeft() < f.map:GetLeft() or t:GetRight() > f.map:GetRight() or t:GetTop() > f.map:GetTop() or t:GetBottom() < f.map:GetBottom() then inside = false end
		for _, c in ipairs(t.coord) do if c < 0 or c > 1 then inside = false end end
	end end
	ok("map: ... and cut to the panel", inside)
	do -- the art's own pixels everywhere, but for the panel's round corners
		local wrong, bare
		local pl, pb, pw = M.rect(f.map)
		for _, p in ipairs(f.panes) do
			for i = 1, 60 do for j = 1, 90 do
				local u, v = p.u0 + (p.u1 - p.u0) * (i - 0.5) / 60, p.v0 + (p.v1 - p.v0) * (j - 0.5) / 90
				local px, py = p.x + (i - 0.5) / 60 * p.w, f.map:GetHeight() - p.y - (j - 0.5) / 90 * p.h -- (from the left, from below)
				local cx, cy = math.min(px, 348 - px), py
				local far = cx < 12 and cy < 12 and math.sqrt((12 - cx) ^ 2 + (12 - cy) ^ 2) or 0 -- (from the middle of the corner's circle)
				local ax, ay = artAt(p, u, v)
				if far > 13.5 and ax then bare = "art outside the corner" end
				if far < 10.5 and not ax then wrong = "no art at " .. px .. " " .. py end
				if ax and (math.abs(ax - u * 1002) > 0.5 or math.abs(ay - v * 668) > 0.5) then wrong = ("%d %.3f %.3f: %s %s"):format(p.mapID, u, v, ax, ay) end
			end end
		end
		ok("map: ... fills both halves, each spot in its place", not wrong, wrong)
		ok("map: ... and keeps within the panel's round corners", not bare, bare)
		local at2, asked2 = C_Map.GetMapInfoAtPosition, 0
		C_Map.GetMapInfoAtPosition = function(...) asked2 = asked2 + 1 return at2(...) end
		M.clickAt(onScreen(20, 10)) M.clickAt(onScreen(200, 10))
		ok("map: a click on a name does nothing", asked2 == 0 and #f.panes == 2, asked2)
		C_Map.GetMapInfoAtPosition = at2
	end
	near("map: Orgrimmar's driver is where they stand", pinOf("Orgy"), expect(1414, world(1454, 0.5, 0.6)))
	near("map: Booty Bay's is on the other continent", pinOf("Boot"), expect(1415, world(1434, 0.27, 0.77)))
	near("map: one without a position is at the destination", pinOf("Nopos"), expect(1414, world(1413, W.ExactPlace("Ratchet").x, W.ExactPlace("Ratchet").y)))
	ok("map: ... and paler", pinOf("Nopos").surface.fill.parts[1].color[4] < 1 and pinOf("Orgy").surface.fill.parts[1].color[4] == 1)
	ok("map: one nobody can place is left off", not pinOf("Nowhere"))
	near("map: a white dot is where you are", f.me, expect(1414, world(1411, 0.5, 0.5)))
	ok("map: those who stand together share a pin with a number", pinOf("Tana") == pinOf("Tanb") and pinOf("Tana").count.text == "3")
	ok("map: no row until a pin is clicked", #rows() == 0 and shows("Pick a driver"))
	clean("map " .. shape)

	-- the pin's Warlocks in a list
	M.script(pinOf("Tana"), "OnEnter")
	eq("pin: the tip of several has how many and the lowest free price", table.concat(GameTooltip.lines, "/"), "3 drivers/from 20s")
	local before2, whole = #pins(), f.map:GetHeight()
	local hit2 = M.click(pinOf("Tana"))
	eq("pin: a click lists all who stand there, the cheapest free one first", names(), "Tanb, Tana, Tanc")
	ok("pin: ... and books nobody", not W.ride and hit2 == pinOf("Tana") and not hit2.did)
	ok("pin: ... under a smaller map with the same pins", f.map:GetHeight() < whole and #pins() == before2 and pinOf("Tana") == pinOf("Tanb") and pinOf("Tana").count.text == "3")
	near("pin: ... still at their spots", pinOf("Orgy"), expect(1414, world(1454, 0.5, 0.6)))
	equalBoxes("small map")
	M.click(pinOf("Tana"))
	ok("pin: the next click closes it, the map is whole again", #rows() == 0 and f.map:GetHeight() == whole and shows("Pick a driver"))
	M.click(pinOf("Tana")) M.clickAt(expect(1414, world(1446, 0.2, 0.8)))
	ok("pin: so does one beside it, and it opens no zone", #rows() == 0 and #f.panes == 2 and f.map:GetHeight() == whole)
	M.click(pinOf("Orgy"))
	ok("pin: one Warlock alone has the card, under the whole map", names() == "Orgy" and f.map:GetHeight() == whole and f.card:IsVisible())
	eq("pin: its tip has the name, the place and the price", table.concat(GameTooltip.lines, "/"), "Orgy/" .. W.PlaceLabel("Orgrimmar") .. "/" .. W.Money(9000))

	-- into Tanaris and out
	M.clickAt(expect(1414, world(1446, 0.2, 0.8)))
	eq("zoom: a click on a zone opens it", f.panes[1].mapID .. " " .. #f.panes, "1446 1")
	ok("zoom: its name and Back show, and the row stays", shows("Tanaris") and button("Back") and names() == "Orgy")
	near("zoom: the pin is on the exact spot", pinOf("Tanb"), expect(1446, world(1446, 0.515, 0.285)))
	ok("zoom: only who is there has a pin", not pinOf("Orgy") and not f.me:IsVisible())
	eq("zoom: its art has every tile", tiles(), 12)
	ok("zoom: no continent's name or bar is left", not f.names[1]:IsVisible() and not f.names[2]:IsVisible() and not f.bar:IsVisible() and f.panes[1].x == 0 and f.panes[1].w == 348)
	M.clickAt(expect(1446, world(9001, 0.5, 0.5)))
	eq("zoom: a cave stays with its zone", f.panes[1].mapID, 1446)
	M.clickAt(select(1, onScreen(20, 200)), select(2, onScreen(20, 200)), "RightButton")
	eq("zoom: a right click goes out", #f.panes, 2)
	M.clickAt(expect(1414, world(1411, 0.8, 0.5)))
	eq("zoom: Durotar", f.panes[1].mapID, 1411)
	ok("zoom: the city's driver shows on the zone around it", pinOf("Orgy"))
	M.clickAt(expect(1411, world(1454, 0.7, 0.85)))
	eq("zoom: a city opens from its zone", f.panes[1].mapID, 1454)
	M.click(button("Back")) eq("zoom: Back goes to the zone", f.panes[1].mapID, 1411)
	M.click(button("Back")) ok("zoom: ... and out to both continents", #f.panes == 2 and not button("Back"))
	M.clickAt(expect(1414, 5000, 3500))
	eq("zoom: the open sea opens nothing", #f.panes, 2)
	M.clickAt(expect(1415, world(1434, 0.5, 0.5))) UI.Toggle(false) UI.Toggle(true) M.run(1)
	ok("zoom: the window opens on both continents again", #f.panes == 2 and #rows() == 0)
	clean("zoom " .. shape)
end

-- the row's Request, out of combat and in it
local f = mapPage()
M.click(pinOf("Orgy")) M.run(3)
eq("card: the clicked driver", names(), "Orgy")
hit, did = M.click(rows()[1].request)
eq("card: the secure button takes the click", hit.name, "WuberRequestButton")
ok("card: its whisper goes to that driver", did and did:find("^/w Orgy "), did)
ok("card: the ride is asked for, and its page shows", W.ride and W.ride.driverKey == "orgy" and ui.tab == "Ride" or false)
M.run(1)
ok("card: ... with Cancel", button("Cancel request") and not WuberRequestButton:IsVisible())
ok("ride: the Ride page has no map", not f:IsVisible())
UI.SelectTab("Map") M.run(1)
ok("ride: the destination is marked and named", f.goal:IsVisible() and shows("Orgrimmar"))
near("ride: ... at the driver's own spot", f.goal, expect(1414, world(1454, 0.5, 0.6)))
W.drivers.orgy.dest, W.ride.dest = "Ratchet", "Ratchet" W.drivers.orgy = nil redraw()
near("ride: or at the place itself", f.goal, expect(1414, world(1413, W.ExactPlace("Ratchet").x, W.ExactPlace("Ratchet").y)))
M.click(pinOf("Boot")) M.click(pinOf("Tana")) M.run(1)
ok("ride: Request is off while one is on", rows()[1].request.inactive == true)
M.mouse = nil W.ClearRide() M.run(60)
driver("Orgy", 9000, "Orgrimmar", { mapID = 1454, x = 0.5, y = 0.6 })
for _, d in pairs(W.drivers) do d.heard, d.at, d.last = M.now, M.now, M.now end
redraw("RIDE")
ok("ride: the mark goes with it", not f.goal:IsVisible())
clean("card")

-- the row changes under the pointer: a click at that moment asks nobody
M.click(pinOf("Orgy")) M.run(2)
req = rows()[1].request
M.mouse = req M.script(req, "OnEnter") M.run(1)
ok("card: (the secure button is up)", WuberRequestButton:IsVisible())
local function press()
	local b = M.top(middle(req))
	M.script(b, "PreClick", "LeftButton", false)
	local text = b.attrs.macrotext or ""
	M.script(b, "OnClick", "LeftButton", false) M.script(b, "PostClick", "LeftButton", false)
	return text
end
pinOf("Boot").scripts.OnClick(pinOf("Boot"), "LeftButton")
ui.mapPick = "tana" UI.RefreshNow()
eq("moved: (another Warlock is on the row)", names(), "Tana")
sent = press()
ok("moved: a click that very moment asks nobody", sent == "" and not W.ride, sent)
M.run(2)
W.drivers.tana.price = 90000 UI.RefreshNow()
sent = press()
ok("price: a dearer one that just came asks nobody", sent == "" and not W.ride, sent)
M.run(3) W.drivers.tana = nil UI.RefreshNow()
ok("gone: the row goes, and the secure button with it", #rows() == 0 and not WuberRequestButton:IsVisible())
M.run(3)
ok("gone: nobody takes their place", #rows() == 0)
-- the secure button always belongs to the row that shows
M.click(pinOf("Boot")) M.mouse = nil M.run(3)
ok("paused: no Request for a paused one", rows()[1].request.inactive and not WuberRequestButton:IsVisible())
clean("moved on the map")

M.click(pinOf("Orgy")) M.run(2)
M.mouse = rows()[1].request M.script(M.mouse, "OnEnter") M.run(1)
M.combat(true) M.run(1)
ok("combat: a fight takes the secure button from the map too", not WuberRequestButton:IsVisible())
M.click(pinOf("Tanb"))
eq("combat: a pin's list still opens", names(), "Tanb, Tanc")
M.clickAt(expect(1414, world(1446, 0.2, 0.8))) M.clickAt(expect(1414, world(1446, 0.2, 0.8)))
eq("combat: ... and closes, and zones still work", names() .. " " .. f.panes[1].mapID, " 1446")
M.click(button("Back")) M.click(pinOf("Orgy")) M.run(2)
hit = M.click(rows()[1].request)
ok("combat: Request works on the plain button", not hit.name and W.ride and W.ride.driverKey == "orgy", hit.name)
UI.SelectTab("Map") M.run(1) UI.SelectTab("Ride") M.run(1) M.combat(false) M.run(2)
W.ClearRide() M.mouse = nil
clean("map in combat")

-- Danger, nothing on the game's own maps, nothing done while the tab is hidden
UI.SelectTab("Map") M.run(1)
danger = UI.DangerOf
UI.DangerOf = function(d) if d and d.name == "Boot" then return 2, 60 end return danger(d) end
redraw()
ok("pin: a small red mark for Danger", pinOf("Boot").danger:IsVisible() and not pinOf("Orgy").danger:IsVisible())
local here = f.me:GetLeft()
M.here = { 1446, 0.5, 0.5 } M.run(2)
ok("map: your dot follows you while the tab is open", f.me:IsVisible() and f.me:GetLeft() ~= here)
M.here = { 1446 } M.run(2)
ok("map: no dot without a position", not f.me:IsVisible())
M.here = { 1446, 0, 0 } M.run(2)
ok("map: nor for the game's 0, 0", not f.me:IsVisible())
local asked = M.asked
M.run(10)
eq("map: the art is laid once, not each second", M.asked, asked)
local drawn, list = 0, UI.Drivers
UI.Drivers = function(...) drawn = drawn + 1 return list(...) end
M.run(5)
ok("map: (it is drawn once a second while open)", drawn >= 4 and drawn <= 6, drawn)
UI.SelectTab("Settings") M.run(2) drawn = 0 M.run(20)
eq("hidden: nothing is drawn while another tab is open", drawn, 0)
UI.SelectTab("Map") UI.Toggle(false) M.run(2) drawn = 0 M.run(20)
eq("hidden: nor while the window is shut", drawn, 0)
UI.Drivers = list
ok("game map: nothing hangs on it", #WorldMapFrame.kids == 0 and not WorldMapFrame.hooks and next(WorldMapFrame.scripts) == nil)
local anchored
for _, x in ipairs(M.frames) do for _, p in ipairs(x.points) do if p[2] == WorldMapFrame or p[2] == Minimap and x ~= WuberMinimapButton then anchored = true end end end
ok("game map: nothing is anchored to it or to the minimap", not anchored)
ok("minimap: only the one button", #Minimap.kids == 1 and Minimap.kids[1] == WuberMinimapButton and not Minimap.hooks)
clean("hidden map")

---------------------------------------------------------------------------
-- The Map tab: the list of those who stand together
---------------------------------------------------------------------------

start("MAGE")
openMap()
W.drivers = {}
f = mapPage()
local HERE = { mapID = 1446, x = 0.515, y = 0.285 }
local function at(name, price, o)
	local p = { mapID = HERE.mapID, x = HERE.x, y = HERE.y }
	for k, v in pairs(o or {}) do p[k] = v end
	return driver(name, price, p.dest or "Gadgetzan", p)
end
local function marked()
	local t = {}
	for _, r2 in ipairs(rows()) do
		local mark = rawget(r2, "cheap") and M.visible(r2.cheap) or false
		local rim = r2.surface.rim.parts[1].color[4] == 1
		if mark ~= rim then t[#t + 1] = "mark without outline" end
		if mark then t[#t + 1] = r2.name.text end
	end
	return table.concat(t, ", ")
end
at("Ana", 20000) at("Bea", 15000) at("Cyd", 27500, { state = "busy" }) at("Dan", 100, { state = "paused" })
redraw()
M.click(pinOf("Ana"))
eq("list: free ones by price, then busy, then paused", names(), "Bea, Ana, Cyd, Dan")
eq("list: the cheapest free one is marked, not the cheaper paused one", marked(), "Bea")
ok("list: its heading says how many and where", shows("4 drivers \194\183 " .. W.PlaceLabel("Gadgetzan")))
eq("list: Busy and Paused are said", rows()[3].state.text .. " " .. rows()[4].state.text, "Busy Paused")
ok("list: ... and nobody else has a state", not rows()[1].state:IsVisible() and not rows()[2].state:IsVisible())
do
	local bad
	for _, r2 in ipairs(rows()) do
		local nameEnd = r2.name:GetLeft() + math.min(r2.name:GetWidth(), r2.name:GetStringWidth())
		for _, m in ipairs({ r2.cheap, r2.state }) do
			if m:IsVisible() and (m:GetLeft() < nameEnd or m:GetLeft() + math.min(m:GetWidth(), m.GetStringWidth and m.kind == "font" and m:GetStringWidth() or 999) > r2.price:GetRight() - r2.price:GetStringWidth()) then bad = r2.name.text end
		end
		if r2:GetBottom() < WuberFrame:GetBottom() + 14 then bad = "below the window: " .. r2.name.text end
	end
	ok("list: name, mark and price do not touch, and four rows fit", not bad, bad)
end
at("Eva", 15000) redraw()
eq("list: at one price only the first one is marked", marked(), rows()[1].name.text)
W.drivers.eva = nil
at("Ana", 1000) redraw()
eq("list: a new price moves the row and the mark", names() .. " / " .. marked(), "Ana, Bea, Cyd, Dan / Ana")
do -- the list's order has its exceptions; the mark goes by the price that is said
	local letDown, guild = W.LetDown, W.GuildRideWith
	W.LetDown = function(k) return k == "ana" end redraw()
	eq("list: one who let the player down is lower, but still the cheapest", names() .. " / " .. marked(), "Bea, Ana, Cyd, Dan / Ana")
	W.LetDown = letDown
	W.GuildRideWith = function(d) return d.key == "bea" end redraw()
	eq("list: a guild ride is FREE, so it is the cheapest", rows()[2].price.text .. " / " .. marked(), "FREE / Bea")
	W.GuildRideWith = guild
end
at("Ana", 1000, { ahead = 1 }) redraw()
eq("list: one with a rider waiting is not free", names() .. " / " .. marked(), "Bea, Ana, Cyd, Dan / Bea")
at("Ana", 1000, { state = "busy" }) at("Bea", 15000, { state = "busy" }) redraw()
eq("list: nobody free, nobody marked", marked(), "")
M.script(pinOf("Ana"), "OnEnter")
eq("list: ... and the tip names no price", table.concat(GameTooltip.lines, "/"), "4 drivers/" .. W.PlaceLabel("Gadgetzan"))
at("Ana", 20000) at("Bea", 15000) redraw()
clean("list on the map")

-- an open Warlock who can't take the player now says why, on both tabs (seen in the game: 99s without a word under a marked 1g 75s)
do
	local kept, waits = W.drivers, W.SeenWaiting
	local function look() -- each row as "name price reason"
		local t = {}
		for i, r2 in ipairs(rows()) do t[i] = r2.name.text .. " " .. r2.price.text .. (r2.state:IsVisible() and " " .. r2.state.text or "") end
		return table.concat(t, ", ")
	end
	local function both(name, want2, tip)
		for _, tab in ipairs({ "Ride", "Map" }) do
			UI.SelectTab(tab) M.run(1)
			if tab == "Map" and not f.list:IsVisible() then M.click(pinOf("Ana")) end
			eq(name .. " (" .. tab .. ")", look(), want2)
			M.script(rows()[3], "OnEnter")
			ok(name .. " (" .. tab .. "): the tip says it too", table.concat(GameTooltip.lines, "/"):find(tip, 1, true), table.concat(GameTooltip.lines, "/"))
			local c1, c3 = rows()[1].price.color, rows()[3].price.color
			ok(name .. " (" .. tab .. "): its price is dimmer, not the others'", (c1[4] or 1) == 1 and c3[4] < 0.8 and c3[4] >= 0.5)
			local s2 = rows()[3].state.color
			ok(name .. " (" .. tab .. "): not in Busy's red", s2[2] > 0.6)
		end
		eq(name .. ": the mark stays with the cheapest free one", marked(), "Ana")
	end
	W.drivers = {}
	at("Ana", 17500) at("Bea", 20000) at("Cyd", 9900, { ahead = 1 })
	both("reason: one waiting", "Ana 1g 75s, Bea 2g, Cyd 99s 1 waiting", "1 waiting")
	at("Cyd", 9900, { seats = 0 })
	both("reason: a full group", "Ana 1g 75s, Bea 2g, Cyd 99s Group full", "Group full")
	at("Cyd", 9900, { seats = 0, ahead = 1, queue = 2 })
	both("reason: both", "Ana 1g 75s, Bea 2g, Cyd 99s 3 waiting", "3 waiting")
	at("Cyd", 9900)
	W.SeenWaiting = function(k) return k == "cyd" and 2 or 0 end
	both("reason: riders this player saw waiting", "Ana 1g 75s, Bea 2g, Cyd 99s 2 waiting", "2 waiting")
	at("Cyd", 0, { seats = 0 }) redraw()
	ok("reason: FREE keeps its colour, dimmed", rows()[3].price.text == "FREE" and rows()[3].price.color[3] == 1 and rows()[3].price.color[1] < 0.5 and rows()[3].price.color[4] < 1)
	-- any drivers at all: a reason exactly where one can't take the player
	local seed, wrong, with, without = 11, nil, 0, 0
	local function rnd(n) seed = (seed * 1103 + 12345) % 2147483647 return math.floor(seed / 7) % n + 1 end
	local seenW = {}
	W.SeenWaiting = function(k) return seenW[k] or 0 end
	for i = 1, 200 do
		W.drivers = {}
		for j = 1, 6 do
			local n2 = "Lock" .. j
			seenW[n2:lower()] = rnd(4) == 1 and rnd(3) or nil
			at(n2, rnd(5) * 1000, { state = ({ "open", "open", "open", "busy", "paused" })[rnd(5)], ahead = rnd(3) == 1 and 1 or 0, queue = rnd(4) == 1 and rnd(5) or 0 })
			local d = W.drivers[n2:lower()]
			d.seats = ({ 0, 1, 4 })[rnd(3)]
			if rnd(4) == 1 then d.seats = nil end
			if rnd(8) == 1 then d.ahead, d.queue = nil, nil end
		end
		UI.SelectTab(i % 2 == 0 and "Ride" or "Map") UI.RefreshNow()
		if i % 2 == 1 and not f.list:IsVisible() then M.click(pins()[1]) end
		for _, r2 in ipairs(rows()) do
			local says, held = r2.state:IsVisible() and r2.state.text ~= "", W.FreeStanding(r2.driver) ~= 0
			if held then with = with + 1 else without = without + 1 end
			if says ~= held or (r2.price.color[4] < 1) ~= held then wrong = i .. " " .. r2.name.text .. " " .. W.FreeStanding(r2.driver) .. " " .. r2.state.text end
		end
	end
	ok("reason: 200 random lists: a reason exactly where one is not free (" .. with .. ", " .. without .. " free)", not wrong and with > 300 and without > 100, wrong)
	W.drivers, W.SeenWaiting, M.mouse = kept, waits, nil
	UI.SelectTab("Map") redraw()
	if not f.list:IsVisible() then M.click(pinOf("Ana")) end
	clean("reason")
end

-- names twice, and a title of their own
W.drivers.bea.service, W.drivers.ana.service = "Bea", "Swift Rides" redraw()
M.script(rows()[1], "OnEnter")
eq("tip: the name is said once", table.concat(GameTooltip.lines, "/"), "Bea")
M.script(rows()[2], "OnEnter")
eq("tip: a title of their own is said", table.concat(GameTooltip.lines, "/"), "Ana/Swift Rides")
UI.SelectTab("Ride") M.run(1)
M.script(rows()[1], "OnEnter")
eq("tip: so on the Ride tab", table.concat(GameTooltip.lines, "/"), "Bea")
UI.SelectTab("Map") M.run(1)
eq("list: it is still open after a look at another tab", names(), "Bea, Ana, Cyd, Dan")

-- coming and going
at("Abe", 30000, { x = HERE.x + 0.001 }) redraw()
eq("spot: a newcomer joins the list", names(), "Bea, Ana, Abe, Cyd, Dan")
at("Far", 1, { x = 0.6, y = 0.8 }) redraw()
ok("spot: one elsewhere does not", names() == "Bea, Ana, Abe, Cyd, Dan" and pinOf("Far") ~= pinOf("Ana"))
for _, k in ipairs({ "abe", "bea", "cyd", "dan" }) do W.drivers[k] = nil end redraw()
ok("spot: one is left: the card, under the whole map", names() == "Ana" and f.card:IsVisible() and not f.list:IsVisible() and f.map:GetHeight() > 300)
at("Bea", 15000) redraw()
eq("spot: (the card stays when another comes)", names(), "Ana")
M.click(pinOf("Ana")) eq("spot: a click lists both", names(), "Bea, Ana")
W.drivers.ana, W.drivers.bea = nil, nil at("Newt", 5) redraw()
ok("spot: all have left: it closes, also when somebody else came", #rows() == 0 and f.map:GetHeight() > 300)
-- a row of Warlocks each near the next: opening, a new price and a newcomer part nobody
W.drivers = {}
for i, n in ipairs({ "Una", "Vic", "Wim", "Xia" }) do at(n, i * 1000, { x = 0.3 + i * 0.028 }) end
UI.Toggle(false) UI.Toggle(true)
ui.mapPath = { 1446 } redraw()
local function together() local t = {} for _, p in ipairs(pins()) do local n = {} for _, d in ipairs(p.list) do n[#n + 1] = d.name end table.sort(n) t[#t + 1] = table.concat(n, "+") end table.sort(t) return table.concat(t, " ") end
local shared = together()
ok("spot: (some share a pin, some do not)", shared:find("+", 1, true) and #pins() > 1, shared)
for _, p in ipairs(pins()) do if #p.list > 1 then M.click(p) break end end redraw()
eq("spot: opening the list changes nobody's pin", together(), shared)
local listed = #rows()
W.drivers.wim.price, W.drivers.una.price = 1, 90000 redraw()
eq("spot: nor does a new price", together() .. " " .. #rows(), shared .. " " .. listed)
at("Zed", 5, { x = 0.3 + 3 * 0.028 - 0.005 }) redraw()
ok("spot: nor a newcomer", (together():gsub("%+Zed", "")) == shared and together() ~= shared, together())
M.click(button("Back"))
ok("spot: another map closes the list", #rows() == 0 and #f.panes == 2)
clean("spot")

-- places far apart under one pin of the continents
W.drivers = {}
at("Ana", 100) at("Bea", 200, { dest = "Tanaris", x = 0.52 }) redraw()
if not W.SamePlace("Gadgetzan", "Tanaris") then
	M.click(pinOf("Ana"))
	ok("places: two places under one pin: each row tells its own", rows()[1].place:IsVisible() and rows()[1].place.text == W.PlaceLabel("Gadgetzan") and rows()[2].place.text == W.PlaceLabel("Tanaris"))
	ok("places: ... and the heading names none", f.list.title.text == "2 drivers", f.list.title.text)
	M.click(pinOf("Ana"))
end

-- more than four
W.drivers = {}
for i = 1, 7 do at("Lock" .. i, i * 1000) end redraw()
M.click(pinOf("Lock1")) M.mouse = nil M.run(2)
local function inView()
	local t, s2 = {}, f.list.scroll
	for _, r2 in ipairs(rows()) do if r2:GetTop() <= s2:GetTop() + 0.5 and r2:GetBottom() >= s2:GetBottom() - 0.5 then t[#t + 1] = r2.name.text end end
	return table.concat(t, ", ")
end
eq("scroll: four rows fit", inView(), "Lock1, Lock2, Lock3, Lock4")
local function over(r2) M.mouse = r2.request M.script(M.mouse, "OnEnter") M.run(1) end
over(rows()[2])
ok("scroll: (the secure button is up)", WuberRequestButton:IsVisible() and WuberRequestButton.pill == rows()[2].request)
M.script(WuberRequestButton, "OnMouseWheel", -1)
eq("scroll: the wheel moves a whole row, also over the secure button", inView(), "Lock2, Lock3, Lock4, Lock5")
ok("scroll: ... and takes the secure button away", not WuberRequestButton:IsVisible())
for _ = 1, 9 do ui.onWheel(-1) end
eq("scroll: down to the last one, no further", inView(), "Lock4, Lock5, Lock6, Lock7")
hit, did = M.click(rows()[7].request)
ok("scroll: Request asks the one on that row", hit.name == "WuberRequestButton" and did and did:find("^/w Lock7 "), did)
W.ClearRide() M.mouse = nil UI.SelectTab("Map") M.run(30)
for _, d in pairs(W.drivers) do d.heard, d.at, d.last = M.now, M.now, M.now end redraw()
-- another spot's list begins at its top, and no button is left lying where the last row was
for i = 1, 6 do at("Far" .. i, i * 1000, { x = 0.7, y = 0.8 }) end redraw()
for _ = 1, 9 do ui.onWheel(-1) end
over(rows()[6])
pinOf("Far1").scripts.OnClick(pinOf("Far1"), "LeftButton")
eq("scroll: another list begins at its top", inView(), "Far1, Far2, Far3, Far4")
ok("scroll: ... with no button left outside it", not WuberRequestButton:IsVisible())
M.mouse = nil
clean("scroll")

-- the order changes under the pointer, out of combat and in it
over(rows()[1])
sent = nil
at("Quick", 1, { x = 0.7, y = 0.8 }) UI.RefreshNow()
eq("order: (another driver is under the pointer)", rows()[1].name.text, "Quick")
req = rows()[1].request
sent = press()
ok("order: a click that very moment asks nobody", sent == "" and not W.ride, sent)
M.run(2)
sent = press()
ok("order: once it could be read, the one who is shown", sent:find("^/w Quick ") and W.ride and W.ride.driverKey == "quick", sent)
W.ClearRide() M.mouse = nil UI.SelectTab("Map") M.run(30)
for _, d in pairs(W.drivers) do d.heard, d.at, d.last = M.now, M.now, M.now end redraw()
over(rows()[2])
M.combat(true) M.run(1)
ok("combat: a fight takes the secure button from the list", not WuberRequestButton:IsVisible())
at("Quick", 99999, { x = 0.7, y = 0.8 }) UI.RefreshNow()
req = rows()[1].request
press()
ok("combat: a row that just changed asks nobody", not W.ride and rows()[1].name.text == "Far1")
for _ = 1, 3 do ui.onWheel(-1) end M.run(2)
local want = rows()[4].name.text
hit = M.click(rows()[4].request)
ok("combat: Request asks the one on that row", not hit.name and W.ride and W.ride.driver == want, W.ride and W.ride.driver)
W.ClearRide() UI.SelectTab("Map") M.run(1)
M.combat(false) M.run(2) M.mouse = nil
clean("list in combat")

-- anything at all, over and over: the secure button lies only over a row that shows, for its driver, and the mark is true
do
	local seed = 7
	local function rnd(n) seed = (seed * 1103 + 12345) % 2147483647 return math.floor(seed / 7) % n + 1 end
	W.drivers = {}
	local fight, bad, asked2, up = false, nil, 0, 0
	local function hover() -- (the pointer stands still: what comes under it gets it)
		for _ = 1, 3 do
			local x, y = M.cursor[1], M.cursor[2]
			local b = M.top(x, y)
			if b == M.mouse then return end
			if M.mouse then M.script(M.mouse, "OnLeave") end
			M.mouse = b
			if b then M.script(b, "OnEnter") end
		end
	end
	local function check(what)
		local b, list2 = WuberRequestButton, f.list
		if b:IsVisible() then
			up = up + 1
			local r2 = b.pill.parent
			local l1, b1 = M.rect(b) local l2, b2, w2, h2 = M.rect(b.pill)
			if not b.pill:IsVisible() or b.pill.ask.key ~= r2.driver.key or r2.name.text ~= W.drivers[r2.driver.key].name then bad = what .. ": armed for another" end
			if math.abs(l1 - l2) > 0.2 or math.abs(b1 - b2) > 0.2 then bad = what .. ": not over its row" end
			if r2.low and (r2:GetTop() > list2.scroll:GetTop() + 0.5 or r2:GetBottom() < list2.scroll:GetBottom() - 0.5) then bad = what .. ": over a row out of sight" end
		end
		local low, who = nil, 0
		for _, r2 in ipairs(rows()) do
			local d = r2.driver
			if r2.low and W.FreeStanding(d) == 0 then low = math.min(low or 1e9, d.price) end
		end
		for _, r2 in ipairs(rows()) do
			if r2.low and r2.cheap:IsVisible() then
				who = who + 1
				if W.FreeStanding(r2.driver) ~= 0 or r2.driver.price ~= low then bad = what .. ": a false mark" end
			end
		end
		if who ~= (low and 1 or 0) then bad = what .. ": " .. who .. " marks" end
	end
	for i = 1, 1500 do
		local k, name = rnd(12), "Lock" .. rnd(8)
		local o = rnd(2) == 1 and {} or { x = 0.7, y = 0.8 }
		if rnd(4) == 1 then o.state = ({ "busy", "paused" })[rnd(2)] end
		if k <= 5 then at(name, rnd(6) * 1000, o) UI.RefreshNow()
		elseif k == 6 then W.drivers[name:lower()] = nil UI.RefreshNow()
		elseif k == 7 then if ui.onWheel then ui.onWheel(rnd(2) == 1 and 1 or -1) end
		elseif k == 8 then local p = pins()[rnd(3)] if p then p.scripts.OnClick(p, "LeftButton") end
		elseif k == 9 then
			local r2 = rows()[rnd(6)]
			if r2 then M.cursor = { middle(r2.request) } end
		elseif k == 10 then if rnd(4) == 1 then fight = not fight M.combat(fight) end
		else M.run(rnd(2)) end
		check("step " .. i)
		if M.cursor then hover() check("hover " .. i) end
		if M.cursor and rnd(5) == 1 then
			local b = M.top(M.cursor[1], M.cursor[2])
			local r2 = b and (b.pill and b.pill.parent or b.parent)
			if r2 and rawget(r2, "request") then
				local shown = r2.name.text
				M.script(b, "PreClick", "LeftButton", false)
				local text = b.attrs.macrotext or ""
				M.script(b, "OnClick", "LeftButton", false) M.script(b, "PostClick", "LeftButton", false)
				if text ~= "" and not text:find("^/w " .. shown .. " ") then bad = "click " .. i .. ": " .. text .. " on " .. shown end
				if W.ride then
					asked2 = asked2 + 1
					if W.ride.driver ~= shown then bad = "click " .. i .. ": asked " .. W.ride.driver .. ", shown " .. shown end
					W.ClearRide() UI.SelectTab("Map")
				end
			end
		end
		if bad then break end
	end
	if fight then M.combat(false) end
	ok("fuzz: 1500 steps: the button, the row and the mark always agree", not bad, bad)
	ok("fuzz: (the secure button was up " .. up .. " times, " .. asked2 .. " rides asked for)", up > 50 and asked2 > 10)
	M.mouse, M.cursor = nil, nil
	clean("fuzz")
end

-- a client that knows less
for _, o in ipairs({ "noart", "noworld", "noat" }) do
	start("MAGE")
	openMap({ [o] = true })
	f = mapPage()
	ok(o .. ": both continents still show", #f.panes == 2 and #pins() > 0 or o == "noworld")
	ok(o .. ": ... in equal boxes, named", f.panes[1].w == f.panes[2].w and f.panes[1].h == f.panes[2].h and f.names[1]:IsVisible() and f.names[2]:GetText() == "Eastern Kingdoms")
	if o == "noart" then
		ok("noart: pins on plain sea", tiles() > 2)
		equalBoxes("noart")
		local file
		for _, t in ipairs(f.tiles) do if t:IsVisible() and t.file ~= "color" then file = t.file end end
		ok("noart: ... with no picture asked for", not file, file)
		near("noart: ... at their spots", pinOf("Orgy"), expect(1414, world(1454, 0.5, 0.6)))
	elseif o == "noat" then
		M.clickAt(expect(1414, world(1446, 0.2, 0.8)))
		eq("noat: a click on a zone does nothing", #f.panes, 2)
	else
		M.clickAt(onScreen(60, 180))
		ui.mapPath = { 1446 } UI.RefreshNow()
		near("noworld: a driver is still exact on the map they are on", pinOf("Tanb"), expect(1446, world(1446, 0.515, 0.285)))
	end
	clean(o)
end
start("MAGE")
C_Map, CreateVector2D = false, nil
driver("Orgy", 9000, "Orgrimmar", { mapID = 1454, x = 0.5, y = 0.6 })
UI.Toggle(true) UI.SelectTab("Map") M.run(2)
ok("no map data at all: the tab still opens and says so", shows("Position not shared by the game here"))
W.drivers = {} redraw()
ok("nobody online: one line says so", shows("No drivers online") and #pins() == 0)
clean("no map data")

-- words set before the game has loaded their font are drawn blank until they are set again
start("WARLOCK")
M.run(20)
UI.Toggle(true)
for _, b in pairs(WuberFrame.tabs) do b.label.text = "" end
WuberFrame.close.label.text = ""
M.run(5)
eq("late font: the Ride tab has its word", WuberFrame.tabs.Ride.label:GetText(), "Ride")
eq("late font: the Drive tab has its word", WuberFrame.tabs.Drive.label:GetText(), "Drive")
eq("late font: the Settings tab has its word", WuberFrame.tabs.Settings.label:GetText(), "Settings")
ok("late font: the close button has its cross", WuberFrame.close.label:GetText() ~= "")
clean("late font")

print(failed == 0 and "all passed" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
