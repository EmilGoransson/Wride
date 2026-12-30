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
	M.map() UI.SelectTab("Map") M.run(2)
	local tabs, bad = WuberFrame.tabs, nil
	for tab, b in pairs(tabs) do if not b:IsVisible() or b.label:GetStringWidth() > b:GetWidth() - 12 then bad = tab .. " " .. b.label.text end end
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
	ok("map: ... side by side, inside the panel", f.panes[1].x >= 0 and math.abs(f.panes[1].x + f.panes[1].w - f.panes[2].x) < 0.01 and f.panes[2].x + f.panes[2].w <= 348)
	ok("map: ... at one scale", math.abs(f.panes[1].h / f.panes[1].w * (f.panes[1].u1 - f.panes[1].u0) * 36799.8 / ((f.panes[1].v1 - f.panes[1].v0) * 24533.2) - 1) < 0.001)
	ok("map: the game's art is laid", tiles() > 8)
	local inside = true
	for _, t in ipairs(f.tiles) do if t:IsVisible() then
		if t:GetLeft() < f.map:GetLeft() or t:GetRight() > f.map:GetRight() or t:GetTop() > f.map:GetTop() or t:GetBottom() < f.map:GetBottom() then inside = false end
		for _, c in ipairs(t.coord) do if c < 0 or c > 1 then inside = false end end
	end end
	ok("map: ... and cut to the panel", inside)
	near("map: Orgrimmar's driver is where they stand", pinOf("Orgy"), expect(1414, world(1454, 0.5, 0.6)))
	near("map: Booty Bay's is on the other continent", pinOf("Boot"), expect(1415, world(1434, 0.27, 0.77)))
	near("map: one without a position is at the destination", pinOf("Nopos"), expect(1414, world(1413, W.ExactPlace("Ratchet").x, W.ExactPlace("Ratchet").y)))
	ok("map: ... and paler", pinOf("Nopos").surface.fill.parts[1].color[4] < 1 and pinOf("Orgy").surface.fill.parts[1].color[4] == 1)
	ok("map: one nobody can place is left off", not pinOf("Nowhere"))
	near("map: a white dot is where you are", f.me, expect(1414, world(1411, 0.5, 0.5)))
	ok("map: those who stand together share a pin with a number", pinOf("Tana") == pinOf("Tanb") and pinOf("Tana").count.text == "3")
	ok("map: no row until a pin is clicked", #rows() == 0 and shows("Pick a driver"))
	clean("map " .. shape)

	-- the pin's Warlocks one after the other
	local hit2 = M.click(pinOf("Tana"))
	eq("pin: a click shows the cheapest free one there", names(), "Tanb")
	ok("pin: ... and books nobody", not W.ride and hit2 == pinOf("Tana") and not hit2.did)
	ok("pin: its tip has the name, the place and the price", GameTooltip.lines[1] == "Tanb" and GameTooltip.lines[2] == W.PlaceLabel("Gadgetzan") and GameTooltip.lines[3] == W.Money(2000), table.concat(GameTooltip.lines, "/"))
	M.click(pinOf("Tana")) eq("pin: the next click the next one", names(), "Tana")
	M.click(pinOf("Tana")) eq("pin: then the busy one", names(), "Tanc")
	M.click(pinOf("Tana")) eq("pin: and round again", names(), "Tanb")

	-- into Tanaris and out
	M.clickAt(expect(1414, world(1446, 0.2, 0.8)))
	eq("zoom: a click on a zone opens it", f.panes[1].mapID .. " " .. #f.panes, "1446 1")
	ok("zoom: its name and Back show, and the row stays", shows("Tanaris") and button("Back") and names() == "Tanb")
	near("zoom: the pin is on the exact spot", pinOf("Tanb"), expect(1446, world(1446, 0.515, 0.285)))
	ok("zoom: only who is there has a pin", not pinOf("Orgy") and not f.me:IsVisible())
	eq("zoom: its art has every tile", tiles(), 12)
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
M.click(pinOf("Tanb")) M.clickAt(expect(1414, world(1446, 0.2, 0.8)))
eq("combat: pins and zones still work", names() .. " " .. f.panes[1].mapID, "Tanb 1446")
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

-- a client that knows less
for _, o in ipairs({ "noart", "noworld", "noat" }) do
	start("MAGE")
	openMap({ [o] = true })
	f = mapPage()
	ok(o .. ": both continents still show", #f.panes == 2 and #pins() > 0 or o == "noworld")
	if o == "noart" then
		eq("noart: pins on plain glass", tiles(), 0)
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
