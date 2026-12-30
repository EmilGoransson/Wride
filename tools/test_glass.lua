-- Runs the window in a small mock client (tools/mock.lua): the Ride list, a ride from request to rating, the Drive tab with a crew and a
-- queue, Settings, and what combat allows. usage: lua5.1 tools/test_glass.lua [addonDir] [tocName]
local dir, toc = arg[1] or ".", arg[2] or "Wyft.toc"
local failed = 0
local function ok(name, good, got)
	if not good then failed = failed + 1 end
	print((good and "ok   " or "FAIL ") .. name .. ((not good and got ~= nil) and ("  got: " .. tostring(got)) or ""))
end
local function eq(name, got, want) ok(name, got == want, tostring(got) .. ", want " .. tostring(want)) end

local M, W, UI, ui
-- a fresh client; class: the player's; locale: the client's language
local function start(class, locale, saved)
	for _, k in ipairs({ "WuberFrame", "WuberDriveButton", "WyftDB", "WuberDB" }) do rawset(_G, k, nil) end
	M = dofile(dir .. "/tools/mock.lua")
	M.me.class = class
	if locale then GetLocale = function() return locale end end
	WyftDB = saved
	W = M.load(dir, toc)
	M.fire("ADDON_LOADED", "Wyft") M.fire("PLAYER_LOGIN") M.fire("PLAYER_ENTERING_WORLD", true, false)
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
ok("keys: the names of both bindings are set", BINDING_NAME_WUBER_TOGGLE and _G["BINDING_NAME_CLICK WuberDriveButton:LeftButton"] and BINDING_HEADER_WUBER == "Wyft")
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

local saved = WyftDB
saved.trips = saved.trips or {}
saved.theme, saved.fx, saved.eatsOff = "frost", "light", true
saved.trips[#saved.trips + 1] = { dest = "Ratchet", price = 5000, at = 1 }
local trips = #saved.trips
start("WARLOCK", nil, saved)
ok("saved: trips and old choices stay as they were", #WyftDB.trips == trips and WyftDB.theme == "frost" and WyftDB.fx == "light" and WyftDB.eatsOff == true)
for _, l in ipairs({ "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
	start("WARLOCK", l)
	driver("Cheap", 5000, "Ratchet") driver("Gratis", 0, "Booty Bay")
	UI.Toggle(true) redraw() UI.ShowDrive("crew") M.run(1) UI.ShowDrive("console") M.run(1) UI.Show("settings") M.run(1)
	clean(l)
end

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
