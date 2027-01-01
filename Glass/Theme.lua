-- Module: Glass.Theme
-- Purpose: the look: the colour themes, fonts, text and the still glass surface (fill, sheen, rim). No animation, no OnUpdate.
-- API: W.Theme (T): T.SIZE, T.THEMES, T.MINE, T.CHOICES, T.theme, T.stamp, T.C, T.RGB, T.Code, T.Colour, T.ApplyTheme, T.ThemeName, T.PARTS,
--   T.MyColour, T.SetMine, T.CopyToMine, T.HardToRead, T.SetFont, T.Text, T.Fit, T.Redraw, T.RedrawSoon, T.WorldText, T.Surface, T.Ring,
--   T.Frame, T.Glass, T.ApplyGlass, T.ScreenShare, T.Tip, T.TipShow, T.TipHide
-- Textures: Media/glass (drawn by tools/make_glass.lua), 64 x 64 with a 16 corner, cut in nine.
local _, W = ...
W.Module("Glass.Theme")
local T = {}
W.Theme = T

local MEDIA = "Interface\\AddOns\\Wride\\Media\\"
T.MEDIA = MEDIA
T.SIZE = { caption = 11, sub = 12, body = 14, heading = 17, display = 24 }

---------------------------------------------------------------------------
-- Colours, by name. A theme is one set of them; "Colours" in Settings picks it (db.theme)
---------------------------------------------------------------------------

-- the same in every theme. white: light, never words; ink: the dark words on a bright colour
local SAME = { white = { 1, 1, 1 }, ink = { 0.05, 0.07, 0.11 }, red = { 1.00, 0.42, 0.42 } }
-- In the order of Settings, the default first. colours: text: the main text; muted: the quiet one; glass: the panels; accent: the one
-- accent; amber: a warning; pin, rest: a Warlock on the map, free or paused (without one: the accent, muted).
-- map: the tint of the continents' art (dim, so the pins stand out) and of an opened zone's (brighter, so its roads and names can be
-- read), with own: over the art's own colours, not over grey; the sea where there is no art; edge: the sea that goes on past the
-- continents' art, as the tinted art has it at its rim; the glow of the zone under the pointer (added to the map three times: deeper
-- than the accent, or it would turn white).
-- ring: the player's own dot has a ring, for a theme whose pins are nearly as white. The keys are Core/Base.lua's THEME_IDS too.
T.THEMES = {
	{ key = "blue", name = "Wride Blue",
		colours = { text = { 1, 1, 1 }, muted = { 0.70, 0.74, 0.82 }, glass = { 0.07, 0.085, 0.12 }, accent = { 0.36, 0.66, 1.00 }, amber = { 1.00, 0.76, 0.36 } },
		map = { tint = { 0.50, 0.58, 0.72 }, zone = { 0.78, 0.90, 1.00 }, sea = { 0.15, 0.19, 0.25 }, edge = { 0.210, 0.244, 0.302 }, glow = { 0.16, 0.48, 1.00 } } },
	{ key = "forever", name = "WoW Forever",
		colours = { text = { 1, 0.945, 0.816 }, muted = { 0.824, 0.741, 0.58 }, glass = { 0.121, 0.074, 0.034 }, accent = { 0.949, 0.741, 0.239 },
			amber = { 1, 0.58, 0.251 }, pin = { 0.384, 0.722, 1 } },
		map = { own = true, tint = { 0.58, 0.58, 0.58 }, zone = { 0.82, 0.82, 0.82 }, sea = { 0.13, 0.19, 0.20 }, edge = { 0.312, 0.235, 0.110 }, glow = { 1.00, 0.52, 0.08 } } },
	{ key = "moon", name = "Moonlight", ring = true,
		colours = { text = { 1, 1, 1 }, muted = { 0.671, 0.69, 0.733 }, glass = { 0.078, 0.085, 0.105 }, accent = { 0.835, 0.871, 0.925 }, amber = { 1.00, 0.76, 0.36 },
			rest = { 0.42, 0.44, 0.49 } },
		map = { tint = { 0.56, 0.58, 0.63 }, zone = { 0.88, 0.90, 0.94 }, sea = { 0.17, 0.19, 0.22 }, edge = { 0.235, 0.244, 0.265 }, glow = { 0.28, 0.38, 0.58 } } },
}
-- The player's own theme (Glass/ThemeEditor.lua), the last under "Colours": its tables are filled by mix(), further down
T.MINE = { key = "mine", colours = {}, map = {} }
T.CHOICES = { T.THEMES[1], T.THEMES[2], T.THEMES[3], T.MINE }
function T.ThemeName(theme) return theme == T.MINE and W.L["My theme"] or theme.name end

-- What follows from a theme's colours. A theme that says nothing of these is dark, with bright buttons and pins, as the three above.
-- veil: what lies on the panels (rims, rows, plain buttons); word: the accent as words; knob: a switch's, while it is on; onaccent, onpin,
-- onrest, onmuted: words on a surface of that colour; pinrim, restrim: a pin's rim; mapveil: a line on the map
local FOLLOWS = { veil = "white", word = "accent", knob = "white", onaccent = "ink", onpin = "ink", onrest = "ink", onmuted = "ink", pinrim = "ink", restrim = "ink",
	mapveil = "white" }
T.C = {} -- the colours now
local function use(theme) -- T.theme: the one in use
	local own, C = theme.colours, T.C
	T.theme = theme
	for name, c in pairs(SAME) do C[name] = c end
	for name, c in pairs(own) do C[name] = c end
	C.pin, C.rest = own.pin or C.accent, own.rest or C.muted
	for name, as in pairs(FOLLOWS) do C[name] = own[name] or C[as] end
	C.tint, C.edge, C.glow = theme.map.tint, theme.map.edge, theme.map.glow
end
use(T.THEMES[1])

-- how bright a colour is (WCAG's relative luminance), and how well one can be read on another: 1 (not at all) to 21
local function light(c)
	local sum = 0
	for i = 1, 3 do
		local v = c[i]
		v = v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
		sum = sum + v * (i == 1 and 0.2126 or i == 2 and 0.7152 or 0.0722)
	end
	return sum
end
local function contrast(a, b)
	local p, q = light(a) + 0.05, light(b) + 0.05
	return p > q and p / q or q / p
end

-- T.RGB("muted" | { r, g, b[, a] } [, alpha]) -> r, g, b, a
function T.RGB(c, alpha)
	c = type(c) == "table" and c or T.C[c] or T.C.white
	return c[1], c[2], c[3], alpha or c[4] or 1
end
-- The game's own tips and chat are dark in every theme: a colour too dark for them is Wride Blue's there
local DARK = { 0.05, 0.05, 0.09 }
local function onDark(name)
	if type(name) == "table" then return name end
	local c = T.C[name] or SAME.white
	return contrast(c, DARK) < 4 and (T.THEMES[1].colours[name] or SAME.white) or c
end
-- the colour as a chat code
function T.Code(name)
	local r, g, b = T.RGB(onDark(name))
	return ("|cff%02x%02x%02x"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)
end

-- What each text and texture was last given, by name, so that another theme recolours what is already there. (The game keeps every
-- one it made, so nothing on the screen is forgotten.)
local named, alphas = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local texts = setmetatable({}, { __mode = "k" }) -- every font string made by T.Text
local function put(o, c, alpha)
	if c == "accent" and texts[o] then c = "word" end
	(o.SetTextColor or o.SetVertexColor)(o, T.RGB(c, alpha))
end
-- Red and amber are the same in every theme, so on a light panel their words get a dark shadow
local signs = setmetatable({}, { __mode = "k" }) -- text -> it has the shadow now
local faint = {} -- red, amber: hard to read on the panels now
local function shade(fs)
	local on = faint[named[fs]] == true
	if signs[fs] == on then return end
	signs[fs] = on
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, on and 0.85 or 0)
end
-- T.Colour(text or texture, "muted" | { r, g, b[, a] } [, alpha]): the only way they are coloured. A table stays as it is in every theme
function T.Colour(o, c, alpha)
	named[o] = type(c) ~= "table" and (c or "white") or nil
	alphas[o] = alpha
	put(o, c, alpha)
	if texts[o] and (signs[o] ~= nil or faint[c]) then shade(o) end
end

---------------------------------------------------------------------------
-- The player's own theme: seven colours of theirs (db.ownTheme[part] = { r, g, b }), and the rest worked out from them
---------------------------------------------------------------------------

T.PARTS = { "glass", "accent", "text", "muted", "map", "pin", "glow" }
local PART = {}
for _, part in ipairs(T.PARTS) do PART[part] = true end
-- what WoW Forever's map says for its colour: the art has its own there (own). As long as the player's Map colour is this one, so has theirs
local ART = { 0.722, 0.596, 0.408 }
local function partOf(theme, part)
	if part == "map" then return theme.map.own and ART or theme.map.tint end
	if part == "glow" then return theme.map.glow end
	return theme.colours[part] or theme.colours.accent -- (pin)
end
-- the player's colour of a part; a missing or broken one is Wride Blue's
function T.MyColour(part)
	local own = W.db and W.db.ownTheme
	local c = type(own) == "table" and own[part]
	return W.IsColour(c) and c or partOf(T.THEMES[1], part)
end
-- saves a colour, in the table that is there: the game's wheel gives a new one many times a second
function T.SetMine(part, r, g, b)
	if not PART[part] then return end
	local db = W.db
	if type(db.ownTheme) ~= "table" then db.ownTheme = {} end
	local c = db.ownTheme[part]
	if type(c) ~= "table" then
		c = {}
		db.ownTheme[part] = c
	end
	c[1], c[2], c[3] = r, g, b
end
function T.CopyToMine(theme)
	if theme == T.MINE then return end
	for _, part in ipairs(T.PARTS) do T.SetMine(part, T.RGB(partOf(theme, part))) end
end
function T.HardToRead()
	local glass = T.MyColour("glass")
	return contrast(T.MyColour("text"), glass) < 4.5 or contrast(T.MyColour("muted"), glass) < 3
end

local function same(a, b)
	for i = 1, 3 do if math.abs(a[i] - b[i]) > 0.0005 then return false end end
	return true
end
local function set(c, r, g, b) c[1], c[2], c[3] = r, g, b end
local function inkOn(c) return contrast(c, SAME.ink) >= contrast(c, SAME.white) and SAME.ink or SAME.white end

-- Fills T.MINE from the saved colours, always in the same tables. A part that is still as in one of the three themes brings what that theme
-- has with it, so a copy looks as the theme it was made of.
local DULL, SEEN = {}, {}
local ASKED = { "text", "muted", "glass", "accent", "pin" }
for _, name in ipairs(ASKED) do T.MINE.colours[name] = {} end
for _, name in ipairs({ "tint", "zone", "sea", "edge", "glow" }) do T.MINE.map[name] = {} end
T.MINE.colours.amber = T.THEMES[1].colours.amber
local function mix()
	local c, map = T.MINE.colours, T.MINE.map
	for _, name in ipairs(ASKED) do set(c[name], T.RGB(T.MyColour(name))) end
	set(map.glow, T.RGB(T.MyColour("glow")))
	local from, pins
	for _, t in ipairs(T.THEMES) do
		if same(T.MyColour("map"), partOf(t, "map")) then from = t.map end
		if same(c.pin, partOf(t, "pin")) then pins = t.colours end
	end
	-- the map: an opened zone's art is brighter than the continents'; edge is the art's own rim (a grey of 0.42) in the tint
	map.own = from and from.own or nil
	local m = T.MyColour("map")
	for i = 1, 3 do
		local v = math.max(0.03, m[i]) -- (black would leave no land to see)
		map.tint[i], map.zone[i] = from and from.tint[i] or v, from and from.zone[i] or math.min(1, v * 1.55)
		map.sea[i] = from and from.sea[i] or v * (i == 1 and 0.30 or i == 2 and 0.328 or 0.348)
		map.edge[i] = from and from.edge[i] or v * 0.42
	end
	-- a paused pin: the pin's colour, greyer and darker; of a dark one, greyer and lighter
	if pins then c.rest = pins.rest or pins.muted
	else
		local p = c.pin
		local grey = 0.3 * p[1] + 0.59 * p[2] + 0.11 * p[3]
		if grey < 0.35 then grey = grey + 0.7 end
		set(DULL, p[1] * 0.24 + grey * 0.36, p[2] * 0.24 + grey * 0.36, p[3] * 0.24 + grey * 0.36)
		c.rest = DULL
	end
	T.MINE.ring = contrast(c.pin, SAME.white) < 1.6 or nil
	-- dark or white, whichever can be read there
	c.onaccent, c.onpin, c.onrest, c.onmuted, c.veil = inkOn(c.accent), inkOn(c.pin), inkOn(c.rest), inkOn(c.muted), inkOn(c.glass)
	if pins then c.onrest = SAME.ink end
	c.pinrim, c.restrim = c.onpin, c.onrest
	c.knob = contrast(c.accent, SAME.white) < 1.2 and SAME.ink or SAME.white
	c.word = contrast(c.accent, c.glass) < 2.5 and c.text or c.accent
	for i = 1, 3 do SEEN[i] = map.tint[i] * 0.6 end -- (the art is about so bright)
	c.mapveil = inkOn(SEEN)
end

-- The saved theme, on all there is; only colours change, so also in a fight. T.stamp goes up with every change (the Map tab lays its picture
-- anew then). What a colour was is remembered as numbers: the own theme's tables stay the same ones.
T.stamp = 0
local worlds = setmetatable({}, { __mode = "k" }) -- the texts of T.WorldText
local drawn, moved = {}, {}
local function shadow(fs) fs:SetShadowColor(0, 0, 0, named[fs] and light(T.C[named[fs]] or SAME.white) < 0.18 and 0 or 0.6) end
local function note() -- -> whether a colour is another than when this was last asked; moved[name]: that one
	local any = false
	for name, c in pairs(T.C) do
		local d = drawn[name]
		if not d then
			d = {}
			drawn[name] = d
		end
		moved[name] = not (d[1] == c[1] and d[2] == c[2] and d[3] == c[3])
		if moved[name] then
			any = true
			set(d, c[1], c[2], c[3])
		end
	end
	return any
end
note()
function T.ApplyTheme()
	local key, theme, was = W.db and W.db.theme, T.THEMES[1], T.theme
	for _, t in ipairs(T.CHOICES) do if t.key == key then theme = t end end
	if theme == was and theme ~= T.MINE then return end
	local own = T.MINE.map.own
	if theme == T.MINE then mix() end
	use(theme)
	if not note() and theme == was and own == theme.map.own then return end
	T.stamp = T.stamp + 1
	faint.red = theme == T.MINE and contrast(T.C.red, T.C.glass) < 3 or nil
	faint.amber = theme == T.MINE and contrast(T.C.amber, T.C.glass) < 3 or nil
	for o, name in pairs(named) do
		if moved[name] or (name == "accent" and moved.word) then put(o, name, alphas[o]) end
		if faint[name] or signs[o] then if texts[o] then shade(o) end end
	end
	for fs in pairs(worlds) do shadow(fs) end
end
W.OnLogin(T.ApplyTheme) -- (the first of this window's, before anything is drawn)

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

local INTER = { regular = MEDIA .. "fonts\\Inter-Regular.ttf", medium = MEDIA .. "fonts\\Inter-Medium.ttf", bold = MEDIA .. "fonts\\Inter-Bold.ttf" }

-- Inter is Latin only: a Russian, Korean or Chinese client, and a name in another script, take the game's font
local function fontFor(text, weight)
	local L = W.Locale
	local script = L and L.ScriptFont and L.ScriptFont(text)
	if script then return script end
	if L and L.font then return L.font end
	-- (a dash, a dot or a quote is not another script)
	if type(text) == "string" and L and L.CanDraw and not L.CanDraw((text:gsub("\226\128.", ""))) then
		return STANDARD_TEXT_FONT or "Fonts\\ARIALN.TTF"
	end
	return INTER[weight or "medium"] or INTER.medium
end

function T.SetFont(fs, size, weight)
	local px = T.SIZE[size] or tonumber(size) or T.SIZE.body
	local path = fontFor(fs.glassText, weight)
	fs.glassPx, fs.glassWeight = px, weight
	if fs.glassFont == path and fs.glassDrawn == px then return end
	fs.glassFont, fs.glassDrawn = path, px
	local ok, set = pcall(fs.SetFont, fs, path, px, "")
	if not ok or set == false then pcall(fs.SetFont, fs, "Fonts\\ARIALN.TTF", px, "") end
end

-- a one-line text steps its size down (to min) until it fits its room
local function fit(fs)
	if not fs.glassRoom then return end
	local px = fs.glassPx
	T.SetFont(fs, px, fs.glassWeight)
	local wide = fs.GetUnboundedStringWidth or fs.GetStringWidth
	local at = px
	while at > fs.glassMin do
		local w = W.Num(wide(fs))
		if not w or w <= fs.glassRoom then break end
		at = at - 1
		T.SetFont(fs, at, fs.glassWeight)
	end
	fs.glassPx = px
end

local function setText(fs, text)
	text = text == nil and "" or tostring(text)
	if fs.glassText == text then return end
	fs.glassText = text
	T.SetFont(fs, fs.glassPx, fs.glassWeight)
	fs.glassSet(fs, text)
	fit(fs)
end

-- T.Text(parent, size, colour, justify, weight): a font string whose SetText picks a font that has the letters
function T.Text(parent, size, colour, justify, weight, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	T.SetFont(fs, size, weight)
	fs.glassSet = fs.SetText
	fs.SetText = setText
	fs:SetJustifyH(justify or "LEFT")
	texts[fs] = true
	T.Colour(fs, colour or "text")
	return fs
end

-- keeps fs on one line inside room, smaller where it must be (never under min)
function T.Fit(fs, room, min)
	fs:SetWordWrap(false)
	fs:SetWidth(room)
	fs.glassRoom, fs.glassMin = room, min or T.SIZE.caption - 1
	fit(fs)
	return fs
end

-- The game loads a font file on its first use. Words set before it is there are drawn blank, and stay so until they are
-- set again: so every text is set again shortly after login and after the window opens.
function T.Redraw()
	for fs in pairs(texts) do
		local text = fs.glassText
		if text and text ~= "" then
			fs.glassFont = nil -- (the font is given again too)
			T.SetFont(fs, fs.glassPx, fs.glassWeight)
			fs.glassSet(fs, "")
			fs.glassSet(fs, text)
			fit(fs)
		end
	end
end
function T.RedrawSoon()
	for _, wait in ipairs({ 0, 0.5, 2 }) do W.After(wait, T.Redraw) end
end
-- each weight is asked for at login, so it is there before the window first opens
W.OnLogin(function()
	local f = CreateFrame("Frame", nil, UIParent)
	f:Hide()
	for weight in pairs(INTER) do T.Text(f, "body", "text", "LEFT", weight):SetText("Wride") end
	T.RedrawSoon()
	W.After(10, T.Redraw)
end)

-- for words drawn over the game world: a soft shadow (none under dark words, which it would smear)
function T.WorldText(fs)
	fs:SetShadowOffset(1, -1)
	worlds[fs] = true
	shadow(fs)
	return fs
end

---------------------------------------------------------------------------
-- The glass surface: up to three still textures, each cut in nine
---------------------------------------------------------------------------

local CUT = { 0, 0.25, 0.75, 1 }

local function nine(frame, file, corner, layer, sub)
	local s = { parts = {} }
	for row = 1, 3 do
		for col = 1, 3 do
			local t = frame:CreateTexture(nil, layer, nil, sub)
			t:SetTexture(MEDIA .. "glass\\" .. file)
			t:SetTexCoord(CUT[col], CUT[col + 1], CUT[row], CUT[row + 1])
			s.parts[#s.parts + 1] = t
			local left, right = col < 3 and "LEFT" or "RIGHT", col > 1 and "RIGHT" or "LEFT"
			local top, bottom = row < 3 and "TOP" or "BOTTOM", row > 1 and "BOTTOM" or "TOP"
			-- a corner hangs on its own corner; an edge and the middle stretch between them
			local x1 = col == 1 and 0 or (col == 2 and corner or -corner)
			local x2 = col == 1 and corner or (col == 2 and -corner or 0)
			local y1 = row == 1 and 0 or (row == 2 and -corner or corner)
			local y2 = row == 1 and -corner or (row == 2 and corner or 0)
			t:SetPoint("TOPLEFT", frame, top .. left, x1, y1)
			t:SetPoint("BOTTOMRIGHT", frame, bottom .. right, x2, y2)
		end
	end
	function s.SetColor(_, c, alpha)
		for _, t in ipairs(s.parts) do T.Colour(t, c, alpha) end
	end
	function s.SetShown(_, on)
		for _, t in ipairs(s.parts) do if on then t:Show() else t:Hide() end end
	end
	return s
end

-- T.Surface(frame, colour, alpha, corner, plain): the fill with its rim; plain: no rim. corner: at most half the height.
function T.Surface(frame, colour, alpha, corner, plain)
	local s = { fill = nine(frame, "fill", corner, "BACKGROUND", 0) }
	s.fill:SetColor(colour, alpha)
	if not plain then
		s.rim = nine(frame, "rim", corner, "BORDER", 1)
		s.rim:SetColor("veil", 0.22)
	end
	function s.SetColor(_, c, a) s.fill:SetColor(c, a) end
	function s.SetShown(_, on)
		s.fill:SetShown(on)
		if s.rim then s.rim:SetShown(on) end
	end
	return s
end

-- T.Ring(frame, colour, alpha, corner): a line round the frame, as strong on every side (a rim is lit from above)
function T.Ring(frame, colour, alpha, corner)
	local s = nine(frame, "ring", corner, "OVERLAY", 1)
	s:SetColor(colour, alpha)
	return s
end
-- T.Frame(frame, colour, corner): covers what lies outside the frame's round corners, to round off a picture under it
function T.Frame(frame, colour, corner)
	local s = nine(frame, "frame", corner, "ARTWORK", 7)
	s:SetColor(colour)
	return s
end

-- The see-through panels (the window, a notice, the big button): their fill follows the opacity in Settings
local panels = {}
-- db.glass: how much of the world shows through, in percent (0 to 60)
function T.GlassShare()
	local g = W.Num(W.db and W.db.glass) or 20
	return math.max(0, math.min(60, g)) / 100
end
function T.Glass(frame, corner)
	local s = T.Surface(frame, "glass", 1 - T.GlassShare(), corner or 16)
	s.sheen = nine(frame, "sheen", corner or 16, "BACKGROUND", 1)
	s.sheen:SetColor("white", 0.13)
	s.rim:SetColor("veil", 0.42)
	local set = s.SetShown
	function s.SetShown(self, on)
		set(self, on)
		s.sheen:SetShown(on)
	end
	panels[#panels + 1] = s
	return s
end
function T.ApplyGlass()
	for _, s in ipairs(panels) do s.fill:SetColor("glass", 1 - T.GlassShare()) end
end
W.OnLogin(T.ApplyGlass)

---------------------------------------------------------------------------
-- The screen, tips
---------------------------------------------------------------------------

-- The largest scale at which a box w x h takes no more than its share of the screen: small on a screen 800 units tall
-- or less, big on one of 1080 or more, in between on the others; nil while the screen's size is not known.
function T.ScreenShare(w, h, small, big)
	local ok, sw, sh = pcall(function() return UIParent:GetWidth(), UIParent:GetHeight() end)
	sw, sh = ok and W.Num(sw) or nil, ok and W.Num(sh) or nil
	if not (sw and sh and sw > 0 and sh > 0) then return nil end
	big = big or small
	local k = math.max(0, math.min(1, (sh - 800) / 280))
	return math.min((small[1] + (big[1] - small[1]) * k) * sw / w, (small[2] + (big[2] - small[2]) * k) * sh / h)
end

function T.TipShow(owner, title, lines, anchor)
	local tip = GameTooltip
	if not tip or type(title) ~= "string" or title == "" then return end
	tip:SetOwner(owner, anchor or "ANCHOR_TOP")
	local r, g, b = T.RGB(onDark("text"))
	tip:SetText(title, r, g, b, 1, true)
	for _, line in ipairs(type(lines) == "table" and lines or { lines }) do
		local text, colour = line, "muted"
		if type(line) == "table" then text, colour = line[1], line[2] end
		if type(text) == "string" and text ~= "" then
			r, g, b = T.RGB(onDark(colour))
			tip:AddLine(text, r, g, b, true)
		end
	end
	tip:Show()
end
function T.TipHide(owner)
	local tip = GameTooltip
	if tip and (not tip.IsOwned or tip:IsOwned(owner)) then tip:Hide() end
end
-- T.Tip(frame, title, text): either may be a function
function T.Tip(frame, title, text)
	frame:HookScript("OnEnter", function(self)
		local a, b = title, text
		if type(a) == "function" then a = a(self) end
		if type(b) == "function" then b = b(self) end
		T.TipShow(self, a, b)
	end)
	frame:HookScript("OnLeave", function(self) T.TipHide(self) end)
end
