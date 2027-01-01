-- Module: Glass.Ride
-- Purpose: the Ride tab. A search box and one row for each Warlock (name, place, price, Request), the cheapest free one on top;
--   while a ride or a booking is on, that ride instead: the driver, the step, the price and one main button.
-- API: UI.SetSearch; from this module: Match (tools/test_glass.lua); NewRow, DrawRow, ROW, LOW, Tip (Glass.Map: a Warlock looks the same there)
-- From: Wuber's UI/Rider (Cards: the search; Ride, Done: the words of each step)
local _, W = ...
local Mod = W.Module("Glass.Ride", { "Glass.Window", "Glass.Secure", "Glass.Pay", "Glass.Notice" })
local S, Sec, Win, Note = W.Mod("Glass.State"), W.Mod("Glass.Secure"), W.Mod("Glass.Window"), W.Mod("Glass.Notice")
local T, G, UI, ui = W.Theme, W.Glass, W.UI, S.ui
local call, now, money, inCombat = S.call, S.now, S.money, S.inCombat
local RANK, ENDED = S.RANK, S.ENDED
local INNER, BODY = Win.INNER, Win.BODY

---------------------------------------------------------------------------
-- The search
---------------------------------------------------------------------------

local function goesTo(d, place) return S.SamePlace(d.dest, place) or call(W.InZone, d.dest, place) == true end

-- whether a word of the driver's name or service begins with the text (4 letters or more: "tb" is only Thunder Bluff)
local function namedSo(d, text)
	if #text < 4 then return false end
	return (" " .. d.name:lower()):find(" " .. text, 1, true) ~= nil or (" " .. d.service:lower()):find(" " .. text, 1, true) ~= nil
end

-- Mod.Match(list, filter): the drivers a search lists. A place: those who go there, and the ones of that name too while the
-- text could still be a name.
function Mod.Match(list, filter)
	if not filter then return list end
	local out, text = {}, (filter.text or ""):lower()
	local whole = filter.place and W.NormPlace(filter.text) == W.NormPlace(filter.place)
	for _, d in ipairs(list) do
		local ok
		if filter.key then
			ok = d.key == filter.key
		elseif filter.place then
			ok = goesTo(d, filter.place) or (not whole and namedSo(d, text))
		else
			ok = d.dest:lower():find(text, 1, true) or d.service:lower():find(text, 1, true) or d.name:lower():find(text, 1, true)
		end
		if ok then out[#out + 1] = d end
	end
	return out
end

local function search(text, final)
	text = (W.Str(text) or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local old = ui.filter or {}
	if text == "" then
		ui.filter = nil
	elseif not (ui.filter and ui.filter.key and ui.filter.text == text) then
		local place, choices
		if #text >= 2 then place, choices = W.PlaceFromWords(text, true) end
		place = place or (choices and choices[1])
		local name = type(place) == "table" and W.Str(place.name) or nil
		ui.filter = { place = name, text = text }
		if final and name and W.db then W.db.lastDest = name end
	end
	-- the list goes to its top for another search only: the press on Request that leaves the field "searches" the same once more
	local new = ui.filter or {}
	if new.text ~= old.text or new.place ~= old.place or new.key ~= old.key then ui.searched = true end
	UI.Refresh()
end
-- /wride <place>
function UI.SetSearch(text)
	search(text, true)
	return ui.filter
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local ROW, GAP, SEARCH = 58, 6, 44 -- (six rows then end where the page does)
local LOW = 44 -- the low row of the Map tab's list
Mod.ROW, Mod.LOW = ROW, LOW
local VIEW = math.floor((BODY - SEARCH - 8 + GAP) / (ROW + GAP)) * (ROW + GAP) - GAP

-- a driver without a title of their own has their name there
local function titled(d)
	local key = W.Key(d.raw.service)
	return d.service ~= "" and d.service ~= d.who and not (key and (key == d.key or key == W.Key(d.name)))
end

-- Why a driver can't take the player now, in a word or two, and its colour; nil: they can (as W.FreeStanding, which the order and the
-- Cheapest mark go by)
local function reasonOf(d)
	if d.state == "busy" then return W.L["Busy"], "red" end
	if d.state ~= "open" then return W.L["Paused"], "muted" end
	local why, n = W.DriverList.WhyNotFree(d.raw)
	if why == "waiting" then return W.Lf("%d waiting", n), "amber" end
	if why then return W.L["Group full"], "amber" end
	return nil
end

-- What keeps the player from asking them (Sec.requestBlock: the button is dead then), in a word or two
local BLOCK = W.LWords(function() return { here = W.L["You're here"], active = W.L["On a ride"], group = W.L["In a group"], offline = W.L["Offline"] } end)
-- the tag by a driver's name and its colour, or nil: the player can ask them and be taken at once
local function tagOf(d)
	local word = BLOCK[Sec.requestBlock(d.key) or ""]
	if word then return word, "muted" end
	return reasonOf(d)
end

-- what there is to know of a driver, as a tip on owner; lines: said first
function Mod.Tip(owner, d, lines)
	lines = lines or {}
	if titled(d) then lines[#lines + 1] = { d.service, "text" } end
	local level, secs = UI.DangerOf(d)
	local head, body = UI.DangerLine(level, secs, d.short)
	if head then lines[#lines + 1] = { head .. ". " .. body, "red" } end
	if d.state == "busy" and d.onCall then lines[#lines + 1] = W.L["Busy · crew on call: a short extra wait"]
	elseif d.state == "busy" and (d.queue or 0) > 0 then lines[#lines + 1] = W.Lf("Busy · %s waiting", d.queue)
	elseif reasonOf(d) then lines[#lines + 1] = { reasonOf(d) } end
	local block = Sec.requestBlock(d.key)
	if BLOCK[block or ""] then lines[#lines + 1] = Sec.BLOCK_TEXT[block] end
	if d.heard and now() - d.heard > 130 then lines[#lines + 1] = W.Lf("heard %s", W.Ago(now() - d.heard)) end
	T.TipShow(owner, d.who, lines, "ANCHOR_RIGHT")
end
local function rowTip(row) if row.driver then Mod.Tip(row, row.driver) end end

-- low: the Map tab's row, with room for the Cheapest mark beside the name; wide: its width, if not the page's
local STATE = 92 -- the most room of a tag's words
local function newRow(body, low, wide)
	local r = G.Box(body, wide or INNER, low and LOW or ROW)
	r.low, r.wide = low, wide or INNER
	r.name = T.Text(r, "body", "text", "LEFT", "medium")
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 12, -10)
	T.Fit(r.name, 170)
	r.danger = CreateFrame("Frame", nil, r)
	r.danger:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 12, 9)
	r.danger.text = T.Text(r.danger, "caption", "text", "CENTER", "medium")
	r.danger.text:SetPoint("CENTER")
	r.danger.text:SetText(W.L["Danger"])
	r.dangerWide = math.max(40, math.ceil(W.Num(r.danger.text:GetStringWidth()) or 40) + 12)
	r.danger:SetSize(r.dangerWide, 16)
	T.Surface(r.danger, "red", 0.55, 8, true)
	r.place = T.Text(r, "sub", "muted", "LEFT", "regular")
	T.Fit(r.place, 170)
	r.price = T.Text(r, "body", "text", "RIGHT", "bold")
	T.Fit(r.price, 66)
	r.tag = CreateFrame("Frame", nil, r)
	r.tag:SetSize(60, 16)
	r.tag.surface = T.Surface(r.tag, "muted", 0.92, 8, true)
	r.state = T.Text(r.tag, "caption", "onmuted", "CENTER", "bold")
	r.state:SetPoint("CENTER")
	T.Fit(r.state, STATE)
	r.request = G.Button(r, low and 74 or 86, low and 30 or 34, "main", W.L["Request"])
	r.request:SetPoint("RIGHT", r, "RIGHT", low and -8 or -10, 0)
	if low then
		r.cheap = CreateFrame("Frame", nil, r)
		r.cheap:SetSize(60, 16)
		T.Surface(r.cheap, "accent", 0.92, 8, true)
		r.cheap.text = T.Text(r.cheap, "caption", "onaccent", "CENTER", "bold")
		r.cheap.text:SetPoint("CENTER")
		r.cheap.text:SetText(W.L["Cheapest"])
	end
	G.Script(r.request, "OnClick", Sec.RequestClick)
	Sec.HookRequest(r.request)
	r:EnableMouse(true)
	G.Script(r, "OnEnter", rowTip)
	G.Script(r, "OnLeave", T.TipHide)
	return r
end

local function widthOf(fs, most) return math.min(most, math.ceil(W.Num(fs:GetStringWidth()) or most)) end

-- The tag (state, or the Cheapest mark of a low row) stands beside the name; under it, when the name would not be whole beside it.
-- Danger and the place are on the lower line. right: where the button begins, from the right edge
local function lay(r, right, danger, state, colour, cheapest, place)
	cheapest = cheapest and state == nil
	r.price:ClearAllPoints()
	r.price:SetPoint("RIGHT", r, "RIGHT", -right, 0)
	r.state:SetText(state)
	r.tag:SetShown(state ~= nil)
	if state then
		r.tag.surface:SetColor(colour, 0.92)
		T.Colour(r.state, colour == "muted" and "onmuted" or "ink")
	end
	if r.cheap then r.cheap:SetShown(cheapest) end
	local mark = state and r.tag or cheapest and r.cheap or nil
	local wide = mark and widthOf(mark == r.tag and r.state or r.cheap.text, STATE) + 14 or 0
	if mark then mark:SetWidth(wide) end

	local room = r.wide - right - widthOf(r.price, 66) - 8 - 12
	T.Fit(r.name, room)
	local named = widthOf(r.name, room)
	local under = mark ~= nil and named + 8 + wide > room
	local two = not r.low or danger or place or under -- (two lines)
	r.name:ClearAllPoints()
	if r.low then r.name:SetPoint("LEFT", r, "LEFT", 12, two and 9 or 0)
	else r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 12, -10) end

	local x, low = 12, r.low and 5 or 9
	r.danger:SetShown(danger)
	r.danger:ClearAllPoints()
	r.danger:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", x, low)
	if danger then x = x + r.dangerWide + 6 end
	if mark then
		mark:ClearAllPoints()
		if under then
			mark:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", x, low)
			x = x + wide + 6
		elseif r.low then mark:SetPoint("LEFT", r, "LEFT", 12 + named + 8, two and 9 or 0)
		else mark:SetPoint("TOPLEFT", r, "TOPLEFT", 12 + named + 8, -10) end
	end
	r.place:SetShown(place)
	r.place:ClearAllPoints()
	r.place:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", x, low + 1)
	local left = 12 + room - x
	if place and left < 60 then -- (a full lower line: the price makes way for it)
		left = r.wide - right - x
		r.price:SetPoint("RIGHT", r, "RIGHT", -right, 9)
	end
	T.Fit(r.place, math.max(20, left))

	r.surface:SetColor(cheapest and "accent" or "veil", cheapest and 0.16 or 0.06)
	r.surface.rim:SetColor(cheapest and "accent" or "veil", cheapest and 1 or 0.22)
end

-- dim: nobody can have that price now
local function drawPrice(r, copper, words, dim)
	r.price:SetText(words or money(copper))
	T.Colour(r.price, copper <= 0 and "accent" or "text", dim and 0.6 or 1)
end

-- cheapest, place: a low row only (whether it is marked so, whether it tells the place)
local function drawDriver(r, d, cheapest, place)
	r.driver = d
	r.name:SetText(d.who)
	r.place:SetText(W.PlaceLabel(d.dest))
	local state, colour = tagOf(d)
	drawPrice(r, Sec.FareOf(d), nil, state ~= nil)
	lay(r, r.low and 90 or 104, UI.DangerOf(d) > 0, state, colour, cheapest == true, not r.low or place == true)
	Sec.DrawRequest(r.request, d)
	r.request:SetActive(Sec.requestBlock(d.key) == nil)
end
Mod.NewRow, Mod.DrawRow = newRow, drawDriver

-- the searched place itself, when more than one driver goes there: the cheapest is asked, then the next one
local function drawPlace(r, place, plan)
	r.driver = nil
	r.name:SetText(W.PlaceLabel(place))
	r.place:SetText(W.Plural(#plan.drivers, "%d driver", "%d drivers"))
	local low, high
	for _, x in ipairs(plan.drivers) do
		local d = UI.Driver(x.key)
		local fare = d and Sec.FareOf(d)
		if fare then low, high = math.min(low or fare, fare), math.max(high or fare, fare) end
	end
	low, high = low or 0, high or 0
	drawPrice(r, high, low < high and money(low) .. " - " .. money(high) or nil)
	lay(r, 104, false, nil, nil, false, true)
	Sec.DrawPlace(r.request, place, high) -- (a click agrees to the highest price it says, never to more)
	r.request:SetActive(true)
end

local function buildList(body)
	local f = CreateFrame("Frame", nil, body)
	f:SetAllPoints(body)
	f.search = G.Field(f, INNER, SEARCH, {
		hint = W.L["Where to?"], max = 40,
		onChange = function(text) search(text) end,
		onDone = function(text) search(text, true) end,
	})
	f.search:SetPoint("TOPLEFT")
	f.scroll, f.body = G.Scroll(f, INNER, VIEW, ROW + GAP, function()
		ui.hotRequest = nil -- (another row is under the pointer now, and this one may be out of sight; also when a fight ends)
		UI.SyncSecure()
	end)
	f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(SEARCH + 8))
	f.empty = T.Text(f, "body", "muted", "CENTER", "regular")
	f.empty:SetPoint("TOP", f, "TOP", 0, -140)
	f.empty:SetWidth(INNER - 40)
	f.empty:SetWordWrap(true)
	f.ping = G.Button(f, 170, 34, "plain", W.L["Ping drivers"], Win.AskDrivers)
	f.ping:SetPoint("TOP", f.empty, "BOTTOM", 0, -14)
	f.rows = {}
	return f
end

local function drawList(f)
	if not f.search.edit:HasFocus() then f.search:Set(ui.filter and ui.filter.text or "") end
	if ui.searched then
		f.scroll.Top()
		ui.hotRequest = nil -- (its row may be out of sight now: the secure button leaves it after this drawing, or stays away when a fight ends)
		ui.searched = nil
	end
	local all = UI.Drivers()
	ui.listEmpty = #all == 0
	local list = Mod.Match(all, ui.filter)
	local place = ui.filter and ui.filter.place
	local n = 0
	local function row()
		n = n + 1
		local r = f.rows[n]
		if not r then
			r = newRow(f.body)
			f.rows[n] = r
			r:SetPoint("TOPLEFT", f.body, "TOPLEFT", 0, -(n - 1) * (ROW + GAP))
		end
		r:Show()
		return r
	end
	if place then
		local why, plan = Sec.placeBlock(place)
		if not why and #plan.drivers > 1 then drawPlace(row(), place, plan) end
	end
	for _, d in ipairs(list) do drawDriver(row(), d) end
	for i = n + 1, #f.rows do f.rows[i]:Hide() end
	f.scroll:SetContent(math.max(1, n) * (ROW + GAP) - GAP)
	f.empty:SetShown(n == 0)
	f.ping:SetShown(n == 0)
	if n == 0 then
		f.empty:SetText(#all == 0 and W.L["No drivers online"] or (place and W.Lf("No drivers to %s right now", W.PlaceLabel(place)))
			or W.L["No drivers match that"])
	end
end

---------------------------------------------------------------------------
-- The ride under way
---------------------------------------------------------------------------

local REQUEST_WAIT, CHAT_WAIT, HOLD = 40, 120, 0.6
local REASON = W.LWords(function() return {
	busy = W.L["They're busy with another ride."], full = W.L["Their group is full right now."],
	closed = W.L["They've just closed for now."], unreached = W.L["They can't be reached from here right now."],
	blocked = W.L["They can't take your request."], price = W.L["Their price has just changed."],
	helper = W.L["Leave their group first, then ask for a ride."], crew = W.L["You're on their crew, so they can't take you as a rider."],
	hold = W.L["Try again a little later."], invite = W.L["Their group invite wasn't accepted. Ask again, then accept the invite."],
} end)

-- what the summon itself is doing, as the driver's Wride tells it (Net.Portal)
local function ritualText(rv)
	local g = rv.raw.ritual
	if type(g) ~= "table" then return nil end
	local phase = g.phase
	if phase == "q" or phase == "w" then return W.L["In the queue"]
	elseif phase == "t" then return W.Lf("%s is getting ready", W.Str(g.caster) and W.ShowName(g.caster, "driver") or rv.short)
	elseif phase == "c" then return W.L["Opening rift..."]
	elseif phase == "h" then return W.Lf("Opening rift... %s/%s clickers tapped", W.Num(g.tapped) or 0, W.Num(g.need) or 2)
	elseif phase == "s" then return (rv.unheard and not rv.portalUp) and W.L["The driver's summon is finishing..."] or W.L["Summon sent - accept it!"]
	elseif phase == "f" then return W.L["The rift closed - trying again"] end
	return nil
end

-- the game's own invite box is up and it is the driver's
local function inviteWaits(rv)
	if W.Plain(rv.raw.autoAccepted) == true and S.InGroup() then return false end
	if Note.OtherInvite(rv, true) then return false end
	if type(StaticPopup_FindVisible) ~= "function" then return true end
	return call(StaticPopup_FindVisible, "PARTY_INVITE") ~= nil
end

-- the step: its title, a line under it, whether a countdown runs
local function stepOf(rv)
	local who, place, st = rv.short, W.PlaceLabel(rv.dest), rv.state
	if st == "invited" and (rv.raw.otherInvite and not rv.raw.inviter or rv.raw.otherGroup) then st = "accepted" end
	if rv.portalUp then
		if W.Plain(rv.raw.summonNoName) == true then return W.L["The portal is up"], W.Lf("%s is summoning you to %s", rv.summoner or who, place) end
		return W.L["The portal is up"], W.Lf("Ready to teleport to %s", place)
	elseif st == "requesting" then
		local left = rv.at and math.ceil(rv.at + (rv.raw.noAddon and CHAT_WAIT or REQUEST_WAIT) - now()) or 0
		return W.L["Finding your driver"], W.Lf("Waiting for %s to accept...", who) .. (left > 0 and ("  " .. left .. " s") or ""), left > 0
	elseif st == "accepted" then
		local eta = rv.etaAt and math.max(0, math.ceil(rv.etaAt - now())) or rv.eta or 0
		return W.Lf("%s accepted", who), eta > 0 and W.Lf("A group invite is on its way in about %s s.", eta) or W.L["A group invite is on its way shortly."], eta > 0
	elseif st == "invited" then
		return W.Lf("%s invited you", who), W.L["Join the group to be summoned."]
	elseif st == "ingroup" then
		return W.L["You're in the group"], rv.summonFailed and W.L["Summon didn't go through, the driver is trying again"] or ritualText(rv) or W.L["Accept the portal when it pops up."]
	elseif st == "portal" or (st == "summoning" and W.Plain(rv.raw.tookBox) == true) then -- (accepted: on the way there)
		return W.L["Your summon is under way"], W.Lf("Summon to %s", place)
	elseif st == "summoning" then
		return W.L["Your summon is under way"], rv.finishing and W.L["The driver's summon is finishing..."] or ritualText(rv) or W.Lf("Your portal to %s is coming.", place)
	elseif st == "arrived" or st == "paying" then
		local due = UI.PayTotal(rv)
		if due <= 0 then return W.L["You've arrived"], UI.RaincheckLine(rv) or W.L["Nothing to pay"] end
		local title = st == "paying" and W.L["Time to pay"] or W.L["You've arrived"]
		if UI.TradeOpen() then return title, W.FareSteps(due) end
		return title, (UI.RaincheckLine(rv) and UI.RaincheckLine(rv) .. ". " or "") .. W.Lf("%s opens a trade. Put %s in and accept.", rv.payto or who, money(due))
	elseif st == "done" then
		if rv.raw.unpaid then return W.L["Ride ended"], W.L["Drivers can block riders who don't pay."] end
		return W.L["You've arrived"], rv.rated and W.L["Thanks for rating"] or W.Lf("Welcome to %s.", place)
	elseif st == "declined" then
		return W.Lf("%s can't take this ride", who), REASON[rv.raw.reason or ""] or W.L["Nothing to pay. Pick another driver when you're ready."]
	elseif st == "timeout" then
		return W.Lf("No answer from %s", who), W.L["Nothing to pay. Pick another driver when you're ready."]
	elseif st == "cancelled" then
		return W.L["Ride cancelled"], REASON[rv.raw.reason or ""] or ""
	end
	return W.L["The ride didn't work out"], REASON[rv.raw.reason or ""] or W.L["Nothing to pay. Pick another driver when you're ready."]
end

-- a warning that matters more than the step
local function warningOf(rv)
	if not S.RideActive(rv) then return nil end
	local raw = rv.raw
	if UI.TradeOpen() then
		local ok, partner = UI.TradePartnerOK(rv)
		if ok == false then return W.Lf("%s isn't your driver", W.ShowName(partner, "rider")) .. ". " .. W.Lf("Don't pay this trade: pay %s.", rv.payto or rv.short) end
	end
	if rv.portalUp and call(W.SummonerMapOK, raw) == false then
		return W.Lf("Not %s - check before accepting", W.PlaceLabel(rv.dest))
	end
	local other = Note.OtherInvite(rv)
	if other then
		local head, line = Note.OtherInviteWords(rv, other)
		return head .. ". " .. line
	end
	local grouped = Note.OtherGroupLine(rv)
	if grouped then return grouped end
	if rv.rank < RANK.arrived then
		local d = W.drivers and W.drivers[rv.driverKey or "?"]
		local level, secs = UI.DangerOf(d)
		local head, body = UI.DangerLine(level, secs, rv.short)
		if head then return head .. ". " .. body end
	end
	return nil
end

local function dismiss()
	local rv, bs = S.RideView(), S.BookingState()
	if rv then ui.dismissed[rv.id] = true end
	if bs then ui.dismissedBooking = bs.list end
	if rv and ENDED[rv.state] then call(W.ClearRide) end
	UI.Refresh()
end

local function pay()
	local ok, line = call(W.PayFare)
	if ok then
		local due = UI.PayTotal(S.RideView())
		UI.Toast(due > 0 and W.FareSteps(due) or W.Str(line), "info")
	else
		UI.Toast(W.Str(line) or W.L["Put the fare in the trade window and click Trade"], "warn")
	end
end
local function accept(what)
	if what == "summon" and inCombat() then UI.Toast(W.L["Leave combat first"], "warn") return end
	local ok, line = call(what == "summon" and W.AcceptSummon or W.AcceptInvite)
	if not ok then UI.Toast(W.Str(line) or (what == "summon" and W.L["Click Accept on the summon window"] or W.L["Click Accept on the invite window"]), "warn") end
	UI.Refresh()
end

-- the buttons of this step: { label, run, style } for the main one and the small one under it. run "cancel" is the secure one.
local function buttonsOf(rv, bs)
	local cancel = { W.L["Cancel request"], "cancel", "danger" }
	if not rv then
		if bs.active then return cancel end
		return { W.L["Try another driver"], dismiss, "main" }
	end
	if rv.state == "done" then return { W.L["Done"], dismiss, "main" } end
	if ENDED[rv.state] then
		local ask = type(W.Raincheck) == "table" and call(W.Raincheck.CanAsk, rv.id) == true and { W.L["Ask for a raincheck"], function()
			if call(W.Raincheck.Ask, rv.id) then UI.Toast(W.Lf("Asked %s for a raincheck", rv.short), "info")
			else UI.Toast(W.L["Couldn't ask right now"], "warn") end
			UI.Refresh()
		end, "plain" } or nil
		return { W.L["Try another driver"], dismiss, "main" }, ask
	end
	if rv.rank >= RANK.arrived then
		local due = UI.PayTotal(rv)
		local finish = { W.L["End ride"], function() call(W.EndRide, "rider") UI.Refresh() end, "plain" }
		if due <= 0 then
			finish[3] = "main"
			return finish
		end
		return { W.Lf("Pay %s", money(due)), pay, "main" }, finish
	end
	if rv.rank > RANK.requesting then cancel[1] = W.L["Cancel ride"] end
	if rv.portalUp then return { W.L["Accept summon"], function() accept("summon") end, "main" }, cancel end
	if S.InGroup() and rv.rank < RANK.ingroup and not S.InGroupWith(rv.driverKey) then
		return { W.L["Leave group"], function() call(W.LeaveGroup) UI.Refresh() end, "main" }, cancel
	end
	if rv.state == "invited" and inviteWaits(rv) then return { W.L["Accept invite"], function() accept("invite") end, "main" }, cancel end
	return cancel
end

local function buildActive(body)
	local f = CreateFrame("Frame", nil, body)
	f:SetAllPoints(body)
	local card = G.Box(f, INNER, 64)
	card:SetPoint("TOPLEFT")
	f.driver = T.Text(card, "heading", "text", "LEFT", "medium")
	f.driver:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -12)
	T.Fit(f.driver, 220)
	f.place = T.Text(card, "sub", "muted", "LEFT", "regular")
	f.place:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 14, 12)
	T.Fit(f.place, 220)
	f.price = T.Text(card, "heading", "text", "RIGHT", "bold")
	f.price:SetPoint("RIGHT", card, "RIGHT", -14, 0)
	T.Fit(f.price, 92)

	f.title = T.Text(f, "display", "text", "CENTER", "bold")
	f.title:SetPoint("TOP", f, "TOP", 0, -112)
	T.Fit(f.title, INNER, 14)
	f.line = T.Text(f, "body", "muted", "CENTER", "regular")
	f.line:SetPoint("TOP", f.title, "BOTTOM", 0, -10)
	f.line:SetWidth(INNER - 16)
	f.line:SetWordWrap(true)
	f.warn = T.Text(f, "body", "amber", "CENTER", "medium")
	f.warn:SetPoint("TOP", f.line, "BOTTOM", 0, -14)
	f.warn:SetWidth(INNER - 16)
	f.warn:SetWordWrap(true)

	-- a row of small choices over the buttons: the tip while paying, the stars when it is over
	f.choices = {}
	for i = 1, 5 do
		local b = G.Button(f, 60, 32, "plain", "", function(self) self.pick() end)
		b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", (i - 1) * 73, 104)
		f.choices[i] = b
	end

	f.main = G.Button(f, INNER, 46, "main", "")
	f.main:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 42)
	f.mainAt = 42
	f.small = G.Button(f, INNER, 34, "plain", "")
	f.small:SetPoint("BOTTOMLEFT")
	for _, b in ipairs({ f.main, f.small }) do
		G.Script(b, "OnClick", function(self)
			-- a button whose job changed a moment ago: this click was meant for the old one
			if now() - (self.since or 0) < HOLD then return end
			W.Sound("click")
			if self.run == "cancel" then Sec.DoCancel(false) else self.run() end
		end)
	end
	return f
end

local function setButton(b, spec)
	b:SetShown(spec ~= nil)
	if not spec then b.job = nil return end
	if b.job ~= spec[1] then b.job, b.since = spec[1], now() end
	b.run = spec[2]
	b:SetStyle(spec[3])
	b:SetLabel(spec[1])
	if b.run == "cancel" then ui.cancelButton = b end
end

-- the main button sits at the bottom, or over the small one when there is one
local function placeMain(f, y)
	if f.mainAt == y then return end
	f.mainAt = y
	f.main:ClearAllPoints()
	f.main:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, y)
	f.main.since = now() -- (it moved under the pointer: a click right now was meant for what was there before)
end

local function choices(f, list)
	for i, b in ipairs(f.choices) do
		local c = list and list[i]
		b:SetShown(c ~= nil)
		if c then
			b.pick = c[2]
			b:SetLabel(c[1])
			b:SetStyle(c[3] and "main" or "plain")
		end
	end
end

local function drawActive(f, rv, bs)
	local title, line, counts
	if rv then
		title, line, counts = stepOf(rv)
		f.driver:SetText(rv.short)
		f.place:SetText(W.PlaceLabel(rv.dest))
		f.price:SetText(rv.price and money(UI.PayTotal(rv)) or "")
	else
		f.driver:SetText(W.PlaceLabel(bs.place))
		f.place:SetText("")
		f.price:SetText("")
		if bs.active then title, line = W.L["Finding your driver"], W.L["Searching..."]
		else title, line = W.L["The ride didn't work out"], W.L["No open driver under your price limit"] end
	end
	f.title:SetText(title)
	f.line:SetText(line)
	local warn = rv and warningOf(rv) or nil
	f.warn:SetShown(warn ~= nil)
	f.warn:SetText(warn)

	ui.cancelButton = nil
	local main, small = buttonsOf(rv, bs)
	setButton(f.main, main)
	setButton(f.small, small)
	placeMain(f, small and 42 or 0)

	local list
	if rv and (rv.state == "arrived" or rv.state == "paying") and (rv.price or 0) > 0 then
		list = {}
		for i, pct in ipairs(UI.TIPS) do
			list[i] = { pct == 0 and W.L["No tip"] or ("+" .. pct .. "%"), function() UI.SetTipPct(pct) end, UI.TipPct() == pct }
		end
	elseif rv and rv.state == "done" and not rv.rated and not rv.raw.unpaid and not rv.raw.crewRide and rv.raw.paid then
		list = {}
		for i = 1, 5 do list[i] = { W.Plural(i, "%d star", "%d stars"), function() if call(W.Rate, i) then UI.Toast(W.L["Thanks for rating"], "info") end UI.Refresh() end } end
	end
	choices(f, list)
	return counts
end

---------------------------------------------------------------------------
-- The tab
---------------------------------------------------------------------------

-- the ride or booking to show, or nil: the list
local function current()
	local rv, bs = S.RideView(), S.BookingState()
	if rv and (ui.dismissed[rv.id] or ui.peek == rv.id) then
		if not (bs and bs.active) then return nil end
		rv = nil
	end
	if rv and ENDED[rv.state] and rv.state ~= "done" and bs and bs.active then rv = nil end -- (the booking asks the next one)
	if rv then return rv, bs end
	if bs and ui.peek == nil and (bs.active or (bs.status == "nobody" and W.Str(bs.place) and ui.dismissedBooking ~= bs.list)) then return nil, bs end
	return nil
end

Win.Page("Ride", function(body)
	local list, active = buildList(body), buildActive(body)
	return {
		list = list, active = active,
		Wheel = function(delta) if list:IsShown() then list.scroll.Wheel(delta) end end,
		Draw = function()
			local rv, bs = current()
			local on = rv ~= nil or bs ~= nil
			list:SetShown(not on)
			active:SetShown(on)
			if on then return drawActive(active, rv, bs) end
			ui.cancelButton = nil
			drawList(list)
			return false
		end,
	}
end)
