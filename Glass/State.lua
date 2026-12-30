-- Module: Glass.State
-- Purpose: what the screens draw: the drivers in order, the ride, the booking, and the window's small state table.
-- API: W.UI (UI.Drivers, UI.Driver, UI.DangerOf, UI.DangerLine, UI.MayOpen, UI.WhenMayOpen, UI.Refresh, UI.PHONE, UI.state),
--   W.EmblemFlag, and the helpers other Glass files take from this module.
-- Events: fires nothing; listens to the game's cinematics.
-- From: Wuber's UI/Kit.lua (views, ReadPrice, OverMap, ScreenOrigin), UI/Rider/Cards.lua (danger), FX/Emblem.lua (the wire flag)
local _, W = ...
local Mod = W.Module("Glass.State", { "Glass.Theme" })
local UI = W.UI or {}
W.UI = UI
-- (Drive/Button.lua keeps the big button clear of the window; there is no phone frame round it any more)
UI.PHONE = { bezel = 0, status = 0, home = 0 }

-- tab: "Ride" | "Map" | "Drive" | "Settings"; filter: { place?, text }; dismissed / toasted: by ride id; opens: how often the window opened;
-- mapPath, mapPick: the zones open on the Map tab, and the key of the driver on its card; mapSpot: the pin whose list is open instead
--   { keys (who stood there), x, y (on the full-size map), fresh (just clicked) }
local ui = { tab = "Ride", screen = "home", dismissed = {}, toasted = {}, opens = 0 }
UI.state = ui
Mod.ui = ui

local S, N = W.Str, W.Num
local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local res = { pcall(fn, ...) }
	if not res[1] then
		W.Error("ui", res[2])
		return nil
	end
	return unpack(res, 2, 9)
end
local function now() return N(call(GetTime)) or 0 end
local function inCombat() return W.InCombat() == true end
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function money(c) return W.Money(c or 0) end
local function myKey() return W.myKey or W.Key(call(W.UnitName, "player")) end
Mod.call, Mod.now, Mod.inCombat, Mod.clamp, Mod.money, Mod.myKey = call, now, inCombat, clamp, money, myKey

-- one line, no chat code, at most max bytes; nil when nothing is left
function Mod.MacroSafe(text, max)
	text = S(text)
	if not text then return nil end
	text = text:gsub("[\r\n|]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	if text == "" then return nil end
	return W.Clean(text, max or 200)
end

function Mod.Duration(sec)
	sec = N(sec) or 0
	if sec < 60 then return W.L["under a minute"] end
	local m = math.floor(sec / 60 + 0.5)
	if m < 60 then return W.Lf("%d min", m) end
	return W.Lf("%d h", math.floor(m / 60 + 0.5))
end

---------------------------------------------------------------------------
-- Drivers
---------------------------------------------------------------------------

local STATES = { open = true, busy = true, paused = true }

local function driverView(d)
	if type(d) ~= "table" then return nil end
	local name = S(d.name)
	local key = S(d.key) or (name and W.Key(name))
	if not (name and key) then return nil end
	local state = S(d.state)
	if not STATES[state or ""] then state = "paused" end
	local queue = N(d.queue)
	return {
		key = key, name = name, short = W.ShowName(name, "driver"), who = W.ShowName(name, "driver", "as"),
		dest = S(d.dest) or "Unknown", price = math.max(0, N(d.price) or 0), service = W.ShowService(S(d.service), name) or "",
		state = state, heard = N(d.heard), queue = queue and clamp(math.floor(queue), 0, 40) or nil, raw = d,
		avgSummon = N(d.avgSummon), onCall = W.Plain(d.onCall) == true or nil, wuberHour = W.Plain(d.wuberHour) == true or nil,
	}
end
Mod.driverView = driverView

-- Every driver heard: open first, then busy, then paused; the cheapest free Warlock on top (W.CheaperBefore, tools/test.lua).
-- atMost: the first few that have a view, in no order (for "is there anyone").
function UI.Drivers(atMost)
	local src = call(W.DriversSorted)
	if type(src) ~= "table" then
		src = {}
		for _, d in pairs(W.drivers or {}) do src[#src + 1] = d end
	end
	local out, seen = {}, {}
	for _, d in ipairs(src) do
		local v = driverView(d)
		if v and not seen[v.key] then
			seen[v.key] = true
			out[#out + 1] = v
			if atMost and #out >= atMost then return out end
		end
	end
	for _, d in ipairs(out) do
		d.letDown, d.orderPrice = W.LetDown(d.key) or d.raw.told == true and W.Unchecked(d.key), W.OrderPrice(d)
	end
	table.sort(out, W.CheaperBefore)
	return out
end

function UI.Driver(key)
	if not key or type(W.drivers) ~= "table" then return nil end
	return driverView(W.drivers[key] or W.drivers[W.Key(key) or ""])
end

-- UI.DangerOf(d) -> 0 | 1 (enemy players seen) | 2 (a fight), and how many seconds ago
function UI.DangerOf(d)
	local raw = type(d) == "table" and (d.raw or d) or nil
	if type(raw) ~= "table" then return 0, nil end
	local level, secs = raw.danger, N(raw.dangerSecs)
	if N(raw.dangerAt) then secs = math.max(0, now() - N(raw.dangerAt)) end
	if type(level) == "string" then
		local l, s2 = level:match("^(%d)[:]?(%d*)")
		level, secs = tonumber(l), secs or tonumber(s2)
	end
	return clamp(math.floor(N(level) or 0), 0, 2), secs
end

function UI.DangerLine(level, secs, who)
	if (N(level) or 0) < 1 then return nil end
	local body
	if level < 2 then
		body = W.L["Enemy players were seen near the summon spot."]
	elseif not secs then
		body = W.Lf("%s's crew fought enemy players recently. You may land in a fight.", who)
	elseif secs < 60 then
		body = W.Lf("%s's crew fought enemy players just now. You may land in a fight.", who)
	else
		body = W.Lf("%s's crew fought enemy players %s ago. You may land in a fight.", who, Mod.Duration(secs))
	end
	return W.L["Danger at the landing spot"], body
end

---------------------------------------------------------------------------
-- The ride and the booking
---------------------------------------------------------------------------

local RANK = { requesting = 1, accepted = 2, invited = 3, ingroup = 4, summoning = 5, portal = 6, arrived = 7, paying = 8, done = 9 }
local ENDED = { done = true, declined = true, cancelled = true, timeout = true, failed = true }
Mod.RANK, Mod.ENDED = RANK, ENDED

function Mod.RideView()
	local r = W.ride
	if type(r) ~= "table" then return nil end
	local driver, payee, summoner = S(r.driver), S(r.payee), S(r.summoner)
	local v = {
		id = S(r.id) or tostring(r), raw = r, driver = driver or W.L["your driver"], driverKey = S(r.driverKey),
		dest = S(r.dest) or W.L["your destination"], price = N(r.price), state = S(r.state) or "requesting",
		at = N(r.at), eta = N(r.eta), etaAt = N(r.etaAt), finishing = W.Plain(r.finishing) == true,
		unheard = r.toldNoSummon ~= nil and r.toldNoSummon == r.stage, summonFailed = W.Plain(r.summonFailed) == true,
		rated = W.Plain(r.rated) == true, stars = N(r.stars),
		-- who to pay, when it is not the driver
		payto = (payee and W.ShowName(payee, "driver")) or (S(r.payto) and W.ShowName(S(r.payto), "driver")) or nil,
	}
	v.short = driver and W.ShowName(driver, "driver") or W.Short(v.driver)
	if summoner and W.Key(summoner) ~= (v.driverKey or W.Key(v.driver)) then v.summoner = W.ShowName(summoner, "driver") end
	v.rank = RANK[v.state] or 0
	-- the game's summon box waits for an answer (tookBox: it has had its yes)
	v.portalUp = (v.state == "portal" or (v.state == "summoning" and W.Plain(r.summonUp) == true)) and W.Plain(r.tookBox) ~= true
	return v
end

function Mod.RideActive(rv)
	rv = rv or Mod.RideView()
	return rv ~= nil and not ENDED[rv.state]
end
function Mod.Cancellable(rv) return rv ~= nil and not ENDED[rv.state] and rv.rank < RANK.arrived end

function Mod.BookingState()
	return type(W.Booking) == "table" and W.Booking.ON == true and call(W.Booking.State) or nil
end

function Mod.InGroup() return call(W.InGroup) == true end
function Mod.InGroupWith(key) return call(W.InGroupWith, key) == true end
function Mod.OnNetwork()
	if type(W.OnNetwork) ~= "function" or call(W.OnNetwork) ~= false then return true end
	return W.loggedIn == true and W.db ~= nil and not (type(W.net) == "table" and W.net.cantSend)
end
function Mod.SamePlace(a, b) return a == b or call(W.SamePlace, a, b) == true end

---------------------------------------------------------------------------
-- Layers
---------------------------------------------------------------------------

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local STRATA_RANK = {}
for i, s in ipairs(STRATA) do STRATA_RANK[s] = i end
function Mod.StrataRank(strata) return STRATA_RANK[strata] or 0 end

-- The strata and level that also beat the game's open world map (it is raised to the top of its layer as it opens), and a
-- key that changes when the map's layer does. Layer changes of a secure frame are the caller's, out of combat only.
function Mod.OverMap(strata, level)
	local map = type(WorldMapFrame) == "table" and WorldMapFrame or nil
	if not (map and W.Plain(call(map.IsShown, map)) == true) then return strata, level, "" end
	local ms, ml = S(call(map.GetFrameStrata, map)), N(call(map.GetFrameLevel, map))
	local mr, sr = STRATA_RANK[ms or ""], STRATA_RANK[strata] or 0
	if not (mr and ml) then return strata, level, "" end
	if mr > sr then strata, sr = ms, mr end
	if mr == sr and level <= ml then
		level = math.min(10000, ml + 100)
		if level <= ml and sr < #STRATA then strata = STRATA[sr + 1] end
	end
	return strata, level, ("M%s:%d"):format(ms, ml)
end

-- Where UIParent's bottom-left corner is on the screen, in screen units: a UI addon may have moved it.
function Mod.ScreenOrigin()
	local ue = N(UIParent:GetEffectiveScale())
	if not (ue and ue > 0) then return 0, 0 end
	return (N(UIParent:GetLeft()) or 0) * ue, (N(UIParent:GetBottom()) or 0) * ue
end

---------------------------------------------------------------------------
-- The price a click agrees to
---------------------------------------------------------------------------

-- ReadPrice(same) is a button's memory. A dearer price than the one shown before counts only once it has stood there for
-- READ_TIME: the list changes under the player's hand. A lower one, and the first one drawn, count at once.
--   Say(what, copper)   the button is drawn with this price for this driver or place
--   Read(what)          the most a click agrees to now; nil: never drawn with a price
--   Forget(what)        the player was just told of the new price: the next one drawn counts at once
local READ_TIME, READ_KEEP = 2, 300
Mod.READ_TIME = READ_TIME
function Mod.ReadPrice()
	local P, seen = {}, {}
	local function settle(r, t)
		if r.since and t - r.since >= READ_TIME then r.copper, r.since = r.high, nil end
	end
	function P.Say(what, copper)
		copper = N(copper)
		if not (what and copper) then return end
		local t, r = now(), seen[what]
		if r and (t - r.at > READ_KEEP or r.opens ~= ui.opens) then r = nil end
		if not r then
			r = { copper = copper }
			seen[what] = r
		else
			settle(r, t)
			if copper <= r.copper then
				r.copper, r.since = copper, nil
			elseif not r.since or copper > r.high then
				r.high, r.since = copper, t
			else
				r.high = copper
			end
		end
		r.at, r.opens = t, ui.opens
	end
	function P.Read(what)
		local r = seen[what]
		if not r then return nil end
		settle(r, now())
		return r.copper
	end
	function P.Forget(what) seen[what] = nil end
	return P
end

---------------------------------------------------------------------------
-- May something open by itself now?
---------------------------------------------------------------------------

local LOGIN_WAIT = 2
local loginAt, cinematicAt
W.OnLogin(function() loginAt = now() end)
W.On("CINEMATIC_START", function() cinematicAt = now() end)
W.On("CINEMATIC_STOP", function() cinematicAt = nil end)

local function up(name)
	local f = rawget(_G, name)
	return type(f) == "table" and W.Plain(call(f.IsShown, f)) == true
end

-- UI.MayOpen(what) -> true, or false and why ("cinematic", "combat", "login", "map"). A notice ("notice") only waits for a cinematic.
function UI.MayOpen(what)
	if (cinematicAt and now() - cinematicAt < 600) or up("CinematicFrame") or up("MovieFrame") then return false, "cinematic" end
	if what == "notice" then return true end
	if inCombat() then return false, "combat" end
	if what ~= "pay" and (not loginAt or now() - loginAt < LOGIN_WAIT) then return false, "login" end
	if what ~= "alertAsk" and up("WorldMapFrame") then return false, "map" end
	return true
end

-- UI.WhenMayOpen(what, fn, { every, key, max, override(why, waited) }): fn runs once it may; a later call with the same key replaces a waiting one
local waiting = {}
function UI.WhenMayOpen(what, fn, opts)
	opts = opts or {}
	local key, from = opts.key or what, now()
	local token = {}
	waiting[key] = token
	local function try()
		if waiting[key] ~= token then return end
		local ok, why = UI.MayOpen(what)
		local waited = now() - from
		if ok or (opts.override and opts.override(why, waited)) then
			waiting[key] = nil
			W.Safe("open " .. tostring(what), fn)
		elseif waited < (opts.max or 3600) then
			W.After(opts.every or 1, try)
		else
			waiting[key] = nil
		end
	end
	try()
end

-- Glass.Window draws; until it is loaded a refresh has nothing to do
function UI.Refresh() end
function UI.IsShown() return false end

---------------------------------------------------------------------------
-- A wire field that used to come from the emblem's file
---------------------------------------------------------------------------

-- "0" when I am a Pioneer who hid the emblem (a saved choice), so other players' Wuber keeps it hidden; else nil
function W.EmblemFlag()
	if not (W.db and W.db.myEmblem == false) then return nil end
	local me = myKey()
	if not me or call(W.PioneerKind, me) == nil or call(W.IsCreator, me) == true then return nil end
	return "0"
end
