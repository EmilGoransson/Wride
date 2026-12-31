-- Module: Glass.Map
-- Purpose: the Map tab. Both continents side by side, in halves of one size, with a pin for every Warlock at the spot they broadcast; a click on a zone
--   opens its map, a right click or Back leaves it. A click on a pin shows that Warlock's row under the map; where several stand
--   together the map shrinks and all of them are listed under it, the cheapest free one marked. Only a row's Request books.
--   The zone under the pointer glows, and a tip at the pointer has its name.
--   The art's tint and the glow are the colour theme's (T.theme.map).
--   An opened zone shows its roads, towns and names, explored or not, and is zoomed in to its own land.
-- API: (none; the page is Window's)
-- Events: On MAP_EXPLORATION_UPDATED
-- Drawing: on events, and once a second while the tab is open (where you stand). The art is laid only when the view changes, when
--   something new was explored with a zone open, or when another theme was chosen.
--   An OnUpdate runs only while the pointer is on the map (which zone it is on), and asks the game only when the pointer has moved.
--   Nothing is put on the game's own world map or on the minimap.
-- From: Wuber's UI/Rider/WorldMap.lua (finding the continents, the crop to their land) and HomeMap.lua (the art's tiles);
--   a zone's pieces as in Blizzard's MapExplorationDataProvider
local _, W = ...
W.Module("Glass.Map", { "Data.MapPieces", "Glass.Window", "Glass.Ride", "Glass.Secure" })
local S, Sec, Win, Ride = W.Mod("Glass.State"), W.Mod("Glass.Secure"), W.Mod("Glass.Window"), W.Mod("Glass.Ride")
local T, G, UI, ui = W.Theme, W.Glass, W.UI, S.ui
local call, N = S.call, W.Num
local INNER, BODY = Win.INNER, Win.BODY

local CARD, GAP, HEAD, EDGE = 56, 8, 34, 6
local VIEW = BODY - CARD - GAP -- the map's height
local SMALL, TITLE = 200, 34 -- ... with a list open; the list's heading, with its gaps
local STEP, SHOWN = Ride.LOW + 6, 4 -- a row of the list with its gap; how many fit
local PIN, NEAR, PICKED = 16, 15, 1.3 -- pins closer than NEAR share one; how much larger the picked one is
local ROUND = math.ceil(PIN * PICKED / 2) -- the room round an opened zone's land, so a picked pin at its edge is whole
local NAME, CORNER = 24, 12 -- the room of the continents' names over their maps; the radius of the panel's corners (G.Box)
-- the game's continent art has a black, ragged edge: these shares of it are never shown
local RIM = { left = 0.02, right = 0.02, top = 0.02, bottom = 0.01 }
-- ... but below, its spikes stand as high as the southern coasts, which end at 0.965. So there it is covered with open sea from elsewhere
-- in the same art: { u0, v0, u1, v1, the v of the sea that is laid there }, for each continent
local COVER = {
	[1] = { { 0, 0.945, 0.345, 0.9655, 0.905 }, { 0.608, 0.945, 1, 0.9655, 0.905 }, { 0, 0.9655, 1, 1, 0.02 } },
	[0] = { { 0, 0.945, 0.345, 0.9655, 0.905 }, { 0.608, 0.945, 1, 0.9655, 0.905 }, { 0, 0.9655, 0.55, 1, 0.02 }, { 0.55, 0.9655, 1, 1, 0.905 } },
}
local HOVER = 1 / 15 -- seconds between two looks at where the pointer is
local LAYERS = 3 -- the zone's glow is laid so many times (once is too faint to see)

---------------------------------------------------------------------------
-- The world and the maps
---------------------------------------------------------------------------

-- Kalimdor on the left. land: the coastline in world yards { minX, minY, maxX, maxY } (x north, y west); map: its uiMapID when the
-- game does not list the continents; name: when it does not say one
local ORDER = { 1, 0 }
local CONT = {
	[1] = { land = { -10900, -7700, 11100, 4200 }, map = 1414, name = "Kalimdor" },
	[0] = { land = { -15200, -8000, 10400, 3200 }, map = 1415, name = "Eastern Kingdoms" },
}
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

-- The pieces of detail on a zone's art: { { x, y, w, h (in the art's pixels), cols, files } }; none: an empty list. Those the player has
-- explored come from the game, the rest from Data.MapPieces. They overlap with soft edges, so their order is always the same.
local function piecesOf(mapID, art)
	local out, seen = {}, {}
	local function add(key, x, y, w, h, files)
		local cols, rows, list = math.ceil(w / art.tw), math.ceil(h / art.th), {}
		if cols * rows > 64 then return end
		for i = 1, cols * rows do
			list[i] = N(files[i])
			if not list[i] then return end
		end
		seen[key] = true
		out[#out + 1] = { x = x, y = y, w = w, h = h, cols = cols, files = list }
	end
	local explored = type(C_MapExplorationInfo) == "table" and W.Plain(call(C_MapExplorationInfo.GetExploredMapTextures, mapID))
	for _, info in ipairs(type(explored) == "table" and explored or {}) do
		info = W.Plain(info)
		if type(info) == "table" then
			local x, y, w, h, files = N(info.offsetX), N(info.offsetY), N(info.textureWidth), N(info.textureHeight), W.Plain(info.fileDataIDs)
			if x and y and w and h and w > 0 and h > 0 then
				local key = ("%d:%d:%d:%d"):format(w, h, x, y)
				if W.Plain(info.isShownByMouseOver) then seen[key] = true -- (the game shows it only under the pointer)
				elseif type(files) == "table" and not seen[key] then add(key, x, y, w, h, files) end
			end
		end
	end
	for key, ids in pairs(W.MAP_PIECES[N(ask("GetMapArtID", mapID)) or 0] or {}) do
		if not seen[key] then
			local w, h, x, y = key:match("^(%d+):(%d+):(%d+):(%d+)$")
			local files = {}
			for id in ids:gmatch("%d+") do files[#files + 1] = tonumber(id) end
			add(key, tonumber(x), tonumber(y), tonumber(w), tonumber(h), files)
		end
	end
	table.sort(out, function(a, b)
		if a.y ~= b.y then return a.y < b.y end
		if a.x ~= b.x then return a.x < b.x end
		if a.w ~= b.w then return a.w < b.w end
		return a.h < b.h
	end)
	return out
end

-- A pane is one map on the panel: { mapID, cont, geo, art, u0, v0, u1, v1 (the part shown), x, y, w, h (where; y down) }; a
-- continent's has its name too, a zone's its pieces

-- the part of an axis to show: long, round the middle of from..to, but within low..high
local function part(from, to, long, low, high)
	local mid = (from + to) / 2
	if low then mid = math.max(low + long / 2, math.min(high - long / 2, mid)) end
	return mid - long / 2, mid + long / 2
end

-- Both continents in halves of one size, filled to the panel's edges. Each is as large as it must be to show all its land and
-- nothing of its art's black edge, so their scales may differ by a few percent. tall: the map's height
local function worldPanes(tall)
	local ids, panes = continents(), {}
	local w, h = INNER / 2, tall - NAME
	for i, cont in ipairs(ORDER) do
		local id = ids[cont]
		local geo = geoOf(id)
		local p = { mapID = id, cont = cont, geo = geo and geo.cont == cont and geo or nil, x = (i - 1) * w, y = NAME, w = w, h = h }
		local info = mapInfo(id)
		p.name = info and W.Str(info.name) or ""
		if p.name == "" then p.name = W.L[CONT[cont].name] end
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
		u0, v0, u1, v1 = math.max(0, u0 - mu), math.max(0, v0 - mv), math.min(1, u1 + mu), math.min(1, v1 + mv)
		local s = math.min(w / ((u1 - u0) * p.geo.w), h / ((v1 - v0) * p.geo.h))
		local left, right, top, bottom
		if p.art then
			left, right, top, bottom = RIM.left, 1 - RIM.right, RIM.top, 1 - RIM.bottom
			s = math.max(s, w / ((right - left) * p.geo.w), h / ((bottom - top) * p.geo.h))
		end
		p.u0, p.u1 = part(u0, u1, w / s / p.geo.w, left, right)
		p.v0, p.v1 = part(v0, v1, h / s / p.geo.h, top, bottom)
		panes[i] = p
	end
	return panes
end

-- An opened zone fills the room under its heading, round the middle of its own land; what does not fit is not shown. Its land always
-- is: a wide zone is zoomed in less. Without pieces the game has not said where its land is, and the whole map shows.
local function zonePanes(mapID, high)
	local geo, art = geoOf(mapID), artOf(mapID)
	local aspect, room = art and art.w / art.h or 1.5, high - HEAD
	local w = math.min(INNER, room * aspect)
	local h = w / aspect
	local p = { mapID = mapID, cont = geo and geo.cont, geo = geo, art = art, pieces = art and piecesOf(mapID, art) or {}, u0 = 0, v0 = 0, u1 = 1, v1 = 1 }
	if #p.pieces > 0 then
		local x0, y0, x1, y1 = art.w, art.h, 0, 0
		local function take(l, t, r, b) x0, y0, x1, y1 = math.min(x0, l), math.min(y0, t), math.max(x1, r), math.max(y1, b) end
		for _, piece in ipairs(p.pieces) do take(piece.x, piece.y, piece.x + piece.w, piece.y + piece.h) end
		for _, place in ipairs(W.PLACES) do -- (a pin may stand there, should it lie outside the pieces)
			if place.mapID == mapID then take(place.x * art.w, place.y * art.h, place.x * art.w, place.y * art.h) end
		end
		local more = ROUND / (w / art.w) -- (in the art's pixels, at the smallest scale there is)
		x0, y0, x1, y1 = math.max(0, x0 - more), math.max(0, y0 - more), math.min(art.w, x1 + more), math.min(art.h, y1 + more)
		if x1 > x0 and y1 > y0 then
			local s = math.min(math.max(INNER / art.w, room / art.h), INNER / (x1 - x0), room / (y1 - y0))
			w, h = math.min(INNER, art.w * s), math.min(room, art.h * s)
			p.u0, p.u1 = part(x0 / art.w, x1 / art.w, w / s / art.w, 0, 1)
			p.v0, p.v1 = part(y0 / art.h, y1 / art.h, h / s / art.h, 0, 1)
		end
	end
	p.x, p.y, p.w, p.h = (INNER - w) / 2, HEAD + (room - h) / 2, w, h
	return { p }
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

-- what the pointer is on: a pane, and the point of its map (0..1, 0..1); nil: none
local function pointed(f)
	local cx, cy = call(GetCursorPosition)
	cx, cy = N(cx), N(cy)
	local s, l, t = N(f.map:GetEffectiveScale()), N(f.map:GetLeft()), N(f.map:GetTop())
	if not (cx and cy and s and s > 0 and l and t) then return nil end
	local x, y = cx / s - l, t - cy / s
	for _, p in ipairs(f.panes) do
		if x >= p.x and x <= p.x + p.w and y >= p.y and y <= p.y + p.h then
			return p, p.u0 + (x - p.x) / p.w * (p.u1 - p.u0), p.v0 + (y - p.y) / p.h * (p.v1 - p.v0)
		end
	end
	return nil
end

local function mapClick(f, button)
	if button == "RightButton" then back() return end
	if ui.mapSpot then -- (beside the open pin: the list closes, no zone opens)
		ui.mapSpot = nil
		W.Sound("click")
		UI.RefreshNow()
		return
	end
	local p, u, v = pointed(f)
	local id = p and zoneAt(p.mapID, u, v)
	if not id then return end
	local path = ui.mapPath
	for i = #path, 1, -1 do if path[i] == id then for j = #path, i, -1 do path[j] = nil end end end -- (back to one already open)
	path[#path + 1] = id
	W.Sound("click")
	UI.RefreshNow()
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

-- one piece of the picture: a file with its tint (no file: plain sea), where on the panel, and its texture's edges. over: above the others
local function layTile(f, n, over, file, tint, x, y, w, h, l, r, t, b)
	local tile, art = f.tiles[n], T.theme.map
	if not tile then
		tile = f.map:CreateTexture(nil, "BORDER", nil, -1) -- (under the panel's bright rim)
		f.tiles[n] = tile
	end
	tile:SetDrawLayer("BORDER", over and 0 or -1) -- (the rim is on 1)
	if file then
		tile:SetTexture(file)
		tile:SetTexCoord(l, r, t, b)
		tile:SetVertexColor(tint[1], tint[2], tint[3])
	else
		tile:SetColorTexture(art.sea[1], art.sea[2], art.sea[3])
		tile:SetVertexColor(1, 1, 1)
	end
	call(tile.SetDesaturated, tile, file ~= nil and not art.own)
	tile:SetSize(w, h)
	tile:ClearAllPoints()
	tile:SetPoint("TOPLEFT", f.map, "TOPLEFT", x, -y)
	tile:Show()
end

-- The panel in bands { top, bottom, inset }: one for most of it, then one for each line of its round lower corners
local function bands(high)
	local list = { { 0, high - CORNER, 0 } }
	for i = CORNER, 1, -1 do
		list[#list + 1] = { high - i, high - i + 1, CORNER - math.sqrt(CORNER ^ 2 - (CORNER - i + 0.5) ^ 2) }
	end
	return list
end

-- Cuts a picture at left, top, right, bottom of the panel to a part of it (x0, y0, x1, y1) and to its round corners, and gives what is
-- left to lay(l, t, r, b): in one, or line by line where it reaches a round corner
local function cut(rows, left, top, right, bottom, x0, y0, x1, y1, lay)
	left, top, right, bottom = math.max(left, x0), math.max(top, y0), math.min(right, x1), math.min(bottom, y1)
	if right - left <= 0.01 or bottom - top <= 0.01 then return end
	if bottom <= rows[1][2] or (left >= CORNER and right <= INNER - CORNER) then lay(left, top, right, bottom) return end
	for _, band in ipairs(rows) do
		local l, t, r, b = math.max(left, band[3]), math.max(top, band[1]), math.min(right, INNER - band[3]), math.min(bottom, band[2])
		if r - l > 0.01 and b - t > 0.01 then lay(l, t, r, b) end
	end
end

-- the size of the file that holds a piece's last, partial tile: the smallest power of two (from 16) it fits in
local function fileSize(pixels, tile)
	if pixels >= tile then return tile end
	local size = 16
	while size < pixels do size = size * 2 end
	return size
end

-- Lays the panes: each tile of the art (without art: the sea) cut to the part of the map that shows, to the map itself (its last
-- tiles are partly empty) and to the panel's round corners. A zone's pieces go over them.
local function layArt(f)
	local n, rows, theme = 0, bands(f.high), T.theme
	f.theme = theme
	f.me.ring:SetShown(theme.ring == true)
	for _, p in ipairs(f.panes) do
		local a, right, bottom = p.art, p.x + p.w, p.y + p.h
		if a then
			local tint = p.name and theme.map.tint or theme.map.zone
			local kx, ky = p.w / (p.u1 - p.u0) / a.w, p.h / (p.v1 - p.v0) / a.h -- panel units for one of the art's pixels
			-- a file at x, y of the art, both in its pixels; w x h of the file's own fw x fh are used. Only within x0..x1, y0..y1 of the panel
			local function draw(file, over, x, y, w, h, fw, fh, x0, y0, x1, y1)
				local left, top = p.x + (x - p.u0 * a.w) * kx, p.y + (y - p.v0 * a.h) * ky
				cut(rows, left, top, left + w * kx, top + h * ky, x0, y0, x1, y1, function(l, t, r, b)
					n = n + 1
					layTile(f, n, over, file, tint, l, t, r - l, b - t,
						math.max(0, (l - left) / kx / fw), math.min(1, (r - left) / kx / fw), math.max(0, (t - top) / ky / fh), math.min(1, (b - top) / ky / fh))
				end)
			end
			-- the art within x0..x1, y0..y1 of the panel, moved down by so many of its pixels
			local function lay(x0, y0, x1, y1, down, over)
				for i, file in ipairs(a.files) do
					local tx, ty = (i - 1) % a.cols * a.tw, math.floor((i - 1) / a.cols) * a.th
					draw(file, over, tx, ty + down, math.min(a.tw, a.w - tx), math.min(a.th, a.h - ty), a.tw, a.th, x0, y0, x1, y1)
				end
			end
			lay(p.x, p.y, right, bottom, 0)
			for _, c in ipairs(p.name and COVER[p.cont] or {}) do
				lay(math.max(p.x, p.x + (c[1] - p.u0) * a.w * kx), math.max(p.y, p.y + (c[2] - p.v0) * a.h * ky),
					math.min(right, p.x + (c[3] - p.u0) * a.w * kx), math.min(bottom, p.y + (c[4] - p.v0) * a.h * ky), (c[2] - c[5]) * a.h, true)
			end
			for _, piece in ipairs(p.pieces or {}) do
				for i, file in ipairs(piece.files) do
					local tx, ty = (i - 1) % piece.cols * a.tw, math.floor((i - 1) / piece.cols) * a.th
					local w, h = math.min(a.tw, piece.w - tx), math.min(a.th, piece.h - ty)
					draw(file, true, piece.x + tx, piece.y + ty, w, h, fileSize(w, a.tw), fileSize(h, a.th), p.x, p.y, right, bottom)
				end
			end
		elseif p.name then
			cut(rows, p.x, p.y, right, bottom, p.x, p.y, right, bottom, function(l, t, r, b)
				n = n + 1
				layTile(f, n, false, nil, nil, l, t, r - l, b - t)
			end)
		end
	end
	for i = n + 1, #f.tiles do f.tiles[i]:Hide() end
end

---------------------------------------------------------------------------
-- The zone under the pointer: its name in a tip, and its glow
---------------------------------------------------------------------------

-- The game's own highlight at a point of a map, or nil: { file, x, y, w, h (where, in shares of the whole map), l, r, t, b (the
-- texture's edges) }. Laid as Blizzard's MapHighlightDataProvider does: a file has its picture in its top left part, an atlas fills
-- the same box.
local function glowAt(mapID, u, v)
	if type(C_Map) ~= "table" then return nil end
	local file, atlas, wide, high, w, h, x, y = call(C_Map.GetMapHighlightInfoAtPosition, mapID, u, v)
	file, atlas, wide, high, w, h, x, y = N(file), W.Str(atlas), N(wide), N(high), N(w), N(h), N(x), N(y)
	if not (w and h and x and y) or w <= 0 or h <= 0 then return nil end
	local l, r, t, b = 0, wide, 0, high
	if atlas then
		local info = type(C_Texture) == "table" and W.Plain(call(C_Texture.GetAtlasInfo, atlas))
		if type(info) ~= "table" then return nil end
		file = W.Plain(info.file) or W.Plain(info.filename)
		l, r, t, b = N(info.leftTexCoord), N(info.rightTexCoord), N(info.topTexCoord), N(info.bottomTexCoord)
	elseif file and file <= 0 then return nil end
	if not (file and l and r and t and b) then return nil end
	return { file = file, x = x, y = y, w = w, h = h, l = l, r = r, t = t, b = b }
end

local function hideGlow(f)
	f.lit = nil
	for _, piece in ipairs(f.glow) do piece:Hide() end
end

-- lays the glow, cut like the art: to the pane and to the panel's round corners
local function layGlow(f, p, g)
	if not g then hideGlow(f) return end
	local lit = table.concat({ p.mapID, tostring(g.file), g.x, g.y, g.w, g.h, g.l, g.t }, " ")
	if f.lit == lit then return end -- (it is there already)
	f.lit = lit
	local kx, ky = p.w / (p.u1 - p.u0), p.h / (p.v1 - p.v0) -- the whole map's size on the panel
	local left, top, w, h = p.x + (g.x - p.u0) * kx, p.y + (g.y - p.v0) * ky, g.w * kx, g.h * ky
	local n, glow = 0, T.theme.map.glow
	cut(bands(f.high), left, top, left + w, top + h, p.x, p.y, p.x + p.w, p.y + p.h, function(x0, y0, x1, y1)
		for _ = 1, LAYERS do
			n = n + 1
			local piece = f.glow[n]
			if not piece then
				piece = f.map:CreateTexture(nil, "ARTWORK") -- (over the art; the pins are frames of their own, above it)
				piece:SetBlendMode("ADD")
				f.glow[n] = piece
			end
			piece:SetTexture(g.file, nil, nil, "TRILINEAR")
			call(piece.SetDesaturated, piece, true) -- (the art has a colour of its own)
			piece:SetVertexColor(glow[1], glow[2], glow[3])
			piece:SetTexCoord(g.l + (x0 - left) / w * (g.r - g.l), g.l + (x1 - left) / w * (g.r - g.l),
				g.t + (y0 - top) / h * (g.b - g.t), g.t + (y1 - top) / h * (g.b - g.t))
			piece:SetSize(x1 - x0, y1 - y0)
			piece:ClearAllPoints()
			piece:SetPoint("TOPLEFT", f.map, "TOPLEFT", x0, -y0)
			piece:Show()
		end
	end)
	for i = n + 1, #f.glow do f.glow[i]:Hide() end
end

-- forgets the zone; while the pointer is on the map the next frame finds it anew
local function unhover(f)
	f.overX, f.overY, f.over, f.wait = nil, nil, nil, 0
	hideGlow(f)
	T.TipHide(f.map) -- (a pin's own tip stays)
end

local function hover(f)
	local cx, cy = call(GetCursorPosition)
	cx, cy = N(cx), N(cy)
	if not (cx and cy) or (cx == f.overX and cy == f.overY) then return end
	f.overX, f.overY = cx, cy
	local p, u, v = pointed(f)
	local id = p and zoneAt(p.mapID, u, v)
	layGlow(f, p, id and glowAt(p.mapID, u, v))
	if id == f.over then return end -- (the game itself moves the tip with the pointer)
	f.over = id
	local info = mapInfo(id)
	local name = info and W.Str(info.name)
	if name then T.TipShow(f.map, name, nil, "ANCHOR_CURSOR_RIGHT") else T.TipHide(f.map) end
end

local function startHover(f)
	unhover(f)
	hover(f)
	f.wait = HOVER
	G.Script(f.map, "OnUpdate", function(_, passed)
		f.wait = f.wait - passed
		if f.wait > 0 then return end
		f.wait = HOVER
		hover(f)
	end)
end
local function stopHover(f)
	f.map:SetScript("OnUpdate", nil)
	unhover(f)
end

---------------------------------------------------------------------------
-- The view
---------------------------------------------------------------------------

-- the continents' names over their maps, and the bar between the two; none on a zone's map
local function layNames(f)
	for i in ipairs(ORDER) do
		local p, name = f.panes[i], f.names[i]
		local on = p ~= nil and p.name ~= nil
		name:SetShown(on)
		if on then
			name:ClearAllPoints()
			name:SetPoint("CENTER", f.map, "TOPLEFT", p.x + p.w / 2, -(NAME + 1) / 2)
			T.Fit(name, p.w - 16)
			name:SetText(p.name)
		end
	end
	f.bar:SetShown(#f.panes > 1)
end

-- lays the open map at this height
local function layView(f, high)
	unhover(f) -- (another zone may be under the pointer now)
	f.high = high
	f.panes = high == VIEW and f.full or (f.view and zonePanes(f.view, high) or worldPanes(high))
	f.map:SetHeight(high)
	layArt(f)
	layNames(f)
end

-- opens the view ui.mapPath names. full: its panes at full size, where it is decided who shares a pin
local function openView(f, mapID)
	f.view, f.opens, f.stale = mapID, ui.opens, nil
	f.full = mapID and zonePanes(mapID, VIEW) or worldPanes(VIEW)
	f.ranks, f.ranked = {}, 0
	layView(f, VIEW)
	local info = mapInfo(mapID)
	f.title:SetText(info and W.Str(info.name) or "")
	f.back:SetShown(mapID ~= nil)
end

-- lays the open zone again: the player has explored some more
local function relay(f)
	f.stale = nil
	f.full = zonePanes(f.view, VIEW)
	layView(f, f.high)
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

-- The free Warlock (as W.CheaperBefore has it) with the lowest price said, and that price; nil: nobody is free. The first of the
-- list at one price. Mostly the top row; not when one who let this player down, or a guild ride on the house, is the cheapest.
local function cheapest(list)
	local best, low
	for _, d in ipairs(list) do
		if W.FreeStanding(d) == 0 then
			local fare = Sec.FareOf(d)
			if not best or fare < low then best, low = d, fare end
		end
	end
	return best, low
end

local function count(list) return W.Plural(#list, "%d driver", "%d drivers") end
-- the one place all of them go to, or nil
local function placeOf(list)
	for i = 2, #list do if not S.SamePlace(list[i].dest, list[1].dest) then return nil end end
	return W.PlaceLabel(list[1].dest)
end

local function pinTip(pin)
	local list = pin.list
	if #list == 1 then
		Ride.Tip(pin, list[1], { { W.PlaceLabel(list[1].dest), "text" }, { S.money(Sec.FareOf(list[1])), "accent" } })
		return
	end
	local lines, place, _, low = {}, placeOf(list), cheapest(list)
	if place then lines[1] = { place, "text" } end
	if low then lines[#lines + 1] = { W.Lf("from %s", S.money(low)), "accent" } end
	for _, d in ipairs(list) do
		if UI.DangerOf(d) > 0 then lines[#lines + 1] = { W.L["Danger at the landing spot"], "red" } break end
	end
	T.TipShow(pin, count(list), lines, "ANCHOR_RIGHT")
end

local function remember(list, x, y, fresh)
	local keys = {}
	for _, d in ipairs(list) do keys[d.key] = true end
	ui.mapSpot = { keys = keys, x = x, y = y, fresh = fresh }
end

-- a click shows the pin's Warlock, or the list of all who stand there; one more closes the list. It never books.
local function pinClick(pin, button)
	if button == "RightButton" then back() return end
	local one = #pin.list == 1
	if one then ui.mapPick, ui.mapSpot = pin.list[1].key, nil
	else
		ui.mapPick = nil
		if pin.open then ui.mapSpot = nil else remember(pin.list, pin.x, pin.y, true) end
	end
	W.Sound("click")
	UI.RefreshNow()
	if one then pinTip(pin) else T.TipHide(pin) end -- (the map changed its size: the pin is elsewhere now)
end

local function newPin(f)
	local b = dot(f, PIN, 4, "pin", 1, "Button")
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

local STATE = { open = "pin", busy = "red", paused = "rest" }

-- The Warlocks in the view, those who stand together under one pin: { x, y (at full size), spot (its first one's), list }. The list's
-- order (cheapest free first) holds in each. Who shares a pin is decided on the full-size map and in the order they came into the
-- view: neither an open list, nor a new price, nor a newcomer parts those who stand together.
local function groupsOf(f, list)
	local seen, groups, into = {}, {}, {}
	for _, d in ipairs(list) do
		local s = spotOf(d)
		local x, y
		if s then x, y = onPanel(f.full, s) end
		if x then
			if not f.ranks[d.key] then
				f.ranked = f.ranked + 1
				f.ranks[d.key] = f.ranked
			end
			seen[#seen + 1] = { d = d, spot = s, x = x, y = y, rank = f.ranks[d.key] }
		end
	end
	local order = {}
	for i, p in ipairs(seen) do order[i] = p end
	table.sort(order, function(a, b) return a.rank < b.rank end)
	for _, p in ipairs(order) do
		for _, g in ipairs(groups) do
			if (g.x - p.x) ^ 2 + (g.y - p.y) ^ 2 < NEAR * NEAR then into[p] = g break end
		end
		if not into[p] then
			into[p] = { x = p.x, y = p.y, list = {} }
			groups[#groups + 1] = into[p]
		end
	end
	for _, p in ipairs(seen) do
		local g = into[p]
		g.spot = g.spot or p.spot
		g.list[#g.list + 1] = p.d
	end
	return groups
end

-- the pin whose list is open: the one with the most of those who stood there, then the nearest; nil when all have left
local function openGroup(groups)
	local spot, best, most, far = ui.mapSpot, nil, 0, nil
	if not spot then return nil end
	for _, g in ipairs(groups) do
		local n, away = 0, (g.x - spot.x) ^ 2 + (g.y - spot.y) ^ 2
		for _, d in ipairs(g.list) do if spot.keys[d.key] then n = n + 1 end end
		if n > most or (n > 0 and n == most and away < far) then best, most, far = g, n, away end
	end
	return best
end

local function drawPins(f, groups, open)
	for i, g in ipairs(groups) do
		local b = f.pins[i]
		if not b then b = newPin(f) f.pins[i] = b end
		if b.list and b.list[1].key ~= g.list[1].key then T.TipHide(b) end -- (another Warlock's pin now)
		b.list, b.x, b.y, b.open = g.list, g.x, g.y, g == open
		local danger, picked = false, g == open
		for _, d in ipairs(g.list) do
			danger = danger or UI.DangerOf(d) > 0
			picked = picked or d.key == ui.mapPick
		end
		b.surface:SetColor(STATE[g.list[1].state], g.spot.rough and 0.6 or 1) -- (paler: only the place is known)
		b.surface.rim:SetColor(picked and "white" or "ink", 1)
		local size = picked and PICKED or 1
		b:SetScale(size)
		b:SetFrameLevel(f.map:GetFrameLevel() + (picked and 7 or 4)) -- (above its neighbours and their Danger marks)
		b.count:SetText(#g.list > 1 and #g.list or "")
		b.danger:SetShown(danger)
		local x, y = onPanel(f.panes, g.spot)
		if x then put(b, f, x / size, y / size)
		else b:Hide() end -- (at the rim of the full map, or beside an opened zone: the small one, over a list, may not reach as far)
	end
	for i = #groups + 1, #f.pins do f.pins[i]:Hide() end
end

-- all who stand at the open pin
local function drawList(f, list)
	local l = f.list
	if ui.mapSpot.fresh then
		ui.mapSpot.fresh = nil
		l.scroll.Top()
		ui.hotRequest = nil -- (its row may lie outside the list now)
	end
	local place, low = placeOf(list), cheapest(list)
	l.title:SetText(count(list) .. (place and " \194\183 " .. place or ""))
	for i, d in ipairs(list) do
		local r = l.rows[i]
		if not r then
			r = Ride.NewRow(l.body, true)
			r:SetPoint("TOPLEFT", l.body, "TOPLEFT", 0, -(i - 1) * STEP)
			l.rows[i] = r
		end
		Ride.DrawRow(r, d, d == low, not place) -- (places far apart may share a pin on the continents: each row then tells its own)
		r:Show()
	end
	for i = #list + 1, #l.rows do l.rows[i]:Hide() end
	l.scroll:SetContent(#list * STEP)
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
	if f.opens ~= ui.opens or not ui.mapPath then ui.mapPath, ui.mapPick, ui.mapSpot = {}, nil, nil end -- (the window opens on both continents)
	local view = ui.mapPath[#ui.mapPath]
	if f.view ~= view or f.opens ~= ui.opens then
		ui.mapSpot = nil -- (other pins on another map)
		openView(f, view)
	elseif f.stale then relay(f) end
	if f.theme ~= T.theme then -- (another one was chosen since)
		unhover(f)
		layArt(f)
	end

	local all, pick = UI.Drivers(), nil
	ui.listEmpty = #all == 0
	local groups = groupsOf(f, all)
	local open = openGroup(groups)
	if open and #open.list > 1 then remember(open.list, open.x, open.y, ui.mapSpot.fresh)
	else
		if open then ui.mapPick = open.list[1].key end -- (one is left there: the card)
		open, ui.mapSpot = nil, nil
	end
	local high = open and SMALL or VIEW
	if f.high ~= high then layView(f, high) end
	for _, d in ipairs(all) do if d.key == ui.mapPick then pick = d end end
	if not pick then ui.mapPick = nil end -- (gone: nobody takes their place on the card)
	drawPins(f, groups, open)
	markAt(f, f.me, spotAt(W.MyPosition()))
	local rv = S.RideView()
	local riding = S.RideActive(rv)
	markAt(f, f.goal, riding and goalOf(rv) or nil)

	f.card:SetShown(pick ~= nil)
	if pick then Ride.DrawRow(f.card, pick) end
	f.list:SetShown(open ~= nil)
	if open then drawList(f, open.list) end
	local line
	if not (pick or open) then
		if riding then line = W.PlaceLabel(rv.dest)
		elseif #all == 0 then line = W.L["No drivers online"]
		elseif #groups == 0 then
			local name = f.title:GetText() or ""
			line = name ~= "" and W.Lf("No drivers to %s right now", name) or W.L["Position not shared by the game here"]
		else line = W.L["Pick a driver"] end
	end
	f.line:SetText(line)
	T.Colour(f.line, riding and "accent" or "muted")
	return true
end

local function buildList(f)
	local l = CreateFrame("Frame", nil, f)
	l:SetSize(INNER, BODY - SMALL)
	l:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -SMALL)
	l.title = T.Text(l, "sub", "muted", "LEFT", "regular")
	l.title:SetPoint("LEFT", l, "TOPLEFT", 0, -TITLE / 2)
	T.Fit(l.title, INNER)
	l.scroll, l.body = G.Scroll(l, INNER, STEP * SHOWN, STEP, function()
		ui.hotRequest = nil -- (another row is under the pointer now, and this one may be out of sight; also when a fight ends)
		UI.SyncSecure()
	end)
	l.scroll:SetPoint("TOPLEFT", l, "TOPLEFT", 0, -TITLE)
	l.rows = {}
	l:Hide()
	return l
end

local page -- the Map tab's frame, once it was opened
W.On("MAP_EXPLORATION_UPDATED", function()
	if not (page and page.view) then return end
	page.stale = true -- (laid again when the zone is next drawn)
	if page:IsVisible() then UI.Refresh() end
end)

Win.Page("Map", function(body)
	local f = CreateFrame("Frame", nil, body)
	page = f
	f:SetAllPoints(body)
	f.tiles, f.glow, f.pins, f.names = {}, {}, {}, {}
	f.map = G.Box(f, INNER, VIEW, "Button")
	f.map:SetPoint("TOPLEFT")
	f.map:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	G.Script(f.map, "OnClick", function(_, button) mapClick(f, button) end)
	G.Script(f.map, "OnEnter", function() startHover(f) end)
	G.Script(f.map, "OnLeave", function() stopHover(f) end) -- (also when the pointer goes onto a pin)
	G.Script(f.map, "OnHide", function() stopHover(f) end)
	f.back = G.Button(f.map, 72, 24, "plain", W.L["Back"], back)
	f.back:SetPoint("TOPLEFT", f.map, "TOPLEFT", EDGE, -5)
	f.title = T.Text(f.map, "body", "text", "CENTER", "medium")
	f.title:SetPoint("CENTER", f.map, "TOP", 0, -17)
	T.Fit(f.title, INNER - 2 * (72 + EDGE * 2))
	for i in ipairs(ORDER) do
		f.names[i] = T.Text(f.map, "sub", "text", "CENTER", "medium")
	end
	f.bar = f.map:CreateTexture(nil, "BORDER", nil, 2)
	f.bar:SetColorTexture(1, 1, 1, 0.3)
	f.bar:SetWidth(2)
	f.bar:SetPoint("TOPLEFT", f.map, "TOPLEFT", INNER / 2 - 1, -1)
	f.bar:SetPoint("BOTTOMLEFT", f.map, "BOTTOMLEFT", INNER / 2 - 1, 1)
	f.goal = dot(f, 34, 1, "pin", 0.35) -- (on the map, so in the pins' colour)
	f.goal.surface.rim:SetColor("pin", 1)
	f.me = dot(f, 10, 3, "white", 1)
	f.me.surface.rim:SetColor("ink", 1)
	f.me.ring = CreateFrame("Frame", nil, f.me) -- a dark ring round it, where the pins are nearly white too (theme.ring)
	f.me.ring:SetSize(18, 18)
	f.me.ring:SetPoint("CENTER")
	f.me.ring:SetFrameLevel(f.map:GetFrameLevel() + 2)
	T.Surface(f.me.ring, "ink", 1, 9).rim:SetColor("white", 1)
	f.card = Ride.NewRow(f)
	f.card:SetPoint("BOTTOMLEFT")
	f.list = buildList(f)
	f.line = T.Text(f, "body", "muted", "CENTER", "regular")
	f.line:SetPoint("CENTER", f, "BOTTOM", 0, CARD / 2)
	T.Fit(f.line, INNER - 16)
	return {
		frame = f,
		Wheel = function(delta) if f.list:IsShown() then f.list.scroll.Wheel(delta) end end,
		Draw = function() return drawMap(f) end,
	}
end)
