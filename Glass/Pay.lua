-- Module: Glass.Pay
-- Purpose: what to pay and to whom: the total, the strip under the game's trade window, and opening the window for it.
--   Wride never puts gold in a trade and accepts nothing: it only says what to type.
-- API: UI.TipPct, UI.SetTipPct, UI.TipFor, UI.PayTotal, UI.RaincheckLine, UI.OverpayLine, UI.TradePartnerOK, UI.OpenForPay
-- Events: listens RIDE; the game's TRADE_SHOW, PLAYER_TRADE_MONEY, GROUP_ROSTER_UPDATE, TRADE_CLOSED
-- From: Wuber's UI/Rider/Pay.lua
local _, W = ...
W.Module("Glass.Pay", { "Glass.State", "Glass.Notice" })
local S = W.Mod("Glass.State")
local T, UI, ui = W.Theme, W.UI, S.ui
local call, money, N = S.call, S.money, W.Num

---------------------------------------------------------------------------
-- The sum
---------------------------------------------------------------------------

UI.TIPS = { 0, 10, 20 } -- the choices shown; a saved one of an older version (up to 100) still counts

function UI.TipPct()
	local p = N(W.db and W.db.tipPct) or 0
	return p > 0 and p <= 100 and p or 0
end
-- the tip in copper for a fare (whole silver, rounded up)
function UI.TipFor(price, pct)
	price, pct = N(price) or 0, pct or UI.TipPct()
	if price <= 0 or pct <= 0 then return 0 end
	return math.ceil(price * pct / 100 / 100 - 1e-9) * 100
end

-- a guild ride on the house: only a BALLER tip chosen before an update is still owed
local function guildTip(r)
	if not (r.guildRide and r.baller == true) or r.paid then return 0 end
	return W.BallerTipFor(r)
end

-- What to type for a ride: what is still due of the fare (a raincheck the driver took is already off it) plus the tip
function UI.PayTotal(rv)
	if not rv then return 0 end
	local r, price = rv.raw, N(rv.price) or 0
	if price <= 0 then return guildTip(r) end
	local paid, left = N(r.paidSoFar) or 0, price
	if paid > 0 and paid < price then left = price - paid end
	return left + UI.TipFor(price) + (r.baller == true and W.BallerTipFor(r) or 0)
end

-- the raincheck on this ride: its cover in copper, and whether the driver took it (nil: not answered yet)
local function raincheck(rv)
	local r = rv.raw
	local cover = W.Str(r.voucher) and N(r.voucherCover) or 0
	if cover <= 0 then return nil end
	if W.Plain(r.voucherTaken) == true then return cover, true end
	if W.Plain(r.voucherRefused) == true then return cover, false end
	return cover, nil
end
function UI.RaincheckLine(rv)
	local cover, taken = raincheck(rv)
	if not cover or taken == nil then return nil end
	if not taken then return W.L["Raincheck not taken: normal fare"] end
	local covered, due = math.min(cover, N(rv.raw.fare) or N(rv.price) or 0), UI.PayTotal(rv)
	if due > 0 then return W.Lf("Raincheck covers %s · type %s", money(covered), money(due)) end
	return W.Lf("Raincheck covers %s · nothing to pay", money(covered))
end

-- gold typed that is three times what is due, or more: a warning, or nil
function UI.OverpayLine(rv, typed)
	local due = UI.PayTotal(rv)
	typed = N(typed) or 0
	if due <= 0 or typed < due * 3 then return nil end
	return W.Lf("Check the gold: you typed %s, but %s is due.", money(typed), money(due))
end

---------------------------------------------------------------------------
-- Under the trade window
---------------------------------------------------------------------------

local strip

local function tradeOpen()
	local tf = TradeFrame
	return type(tf) == "table" and W.Plain(call(tf.IsShown, tf)) == true
end
UI.TradeOpen = tradeOpen

-- The ride whose fare is due now, or nil; and whether it is early: the driver's (or crew's) trade is open before the arrival is
-- known here. Net.Rides counts such a trade as the fare from the group on, so its sum is told too.
local function dueRide()
	local rv = S.RideView()
	if not rv or rv.raw.paid then return nil end
	local landed = rv.state == "arrived" or rv.state == "paying"
	if not landed and not (S.RideActive(rv) and rv.rank >= S.RANK.ingroup and tradeOpen() and UI.TradePartnerOK(rv) == true) then return nil end
	if (rv.price or 0) > 0 or raincheck(rv) or guildTip(rv.raw) > 0 then return rv, not landed end
	return nil
end

-- Who opened the trade: true = the driver, the one to pay, or a crew member the driver named (never just anyone in the
-- group); false = somebody else; nil = the game didn't say yet. And who.
function UI.TradePartnerOK(rv)
	local partner = W.Key(W.Str(call(W.UnitName, "npc")))
	if not partner then return nil end
	return call(W.RideTrader, rv and rv.raw or {}, partner) == true, partner
end

local function drawStrip(text, warn)
	local tf = TradeFrame
	if not strip then
		strip = CreateFrame("Frame", nil, tf)
		strip:SetFrameStrata("DIALOG")
		strip:SetPoint("TOPLEFT", tf, "BOTTOMLEFT", 0, -8)
		strip.surface = T.Glass(strip, 14)
		strip.text = T.Text(strip, "body", "white", "CENTER", "medium")
		strip.text:SetPoint("CENTER")
		strip.text:SetWordWrap(true)
	end
	local width = math.max(330, N(tf:GetWidth()) or 0)
	strip.text:SetWidth(width - 28)
	strip.text:SetText(text)
	strip.text:SetTextColor(T.RGB(warn and "red" or "white"))
	strip.surface.rim:SetColor(warn and "red" or "white", warn and 0.9 or 0.42)
	strip:SetSize(width, math.max(44, math.ceil(N(strip.text:GetStringHeight()) or 0) + 22))
	strip.warn = warn or nil
	strip:Show()
end

local function showStrip()
	if not tradeOpen() then return end
	local rv, early = dueRide()
	local view = S.RideView()
	local ok, partner = UI.TradePartnerOK(rv or view)
	-- (a ride that ended unpaid under the open trade: its fare is still owed, so a warning that is up stays)
	local owed = strip and strip:IsShown() and strip.warn and view and view.state == "done" and (view.price or 0) > 0 and not view.raw.paid
	if ok == false and (S.RideActive(view) or owed) then
		local raw = view.raw
		local payTo = view.payto or (W.Str(raw.driver) and W.ShowName(raw.driver, "driver")) or W.L["your driver"]
		local words = W.Lf("%s isn't your driver or crew. Don't pay this trade: pay %s.", W.ShowName(W.Str(call(W.UnitName, "npc")) or partner, "rider"), payTo)
		-- surely from outside the group: it stays until the trade closes. A group member may be crew we were not told of: said once
		if call(W.OutsideRideGroup, raw) == true then
			drawStrip(words, true)
		else
			if strip then strip:Hide() end
			if S.RideActive(view) then UI.Toast(words, "warn") end
		end
		return
	end
	if not rv then
		if strip then strip:Hide() end
		return
	end
	local over = UI.OverpayLine(rv, call(GetPlayerTradeMoney))
	if over then drawStrip(over, true) return end
	local total, rain = UI.PayTotal(rv), UI.RaincheckLine(rv)
	local words
	if total <= 0 and rain then words = rain
	else words = (rv.payto and (W.Lf("Pay %s", rv.payto) .. ". ") or "") .. (rain and (rain .. ". ") or "") .. W.FareSteps(total) end
	if early and total > 0 then words = words .. " " .. W.L["Pay once you've arrived."] end
	drawStrip(W.Lf("Wride: %s", words))
end

function UI.SetTipPct(pct)
	if W.db then W.db.tipPct = pct end
	W.Safe("trade pay", showStrip)
	UI.Refresh()
end

---------------------------------------------------------------------------
-- The window opens when the fare is due: on arrival, and when the driver opens the trade. Once per ride, never in combat;
-- the trade's gold box keeps the keyboard.
---------------------------------------------------------------------------

local opened = {} -- ride id -> true
local PAY_MAP_WAIT = 20 -- the open world map holds it back this long at most: money is owed

function UI.OpenForPay(why)
	UI.WhenMayOpen("pay", function()
		local rv = dueRide()
		if not rv or (rv.price or 0) <= 0 then return end
		if why == "arrived" and opened[rv.id] then return end
		if why == "trade" and UI.TradePartnerOK(rv) ~= true then return end
		opened[rv.id] = true
		if ui.peek then ui.peek = nil UI.Refresh() end -- (a look at the list ends: there is something to pay)
		if UI.IsShown() then return end
		ui.dismissed[rv.id] = nil
		UI.Show("ride")
	end, { key = why, override = function(reason, waited) return reason == "map" and waited >= PAY_MAP_WAIT end })
end

-- the game can name the partner a moment after the trade opens: looked at again until it does
local looking
local function look()
	looking = nil
	if not tradeOpen() then return end
	W.Safe("trade pay", showStrip)
	local view = S.RideView()
	if S.RideActive(view) and UI.TradePartnerOK(view) == nil then
		looking = true
		W.After(0.25, look)
	else
		UI.OpenForPay("trade")
	end
	UI.Refresh()
end
W.On("TRADE_SHOW", function() if not looking then looking = true W.After(0.15, look) end end)
W.On("TRADE_CLOSED", function()
	if strip then strip:Hide() end
	UI.Refresh()
end)
W.Listen("RIDE", function() if tradeOpen() then W.Safe("trade pay", showStrip) end end)
W.On("PLAYER_TRADE_MONEY", function() if tradeOpen() and strip and strip:IsShown() then W.Safe("trade pay", showStrip) end end)
W.On("GROUP_ROSTER_UPDATE", function()
	if not (tradeOpen() and strip) then return end
	local view = S.RideView()
	if view and UI.TradePartnerOK(view) == false and strip:IsShown() ~= (call(W.OutsideRideGroup, view.raw) == true) then W.Safe("trade pay", showStrip) end
end)
