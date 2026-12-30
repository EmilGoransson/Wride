-- Module: Glass.Driver
-- Purpose: what the Drive tab does: open and close, pause, price and place, the advert, the big button's slot, a rider's row.
-- API: W.Driver (D): D.SetOnline, D.OPEN_WHY, D.Toggle, D.SetPaused, D.CanPause, D.Price, D.Dest, D.Role, D.AdvertPlan, D.AdvertWhy,
--   D.AdvertTarget, D.AdvertClicked, D.SyncDock, D.Describe, D.RowAction, D.GiveRaincheck
-- From: Wuber's UI/Driver/State.lua, Rows.lua and Console.lua
local _, W = ...
W.Module("Glass.Driver", { "Glass.Window", "Glass.Notice", "Drive.Core", "Drive.Button" })
local S = W.Mod("Glass.State")
local UI, ui, DR = W.UI, S.ui, W.Drive
local call, now, money, inCombat, N = S.call, S.now, S.money, S.inCombat, W.Num
local D = {}
W.Driver = D

local function dr(name, ...) return call(DR[name], ...) end
local function rider(n) return W.ShowName(W.Str(n) or "?", "rider") end
local function driver(n) return W.ShowName(W.Str(n) or "?", "driver", "full") end
D.dr = dr

---------------------------------------------------------------------------
-- The state in short
---------------------------------------------------------------------------

function D.IsOpen() return dr("IsOpen") == true end
function D.IsPaused() return dr("IsPaused") == true end
function D.Raid() return dr("Mode") == "raid" end
function D.Role() return W.Str(dr("Role")) or (call(W.IsWarlock) and "driver") or nil end
function D.Queue() return dr("Sorted") or {} end

-- another addon that drives for this player, or nil
function D.Provider()
	local p = W.provider
	if p then return type(p) == "table" and W.Str(p.name) or W.L["another addon"] end
	return dr("Lock") == "rr" and W.L["another addon"] or nil
end

function D.Price() return math.max(W.MIN_PRICE or 0, math.floor((N(DR.char().price) or W.MIN_PRICE or 0) + 0.5)) end
-- what riders are told: at most the WRIDE HOUR price while that hour runs and the driver joined it
function D.LivePrice()
	return dr("WuberHourActive") == true and N(dr("EffectivePrice")) or D.Price()
end
function D.Dest()
	local d = W.Str(dr("Dest"))
	if d and d ~= "" then return d end
	local here = call(W.DestHere)
	if type(here) == "table" then here = here.name end
	return W.Str(here) or "here"
end

---------------------------------------------------------------------------
-- Open, close, pause
---------------------------------------------------------------------------

-- why DR.SetOpen said no (Drive/Commands.lua reads it too)
D.OPEN_WHY = W.LWords(function() return {
	summoner = W.L["Choose who summons first: a Warlock has to cast"],
	lead = W.L["You need lead or assist in your raid"],
	class = W.L["Set up driving first"],
	rr = W.L["Your old summoning addon is still on"],
	provider = W.L["Another addon drives for you right now"],
	member = W.L["Your captain starts and stops the raid summons."],
	crew = W.L["Open needs 2 others in your group to click the portal: invite them from Crew."],
} end)

local function setOnline(on, waitCrew)
	if on and (D.Provider() or dr("Lock")) then return false end
	local ok, why, buttons = call(DR.SetOpen, on, on and waitCrew or nil)
	if on and not ok or ok == false and why == "member" then
		if why then UI.Toast(D.OPEN_WHY[why] or tostring(why), "warn", nil, true, buttons) end
		return false
	end
	if not (W.db.driverSounds == "fares" or W.db.driverSounds == "off") then W.Sound(on and "open" or "close") end
	UI.Refresh()
	return true
end

-- D.SetOnline(on, waitCrew, noAsk) -> whether it is so now. waitCrew: open with a short crew, paused for it. Closing with riders
-- still listed asks first (noAsk: not then): the last ride, cancel, or close at once.
function D.SetOnline(on, waitCrew, noAsk)
	on = on and true or false
	if not on and not noAsk and D.IsOpen() and not D.Raid() and D.Role() == "driver" then
		local n = N(dr("UnfinishedCount")) or 0
		if n > 0 and UI.Ask("WUBER_CLOSE_RIDERS", W.Plural(n, "%d rider is still with you. Close anyway?", "%d riders are still with you. Close anyway?"),
			W.L["Last ride"], W.L["Cancel"], function() DR.SetLastRide(true) end, nil, W.L["Yes"], function() setOnline(false) end) then
			return false
		end
	end
	return setOnline(on, waitCrew)
end

function D.Toggle()
	if UI.IsShown() and ui.tab == "Drive" then UI.Toggle(false) else UI.ShowDrive("console") end
end

-- only the people who summon pause the crew
function D.CanPause() return D.Role() ~= "helper" end
function D.SetPaused(on)
	if not D.CanPause() then
		UI.Toast(W.L["Only your crew's Warlocks can pause"], "info")
		return false
	end
	dr("SetPaused", on and true or false)
	UI.Refresh()
	return true
end

-- an older version's setup screen paused the driving while it was up; it is gone, so a pause it left behind ends
W.OnLogin(function()
	local c = W.Char()
	if c and c.youDecideHeld then
		c.youDecideHeld = nil
		dr("SetPaused", false)
	end
end)

---------------------------------------------------------------------------
-- The advert (the line, the channel and the 15 minutes are W.AdvertPlan's; Glass.Secure posts it in the click)
---------------------------------------------------------------------------

local WHY = W.LWords(function() return {
	combat = W.L["Not in combat"], channel = W.L["Join Trade or General first"], text = W.L["Couldn't make the advert"],
	crew = W.L["No adverts while your crew is not complete."],
} end)

-- what a click would post now, or nil, why, and how long to wait
function D.AdvertPlan()
	if D.IsOpen() and not D.Raid() and dr("IsCaptain") ~= false and dr("CrewStops") == true then return nil, "crew" end
	local own, nextAd = W.Str(dr("AdvertText")), dr("NextAd")
	if own == "" then own = nil end
	local channel = type(nextAd) == "table" and nextAd.index or nil
	return call(W.AdvertPlan, D.Dest(), D.LivePrice(), (own or channel) and { text = own, channel = channel } or nil)
end

function D.AdvertWhy(why, wait)
	if why == "wait" then return W.Lf("You can advertise again in %d min", math.max(1, math.ceil((tonumber(wait) or 60) / 60))) end
	if why == "spam" or why == "word" or why == "link" or why == "digits" or why == "letters" then
		return W.L["Your advert line was refused by the spam check. Change it in Messages."]
	end
	return WHY[why or ""] or W.L["Couldn't post the advert"]
end

-- the plain button a secure advert button lies over now, or nil. "go": Open while closed, when opening would also post the
-- advert; "advert": Advertise while open
function D.AdvertTarget(which)
	local page = D.page
	if not (page and page.open:IsVisible()) or inCombat() or D.Provider() or D.Role() ~= "driver" or D.Raid() then return nil end
	local open = D.IsOpen()
	if which == "go" then
		if open or W.db.advertOnline == false or dr("CrewStops") == true then return nil end -- (Open would be refused: no advert)
		if not call(W.IsWarlock) and #(dr("Summoners") or {}) == 0 then return nil end
	elseif not open then
		return nil
	end
	local b = which == "go" and page.open or page.advert
	return b:IsVisible() and D.AdvertPlan() and b or nil -- (a crew member has no Advertise button)
end

local function channelOf(plan)
	local c = W.Str(plan.channel) or "chat"
	return (c:gsub("^%d+%.%s*", ""):match("^([^%-]+)") or c):gsub("%s+$", "")
end

-- after a click on a secure advert button; plan: the line it posted, nil: none went
function D.AdvertClicked(which, plan)
	if which == "go" then
		if not D.IsOpen() then D.SetOnline(true) end
		if plan then
			call(W.AdvertPosted, plan)
			if D.IsOpen() then UI.Toast(W.Lf("You're open · advert posted in %s", (channelOf(plan))), "info") end
		end
	elseif plan then
		call(W.AdvertPosted, plan)
		UI.Toast(W.Lf("Advert posted in %s", (channelOf(plan))), "info")
	else
		local _, why, wait = D.AdvertPlan()
		UI.Toast(D.AdvertWhy(why, wait), "warn")
	end
	UI.Refresh()
end

---------------------------------------------------------------------------
-- The big button's slot on the tab. In combat the secure button can't move: its look goes when the slot has gone or moved
---------------------------------------------------------------------------

local docked -- where the slot was when the button was docked on it, or nil
local function slotSig()
	local slot = D.page and D.page.slot
	if not (slot and slot:IsVisible()) then return nil end
	local l, b, w, s = N(slot:GetLeft()), N(slot:GetBottom()), N(slot:GetWidth()), N(slot:GetEffectiveScale())
	return l and b and w and s and ("%.1f:%.1f:%.1f:%.4f"):format(l, b, w, s) or nil, slot
end
function D.SyncDock()
	local B = DR.Button
	local sig, slot = slotSig()
	if inCombat() then
		B.CombatView(docked ~= nil and sig == docked)
		return
	end
	if ui.moving or sig == docked then return end
	docked = sig
	B.Dock(slot)
end

---------------------------------------------------------------------------
-- A rider's row
---------------------------------------------------------------------------

local function clock(n)
	n = math.max(0, math.floor(n or 0))
	if n >= 600 then return W.Lf("%d min", math.floor(n / 60)) end
	return ("%d:%02d"):format(math.floor(n / 60), n % 60)
end

-- what the game itself says about the summon of a rider without Wride
local function summonSays(c, t)
	local seen, since = dr("SummonSeen", c)
	if seen == "waiting" then return W.L["has the summon window"], clock(t - (N(since) or t)), "accent" end
	if seen == "accepted" then return W.L["summon accepted"], "", "accent" end
	if seen == "declined" then return W.L["summon declined"], "", "red" end
	return nil
end

local function payee(c)
	local k = W.Str(dr("Payee", c.name)) or W.Str(c.payee)
	if not k or k == W.myKey then return nil end
	return driver(W.Str(dr("WhoIs", k)) or k)
end

-- D.Describe(c) -> what the row says, its right-hand text, the colour
function D.Describe(c)
	local t, st = now(), c.state
	local since = function(at) return clock(t - (N(at) or N(c.at) or t)) end
	if W.Str(c.helperOf) then return W.Lf("came with %s?", rider(c.helperOf)), "", "muted" end
	if st == "lead" then
		if c.busy then return W.L["already in a group"], since(), "muted" end
		if c.wantsPrice then return c.priceTold and W.L["asked the price - answered"] or W.L["asks the price"], since(), "muted" end
		local msg = W.Clean(W.Str(c.msg) or "", 40)
		return msg ~= "" and ("\"" .. msg .. "\"") or W.L["asked in chat"], since(), "muted"
	elseif st == "queued" then return c.crewRide and W.L["Crew ride"] or W.L["in the queue"], since(), "muted"
	elseif st == "invited" then return W.L["invited"], since(c.invitedAt), "muted"
	elseif st == "joined" then
		local unit = DR.units and DR.units[c.key]
		if unit and dr("Dead", unit) == true then return W.L["in your group"], "", "muted" end
		if c.summonFailed then return W.L["summon again"], "", "red" end
		local what, right, colour = summonSays(c, t)
		if what then return what, right, colour end
		return c.crewRide and W.L["Crew ride"] or (N(c.tries) or 0) > 0 and W.L["summon again"] or W.L["ready to summon"], "", "white"
	elseif st == "summoning" then
		return W.Lf("summoning (%s)", c.caster == W.myKey and W.L["you"] or W.Str(dr("WhoShown", c.caster)) or "?"), "", "accent"
	elseif st == "waiting" then
		local what, right, colour = summonSays(c, t)
		if what then return what, right, colour end
		return W.L["has the summon window"], since(c.endAt), "accent"
	elseif st == "arrived" then
		if c.walked then return W.L["is here (no ride)"], "", "muted" end
		if c.gifted and not (c.guildHouse and c.baller) then return c.guildHouse and W.L["Guildie: on the house"] or W.L["Gifted"], "", "accent" end
		local due, who = N(dr("Due", c)) or 0, payee(c)
		if c.baller then due = due + W.BallerTipFor(c) end -- (a tip of 5g the rider promised)
		local owes = W.Lf("owes %s", money(due))
		if c.payeeBlind and who then return W.Lf("paid? ask %s", who), owes, "amber" end
		if (N(c.paid) or 0) > 0 then return W.Lf("paid %s", money(c.paid)), owes, "amber" end
		return c.crewRide and W.L["Crew ride"] or who and W.Lf("landed · pays %s", who) or W.L["landed"], owes, "amber"
	elseif st == "paid" then
		return c.gone and W.L["paid, left"] or W.L["paid"], (N(c.paid) or 0) > 0 and money(c.paid) or "", "accent"
	end
	return W.L["done"], (N(c.paid) or 0) > 0 and money(c.paid) or "", "muted"
end

-- offers a raincheck for a rider's paid ride that failed; only from a button that says so
function D.GiveRaincheck(ride, name)
	if dr("GiveRaincheck", ride) == true then UI.Toast(W.Lf("Raincheck offered to %s. It counts once they accept.", W.ShowName(name or "?", "rider")), "info")
	else UI.Toast(W.L["No raincheck for this ride now"], "warn") end
	UI.Refresh()
end

-- the one thing a row's button does now: its label and D.RowAction's word; nil: nothing to do by hand
function D.RowButton(c)
	local st = c.state
	if W.Str(c.helperOf) or st == "lead" or (st == "queued" and dr("ClickInvites", c) == true) then return W.L["Invite"], "invite" end
	if (st == "joined" or st == "waiting") and not c.priority then return W.L["Next"], "next" end
	if st == "arrived" and not c.walked and not c.gifted then return W.L["Mark as paid"], "paid" end
	return nil
end

-- what: "invite" | "next" (summoned next) | "paid" | "drop" | "block"
function D.RowAction(c, what)
	if not (DR.customers and DR.customers[c.key] == c) then return false end -- (a row that is over)
	if what == "invite" then dr("Invite", c)
	elseif what == "next" then dr("SetPriority", c)
	elseif what == "paid" then dr("MarkPaid", c)
	elseif what == "drop" then dr("Do", "DROP", c.name)
	elseif what == "block" then
		dr("Blacklist", c.name, "blocked by hand")
	else return false end
	dr("Changed")
	UI.Refresh()
	return true
end
