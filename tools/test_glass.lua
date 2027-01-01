-- Runs the window in a small mock client (tools/mock.lua): the Ride list, a ride from request to rating, the Drive tab with a crew and a
-- queue, the Map tab, Settings, the colour themes and the player's own, the notice about another addon, and what combat allows. usage: lua5.1 tools/test_glass.lua [addonDir] [tocName]
local dir, toc = arg[1] or ".", arg[2] or "Wride.toc"
local failed = 0
local function ok(name, good, got)
	if not good then failed = failed + 1 end
	print((good and "ok   " or "FAIL ") .. name .. ((not good and got ~= nil) and ("  got: " .. tostring(got)) or ""))
end
local function eq(name, got, want) ok(name, got == want, tostring(got) .. ", want " .. tostring(want)) end

local M, W, UI, ui
-- a fresh client; class: the player's; locale: the client's language; before: runs before the addon loads
local function start(class, locale, saved, before)
	for _, k in ipairs({ "WuberFrame", "WuberDriveButton", "WrideDB", "WuberDB", "WyftLightDB", "StaticPopup1" }) do rawset(_G, k, nil) end
	M = dofile(dir .. "/tools/mock.lua")
	M.me.class = class
	if locale then GetLocale = function() return locale end end
	WrideDB = saved
	if before then before() end
	W = M.load(dir, toc)
	M.fire("ADDON_LOADED", "Wride") M.fire("PLAYER_LOGIN") M.fire("PLAYER_ENTERING_WORLD", true, false)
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
-- what two things of a row lie over each other or outside it, or whose words are cut; nil: none
local function clash(r)
	local boxes = {}
	for _, k in ipairs({ "name", "tag", "cheap", "danger", "place", "price", "request" }) do
		local x = rawget(r, k)
		if x and M.visible(x) and not (x.kind == "font" and x:GetText() == "") then
			local l, b, w, h = M.rect(x)
			if x.kind == "font" then -- (its words, not its field)
				local wide = math.min(w, x:GetStringWidth() * x:GetEffectiveScale())
				if k == "price" then l = l + w - wide end
				w = wide
				if k ~= "place" and x:IsTruncated() then return k .. " cut: " .. x:GetText() end
			end
			boxes[#boxes + 1] = { k, l, b, l + w, b + h }
		end
	end
	local l, b, w, h = M.rect(r)
	for i, p in ipairs(boxes) do
		if p[2] < l or p[3] < b or p[4] > l + w or p[5] > b + h then return p[1] .. " outside" end
		for j = i + 1, #boxes do
			local q = boxes[j]
			if p[2] < q[4] - 0.5 and q[2] < p[4] - 0.5 and p[3] < q[5] - 1.5 and q[3] < p[5] - 1.5 then return p[1] .. " over " .. q[1] .. " (" .. r.name:GetText() .. ")" end
		end
	end
	if r.tag:IsVisible() and (r.state:IsTruncated() or r.state:GetStringWidth() > r.tag:GetWidth() - 6) then return "tag cut: " .. r.state:GetText() end
	return nil
end
local function tagColour(r) return r.tag.surface.fill.parts[1].color end
local function redraw(event) W.Fire(event or "DRIVERS") M.run(0.5) end

---------------------------------------------------------------------------
-- The files
---------------------------------------------------------------------------

M = dofile(dir .. "/tools/mock.lua")
local moving, hovers, lines, missing = {}, 0, 0, {}
for _, file in ipairs(M.files(dir, toc)) do
	local h = io.open(dir .. "/" .. file, "rb")
	if not h then missing[#missing + 1] = file else
		local n = 0
		for line in h:lines() do
			n = n + 1
			local code = line:gsub("%-%-.*", "")
			-- (the map's hover is the one exception; that it runs only under the pointer is tested with the Map tab)
			if file == "Glass/Map.lua" and code:find('f.map, "OnUpdate"', 1, true) then hovers, code = hovers + 1, "" end
			if file == "Glass/Map.lua" and code:find('f.map:SetScript("OnUpdate", nil)', 1, true) then code = "" end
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
ok("files: no animation or OnUpdate code is loaded, but for the map's one hover", #moving == 0 and hovers == 1, table.concat(moving, ", ") .. " " .. hovers)
ok("files: the new UI is under 6,000 lines (" .. lines .. ")", lines < 6000)

---------------------------------------------------------------------------
-- A rider: the list
---------------------------------------------------------------------------

start("MAGE")
driver("Dear", 90000, "Ratchet") driver("Cheap", 5000, "Ratchet") driver("Gratis", 0, "Booty Bay") driver("Busy", 100, "Gadgetzan", { state = "busy" })
driver("Risky", 30000, "Gadgetzan")
local danger = UI.DangerOf
UI.DangerOf = function(d) if d and d.name == "Risky" then return 2, 120 end return danger(d) end
eq("slash: /wride opens the window", (SlashCmdList.WRIDE("") or UI.IsShown()), true)
SlashCmdList.WRIDE("")
eq("slash: and closes it", UI.IsShown(), false)
ok("keys: the names of both bindings are set", BINDING_NAME_WUBER_TOGGLE and _G["BINDING_NAME_CLICK WuberDriveButton:LeftButton"] and BINDING_HEADER_WUBER == "Wride")
UI.Toggle(true) redraw()
eq("list: cheapest free Warlock first, busy last", names(), "Gratis, Cheap, Risky, Dear, Busy")
local r = rows()
eq("list: a fare of 0 says FREE", r[1].price.text, "FREE")
eq("list: Busy is said", r[5].state.text, "Busy")
ok("list: ... on a red tag by the name", tagColour(r[5])[1] > 0.8 and tagColour(r[5])[2] < 0.6 and r[5].tag:GetLeft() > r[5].name:GetLeft() and r[5].tag:GetBottom() > r[5].place:GetTop() - 1)
ok("list: the Danger badge shows on that row only", r[3].danger:IsVisible() and not r[1].danger:IsVisible())
ok("list: ... under the name", r[3].danger:GetTop() <= r[3].name:GetBottom())
ok("list: a rider sees no Drive tab", not button("Drive"))
clean("list")
SlashCmdList.WRIDE("ratchet") M.run(1)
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
-- the one button lies at the bottom of the window; with a small one under it, it makes room
do
	local function at(label) local _, _, _, _, y = button(label):GetPoint(1) return y end
	ride("summoning", { id = "low" })
	eq("ride: a button alone is at the bottom", at("Cancel ride"), 0)
	ride("arrived", { id = "low" })
	eq("ride: over the small button when there are two", at("Pay 50s"), 42)
	ride("summoning", { id = "low2" })
	eq("ride: and back at the bottom", at("Cancel ride"), 0)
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
-- What a review found
---------------------------------------------------------------------------

do -- the game's map opens over the window: no secure button is left on the map above a covered window
	local strata, level = WorldMapFrame:GetFrameStrata(), WorldMapFrame:GetFrameLevel()
	UI.Toggle(true) UI.SelectTab("Ride")
	ride("accepted", { id = "m1" })
	WorldMapFrame:ClearAllPoints() WorldMapFrame:SetAllPoints(UIParent) WorldMapFrame:SetFrameStrata("FULLSCREEN") WorldMapFrame:SetFrameLevel(50)
	ok("world map: (Cancel is up)", WuberCancelButton:IsVisible())
	WorldMapFrame:Show() M.run(1)
	local S2 = W.Mod("Glass.State")
	local win, map = S2.StrataRank(WuberFrame:GetFrameStrata()), S2.StrataRank("FULLSCREEN")
	ok("world map: the window comes over it with its buttons", win > map or (win == map and WuberFrame:GetFrameLevel() > 50), WuberFrame:GetFrameStrata())
	WorldMapFrame:Hide() M.run(1)
	eq("world map: ... and goes back after it", WuberFrame:GetFrameStrata(), "HIGH")
	WorldMapFrame:SetFrameStrata(strata) WorldMapFrame:SetFrameLevel(level) WorldMapFrame:ClearAllPoints()
	W.ride = nil redraw("RIDE") clean("world map")
end

do -- the round button asks every driver, and is blue while they answer; it stays where it is on every tab
	local b, ping, asked, answer = WuberFrame.refresh, W.Ping, 0, true
	local x, y = b:GetLeft(), b:GetTop()
	W.Ping = function() asked = asked + 1 if answer then return true end return false, 7 end
	eq("refresh: it is round", b:GetWidth(), b:GetHeight())
	for i, tab in ipairs({ "Map", "Settings", "Ride" }) do
		UI.SelectTab(tab) M.run(1)
		ok("refresh (" .. tab .. "): it is at the same place", b:IsVisible() and b:GetLeft() == x and b:GetTop() == y)
		M.click(b)
		ok("refresh (" .. tab .. "): a click asks the drivers", asked == i and b.lit == true)
		M.run(4)
		ok("refresh (" .. tab .. "): ... and it is grey again after that", b.lit == false)
	end
	answer = false
	M.click(b)
	ok("refresh: too soon: it stays grey", asked == 4 and b.lit == false)
	M.run(4)
	W.Ping = ping
	for name, button in pairs({ close = WuberFrame.close, refresh = b }) do
		local i = button.icon
		ok("round: the picture is in the middle (" .. name .. ")", i:GetLeft() - button:GetLeft() == button:GetRight() - i:GetRight()
			and button:GetTop() - i:GetTop() == i:GetBottom() - button:GetBottom())
	end
	redraw() clean("refresh")
end
do -- the press on Request that takes the keyboard from the search box moves nothing under the pointer
	local kept = W.drivers
	W.drivers = {}
	for i = 1, 12 do driver("Lock" .. ("abcdefghijkl"):sub(i, i), i * 1000, "Ratchet") end
	UI.SetSearch("lock") M.run(1)
	for _ = 1, 20 do ui.onWheel(-1) end
	local list = W.Mod("Glass.Window").PageOf("Ride").list
	local at, req2 = list.scroll.at, rows()[12].request
	M.mouse = req2 M.script(req2, "OnEnter") M.run(1)
	M.script(list.search.edit, "OnEditFocusLost") M.run(0.3)
	ok("search: leaving the box keeps the list and the button in place", at > 0 and list.scroll.at == at and WuberRequestButton:IsVisible() and ui.hotRequest == req2, list.scroll.at)
	UI.SetSearch("locka") M.run(1)
	eq("search: ... another search still goes to the top", list.scroll.at, 0)
	M.mouse = nil UI.SetSearch("") W.drivers = kept
	for _, d in pairs(kept) do d.heard, d.at, d.last = M.now, M.now, M.now end
	redraw() clean("search box")
end

for _, state in ipairs({ "summoning", "timeout" }) do -- a search shows its list, whatever ride stands in the way
	UI.Toggle(false) ride(state, { id = "p" .. state })
	SlashCmdList.WRIDE("ratchet") M.run(1)
	ok("look (" .. state .. "): /wride <place> shows who goes there", #rows() > 0 and names():find("Cheap", 1, true), names())
	UI.SelectTab("Ride") M.run(1)
	ok("look (" .. state .. "): ... a click on Ride goes back to the ride", #rows() == 0)
	SlashCmdList.WRIDE("ratchet") M.run(1) UI.Toggle(false) UI.Toggle(true) M.run(1)
	ok("look (" .. state .. "): ... and so does opening the window again", #rows() == 0)
	W.ride = nil UI.SetSearch("") redraw("RIDE")
end
ride("summoning", { id = "p3" }) SlashCmdList.WRIDE("ratchet") M.run(1)
ride("arrived", { id = "p3" }) M.run(1)
ok("look: the ride's next step ends it", #rows() == 0 and button("Pay 50s"))
W.ride = nil UI.SetSearch("") redraw("RIDE") clean("look")

do -- two rainchecks are offered: one box after the other
	local R, mine, accept, decline = W.Raincheck, W.Raincheck.Mine, W.Raincheck.Accept, W.Raincheck.Decline
	local list, said, show = { { id = "r1", driver = "Una", cover = 5000, state = "offered" }, { id = "r2", driver = "Vic", cover = 6000, state = "offered" } }, {}, StaticPopup_Show
	local boxes = 0
	StaticPopup_Show = function(which, ...) boxes = boxes + 1 return show(which, ...) end
	R.Mine = function() return list end
	R.Accept = function(id) for _, x in ipairs(list) do if x.id == id then x.state = "live" end end said[#said + 1] = "yes " .. id return true end
	R.Decline = function(id) for _, x in ipairs(list) do if x.id == id then x.state = "declined" end end said[#said + 1] = "no " .. id return true end
	local box = function() return StaticPopupDialogs.WUBER_RAINCHECK_OFFER end
	W.Fire("RAINCHECK", "offer", "r2") M.run(2)
	ok("raincheck: one offer at a time", boxes == 1 and box().text:find("Una", 1, true), boxes)
	box().OnAccept() box().OnHide() M.run(2)
	ok("raincheck: the next one after the answer", boxes == 2 and box().text:find("Vic", 1, true), boxes)
	box().OnCancel(nil, nil, "clicked") box().OnHide() M.run(2)
	eq("raincheck: each gets its own answer, and no more boxes", table.concat(said, ", ") .. " " .. boxes, "yes r1, no r2 2")
	StaticPopup_Show, R.Mine, R.Accept, R.Decline = show, mine, accept, decline
	clean("raincheck")
end

---------------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------------

UI.Show("settings") M.run(1)
for _, text in ipairs({ "Window size", "Glass", "Colours", "Sounds", "Minimap button", "one-tap ride", "Whisper back" }) do ok("settings: " .. text, shows(text)) end
M.click(shows("Minimap button").parent) M.run(1)
ok("settings: the minimap button goes and the choice is kept", W.db.minimapHidden == true and not WuberMinimapButton:IsShown())
M.click(shows("Minimap button").parent) M.run(1)
local sound = W.db.sound
M.click(shows("Sounds").parent)
eq("settings: sounds", W.db.sound, not sound)
local size = shows("Window size").parent
for name, button in pairs({ more = size.more, less = size.less }) do
	local i = button.icon
	ok("settings: the picture is in the middle (" .. name .. ")", math.abs((i:GetLeft() + i:GetRight()) - (button:GetLeft() + button:GetRight())) < 0.001
		and math.abs((i:GetTop() + i:GetBottom()) - (button:GetTop() + button:GetBottom())) < 0.001)
end
M.click(size.less) M.run(1)
eq("settings: window size", W.db.scale, 0.9)
eq("settings: ... is used", WuberFrame:GetScale(), 0.9)
for _, share in ipairs({ 0, 40, 50, 60 }) do
	local db2 = { glass = share }
	local old, saved2 = W.db, WrideDB
	WrideDB = db2 W.InitDB()
	eq("settings: glass " .. (100 - share) .. "% is kept after a reload", W.db.glass, share)
	W.db, WrideDB = old, saved2
end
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
do -- the advert only where its button shows; a raincheck only from a button that says so
	local plan2, give, asked2 = D.AdvertPlan, DR.GiveRaincheck, {}
	D.AdvertPlan = function() return { macro = "/2 hello" } end
	ok("advert: (its button is there)", D.page.advert:IsVisible() and D.AdvertTarget("advert") == D.page.advert)
	D.page.advert:Hide()
	eq("advert: no secure button over a hidden one", D.AdvertTarget("advert"), nil)
	D.page.advert:Show() D.AdvertPlan = plan2
	DR.GiveRaincheck = function(id) asked2[#asked2 + 1] = id return true end
	M.run(60)
	W.Fire("DRIVE_ALERT", "Rida asks for a raincheck", "raincheck", { rideId = "x1", name = "Rida" }) M.run(0.5)
	local give2, text = button("Give raincheck"), shows("Rida asks for a raincheck")
	ok("raincheck: the notice has a button that says it", give2 and text)
	M.script(text.parent, "OnClick", "LeftButton") M.run(1)
	eq("raincheck: a click on the notice gives nothing", #asked2, 0)
	W.Fire("DRIVE_ALERT", "Ridb asks for a raincheck", "raincheck", { rideId = "x2", name = "Ridb" }) M.run(0.5)
	M.script(button("Give raincheck"), "OnClick", "LeftButton") M.run(1)
	eq("raincheck: the button does", table.concat(asked2, ","), "x2")
	local may, was = DR.RaincheckEligible, DR.recentPaid
	DR.RaincheckEligible = function(id) return id == "x3" end
	DR.recentPaid = { { ride = "x3", name = "Ridc", asked = true }, { ride = "x4", name = "Ridd", asked = true }, { ride = "x3", name = "Ride", asked = nil } }
	M.run(60) UI.RefreshNow()
	ok("raincheck: a row for who asked and may have one", shows("Ridc") and not shows("Ridd") and button("Give raincheck"))
	M.script(button("Give raincheck"), "OnClick", "LeftButton") M.run(1)
	eq("raincheck: ... gives it", table.concat(asked2, ","), "x2,x3")
	DR.RaincheckEligible, DR.recentPaid, DR.GiveRaincheck = may, was, give
	M.run(30) UI.RefreshNow()
end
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

local saved = WrideDB
saved.trips = saved.trips or {}
saved.theme, saved.fx, saved.eatsOff = "frost", "light", true
saved.trips[#saved.trips + 1] = { dest = "Ratchet", price = 5000, at = 1 }
local trips = #saved.trips
start("WARLOCK", nil, saved)
ok("saved: trips and old choices stay as they were", #WrideDB.trips == trips and WrideDB.fx == "light" and WrideDB.eatsOff == true)
eq("saved: ... but a theme of Wuber's own is the default one now", WrideDB.theme, "blue")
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
		for _, tab in ipairs({ "Map", "Ride" }) do
			UI.SelectTab(tab) M.run(1)
			if tab == "Map" then M.script(W.Mod("Glass.Window").PageOf("Map").frame.pins[1], "OnClick", "LeftButton") M.run(1) end
			for _, r in ipairs(rows()) do
				seen = seen + 1
				if not r.state:IsVisible() or r.state:GetText() == "" then wrong = tab .. " no reason" end
				wrong = wrong or (clash(r) and tab .. " " .. clash(r))
			end
		end
		UI.DangerOf = DangerOf
		for _, word in ipairs({ "You're here", "On a ride", "In a group", "Offline" }) do
			if W.L[word] == word and word ~= "Offline" then wrong = word .. " is not translated" end
		end
		ok(l .. ": the reason fits beside the longest names, with Danger and a place", not wrong and seen == 8, tostring(wrong) .. " " .. seen)
	end
	local tabs, bad = WuberFrame.tabs, nil
	for tab, b in pairs(tabs) do if not b:IsVisible() or b.label:GetStringWidth() > b:GetWidth() - 12 then bad = tab .. " " .. b.label.text end end
	ok(l .. ": Cheapest is translated", W.L["Cheapest"] ~= "Cheapest")
	ok(l .. ": all four tabs show, each with its word whole", not bad, bad)
	ok(l .. ": ... clear of the refresh button, and that of the close button", tabs.Settings:GetRight() <= WuberFrame.refresh:GetLeft() and WuberFrame.refresh:GetRight() <= WuberFrame.close:GetLeft())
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
local WIDE, TALL, CORNER = 352, 430, 12 -- the map's size, and the radius of its corners
-- the plain sea that shows: { x0, y0, x1, y1 on the panel, its opacity at the top and at the bottom, t }
local function seas()
	local out, m = {}, mapPage()
	local l, b, _, h = M.rect(m.map)
	local s = m.map:GetEffectiveScale()
	for _, t in ipairs(m.sea) do if t:IsVisible() then
		local tl, tb, tw, th = M.rect(t)
		local g = t.gradient
		out[#out + 1] = { (tl - l) / s, (b + h - tb - th) / s, (tl - l + tw) / s, (b + h - tb) / s, g and g[3].a or t.color[4], g and g[2].a or t.color[4], t }
	end end
	return out
end
-- how much of the picture the sea hides at a point of the panel; list: what seas() gave
local function seaAt(x, y, list)
	local a = 0
	for _, r in ipairs(list or seas()) do
		if x >= r[1] and x < r[3] and y >= r[2] and y < r[4] then a = 1 - (1 - a) * (1 - (r[5] + (r[6] - r[5]) * (y - r[2]) / (r[4] - r[2]))) end
	end
	return a
end
-- both continents at one scale, over the whole panel, with every place in sight and none of the art's black edge
local function equalBoxes(name)
	local m = mapPage()
	local a, b = m.panes[1], m.panes[2]
	ok(name .. ": ... side by side, over the whole panel", a.x == 0 and b.x == a.x + a.w and b.x + b.w == WIDE and m.map:GetLeft() == WuberFrame:GetLeft() + 14 and m.map:GetRight() == WuberFrame:GetRight() - 14)
	local uneven
	for _, p in ipairs({ a, b }) do
		if p.room[1] ~= p.x or p.room[3] ~= p.w or p.room[2] ~= 24 or p.room[2] + p.room[4] ~= m.map:GetHeight() then uneven = "room" end
		if p.y < 24 or math.abs(p.y - 24 - (m.map:GetHeight() - p.y - p.h)) > 0.001 then uneven = ("%.2f %.2f"):format(p.y, p.h) end
	end
	ok(name .. ": ... each in the middle of its height", not uneven, uneven)
	local l, _, w = M.rect(m.bar)
	local pl, _, pw = M.rect(m.map)
	ok(name .. ": ... with a bar between them", m.bar:IsVisible() and math.abs((l + w / 2 - pl) / m.map:GetEffectiveScale() - a.w) < 0.01 and m.bar:GetHeight() > m.map:GetHeight() - 4)
	local scales, off = {}, nil
	for i, p in ipairs({ a, b }) do
		local g = M.maps[p.mapID]
		scales[i] = p.w / ((p.u1 - p.u0) * (g[5] - g[6]))
		if math.abs(p.h / ((p.v1 - p.v0) * (g[7] - g[8])) / scales[i] - 1) > 0.0001 then off = p.mapID .. " stretched" end
		if p.art and (p.u0 < 0.0199 or p.u1 > 0.9801 or p.v0 < 0.0199 or p.v1 > 0.9851) then off = p.mapID .. " shows the art's black edge" end
		if p.art and p.v1 < 0.975 then off = p.mapID .. " cuts the southern coast off" end
		for _, place in ipairs(W.PLACES) do
			local c, wx, wy = W.PlaceWorld(place)
			local u, v = (g[5] - (wy or 0)) / (g[5] - g[6]), (g[7] - (wx or 0)) / (g[7] - g[8])
			if c == g[4] and (u < p.u0 or u > p.u1 or v < p.v0 or v > p.v1) then off = place.name .. " is out of sight" end
		end
	end
	ok(name .. ": ... every place in sight, no black edge, nothing stretched", not off, off)
	ok(name .. ": ... at one scale", math.abs(scales[1] / scales[2] - 1) < 0.0001, scales[1] / scales[2])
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
	for n = #m.tiles, 1, -1 do -- (the last laid is on top)
		local t = m.tiles[n]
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
				local cx, cy = math.min(px, WIDE - px), py
				local far = cx < CORNER and cy < CORNER and math.sqrt((CORNER - cx) ^ 2 + (CORNER - cy) ^ 2) or 0 -- (from the middle of the corner's circle)
				local ax, ay = artAt(p, u, v)
				if far > CORNER + 1.5 and ax then bare = "art outside the corner" end
				if far < CORNER - 1.5 and not ax then wrong = "no art at " .. px .. " " .. py end
				-- below, sea from elsewhere covers the art's black spikes; the coast itself (u 0.345..0.608, down to 0.965) stays
				local sea = v > 0.9655 or (v > 0.945 and (u < 0.345 or u > 0.608))
				if ax and ay > (sea and 0.945 or 0.9656) * 668 then wrong = ("%d %.3f %.3f: a black spike"):format(p.mapID, u, v) end
				if ax and (math.abs(ax - u * 1002) > 0.5 or (not sea and math.abs(ay - v * 668) > 0.5)) then wrong = ("%d %.3f %.3f: %s %s"):format(p.mapID, u, v, ax, ay) end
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
	ok("map: no row until a pin is clicked", #rows() == 0 and not f.pill:IsVisible() and f.line.text == nil)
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
	ok("pin: the next click closes it, the map is whole again", #rows() == 0 and f.map:GetHeight() == whole and not f.pill:IsVisible())
	M.click(pinOf("Tana")) M.clickAt(expect(1414, world(1446, 0.2, 0.8)))
	ok("pin: so does one beside it, and it opens no zone", #rows() == 0 and #f.panes == 2 and f.map:GetHeight() == whole)
	M.click(pinOf("Orgy"))
	ok("pin: one Warlock alone has the card, on the whole map", names() == "Orgy" and f.map:GetHeight() == whole and f.card:IsVisible())
	eq("pin: its tip has the name, the place and the price", table.concat(GameTooltip.lines, "/"), "Orgy/" .. W.PlaceLabel("Orgrimmar") .. "/" .. W.Money(9000))

	-- into Tanaris and out
	M.clickAt(expect(1414, world(1446, 0.2, 0.2)))
	eq("zoom: a click on a zone opens it", f.panes[1].mapID .. " " .. #f.panes, "1446 1")
	ok("zoom: its name and Back show, and the row stays", shows("Tanaris") and button("Back") and names() == "Orgy")
	near("zoom: the pin is on the exact spot", pinOf("Tanb"), expect(1446, world(1446, 0.515, 0.285)))
	ok("zoom: only who is there has a pin", not pinOf("Orgy") and not f.me:IsVisible())
	eq("zoom: its art has every tile", tiles(), 12)
	ok("zoom: no continent's name or bar is left", not f.names[1]:IsVisible() and not f.names[2]:IsVisible() and not f.bar:IsVisible() and f.panes[1].x == 0 and f.panes[1].w == WIDE)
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
do -- (the window only hears that the map opens and shuts)
	local extra
	for k, v in pairs(WorldMapFrame.hooks or {}) do if (k ~= "OnShow" and k ~= "OnHide") or #v ~= 1 then extra = k end end
	ok("game map: nothing hangs on it", #WorldMapFrame.kids == 0 and not extra and next(WorldMapFrame.scripts) == nil, extra)
end
local anchored
for _, x in ipairs(M.frames) do for _, p in ipairs(x.points) do if p[2] == WorldMapFrame or p[2] == Minimap and x ~= WuberMinimapButton then anchored = true end end end
ok("game map: nothing is anchored to it or to the minimap", not anchored)
ok("minimap: only the one button", #Minimap.kids == 1 and Minimap.kids[1] == WuberMinimapButton and not Minimap.hooks)
clean("hidden map")

---------------------------------------------------------------------------
-- The Map tab: the zone under the pointer
---------------------------------------------------------------------------

local function tipText() return GameTooltip:IsShown() and table.concat(GameTooltip.lines, "/") or "" end
local function glow() local t = {} for _, g in ipairs(mapPage().glow) do if g:IsVisible() then t[#t + 1] = g end end return t end
local function tick() if mapPage().map.scripts.OnUpdate then M.script(mapPage().map, "OnUpdate", 0.1) end end
local function pointAt(x, y) local at = M.point(x, y) tick() return at end
-- the glow is this zone's, in blue, laid three times, each piece in its place and inside the pane and the round corners; nil: all is well
local function glowWrong(p, id)
	local m, z, all = M.maps[p.mapID], M.maps[id], glow()
	if #all == 0 then return "no glow" end
	local mw, mh = m[5] - m[6], m[7] - m[8]
	local pl, pb, _, ph = M.rect(mapPage().map)
	local s = mapPage().map:GetEffectiveScale()
	local area = 0
	for _, g in ipairs(all) do
		if g.file ~= id * 1000 or g.blend ~= "ADD" or g.color[3] ~= 1 or g.color[1] > 0.2 then return "not its art" end
		local l, b, w, h = M.rect(g)
		local x0, y0 = (l - pl) / s, (pb + ph - b - h) / s
		local x1, y1 = x0 + w / s, y0 + h / s
		area = area + (x1 - x0) * (y1 - y0) / 3
		if x0 < p.x - 0.01 or x1 > p.x + p.w + 0.01 or y0 < p.y - 0.01 or y1 > p.y + p.h + 0.01 then return "outside the pane" end
		local low = ph / s - (y0 + y1) / 2
		local inset = low < CORNER and CORNER - math.sqrt(CORNER ^ 2 - (CORNER - low) ^ 2) or 0
		if x0 < inset - 0.01 or x1 > WIDE - inset + 0.01 then return "outside the round corner" end
		for i, q in ipairs({ { x0, y0 }, { x1, y1 } }) do
			local u, v = p.u0 + (q[1] - p.x) / p.w * (p.u1 - p.u0), p.v0 + (q[2] - p.y) / p.h * (p.v1 - p.v0)
			local wantU, wantV = (m[5] - u * mw - z[6]) / (z[5] - z[6]), (m[7] - v * mh - z[8]) / (z[7] - z[8])
			if math.abs(g.coord[i] / 0.8 - (1 - wantU)) > 0.001 or math.abs(g.coord[i + 2] / 0.6 - (1 - wantV)) > 0.001 then return "shifted" end
		end
	end
	-- all of the zone that shows (but for the slivers the corners take)
	local kx, ky = p.w / (p.u1 - p.u0) / mw, p.h / (p.v1 - p.v0) / mh
	local l, t = p.x + (m[5] - z[5] - p.u0 * mw) * kx, p.y + (m[7] - z[7] - p.v0 * mh) * ky
	local wide = math.min(p.x + p.w, l + (z[5] - z[6]) * kx) - math.max(p.x, l)
	local high = math.min(p.y + p.h, t + (z[7] - z[8]) * ky) - math.max(p.y, t)
	if area > wide * high + 0.1 or area < wide * high - 80 then return ("area %.1f of %.1f"):format(area, wide * high) end
	return nil
end

start("MAGE")
openMap()
f = mapPage()
do
	local tx, ty = expect(1414, world(1446, 0.2, 0.8))
	ok("hover: nothing runs while the pointer is away", not f.map.scripts.OnUpdate and #glow() == 0)
	eq("hover: (the pointer is on the map)", pointAt(tx, ty), f.map)
	eq("hover: the tip is the zone's name alone", tipText(), "Tanaris")
	ok("hover: ... at the pointer", GameTooltip.anchor == "ANCHOR_CURSOR_RIGHT" and GameTooltip:IsOwned(f.map), GameTooltip.anchor)
	eq("hover: the zone glows, in its place", glowWrong(f.panes[1], 1446), nil)
	-- asks only when the pointer has moved, and not each frame
	local lit, at2, asked2, owned, own = M.lit, C_Map.GetMapInfoAtPosition, 0, 0, GameTooltip.SetOwner
	GameTooltip.SetOwner = function(...) owned = owned + 1 return own(...) end
	C_Map.GetMapInfoAtPosition = function(...) asked2 = asked2 + 1 return at2(...) end
	for _ = 1, 20 do tick() end
	ok("hover: a still pointer asks the game nothing", asked2 == 0 and M.lit == lit, asked2)
	for i = 1, 60 do M.point(tx + i * 0.05, ty) M.script(f.map, "OnUpdate", 1 / 60) end
	ok("hover: a moving one about 15 times a second", M.lit - lit >= 12 and M.lit - lit <= 16, M.lit - lit)
	eq("hover: ... and the tip is not made anew in the same zone", owned, 0)
	GameTooltip.SetOwner, C_Map.GetMapInfoAtPosition = own, at2

	pointAt(expect(1415, world(1434, 0.6, 0.3)))
	eq("hover: another zone, on the other continent", tipText(), "Stranglethorn Vale")
	eq("hover: ... glows in its place", glowWrong(f.panes[2], 1434), nil)
	pointAt(expect(1414, 5000, 3500))
	ok("hover: the sea has neither", tipText() == "" and #glow() == 0, tipText())
	pointAt(tx, ty) pointAt(onScreen(60, 10))
	ok("hover: nor has a continent's name", tipText() == "" and #glow() == 0, tipText())
	pointAt(expect(1414, world(9001, 0.5, 0.5)))
	eq("hover: a cave is its zone", tipText(), "Tanaris")

	-- onto a pin and back
	pointAt(middle(pinOf("Tana")))
	ok("hover: on a pin its own tip shows, and no glow", tipText() == "3 drivers/from 20s" and #glow() == 0 and not f.map.scripts.OnUpdate, tipText())
	M.script(f.map, "OnLeave")
	eq("hover: ... which the map does not take away", tipText(), "3 drivers/from 20s")
	pointAt(tx, ty)
	ok("hover: back on the map, the zone again", tipText() == "Tanaris" and #glow() > 0, tipText())
	pointAt(5, 5)
	ok("hover: off the window it all ends", tipText() == "" and #glow() == 0 and not f.map.scripts.OnUpdate, tipText())

	-- over the small map with a list open
	M.click(pinOf("Tana"))
	pointAt(expect(1414, world(1446, 0.2, 0.8)))
	eq("hover: with a list open too", tipText(), "Tanaris")
	eq("hover: ... on the small map", glowWrong(f.panes[1], 1446), nil)
	local x, y = expect(1414, world(1446, 0.2, 0.8))
	M.clickAt(x, y)
	ok("hover: a click there only closes the list", #f.panes == 2 and #rows() == 0)
	tick()
	local under = at2(1414, 0, 0) -- (what the grown map has under the same point)
	for _, p in ipairs(f.panes) do
		local sx, sy = (x - onScreen(0, 0)) / f.map:GetEffectiveScale(), (select(2, onScreen(0, 0)) - y) / f.map:GetEffectiveScale()
		if sx >= p.x and sx < p.x + p.w then under = at2(p.mapID, p.u0 + (sx - p.x) / p.w * (p.u1 - p.u0), p.v0 + (sy - p.y) / p.h * (p.v1 - p.v0)) end
	end
	eq("hover: ... and the zone is worked out anew on the whole map", tipText(), under.mapType == 3 and under.name or "")

	-- into a zone
	M.clickAt(expect(1414, world(1411, 0.8, 0.5))) tick()
	ok("hover: an opened zone does not name itself", f.panes[1].mapID == 1411 and tipText() == "" and #glow() == 0, tipText())
	pointAt(expect(1411, world(1454, 0.7, 0.85)))
	eq("hover: but a city in it", tipText(), "Orgrimmar")
	eq("hover: ... with its glow", glowWrong(f.panes[1], 1454), nil)
	UI.SelectTab("Settings") M.run(1)
	ok("hover: another tab ends it", tipText() == "" and #glow() == 0 and not f.map.scripts.OnUpdate, tipText())
	clean("hover")
end

do -- a zone down in the panel's round corner
	start("MAGE")
	M.maps[9002] = { "Rim isle", 3, 1414, 1, 16000, 1000, -6000, -11700 }
	openMap() f = mapPage()
	pointAt(onScreen(20, f.panes[1].y + f.panes[1].h - 5))
	eq("hover: a zone in the round corner", tipText(), "Rim isle")
	eq("hover: ... glows within it", glowWrong(f.panes[1], 9002), nil)
	ok("hover: ... line by line", #glow() == (1 + math.max(0, math.ceil(CORNER - (TALL - f.panes[1].y - f.panes[1].h)))) * 3, #glow())
	clean("hover in the corner")
end

do -- a client without highlights, or with odd ones
	start("MAGE")
	openMap({ nolight = true }) f = mapPage()
	local function look(name, answer, lit)
		if answer then C_Map.GetMapHighlightInfoAtPosition = answer end
		M.point(5, 5) pointAt(expect(1414, world(1446, 0.2, 0.8)))
		ok("no glow (" .. name .. "): the name shows all the same", tipText() == "Tanaris" and (#glow() > 0) == (lit == true), tipText() .. " " .. #glow())
	end
	look("no function")
	look("no answer", function() end)
	look("file 0", function() return 0, nil, 1, 1, 0.1, 0.1, 0.4, 0.8 end)
	look("no file", function() return nil, nil, 1, 1, 0.1, 0.1, 0.4, 0.8 end)
	look("no size", function() return 7, nil, 1, 1, 0, 0, 0.4, 0.8 end)
	look("half an answer", function() return 7, nil, 1 end)
	look("an unknown atlas", function() return nil, "Nope", 1, 1, 0.1, 0.1, 0.4, 0.8 end)
	C_Texture = { GetAtlasInfo = function() return { file = 77, leftTexCoord = 0.5, rightTexCoord = 0.75, topTexCoord = 0, bottomTexCoord = 0.5 } end }
	look("but an atlas is drawn", function() return nil, "Zone", 1, 1, 0.1, 0.1, 0.4, 0.8 end, true)
	local g = glow()[1]
	ok("atlas: ... from its part of the file", g and g.file == 77 and g.coord[1] > 0.4999 and g.coord[2] < 0.7501 and g.coord[4] < 0.5001, g and table.concat(g.coord, " "))
	C_Texture = nil
	clean("no glow")
end

---------------------------------------------------------------------------
-- The Map tab: an opened zone's detail and zoom
---------------------------------------------------------------------------

do
	-- what is laid of a file: its textures, each { x0, y0, x1, y1 on the panel, t }
	local function laid(file)
		local out = {}
		local l, b, _, h = M.rect(mapPage().map)
		local s = mapPage().map:GetEffectiveScale()
		for _, t in ipairs(mapPage().tiles) do
			if t:IsVisible() and t.file == file then
				local tl, tb, tw, th = M.rect(t)
				out[#out + 1] = { (tl - l) / s, (b + h - tb - th) / s, (tl - l + tw) / s, (b + h - tb) / s, t }
			end
		end
		return out
	end
	-- a tile of a piece: at x, y of the art, w x h of its file's fw x fh; whether each of its textures shows the right part of it, within
	-- the pane and the round corners, over the base art and in the zone's tint; nil: all is well
	local function wrongAt(file, x, y, w, h, fw, fh)
		local p, area = mapPage().panes[1], 0
		local kx, ky = p.w / (p.u1 - p.u0) / 1002, p.h / (p.v1 - p.v0) / 668
		local list = laid(file)
		if #list == 0 then return "not laid" end
		local function px(v) return p.x + (v - p.u0 * 1002) * kx end
		local function py(v) return p.y + (v - p.v0 * 668) * ky end
		for _, r in ipairs(list) do
			local t = r[5]
			if r[1] < p.x - 0.01 or r[3] > p.x + p.w + 0.01 or r[2] < p.y - 0.01 or r[4] > p.y + p.h + 0.01 then return "outside the pane" end
			local low = mapPage().map:GetHeight() - (r[2] + r[4]) / 2
			local inset = low < CORNER and r[4] - r[2] < 1.01 and CORNER - math.sqrt(CORNER ^ 2 - (CORNER - low) ^ 2) or 0
			if low < CORNER and r[4] - r[2] > 1.01 and (r[1] < CORNER or r[3] > WIDE - CORNER) then return "over the round corner" end
			if r[1] < inset - 0.01 or r[3] > WIDE - inset + 0.01 then return "outside the round corner" end
			for i, want in ipairs({ px(x + t.coord[1] * fw) - r[1], px(x + t.coord[2] * fw) - r[3], py(y + t.coord[3] * fh) - r[2], py(y + t.coord[4] * fh) - r[4] }) do
				if math.abs(want) > 0.01 then return ("shifted: side %d by %.3f"):format(i, want) end
			end
			if t.coord[2] * fw > w + 0.01 or t.coord[4] * fh > h + 0.01 then return "shows the file's empty part" end
			if t.layer ~= "BORDER" or t.sub ~= 0 then return "not between the art and the rim" end
			if t.color[1] ~= 0.78 or t.color[2] ~= 0.9 or t.color[3] ~= 1 then return "not in the zone's tint" end
			area = area + (r[3] - r[1]) * (r[4] - r[2])
		end
		local wide = math.min(p.x + p.w, px(x + w)) - math.max(p.x, px(x))
		local high = math.min(p.y + p.h, py(y + h)) - math.max(p.y, py(y))
		if area > wide * high + 0.1 or area < wide * high - 80 then return ("area %.1f of %.1f"):format(area, wide * high) end
	end
	local function near2(a, b) return math.abs(a - b) < 0.001 end
	local function about(p) return ("%.3f %.3f %.3f %.3f at %.2f %.2f, %.2f x %.2f"):format(p.u0, p.v0, p.u1, p.v1, p.x, p.y, p.w, p.h) end
	-- the whole map, as large as fits under the heading: how a zone without pieces looks
	local function plain(p, high)
		local w = math.min(WIDE, (high - 34) * 1002 / 668)
		return p.u0 == 0 and p.v0 == 0 and p.u1 == 1 and p.v1 == 1 and near2(p.w, w) and near2(p.h, w * 668 / 1002) and near2(p.x, (WIDE - w) / 2) and near2(p.y, 34 + (high - 34 - p.h) / 2)
	end
	local function even(p) return near2(p.w / (p.u1 - p.u0) / 1002, p.h / (p.v1 - p.v0) / 668) end
	local ISLE, PLAIN = 9003, 9004 -- (zones of the test's own, without places)
	local function zone(id, pieces, explored, opts)
		start("MAGE")
		M.maps[ISLE] = { "Test isle", 3, 1414, 1, 9000, 6000, 9000, 7000 }
		M.maps[PLAIN] = { "Plain isle", 3, 1414, 1, 9000, 6000, 6900, 4900 }
		openMap(opts)
		W.MAP_PIECES[77] = pieces
		M.arts[ISLE], M.explored[ISLE] = 77, explored
		ui.mapPath = { id } redraw()
		return mapPage()
	end
	local function piece(key, files, hover)
		local w, h, x, y = key:match("(%d+):(%d+):(%d+):(%d+)")
		return { textureWidth = w + 0, textureHeight = h + 0, offsetX = x + 0, offsetY = y + 0, fileDataIDs = files, isShownByMouseOver = hover or false, hitRect = {} }
	end

	-- position, partial tiles, no doubles
	local f = zone(ISLE, { ["300:140:400:200"] = "51, 52", ["256:256:500:220"] = "53", ["100:276:420:60"] = "54,55", ["40:40:600:100"] = "56" },
		{ piece("300:140:400:200", { 61, 62 }), piece("40:40:600:100", { 66 }, true), piece("60:60:520:120", { 67 }, true), piece("16:9:530:130", { 68 }) })
	eq("pieces: a whole tile of the file", wrongAt(53, 500, 220, 256, 256, 256, 256), nil)
	eq("pieces: a tile used in part, down", wrongAt(61, 400, 200, 256, 140, 256, 256), nil)
	eq("pieces: ... and across: the smallest file it fits in", wrongAt(62, 656, 200, 44, 140, 64, 256), nil)
	eq("pieces: a second row", wrongAt(55, 420, 316, 100, 20, 128, 32), nil)
	eq("pieces: the smallest file is 16", wrongAt(68, 530, 130, 16, 9, 16, 16), nil)
	eq("pieces: one that both know is laid once, as the game has it", #laid(51) + #laid(52) .. " " .. #laid(61) .. " " .. #laid(62), "0 1 1")
	eq("pieces: those for the pointer alone are left out", #laid(56) + #laid(66) + #laid(67), 0)
	ok("pieces: away from the round corners each tile is one texture", #laid(53) == 1 and #laid(54) == 1)
	local order = {}
	for _, t in ipairs(f.tiles) do if t:IsVisible() and t.file < 100 then order[#order + 1] = t.file end end
	eq("pieces: always in one order, after the art", table.concat(order, " "), "54 55 68 61 62 53")
	ok("pieces: the art under them, in the same tint", f.tiles[1].file > 100 and f.tiles[1].sub == -1 and f.tiles[1].color[1] == 0.78)

	-- the zoom: the room is filled, round the middle of the land (400..756, 60..476)
	local p = f.panes[1]
	ok("zoom in: the zone fills the room under its heading", near2(p.x, 0) and near2(p.w, WIDE) and near2(p.y, 34) and near2(p.h, TALL - 34), about(p))
	ok("zoom in: ... round the middle of its land, not stretched", near2((p.u0 + p.u1) / 2, 578 / 1002) and near2(p.v0, 0) and near2(p.v1, 1) and even(p), about(p))
	-- who is out of the window
	W.drivers = {}
	driver("Inn", 100, "Unknown", { mapID = ISLE, x = 0.5, y = 0.5 })
	driver("Edge", 100, "Unknown", { mapID = ISLE, x = 401 / 1002, y = 62 / 668 })
	driver("Out", 100, "Unknown", { mapID = ISLE, x = 0.05, y = 0.5 })
	M.here = { ISLE, 0.04, 0.5 } redraw()
	ok("zoom in: a Warlock beside the window has no pin", pinOf("Inn") and pinOf("Edge") and not pinOf("Out"))
	near("zoom in: ... the others are at their spots", pinOf("Inn"), expect(ISLE, world(ISLE, 0.5, 0.5)))
	ok("zoom in: nor has your own dot", not f.me:IsVisible())
	M.here = { ISLE, 0.6, 0.6 } redraw()
	near("zoom in: which shows inside it", f.me, expect(ISLE, world(ISLE, 0.6, 0.6)))
	ui.mapPick = "out" redraw()
	ok("zoom in: a picked one beside the window keeps the card", names() == "Out" and not pinOf("Out"))
	W.drivers.inn, W.drivers.edge, ui.mapPick = nil, nil, nil redraw()
	ok("zoom in: with nobody in the window, the line says so", #pins() == 0 and shows("No drivers to Test isle right now"))
	-- leaving
	local function left() local n = 0 for i = 51, 99 do n = n + #laid(i) end return n end
	ui.mapPath = { PLAIN } redraw()
	ok("pieces: another zone has none of them", left() == 0 and tiles() == 12, left() .. " " .. tiles())
	ok("pieces: ... and without its own it looks as before", plain(f.panes[1], TALL), about(f.panes[1]))
	ui.mapPath = { ISLE } redraw()
	ok("pieces: (they are back)", left() > 5)
	M.click(button("Back"))
	ok("pieces: nor have the continents, dim as before", left() == 0 and #f.panes == 2 and f.tiles[1].color[1] == 0.5)
	clean("pieces")

	-- the round corners: land at the map's left end reaches the left one, and at its right end the right one
	f = zone(ISLE, { ["256:256:0:412"] = "51", ["128:128:300:540"] = "52", ["100:100:20:300"] = "53" })
	eq("corners: a piece in the left one", wrongAt(51, 0, 412, 256, 256, 256, 256), nil)
	ok("corners: ... is laid line by line, and only there", #laid(51) == CORNER + 1 and #laid(52) == 1 and #laid(53) == 1, #laid(51) .. " " .. #laid(52) .. " " .. #laid(53))
	f = zone(ISLE, { ["256:256:746:412"] = "51" })
	eq("corners: ... in the right one", wrongAt(51, 746, 412, 256, 256, 256, 256), nil)
	eq("corners: ... line by line too", #laid(51), CORNER + 1)
	clean("corners")

	-- land at the map's edge; wide land
	f = zone(ISLE, { ["100:200:0:100"] = "51" }) p = f.panes[1]
	ok("zoom in: land at the map's edge: the window ends with the map", near2(p.u0, 0) and near2(p.w, WIDE) and near2(p.h, TALL - 34) and even(p), about(p))
	f = zone(ISLE, { ["750:300:100:150"] = "51,52,53,54,55,56" }) p = f.panes[1]
	local k = p.w / (p.u1 - p.u0) / 1002
	ok("wide: all of its land shows, with room for a pin round it", (100 - p.u0 * 1002) * k > 10.39 and (p.u1 * 1002 - 850) * k > 10.39, about(p))
	ok("wide: ... larger than before, not stretched, inside the room", k > WIDE / 1002 + 0.01 and even(p) and near2(p.w, WIDE) and p.h < TALL - 34 and near2(p.y - 34, TALL - p.y - p.h), about(p))
	eq("wide: ... its pieces in place", wrongAt(53, 612, 150, 238, 256, 256, 256), nil)
	f = zone(ISLE, { ["1000:300:1:150"] = "51,52,53,54,55,56,57,58" })
	ok("wide: from edge to edge: the size of before", plain(f.panes[1], TALL) or near2(f.panes[1].w, WIDE) and near2(f.panes[1].u0, 0) and near2(f.panes[1].h, WIDE * 668 / 1002), about(f.panes[1]))
	clean("wide")

	-- over a list
	f = zone(ISLE, { ["300:140:400:200"] = "51, 52" })
	W.drivers = {}
	driver("One", 100, "Unknown", { mapID = ISLE, x = 0.5, y = 0.4 }) driver("Two", 200, "Unknown", { mapID = ISLE, x = 0.5, y = 0.4 })
	redraw() M.click(pinOf("One")) p = f.panes[1]
	ok("small: a list opens under a zoomed zone", names() == "One, Two" and f.map:GetHeight() == 200)
	ok("small: ... which fills the lower room", near2(p.x, 0) and near2(p.w, WIDE) and near2(p.y, 34) and near2(p.h, 166) and even(p) and p.v0 > 0 and near2((p.v0 + p.v1) / 2, 270 / 668), about(p))
	near("small: ... its pin at its spot", pinOf("One"), expect(ISLE, world(ISLE, 0.5, 0.4)))
	eq("small: ... and its pieces", wrongAt(52, 656, 200, 44, 140, 64, 256), nil)
	M.clickAt(onScreen(20, 100))
	ok("small: a click beside the pin closes it", f.map:GetHeight() == TALL and #rows() == 0)
	-- the glow and a click in a window that starts inside the map
	M.maps[9005] = { "Inner town", 3, ISLE, 1, 7600, 7200, 8200, 7800 }
	pointAt(expect(ISLE, world(9005, 0.5, 0.5)))
	eq("zoomed: a city in it lights up", tipText() .. " " .. tostring(glowWrong(f.panes[1], 9005)), "Inner town nil")
	M.clickAt(expect(ISLE, world(9005, 0.2, 0.7)))
	eq("zoomed: ... and opens", f.panes[1].mapID, 9005)
	clean("small")

	-- the shipped table: the Barrens
	start("MAGE") openMap() f = mapPage()
	M.arts[1413] = 2181
	ui.mapPath = { 1413 } redraw() p = f.panes[1]
	local n, off = 0, nil
	for key, ids in pairs(W.MAP_PIECES[2181]) do
		n = n + 1
		local w, h, x, y = key:match("(%d+):(%d+):(%d+):(%d+)")
		if (x + 0) / 1002 < p.u0 or (x + w) / 1002 > p.u1 or (y + 0) / 668 < p.v0 - 0.0001 or (y + h) / 668 > p.v1 + 0.0001 then off = key end
		for id in ids:gmatch("%d+") do if #laid(tonumber(id)) == 0 then off = id .. " not laid" end end
	end
	ok("the Barrens: its 25 pieces, all in the window", n == 25 and not off, n .. " " .. tostring(off))
	ok("the Barrens: ... which fills the room", near2(p.w, WIDE) and near2(p.h, TALL - 34) and even(p), about(p))
	ok("the Barrens: ... with few textures", tiles() < 120, tiles())
	near("the Barrens: Ratchet's pin", pinOf("Nopos"), expect(1413, world(1413, W.ExactPlace("Ratchet").x, W.ExactPlace("Ratchet").y)))
	-- the ride's goal, in the window and beside it
	W.ride = { id = "ride-map", state = "accepted", driver = "Nopos", driverKey = "nopos", addr = "Nopos", dest = "Ratchet", price = 5000, at = M.now }
	redraw()
	near("the Barrens: the ride's goal", f.goal, expect(1413, world(1413, W.ExactPlace("Ratchet").x, W.ExactPlace("Ratchet").y)))
	W.drivers.nopos.raw = { mapID = 1413, x = 0.05, y = 0.4 }
	W.drivers.nopos.mapID, W.drivers.nopos.x, W.drivers.nopos.y = 1413, 0.05, 0.4
	redraw()
	ok("the Barrens: ... hides beside the window", not f.goal:IsVisible())
	W.ClearRide()
	clean("the Barrens")

	-- no pieces: nothing changes and nothing fails
	local function same(name, opts, spoil, pieces, explored)
		f = zone(PLAIN, pieces, explored, opts)
		M.arts[ISLE] = 77
		if spoil then spoil() end
		ui.mapPath = { ISLE } redraw()
		ok("no pieces (" .. name .. "): the zone looks as before", plain(f.panes[1], TALL) and tiles() == 12, about(f.panes[1]) .. " " .. tiles())
	end
	same("none known")
	same("no functions", { noexplore = true }, function() C_Map.GetMapArtID = nil end, { ["100:100:100:100"] = "51" })
	same("no table of functions", nil, function() C_MapExplorationInfo = false end)
	same("an art nobody knows", nil, function() M.arts[ISLE] = 12345 end)
	same("odd answers", nil, function()
		C_Map.GetMapArtID = function() return "77" end
		C_MapExplorationInfo.GetExploredMapTextures = function() return { 5, {}, piece("0:10:5:5", { 1 }), piece("300:10:5:5", { 1 }), { textureWidth = 10, textureHeight = 10, offsetX = 1, offsetY = 1 } } end
	end)
	same("no list", nil, function() C_MapExplorationInfo.GetExploredMapTextures = function() return 7 end end)
	clean("no pieces")
	same("the functions fail", nil, function() C_Map.GetMapArtID = function() error("x") end C_MapExplorationInfo.GetExploredMapTextures = C_Map.GetMapArtID end)
	M.errors = {} -- (the game's own, made above)
	f = zone(ISLE, { ["100:100:100:100"] = "51" }, nil, { noart = true })
	ok("no art: no pieces either, and no error", tiles() == 0 and f.panes[1].u1 == 1)
	f = zone(ISLE, { ["100:100:100:100"] = "51" }, nil, { noexplore = true })
	ok("no explored pieces: those of the table are there", #laid(51) == 1)
	clean("no art")

	-- exploring
	f = zone(ISLE, { ["100:100:300:300"] = "51" })
	local asks, get = 0, C_MapExplorationInfo.GetExploredMapTextures
	C_MapExplorationInfo.GetExploredMapTextures = function(...) asks = asks + 1 return get(...) end
	M.run(10)
	eq("exploring: nothing is asked while nothing changes", asks, 0)
	M.explored[ISLE] = { piece("100:100:300:300", { 61 }), piece("100:100:600:300", { 62 }) }
	M.fire("MAP_EXPLORATION_UPDATED") M.fire("MAP_EXPLORATION_UPDATED") M.run(0.5)
	ok("exploring: the open zone is laid again, once", asks == 1 and #laid(61) == 1 and #laid(62) == 1 and #laid(51) == 0, asks)
	ok("exploring: ... round its grown land", near2((f.panes[1].u0 + f.panes[1].u1) / 2, 500 / 1002) and f.panes[1] == f.full[1], about(f.panes[1]))
	UI.SelectTab("Settings") M.run(1) asks = 0
	M.explored[ISLE] = { piece("100:100:300:300", { 71 }) }
	M.fire("MAP_EXPLORATION_UPDATED") M.run(5)
	eq("exploring: nothing while another tab is open", asks, 0)
	UI.SelectTab("Map") M.run(1)
	ok("exploring: ... but it is there when the tab is back", asks == 1 and #laid(71) == 1, asks)
	M.click(button("Back")) asks = 0
	M.fire("MAP_EXPLORATION_UPDATED") M.run(2)
	eq("exploring: nothing on the continents", asks, 0)
	UI.Toggle(false) M.fire("MAP_EXPLORATION_UPDATED") M.run(2)
	eq("exploring: nor while the window is shut", asks, 0)
	clean("exploring")
end

---------------------------------------------------------------------------
-- The Map tab: its size, the sea round the art, the row and the label on it
---------------------------------------------------------------------------

do
	-- a frame on the panel: x0, y0, x1, y1
	local function box(b)
		local l, bt, w, h = M.rect(b)
		local ml, mb, _, mh = M.rect(mapPage().map)
		local s = mapPage().map:GetEffectiveScale()
		return (l - ml) / s, (mb + mh - bt - h) / s, (l - ml + w) / s, (mb + mh - bt) / s
	end
	local function atSide() local _, y0, _, y1 = box(mapPage().card) return y1 == TALL - 8 and "bottom" or y0 == (mapPage().view and 34 or 24) + 8 and "top" or y0 .. " " .. y1 end
	local function hidden(b, r) -- (the middle of a mark, with r round it, under the row)
		local x0, y0, x1, y1 = box(b)
		local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
		local a0, b0, a1, b1 = box(mapPage().card)
		return cx > a0 - r and cx < a1 + r and cy > b0 - r and cy < b1 + r
	end

	start("MAGE") openMap()
	local f = mapPage()
	do -- the size
		local win = WuberFrame
		ok("size: the same room round the map as over the tabs", f.map:GetWidth() == WIDE and f.map:GetHeight() == TALL and win:GetTop() - f.map:GetTop() == 56
			and f.map:GetBottom() == win:GetBottom() + 14 and f.map:GetLeft() == win:GetLeft() + 14 and f.map:GetRight() == win:GetRight() - 14 and win:GetTop() - win.close:GetTop() == 14)
		local body = f.parent
		ok("size: every page has the same room", body:GetWidth() == 352 and body:GetHeight() == 430 and body:GetLeft() == win:GetLeft() + 14 and win:GetTop() - body:GetTop() == 56)
		-- yards to a unit: 348 x 364 showed Kalimdor's 0.97 of 24533.2 yards on 340, and the Eastern Kingdoms' 0.97 of 23466.5
		local k = f.panes[1].h / ((f.panes[1].v1 - f.panes[1].v0) * 24533.2)
		local a, b = k / (340 / (0.97 * 24533.2)), k / (340 / (0.97 * 23466.5))
		ok(("size: Kalimdor is %.1f%% larger than it was, the Eastern Kingdoms %.1f%%"):format(a * 100 - 100, b * 100 - 100), a > 1.05 and b > 1.01)
		local rim, over = f.map.surface.rim.parts, nil
		for _, t in ipairs(f.sea) do if t.layer ~= "BORDER" or t.sub >= rim[1].sub then over = true end end
		ok("size: its own thin rim lies over the sea", not over and #rim == 9 and rim[1].layer == "BORDER" and rim[1]:IsVisible())
	end

	-- the sea
	local function seaWrong()
		local m, wrong, all = mapPage(), nil, seas()
		for _, p in ipairs(m.panes) do
			local top, bottom = p.y, p.y + p.h
			for x = p.x + 0.5, p.x + p.w, 4 do
				local list = {} -- (this column's)
				for _, r in ipairs(all) do if x >= r[1] and x < r[3] then list[#list + 1] = r end end
				local d = math.min(x, WIDE - x)
				local foot = m.map:GetHeight() - (d < CORNER and CORNER - math.sqrt(CORNER ^ 2 - (CORNER - d) ^ 2) + 1 or 0)
				for y = 24.25, top, 1 do if seaAt(x, y, list) < 0.999 then wrong = ("bare over the art at %.1f %.1f"):format(x, y) end end
				for y = bottom + 0.01, foot - 0.01, 1 do if seaAt(x, y, list) < 0.999 then wrong = ("bare under the art at %.1f %.1f"):format(x, y) end end
				if seaAt(x, top + 0.02, list) < 0.98 or (bottom < foot and seaAt(x, bottom - 0.02, list) < 0.98) then wrong = ("the art's end shows at %.1f"):format(x) end
				local was
				for y = math.max(24.01, top - 2), math.min(bottom + 2, foot - 0.01), 0.25 do -- (no step anywhere on the way down)
					local a = seaAt(x, y, list)
					if was and math.abs(a - was) > 0.08 * 385 / p.h then wrong = ("a hard edge at %.1f %.1f: %.2f to %.2f"):format(x, y, was, a) end
					was = a
				end
			end
			-- no coast under it: north and south as the art has it
			for u = 0.36, 0.6, 0.02 do
				if u > p.u0 and u < p.u1 and (p.mapID == 1414 or u > 0.421 and u < 0.484) then
					local x = p.x + (u - p.u0) / (p.u1 - p.u0) * p.w
					for _, v in ipairs({ p.mapID == 1414 and 0.0535 or 0.0425, 0.5, 0.965 }) do
						local a = seaAt(x, p.y + (v - p.v0) / (p.v1 - p.v0) * p.h, all)
						if a > 0.001 then wrong = ("%d: land under the sea at %.2f %.3f: %.2f"):format(p.mapID, u, v, a) end
					end
				end
			end
		end
		for _, r in ipairs(seas()) do
			if r[7].layer ~= "BORDER" or r[7].sub ~= 1 then wrong = "not between the art and the lines" end
			if r[1] < -0.001 or r[3] > WIDE + 0.001 or r[4] > m.map:GetHeight() + 0.001 or r[2] < 23.999 then wrong = "outside the panel" end
		end
		return wrong
	end
	eq("sea: over and under the art, with no edge, and off the land", seaWrong(), nil)
	do -- in the colour the art has there, in each theme
		for _, t in ipairs(W.Theme.THEMES) do
			W.db.theme = t.key W.Fire("SETTINGS", "theme")
			local wrong
			for _, r in ipairs(seas()) do
				local g = r[7].gradient
				local c = g and { g[2].r, g[2].g, g[2].b } or r[7].color
				for i = 1, 3 do if math.abs(c[i] - t.map.edge[i]) > 0.0001 then wrong = table.concat(c, " ") end end
				if g and (g[2].r ~= g[3].r or g[2].g ~= g[3].g or g[2].b ~= g[3].b) then wrong = "two colours" end
			end
			-- the art at its rim: 0.42 grey, or 0.54 0.40 0.19 in its own colours
			local own = { 0.54, 0.40, 0.19 }
			for i = 1, 3 do if math.abs(t.map.edge[i] - t.map.tint[i] * (t.map.own and own[i] or 0.42)) > 0.005 then wrong = "edge " .. i end end
			eq("sea (" .. t.key .. "): as the tinted art has it", wrong or seaWrong(), nil)
		end
		W.db.theme = "blue" W.Fire("SETTINGS", "theme")
	end
	M.click(pinOf("Tana"))
	eq("sea: on the small map too", seaWrong(), nil)
	ok("small map: the same width and corners", f.map:GetHeight() == 200 and f.map:GetWidth() == WIDE and seaAt(0.5, 199.5) == 0 and seaAt(WIDE - 0.5, 199.5) == 0 and seaAt(CORNER + 1, 199.5) == 1)
	do
		local l = f.list
		ok("small map: the list under it keeps the usual margins", l:GetLeft() == WuberFrame:GetLeft() + 14 and l:GetRight() == WuberFrame:GetRight() - 14 and l:GetTop() == f.map:GetBottom())
	end
	M.click(pinOf("Tana"))
	do -- a client that can't shade: plain sea, and nothing else is lost
		local make = CreateColor
		for _, how in ipairs({ "no CreateColor", "an older SetGradient" }) do
			start("MAGE")
			local set
			if how == "no CreateColor" then CreateColor = nil
			else CreateColor = function() return 1 end end
			openMap()
			local shaded, bare = 0, nil
			for _, r in ipairs(seas()) do if r[5] ~= r[6] then shaded = shaded + 1 end end
			for _, p in ipairs(mapPage().panes) do for x = p.x + 20, p.x + p.w - 20, 8 do if seaAt(x, p.y - 1) < 1 or seaAt(x, p.y + p.h + 0.5) < 1 then bare = x end end end
			ok("sea (" .. how .. "): a plain band", shaded == 0 and not bare and #pins() > 0, shaded .. " " .. tostring(bare))
			if how ~= "no CreateColor" then M.errors = {} end -- (the game's own)
			clean("sea (" .. how .. ")")
		end
		CreateColor = make
	end

	-- a zone that does not fill the room
	start("MAGE") openMap() f = mapPage()
	W.MAP_PIECES[77] = { ["750:300:100:150"] = "51,52,53,54,55,56" }
	M.arts[1411] = 77
	ui.mapPath = { 1411 } redraw()
	do
		local p = f.panes[1]
		local ky = p.h / (p.v1 - p.v0) / 668
		ok("zone: sea over and under a wide one", p.y > 34.5 and seaAt(100, 34.5) == 1 and seaAt(100, p.y - 0.5) == 1 and seaAt(100, p.y + 0.012 * p.h) == 1 and seaAt(100, TALL - 1) == 1)
		ok("zone: ... none on its land", seaAt(100, p.y + 150 * ky + 1) == 0 and seaAt(100, p.y + 450 * ky - 1) == 0 and seaAt(100, p.y + p.h / 2) == 0)
		ok("zone: ... in its art's brighter tint", math.abs(seas()[1][7].color[1] - 0.210 * 0.78 / 0.5) < 0.0001)
	end
	M.arts[1413] = 2181 ui.mapPath = { 1413 } redraw()
	do
		local k = f.panes[1].h / (f.panes[1].v1 - f.panes[1].v0) / 330
		ok(("zone: the Barrens are %.1f%% larger than they were"):format(k * 100 - 100), math.abs(k - (TALL - 34) / 330) < 0.0001 and #seas() == 0, k)
	end
	-- a city's glow in the round corner of a zone's map
	M.maps[9006] = { "Corner town", 3, 1413, 1, M.maps[1413][5], M.maps[1413][6] + 5000, M.maps[1413][8] + 700, M.maps[1413][8] }
	pointAt(onScreen(12, TALL - 12))
	eq("zone: a glow in the round corner", tipText() .. " " .. tostring(glowWrong(f.panes[1], 9006)), "Corner town nil")
	eq("zone: ... line by line", #glow(), (CORNER + 1) * 3)
	M.maps[9006] = nil M.point(5, 5)
	clean("sea")

	-- every place of the list, picked or not: whole on the map, and never under its own row
	start("MAGE") openMap() f = mapPage()
	M.here = nil
	do
		local wrong, n, tops = nil, 0, 0
		for _, place in ipairs(W.PLACES) do
			W.drivers = {} driver("Solo", 100, place.name) ui.mapPick = "solo" UI.RefreshNow()
			local pin = pinOf("Solo")
			if W.PlaceWorld(place) and M.maps[select(1, W.PlaceWorld(place)) == 1 and 1414 or 1415] and pin then
				n = n + 1
				local x0, y0, x1, y1 = box(pin)
				local cx, cy, r = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2
				if y0 < 24 then wrong = place.name .. " over the names" end
				local dx, dy = math.max(0, CORNER - math.min(cx, WIDE - cx)), math.max(0, cy - (TALL - CORNER))
				if x0 < 0 or x1 > WIDE or y1 > TALL or (dx > 0 and dy > 0 and math.sqrt(dx ^ 2 + dy ^ 2) + r > CORNER) then wrong = place.name .. " over the rim" end
				if hidden(pin, r) then wrong = place.name .. " under its row" end
				if atSide() == "top" then tops = tops + 1 elseif atSide() ~= "bottom" then wrong = place.name .. ": " .. atSide() end
			end
		end
		ok("places: " .. n .. " pins, each whole, none under its row (" .. tops .. " with the row at the top)", not wrong and n > 40 and tops > 0, wrong)
	end

	-- the row
	W.drivers = {} ui.mapPick = nil
	M.here = { 1411, 0.5, 0.5 }
	driver("Orgy", 9000, "Orgrimmar", { mapID = 1454, x = 0.5, y = 0.6 })
	driver("South", 5000, "Tanaris", { mapID = 1446, x = 0.4, y = 0.75 })
	redraw()
	M.click(pinOf("Orgy")) M.run(1)
	do
		local x0, y0, x1, y1 = box(f.card)
		ok("row: on the map, 8 from its sides and its bottom", x0 == 8 and x1 == WIDE - 8 and y1 == TALL - 8 and y1 - y0 == 58)
		ok("row: ... which keeps its size", f.map:GetHeight() == TALL and #f.panes == 2)
		local glass, lowest = f.float.kids[1], f.card:GetFrameLevel()
		ok("row: ... on nearly solid glass, above every pin", glass.color[4] > 0.9 and lowest > pinOf("South").danger:GetFrameLevel() and lowest > pinOf("Orgy").danger:GetFrameLevel() + 1)
	end
	local px, py = middle(pinOf("South"))
	do -- what is under the row is out of reach
		local card = f.card
		local cx, cy = onScreen(40, TALL - 30)
		C_Map.Kept, M.lit = C_Map.GetMapInfoAtPosition, 0
		local asks = 0
		C_Map.GetMapInfoAtPosition = function(...) asks = asks + 1 return C_Map.Kept(...) end
		pointAt(cx, cy + 60) asks = 0
		eq("row: the pointer is on it", pointAt(cx, cy), card)
		ok("row: ... and no zone under it lights up", #glow() == 0 and tipText():find("^Orgy") and not f.map.scripts.OnUpdate and asks == 0, tipText())
		eq("row: a pin under it takes no click", M.clickAt(px, py), card)
		ok("row: ... nor does the map", M.clickAt(cx, cy) == card and names() == "Orgy" and #f.panes == 2 and asks == 0)
		M.clickAt(cx, cy, "RightButton")
		C_Map.GetMapInfoAtPosition, C_Map.Kept = C_Map.Kept, nil
	end
	M.click(pinOf("Orgy"))
	ok("row: the same pin again keeps it, as before", names() == "Orgy" and atSide() == "bottom")
	hit = M.click(rows()[1].request)
	ok("row: Request works above the map", hit == WuberRequestButton and W.ride and W.ride.driverKey == "orgy")
	W.ClearRide() M.mouse = nil UI.SelectTab("Map") M.run(30)
	for _, d in pairs(W.drivers) do d.heard, d.at, d.last = M.now, M.now, M.now end redraw()

	-- at the top
	ui.mapPick = "south" UI.RefreshNow() M.run(1)
	ok("row: over the picked pin it goes to the top, under the names", atSide() == "top" and not hidden(pinOf("South"), 10.4), atSide())
	M.mouse = rows()[1].request M.script(M.mouse, "OnEnter") M.run(1)
	do
		local l1, b1, w1 = M.rect(WuberRequestButton)
		local l2, b2, w2 = M.rect(rows()[1].request)
		ok("row: the secure button lies over its Request there", WuberRequestButton:IsVisible() and math.abs(l1 - l2) < 0.2 and math.abs(b1 - b2) < 0.2 and math.abs(w1 - w2) < 0.2)
		ui.mapPick = "orgy" UI.RefreshNow()
		l1, b1 = M.rect(WuberRequestButton)
		l2, b2 = M.rect(rows()[1].request)
		ok("row: ... and goes with it", atSide() == "bottom" and WuberRequestButton:IsVisible() and math.abs(b1 - b2) < 0.2)
		local x, y = middle(rows()[1].request)
		ui.mapPick = nil UI.RefreshNow() M.mouse = nil
		ok("row: gone, nothing is left there to click", not WuberRequestButton:IsVisible() and M.top(x, y) == f.map)
	end
	ui.mapPick = "south" UI.RefreshNow() M.run(1)
	hit, did = M.click(rows()[1].request)
	ok("row: at the top Request works too", hit == WuberRequestButton and did and did:find("^/w South ") and W.ride, did)
	W.ClearRide() M.mouse = nil UI.SelectTab("Map") M.run(30)
	for _, d in pairs(W.drivers) do d.heard, d.at, d.last = M.now, M.now, M.now end redraw()

	-- it does not jump
	ui.mapPick = "south" UI.RefreshNow()
	local moved
	for i = 1, 20 do
		W.drivers.south.price, W.drivers.south.state = i * 1000, i % 3 == 0 and "busy" or "open"
		W.drivers.south.mapID, W.drivers.south.x, W.drivers.south.y = 1446, 0.4, 0.6 - i * 0.03
		redraw()
		if atSide() ~= "top" then moved = i end
	end
	ok("row: at the top it stays while the same one is picked, wherever they go", not moved and not hidden(pinOf("South"), 0), moved)
	ui.mapPick = "orgy" redraw()
	eq("row: another one's begins at the bottom", atSide(), "bottom")
	M.here = { 1446, 0.4, 0.6 } M.run(2)
	ok("row: the player's own dot comes under it: it makes way", atSide() == "top" and not hidden(f.me, 5), atSide())
	M.here = { 1446, 0.4, -0.35 } M.run(2) M.here = { 1446, 0.4, 0.6 } M.run(2)
	eq("row: ... once, not to and fro", atSide(), "top")
	ui.mapPick = nil redraw() ui.mapPick = "orgy" redraw()
	eq("row: picked with the dot there, it begins at the top", atSide(), "top")
	ui.mapPick, M.here = nil, { 1411, 0.5, 0.5 } redraw() ui.mapPick = "orgy" redraw()
	M.mouse = f.card M.here = { 1446, 0.4, 0.6 } M.run(2)
	eq("row: never from under the pointer", atSide(), "bottom")
	M.mouse = nil M.run(2)
	eq("row: ... but once that has gone", atSide(), "top")
	-- the pin before the dot: a dot under the row at the bottom, the pin under it at the top
	driver("North", 5, "Unknown", { mapID = 1414, x = 0.5, y = 0.09 })
	ui.mapPick = "north" redraw()
	ok("row: the pin counts for more than the dot", atSide() == "bottom" and not hidden(pinOf("North"), 10.4), atSide())
	-- on a zone's map
	M.here = nil W.drivers.north = nil
	M.arts[1413] = 2181
	ui.mapPath, ui.mapPick = { 1413 }, "south" W.drivers.south.mapID, W.drivers.south.x, W.drivers.south.y = 1413, 0.45, 0.93 redraw()
	ok("row: on a zone's map it goes under the heading", atSide() == "top" and names() == "South", atSide())
	M.clickAt(select(1, onScreen(200, 300)), select(2, onScreen(200, 300)), "RightButton")
	ok("row: a right click beside it goes back", #f.panes == 2 and names() == "South")
	ui.mapPick = nil redraw()
	clean("row")

	-- in a fight
	ui.mapPick = "orgy" redraw()
	M.mouse = rows()[1].request M.script(M.mouse, "OnEnter") M.run(1)
	M.combat(true) M.run(1)
	M.here = { 1446, 0.4, 0.6 } M.mouse = nil M.run(2)
	ok("row: in a fight it moves too, with no secure button", atSide() == "top" and not WuberRequestButton:IsVisible())
	hit = M.click(rows()[1].request)
	ok("row: ... and its plain Request asks", not hit.name and W.ride and W.ride.driverKey == "orgy")
	W.ClearRide() UI.SelectTab("Map") M.run(1) M.combat(false) M.run(2) M.mouse = nil
	clean("row in combat")

	-- the label
	local function label() return f.pill:IsVisible() and f.line:GetText() or nil end
	W.drivers, M.here = {}, { 1411, 0.5, 0.5 } ui.mapPath, ui.mapPick = {}, nil redraw()
	for _, t in ipairs(W.Theme.THEMES) do
		W.db.theme = t.key W.Fire("SETTINGS", "theme")
		local glass = f.pill.kids[1]
		ok("label (" .. t.key .. "): nobody online", label() == "No drivers online" and glass.color[1] == t.colours.glass[1] and glass.color[4] > 0.9 and f.line.color[1] == t.colours.text[1])
	end
	W.db.theme = "blue" W.Fire("SETTINGS", "theme")
	do
		local x0, y0, x1, y1 = box(f.pill)
		ok("label: small, in the middle near the bottom", math.abs(x0 + x1 - WIDE) < 0.01 and y1 == TALL - 8 and y1 - y0 == 26 and x1 - x0 < 200 and f.line:GetStringWidth() <= x1 - x0 - 20)
		ok("label: it does not catch the mouse", not f.pill:IsMouseEnabled() and M.top(middle(f.pill)) == f.map)
	end
	driver("Orgy", 9000, "Orgrimmar", { mapID = 1454, x = 0.5, y = 0.6 }) redraw()
	eq("label: with pins there is none", label(), nil)
	ui.mapPath = { 1446 } redraw()
	eq("label: nobody in the open zone", label(), "No drivers to Tanaris right now")
	W.drivers = {} driver("Nowhere", 50, "Unknown") ui.mapPath = {} redraw()
	eq("label: nobody whose place is known", label(), "Position not shared by the game here")
	driver("Orgy", 9000, "Orgrimmar", { mapID = 1454, x = 0.5, y = 0.6 })
	W.ride = { id = "ride-label", state = "accepted", driver = "Orgy", driverKey = "orgy", addr = "Orgy", dest = "Orgrimmar", price = 9000, at = M.now }
	redraw()
	ok("label: the ride's destination, in the accent", label() == W.PlaceLabel("Orgrimmar") and f.line.color[1] == W.Theme.C.accent[1])
	M.click(pinOf("Orgy"))
	eq("label: a row takes its place", label(), nil)
	W.ClearRide() ui.mapPick = nil redraw()
	clean("label")

	-- the words that stood under the map are gone, in every language
	local found
	for _, file in ipairs(M.files(dir, toc)) do
		local h = io.open(dir .. "/" .. file, "rb")
		if h:read("*a"):find("Pick a driver", 1, true) then found = file end
		h:close()
	end
	eq("label: \"Pick a driver\" is nowhere", found, nil)
end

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
		bad = bad or clash(r2)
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
			local s2 = tagColour(rows()[3])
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
	-- where the player can't ask at all the button is dead: the tag says why, on both tabs (seen in the game: Stormwind, in Stormwind)
	W.SeenWaiting = waits
	local there, grouped, with2, active = W.AlreadyAt, W.InGroup, W.InGroupWith, W.RideActive
	W.drivers = {}
	at("Ana", 100, { dest = "Gadgetzan" }) at("Bea", 20000, { dest = "Tanaris" }) at("Maximilianus", 30000, { state = "busy", service = "" })
	local function dead(name, set, word, line, who)
		set()
		for _, tab in ipairs({ "Ride", "Map" }) do
			UI.SelectTab(tab) M.run(1)
			if tab == "Map" and not f.list:IsVisible() then M.click(pinOf("Ana")) end
			UI.RefreshNow()
			local bad
			for _, r2 in ipairs(rows()) do
				local hit2 = who == nil or r2.driver.key == who
				if hit2 ~= (r2.request.inactive == true) then bad = r2.name.text .. ": button" end
				if hit2 ~= (r2.tag:IsVisible() and r2.state.text == word) then bad = r2.name.text .. ": tag " .. r2.state.text end
				if r2.request.inactive and not r2.tag:IsVisible() then bad = r2.name.text .. ": dead without a word" end
				if hit2 and rawget(r2, "cheap") and r2.cheap:IsVisible() then bad = "marked as cheapest" end
				bad = bad or clash(r2)
			end
			ok(name .. " (" .. tab .. "): the tag says why the button is dead", not bad and #rows() == 3, bad)
			M.script(rows()[1], "OnEnter")
			ok(name .. " (" .. tab .. "): ... and the tip in a sentence", table.concat(GameTooltip.lines, "/"):find(line, 1, true), table.concat(GameTooltip.lines, "/"))
		end
		W.AlreadyAt, W.InGroup, W.InGroupWith, W.RideActive = there, grouped, with2, active
	end
	dead("here", function() W.AlreadyAt = function(dest) return dest == "Gadgetzan" and true or false end W.drivers.maximilianus.dest = "Tanaris" end, "You're here", "You're already there", "ana")
	M.units.party1 = { name = "Someone" }
	dead("group", function() W.InGroup = function() return true end W.InGroupWith = function() return false end end, "In a group", "Leave your group first")
	M.units.party1 = nil
	W.drivers, W.SeenWaiting, M.mouse = kept, waits, nil
	UI.SelectTab("Map") redraw()
	if not f.list:IsVisible() then M.click(pinOf("Ana")) end
	clean("reason")
end

do -- one at the very rim of the full map, another pin's list open: the small map reaches less far
	local kept = W.drivers
	local m2, out = M.maps[1414], nil
	for _, wx in ipairs({ 11500, 11800, 12000, -10150, -10300 }) do
		W.drivers = {} ui.mapPath, ui.mapSpot = {}, nil
		at("Ana", 100) at("Bea", 200) driver("Edge", 5, "Ratchet", { mapID = 1414, x = 0.5, y = (m2[7] - wx) / (m2[7] - m2[8]) }) UI.RefreshNow()
		if not pinOf("Edge") then out = "no pin at " .. wx end
		M.click(pinOf("Ana")) UI.RefreshNow()
		if names() ~= "Ana, Bea" then out = wx .. ": " .. names() end
	end
	ok("rim: the list opens all the same", not out, out)
	clean("rim")
	W.drivers, ui.mapPath, ui.mapSpot = kept, {}, nil redraw()
	if not f.list:IsVisible() then M.click(pinOf("Ana")) end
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
ok("spot: one is left: the card, on the whole map", names() == "Ana" and f.card:IsVisible() and not f.list:IsVisible() and f.map:GetHeight() > 300)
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

-- the summon box: Accept is offered until it is answered, and the landing is seen wherever the driver stands
do
	local yes = 0
	C_SummonInfo = { ConfirmSummon = function() yes = yes + 1 end, GetSummonConfirmSummoner = function() return "Cheap" end, GetSummonConfirmTimeLeft = function() return 100 end }
	start("MAGE")
	openMap()
	UI.SelectTab("Ride")
	driver("Cheap", 5000, "Orgrimmar")
	local zone, real = GetZoneText, GetRealZoneText
	local function box(id)
		M.here = { 1411, 0.5, 0.5 }
		GetZoneText, GetRealZoneText = function() return "Durotar" end, function() return "Durotar" end
		M.units.party1 = { name = "Cheap" } M.fire("GROUP_ROSTER_UPDATE")
		ride("summoning", { id = id, dest = "Orgrimmar", from = "Durotar", fromZone = "Durotar" })
		M.fire("CONFIRM_SUMMON") M.run(1)
	end
	box("s1")
	ok("summon: Accept is offered while the box is up", button("Accept summon") and W.ride.state == "portal", W.ride.state)
	M.click(button("Accept summon")) M.run(0.5)
	ok("summon: ... and gone once it is accepted", yes == 1 and not button("Accept summon") and shows("Your summon is under way") and not shows("didn't work out"), yes)
	M.run(20)
	eq("summon: standing still is no landing", W.ride.state, "portal")
	-- far off, at a spot whose name is not the ride's
	M.here = { 1446, 0.2, 0.8 } GetZoneText, GetRealZoneText = function() return "Tanaris" end, function() return "Tanaris" end
	M.run(3)
	ok("summon: carried off: arrived, with the fare to pay", W.ride.state == "arrived" and button("Pay 50s"), W.ride.state)
	W.ride = nil redraw("RIDE")
	box("s2") -- the game's own Accept
	C_SummonInfo.ConfirmSummon() M.run(0.5)
	ok("summon: the game's own Accept clears it too", not button("Accept summon") and shows("Your summon is under way"))
	M.fire("CONFIRM_SUMMON") M.run(1)
	ok("summon: a new box is offered again", button("Accept summon"))
	M.here = { 1446, 0.2, 0.8 } M.run(3)
	ok("summon: moving without a yes is no landing", W.ride.state == "portal", W.ride.state)
	M.here = { 1411, 0.5, 0.5 } C_SummonInfo.ConfirmSummon() M.run(1)
	for i = 1, 20 do M.here = { 1411, 0.5, 0.5 - i * 0.004 } M.run(1) end -- (about 14 yards a second: a fast mount)
	ok("summon: riding away is no landing", W.ride.state == "portal", W.ride.state)
	M.fire("CANCEL_SUMMON") M.run(1)
	ok("summon: a box that ran out goes back to the group", W.ride.state == "ingroup" and not button("Accept summon"), W.ride.state)
	W.ride = nil M.units.party1 = nil C_SummonInfo = nil GetZoneText, GetRealZoneText = zone, real
	redraw("RIDE") clean("summon")
end


do -- every tab has the Map's margins
	local function near(a, b) return a ~= nil and math.abs(a - b) < 0.01 end
	start("WARLOCK")
	for i = 1, 9 do driver("Lock" .. i, i * 1000, "Orgrimmar") end
	UI.Toggle(true) UI.SelectTab("Map") M.run(1)
	local win, map = WuberFrame, W.Mod("Glass.Window").PageOf("Map").frame.map
	local l, r, b = map:GetLeft(), map:GetRight(), map:GetBottom()
	ok("margins: 14 round the map", near(l - win:GetLeft(), 14) and near(win:GetRight() - r, 14) and near(b - win:GetBottom(), 14))
	ok("margins: the tabs and the close button too", near(win.tabs.Ride:GetLeft(), l) and near(win.close:GetRight(), r) and near(win:GetTop() - win.close:GetTop(), 14))
	UI.SelectTab("Ride") M.run(1)
	local list = rows()
	local scroll = list[1].parent.parent
	ok("margins: Ride, its rows and where its list ends", near(list[1]:GetLeft(), l) and near(list[1]:GetRight(), r) and near(scroll:GetBottom(), b) and near(list[6]:GetBottom(), b))
	for _ = 1, 20 do scroll.Wheel(-1) end
	ok("margins: ... scrolled to the end, no further", near(scroll.at, 3 * 64), scroll.at)
	UI.SelectTab("Settings") M.run(1)
	local row = shows(W.L["Window size"]).parent
	ok("margins: Settings", near(row:GetLeft(), l) and near(row.more:GetRight(), r))
	UI.SelectTab("Drive") M.run(1)
	ok("margins: Drive", button("Open") and near(button("Open"):GetLeft(), l))
	W.ride = { id = "ride-m", state = "accepted", driver = "Lock1", driverKey = "lock1", addr = "Lock1", dest = "Orgrimmar", price = 1000, at = M.now }
	UI.SelectTab("Ride") M.run(1)
	local low
	for _, f in ipairs(M.frames) do if rawget(f, "label") and f.kind == "Button" and M.visible(f) and f:GetBottom() and (not low or f:GetBottom() < low:GetBottom()) and f:GetWidth() > 300 then low = f end end
	ok("margins: Ride, its lowest button during a ride", low and near(low:GetBottom(), b) and near(low:GetLeft(), l) and near(low:GetRight(), r), low and low.label.text)
	W.ClearRide()
	clean("margins")
end
-- a client that knows less
for _, o in ipairs({ "noart", "noworld", "noat" }) do
	start("MAGE")
	openMap({ [o] = true })
	f = mapPage()
	ok(o .. ": both continents still show", #f.panes == 2 and #pins() > 0 or o == "noworld")
	ok(o .. ": ... out to the edges, named", f.panes[1].x == 0 and f.panes[2].x == f.panes[1].w and f.panes[2].x + f.panes[2].w == WIDE and f.names[1]:IsVisible() and f.names[2]:GetText() == "Eastern Kingdoms")
	if o == "noart" then
		ok("noart: pins on plain sea", tiles() == 0 and seaAt(50, 30) == 1 and seaAt(300, TALL - 1) == 1 and seaAt(100, 200) == 1)
		equalBoxes("noart")
		local file
		for _, r in ipairs(seas()) do if r[7].file ~= "color" then file = r[7].file end end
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

---------------------------------------------------------------------------
-- The colour themes
---------------------------------------------------------------------------

do
	-- every colour there is, shown or not, in the order the parts were made; not the map's spare pieces, which are coloured when they are next laid
	local function colours()
		local t, map, spare = {}, mapPage(), {}
		for _, list in ipairs({ map.tiles, map.sea, map.glow }) do for _, piece in ipairs(list) do if not piece:IsShown() then spare[piece] = true end end end
		for _, f in ipairs(M.frames) do
			if not spare[f] and (f.kind == "texture" or f.kind == "font" or f.kind == "EditBox") then
				local c = f.color
				t[#t + 1] = { f = f, says = ("%s %s %s %.4f %.4f %.4f %.4f %s"):format(f.kind, tostring(f.file), f.text or "", c[1], c[2], c[3], c[4] or 1, tostring(f.desaturated)) }
			end
		end
		return t
	end
	local function differ(a, b)
		if #a ~= #b then return #a .. " and " .. #b .. " parts" end
		for i, x in ipairs(a) do if x.says ~= b[i].says then return x.says .. " | " .. b[i].says end end
	end
	local function is(f, c, alpha)
		local got = f.color
		for i = 1, 3 do if math.abs(got[i] - c[i]) > 0.0001 then return false end end
		return not alpha or math.abs((got[4] or 1) - alpha) < 0.0001
	end
	local function fillOf(s) return (s.fill or s).parts[1] end
	local function dots() return shows("Colours").parent.dots end
	local function pick(key)
		W.db.theme = key
		W.Fire("SETTINGS", "theme")
	end
	local function themeOf(key) for _, t in ipairs(W.Theme.THEMES) do if t.key == key then return t end end end
	-- a Warlock who rides as well: every tab, a zone, a notice, the sum under a trade, a ride's end, the big button. Ends on the Map tab
	local function everything()
		openMap()
		pointAt(expect(1414, world(1446, 0.2, 0.8)))
		M.script(pinOf("Tana"), "OnClick", "LeftButton") M.run(1)
		ui.mapPath, ui.mapSpot = { 1411 }, nil UI.RefreshNow() M.run(1)
		UI.ShowDrive("console") M.run(1) UI.ShowDrive("crew") M.run(1)
		UI.Show("settings") M.run(1)
		UI.Toast("A warning", "warn") M.run(1)
		ride("arrived", { id = "theme" })
		M.units = { npc = { name = "Cheap" }, NPC = { name = "Cheap" } }
		TradeFrame:Show() M.fire("TRADE_SHOW") M.run(1)
		TradeFrame:Hide() M.fire("TRADE_CLOSED") M.units = {} W.ride = nil
		UI.SelectTab("Ride") redraw() UI.SelectTab("Map") M.run(40) -- (the notices are over)
	end

	-- Wride Blue is what the window always had
	start("MAGE")
	local T, blue = W.Theme, W.Theme.THEMES[1]
	eq("themes: Wride Blue is the default", W.db.theme .. " " .. T.theme.key, "blue blue")
	do
		local function say(c) return ("%.3f %.3f %.3f"):format(c[1], c[2], c[3]) end
		local wrong
		for name, want in pairs({ white = "1.000 1.000 1.000", text = "1.000 1.000 1.000", muted = "0.700 0.740 0.820", ink = "0.050 0.070 0.110", glass = "0.070 0.085 0.120",
			accent = "0.360 0.660 1.000", pin = "0.360 0.660 1.000", rest = "0.700 0.740 0.820", red = "1.000 0.420 0.420", amber = "1.000 0.760 0.360" }) do
			if say(T.C[name]) ~= want then wrong = name .. " " .. say(T.C[name]) end
		end
		for name, want in pairs({ tint = "0.500 0.580 0.720", sea = "0.150 0.190 0.250", zone = "0.780 0.900 1.000", glow = "0.160 0.480 1.000" }) do
			if say(blue.map[name]) ~= want then wrong = name .. " " .. say(blue.map[name]) end
		end
		ok("themes: ... with the colours the window always had", not wrong and not blue.map.own and not blue.ring, wrong)
	end
	do -- each has every colour, and is known to the saved data
		local wrong
		for _, t in ipairs(T.THEMES) do
			for _, name in ipairs({ "text", "muted", "glass", "accent", "amber" }) do if #(t.colours[name] or {}) ~= 3 then wrong = t.key .. " " .. name end end
			for _, name in ipairs({ "tint", "zone", "sea", "edge", "glow" }) do if #(t.map[name] or {}) ~= 3 then wrong = t.key .. " " .. name end end
			if t.colours.red or t.colours.ink or t.colours.white then wrong = t.key .. " changes what never changes" end
			WrideDB = { theme = t.key }
			if W.InitDB().theme ~= t.key then wrong = t.key .. " is not kept" end
			-- dark words on the accent and the pins, light ones on the panel: at least 4.5 to 1
			local function light(c) local s = 0 for i, k in ipairs({ 0.2126, 0.7152, 0.0722 }) do s = s + k * (c[i] <= 0.04045 and c[i] / 12.92 or ((c[i] + 0.055) / 1.055) ^ 2.4) end return s + 0.05 end
			local ink, col = light(T.C.ink), t.colours
			for name, ratio in pairs({ accent = light(col.accent) / ink, pin = light(col.pin or col.accent) / ink, text = light(col.text) / light(col.glass), muted = light(col.muted) / light(col.glass) }) do
				if ratio < 4.5 then wrong = t.key .. " " .. name .. " " .. ratio end
			end
			if light(col.rest or col.muted) / ink < 3 then wrong = t.key .. " rest" end -- (a bold number)
		end
		eq("themes: three, each whole, readable, and kept after a reload", #T.THEMES .. " " .. tostring(wrong), "3 nil")
		for _, bad in ipairs({ "violet", "classic", "frost", "shadow", "", 7, true, {} }) do
			WrideDB = { theme = bad }
			if W.InitDB().theme ~= "blue" then wrong = tostring(bad) end
		end
		WrideDB = {}
		ok("themes: a missing or bad saved value is Wride Blue", not wrong and W.InitDB().theme == "blue", wrong)
		W.db.theme = { "junk" }
		T.ApplyTheme()
		eq("themes: ... also when it goes bad later", T.theme.key, "blue")
	end
	do -- a colour given past T.Colour would not follow the theme
		local past = {}
		for _, file in ipairs(M.files(dir, toc)) do if file:find("^Glass/") or file == "Drive/Button.lua" then
			local n = 0
			for l in io.lines(dir .. "/" .. file) do
				n = n + 1
				if l:find(":SetTextColor(", 1, true) or (l:find(":SetVertexColor(", 1, true) and file ~= "Glass/Map.lua") then past[#past + 1] = file .. ":" .. n end
			end
		end end
		ok("themes: every text and texture is coloured by name", #past == 0, table.concat(past, ", "))
	end

	-- A switch gives the same as a login with that theme, on all there is, and back again gives what was there
	for _, key in ipairs({ "forever", "moon" }) do
		start("WARLOCK", nil, { theme = key })
		eq("themes (" .. key .. "): the saved one is on at login", W.Theme.theme.key, key)
		everything()
		local fresh = colours()
		start("WARLOCK")
		everything()
		local first = colours()
		local function switch(to) -- (a hidden tab's words are set when it is next shown)
			pick(to) M.run(1)
			UI.SelectTab("Settings") UI.SelectTab("Map") M.run(1)
		end
		switch(key)
		local after = colours()
		ok("themes (" .. key .. "): a switch recolours what is there", differ(first, after))
		eq("themes (" .. key .. "): ... all of it, as if it had been on from the start", differ(fresh, after), nil)
		ok("themes (" .. key .. "): the panels keep their solidity", is(fillOf(WuberFrame.surface), themeOf(key).colours.glass, 0.8)
			and is(fillOf(WuberDriveButton.face), themeOf(key).colours.glass, 0.8) and is(WuberMinimapButton.kids[1], themeOf(key).colours.glass, 0.9))
		switch("blue")
		eq("themes (" .. key .. "): and back again, exactly", differ(first, colours()), nil)
		clean("themes (" .. key .. ")")
	end

	-- on each tab at once, without a moment's wait
	start("WARLOCK")
	openMap()
	for _, tab in ipairs({ "Ride", "Drive", "Settings", "Map" }) do
		UI.SelectTab(tab) M.run(1)
		pick("moon")
		local t = themeOf("moon").colours
		ok("themes: at once on the tab " .. tab, is(fillOf(WuberFrame.tabs[tab].surface), t.accent, 0.92) and is(WuberFrame.tabs[tab].label, W.Theme.C.ink)
			and is(WuberFrame.close.icon, t.muted) and is(fillOf(WuberFrame.surface), t.glass, 0.8))
		if tab == "Ride" then ok("themes: ... a row's price, place and button", is(rows()[1].place, t.muted) and is(fillOf(rows()[1].request.surface), t.accent)) end
		pick("blue") M.run(0.5)
	end
	clean("themes: each tab")

	-- the map
	do
		local f = mapPage()
		local function art(want, grey)
			for _, t in ipairs(f.tiles) do if t:IsVisible() and (not is(t, want) or t.desaturated ~= grey) then return table.concat(t.color, " ") .. " " .. tostring(t.desaturated) end end
			return tiles() == 0 and "no art" or nil
		end
		eq("theme map: blue over grey art", art(blue.map.tint, true), nil)
		ok("theme map: no ring round the player's own dot", f.me:IsVisible() and not f.me.ring:IsVisible())
		for _, key in ipairs({ "forever", "moon", "blue" }) do
			local t = themeOf(key)
			M.point(5, 5)
			pointAt(expect(1414, world(1446, 0.2, 0.8)))
			local was = glow()[1]
			ok("theme map (" .. key .. "): (a zone glows)", was)
			pick(key)
			eq("theme map (" .. key .. "): the continents", art(t.map.tint, not t.map.own), nil)
			tick() M.run(0.2)
			local lit = #glow() > 0
			for _, g in ipairs(glow()) do lit = lit and is(g, t.map.glow) end
			ok("theme map (" .. key .. "): the glow under a still pointer is the new one", lit, #glow())
			ok("theme map (" .. key .. "): the pins", is(fillOf(pinOf("Orgy").surface), t.colours.pin or t.colours.accent, 1)
				and is(fillOf(pinOf("Boot").surface), t.colours.rest or t.colours.muted, 1) and is(fillOf(f.goal.surface), t.colours.pin or t.colours.accent, 0.35)
				and is(fillOf(f.me.surface), { 1, 1, 1 }, 1))
			eq("theme map (" .. key .. "): a ring round the player's own dot", f.me.ring:IsVisible(), t.ring == true)
			ui.mapPath = { 1411 } UI.RefreshNow()
			eq("theme map (" .. key .. "): an opened zone", art(t.map.zone, not t.map.own), nil)
			-- with the tab hidden, and with the window shut
			UI.SelectTab("Settings") M.run(1) pick("forever") pick("moon") UI.SelectTab("Map")
			eq("theme map (" .. key .. "): changed on the Settings tab", art(themeOf("moon").map.zone, true), nil)
			pick(key) ui.mapPath = {} UI.RefreshNow()
			UI.Toggle(false) pick("forever") M.run(1) UI.Toggle(true) UI.SelectTab("Map")
			eq("theme map (" .. key .. "): changed with the window shut", art(themeOf("forever").map.tint, false), nil)
			pick(key) M.run(1)
		end
		ok("theme map: in WoW Forever the pins are not the accent", themeOf("forever").colours.pin and themeOf("forever").colours.pin[3] == 1)
		clean("theme map")
		start("MAGE", nil, { theme = "forever" })
		openMap({ noart = true })
		eq("theme map: without art, the theme's sea", table.concat(mapPage().sea[1].color, " "), table.concat(themeOf("forever").map.sea, " ") .. " 1")
		clean("theme map: noart")
	end

	-- in a fight, with the big button (a secure one) in sight
	start("WARLOCK")
	openMap() UI.ShowDrive("console") M.run(2)
	M.combat(true) M.run(1)
	pick("forever") M.run(1)
	ok("themes: in a fight too, the big button as well", WuberDriveButton:IsVisible() and is(fillOf(WuberDriveButton.face), themeOf("forever").colours.glass, 0.8)
		and is(WuberDriveButton.title, themeOf("forever").colours.text))
	for _, tab in ipairs({ "Ride", "Map", "Settings" }) do UI.SelectTab(tab) M.run(1) end
	M.click(dots()[3]) M.run(1)
	eq("themes: ... by a click", W.db.theme .. " " .. W.Theme.theme.key, "moon moon")
	M.combat(false) M.run(1)
	clean("themes: combat")

	-- the row in Settings
	start("WARLOCK")
	W.db.sound = true
	UI.Show("settings") M.run(1)
	local row = shows("Colours").parent
	ok("theme row: right under Glass", math.abs(shows("Glass").parent:GetTop() - row:GetTop() - 44) < 0.001 and row:GetTop() - shows("Sounds").parent:GetTop() == 44)
	for i, t in ipairs(W.Theme.THEMES) do
		local b, sounds = dots()[i], 0
		local sound = W.Sound
		W.Sound = function(name) if name == "click" then sounds = sounds + 1 end return sound(name) end
		M.click(b)
		W.Sound = sound
		eq("theme row (" .. t.key .. "): a click picks it, with the click's sound", W.db.theme .. " " .. W.Theme.theme.key .. " " .. sounds, t.key .. " " .. t.key .. " 1")
		eq("theme row (" .. t.key .. "): its name stands beside the label, and in the tip", row.name:GetText() .. "/" .. tipText(), t.name .. "/" .. t.name)
		local wrong
		for j, other in ipairs(dots()) do
			local c = (W.Theme.THEMES[j] or {}).colours -- (the fourth is the player's own)
			if not is(fillOf(other.ring), { 1, 1, 1 }, i == j and 1 or 0.22) then wrong = "ring " .. j end
			if c and (not is(fillOf(other.face.surface), c.glass, 1) or not is(other.face.half, c.accent, 1)) then wrong = "dot " .. j end
			if other:GetWidth() ~= 28 or other:GetHeight() ~= 28 or (j > 1 and math.abs(other:GetLeft() - dots()[j - 1]:GetRight() - 10) > 0.001) then wrong = "place " .. j end
		end
		ok("theme row (" .. t.key .. "): the white ring is on that dot alone, each dot in its own colours", not wrong, wrong)
		ok("theme row (" .. t.key .. "): the name is whole and quiet", is(row.name, t.colours.muted) and row.name:GetStringWidth() <= row.name:GetWidth(), row.name:GetWidth())
	end
	eq("theme row: the dots end at the row's edge", dots()[4]:GetRight(), row:GetRight())
	pick("forever")
	eq("theme row: it follows a change from elsewhere", row.name:GetText(), "WoW Forever")
	M.mouse = nil
	clean("theme row")
	local saved = WrideDB
	start("WARLOCK", nil, saved)
	eq("themes: kept after a reload", W.db.theme .. " " .. W.Theme.theme.key, "forever forever")
	for _, l in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
		start("WARLOCK", l, { theme = "forever" })
		UI.Show("settings") M.run(1)
		local word = shows(W.L["Colours"])
		local r2 = word and word.parent
		ok("theme row (" .. l .. "): translated, the label and the longest name whole beside the dots", r2 and rawget(r2, "dots") and (l == "enUS" or W.L["Colours"] ~= "Colours")
			and word:GetRight() < r2.name:GetLeft() and r2.name:GetStringWidth() <= r2.name:GetWidth() and r2.name:GetRight() < r2.dots[1]:GetLeft())
		local last = shows(W.L["Whisper back to public requests"]).parent
		ok("theme row (" .. l .. "): the last row is still on the page", last:GetBottom() > WuberFrame:GetBottom() + 16)
		-- (a label longer than any of these is made smaller, and leaves the name its room)
		r2.label:SetText("Colours of the window")
		ok("theme row (" .. l .. "): a long label goes smaller", r2.name:GetStringWidth() <= r2.name:GetWidth() and r2.label:GetRight() < r2.name:GetLeft(), r2.name:GetWidth())
		clean("theme row (" .. l .. ")")
	end
end

---------------------------------------------------------------------------
-- The player's own theme
---------------------------------------------------------------------------

do
	local PARTS = { "glass", "accent", "text", "muted", "map", "pin", "glow" }
	local LOCALES = { "enUS", "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
	local function is(f, c, alpha)
		local got = f.color
		for i = 1, 3 do if math.abs(got[i] - c[i]) > 0.0001 then return false end end
		return not alpha or math.abs((got[4] or 1) - alpha) < 0.0001
	end
	local function fillOf(s) return (s.fill or s).parts[1] end
	local function rimOf(s) return s.rim.parts[1] end
	local function dots() return shows(W.L["Colours"]).parent.dots end
	local function editor() local e = W.Mod("Glass.Window").PageOf("Settings").editor.frame return e and e:IsVisible() and e or nil end
	local function openEditor() UI.Show("settings") M.run(1) M.click(dots()[4]) return editor() end
	local function own(t) -- { part = { r, g, b } }, the rest Wride Blue's
		local out = {}
		for k, c in pairs(t) do out[k] = { c[1], c[2], c[3] } end
		return out
	end
	local function set(t) W.db.theme, W.db.ownTheme = "mine", own(t) W.Fire("SETTINGS", "theme") end
	local function rgb(c) return c and ("%.3f %.3f %.3f"):format(c[1], c[2], c[3]) end
	local function saved() local out = {} for i, p in ipairs(PARTS) do out[i] = rgb(W.db.ownTheme and W.db.ownTheme[p]) or "-" end return table.concat(out, " / ") end
	local INK, WHITE = { 0.05, 0.07, 0.11 }, { 1, 1, 1 }

	-- The game's colour wheel. new: SetupColorPickerAndShow, else the older fields. As in the game it tells its first colour at once, rounded;
	-- hideFirst: Okay and Cancel shut it before they call (the Classic one), else after
	local function wheel(new, hideFirst)
		local p = CreateFrame("Frame", "ColorPickerFrame", UIParent)
		p:Hide()
		p.at, p.shows = { 1, 1, 1 }, 0
		local function said() local f = p.swatchFunc or p.func if f then f() end end
		local function round(v) return math.floor(v * 255 + 0.5) / 255 end
		function p.GetColorRGB() return p.at[1], p.at[2], p.at[3] end
		function p.Move(r, g, b) p.at = { r, g, b } said() end
		if new then
			p.SetupColorPickerAndShow = function(self, info)
				self.swatchFunc, self.cancelFunc, self.hasOpacity, self.opacityFunc = info.swatchFunc, info.cancelFunc, info.hasOpacity, info.opacityFunc
				self.previousValues = { r = info.r, g = info.g, b = info.b }
				p.Move(round(info.r), round(info.g), round(info.b))
				p.shows = p.shows + 1
				self:Show()
			end
		else
			p.SetupColorPickerAndShow = false -- (it has none)
			p.SetColorRGB = function(_, r, g, b) p.Move(round(r), round(g), round(b)) end
			ShowUIPanel = function(f) p.shows = p.shows + 1 f:Show() end
		end
		local function done(fn) if hideFirst then p:Hide() fn() else fn() p:Hide() end end
		function p.Okay() done(said) end
		function p.Cancel() done(function() if p.cancelFunc then p.cancelFunc(p.previousValues) end end) end
		return p
	end
	local function noWheel() ColorPickerFrame, ShowUIPanel = nil, nil end
	noWheel()

	-- the dots
	start("WARLOCK")
	UI.Show("settings") M.run(1)
	do
		local keys = {}
		for i, b in ipairs(dots()) do keys[i] = b.theme.key end
		eq("own: four dots, the own theme furthest right", table.concat(keys, " "), "blue forever moon mine")
		local b = dots()[4]
		ok("own: its dot is the many-coloured one", b.face.wheel and b.face.wheel.file:find("rainbow") and not rawget(b.face, "half"))
		M.point((function(l, bottom, w, h) return l + w / 2, bottom + h / 2 end)(M.rect(b)))
		eq("own: its tip says what a click does", table.concat(GameTooltip.lines, " / "), "My theme / Click to change its colours.")
		ok("own: nothing is saved before it is clicked", W.db.ownTheme == nil and W.db.theme == "blue")
	end

	-- the built-in themes are what they were (as numbers, from before there was an own one)
	do
		local WANT = {
			blue = { text = "1.000 1.000 1.000", muted = "0.700 0.740 0.820", glass = "0.070 0.085 0.120", accent = "0.360 0.660 1.000", amber = "1.000 0.760 0.360", pin = "0.360 0.660 1.000", rest = "0.700 0.740 0.820",
				tint = "0.500 0.580 0.720", zone = "0.780 0.900 1.000", sea = "0.150 0.190 0.250", edge = "0.210 0.244 0.302", glow = "0.160 0.480 1.000" },
			forever = { text = "1.000 0.945 0.816", muted = "0.824 0.741 0.580", glass = "0.121 0.074 0.034", accent = "0.949 0.741 0.239", amber = "1.000 0.580 0.251", pin = "0.384 0.722 1.000", rest = "0.824 0.741 0.580",
				tint = "0.580 0.580 0.580", zone = "0.820 0.820 0.820", sea = "0.130 0.190 0.200", edge = "0.312 0.235 0.110", glow = "1.000 0.520 0.080" },
			moon = { text = "1.000 1.000 1.000", muted = "0.671 0.690 0.733", glass = "0.078 0.085 0.105", accent = "0.835 0.871 0.925", amber = "1.000 0.760 0.360", pin = "0.835 0.871 0.925", rest = "0.420 0.440 0.490",
				tint = "0.560 0.580 0.630", zone = "0.880 0.900 0.940", sea = "0.170 0.190 0.220", edge = "0.235 0.244 0.265", glow = "0.280 0.380 0.580" },
		}
		local function wrong(copy)
			for key, want in pairs(WANT) do
				local theme
				for _, t in ipairs(W.Theme.THEMES) do if t.key == key then theme = t end end
				if copy then W.Theme.CopyToMine(theme) end
				W.db.theme = copy and "mine" or key W.Fire("SETTINGS", "theme")
				for name, c in pairs(want) do
					local got = W.Theme.theme.map[name] or W.Theme.C[name]
					if rgb(got) ~= c and not (copy and name == "amber") then return key .. " " .. name .. " " .. rgb(got) end
				end
				for name, as in pairs({ veil = WHITE, knob = WHITE, mapveil = WHITE, onaccent = INK, onpin = INK, onrest = INK, onmuted = INK, pinrim = INK, restrim = INK, word = W.Theme.C.accent }) do
					if rgb(W.Theme.C[name]) ~= rgb(as) then return key .. " " .. name .. " " .. rgb(W.Theme.C[name]) end
				end
				if (W.Theme.theme.map.own == true) ~= (key == "forever") or (W.Theme.theme.ring == true) ~= (key == "moon") then return key .. " own or ring" end
			end
		end
		eq("own: the three themes are unchanged", wrong(), nil)
		eq("own: a copy of each looks as that theme (but for WoW Forever's amber)", wrong(true), nil)
		eq("own: ... and copying changed none of them", wrong(), nil)
		clean("own: copies")
	end

	-- the first click copies what is on, and opens the editor; each click opens it again
	start("WARLOCK", nil, { theme = "forever" })
	ok("own: a click opens the editor", openEditor() and not shows("Window size"))
	eq("own: ... picks it", W.db.theme .. " " .. W.Theme.theme.key, "mine mine")
	eq("own: ... as a copy of the theme in use", saved(), "0.121 0.074 0.034 / 0.949 0.741 0.239 / 1.000 0.945 0.816 / 0.824 0.741 0.580 / 0.722 0.596 0.408 / 0.384 0.722 1.000 / 1.000 0.520 0.080")
	M.click(button("Back"))
	ok("own: Back shows the list again", not editor() and shows("Window size") and shows("My theme"))
	W.Theme.SetMine("accent", 1, 0, 0)
	W.db.theme = "blue" W.Fire("SETTINGS", "theme")
	M.click(dots()[4])
	ok("own: later it is the saved one, not a new copy", editor() and rgb(W.db.ownTheme.accent) == "1.000 0.000 0.000" and is(fillOf(WuberFrame.tabs.Settings.surface), { 1, 0, 0 }))
	M.click(button("Back")) M.click(dots()[4])
	ok("own: a click while it is on opens it too", editor())

	-- leaving it
	for _, how in ipairs({ "another tab", "its own tab", "the window", "another theme" }) do
		if not editor() then openEditor() end
		if how == "another tab" then M.click(WuberFrame.tabs.Map) M.click(WuberFrame.tabs.Settings)
		elseif how == "its own tab" then M.click(WuberFrame.tabs.Settings)
		elseif how == "the window" then UI.Toggle(false) UI.Toggle(true)
		else W.db.theme = "moon" W.Fire("SETTINGS", "theme") end
		M.run(1)
		ok("own: " .. how .. " leaves the editor for the list", not editor() and shows("Window size"))
	end
	clean("own: in and out")

	-- every part can be clicked, and tells its name
	start("WARLOCK")
	local e = openEditor()
	do
		local NAMES = { glass = "Panels", accent = "Buttons", text = "Text", muted = "Quiet text", map = "Map", pin = "Pins", glow = "Zone glow" }
		-- a spot of each that is its own: the middle, but for those with something on them
		for _, part in ipairs(PARTS) do
			local b = e.parts[part]
			local l, bottom, w, h = M.rect(b)
			local x, y = l + w / 2, bottom + h / 2
			if part == "glass" then x, y = l + 6, bottom + 6 elseif part == "map" then x = l + w - 12 end
			M.mouse = nil
			eq("own (" .. part .. "): the pointer finds it", M.point(x, y) == b and GameTooltip.lines[1], NAMES[part])
			M.clickAt(x, y)
			local lit = {}
			M.point(1, 1)
			for _, p in ipairs(PARTS) do if e.parts[p].line.parts[1]:IsVisible() then lit[#lit + 1] = p end end
			eq("own (" .. part .. "): a click picks it, and it alone is outlined", e.name:GetText() .. "/" .. table.concat(lit, " "), NAMES[part] .. "/" .. part)
			ok("own (" .. part .. "): large enough to hit", w >= 28 and h >= 28, w .. " x " .. h)
			-- the first bright colour goes to it at once
			M.click(e.swatches[10])
			eq("own (" .. part .. "): a colour goes to it", rgb(W.db.ownTheme[part]), "1.000 0.400 0.400")
			ok("own (" .. part .. "): ... and is marked", e.swatches[10].on and not e.swatches[1].on)
		end
		eq("own: 27 colours", #e.swatches, 27)
	end
	clean("own: parts")

	-- each part's colour is found where it belongs, on every tab
	do
		local C = { glass = { 0.10, 0.02, 0.20 }, accent = { 0.90, 0.50, 0.10 }, text = { 0.95, 0.90, 0.85 }, muted = { 0.60, 0.80, 0.60 }, map = { 0.40, 0.60, 0.50 }, pin = { 0.90, 0.20, 0.80 }, glow = { 0.10, 0.70, 0.30 } }
		start("WARLOCK")
		openMap() M.run(1)
		pointAt(expect(1414, world(1446, 0.2, 0.8)))
		set(C)
		M.run(0.2) tick()
		local f = mapPage()
		local function times(c, k) return { c[1] * k, c[2] * k, c[3] * k } end
		local wrong
		for _, t in ipairs(f.tiles) do if t:IsVisible() and not (is(t, C.map) and t.desaturated == true) then wrong = rgb(t.color) end end
		eq("own: the map's art has the tint, over grey", wrong, nil)
		ok("own: the sea is as the tinted art at its rim", is(f.sea[1], times(C.map, 0.42)), rgb(f.sea[1].color))
		local lit = #glow() > 0
		for _, g in ipairs(glow()) do lit = lit and is(g, C.glow) end
		ok("own: the zone's glow", lit)
		local rest = W.Theme.C.rest
		ok("own: the pins, a paused one duller", is(fillOf(pinOf("Orgy").surface), C.pin, 1) and is(fillOf(pinOf("Boot").surface), rest, 1) and rest[1] < C.pin[1] and rest[1] - rest[2] < C.pin[1] - C.pin[2])
		ui.mapPath = { 1411 } UI.RefreshNow()
		for _, t in ipairs(f.tiles) do if t:IsVisible() and not is(t, times(C.map, 1.55)) then wrong = rgb(t.color) end end
		eq("own: an opened zone is brighter", wrong, nil)
		for _, tab in ipairs({ "Ride", "Map", "Drive", "Settings" }) do
			UI.SelectTab(tab) M.run(1)
			ok("own: the window on the tab " .. tab, is(fillOf(WuberFrame.surface), C.glass, 0.8) and is(fillOf(WuberFrame.tabs[tab].surface), C.accent, 0.92) and is(WuberFrame.close.icon, C.muted)
				and is(WuberFrame.tabs[tab == "Ride" and "Map" or "Ride"].label, C.text))
			if tab == "Ride" then ok("own: ... a row", is(rows()[1].name, C.text) and is(rows()[1].place, C.muted) and is(fillOf(rows()[1].request.surface), C.accent, 0.92)) end
			-- a change is there at once
			W.Theme.SetMine("accent", 0.2, 0.9, 0.9) W.Theme.ApplyTheme()
			ok("own: ... a change on it, at once", is(fillOf(WuberFrame.tabs[tab].surface), { 0.2, 0.9, 0.9 }, 0.92))
			W.Theme.SetMine("accent", 0.9, 0.5, 0.1) W.Theme.ApplyTheme()
		end
		ok("own: the big button and the minimap's", is(fillOf(WuberDriveButton.face), C.glass, 0.8) and is(WuberMinimapButton.kids[1], C.glass, 0.9))
		-- the Map colour alone is changed while the Map tab is closed
		W.Theme.SetMine("map", 0.7, 0.3, 0.3) W.Theme.ApplyTheme()
		ui.mapPath = {} UI.SelectTab("Map") M.run(0.2)
		wrong = nil
		for _, t in ipairs(f.tiles) do if t:IsVisible() and not is(t, { 0.7, 0.3, 0.3 }) then wrong = rgb(t.color) end end
		eq("own: the map is laid anew when it is next seen", wrong, nil)
		clean("own: each tab")
	end

	-- WoW Forever's map keeps the art's own colours until a Map colour is picked
	start("WARLOCK", nil, { theme = "forever" }, function() M.map() end)
	openEditor() M.click(editor().swatches[17])
	ok("own: the picture has a piece of the map, in the art's own colours", #editor().tiles > 0 and editor().tiles[1].desaturated == false)
	eq("own: another part leaves the art its colours", W.Theme.theme.map.own, true)
	editor().Pick("map") M.click(editor().swatches[4])
	ok("own: a Map colour is over grey art", W.Theme.theme.map.own == nil and editor().tiles[1].desaturated == true)
	clean("own: the art's colours")

	-- dark or white words, whichever can be read; a light panel has dark rims and rows
	start("WARLOCK")
	openMap() M.run(1)
	for _, c in ipairs({ { { 1, 1, 1 }, INK }, { { 0.2, 0.09, 0.09 }, WHITE }, { { 1, 0.85, 0.4 }, INK }, { { 0, 0, 0.6 }, WHITE } }) do
		set({ accent = c[1], pin = c[1], muted = c[1], glass = c[1], text = c[2] })
		M.run(0.5)
		local name = "own (" .. rgb(c[1]) .. "): "
		local two = pinOf("Tana")
		ok(name .. "the words on a button and a pin", is(WuberFrame.tabs.Map.label, c[2]) and is(two.count, c[2]), rgb(two.count.color))
		ok(name .. "the pin's rim, and what lies on the panels", is(rimOf(pinOf("Orgy").surface), c[2], 1) and is(fillOf(WuberFrame.tabs.Ride.surface), c[2], 0.1) and is(rimOf(WuberFrame.surface), c[2], 0.42))
		UI.SelectTab("Ride") M.run(0.5)
		local here
		for _, r in ipairs(rows()) do if r.state:GetText() == "Paused" or r.state:GetText() == "You're here" then here = r end end
		ok(name .. "the words on a quiet tag", here and is(here.state, c[2]) and is(tagColour(here) and here.tag.surface.fill.parts[1], c[1]))
		UI.SelectTab("Map") M.run(0.5)
	end
	-- the game's tips stay dark, and a warning keeps its colour, with a shadow on a light panel
	set({ glass = { 1, 1, 1 }, text = { 0, 0, 0 }, muted = { 0.2, 0.2, 0.2 }, accent = { 0, 0, 0 } })
	do
		local got
		local tell = GameTooltip.SetText
		GameTooltip.SetText = function(self, t, r, g, b) got = { r, g, b } return tell(self, t) end
		W.Theme.TipShow(WuberFrame, "A tip")
		eq("own: dark words are light in the game's dark tip", rgb(got), "1.000 1.000 1.000")
		eq("own: ... and a link in the chat", W.Theme.Code("accent"), "|cff5ca8ff")
		local t = W.Theme.Text(WuberFrame, "sub", "amber")
		ok("own: amber stays amber, with a shadow on a light panel", is(t, { 1, 0.76, 0.36 }) and t.shadow and t.shadow[4] > 0.5)
		W.db.theme = "blue" W.Fire("SETTINGS", "theme")
		ok("own: ... which is gone on a dark one", t.shadow[4] == 0)
	end
	clean("own: light and dark")

	-- hard to read
	start("WARLOCK")
	e = openEditor()
	for _, c in ipairs({ { "glass", { 0.07, 0.085, 0.12 }, "" }, { "glass", { 1, 1, 1 }, "Hard to read" }, { "text", { 0, 0, 0 }, "Hard to read" }, { "muted", { 0.3, 0.3, 0.3 }, "" }, { "text", { 0.6, 0.6, 0.6 }, "Hard to read" } }) do
		W.Theme.SetMine(c[1], c[2][1], c[2][2], c[2][3]) W.Fire("SETTINGS", "theme")
		eq("own: " .. c[1] .. " " .. rgb(c[2]) .. ": the note", e.note:GetText(), c[3])
	end

	-- Start from
	for i, t in ipairs(W.Theme.THEMES) do
		M.click(e.dots[i])
		eq("own: Start from " .. t.name, rgb(W.db.ownTheme.accent) .. rgb(W.db.ownTheme.glass) .. W.db.theme, rgb(t.colours.accent) .. rgb(t.colours.glass) .. "mine")
		ok("own: ... the editor stays, nothing is hard to read", editor() and e.note:GetText() == "")
	end
	ok("own: without the game's wheel there is no button for it", not e.more:IsVisible())
	clean("own: Start from")

	-- the wheel, in each form the game has had
	for _, form in ipairs({ { "new", true, false }, { "Classic", true, true }, { "old", false, true } }) do
		local name = "wheel (" .. form[1] .. "): "
		local p
		start("WARLOCK", nil, nil, function() noWheel() p = wheel(form[2], form[3]) end)
		e = openEditor()
		M.click(e.parts.accent)
		local before = saved()
		M.click(button("More colours"))
		ok(name .. "it opens on the part's colour, with no opacity", p:IsShown() and p.shows == 1 and math.abs(p.at[1] - 0.36) < 0.003 and not p.hasOpacity)
		eq(name .. "... which changes nothing yet", saved(), before)
		p.Move(0.1, 0.8, 0.2)
		ok(name .. "a move shows at once", is(fillOf(WuberFrame.tabs.Settings.surface), { 0.1, 0.8, 0.2 }, 0.92) and rgb(W.db.ownTheme.accent) == "0.100 0.800 0.200")
		do -- many a second: the same tables, no new parts, no other drawing
			local kept, parts, drawnAgain, fire = W.db.ownTheme.accent, #M.frames, 0, W.Fire
			W.Fire = function(...) drawnAgain = drawnAgain + 1 return fire(...) end
			collectgarbage() collectgarbage()
			local size = collectgarbage("count")
			for i = 1, 200 do p.Move(i / 200, 0.5, 0.5) end
			collectgarbage() collectgarbage()
			W.Fire = fire
			ok(name .. "200 moves make nothing new", W.db.ownTheme.accent == kept and #M.frames == parts and drawnAgain == 0 and collectgarbage("count") - size < 20, collectgarbage("count") - size)
		end
		p.Cancel()
		eq(name .. "Cancel brings the colour from before back", saved(), before)
		ok(name .. "... in the window too", is(fillOf(WuberFrame.tabs.Settings.surface), { 0.36, 0.66, 1 }, 0.92) and not p:IsShown())
		M.click(button("More colours"))
		p.Move(0.9, 0.1, 0.1) p.Okay()
		eq(name .. "Okay keeps it", rgb(W.db.ownTheme.accent), "0.900 0.100 0.100")
		-- stale calls
		local function act() p.Move(0.3, 0.3, 0.3) p.Cancel() end
		local ways = {
			{ "another part was picked", function() M.click(e.parts.text) end },
			{ "a ready-made colour was picked", function() M.click(e.swatches[12]) end },
			{ "Start from was clicked", function() M.click(e.dots[3]) end },
			{ "Back was clicked", function() M.click(button("Back")) end },
			{ "another tab was opened", function() M.click(WuberFrame.tabs.Ride) end },
			{ "the window was closed", function() UI.Toggle(false) end },
			{ "another theme was picked", function() W.db.theme = "moon" W.Fire("SETTINGS", "theme") end },
		}
		for _, way in ipairs(ways) do
			UI.Toggle(true)
			e = editor() or openEditor()
			M.click(e.parts.accent) M.click(button("More colours"))
			p.Move(0.4, 0.5, 0.6)
			way[2]()
			local now = saved()
			ok(name .. way[1] .. ": the wheel is shut", not p:IsShown())
			act()
			eq(name .. "... and changes nothing any more", saved(), now)
		end
		-- another addon takes it
		UI.Toggle(true)
		e = openEditor()
		M.click(e.parts.accent) M.click(button("More colours")) p.Okay()
		local theirs, now = 0, saved()
		if form[2] then p:SetupColorPickerAndShow({ r = 1, g = 0, b = 0, swatchFunc = function() theirs = theirs + 1 end })
		else p.func = function() theirs = theirs + 1 end p:Show() end
		p.Move(0, 0, 1)
		if not form[2] then p.cancelFunc() end -- (one that leaves our Cancel there)
		M.click(button("Back"))
		ok(name .. "another addon's wheel is left alone", saved() == now and theirs > 0 and p:IsShown())
		-- in a fight
		p:Hide()
		openEditor()
		M.click(editor().parts.pin)
		M.combat(true) M.run(1)
		M.click(editor().swatches[11]) M.click(button("More colours"))
		p.Move(0.2, 0.3, 0.9) p.Okay()
		eq(name .. "in a fight too", rgb(W.db.ownTheme.pin), "0.200 0.300 0.900")
		M.click(button("Back")) M.click(dots()[2]) M.click(dots()[4]) UI.Toggle(false)
		M.combat(false) M.run(1)
		clean(name .. "all of it")
	end
	noWheel()

	-- the saved colours
	do
		local nan = 0 / 0
		local bad = { glass = { 0.1, 0.2 }, accent = { nan, 0, 0 }, text = "white", muted = { 0.5, 0.5, 1.5 }, map = { "0.5", 0.5, 0.5 }, pin = { -0.1, 0, 0 }, glow = { 0.1, 0.2, 0.3, 0.4 }, other = { 1, 1, 1 } }
		start("WARLOCK", nil, { theme = "mine", ownTheme = bad })
		eq("own: only what can be used is kept", saved() .. tostring(W.db.ownTheme.other) .. tostring(W.db.ownTheme.glow[4]), "- / - / - / - / - / - / 0.100 0.200 0.300nilnil")
		local C, B = W.Theme.C, W.Theme.THEMES[1]
		ok("own: ... and the rest is Wride Blue's", W.Theme.theme.key == "mine" and rgb(C.glass) == rgb(B.colours.glass) and rgb(C.accent) == rgb(B.colours.accent) and rgb(C.text) == rgb(B.colours.text)
			and rgb(C.muted) == rgb(B.colours.muted) and rgb(C.tint) == rgb(B.map.tint) and rgb(C.pin) == rgb(B.colours.accent) and rgb(C.glow) == "0.100 0.200 0.300")
		openMap() for _, tab in ipairs({ "Ride", "Drive" }) do UI.SelectTab(tab) M.run(1) end
		openEditor() M.click(editor().swatches[3])
		eq("own: a broken one can be given a colour", rgb(W.db.ownTheme.glass), "0.702 0.741 0.820")
		clean("own: bad values")
		for _, v in ipairs({ 7, "x", true, {} }) do
			start("WARLOCK", nil, { theme = "mine", ownTheme = v })
			ok("own: saved as " .. type(v) .. ": Wride Blue's colours", W.Theme.theme.key == "mine" and rgb(W.Theme.C.accent) == "0.360 0.660 1.000" and openEditor())
			clean("own: saved as " .. type(v))
		end
		start("WARLOCK")
		openEditor() M.click(editor().parts.muted) M.click(editor().swatches[14])
		local kept, was = WrideDB, saved()
		M.fire("PLAYER_LOGOUT")
		start("MAGE", nil, kept)
		eq("own: kept after a reload, for another character too", W.Theme.theme.key .. saved() .. rgb(W.Theme.C.muted), "mine" .. was .. "0.400 1.000 0.851")
		start("WARLOCK", nil, { theme = "violet" })
		eq("own: who had Shadow has Wride Blue", W.db.theme .. " " .. W.Theme.theme.key .. " " .. tostring(W.db.ownTheme), "blue blue nil")
		-- black and white in every part: nothing breaks
		for _, v in ipairs({ 0, 1 }) do
			local all = {}
			for _, p in ipairs(PARTS) do all[p] = { v, v, v } end
			start("WARLOCK", nil, { theme = "mine", ownTheme = all })
			openMap() M.run(1) ui.mapPath = { 1411 } UI.RefreshNow()
			local wrong
			for _, s in ipairs(mapPage().sea) do for i = 1, 3 do local c = s.color[i] if c ~= c or c < 0 or c > 1 then wrong = c end end end
			eq("own: all " .. v .. ": the sea has a colour", wrong, nil)
			for _, tab in ipairs({ "Ride", "Drive", "Settings" }) do UI.SelectTab(tab) M.run(1) end
			clean("own: all " .. v)
		end
	end

	-- nothing outside the window or cut, in every language, with and without the banner and at each size
	for _, l in ipairs(LOCALES) do
		for _, banner in ipairs({ false, true }) do
			local name = "own (" .. l .. (banner and ", banner" or "") .. "): "
			start("WARLOCK", l, { scale = banner and 2 or 1 }, function() noWheel() wheel(true, true) M.addons.Wyft = banner or nil end)
			M.run(3)
			if banner then M.click(button(W.L["Not now"])) end
			e = openEditor()
			W.Theme.SetMine("text", 0.1, 0.1, 0.1) W.Fire("SETTINGS", "theme") M.run(1)
			local wrong
			if e.note:GetText() == "" then wrong = "no note" end
			local floor = WuberFrame:GetTop() - 56 - 430
			for _, part in ipairs(PARTS) do
				e.Pick(part)
				if e.name:GetStringWidth() > e.name:GetWidth() or e.name:GetRight() > e.more:GetLeft() then wrong = "cut: " .. e.name:GetText() end
			end
			for _, f in ipairs(M.frames) do
				local up = f
				while up and up ~= e do up = up.parent end
				if up and M.visible(f) and f:GetLeft() then
					if f:GetLeft() < e:GetLeft() - 0.01 or f:GetRight() > e:GetRight() + 0.01 or f:GetTop() > e:GetTop() + 0.01 or f:GetBottom() < floor - 0.01 then wrong = "outside: " .. f.kind .. " " .. (f.text or "") end
					if f.kind == "font" and f.w > 0 and f:GetStringWidth() > f:GetWidth() + 0.01 then wrong = "cut: " .. f.text end
				end
			end
			if e.title:GetLeft() + e.title:GetStringWidth() > e.note:GetRight() - e.note:GetStringWidth() - 4 then wrong = "the note over the title" end
			ok(name .. "all of the editor is inside, whole", not wrong and (WuberFrame:GetHeight() == 540) == banner, wrong)
			if l ~= "enUS" and not banner then
				for _, k in ipairs({ "My theme", "Click to change its colours.", "Panels", "Buttons", "Quiet text", "Pins", "Zone glow", "More colours", "Start from", "Hard to read" }) do
					if rawget(W.L, k) == nil then wrong = k end
				end
				ok(name .. "translated", not wrong, wrong)
			end
			M.click(e.back)
			local row = shows(W.L["Colours"]).parent
			ok(name .. "its name is whole beside the dots", row.name:GetText() == W.L["My theme"] and row.name:GetStringWidth() <= row.name:GetWidth())
			clean(name .. "drawn")
		end
	end
	noWheel()
end

---------------------------------------------------------------------------
-- Another one of the family is on too
---------------------------------------------------------------------------

do
	local ME = "Player-1-Tester"
	local ALL = { "Wuber", "Wyft", "WyftLight", "WyftLightweight" }
	local function with(list, more) return function()
		for _, name in ipairs(list) do M.addons[name] = true end
		if more then more() end
	end end
	local function notice() local f = button(W.L["Not now"]) or button(W.L["Close"]) return f and f.parent end
	local function says() local f = notice() return f and f.title:GetText() .. " / " .. f.line:GetText() end
	local function did() return table.concat(M.did, ", ") end
	local function off() return button(W.L["Turn off and reload"]) end

	start("MAGE") M.run(10)
	ok("other: none on: no notice", not notice() and did() == "")
	clean("other: none")

	-- each one, and several
	for i, name in ipairs({ "Wuber", "Wyft", "Wyft Light", "Wyft Lightweight" }) do
		start("MAGE", nil, nil, with({ ALL[i] }))
		eq("other (" .. name .. "): said by its name", says(), name .. " is also on / Wride can't work properly beside it. Turn " .. name .. " off?")
		eq("other (" .. name .. "): nothing is done without a click", did(), "")
		M.run(120) ok("other (" .. name .. "): it stays until it is answered", notice())
		M.click(off())
		eq("other (" .. name .. "): the click turns it off for this character, saves that and reloads, once", did(), "off " .. ALL[i] .. " " .. ME .. ", save, reload")
		clean("other (" .. name .. ")")
	end
	start("MAGE", nil, nil, with({ "WyftLight", "Wuber" }))
	eq("other: two", says(), "Wuber and Wyft Light are also on / Wride can't work properly beside them. Turn them off?")
	M.click(off())
	eq("other: ... are both turned off, and no other", did(), "off Wuber " .. ME .. ", off WyftLight " .. ME .. ", save, reload")
	start("MAGE", nil, nil, with(ALL))
	ok("other: four", says():find("Wuber, Wyft, Wyft Light and Wyft Lightweight are also on", 1, true), says())
	M.click(off())
	eq("other: ... one reload for all", did(), "off Wuber " .. ME .. ", off Wyft " .. ME .. ", off WyftLight " .. ME .. ", off WyftLightweight " .. ME .. ", save, reload")
	clean("other: several")

	do -- how it looks
		start("MAGE", nil, nil, with({ "Wuber" }))
		local f, T = notice(), W.Theme
		local function is(o, c) for i = 1, 3 do if math.abs(o.color[i] - c[i]) > 0.0001 then return false end end return true end
		local function look(c)
			return is(f.surface.fill.parts[1], c.glass) and is(f.title, c.text) and is(f.line, c.text) and is(f.off.surface.fill.parts[1], c.accent)
				and is(f.off.label, T.C.ink) and is(f.later.surface.fill.parts[1], T.C.white) and is(f.later.label, c.text)
		end
		ok("other: the title is the heavier line, the main button the accent", f.title.font:find("Bold") and f.line.font:find("Regular") and look(T.THEMES[1].colours))
		W.db.theme = "forever" W.Fire("SETTINGS", "theme")
		ok("other: it follows another colour theme", T.theme.key == "forever" and look(T.theme.colours))
		ok("other: no secure frame", not f.protected and not f.off.protected and not f.later.protected)
	end

	-- Not now
	start("MAGE", nil, nil, with({ "Wuber" }))
	local function saved(t, depth) -- all that is saved, in one line
		local keys, out = {}, {}
		for k in pairs(t) do keys[#keys + 1] = k end
		table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
		for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. (type(t[k]) == "table" and saved(t[k]) or tostring(t[k])) end
		return "{" .. table.concat(out, ",") .. "}"
	end
	local kept = saved(WrideDB)
	M.click(button("Not now"))
	eq("other: Not now closes it and saves nothing", tostring(notice()) .. " " .. tostring(saved(WrideDB) == kept), "nil true")
	M.run(300) M.combat(true) M.run(1) M.combat(false) M.run(5)
	ok("other: ... until the next login", not notice() and did() == "")
	start("MAGE", nil, WrideDB, with({ "Wuber" }))
	ok("other: ... when it is back", notice())
	clean("other: Not now")

	-- after Not now: the banner in the window, on every tab, in a room of its own
	local function strip() -- (the banner, if it shows)
		for _, k in ipairs(WuberFrame and WuberFrame.kids or {}) do if rawget(k, "mark") and rawget(k, "off") and M.visible(k) then return k end end
		return nil
	end
	local function near(a, b) return math.abs(a - b) < 0.001 end
	local function inside(f) -- on the window's own foot, under the page, nothing cut or covered
		local win, wrong = WuberFrame, nil
		if f:GetBottom() < win:GetBottom() + 8 or f:GetLeft() < win:GetLeft() + 8 or f:GetRight() > win:GetRight() - 8 then wrong = "outside the window" end
		if f:GetTop() > win:GetTop() - 484 then wrong = "over the page" end
		if f.text:GetStringWidth() > f.text:GetWidth() then wrong = "cut: " .. f.text:GetText() end
		if f.text:GetText():find("%%") then wrong = "not filled: " .. f.text:GetText() end
		if f.text:GetRight() > (f.off:IsVisible() and f.off:GetLeft() or f:GetRight()) - 4 then wrong = "over its button" end
		if f.off:IsVisible() and f.off.label:GetStringWidth() > f.off.label:GetWidth() then wrong = "cut: " .. f.off.label:GetText() end
		return wrong
	end
	start("WARLOCK", nil, nil, with({ "Wyft" }))
	UI.Toggle(true) M.run(1)
	local win = WuberFrame
	local top, left = win:GetTop(), win:GetLeft()
	for _, tab in ipairs({ "Ride", "Map", "Drive", "Settings" }) do
		UI.SelectTab(tab) M.run(1)
		ok("banner (" .. tab .. "): not before the answer", not strip() and win:GetHeight() == 500)
	end
	M.click(button("Not now"))
	eq("banner: the window grows downwards, and stays where it is", win:GetHeight() .. " " .. tostring(near(win:GetTop(), top) and near(win:GetLeft(), left)) .. " " .. win:GetScale(), "540 true 1")
	for _, tab in ipairs({ "Ride", "Map", "Drive", "Settings" }) do
		UI.SelectTab(tab) M.run(1)
		local f = strip()
		eq("banner (" .. tab .. "): it says so", f and f.text:GetText(), "Wyft is also on")
		eq("banner (" .. tab .. "): under the page, whole", inside(f), nil)
		local body
		for _, k in ipairs(win.kids) do if k.w == 352 and k.h == 430 and M.visible(k) then body = k end end
		ok("banner (" .. tab .. "): the page has its size and place", body and near(win:GetTop() - body:GetTop(), 56))
		if tab == "Map" then
			local m = W.Mod("Glass.Window").PageOf("Map").frame
			ok("banner (Map): the map keeps its size, clear of the banner", m.map:GetHeight() == 430 and m.map:GetBottom() >= f:GetTop() + 8, m.map:GetBottom() - f:GetTop())
		end
	end
	M.point((function(l, b) return l + 40, b + 16 end)(M.rect(strip())))
	M.script(strip(), "OnEnter")
	eq("banner: its tip has the whole of it", GameTooltip.lines[1] .. " / " .. GameTooltip.lines[2], "Wyft is also on / Wride can't work properly beside it. Turn Wyft off?")
	M.script(strip(), "OnLeave") M.mouse = nil
	ok("banner: no secure frame", not strip().protected and not strip().off.protected and not win.protected)
	do
		local f, T = strip(), W.Theme
		local function is(o, c) for i = 1, 3 do if math.abs(o.color[i] - c[i]) > 0.0001 then return false end end return true end
		for _, key in ipairs({ "forever", "moon", "blue" }) do
			W.db.theme = key W.Fire("SETTINGS", "theme")
			local c = T.theme.colours
			ok("banner: the colours of " .. key, T.theme.key == key and is(f.mark.surface.fill.parts[1], c.amber) and is(f.text, c.text) and is(f.off.label, c.text))
		end
	end
	-- the saved place knows nothing of it
	W.db.pos = { "TOPLEFT", "TOPLEFT", 300, -90 }
	UI.Toggle(false) UI.Toggle(true) M.run(1)
	ok("banner: a saved place is where it was", near(win:GetTop(), 768 - 90) and near(win:GetLeft(), 300) and win:GetHeight() == 540 and strip())
	win.scripts.OnDragStart(win) win.scripts.OnDragStop(win)
	eq("banner: ... and is saved as it was", W.db.pos[3] .. " " .. W.db.pos[4], "300 -90")
	M.script(strip(), "OnDragStart") ok("banner: the window is dragged by it too", ui.moving == true) M.script(strip(), "OnDragStop") ok("banner: ... and let go", not ui.moving)
	local due = W.Mod("Glass.Conflict").BannerDue
	for _, p in ipairs({ { "TOPLEFT", "TOPLEFT", 300, -90 }, { "CENTER", "CENTER", 10, 20 }, { "BOTTOMRIGHT", "BOTTOMRIGHT", -200, 60 }, { "LEFT", "LEFT", 30, 10 } }) do
		for _, scale in ipairs({ 1, 2 }) do -- (2: as large as the screen lets it be)
			W.db.pos, W.db.scale = p, scale
			W.Mod("Glass.Conflict").BannerDue = function() return false end
			UI.Toggle(false) UI.Toggle(true) UI.RefreshNow() UI.ApplyScale()
			local name = "banner (" .. p[1] .. ", " .. scale .. "): "
			local s0, t0, l0 = win:GetScale(), win:GetTop() * win:GetScale(), win:GetLeft() * win:GetScale()
			eq(name .. "without it, the window's own height", win:GetHeight() .. tostring(strip()), "500nil")
			local saved0 = saved(W.db.pos) .. W.db.scale
			W.Mod("Glass.Conflict").BannerDue = due
			UI.RefreshNow()
			ok(name .. "no taller than the screen with it", win:GetHeight() == 540 and strip() and win:GetHeight() * win:GetScale() <= 768 * 0.96 + 0.01)
			local function stays() return near(win:GetTop() * win:GetScale(), t0) and near(win:GetLeft() * win:GetScale(), l0) end
			ok(name .. "the top left corner stays", stays(), win:GetTop() * win:GetScale() - t0)
			UI.Toggle(false) UI.Toggle(true)
			ok(name .. "... and is there when it opens again", stays(), win:GetTop() * win:GetScale() - t0)
			W.Mod("Glass.Conflict").BannerDue = function() return false end
			UI.RefreshNow()
			ok(name .. "and back as it was, nothing saved", win:GetHeight() == 500 and near(win:GetScale(), s0) and near(win:GetTop() * s0, t0) and near(win:GetLeft() * s0, l0) and saved(W.db.pos) .. W.db.scale == saved0)
			W.Mod("Glass.Conflict").BannerDue = due
			UI.RefreshNow()
		end
	end
	W.db.pos, W.db.scale = nil, 1 UI.ApplyScale() UI.Toggle(false) UI.Toggle(true) M.run(1)
	clean("banner")

	-- its button
	UI.Toggle(false) UI.Toggle(true)
	M.script(strip().off, "OnClick", "LeftButton")
	eq("banner: a click as it comes up does nothing", did(), "")
	M.click(button("Turn off"))
	eq("banner: Turn off does what the notice's button does", did(), "off Wyft " .. ME .. ", save, reload")
	M.script(strip().off, "OnClick", "LeftButton")
	M.run(2)
	ok("banner: a refused reload: it says to type it, and has no button", strip().text:GetText() == "Type /reload to finish" and not button("Turn off") and not notice() and select(2, did():gsub("reload", "")) == 1, did())
	eq("banner: ... whole", inside(strip()), nil)
	clean("banner: refused reload")
	start("MAGE", nil, nil, with({ "Wuber", "Wyft" }, function() M.stuck.Wyft = true end))
	M.click(button("Not now"))
	UI.Toggle(true) M.run(1)
	eq("banner: two names", strip().text:GetText(), "Wuber and Wyft are also on")
	M.click(button("Turn off"))
	ok("banner: one that would not turn off: said short, no reload", strip().text:GetText() == "That didn't work. Use the AddOns list." and not button("Turn off") and not did():find("reload"), did())
	M.script(strip(), "OnEnter")
	ok("banner: ... and in full in the tip", GameTooltip.lines[2]:find("Couldn't turn off Wyft. Please do that in the AddOns list", 1, true), GameTooltip.lines[2])
	M.script(strip(), "OnLeave")
	clean("banner: stuck")
	-- what the notice came to stays said after its Close
	start("MAGE", nil, nil, with({ "Wuber" }, function() M.noReload = true end))
	M.click(off()) M.run(2) M.click(button("Close")) UI.Toggle(true) M.run(1)
	eq("banner: after the notice's Close: what is left to do", strip() and strip().text:GetText(), "Type /reload to finish")
	clean("banner: after Close")

	-- a fight
	start("MAGE", nil, nil, with({ "Wuber" }))
	M.click(button("Not now"))
	M.combat(true) UI.Toggle(true) M.run(1)
	ok("banner: opened in a fight, the window has it already", strip() and WuberFrame:GetHeight() == 540)
	M.click(button("Turn off")) M.run(2)
	eq("banner: nothing is turned off in a fight", did(), "")
	M.combat(false) M.run(1)
	M.click(button("Turn off"))
	eq("banner: ... but after it", did(), "off Wuber " .. ME .. ", save, reload")
	clean("banner: a fight")
	start("MAGE", nil, nil, with({ "Wuber" }))
	UI.Toggle(true) M.run(1)
	M.combat(true)
	local real = W.Mod("Glass.Conflict").BannerDue
	W.Mod("Glass.Conflict").BannerDue = function() return true end
	UI.RefreshNow() M.run(3)
	ok("banner: due in a fight: the window keeps its size until the end", WuberFrame:GetHeight() == 500 and not strip())
	M.combat(false) M.run(1)
	ok("banner: ... then it comes", WuberFrame:GetHeight() == 540 and strip())
	M.combat(true) W.Mod("Glass.Conflict").BannerDue = real
	UI.RefreshNow() M.run(1)
	ok("banner: over in a fight: the same", WuberFrame:GetHeight() == 540)
	M.combat(false) M.run(1)
	ok("banner: ... then it goes", WuberFrame:GetHeight() == 500 and not strip())
	clean("banner: due in a fight")
	-- with Request's secure button up, which lies over a row
	driver("Cheap", 5000, "Ratchet") redraw()
	local req3 = rows()[1].request
	M.mouse = req3 M.script(req3, "OnEnter") M.run(1)
	W.Mod("Glass.Conflict").BannerDue = function() return true end
	W.db.pos = { "BOTTOMLEFT", "BOTTOMLEFT", 100, 100 } UI.RefreshNow()
	ok("banner: the secure button lies on its row after it", WuberRequestButton:IsVisible() and math.abs(WuberRequestButton:GetBottom() - req3:GetBottom()) < 0.01 and WuberFrame:GetHeight() == 540)
	M.mouse = nil
	clean("banner: secure")

	-- Don't show again
	start("MAGE", nil, nil, with({ "Wuber" }))
	UI.Toggle(true) M.run(1)
	M.combat(true) M.combat(false)
	for _ = 1, 40 do if notice() then break end M.run(0.05) end
	M.script(notice().never, "OnClick", "LeftButton")
	ok("silence: a click the moment it comes up does nothing", notice() and next(W.db.quietAbout) == nil)
	M.click(button("Don't show again")) M.run(5)
	ok("silence: neither notice nor banner, and nothing is turned off", not notice() and not strip() and WuberFrame:GetHeight() == 500 and did() == "", did())
	eq("silence: kept for that addon", saved(WrideDB.quietAbout), "{Wuber=true}")
	clean("silence")
	local kept2 = WrideDB
	start("MAGE", nil, kept2, with({ "Wuber" })) UI.Toggle(true) M.run(10)
	ok("silence: nor at the next login", not notice() and not strip())
	start("MAGE", nil, kept2, with({ "Wuber", "Wyft" }))
	ok("silence: another addon asks again, about itself", says() and says():find("Wyft is also on", 1, true) == 1, says())
	M.click(off())
	eq("silence: ... and turns only that one off", did(), "off Wyft " .. ME .. ", save, reload")
	start("MAGE", nil, kept2, with({ "Wuber", "Wyft", "WyftLight" }))
	M.click(button("Don't show again"))
	eq("silence: it adds up", saved(WrideDB.quietAbout), "{Wuber=true,Wyft=true,WyftLight=true}")
	for _, bad in ipairs({ "yes", 7, true, { Wuber = "x", Wyft = 1, Other = true, [3] = true } }) do
		start("MAGE", nil, { quietAbout = bad }, with({ "Wuber" }))
		ok("silence: a bad saved value is dropped (" .. tostring(type(bad)) .. ")", type(W.db.quietAbout) == "table" and next(W.db.quietAbout) == nil and notice())
	end
	clean("silence: saved")

	for _, l in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
		for n, list in ipairs({ { "WyftLightweight" }, { "Wuber", "Wyft" }, ALL }) do
			start("MAGE", l, nil, with(list, function() for _, a in ipairs(list) do M.stuck[a] = true end end))
			M.click(button(W.L["Not now"])) UI.Toggle(true) M.run(1)
			local name = "banner (" .. l .. ", " .. #list .. "): "
			local f = strip()
			eq(name .. "whole", inside(f), nil)
			local text = f.text:GetText()
			if n == 1 then ok(name .. "the name", text:find("Wyft Lightweight", 1, true), text)
			elseif n == 2 then ok(name .. "both names", text:find("Wuber", 1, true) and text:find("Wyft", 1, true), text)
			else ok(name .. "all four, or how many", text:find("Wuber", 1, true) and text:find("Wyft Lightweight", 1, true) or text:find("4", 1, true), text) end
			M.script(f, "OnEnter")
			ok(name .. "all names in the tip", GameTooltip.lines[1]:find("Wyft", 1, true) and (n == 2 or GameTooltip.lines[1]:find("Wyft Lightweight", 1, true)))
			M.script(f, "OnLeave")
			M.click(f.off)
			eq(name .. "whole when it did not work", inside(f), nil)
			eq(name .. "every text took its values", #W.Locale.fallbacks, 0)
			clean(name .. "end")
		end
	end

	-- a click as it comes up was meant for what was there before
	start("MAGE", nil, nil, with({ "Wuber" }))
	M.combat(true) M.combat(false)
	for _ = 1, 40 do if notice() then break end M.run(0.05) end
	M.script(off(), "OnClick", "LeftButton") M.script(button("Not now"), "OnClick", "LeftButton")
	ok("other: a click the moment it comes up does nothing", notice() and did() == "", did())

	-- what does not go as it should
	start("MAGE", nil, nil, with({ "Wuber", "Wyft", "WyftLight" }, function() M.stuck.Wyft, M.stuck.WyftLight = true, true end))
	M.click(off())
	ok("other: those that would not turn off are named, and nothing reloads", says():find("Couldn't turn off Wyft and Wyft Light. Please do that in the AddOns list", 1, true) and not did():find("reload"), says())
	M.run(60)
	ok("other: ... with no second try", not off() and not did():find("reload") and select(2, did():gsub("off Wyft " .. ME:gsub("%-", "%%-"), "")) == 1, did())
	M.click(button("Close"))
	ok("other: ... and it can be closed", not notice())
	clean("other: stuck")
	start("MAGE", nil, nil, with({ "Wuber" }, function() M.noReload = true end))
	M.click(off())
	M.script(notice().off, "OnClick", "LeftButton")
	M.run(2)
	ok("other: a refused reload: the player is told to type it, after one try", says():find("Type /reload to finish", 1, true) and not off() and select(2, did():gsub("reload", "")) == 1, says())
	clean("other: refused reload")
	start("MAGE", nil, nil, with({ "Wuber" }, function() C_UI, ReloadUI = {}, nil end))
	M.click(off()) M.run(2)
	ok("other: no reload in this client: the same", says():find("Type /reload to finish", 1, true), says())
	clean("other: no reload")
	start("MAGE", nil, nil, with({ "Wuber" }, function() C_UI = {} ReloadUI = function() M.did[#M.did + 1] = "old reload" end end))
	M.click(off())
	eq("other: the older name of the reload", did(), "off Wuber " .. ME .. ", save, old reload")
	ReloadUI = nil
	start("MAGE", nil, nil, with({ "Wuber" }, function()
		C_AddOns.GetAddOnEnableState = function(name) return M.off[name] and M.off[name].Tester and 0 or 2 end
	end))
	M.click(off())
	eq("other: a client that knows characters by name", did(), "off Wuber " .. ME .. ", off Wuber Tester, save, reload")
	-- before C_AddOns: globals, and the state's arguments the other way round
	start("MAGE", nil, nil, with({ "Wuber" }, function()
		local new = C_AddOns
		C_AddOns = false
		IsAddOnLoaded, DisableAddOn, SaveAddOns = new.IsAddOnLoaded, new.DisableAddOn, new.SaveAddOns
		GetAddOnEnableState = function(who, name) assert(who == "Tester") return new.GetAddOnEnableState(name, who) end
	end))
	M.click(off())
	eq("other: the old global functions", did(), "off Wuber Tester, save, reload")
	IsAddOnLoaded, DisableAddOn, SaveAddOns, GetAddOnEnableState = nil, nil, nil, nil
	clean("other: old globals")
	start("MAGE", nil, nil, with({ "Wuber" }, function() C_AddOns = {} end)) M.run(10)
	ok("other: a client without these functions: no notice", not notice())
	clean("other: no functions")
	start("MAGE", nil, nil, with({ "Wuber" }, function() C_AddOns = { IsAddOnLoaded = C_AddOns.IsAddOnLoaded } end))
	M.click(off()) M.run(2)
	ok("other: ... without one to turn it off: says where to", says():find("Couldn't turn off Wuber", 1, true) and did() == "", says())
	clean("other: no disable")
	start("MAGE", nil, nil, with({ "Wuber" }, function() C_AddOns.GetAddOnEnableState, C_AddOns.SaveAddOns = nil, nil end))
	M.click(off())
	eq("other: ... without one to ask: taken at its word", did(), "off Wuber " .. ME .. ", reload")
	clean("other: no state")

	-- when it comes
	start("MAGE", nil, nil, with({ "Wuber" }, function() M.combat(true) end)) M.run(20)
	ok("other: not in a fight", not notice())
	M.combat(false) M.run(2)
	ok("other: ... but after it", notice())
	M.combat(true)
	ok("other: a fight takes it away at once", not notice())
	M.run(5) M.combat(false) M.run(2)
	ok("other: ... and it comes back", notice())
	ride("requesting", { id = "o1" })
	ok("other: so does a ride", not notice())
	for _, s in ipairs({ "accepted", "invited", "ingroup", "summoning", "portal", "arrived", "paying" }) do
		ride(s, { id = "o1" }) M.run(3)
		ok("other: ... at every step (" .. s .. ")", not notice())
	end
	W.ride = nil W.Fire("RIDE") M.run(20)
	ok("other: ... and it comes back after the ride", notice())
	local state = W.Booking.State
	W.Booking.State = function() return { active = true } end
	M.run(2) ok("other: not while a booking looks for a driver", not notice())
	W.Booking.State = state
	M.run(2) ok("other: ... (back)", notice())
	StaticPopup1 = CreateFrame("Frame", "StaticPopup1", UIParent) StaticPopup_Show("ANY")
	ok("other: it makes way for one of the game's boxes", not notice())
	StaticPopup1:Hide() M.run(2)
	ok("other: ... (back)", notice())
	WorldMapFrame:Show() M.run(2) ok("other: and for the open map", not notice())
	WorldMapFrame:Hide() M.run(2) ok("other: ... (back)", notice())
	clean("other: when")

	start("WARLOCK", nil, nil, with({ "Wuber" })) M.run(1)
	ok("other: a Warlock without riders sees it", notice())
	for _, s in ipairs({ "queued", "invited", "joined", "summoning", "waiting", "arrived" }) do
		W.Drive.customers = { ann = { key = "ann", name = "Ann", state = s, at = M.now, order = 1, price = 1 } }
		W.Fire("DRIVE")
		ok("other: not while driving (" .. s .. ")", not notice())
		W.Drive.customers = {} M.run(2)
		ok("other: ... (back)", notice())
	end
	for _, s in ipairs({ "lead", "paid", "done" }) do
		W.Drive.customers = { ann = { key = "ann", name = "Ann", state = s, at = M.now, order = 1, price = 1 } }
		W.Fire("DRIVE")
		ok("other: a rider who is " .. s .. " does not hold it back", notice())
		W.Drive.customers = {}
	end

	-- the copy of what the others saved comes first
	local old = { milestones = { first = 10 }, totals = { rides = 26, paidOnly = true, drivers = {}, places = {} }, rides = { "a" }, favs = { pal = true }, drive = { stats = { rides = 4 } } }
	start("MAGE", nil, nil, with({ "Wuber", "WyftLight" }, function() WuberDB, WyftLightDB = old, { favs = { light = true } } end))
	ok("other: what they saved is copied when it comes", notice() and W.db.importedWuber and W.db.importedWyftLight and WrideDB.favs.pal and WrideDB.favs.light and WrideDB.totals.rides == 26)
	W.db.importedWuber = nil M.run(2)
	ok("other: it does not come while that is not done", not notice())
	W.db.importedWuber = true M.run(2)
	M.click(off())
	local after = WrideDB
	start("MAGE", nil, after)
	ok("other: ... and it is all there after the reload without them", not notice() and W.db.favs.pal and W.db.favs.light and W.db.totals.rides == 26 and W.db.milestones.first == 10)

	-- the notices about a ride go first, and neither covers the other
	start("MAGE", nil, nil, with({ "Wuber" }, function() M.combat(true) end))
	UI.Toast("Ann asked for a summon", "ask") M.combat(false) M.run(3)
	ok("other: a notice that is up goes first", shows("Ann asked for a summon") and not notice())
	M.run(8)
	ok("other: ... then this one", not shows("Ann asked for a summon") and notice())
	for i, long in ipairs({ 165, 120 }) do -- (letters of the longest there are, without and with a button)
		local line = i .. (" long line about a rider and a place"):rep(6):sub(1, long - 1)
		UI.Toast(line, "warn", nil, nil, i == 2 and { "Give raincheck", function() end } or nil) M.run(1)
		local above = shows(line)
		ok("other: one that comes later shows at once, above it (" .. i .. ")", above and notice() and above.parent:GetBottom() > notice():GetTop(), above and above.parent:GetBottom())
	end
	clean("other: beside a notice")

	-- every language, with one and with all four
	for _, l in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
		for _, list in ipairs({ { "WyftLightweight" }, ALL }) do
			local name = "other (" .. l .. ", " .. #list .. ")"
			local function fits(what)
				local f, wrong = notice(), nil
				local texts = { f.title, f.line }
				for i, fs in ipairs(texts) do
					if fs:GetLeft() < f:GetLeft() + 10 or fs:GetRight() > f:GetRight() - 10 or fs:GetTop() > f:GetTop() - 10 then wrong = "outside: " .. fs:GetText() end
					if fs:GetText():find("%%") then wrong = "not filled: " .. fs:GetText() end
					if i == 2 and fs:GetTop() > f.title:GetBottom() then wrong = "over the title" end
				end
				local seen = {}
				for _, b in ipairs({ f.off, f.later, f.never }) do if b:IsVisible() then
					seen[#seen + 1] = b
					if b:GetLeft() < f:GetLeft() + 10 or b:GetRight() > f:GetRight() - 10 then wrong = "a button outside" end
					if b:GetTop() > f.line:GetBottom() - 6 or b:GetBottom() < f:GetBottom() + 10 then wrong = "a button over the words" end
					if b.label:GetStringWidth() > b.label:GetWidth() then wrong = "cut: " .. b.label:GetText() end
				end end
				for i, a in ipairs(seen) do for j = i + 1, #seen do
					local b = seen[j]
					if a:GetLeft() < b:GetRight() + 4 and b:GetLeft() < a:GetRight() + 4 and a:GetBottom() < b:GetTop() + 4 and b:GetBottom() < a:GetTop() + 4 then wrong = "the buttons touch" end
				end end
				if #seen ~= (what == "the question" and 3 or 1) then wrong = #seen .. " buttons" end
				ok(name .. ": " .. what .. " fits", not wrong, wrong)
			end
			start("MAGE", l, nil, with(list, function() for _, n in ipairs(list) do M.stuck[n] = true end end))
			fits("the question")
			for _, n in ipairs(#list == 1 and { "Wyft Lightweight" } or { "Wuber", "Wyft,", "Wyft Light ", "Wyft Lightweight" }) do
				ok(name .. ": names " .. n, says():gsub("和", " "):find(n, 1, true), says())
			end
			if l ~= "enUS" then
				local same
				for _, k in ipairs({ "%s is also on", "%s are also on", "Wride can't work properly beside it. Turn %s off?", "Wride can't work properly beside them. Turn them off?",
					"Turn off and reload", "Not now", "Close", "Don't show again", "Turn off", "%d similar addons are also on", "That didn't work. Use the AddOns list.", "Type /reload to finish", "%s and %s",
					"Couldn't turn off %s. Please do that in the AddOns list (Esc > AddOns), then type /reload." }) do
					if W.L[k] == k or select(2, W.L[k]:gsub("%%s", "")) ~= select(2, k:gsub("%%s", "")) or select(2, W.L[k]:gsub("%%d", "")) ~= select(2, k:gsub("%%d", "")) then same = k end
				end
				ok(name .. ": translated, the names' places kept", not same, same)
			end
			M.click(off())
			fits("the names that stay on")
			eq(name .. ": every text took its names", #W.Locale.fallbacks, 0)
			clean(name)
		end
	end
end

-- words set before the game has loaded their font are drawn blank until they are set again
start("WARLOCK")
M.run(20)
UI.Toggle(true)
for _, b in pairs(WuberFrame.tabs) do b.label.text = "" end
M.run(5)
eq("late font: the Ride tab has its word", WuberFrame.tabs.Ride.label:GetText(), "Ride")
eq("late font: the Drive tab has its word", WuberFrame.tabs.Drive.label:GetText(), "Drive")
eq("late font: the Settings tab has its word", WuberFrame.tabs.Settings.label:GetText(), "Settings")
clean("late font")

print(failed == 0 and "all passed" or failed .. " failed")
os.exit(failed == 0 and 0 or 1)
