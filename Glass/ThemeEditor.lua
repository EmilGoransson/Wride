-- Module: Glass.ThemeEditor
-- Purpose: the colours of the player's own theme ("My theme"), in place of the list of Settings while it is open. A small picture has
--   every part in it: a click on one picks it, a click on a colour gives it that colour, at once in the whole window. "More colours" opens
--   the game's own colour wheel; "Start from" copies one of Wride's themes.
-- API: from this module: New(body, list) -> { Open(), Shut(), Draw(), frame (once it was opened) }
-- Drawing: when it is opened, by a click, and while the wheel is moved. No timer.
-- The wheel (ColorPickerFrame) is the game's and shared by all addons. Only the fields an addon is meant to give it are set, nothing on it
--   is hooked, and what it calls does nothing once the editor is closed, another colour was picked or another addon has it.
local _, W = ...
local Mod = W.Module("Glass.ThemeEditor", { "Glass.Window", "Glass.Map" })
local S, Win = W.Mod("Glass.State"), W.Mod("Glass.Window")
local T, G = W.Theme, W.Glass
local call, N = S.call, W.Num

local NAMES = W.LWords(function() return { glass = W.L["Panels"], accent = W.L["Buttons"], text = W.L["Text"], muted = W.L["Quiet text"], map = W.L["Map"],
	pin = W.L["Pins"], glow = W.L["Zone glow"] } end)

-- the ready-made colours, in rows of nine: greys, bright ones, and the same ones dark
local PALETTE = {
	0xffffff, 0xd5deec, 0xb3bdd1, 0x7d8699, 0x4a5162, 0x2a2f3b, 0x171b24, 0x0d0f14, 0x000000,
	0xff6666, 0xffa666, 0xffd966, 0x99ff66, 0x66ffd9, 0x66d9ff, 0x66a6ff, 0xa666ff, 0xff66cc,
	0x331717, 0x332317, 0x332c17, 0x213317, 0x17332c, 0x172c33, 0x172333, 0x231733, 0x331729,
}
local COLS, SWATCH, SPACE = 9, 26, 6
local VIEW, HIGH = 36, 138 -- the picture's top and height
local MAP = { x = 12, y = 12, w = 150, h = 114, u = 0.38, v = 0.20, scale = 0.75 } -- its map: where, and from where in Kalimdor's art, how large

---------------------------------------------------------------------------
-- The game's colour wheel
---------------------------------------------------------------------------

local wheel -- the one that is open for us: { part, start, changed, field }

-- the game's frame, when it can be used
local function picker()
	local p = rawget(_G, "ColorPickerFrame")
	if type(p) ~= "table" or type(p.GetColorRGB) ~= "function" then return nil end
	return (type(p.SetupColorPickerAndShow) == "function" or type(p.SetColorRGB) == "function") and p or nil
end

-- no longer ours: what it calls from now on does nothing. It is shut too, unless another addon has it
local function dropWheel()
	local w, p = wheel, picker()
	wheel = nil
	if w and p and p[w.field] == w.changed and p:IsShown() then p:Hide() end
end

-- moved(part): draws what has changed
local function openWheel(part, moved)
	local p = picker()
	dropWheel()
	if not p then return end
	local r, g, b = T.RGB(T.MyColour(part))
	local w = { part = part, start = { r, g, b } }
	local setting = true -- (the wheel tells its first colour too, rounded)
	local function mine() return wheel == w and not setting and p[w.field] == w.changed end
	local function give(x, y, z)
		T.SetMine(part, x, y, z)
		T.ApplyTheme()
		moved()
	end
	-- (also called by Okay, after the wheel has closed)
	function w.changed()
		if not mine() then return end
		W.Safe("glass wheel", function()
			local x, y, z = p:GetColorRGB()
			x, y, z = N(x), N(y), N(z)
			if not (x and y and z) then return end
			x, y, z = S.clamp(x, 0, 1), S.clamp(y, 0, 1), S.clamp(z, 0, 1)
			if math.max(math.abs(x - r), math.abs(y - g), math.abs(z - b)) < 0.004 then x, y, z = r, g, b end -- (not moved, but rounded)
			give(x, y, z)
		end)
	end
	-- (Cancel and Escape)
	local function cancel()
		if not mine() then return end
		wheel = nil
		W.Safe("glass wheel", give, r, g, b)
	end
	wheel = w
	if type(p.SetupColorPickerAndShow) == "function" then
		w.field = "swatchFunc"
		p:SetupColorPickerAndShow({ r = r, g = g, b = b, hasOpacity = false, swatchFunc = w.changed, cancelFunc = cancel })
	else
		w.field = "func"
		p:Hide() -- (it looks at these as it opens)
		p.hasOpacity, p.opacityFunc, p.previousValues = false, nil, { r = r, g = g, b = b }
		p.func, p.cancelFunc = w.changed, cancel
		p:SetColorRGB(r, g, b)
		if type(ShowUIPanel) == "function" then ShowUIPanel(p) else p:Show() end
	end
	setting = false
end

---------------------------------------------------------------------------
-- The picture, with a part of everything
---------------------------------------------------------------------------

-- A part that can be clicked, level steps over the picture's frame. corner: its outline's
local function newPart(f, parent, part, level, corner)
	local b = CreateFrame("Button", nil, parent)
	b:SetFrameLevel(f.view:GetFrameLevel() + level)
	b.part = part
	b.line = T.Ring(b, (part == "map" or part == "pin" or part == "glow") and "mapveil" or "veil", 1, corner)
	b.line:SetShown(false)
	local function look() b.line:SetShown(b.over == true or f.part == part) end
	b.Look = look
	b:SetScript("OnEnter", function() b.over = true look() end)
	b:SetScript("OnLeave", function() b.over = nil look() end)
	b:SetScript("OnHide", function() b.over = nil look() end)
	b:RegisterForClicks("LeftButtonUp")
	G.Script(b, "OnClick", function()
		W.Sound("click")
		f.Pick(part)
	end)
	T.Tip(b, function() return NAMES[part] end)
	f.parts[part] = b
	return b
end

-- the corner of Kalimdor's coast that the picture shows, or plain sea when the game has no art
local function newMap(f)
	local b = newPart(f, f.view, "map", 2, 10)
	b:SetSize(MAP.w, MAP.h)
	b:SetPoint("TOPLEFT", f.view, "TOPLEFT", MAP.x, -MAP.y)
	local sea = b:CreateTexture(nil, "BACKGROUND")
	sea:SetAllPoints(b)
	sea:SetColorTexture(1, 1, 1, 1)
	T.Colour(sea, "edge")
	f.tiles = {}
	local art = W.Mod("Glass.Map").ArtOf(1414)
	for i, file in ipairs(art and art.files or {}) do
		local k = MAP.scale
		local x, y = ((i - 1) % art.cols * art.tw - MAP.u * art.w) * k, (math.floor((i - 1) / art.cols) * art.th - MAP.v * art.h) * k
		local l, t, r, bottom = math.max(0, x), math.max(0, y), math.min(MAP.w, x + art.tw * k), math.min(MAP.h, y + art.th * k)
		if r > l and bottom > t then
			local tile = b:CreateTexture(nil, "BORDER")
			tile:SetTexture(file)
			tile:SetTexCoord((l - x) / k / art.tw, (r - x) / k / art.tw, (t - y) / k / art.th, (bottom - y) / k / art.th)
			tile:SetPoint("TOPLEFT", b, "TOPLEFT", l, -t)
			tile:SetSize(r - l, bottom - t)
			T.Colour(tile, "tint")
			f.tiles[#f.tiles + 1] = tile
		end
	end
	local spot = b:CreateTexture(nil, "ARTWORK")
	spot:SetTexture(T.MEDIA .. "glass\\spot")
	spot:SetSize(56, 44)
	spot:SetPoint("CENTER", b, "TOPLEFT", 79, -77)
	spot:SetBlendMode("ADD")
	T.Colour(spot, "glow", 0.7)
	T.Frame(b, "glass", 10)
	T.Ring(b, "veil", 0.25, 10)

	local glow = newPart(f, b, "glow", 3, 12)
	glow:SetSize(56, 44)
	glow:SetPoint("CENTER", b, "TOPLEFT", 79, -77)
	local pin = newPart(f, b, "pin", 4, 12)
	pin:SetSize(28, 28)
	pin:SetPoint("CENTER", b, "TOPLEFT", 41, -36)
	local dot = CreateFrame("Frame", nil, pin)
	dot:SetSize(16, 16)
	dot:SetPoint("CENTER")
	T.Surface(dot, "pin", 1, 8).rim:SetColor("pinrim", 1)
	local count = T.Text(dot, "caption", "onpin", "CENTER", "bold")
	count:SetPoint("CENTER")
	count:SetText(3)
end

local function newView(f)
	local v = CreateFrame("Frame", nil, f)
	f.view = v
	v:SetSize(Win.INNER, HIGH)
	v:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -VIEW)
	T.Surface(v, "glass", 1, 12) -- (nothing of the world shows through here)
	newPart(f, v, "glass", 1, 12):SetAllPoints(v)
	newMap(f)
	local x = MAP.x + MAP.w + 14
	local room = Win.INNER - x - 12
	for _, p in ipairs({ { "text", 10, 28, 15, "medium", "Orla \194\183 " .. S.money(12000) }, { "muted", 40, 28, 13, "regular", W.PlaceLabel("Ratchet") } }) do
		local b = newPart(f, v, p[1], 2, 8)
		b:SetSize(room, p[3])
		b:SetPoint("TOPLEFT", v, "TOPLEFT", x, -p[2])
		b.words = T.Text(b, p[4], p[1], "LEFT", p[5])
		b.words:SetPoint("LEFT", b, "LEFT", 8, 0)
		T.Fit(b.words, room - 16)
		b.words:SetText(p[6])
	end
	local b = newPart(f, v, "accent", 2, 14)
	b:SetSize(room, 44)
	b:SetPoint("TOPLEFT", v, "TOPLEFT", x, -80)
	local face = CreateFrame("Frame", nil, b)
	face:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4)
	face:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 4)
	T.Surface(face, "accent", 0.92, 12)
	b.words = T.Text(face, "body", "onaccent", "CENTER", "medium")
	b.words:SetPoint("CENTER")
	T.Fit(b.words, room - 24)
	b.words:SetText(W.L["Request"])
end

---------------------------------------------------------------------------
-- The page
---------------------------------------------------------------------------

local function newSwatch(f, i, w)
	local hex = PALETTE[i]
	local b = CreateFrame("Button", nil, f)
	b:SetSize(w, SWATCH)
	b:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) % COLS * (w + SPACE), -(216 + math.floor((i - 1) / COLS) * (SWATCH + SPACE)))
	b.colour = { math.floor(hex / 65536) / 255, math.floor(hex / 256) % 256 / 255, hex % 256 / 255 }
	b.face = CreateFrame("Frame", nil, b)
	T.Surface(b.face, b.colour, 1, 6, true)
	b.line = T.Ring(b, "veil", 0.2, 8)
	b:RegisterForClicks("LeftButtonUp")
	G.Script(b, "OnClick", function()
		W.Sound("click")
		dropWheel()
		T.SetMine(f.part, T.RGB(b.colour))
		W.Fire("SETTINGS", "theme")
	end)
	return b
end

-- the note, the mark on the colour there is, and the map's art in its own colours or in grey
local function drawColours(f)
	local now = T.MyColour(f.part)
	f.note:SetText(T.HardToRead() and W.L["Hard to read"] or "")
	for _, b in ipairs(f.swatches) do
		local on = true
		for i = 1, 3 do on = on and math.abs(b.colour[i] - now[i]) < 0.002 end
		if b.on ~= on then
			b.on = on
			-- (a gap between the line and the colour: the line shows round a white one too)
			b.face:ClearAllPoints()
			b.face:SetPoint("TOPLEFT", b, "TOPLEFT", on and 4 or 1, on and -4 or -1)
			b.face:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", on and -4 or -1, on and 4 or 1)
			b.line:SetColor("veil", on and 1 or 0.2)
		end
	end
	for _, tile in ipairs(f.tiles) do call(tile.SetDesaturated, tile, not T.theme.map.own) end
end

local function draw(f)
	for _, b in pairs(f.parts) do b.Look() end
	f.name:SetText(NAMES[f.part])
	f.more:SetShown(picker() ~= nil)
	drawColours(f)
end

local function build(body, list)
	local f = CreateFrame("Frame", nil, body)
	f:Hide()
	f:SetAllPoints(body)
	f.part, f.parts, f.swatches = T.PARTS[1], {}, {}
	f.back = G.Button(f, 72, 28, "plain", W.L["Back"], function() f:Hide() end)
	f.back:SetPoint("TOPLEFT")
	f.title = T.Text(f, 15, "text", "LEFT", "medium")
	f.title:SetPoint("LEFT", f.back, "RIGHT", 10, 0)
	T.Fit(f.title, 128)
	f.title:SetText(W.L["My theme"])
	f.note = T.Text(f, "sub", "amber", "RIGHT", "medium")
	f.note:SetPoint("RIGHT", f, "TOPRIGHT", 0, -14)
	T.Fit(f.note, 130)

	function f.Pick(part)
		if part ~= f.part then dropWheel() end
		f.part = part
		draw(f)
	end
	newView(f)

	f.name = T.Text(f, "body", "text", "LEFT", "medium")
	f.name:SetPoint("LEFT", f, "TOPLEFT", 0, -195)
	f.more = G.Button(f, 130, 28, "plain", W.L["More colours"], function() openWheel(f.part, function() drawColours(f) end) end)
	f.more:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -181)
	T.Fit(f.name, Win.INNER - 140)
	local w = (Win.INNER - (COLS - 1) * SPACE) / COLS
	for i = 1, #PALETTE do f.swatches[i] = newSwatch(f, i, w) end

	f.from = T.Text(f, 13, "muted", "LEFT", "regular")
	f.from:SetPoint("LEFT", f, "TOPLEFT", 0, -330)
	T.Fit(f.from, Win.INNER - #T.THEMES * 34 - 10)
	f.from:SetText(W.L["Start from"])
	f.dots = {}
	for i, theme in ipairs(T.THEMES) do
		f.dots[i] = G.Dot(f, 26, theme, nil, function()
			dropWheel()
			T.CopyToMine(theme)
			W.Fire("SETTINGS", "theme")
		end)
		f.dots[i]:SetPoint("RIGHT", f, "TOPRIGHT", (i - #T.THEMES) * 34, -330)
	end
	-- (also when another tab is opened or the window closes: Settings then starts with its list again)
	G.Script(f, "OnHide", function()
		dropWheel()
		f:Hide()
		list:Show()
	end)
	return f
end

-- the editor over body, a page of the window; list: what it stands in for
function Mod.New(body, list)
	local e = {}
	function e.Open()
		e.frame = e.frame or build(body, list)
		list:Hide()
		e.frame:Show()
		draw(e.frame)
	end
	function e.Shut() if e.frame then e.frame:Hide() end end
	function e.Draw()
		if not (e.frame and e.frame:IsShown()) then return end
		if T.theme == T.MINE then draw(e.frame) else e.Shut() end -- (another theme was picked elsewhere)
	end
	return e
end
