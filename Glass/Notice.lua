-- Module: Glass.Notice
-- Purpose: one-line notices at the top of the screen, and the ones the ride and the driving engine ask for.
-- API: UI.Toast(text, kind, onClick, direct, button), UI.ToastShowing, UI.ToastIsNews
-- Events: listens RIDE, GIFTED, GIFT_NOPAY, FAV_ONLINE, WATCH_HIT, RAINCHECK, DRIVE_ALERT, DRIVE_BLOCKED, DRIVE_PAID,
--   DRIVE_REQUEST, DRIVE_OFFER
-- From: Wuber's UI/Toasts.lua, UI/Moments.lua and UI/Driver/Mini.lua (the words and when they are said)
local _, W = ...
local Mod = W.Module("Glass.Notice", { "Glass.State", "Glass.Widgets" })
local S = W.Mod("Glass.State")
local T, G, UI, ui = W.Theme, W.Glass, W.UI, S.ui
local call, now, money = S.call, S.now, S.money
local DR = W.Drive or {}
W.Drive = DR

---------------------------------------------------------------------------
-- The notice: one at a time, still, gone after a few seconds or a click
---------------------------------------------------------------------------

-- stay: seconds; sound; red: a red edge; now: goes in front of what waits; news: may be dropped behind others
local KIND = {
	found = { sound = "found" }, request = { sound = "found", now = true }, summon = { sound = "alert", now = true, stay = 8 },
	portal = { now = true, stay = 8, red = true }, warn = { red = true, now = true }, error = { red = true, now = true },
	shards = { red = true }, nonpayer = { red = true, stay = 10 }, blocked = { red = true, stay = 10 },
	raincheck = { stay = 10 }, ask = { stay = 8 }, watch = { sound = "found", news = true, stay = 6 },
	favonline = { news = true, stay = 8 }, news = { news = true }, update = { news = true, stay = 8 },
}
local PLAIN = {}
local W_MIN, H = 340, 48

local frame, showing, queue, token = nil, nil, {}, 0

local function build()
	local f = CreateFrame("Button", nil, UIParent)
	f:SetSize(W_MIN, H)
	f:SetPoint("TOP", UIParent, "TOP", 0, -60)
	f:SetFrameStrata("DIALOG")
	f.surface = T.Glass(f, 16)
	f.text = T.Text(f, "body", "white", "LEFT", "medium")
	f.text:SetPoint("LEFT", f, "LEFT", 18, 0)
	f.text:SetWordWrap(true)
	f.action = G.Button(f, 96, 30, "main", "")
	f.action:SetPoint("RIGHT", f, "RIGHT", -10, 0)
	f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	f:Hide()
	return f
end

-- a button may be { label, tip, fn }, { label, run } or a list of such: the first one counts
local function actionOf(button)
	if type(button) ~= "table" then return nil end
	local b = (W.Str(button.label) or W.Str(button[1])) and button or button[1]
	if type(b) ~= "table" then return nil end
	local label = W.Str(b.label) or W.Str(b[1])
	local fn = b.fn or b.run or b[2]
	if not label or type(fn) ~= "function" then return nil end
	return label, fn
end

local nextNotice
local function close()
	token = token + 1
	showing = nil
	if frame then frame:Hide() end
	nextNotice()
end

local function draw(n)
	frame = frame or build()
	showing = n
	token = token + 1
	n.at = now()
	local kind = KIND[n.kind] or PLAIN
	local label, fn = actionOf(n.button)
	frame.surface.rim:SetColor(kind.red and "red" or "white", kind.red and 0.8 or 0.42)
	frame.action:SetShown(label ~= nil)
	if label then
		frame.action:SetLabel(label)
		G.Script(frame.action, "OnClick", function() close() fn() end)
	end
	local room = label and 280 or 380
	frame.text:SetWidth(room)
	frame.text:SetText(n.text)
	local wide = W.Num(frame.text:GetStringWidth()) or room
	frame:SetWidth(math.max(W_MIN, math.min(room, math.ceil(wide) + 4) + 36 + (label and 106 or 0)))
	frame:SetHeight(math.max(H, math.ceil(W.Num(frame.text:GetStringHeight()) or 0) + 24))
	G.Script(frame, "OnClick", function(_, button)
		close()
		if button ~= "RightButton" and n.onClick then n.onClick() end
	end)
	frame:Show()
	if kind.sound and not n.quiet then W.Sound(kind.sound, kind.news) end
	local mine = token
	W.After(kind.stay or 5, function() if token == mine then close() end end)
end

nextNotice = function()
	local n = table.remove(queue, 1)
	if n then draw(n) end
end

-- whether a notice is news: it may be held back (W.QuietWhy) and never pushes another one away
function UI.ToastIsNews(kind) return (KIND[kind or ""] or PLAIN).news == true end
function UI.ToastShowing() return showing ~= nil end

function UI.Toast(text, kind, onClick, direct, button)
	text = W.Str(text)
	if not text then return nil end
	local k = KIND[kind or ""] or PLAIN
	if k.news and not direct and W.QuietWhy() then return nil end
	if showing and showing.text == text and now() - (showing.at or 0) < 2 then return showing end
	for _, x in ipairs(queue) do if x.text == text then return x end end
	local n = { text = text, kind = kind, onClick = onClick, button = button }
	UI.WhenMayOpen("notice", function()
		if showing and not k.now then
			if #queue < 5 then queue[#queue + 1] = n end
		else
			draw(n)
		end
	end, { key = n, max = 600 })
	return n
end

---------------------------------------------------------------------------
-- The ride
---------------------------------------------------------------------------

local function onRide()
	local rv = S.RideView()
	if not rv then return end
	local active, raw = S.RideActive(rv), rv.raw
	-- somebody else's group invite, or another group of their own, keeps the driver's out: said once for each
	local other = active and Mod.OtherInvite(rv)
	if other and raw.otherTold ~= other then
		raw.otherTold = other
		local head, line = Mod.OtherInviteWords(rv, other)
		UI.Toast(head .. ". " .. line, "warn")
	end
	local grouped = active and Mod.OtherGroupLine(rv)
	if grouped and not raw.groupLineTold then UI.Toast(grouped, "warn") end
	raw.groupLineTold = grouped and true or nil

	local mark = rv.state .. (rv.portalUp and "+portal" or "")
	if raw.restored and ui.toasted[rv.id] == nil then ui.toasted[rv.id] = mark end -- (after a /reload: its last step was said before)
	if ui.toasted[rv.id] == mark then return end
	ui.toasted[rv.id] = mark
	ui.peek = nil -- the ride moved on: back to its screen
	local who, dest = rv.short, W.PlaceLabel(rv.dest)
	if rv.portalUp then
		UI.Toast(W.Lf("Accept the summon to %s!", dest), "summon", function() UI.Show("ride") end)
	elseif rv.state == "accepted" then
		UI.Toast(W.Lf("%s accepted - %s to %s", who, money(rv.price), dest), "found")
	elseif rv.state == "invited" then
		if W.Plain(raw.autoAccepted) == true then
			UI.Toast(W.Lf("Joining %s's group", who), "info")
		elseif not Mod.OtherInvite(rv, true) and not S.InGroup() then
			UI.Toast(W.Lf("%s invited you. Accept the invite.", who), "info", function() UI.Show("ride") end)
		end
	elseif rv.state == "arrived" then
		UI.Toast(W.Lf("You've arrived in %s", dest), "found")
		if UI.OpenForPay then UI.OpenForPay("arrived") end
	elseif rv.state == "paying" then
		local due = UI.PayTotal(rv)
		UI.Toast(W.Lf("Trade %s %s", rv.payto or who, money(due > 0 and due or rv.price)), "info")
	elseif rv.state == "declined" then
		UI.Toast(W.Lf("%s can't take this ride", who), "warn")
	elseif rv.state == "timeout" then
		UI.Toast(W.Lf("No answer from %s", who), "warn")
	elseif rv.state == "failed" then
		UI.Toast(W.L["The ride didn't work out"], "error")
	end
	if UI.FlashMinimap then UI.FlashMinimap(rv.portalUp and not UI.IsShown()) end
end
W.Listen("RIDE", onRide)

-- Somebody else's invite box stands open while the ride waits for the driver's: who; soon: also one not yet confirmed as such
function Mod.OtherInvite(rv, soon)
	local raw = rv and rv.raw
	if not raw or rv.rank >= S.RANK.ingroup or type(W.InviteBox) ~= "function" then return nil end
	local whose, name = W.InviteBox(raw)
	if whose ~= "other" or not (soon or raw.otherInvite) then return nil end
	if not soon then
		-- a paused driver may have handed the group to a crew member we were not told of
		local d = W.HeardDriver(raw.driverKey)
		if d and d.state == "paused" then return nil end
	end
	return W.Str(name)
end
function Mod.OtherInviteWords(rv, name)
	return W.Lf("%s isn't your driver", W.ShowName(name, "rider")),
		W.Lf("Answer the open group invite first. Then %s can invite you.", rv.short)
end
function Mod.OtherGroupLine(rv)
	if not rv or not rv.raw.otherGroup or rv.rank >= S.RANK.ingroup then return nil end
	return W.Lf("You're in a group. Leave it so %s can invite you.", rv.short)
end

local function giver(r) return W.ShowName(r.driver or "", "driver") end
W.Listen("GIFTED", function(r)
	if r.guildRide then UI.Toast(W.Lf("%s's guild ride: on the house", giver(r)), "info")
	else UI.Toast(W.Lf("%s gifted you this ride!", giver(r)), "info") end
end)
W.Listen("GIFT_NOPAY", function(r) UI.Toast(W.Lf("No need to pay: %s gifted this ride", giver(r)), "warn") end)

local function online(kind, driver)
	local d = S.driverView(driver)
	if not d then return end
	local function open() UI.Show("confirm", d.key) end
	if kind == "fav" then
		UI.Toast(W.Lf("%s is online · %s to %s", d.short, money(d.price), W.PlaceLabel(d.dest)), "favonline", open)
	else
		UI.Toast(W.Lf("A driver to %s is online · %s %s", W.PlaceLabel(d.dest), d.short, money(d.price)), "watch", open)
	end
end
W.Listen("FAV_ONLINE", function(driver) online("fav", driver) end)
W.Listen("WATCH_HIT", function(driver) online("watch", driver) end)

-- A raincheck the driver offers instead of gold back: the game's own yes/no box, one offer after the other
local ASK_RAINCHECK = "WUBER_RAINCHECK_OFFER"
local askedRaincheck, askingRaincheck = {}, nil
local function nextOffer()
	local R = W.Raincheck
	for _, rc in ipairs(type(R) == "table" and call(R.Mine) or {}) do
		local id = W.Str(rc.id)
		if id and rc.state == "offered" and not askedRaincheck[id] then return id, rc, R end
	end
	return nil
end
local function raincheckOffer()
	if askingRaincheck or not nextOffer() then return end
	askingRaincheck = true
	UI.WhenMayOpen("raincheck", function()
		local id, rc, R = nextOffer() -- (looked up now: it may have waited for the end of a fight)
		if not id then askingRaincheck = nil return end
		askedRaincheck[id] = true
		local who = W.Str(rc.driver) and W.ShowName(rc.driver, "driver") or W.Str(rc.service) or W.L["Your driver"]
		local cover = W.Num(rc.cover)
		local shown = UI.Ask(ASK_RAINCHECK, W.Lf("%s offers a raincheck", who) .. "\n"
			.. (cover and W.Lf("One summon at no charge, up to %s.", money(cover)) or W.L["One summon at no charge."]), W.L["Accept"], W.L["No thanks"],
			function()
				if call(R.Accept, id) ~= true then
					askedRaincheck[id] = nil
					UI.Toast(W.L["Couldn't answer right now"], "warn")
				end
			end, function() call(R.Decline, id) end, nil, nil, function()
				askingRaincheck = nil
				W.After(0.5, function() W.Safe("raincheck", raincheckOffer) end)
			end)
		if not shown then askedRaincheck[id], askingRaincheck = nil, nil end -- (the game has no room for a box: at the next word of it)
	end)
end
W.Listen("RAINCHECK", function(op, id)
	if op == "offer" and id then askedRaincheck[id] = nil end -- (an Accept that was lost: it is asked again)
	raincheckOffer()
end)
W.OnLogin(function() W.After(5, function() W.Safe("raincheck", raincheckOffer) end) end)

-- UI.Ask(name, text, yes, no, onYes, onNo [, other, onOther, onGone]): the game's popup; Escape answers nothing. onGone: it closed,
-- answered or not
function UI.Ask(name, text, yes, no, onYes, onNo, other, onOther, onGone)
	if type(StaticPopupDialogs) ~= "table" or type(StaticPopup_Show) ~= "function" then return false end
	StaticPopupDialogs[name] = {
		text = text:gsub("%%", "%%%%"), button1 = yes, button2 = no, button3 = other,
		OnAccept = function() W.Safe(name, onYes) end,
		OnCancel = function(_, _, reason) if reason == "clicked" and onNo then W.Safe(name, onNo) end end,
		OnAlt = onOther and function() W.Safe(name, onOther) end or nil,
		OnHide = onGone and function() W.Safe(name, onGone) end or nil,
		timeout = 0, whileDead = 1, hideOnEscape = 1, preferredIndex = 3,
	}
	local ok, dialog = pcall(StaticPopup_Show, name)
	return ok and dialog ~= nil
end

---------------------------------------------------------------------------
-- Driving
---------------------------------------------------------------------------

local function alertsOn() return not (W.db and (W.db.driverSounds == "fares" or W.db.driverSounds == "off")) end
local function openDrive() UI.ShowDrive("console") end
local function rider(n) return W.ShowName(W.Str(n) or "?", "rider") end

W.Listen("DRIVE_ALERT", function(text, kind, data)
	text = W.Str(text)
	if not text then return end
	local give
	if kind == "raincheck" then
		-- a rider asks for a raincheck: the labelled button gives it, a click beside it only opens the Drive tab
		local ride = type(data) == "table" and (W.Str(data.rideId) or W.Str(data.ride) or W.Str(data.id)) or W.Str(data)
		if ride then give = { W.L["Give raincheck"], function() W.Driver.GiveRaincheck(ride, W.Str(data.name)) end } end
	end
	UI.Toast(text, kind or "info", openDrive, nil, give)
	if alertsOn() then W.Sound("alert", UI.ToastIsNews(kind)) end
	if kind == "portal" and type(UIErrorsFrame) == "table" then pcall(UIErrorsFrame.AddMessage, UIErrorsFrame, text, 1, 0.36, 0.48) end
	UI.Refresh()
end)

W.Listen("DRIVE_BLOCKED", function(name, reason, auto)
	name = W.Str(name)
	if not name then return end
	local text = auto and W.Lf("%s left without paying: blocked. Click to undo.", rider(name))
		or W.Lf("%s is blocked (%s). Click to undo.", rider(name), W.Str(reason) or W.L["by hand"])
	UI.Toast(text, auto and "nonpayer" or "blocked", function()
		call(DR.Unblacklist, name)
		UI.Toast(W.Lf("%s is unblocked", rider(name)), "info")
		UI.Refresh()
	end)
	UI.Refresh()
end)

W.Listen("DRIVE_PAID", function(name, copper, _, _, mine, how)
	copper = W.Num(copper) or 0
	if mine and how == "t" and copper > 0 then
		local since = W.Num(call(DR.DayStart, W.Num(call(time)) or 0))
		local day = since and call(DR.LogTotals, since, "me")
		local rides, total = 0, copper
		if type(day) == "table" then rides, total = W.Num(day.rides) or 0, W.Num(day.copper) or copper end
		UI.Toast(W.Lf("+%s from %s. Tonight: %s · %s", money(copper), rider(name), money(total), W.Plural(rides, "%d rider", "%d riders")), "info", openDrive)
	end
	UI.Refresh()
end)

local lastRequest
W.Listen("DRIVE_REQUEST", function(c)
	if type(c) ~= "table" or call(DR.Role) ~= "driver" then return end
	for _, other in pairs(DR.customers or {}) do
		if other ~= c and other.state ~= "lead" and other.state ~= "done" then return end -- (the list is in use: they are looking)
	end
	if lastRequest and now() - lastRequest < 60 then return end
	lastRequest = now()
	local place, price = W.Str(c.forPlace) or W.Str(c.station), W.Num(c.price) or 0
	local who, text = rider(c.name), nil
	if place and price > 0 then text = W.Lf("%s asked for a summon to %s · %s", who, place, money(price))
	elseif place then text = W.Lf("%s asked for a summon to %s", who, place)
	elseif price > 0 then text = W.Lf("%s asked for a summon · %s", who, money(price))
	else text = W.Lf("%s asked for a summon", who) end
	if alertsOn() then
		W.Sound("found")
		if type(FlashClientIcon) == "function" then pcall(FlashClientIcon) end
	end
	UI.Toast(text, "ask", openDrive, true)
end)

-- "Join Anita's summoning crew?": a notice; the Drive tab holds the answer
W.Listen("DRIVE_OFFER", function(from)
	UI.WhenMayOpen("crew", function()
		if not (DR.pendingOffers and DR.pendingOffers[W.Key(from) or "?"]) then return end
		W.Sound("alert")
		UI.Show("drive")
	end, { key = "crew" })
end)
