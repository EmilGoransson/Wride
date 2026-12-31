-- Module: Glass.Conflict
-- Purpose: a notice at login while Wuber or another of its forks runs too, with a button that turns them off for this character; after
--   "Not now", a banner at the foot of the window until the next login. "Don't show again" is kept for each addon (db.quietAbout).
-- API: from this module, for Glass.Window: BannerDue, DrawBanner. Without another one on, nothing here runs after login.
-- Events: listens PLAYER_REGEN_DISABLED, PLAYER_REGEN_ENABLED, RIDE, DRIVE; hooks StaticPopup_Show. Only while the notice is due
-- When: it waits for the end of a fight, a ride, riders to drive, a notice that is up (Glass.Notice), a game popup and the open map, and
--   steps aside when one of them begins, but for another notice: that has its own place, above this one.
local _, W = ...
local Mod = W.Module("Glass.Conflict", { "Glass.State", "Glass.Widgets", "Glass.Notice" })
local S = W.Mod("Glass.State")
local T, G, UI = W.Theme, W.Glass, W.UI
local call = S.call

-- folder (SIMILAR of Core/Base.lua too), and the name players know it by. db: its saved data, which Core/Import.lua copies once; flag: that it has
local OTHERS = {
	{ "Wuber", "Wuber", db = "WuberDB", flag = "importedWuber" },
	{ "Wyft", "Wyft" },
	{ "WyftLight", "Wyft Light", db = "WyftLightDB", flag = "importedWyftLight" },
	{ "WyftLightweight", "Wyft Lightweight" },
}
local WIDE, EDGE = 380, 18
local FULL = WIDE - 2 * EDGE -- the main button; under it two halves
local HALF = (FULL - 8) / 2
local TOP = -160 -- (under the longest notice of Glass.Notice)
local HOLD = 0.5 -- s after it (or the banner) shows in which a click was meant for what was there before

local on = {} -- the others that run, of OTHERS, but for those the player wants to hear no more of
local frame, ticker, shownAt, fighting
local banner, later -- later: "Not now" was clicked
local step -- nil: it asks; "going": the reload is due; "blocked": the game refused that; else the names that would not turn off

---------------------------------------------------------------------------
-- The game's list of addons (before C_AddOns: globals of the same names)
---------------------------------------------------------------------------

local function api(name)
	local fn = type(C_AddOns) == "table" and C_AddOns[name]
	if type(fn) == "function" then return fn, true end
	return rawget(_G, name), false
end

local function loaded(folder)
	return W.Plain(call(api("IsAddOnLoaded"), folder)) == true
end

-- 0: off for that character; nil: the game does not say
local function enabled(folder, who)
	local fn, new = api("GetAddOnEnableState")
	if new then return W.Num(call(fn, folder, who)) end
	return W.Num(call(fn, who, folder)) -- (the old global has them the other way round)
end

-- Turns it off for this character alone: without a character the game would do so for all of them. -> whether it took
local function turnOff(folder)
	local disable, new = api("DisableAddOn")
	if type(disable) ~= "function" then return false end
	-- (the game's own list goes by the GUID; the name is the older way)
	local guid, name = new and W.Str(call(UnitGUID, "player")) or nil, W.Str(call(UnitName, "player"))
	for _, who in ipairs({ guid or name, guid and name }) do
		call(disable, folder, who)
		local state = enabled(folder, who)
		if state == 0 or not api("GetAddOnEnableState") then return true end -- (no way to ask: taken at its word)
	end
	return false
end

local function names(list)
	local t = {}
	for i, o in ipairs(list) do t[i] = o[2] end
	if #t < 2 then return t[1] or "" end
	return W.Lf("%s and %s", table.concat(t, ", ", 1, #t - 1), t[#t])
end

---------------------------------------------------------------------------
-- The notice
---------------------------------------------------------------------------

local function asking() return step == nil or step == "going" end

local function title() return W.Lf(#on > 1 and "%s are also on" or "%s is also on", names(on)) end
local function line()
	if step == "blocked" then return W.L["Type /reload to finish"] end
	if not asking() then return W.Lf("Couldn't turn off %s. Please do that in the AddOns list (Esc > AddOns), then type /reload.", step) end
	if #on > 1 then return W.L["Wride can't work properly beside them. Turn them off?"] end
	return W.Lf("Wride can't work properly beside it. Turn %s off?", names(on))
end

local function draw()
	local f, asks = frame, asking()
	f.title:SetText(title())
	f.line:SetText(line())
	f.off:SetShown(asks)
	f.off:SetActive(step == nil)
	f.never:SetShown(asks)
	f.later:SetWidth(asks and HALF or FULL)
	f.later:SetLabel(asks and W.L["Not now"] or W.L["Close"])
	f:SetHeight(math.ceil((W.Num(f.title:GetStringHeight()) or 0) + (W.Num(f.line:GetStringHeight()) or 0)) + (asks and 116 or 78))
end

-- the buttons change places: a second click was meant for what was there
local function setStep(to)
	step = to
	shownAt = S.now()
	if frame and frame:IsShown() then draw() end
	UI.RefreshNow() -- (the banner)
end

local function reload()
	local fn = type(C_UI) == "table" and C_UI.Reload
	if type(fn) ~= "function" then fn = ReloadUI end
	setStep("going")
	-- a refusal raises no error; a reload ends this timer with everything else
	W.After(1, function() setStep("blocked") end)
	call(fn)
end

local function tooNew() return S.now() - (shownAt or 0) < HOLD end

local function turnAllOff()
	if step or tooNew() or S.inCombat() then return end
	local left = {}
	for _, o in ipairs(on) do if not turnOff(o[1]) then left[#left + 1] = o end end
	-- (as the game's own list does before it reloads; else its Cancel would turn them on again)
	call((api("SaveAddOns")))
	if #left == 0 then reload() return end
	setStep(names(left))
end

local function close()
	ticker:Cancel()
	ticker = nil
	frame:Hide()
end
local function notNow()
	if tooNew() then return end
	close()
	later = true
	W.Mod("Glass.Window").SyncFoot() -- (also while the window is shut: it may open in a fight)
	UI.RefreshNow()
end
local function never()
	if tooNew() or step then return end
	for _, o in ipairs(on) do W.db.quietAbout[o[1]] = true end
	close()
end

local function build()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetPoint("TOP", UIParent, "TOP", 0, TOP)
	f:SetWidth(WIDE)
	-- over the secure buttons of Glass.Secure, which nobody sees: a click here must not reach one of them
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetFrameLevel(9000)
	f:EnableMouse(true)
	f.surface = T.Glass(f, 16)
	f.title = T.Text(f, "body", "text", "LEFT", "bold")
	f.title:SetPoint("TOPLEFT", f, "TOPLEFT", EDGE, -16)
	f.line = T.Text(f, "body", "text", "LEFT", "regular")
	f.line:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
	for _, fs in ipairs({ f.title, f.line }) do
		fs:SetWidth(FULL)
		fs:SetWordWrap(true)
	end
	f.off = G.Button(f, FULL, 30, "main", W.L["Turn off and reload"], turnAllOff)
	f.off:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", EDGE, 52)
	f.later = G.Button(f, HALF, 30, "plain", W.L["Not now"], notNow)
	f.later:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", EDGE, 14)
	f.never = G.Button(f, HALF, 30, "plain", W.L["Don't show again"], never)
	f.never:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -EDGE, 14)
	f:Hide()
	return f
end

---------------------------------------------------------------------------
-- The banner: in the window, under every page (Glass.Window makes the room for it)
---------------------------------------------------------------------------

function Mod.BannerDue() return later == true end

local function buildBanner(win)
	local w = W.Mod("Glass.Window").INNER
	local b = G.Box(win, w, 32)
	b:SetPoint("BOTTOM", win, "BOTTOM", 0, 12)
	b.mark = CreateFrame("Frame", nil, b)
	b.mark:SetSize(8, 8)
	b.mark:SetPoint("LEFT", b, "LEFT", 12, 0)
	b.mark.surface = T.Surface(b.mark, "amber", 1, 4, true)
	b.text = T.Text(b, "sub", "text", "LEFT", "medium")
	b.text:SetPoint("LEFT", b, "LEFT", 28, 0)
	b.off = G.Button(b, 92, 24, "plain", W.L["Turn off"], turnAllOff)
	b.off:SetPoint("RIGHT", b, "RIGHT", -4, 0)
	T.Tip(b.off, W.L["Turn off and reload"])
	b:EnableMouse(true)
	T.Tip(b, title, line)
	-- (the window is still dragged by it)
	b:RegisterForDrag("LeftButton")
	for _, script in ipairs({ "OnDragStart", "OnDragStop" }) do
		b:SetScript(script, function() win:GetScript(script)(win) end)
	end
	b:SetScript("OnShow", function() shownAt = S.now() end)
	b:Hide()
	return b
end

function Mod.DrawBanner(win, shown)
	if not shown then
		if banner then banner:Hide() end
		return
	end
	banner = banner or buildBanner(win)
	local b, asks = banner, asking()
	b.off:SetShown(asks)
	b.off:SetActive(step == nil and not S.inCombat())
	local room = (W.Num(b:GetWidth()) or 0) - 28 - (asks and 104 or 12)
	T.Fit(b.text, room)
	b.text:SetText(asks and title() or step == "blocked" and line() or W.L["That didn't work. Use the AddOns list."])
	-- (four names are too many for one line: they are in the tip)
	if asks and #on > 1 and (W.Num((b.text.GetUnboundedStringWidth or b.text.GetStringWidth)(b.text)) or 0) > room then
		b.text:SetText(W.Lf("%d similar addons are also on", #on))
	end
	b:Show()
end

---------------------------------------------------------------------------
-- When
---------------------------------------------------------------------------

-- what they saved is in Wride's own data by now. If that went wrong, they stay on: the next login tries again
local function copied()
	for _, o in ipairs(on) do
		if o.db and type(rawget(_G, o.db)) == "table" and not (W.db and W.db[o.flag]) then return false end
	end
	return true
end

local function riding()
	local booking = S.BookingState()
	return S.RideActive() or (booking and booking.active) or false
end

-- a rider in the queue, in the group or on their way (not a lead, and not one who has paid)
local function driving()
	local D = W.Drive
	for _, c in pairs(D.customers or {}) do
		local rank = D.Rank(c.state)
		if rank >= D.Rank("queued") and rank < D.Rank("paid") then return true end
	end
	return false
end

-- one of the game's own boxes, which open at the same place
local function popup()
	for i = 1, W.Num(STATICPOPUP_NUMDIALOGS) or 4 do
		local box = rawget(_G, "StaticPopup" .. i)
		if type(box) == "table" and W.Plain(call(box.IsShown, box)) == true then return true end
	end
	return false
end

local function check()
	if not ticker then return end
	local up = frame ~= nil and frame:IsShown()
	local may = not fighting and UI.MayOpen("conflict") and copied() and not riding() and not driving() and not popup()
		and (up or not UI.ToastShowing())
	if up and not may then frame:Hide() end
	if up or not may then return end
	if not frame then
		frame = build()
		T.RedrawSoon()
	end
	draw()
	shownAt = S.now()
	frame:Show()
end

W.OnLogin(function()
	for _, o in ipairs(OTHERS) do if loaded(o[1]) and not W.db.quietAbout[o[1]] then on[#on + 1] = o end end
	if #on == 0 then return end
	ticker = W.Every(1, check)
	-- (the lockdown begins just after this event)
	W.On("PLAYER_REGEN_DISABLED", function() fighting = true check() end)
	W.On("PLAYER_REGEN_ENABLED", function() fighting = nil end)
	W.Listen("RIDE", check)
	W.Listen("DRIVE", check)
	if type(hooksecurefunc) == "function" and type(StaticPopup_Show) == "function" then
		hooksecurefunc("StaticPopup_Show", function() W.Safe("conflict", check) end)
	end
end)
