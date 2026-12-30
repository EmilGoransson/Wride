-- Module: Glass.Map
-- Purpose: the Map tab. Both continents side by side with a pin for every Warlock at the spot they broadcast; a click on a zone
--   opens its map, a right click or Back leaves it. A click on a pin shows that Warlock's row under the map; only the row's
--   Request button books.
-- API: (none; the page is Window's)
-- Drawing: on events, and once a second while the tab is open (where you stand). The art is laid only when the view changes.
--   Nothing is put on the game's own world map or on the minimap.
-- From: Wuber's UI/Rider/WorldMap.lua (finding the continents, the crop to their land) and HomeMap.lua (the art's tiles)
local _, W = ...
W.Module("Glass.Map", { "Glass.Window", "Glass.Ride", "Glass.Secure" })
local S, Sec, Win, Ride = W.Mod("Glass.State"), W.Mod("Glass.Secure"), W.Mod("Glass.Window"), W.Mod("Glass.Ride")
local T, G, UI, ui = W.Theme, W.Glass, W.UI, S.ui
local call, N = S.call, W.Num
local INNER, BODY = Win.INNER, Win.BODY

local CARD, GAP, HEAD, EDGE = 56, 8, 34, 6
local VIEW = BODY - CARD - GAP -- the map's height
local PIN, NEAR = 16, 15 -- pins closer than NEAR share one

---------------------------------------------------------------------------
-- The world and the maps
---------------------------------------------------------------------------

-- Kalimdor on the left. land: the coastline in world yards { minX, minY, maxX, maxY } (x north, y west); map: its uiMapID when the
-- game does not list the continents
local ORDER = { 1, 0 }
local CONT = { [1] = { land = { -9800, -7700, 11100, 4200 }, map = 1414 }, [0] = { land = { -15000, -8000, 10400, 3200 }, map = 1415 } }
local AZEROTH, CONTINENT, ZONE, MARGIN = 947, 2, 3, 250

-- how a map lies in the world, from three of its corners: { cont, w, h (yards), uv(wx, wy) -> 0..1, 0..1 }; nil: the game can't say
local known = {}
local function geoOf(mapID)
	if known[mapID] then return known[mapID] end
	local c, x0, y0 = W.WorldPos(mapID, 0, 0)
	local c1, x1, y1 = W.WorldPos(mapID, 1, 0)
	local c2, x2, y2 = W.WorldPos(mapID, 0, 1)
	if not (c and c1 == c and c2 == c) then return nil end
	local ax, ay, bx, by = x1 - x0, y1 - y0, x2 - x0, y2 - y0
	local det = ax * by - bx * ay
	if math.abs(det) < 1 then return nil end
	known[mapID] = { cont = c, w = math.sqrt(ax * ax + ay * ay), h = math.sqrt(bx * bx + by * by), uv = function(wx, wy)
		local dx, dy = wx - x0, wy - y0
		return (by * dx - bx * dy) / det, (ax * dy - ay * dx) / det
	end }
	return known[mapID]
end
local function landGeo(cont)
	local l = CONT[cont].land
	local w, h = l[4] - l[2], l[3] - l[1]
	return { cont = cont, w = w, h = h, uv = function(wx, wy) return (l[4] - wy) / w, (l[3] - wx) / h end }
end

-- a question to the game's map data; nil when it has no such function or the answer is not to be read
local function ask(name, ...) return type(C_Map) == "table" and W.Plain(call(C_Map[name], ...)) or nil end
local function mapInfo(mapID)
	local info = mapID and ask("GetMapInfo", mapID)
	return type(info) == "table" and info or nil
end

-- the continents' uiMapIDs: the ones the game lists under Azeroth, else Classic's own
local function continents()
	local out = {}
	local kids = ask("GetMapChildrenInfo", AZEROTH)
	for _, info in ipairs(type(kids) == "table" and kids or {}) do
		info = W.Plain(info)
		local id = type(info) == "table" and N(info.mapType) == CONTINENT and N(info.mapID)
		local cont = id and W.WorldPos(id, 0.5, 0.5)
		if cont and CONT[cont] and not out[cont] then out[cont] = id end
	end
	for cont, c in pairs(CONT) do out[cont] = out[cont] or c.map end
	return out
end

-- a map's own art: { w, h, tw, th, cols, files }, or nil
local function artOf(mapID)
	local layers = ask("GetMapArtLayers", mapID)
	local l = type(layers) == "table" and W.Plain(layers[1])
	if type(l) ~= "table" then return nil end
	local w, h, tw, th = N(l.layerWidth), N(l.layerHeight), N(l.tileWidth), N(l.tileHeight)
	if not (w and h and tw and th) or w <= 0 or h <= 0 or tw <= 0 or th <= 0 then return nil end
	local files = ask("GetMapArtLayerTextures", mapID, 1)
	local cols, rows, list = math.ceil(w / tw), math.ceil(h / th), {}
	if type(files) ~= "table" or cols * rows > 64 then return nil end
	for i = 1, cols * rows do
		list[i] = W.Plain(files[i])
		if list[i] == nil then return nil end
	end
	return { w = w, h = h, tw = tw, th = th, cols = cols, files = list }
end

-- A pane is one map on the panel: { mapID, cont, geo, art, u0, v0, u1, v1 (the part shown), x, y, w, h (where; y down) }

-- both continents, each cut to its land, at one scale
local function worldPanes()
	local ids, panes, wide, high = continents(), {}, 0, 0
	for _, cont in ipairs(ORDER) do
		local id = ids[cont]
		local geo = geoOf(id)
		local p = { mapID = id, cont = cont, geo = geo and geo.cont == cont and geo or nil }
		if p.geo then p.art = artOf(id) else p.geo = landGeo(cont) end
		local u0, v0, u1, v1 = 1, 1, 0, 0
		local function take(wx, wy)
			local u, v = p.geo.uv(wx, wy)
			u0, v0, u1, v1 = math.min(u0, u), math.min(v0, v), math.max(u1, u), math.max(v1, v)
		end
		local l = CONT[cont].land
		take(l[1], l[2]) take(l[3], l[4])
		for _, place in ipairs(W.PLACES) do -- (this client's own isles and zones)
			local c, wx, wy = W.PlaceWorld(place)
			if c == cont then take(wx, wy) end
		end
		local mu, mv = MARGIN / p.geo.w, MARGIN / p.geo.h
		p.u0, p.v0, p.u1, p.v1 = math.max(0, u0 - mu), math.max(0, v0 - mv), math.min(1, u1 + mu), math.min(1, v1 + mv)
		p.w, p.h = (p.u1 - p.u0) * p.geo.w, (p.v1 - p.v0) * p.geo.h
		wide, high = wide + p.w, math.max(high, p.h)
		panes[#panes + 1] = p
	end
	local s = math.min((INNER - EDGE * 2) / wide, (VIEW - EDGE * 2) / high)
	local x = (INNER - wide * s) / 2
	for _, p in ipairs(panes) do
		p.w, p.h = p.w * s, p.h * s
		p.x, p.y = x, (VIEW - p.h) / 2
		x = x + p.w
	end
	return panes
end

local function zonePanes(mapID)
	local geo, art = geoOf(mapID), artOf(mapID)
	local aspect = art and art.w / art.h or 1.5
	local w = math.min(INNER - EDGE * 2, (VIEW - HEAD - EDGE) * aspect)
	local h = w / aspect
	return { { mapID = mapID, cont = geo and geo.cont, geo = geo, art = art, u0 = 0, v0 = 0, u1 = 1, v1 = 1,
		x = (INNER - w) / 2, y = HEAD + (VIEW - HEAD - EDGE - h) / 2, w = w, h = h } }
end

---------------------------------------------------------------------------
-- Spots
---------------------------------------------------------------------------

-- A spot: { mapID, x, y } and the same in the world { cont, wx, wy }; rough: only the place's own spot is known
local function spotAt(mapID, x, y)
	mapID, x, y = N(mapID), N(x), N(y)
	if not (mapID and x and y) or (x == 0 and y == 0) then return nil end -- (0, 0 is the game's "not known")
	local cont, wx, wy = W.WorldPos(mapID, x, y)
	return { mapID = mapID, x = x, y = y, cont = cont, wx = wx, wy = wy }
end
local function spotOfPlace(name)
	local p = W.ExactPlace(name)
	if not p then return nil end
	local cont, wx, wy = W.PlaceWorld(p)
	return { mapID = p.mapID, x = p.x, y = p.y, cont = cont, wx = wx, wy = wy, rough = true }
end
-- where a driver summons to: the spot they broadcast, else their destination's own
local function spotOf(d)
	local s = spotAt(d.raw.mapID, d.raw.x, d.raw.y)
	if s and CONT[s.cont or ""] then return s end
	local place = spotOfPlace(d.dest)
	if s and place then place.mapID, place.x, place.y = s.mapID, s.x, s.y end -- (exact on its own map at least)
	return place or s
end

-- a spot on the panel: x, y (down), or nil when it is not in the view
local function onPanel(panes, s)
	for _, p in ipairs(panes) do
		local u, v
		if s.mapID == p.mapID then u, v = s.x, s.y
		elseif s.cont and s.cont == p.cont and p.geo then u, v = p.geo.uv(s.wx, s.wy) end
		if u and v and u >= p.u0 and u <= p.u1 and v >= p.v0 and v <= p.v1 then
			return p.x + (u - p.u0) / (p.u1 - p.u0) * p.w, p.y + (v - p.v0) / (p.v1 - p.v0) * p.h
		end
	end
	return nil
end

---------------------------------------------------------------------------
-- Which map is open: ui.mapPath, the zones one after the other; empty: both continents
---------------------------------------------------------------------------

local function back()
	if #ui.mapPath == 0 then return end
	W.Sound("click")
	table.remove(ui.mapPath)
	UI.RefreshNow()
end

-- the zone (or city) at a point of a map, or nil. A cave or a building belongs to the zone around it.
local function zoneAt(mapID, u, v)
	local info = ask("GetMapInfoAtPosition", mapID, u, v)
	for _ = 1, 5 do
		local id = type(info) == "table" and N(info.mapID)
		local kind = id and N(info.mapType)
		if not kind or id == mapID or kind < ZONE then return nil end
		if kind == ZONE then return id end
		info = mapInfo(N(info.parentMapID))
	end
	return nil
end

local function mapClick(f, button)
	if button == "RightButton" then back() return end
	local cx, cy = call(GetCursorPosition)
	cx, cy = N(cx), N(cy)
	local s, l, t = N(f.map:GetEffectiveScale()), N(f.map:GetLeft()), N(f.map:GetTop())
	if not (cx and cy and s and s > 0 and l and t) then return end
	local x, y = cx / s - l, t - cy / s
	for _, p in ipairs(f.panes) do
		if x >= p.x and x <= p.x + p.w and y >= p.y and y <= p.y + p.h then
			local id = zoneAt(p.mapID, p.u0 + (x - p.x) / p.w * (p.u1 - p.u0), p.v0 + (y - p.y) / p.h * (p.v1 - p.v0))
			if not id then return end
			local path = ui.mapPath
			for i = #path, 1, -1 do if path[i] == id then for j = #path, i, -1 do path[j] = nil end end end -- (back to one already open)
			path[#path + 1] = id
			W.Sound("click")
			UI.RefreshNow()
			return
		end
	end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

-- lays the art of the panes: each tile cut to the part of the map that shows
local function layArt(f)
	local n = 0
	for _, p in ipairs(f.panes) do
		local a = p.art
		if a then
			local x0, y0, x1, y1 = p.u0 * a.w, p.v0 * a.h, p.u1 * a.w, p.v1 * a.h
			local kx, ky = p.w / (x1 - x0), p.h / (y1 - y0)
			for i, file in ipairs(a.files) do
				local tx, ty = (i - 1) % a.cols * a.tw, math.floor((i - 1) / a.cols) * a.th
				local l, r, t, b = math.max(tx, x0), math.min(tx + a.tw, x1), math.max(ty, y0), math.min(ty + a.th, y1)
				if r > l and b > t then
					n = n + 1
					local tile = f.tiles[n]
					if not tile then
						tile = f.map:CreateTexture(nil, "ARTWORK")
						call(tile.SetDesaturated, tile, true)
						tile:SetVertexColor(0.50, 0.58, 0.72) -- (dim and cool, so the pins stand out)
						f.tiles[n] = tile
					end
					tile:SetTexture(file)
					tile:SetTexCoord((l - tx) / a.tw, (r - tx) / a.tw, (t - ty) / a.th, (b - ty) / a.th)
					tile:SetSize((r - l) * kx, (b - t) * ky)
					tile:ClearAllPoints()
					tile:SetPoint("TOPLEFT", f.map, "TOPLEFT", p.x + (l - x0) * kx, -(p.y + (t - y0) * ky))
					tile:Show()
				end
			end
		end
	end
	for i = n + 1, #f.tiles do f.tiles[i]:Hide() end
end

-- opens the view ui.mapPath names
local function openView(f, mapID)
	f.view, f.opens = mapID, ui.opens
	f.panes = mapID and zonePanes(mapID) or worldPanes()
	layArt(f)
	local info = mapInfo(mapID)
	f.title:SetText(info and W.Str(info.name) or "")
	f.back:SetShown(mapID ~= nil)
end

-- a still round mark on the map
local function dot(f, size, level, colour, alpha, kind)
	local b = CreateFrame(kind or "Frame", nil, f.map)
	b:SetSize(size, size)
	b:SetFrameLevel(f.map:GetFrameLevel() + level)
	b.surface = T.Surface(b, colour, alpha, size / 2)
	b:Hide()
	return b
end
local function put(b, f, x, y)
	b:ClearAllPoints()
	b:SetPoint("CENTER", f.map, "TOPLEFT", x, -y)
	b:Show()
end

local function pinTip(pin)
	local d = pin.list[1]
	for _, x in ipairs(pin.list) do if x.key == ui.mapPick then d = x end end
	local lines = { { W.PlaceLabel(d.dest), "white" }, { S.money(Sec.FareOf(d)), "accent" } }
	if #pin.list > 1 then lines[3] = W.Plural(#pin.list, "%d driver", "%d drivers") end
	Ride.Tip(pin, d, lines)
end

-- a click shows the pin's Warlock; the next one steps to the next Warlock there. It never books.
local function pinClick(pin, button)
	if button == "RightButton" then back() return end
	local at = 0
	for i, d in ipairs(pin.list) do if d.key == ui.mapPick then at = i end end
	ui.mapPick = pin.list[at % #pin.list + 1].key
	W.Sound("click")
	UI.RefreshNow()
	pinTip(pin)
end

local function newPin(f)
	local b = dot(f, PIN, 4, "accent", 1, "Button")
	b.count = T.Text(b, "caption", "ink", "CENTER", "bold")
	b.count:SetPoint("CENTER")
	b.danger = CreateFrame("Frame", nil, b)
	b.danger:SetSize(8, 8)
	b.danger:SetPoint("CENTER", b, "TOPRIGHT", -1, -1)
	T.Surface(b.danger, "red", 1, 4).rim:SetColor("ink", 1)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	G.Script(b, "OnClick", pinClick)
	G.Script(b, "OnEnter", pinTip)
	G.Script(b, "OnLeave", T.TipHide)
	return b
end

local STATE = { open = "accent", busy = "red", paused = "muted" }

-- The Warlocks in the view, those who stand together under one pin: the list's order (cheapest free first) holds in each. -> how many pins
local function drawPins(f, list)
	local groups = {}
	for _, d in ipairs(list) do
		local s = spotOf(d)
		local x, y
		if s then x, y = onPanel(f.panes, s) end
		if x then
			local into
			for _, g in ipairs(groups) do
				if (g.x - x) ^ 2 + (g.y - y) ^ 2 < NEAR * NEAR then into = g break end
			end
			if not into then
				into = { x = x, y = y, rough = s.rough, list = {} }
				groups[#groups + 1] = into
			end
			into.list[#into.list + 1] = d
		end
	end
	for i, g in ipairs(groups) do
		local b = f.pins[i]
		if not b then b = newPin(f) f.pins[i] = b end
		if b.list and b.list[1].key ~= g.list[1].key then T.TipHide(b) end -- (another Warlock's pin now)
		b.list = g.list
		local danger, picked = false, false
		for _, d in ipairs(g.list) do
			danger = danger or UI.DangerOf(d) > 0
			picked = picked or d.key == ui.mapPick
		end
		b.surface:SetColor(STATE[g.list[1].state], g.rough and 0.6 or 1) -- (paler: only the place is known)
		b.surface.rim:SetColor(picked and "white" or "ink", 1)
		b:SetScale(picked and 1.3 or 1)
		b.count:SetText(#g.list > 1 and #g.list or "")
		b.danger:SetShown(danger)
		put(b, f, g.x / (picked and 1.3 or 1), g.y / (picked and 1.3 or 1))
	end
	for i = #groups + 1, #f.pins do f.pins[i]:Hide() end
	return #groups
end

local function markAt(f, mark, spot)
	local x, y
	if spot then x, y = onPanel(f.panes, spot) end
	if x then put(mark, f, x, y) else mark:Hide() end
end

-- where the ride under way lands: the driver's own spot while they still go there
local function goalOf(rv)
	local d = UI.Driver(rv.driverKey)
	return d and S.SamePlace(d.dest, rv.dest) and spotOf(d) or spotOfPlace(rv.dest)
end

local function drawMap(f)
	if f.opens ~= ui.opens or not ui.mapPath then ui.mapPath, ui.mapPick = {}, nil end -- (the window opens on both continents)
	local view = ui.mapPath[#ui.mapPath]
	if f.view ~= view or f.opens ~= ui.opens then openView(f, view) end

	local all, pick = UI.Drivers(), nil
	ui.listEmpty = #all == 0
	for _, d in ipairs(all) do if d.key == ui.mapPick then pick = d end end
	if not pick then ui.mapPick = nil end -- (gone: nobody takes their place on the card)
	local pins = drawPins(f, all)
	markAt(f, f.me, spotAt(W.MyPosition()))
	local rv = S.RideView()
	local riding = S.RideActive(rv)
	markAt(f, f.goal, riding and goalOf(rv) or nil)

	f.card:SetShown(pick ~= nil)
	if pick then Ride.DrawRow(f.card, pick) end
	local line
	if not pick then
		if riding then line = W.PlaceLabel(rv.dest)
		elseif #all == 0 then line = W.L["No drivers online"]
		elseif pins == 0 then
			local name = f.title:GetText() or ""
			line = name ~= "" and W.Lf("No drivers to %s right now", name) or W.L["Position not shared by the game here"]
		else line = W.L["Pick a driver"] end
	end
	f.line:SetText(line)
	f.line:SetTextColor(T.RGB(riding and "accent" or "muted"))
	return true
end

Win.Page("Map", function(body)
	local f = CreateFrame("Frame", nil, body)
	f:SetAllPoints(body)
	f.tiles, f.pins = {}, {}
	f.map = G.Box(f, INNER, VIEW, "Button")
	f.map:SetPoint("TOPLEFT")
	f.map:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	G.Script(f.map, "OnClick", function(_, button) mapClick(f, button) end)
	f.back = G.Button(f.map, 72, 24, "plain", W.L["Back"], back)
	f.back:SetPoint("TOPLEFT", f.map, "TOPLEFT", EDGE, -5)
	f.title = T.Text(f.map, "body", "white", "CENTER", "medium")
	f.title:SetPoint("CENTER", f.map, "TOP", 0, -17)
	T.Fit(f.title, INNER - 2 * (72 + EDGE * 2))
	f.goal = dot(f, 34, 1, "accent", 0.35)
	f.goal.surface.rim:SetColor("accent", 1)
	f.me = dot(f, 10, 2, "white", 1)
	f.me.surface.rim:SetColor("ink", 1)
	f.card = Ride.NewRow(f)
	f.card:SetPoint("BOTTOMLEFT")
	f.line = T.Text(f, "body", "muted", "CENTER", "regular")
	f.line:SetPoint("CENTER", f, "BOTTOM", 0, CARD / 2)
	T.Fit(f.line, INNER - 16)
	return { frame = f, Draw = function() return drawMap(f) end }
end)
