-- Module: Glass.Secure
-- Purpose: the protected clicks: Request and Cancel (a whisper to the driver) and the driver's advert.
-- API: UI.SyncSecure, UI.HideSecure, UI.RequestButtonLine; from this module: requestBlock, placeBlock, placeMaxCopper,
--   placePlan, DrawRequest, DrawPlace, RequestClick, DoCancel
-- How: only the player's click on a secure button may whisper. One secure button per kind lies over the plain button that
--   shows (over the Request button the pointer is on). Its macro is set in the click itself, out of combat, and emptied
--   after it. In combat a secure button can't be shown, hidden, moved or changed: the plain button then sends the request
--   over the addon channel only, and a secure one the fight left behind acts only while its plain button is still under it.
-- From: Wuber's UI/Secure.lua, without its share, food, heard-seller and scroll buttons.
local _, W = ...
local Mod = W.Module("Glass.Secure", { "Glass.State", "Glass.Notice" })
local S = W.Mod("Glass.State")
local UI, ui = W.UI, S.ui
local call, now, inCombat, N = S.call, S.now, S.inCombat, W.Num

local secure = {}
UI.secure = secure

---------------------------------------------------------------------------
-- May this be asked?
---------------------------------------------------------------------------

local BLOCK_TEXT = W.LWords(function() return {
	gone = W.L["That driver has gone offline"],
	self = W.L["That's you!"],
	paused = W.L["That driver has paused for now"],
	active = W.L["You already have a ride under way"],
	group = W.L["Leave your group first"],
	offline = W.L["The network is unavailable"],
	nonet = W.L["The network is unavailable"],
	here = W.L["You're already there"],
	nobody = W.L["No open driver under your price limit"],
	price = W.L["Their price has just changed."],
	again = W.L["One moment - click Request again"],
} end)
Mod.BLOCK_TEXT = BLOCK_TEXT

-- why this driver can't be asked now (nil: they can), and the driver
local function requestBlock(key)
	local d = UI.Driver(key)
	if not d then return "gone" end
	if d.key == S.myKey() then return "self" end
	if d.state == "paused" then return "paused" end
	local bs = S.BookingState()
	if S.RideActive() or (bs and bs.active) then return "active" end
	if call(W.AlreadyAt, d.dest, d) then return "here", d end
	if S.InGroup() and not S.InGroupWith(d.key) then return "group" end
	if not S.OnNetwork() and not (W.drivers and W.drivers[d.key]) then return "offline" end
	return nil, d
end
Mod.requestBlock = requestBlock

-- "Most I'll pay for a one-tap ride", in copper (1g to 20g)
local function placeMaxCopper()
	local g = N(W.db and W.db.bookMaxGold) or 10
	return math.max(1, math.min(20, math.floor(g + 0.5))) * 10000
end
Mod.placeMaxCopper = placeMaxCopper

-- the drivers a booking to that place would ask, cheapest first
local function placePlan(place, cap)
	if not (type(W.Booking) == "table" and W.Booking.ON == true) then return nil end
	return call(W.Booking.Plan, place, cap or placeMaxCopper())
end
Mod.placePlan = placePlan

local function placeBlock(place)
	if not place then return "gone" end
	if W.net and W.net.cantSend then return "nonet" end
	local bs = S.BookingState()
	if S.RideActive() or (bs and bs.active) then return "active" end
	if call(W.AlreadyAt, place, true) then return "here" end
	local plan = placePlan(place)
	if plan and plan.drivers and #plan.drivers > 0 then return nil, plan end
	if S.InGroup() then
		-- somebody drives there, but a grouped rider can't be invited
		for _, d in pairs(W.drivers or {}) do
			if d.key ~= S.myKey() and d.state == "open" and not call(W.IsHidden, d.key) and S.SamePlace(d.dest, place)
				and (N(d.price) or 0) <= placeMaxCopper() and not S.InGroupWith(d.key) then
				return "group", plan
			end
		end
	end
	return "nobody", plan
end
Mod.placeBlock = placeBlock

---------------------------------------------------------------------------
-- What a Request button says, and what a click on it agrees to
---------------------------------------------------------------------------

-- A Request button carries ask = { key } (a driver) or { place } (the cheapest there), its price as drawn, and when it began to
-- stand for that driver or place. The list moves under the player's hand, so a click only counts for what could be read:
-- another driver within SWAP_HOLD, another place, or a dearer price in the last S.READ_TIME seconds asks nobody.
local SWAP_HOLD = 0.6
local read = S.ReadPrice()
local hold = { till = 0 } -- after a refusal the second click of a double-click does nothing

local function fareOf(d) return call(W.GuildRideWith, d) == true and 0 or (N(d.price) or 0) end -- (a guild ride is on the house)
Mod.FareOf = fareOf

local function sayAsk(button, id, ask, copper)
	local old = button.ask
	if not old or old.id ~= id then
		ask.id, ask.since = id, now()
		button.ask = ask
	elseif ask.dest ~= old.shown then
		old.shown, old.shownAt = ask.dest, now() -- (another place: it counts once it could be read)
	end
	button.ask.copper = copper
	read.Say(id, copper)
end

-- the button is drawn for this driver (a view of UI.Drivers)
function Mod.DrawRequest(button, d)
	sayAsk(button, d.key, { key = d.key, dest = d.dest, shown = d.dest }, fareOf(d))
end
-- the button is drawn for the cheapest driver to this place
function Mod.DrawPlace(button, place, copper)
	sayAsk(button, "place " .. (W.NormPlace(place) or place), { place = place }, copper)
end

-- Whether a click on the button may ask now: why not, then the driver or the plan, and the price limit of a booking
local function askBlock(button)
	local ask = button.ask
	if not ask then return "again" end
	if now() - ask.since < SWAP_HOLD then return "again" end
	local agreed = read.Read(ask.id)
	if ask.key then
		local why, d = requestBlock(ask.key)
		if why then return why, d end
		if ask.shownAt and now() - ask.shownAt >= S.READ_TIME then ask.dest, ask.shownAt = ask.shown, nil end
		if not S.SamePlace(ask.dest, d.dest) then return "place", d end
		if agreed and fareOf(d) > agreed then return "price", d end
		return nil, d
	end
	local why, plan = placeBlock(ask.place)
	local limit = placeMaxCopper()
	if why or not agreed or agreed >= limit then return why, plan, limit end
	-- never more than the button said, for every driver asked
	plan = placePlan(ask.place, agreed)
	if not (plan and plan.drivers and #plan.drivers > 0) then return "price", plan, agreed end
	return nil, plan, agreed
end
Mod.askBlock = askBlock

local function held() return now() < hold.till end

-- says why a click asked nobody; a new price or place counts from the next click on
local function refuse(button, why)
	local ask, words = button.ask, BLOCK_TEXT[why or ""]
	if ask and why == "place" then
		local d = UI.Driver(ask.key)
		words = d and W.Lf("Summon to %s", W.PlaceLabel(d.dest)) or BLOCK_TEXT.gone
		if d then ask.dest, ask.shown, ask.shownAt = d.dest, d.dest, nil end
	end
	if ask and why == "price" then read.Forget(ask.id) end
	if why == "price" or why == "place" then hold.till = now() + SWAP_HOLD end
	UI.Toast(words or W.L["Couldn't send the request"], "warn")
	UI.Refresh()
end

-- sends the request over the addon channel; armed: what the click agreed to
local function send(button, armed, whispered)
	local ride, why
	if armed.place then ride, why = call(W.Booking.Start, armed.place, armed.limit)
	else ride, why = call(W.RequestRide, armed.key) end
	if not ride then
		refuse(button, why)
		return false
	end
	ui.peek = nil
	if ui.tab == "Map" then ui.tab = "Ride" end -- (the ride is there: its steps, and Cancel)
	if not whispered and inCombat() then UI.Toast(W.L["Request sent. No whisper in combat."], "info") end
	UI.Refresh()
	return true
end

---------------------------------------------------------------------------
-- The macros
---------------------------------------------------------------------------

-- "/w Name-Surname text": one line, a plain name, at most 255 bytes; else nil
local function checkMacro(macro)
	macro = W.Str(macro)
	if not macro or macro:find("[\r\n|]") then return nil end
	local target, line = macro:match("^/w (%S+) (.+)$")
	if not target or target:find("/", 1, true) then return nil end
	line = S.MacroSafe(line, 200)
	if not line then return nil end
	local out = "/w " .. target .. " " .. line
	if #out > 255 then return nil end
	return out, line
end
Mod.checkMacro = checkMacro

local CANCEL_LINE = "Sorry, I have to cancel - thanks anyway"
local function cancelMacro()
	local ok, line = checkMacro(call(W.CancelMacro))
	if not ok then return nil end
	-- the line must never read as a new request
	if line:lower():find("summon", 1, true) then ok = checkMacro(ok:match("^(/w %S+ )") .. CANCEL_LINE) end
	return ok
end

---------------------------------------------------------------------------
-- Cancel
---------------------------------------------------------------------------

-- the button became Cancel under the pointer a moment ago: the click was meant for what it was before
function Mod.CancelTooNew()
	local b = ui.cancelButton
	return b ~= nil and now() - (b.since or 0) < SWAP_HOLD
end

function Mod.DoCancel(whispered)
	if Mod.CancelTooNew() then return end
	local rv, bs = S.RideView(), S.BookingState()
	local booking = bs and bs.active
	if booking then
		call(W.Booking.Cancel)
	elseif not S.Cancellable(rv) or call(W.CancelRide) == false then
		UI.Toast(W.L["Too late to cancel now"], "warn")
		return
	end
	if rv then ui.dismissed[rv.id] = true end
	call(W.ClearRide)
	UI.Toast((whispered or not inCombat()) and W.L["Ride cancelled"] or W.L["Ride cancelled. No whisper in combat."], "info")
	UI.Refresh()
end

---------------------------------------------------------------------------
-- Where each secure button belongs now
---------------------------------------------------------------------------

local function windowReady()
	local win = ui.win
	return win and win:IsShown() and not ui.moving
end

-- the plain button under a secure one, or nil: none belongs on the screen now
local function target(which)
	if not windowReady() then return nil end
	if which == "request" then
		local b = ui.hotRequest
		return b and b:IsVisible() and b.ask and not b.inactive and b or nil
	elseif which == "cancel" then
		local b = ui.cancelButton
		return b and b:IsVisible() and not b.inactive and b or nil
	end
	return W.Driver and call(W.Driver.AdvertTarget, which) or nil
end

local function rectOf(f)
	local l, b, w, h = N(f:GetLeft()), N(f:GetBottom()), N(f:GetWidth()), N(f:GetHeight())
	local pe, ue = N(f:GetEffectiveScale()), N(UIParent:GetEffectiveScale())
	if not (l and b and w and h and pe and ue) or w <= 0 or h <= 0 or pe <= 0 or ue <= 0 then return nil end
	local ox, oy = S.ScreenOrigin()
	return l - ox / pe, b - oy / pe, w, h, pe / ue
end
local function sigOf(f)
	local l, b, w, h, s = rectOf(f)
	return l and ("%.1f:%.1f:%.1f:%.1f:%.4f"):format(l, b, w, h, s) or nil
end

-- lays b over the plain button, above every layer of the window and the open map; out of combat only
local function place(b, pill)
	if inCombat() then return end
	local l, bt, w, h, s
	if pill then l, bt, w, h, s = rectOf(pill) end
	if not l then
		if b:IsShown() then b:Hide() end
		b.pill, b.sig = nil, nil
		return
	end
	local win = ui.win
	local rank, level = S.StrataRank(win:GetFrameStrata()), math.max(N(pill:GetFrameLevel()) or 0, N(win:GetFrameLevel()) or 0)
	local fd = S.StrataRank("FULLSCREEN_DIALOG")
	local strata = "FULLSCREEN_DIALOG"
	if rank >= fd then
		strata = "TOOLTIP"
		if rank == fd then level = 0 end
	end
	strata, level = S.OverMap(strata, math.min(10000, math.max(120, level + 100)))
	if b:GetFrameStrata() ~= strata then b:SetFrameStrata(strata) end
	if b:GetFrameLevel() ~= level then b:SetFrameLevel(level) end
	local sig = sigOf(pill)
	if b.sig ~= sig then
		b:SetScale(s)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, bt)
		b:SetSize(w, h)
		b.sig = sig
	end
	b.pill = pill
	if not b:IsShown() then b:Show() end
end

-- is the plain button still where the secure one lies over it? (A fight may have left the secure one behind.)
local function overPill(b)
	local pill = b.pill
	return pill ~= nil and pill:IsVisible() == true and windowReady() and b.sig == sigOf(pill)
end

local syncing
function UI.SyncSecure()
	if syncing or inCombat() or not secure.request then return end
	syncing = true
	W.Safe("secure", function()
		for which, b in pairs(secure) do place(b, target(which)) end
		if W.Driver and W.Driver.SyncDock then W.Driver.SyncDock() end
	end)
	syncing = nil
end
-- empty and gone (the window shuts, a fight begins); out of combat only
function UI.HideSecure()
	if inCombat() then return end
	for _, b in pairs(secure) do
		b:SetAttribute("macrotext", "")
		b:Hide()
		b.pill, b.sig = nil, nil
	end
end

---------------------------------------------------------------------------
-- The secure buttons
---------------------------------------------------------------------------

-- pre(self) -> macro (nil: none), armed (what the click agreed to); post(self, armed)
local function make(name, pre, post)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:SetSize(10, 10)
	b:SetFrameStrata("FULLSCREEN_DIALOG")
	b:SetFrameLevel(120)
	b:RegisterForClicks("LeftButtonUp")
	b:SetAttribute("useOnKeyDown", false)
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", "")
	b:Hide()
	b:SetScript("PreClick", function(self, _, down)
		self.armed = nil
		if down or inCombat() then return end
		W.Crumb("click " .. name)
		self:SetAttribute("macrotext", "")
		W.Safe("secure button", function()
			local macro, armed = pre(self)
			if macro then self:SetAttribute("macrotext", macro) end
			self.armed = armed
		end)
	end)
	b:SetScript("PostClick", function(self, _, down)
		if down then return end
		local armed = self.armed
		self.armed = nil
		if not inCombat() then self:SetAttribute("macrotext", "") end
		W.Safe("secure button", post, self, armed)
	end)
	-- the wheel still scrolls the list under it
	b:EnableMouseWheel(true)
	b:SetScript("OnMouseWheel", function(_, delta) if ui.onWheel then W.Safe("wheel", ui.onWheel, delta) end end)
	-- the plain button underneath shows that the pointer is on it
	for _, script in ipairs({ "OnEnter", "OnLeave" }) do
		b:SetScript(script, function(self)
			local fn = self.pill and self.pill:GetScript(script)
			if fn then W.Safe("secure hover", fn, self.pill) end
		end)
	end
	return b
end

local function advert(name, which)
	return make(name, function()
		if target(which) == nil then return nil end
		local plan = call(W.Driver.AdvertPlan, which)
		local macro = type(plan) == "table" and W.Str(plan.macro)
		if not macro or macro:find("[\r\n|]") or #macro > 255 or not macro:match("^/%d+ %S") then return nil end
		return macro, plan
	end, function(self, plan)
		if inCombat() and not plan and not overPill(self) then return end
		call(W.Driver.AdvertClicked, which, plan)
		UI.Refresh()
	end)
end

local function build()
	if secure.request then return end
	if inCombat() then W.AfterCombat(build) return end
	secure.cancel = make("WuberCancelButton", function()
		if Mod.CancelTooNew() then return nil end
		local macro = S.Cancellable(S.RideView()) and cancelMacro() or nil
		return macro, macro and "whisper" or "quiet"
	end, function(self, armed)
		if armed == nil and not overPill(self) then return end
		Mod.DoCancel(armed == "whisper")
	end)
	secure.go = advert("WuberGoButton", "go")
	secure.advert = advert("WuberAdvertButton", "advert")
	secure.request = make("WuberRequestButton", function(self)
		local button = self.pill
		if not button or held() then return nil end
		local why, d, limit = askBlock(button)
		if why then return nil end
		if button.ask.place then
			local first = d.drivers[1]
			return checkMacro(call(W.RequestMacro, first.key)), { place = button.ask.place, limit = limit }
		end
		local macro = checkMacro(call(W.RequestMacro, d.key))
		return macro, macro and { key = d.key } or nil
	end, function(self, armed)
		local button = self.pill
		if armed then
			send(button, armed, true)
		elseif inCombat() then
			-- the fight left the button here with an empty macro: it books as the plain one does
			if overPill(self) and not button.inactive then Mod.RequestClick(button)
			else UI.Toast(W.L["Can't request in combat"], "warn") end
		elseif button and not held() then
			refuse(button, askBlock(button))
		end
	end)
	UI.SyncSecure()
end
W.OnLogin(build)

-- A click on the plain Request button itself. In combat that is the way to ask: the request goes over the addon channel,
-- without the whisper. Out of combat the secure button was not over it yet: it is laid there now, and the next click counts.
function Mod.RequestClick(button)
	if button.inactive or held() then return end
	local why, d, limit = askBlock(button)
	if why then refuse(button, why) return end
	if inCombat() then
		send(button, button.ask.place and { place = button.ask.place, limit = limit } or { key = d.key })
		return
	end
	ui.hotRequest = button
	ui.missedAt = now()
	UI.SyncSecure()
	UI.Toast(BLOCK_TEXT.again, "info")
end

-- a Request button takes the secure one as the pointer comes to it
function Mod.HookRequest(button)
	button:HookScript("OnEnter", function(self)
		if ui.hotRequest == self and secure.request and secure.request.pill == self then return end
		ui.hotRequest = self
		UI.SyncSecure()
	end)
	button:HookScript("OnHide", function(self) if ui.hotRequest == self then ui.hotRequest = nil UI.SyncSecure() end end)
end

-- the /wride status line
function UI.RequestButtonLine()
	local b = secure.request
	local line = not b and W.L["Request button: not set up yet."] or W.L["Request button: ready."]
	if ui.missedAt and now() - ui.missedAt < 600 then line = line .. " " .. W.Lf("Last missed click: %s.", "late") end
	return line
end

---------------------------------------------------------------------------
-- The screen changed size or a UI addon moved UIParent: the buttons follow
---------------------------------------------------------------------------

local pending
local function resync()
	if not inCombat() then UI.SyncSecure() return end
	if pending then return end
	pending = true
	W.AfterCombat(function() pending = nil UI.SyncSecure() end)
end
W.On("UI_SCALE_CHANGED", resync)
W.On("DISPLAY_SIZE_CHANGED", resync)
W.On("PLAYER_ENTERING_WORLD", resync)
W.OnLogin(function()
	if type(hooksecurefunc) == "function" and UIParent.SetScale then hooksecurefunc(UIParent, "SetScale", resync) end
end)
