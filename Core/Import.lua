-- A one-time copy of the player's Wuber progress: achievements, ride history, favourites, driver stats.
-- The game only loads Wuber's saved settings while Wuber is enabled, so this runs on the first login with
-- both addons on. It shows nothing and sends nothing; turning Wuber off is up to the player.
-- The same goes for Wyft Light, Wride's old name: W.InitDB takes all it saved on Wride's first login; a player who
-- started Wride without it gets the progress here.
local _, W = ...

local function tbl(t) return type(t) == "table" and t or {} end

local function copy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = copy(x) end
	return out
end

local function import(db, old)
	db.milestones = tbl(db.milestones)
	for id, at in pairs(tbl(old.milestones)) do
		local mine = db.milestones[id]
		if not mine or (type(at) == "number" and at > 0 and at < mine) then db.milestones[id] = at end
	end
	db.favs = tbl(db.favs)
	for k, v in pairs(tbl(old.favs)) do
		if db.favs[k] == nil then db.favs[k] = copy(v) end
	end
	-- the history moves as one piece, and only over a shorter one
	if (tonumber(tbl(old.totals).rides) or 0) > (tonumber(tbl(db.totals).rides) or 0) then
		for _, k in ipairs({ "totals", "rides", "flights", "flyCal", "flightNodes", "mapCal" }) do
			if old[k] ~= nil then db[k] = copy(old[k]) end
		end
	end
	if (tonumber(tbl(tbl(old.drive).stats).rides) or 0) > (tonumber(tbl(tbl(db.drive).stats).rides) or 0) then
		db.drive = copy(old.drive)
	end
	if (tonumber(old.tierSeen) or 0) > (tonumber(db.tierSeen) or 0) then db.tierSeen = old.tierSeen end
end

W.OnLogin(function()
	local db = W.db
	if type(db) ~= "table" then return end
	for flag, old in pairs({ importedWuber = _G.WuberDB or false, importedWyftLight = _G.WyftLightDB or false }) do
		if type(old) == "table" and not db[flag] then
			import(db, old)
			db[flag] = true
		end
	end
end)
