-- Module: Glass.Drive
-- Purpose: the Drive tab (Warlocks and their crews). Open or closed, place, price, the advert, the riders, the big summon button;
--   behind "Crew": who clicks the portal, who summons, and raid summons. A crew's or raid's offer is answered here.
local _, W = ...
local Mod = W.Module("Glass.Drive", { "Glass.Driver" })
local Win, S = W.Mod("Glass.Window"), W.Mod("Glass.State")
local T, G, UI, D, DR = W.Theme, W.Glass, W.UI, W.Driver, W.Drive
local ui, call, money, inCombat, N, dr = S.ui, S.call, S.money, S.inCombat, W.Num, D.dr
local INNER, BODY = Win.INNER, Win.BODY
local SLOT, ROW, GAP, LIST_Y = 92, 44, 6, 164
local ROWS = math.floor((BODY - LIST_Y - SLOT - 10) / (ROW + GAP))

local function driver(n) return W.ShowName(W.Str(n) or "?", "driver", "full") end
local function rider(n) return W.ShowName(W.Str(n) or "?", "rider") end
local function firstOffer()
	local _, p = next(DR.pendingOffers or {})
	return p
end

---------------------------------------------------------------------------
-- The crew
---------------------------------------------------------------------------

local WHY = W.LWords(function() return {
	badname = W.L["That isn't a player's name. Type the name as the game shows it (each part 2 to 12 letters), with -Realm for another realm."],
	member = W.L["Only your crew's captain can add people"], name = W.L["Type a name first"],
} end)

-- a crew offer to this player (they answer Yes in their own Wride)
function Mod.Offer(name)
	name = (W.Str(name) or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local ok, why = call(DR.OfferCrew, name)
	if ok then
		W.Char().wizard = true
	else
		UI.Toast(WHY[why or ""] or W.Lf("Nobody called %s is online, so that crew offer is gone.", rider(name)), "warn")
	end
	UI.Refresh()
	return ok == true
end

-- someone without the addon joins at once: a Warlock of the group summons, anyone else clicks
function Mod.AddAnyway(name)
	local key, role = W.Key(name), "H"
	for _, m in ipairs(dr("RaidWarlocks") or {}) do if m.key == key then role = "L" end end
	if dr("AddPlainHelper", name, role) then W.Char().wizard = true end
	UI.Refresh()
end

local function crewRows()
	local rows, seen = {}, {}
	local captain = dr("IsCaptain") ~= false
	local function add(key, r)
		if seen[key] then return end
		seen[key] = true
		rows[#rows + 1] = r
	end
	if captain and W.Clickers then
		for _, o in ipairs(call(W.Clickers.Offers) or {}) do
			if not dr("CrewEntry", o.key) then
				add(o.key, { name = rider(o.name), text = W.L["Clicks the portal"], colour = "accent", label = W.L["Add"], run = function()
					if Mod.Offer(o.name) then call(W.Clickers.DropOffer, o.key) end
				end })
			end
		end
	end
	local summons = {}
	for _, k in ipairs(dr("Summoners") or {}) do summons[k] = true end
	for _, m in ipairs(dr("Crew") or {}) do
		local casts = m.role == "lock" and (summons[m.key] or next(summons) == nil)
		local r = { name = driver(m.name), text = casts and W.L["Summons"] or W.L["Clicks the portal"], colour = "muted" }
		if not m.me and not m.here then r.text, r.colour = W.L["not in your group"], "amber" end
		if captain and not m.me then
			r.drop = function() dr("RemoveCrew", m.name) UI.Refresh() end
			if m.role == "lock" then
				r.label = summons[m.key] and W.L["Stop"] or W.L["Summons"]
				r.run = function() dr(summons[m.key] and "RemoveSummoner" or "AddSummoner", m.name) UI.Refresh() end
			end
		end
		add(m.key, r)
	end
	for key, o in pairs(DR.offers or {}) do
		if o.state == "waiting" or o.state == "no" or o.state == "noapp" then
			local r = { name = rider(o.name), text = o.state == "no" and W.Lf("%s said no", rider(o.name)) or o.state == "noapp" and W.L["no answer"]
				or W.Lf("Waiting for %s to tap Yes", rider(o.name)), colour = o.state == "waiting" and "muted" or "red" }
			if o.state == "noapp" then r.label, r.run = W.L["Add anyway"], function() Mod.AddAnyway(o.name) end
			elseif o.state == "no" then r.label, r.run = W.L["Ask again"], function() Mod.Offer(o.name) end end
			r.drop = function() DR.offers[key] = nil UI.Refresh() end
			add(key, r)
		end
	end
	-- raid summons: every Warlock of the raid can be picked
	if D.Raid() and captain then
		for _, m in ipairs(dr("RaidWarlocks") or {}) do
			add(m.key, { name = driver(m.name), text = W.L["Warlock"], colour = "muted", label = m.picked and W.L["Stop"] or W.L["Summons"],
				run = function() dr("RaidPick", m.name, not m.picked) UI.Refresh() end })
		end
	elseif captain and W.Clickers then
		for _, a in ipairs(call(W.Clickers.AvailList) or {}) do
			add(a.key, { name = rider(a.name), text = W.Str(a.place) or "", colour = "muted", label = W.L["Add"], run = function() Mod.Offer(a.name) end })
		end
	end
	return rows
end

---------------------------------------------------------------------------
-- The riders
---------------------------------------------------------------------------

local keptBack = {} -- ride id -> true: the raincheck that was asked for is not given
local function riderRows()
	local rows = {}
	if D.Raid() then
		for _, c in ipairs(dr("RaidQueue") or {}) do
			rows[#rows + 1] = { name = rider(c.name), colour = c.state == "queued" and "muted" or "accent",
				text = c.state == "waiting" and W.L["has the summon window"] or c.state == "summoning" and W.Lf("summoning (%s)", W.Str(dr("WhoShown", c.claimedBy)) or "?")
					or W.L["in the queue"],
				label = c.state == "queued" and W.L["Next"] or nil, run = function() dr("RaidTop", c.name) UI.Refresh() end,
				drop = function() dr("RaidDrop", c.name, "hand") UI.Refresh() end }
		end
		return rows
	end
	for _, c in ipairs(D.Queue()) do
		local text, right, colour = D.Describe(c)
		local label, what = D.RowButton(c)
		local place = W.Str(c.dest)
		rows[#rows + 1] = { name = rider(c.name), text = text .. (right ~= "" and "  " .. right or ""), colour = colour, label = label,
			run = function() D.RowAction(c, what) end, drop = function() D.RowAction(c, "drop") end,
			block = function() D.RowAction(c, "block") end, tip = place and place ~= "" and W.PlaceLabel(place) or nil }
	end
	-- whose paid ride failed and who asks for a raincheck
	for _, e in ipairs(DR.recentPaid or {}) do
		if e.asked and e.ride and not keptBack[e.ride] and dr("RaincheckEligible", e.ride) == true then
			rows[#rows + 1] = { name = rider(e.name), text = W.L["Raincheck"], colour = "amber", label = W.L["Give raincheck"],
				run = function() D.GiveRaincheck(e.ride, e.name) end, drop = function() keptBack[e.ride] = true UI.Refresh() end }
		end
	end
	-- who left without paying: block them, or let it go
	for _, e in ipairs(dr("LeftUnpaidList") or {}) do
		rows[#rows + 1] = { name = rider(e.name), text = W.L["Left after the summon"], colour = "red", label = W.L["Block"],
			run = function() dr("BlockLeftUnpaid", e.key) UI.Refresh() end, drop = function() dr("DismissLeftUnpaid", e.key) UI.Refresh() end }
	end
	for _, e in ipairs(dr("LeftEarlyList") or {}) do
		rows[#rows + 1] = { name = rider(e.name), text = W.L["Left before the summon"], colour = "red", label = W.L["Block"],
			run = function() dr("BlockLeftEarly", e.key) UI.Refresh() end, drop = function() dr("DismissLeftEarly", e.key) UI.Refresh() end }
	end
	return rows
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local function newRow(parent)
	local r = G.Box(parent, INNER, ROW)
	r.name = T.Text(r, "body", "white", "LEFT", "medium")
	r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 12, -6)
	r.text = T.Text(r, "caption", "muted", "LEFT", "regular")
	r.text:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 12, 7)
	r.drop = G.Button(r, 26, 28, "plain", "\195\151", function() r.data.drop() end)
	r.drop:SetPoint("RIGHT", r, "RIGHT", -8, 0)
	r.act = G.Button(r, 104, 28, "plain", "", function() r.data.run() end)
	r:EnableMouse(true)
	G.Script(r, "OnEnter", function()
		local d = r.data
		if not d or not (d.tip or d.block) then return end
		T.TipShow(r, d.name, { d.tip and { d.tip, "white" } or nil, d.block and "Shift + " .. (W.Str(KEY_BUTTON2) or "Right Mouse Button") .. ": " .. W.L["Block"] or nil }, "ANCHOR_RIGHT")
	end)
	G.Script(r, "OnLeave", T.TipHide)
	G.Script(r, "OnMouseUp", function(_, button)
		if button == "RightButton" and IsShiftKeyDown() and r.data and r.data.block then r.data.block() end
	end)
	return r
end

local function drawRow(r, d)
	r.data = d
	r.name:SetText(d.name)
	r.text:SetText(d.text)
	r.text:SetTextColor(T.RGB(d.colour or "muted"))
	r.drop:SetShown(d.drop ~= nil)
	r.act:SetShown(d.label ~= nil)
	if d.label then
		r.act:SetLabel(d.label)
		r.act:ClearAllPoints()
		r.act:SetPoint("RIGHT", r, "RIGHT", d.drop and -40 or -8, 0)
	end
	local room = INNER - 24 - (d.drop and 34 or 0) - (d.label and 110 or 0)
	T.Fit(r.name, room)
	T.Fit(r.text, room)
end

local function advertPaused() return inCombat() and W.L["In combat"] or nil end

local function build(body)
	local f = CreateFrame("Frame", nil, body)
	f:SetAllPoints(body)
	D.page = f
	f.state = T.Text(f, "heading", "white", "LEFT", "bold")
	f.state:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -7)
	f.crew = G.Button(f, 116, 28, "plain", "", function() ui.driveCrew = not ui.driveCrew or nil UI.Refresh() end)
	f.crew:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
	T.Fit(f.state, INNER - 126)

	-- place and price
	local sell = CreateFrame("Frame", nil, f)
	sell:SetSize(INNER, 80)
	sell:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -36)
	f.sell = sell
	f.place = G.Field(sell, 222, 36, { hint = W.L["Where I stand"], max = 32,
		get = function() return W.Str(DR.char().dest) or "" end,
		onDone = function(text)
			text = text:gsub("^%s+", ""):gsub("%s+$", "")
			if text == (DR.char().dest or "") then return end
			local place = text ~= "" and W.PlaceFromWords(text, true) or nil
			dr("SetDest", type(place) == "table" and W.Str(place.name) or text)
		end })
	f.place:SetPoint("TOPLEFT")
	f.price = G.Field(sell, INNER - 230, 36, { hint = W.L["Price"], max = 12,
		get = function() return D.Price() > 0 and money(D.Price()) or "0" end,
		onDone = function(text)
			local copper = W.ParseMoney(text)
			if copper and copper ~= D.Price() then dr("SetPrice", copper) end
			UI.Refresh()
		end })
	f.price:SetPoint("TOPRIGHT")
	T.Tip(f.place, W.L["Price and place"], function() return W.PlaceLabel(D.Dest()) end)

	-- open, pause, advert
	f.open = G.Button(sell, 132, 36, "main", "", function() D.SetOnline(not D.IsOpen()) end)
	f.open:SetPoint("BOTTOMLEFT")
	f.pause = G.Button(sell, 84, 36, "plain", "", function() D.SetPaused(not D.IsPaused()) end)
	f.pause:SetPoint("LEFT", f.open, "RIGHT", 6, 0)
	f.advert = G.Button(sell, INNER - 228, 36, "plain", "", function()
		-- (when an advert can go the secure button lies over this one and takes the click)
		if inCombat() then UI.Toast(W.L["Not in combat"], "warn") return end
		local plan, why, wait = D.AdvertPlan()
		if not plan then UI.Toast(D.AdvertWhy(why, wait), "warn") end
	end)
	f.advert:SetPoint("LEFT", f.pause, "RIGHT", 6, 0)

	-- crew page: a name to add, the crew's own buttons
	local crew = CreateFrame("Frame", nil, f)
	crew:SetSize(INNER, 80)
	crew:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -36)
	f.crewTop = crew
	f.add = G.Field(crew, INNER - 100, 36, { hint = W.L["Name or Name-Realm"], max = 48 })
	f.add:SetPoint("TOPLEFT")
	local function offer()
		if Mod.Offer(f.add.edit:GetText()) then f.add:Set("") end
	end
	G.Script(f.add.edit, "OnEnterPressed", offer)
	f.addBtn = G.Button(crew, 92, 36, "plain", W.L["Add"], offer)
	f.addBtn:SetPoint("TOPRIGHT")
	local third = (INNER - 12) / 3
	f.invite = G.Button(crew, third, 36, "plain", W.L["Invite my crew"], function() dr("InviteMissingCrew") end)
	f.invite:SetPoint("BOTTOMLEFT")
	f.ask = G.Button(crew, third, 36, "plain", W.L["Ask for clickers"], function()
		if call(W.Clickers.Asking) then call(W.Clickers.Ask, false) else call(W.Clickers.Ask, true) end
		UI.Refresh()
	end)
	f.ask:SetPoint("LEFT", f.invite, "RIGHT", 6, 0)
	f.mode = G.Button(crew, third, 36, "plain", W.L["Raid summons"], function()
		dr("SetMode", D.Raid() and "sell" or "raid")
		UI.Refresh()
	end)
	f.mode:SetPoint("LEFT", f.ask, "RIGHT", 6, 0)
	f.leave = G.Button(crew, INNER, 36, "danger", W.L["Leave this crew"], function() dr("LeaveCrew") UI.Refresh() end)
	f.leave:SetPoint("BOTTOMLEFT")

	-- one line: a crew's offer, or what is still missing, with its button
	f.note = T.Text(f, "sub", "amber", "LEFT", "regular")
	f.note:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -121)
	f.note:SetHeight(34)
	f.note:SetWordWrap(true)
	f.no = G.Button(f, 92, 28, "plain", W.L["No thanks"], function() f.no.run() end)
	f.no:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -124)
	f.fix = G.Button(f, 110, 28, "plain", "", function() f.fix.run() UI.Refresh() end)

	f.scroll, f.list = G.Scroll(f, INNER, ROWS * (ROW + GAP), ROW + GAP)
	f.scroll:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -LIST_Y)
	f.empty = T.Text(f, "body", "muted", "CENTER", "regular")
	f.empty:SetPoint("TOP", f, "TOP", 0, -LIST_Y - 40)
	T.Fit(f.empty, INNER)
	f.rows = {}

	-- the big secure button docks here (Drive.Button)
	f.slot = CreateFrame("Frame", nil, f)
	f.slot:SetPoint("BOTTOMLEFT")
	f.slot:SetSize(INNER, SLOT)
	T.Surface(f.slot, "white", 0.06, 16)
	return f
end

local function drawNote(f)
	local p = firstOffer()
	local text, label, run
	f.no:Hide()
	if p then
		text = p.service == "raid" and W.Lf("Summon for %s's raid?", driver(p.name)) or W.Lf("Join %s's summoning crew?", driver(p.name))
		label, run = W.L["Yes"], function() dr("AnswerOffer", p.name, true) end
		f.no.run = function() dr("AnswerOffer", p.name, false) UI.Refresh() end
		f.no:Show()
	elseif D.Provider() then
		text = W.L["Another addon drives for you right now"]
	elseif dr("AutoPauseLine") then
		text = dr("AutoPauseLine")
	else
		for _, r in ipairs(dr("Readiness") or {}) do
			if r.ok == false then
				text = r.text
				local fix = r.fix
				if type(fix) == "table" then label, run = fix[1] or fix.label, fix[2] or fix.run end
				break
			end
		end
	end
	if ui.driveCrew and not p then label = nil end -- (its buttons are on this page already)
	f.note:SetText(text)
	f.fix:SetShown(label ~= nil)
	f.fix.run = run
	local room = INNER
	if label then
		f.fix:SetLabel(label)
		f.fix:ClearAllPoints()
		f.fix:SetPoint("TOPRIGHT", f, "TOPRIGHT", p and -98 or 0, -124)
		room = room - 118 - (p and 98 or 0)
	end
	f.note:SetWidth(room)
end

local function draw(f)
	local open, paused, raid, role = D.IsOpen(), D.IsPaused(), D.Raid(), D.Role()
	local captain, crewOn = dr("IsCaptain") ~= false, ui.driveCrew == true
	local rows = crewOn and crewRows() or riderRows()

	f.state:SetText(crewOn and W.L["Your crew"] or raid and W.L["Raid summons"] or not open and W.L["Closed"] or paused and W.L["Paused"]
		or dr("LastRide") and W.L["Last ride"] or W.L["Open"])
	f.state:SetTextColor(T.RGB(crewOn and "white" or not open and "muted" or paused and "amber" or "accent"))
	f.crew:SetLabel(crewOn and W.L["Back"] or ("%s %d/%d"):format(W.L["Crew"], N(dr("CrewHere")) or 0, DR.CREW_NEED or 3))

	f.sell:SetShown(not crewOn)
	f.crewTop:SetShown(crewOn)
	if crewOn then
		f.add:SetShown(captain)
		f.addBtn:SetShown(captain)
		f.invite:SetShown(captain)
		f.mode:SetShown(captain)
		f.mode:SetLabel(raid and W.L["Sell summons"] or W.L["Raid summons"])
		local asking = W.Clickers and call(W.Clickers.Asking) == true
		f.ask:SetShown(captain)
		f.ask:SetActive(asking or (W.Clickers and call(W.Clickers.CanAsk) == true))
		f.ask:SetLabel(asking and W.L["Stop"] or W.L["Ask for clickers"])
		f.leave:SetShown(not captain)
	else
		if not f.place.edit:HasFocus() then f.place:Set(W.Str(DR.char().dest) or "") end
		f.place.hint:SetText(W.PlaceLabel(D.Dest()))
		if not f.price.edit:HasFocus() then f.price:Set(D.Price() > 0 and money(D.Price()) or "0") end
		f.place:SetShown(captain)
		f.price:SetShown(captain and not raid)
		f.open:SetLabel(open and W.L["Close"] or W.L["Open"])
		f.open:SetStyle(open and "plain" or "main")
		f.open:SetActive(not D.Provider())
		f.pause:SetShown(D.CanPause() and open)
		f.pause:SetLabel(paused and W.L["Resume"] or W.L["Pause"])
		f.advert:SetShown(open and not raid and role == "driver" and captain)
		local plan, why, wait = D.AdvertPlan()
		f.advert:SetLabel(advertPaused() or not plan and why == "wait" and W.Lf("Advert %dm", math.max(1, math.ceil((N(wait) or 60) / 60))) or W.L["Advertise"])
		f.advert:SetActive(plan ~= nil and not inCombat())
	end
	drawNote(f)

	if f.wasCrew ~= crewOn then f.wasCrew = crewOn f.scroll.Top() end
	for i, d in ipairs(rows) do
		local r = f.rows[i]
		if not r then
			r = newRow(f.list)
			f.rows[i] = r
			r:SetPoint("TOPLEFT", f.list, "TOPLEFT", 0, -(i - 1) * (ROW + GAP))
		end
		drawRow(r, d)
		r:Show()
	end
	for i = #rows + 1, #f.rows do f.rows[i]:Hide() end
	f.scroll:SetContent(math.max(1, #rows) * (ROW + GAP))
	f.empty:SetShown(#rows == 0)
	f.empty:SetText(open and W.L["Waiting for riders"] or W.L["Nobody waiting"])
	D.SyncDock()
	-- the seconds in the rows, and the minutes until the next advert
	return not crewOn and (#rows > 0 or open)
end

Win.Page("Drive", function(body)
	local f = build(body)
	return { frame = f, Draw = function() return draw(f) end, Wheel = function(delta) f.scroll.Wheel(delta) end }
end, function()
	local c = W.Char()
	local role = D.Role()
	return call(W.IsWarlock) == true or call(W.Advanced) == true or (c and c.driveTab == true) or (role ~= nil and role ~= "none") or firstOffer() ~= nil
end)
