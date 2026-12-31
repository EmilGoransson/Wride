-- Module: Glass.Theme
-- Purpose: the look: the colour themes, fonts, text and the still glass surface (fill, sheen, rim). No animation, no OnUpdate.
-- API: W.Theme (T): T.SIZE, T.THEMES, T.theme, T.C, T.RGB, T.Code, T.Colour, T.ApplyTheme, T.SetFont, T.Text, T.Fit, T.Redraw, T.RedrawSoon,
--   T.WorldText, T.Surface, T.Glass, T.ApplyGlass, T.ScreenShare, T.Tip, T.TipShow, T.TipHide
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

-- the same in every theme. white: light on the glass (rims, sheen, overlays, rings), never words
local SAME = { white = { 1, 1, 1 }, ink = { 0.05, 0.07, 0.11 }, red = { 1.00, 0.42, 0.42 } }
-- In the order of Settings, the default first. colours: text: the main text; muted: the quiet one; glass: the panels; accent: the one
-- accent; amber: a warning; pin, rest: a Warlock on the map, free or paused (without one: the accent, muted).
-- map: the tint of the continents' art (dim, so the pins stand out) and of an opened zone's (brighter, so its roads and names can be
-- read), with own: over the art's own colours, not over grey; the sea where there is no art; edge: the sea that goes on past the
-- continents' art, as the tinted art has it at its rim; the glow of the zone under the pointer (added to the map three times: deeper
-- than the accent, or it would turn white).
-- ring: the player's own dot has a ring, for a theme whose pins are nearly as white. The keys are Core/Base.lua's THEME_IDS too.
-- (Shadow is saved as "violet": Wuber had a "shadow" of its own, and who once chose that starts in the default)
T.THEMES = {
	{ key = "blue", name = "Wride Blue",
		colours = { text = { 1, 1, 1 }, muted = { 0.70, 0.74, 0.82 }, glass = { 0.07, 0.085, 0.12 }, accent = { 0.36, 0.66, 1.00 }, amber = { 1.00, 0.76, 0.36 } },
		map = { tint = { 0.50, 0.58, 0.72 }, zone = { 0.78, 0.90, 1.00 }, sea = { 0.15, 0.19, 0.25 }, edge = { 0.210, 0.244, 0.302 }, glow = { 0.16, 0.48, 1.00 } } },
	{ key = "forever", name = "WoW Forever",
		colours = { text = { 1, 0.945, 0.816 }, muted = { 0.824, 0.741, 0.58 }, glass = { 0.121, 0.074, 0.034 }, accent = { 0.949, 0.741, 0.239 },
			amber = { 1, 0.58, 0.251 }, pin = { 0.384, 0.722, 1 } },
		map = { own = true, tint = { 0.58, 0.58, 0.58 }, zone = { 0.82, 0.82, 0.82 }, sea = { 0.13, 0.19, 0.20 }, edge = { 0.312, 0.235, 0.110 }, glow = { 1.00, 0.52, 0.08 } } },
	{ key = "violet", name = "Shadow",
		colours = { text = { 1, 1, 1 }, muted = { 0.765, 0.714, 0.847 }, glass = { 0.089, 0.058, 0.14 }, accent = { 0.725, 0.561, 1 }, amber = { 1.00, 0.76, 0.36 },
			rest = { 0.52, 0.49, 0.57 } },
		map = { tint = { 0.55, 0.49, 0.72 }, zone = { 0.86, 0.76, 1.00 }, sea = { 0.17, 0.16, 0.25 }, edge = { 0.231, 0.206, 0.302 }, glow = { 0.45, 0.20, 1.00 } } },
	{ key = "moon", name = "Moonlight", ring = true,
		colours = { text = { 1, 1, 1 }, muted = { 0.671, 0.69, 0.733 }, glass = { 0.078, 0.085, 0.105 }, accent = { 0.835, 0.871, 0.925 }, amber = { 1.00, 0.76, 0.36 },
			rest = { 0.42, 0.44, 0.49 } },
		map = { tint = { 0.56, 0.58, 0.63 }, zone = { 0.88, 0.90, 0.94 }, sea = { 0.17, 0.19, 0.22 }, edge = { 0.235, 0.244, 0.265 }, glow = { 0.28, 0.38, 0.58 } } },
}
T.C = {} -- the colours now
local function use(theme) -- T.theme: the one in use
	T.theme = theme
	for name, c in pairs(SAME) do T.C[name] = c end
	for name, c in pairs(theme.colours) do T.C[name] = c end
	T.C.pin, T.C.rest = theme.colours.pin or T.C.accent, theme.colours.rest or T.C.muted
end
use(T.THEMES[1])

-- T.RGB("muted" | { r, g, b[, a] } [, alpha]) -> r, g, b, a
function T.RGB(c, alpha)
	c = type(c) == "table" and c or T.C[c] or T.C.white
	return c[1], c[2], c[3], alpha or c[4] or 1
end
-- the colour as a chat code
function T.Code(c)
	local r, g, b = T.RGB(c)
	return ("|cff%02x%02x%02x"):format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)
end

-- What each text and texture was last given, by name, so that another theme recolours what is already there. (The game keeps every
-- one it made, so nothing on the screen is forgotten.)
local named, alphas = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local function put(o, c, alpha) (o.SetTextColor or o.SetVertexColor)(o, T.RGB(c, alpha)) end
-- T.Colour(text or texture, "muted" | { r, g, b[, a] } [, alpha]): the only way they are coloured. A table stays as it is in every theme
function T.Colour(o, c, alpha)
	named[o] = type(c) ~= "table" and (c or "white") or nil
	alphas[o] = alpha
	put(o, c, alpha)
end
-- the saved theme, on all there is; only colours change, so also in a fight
function T.ApplyTheme()
	local key, theme = W.db and W.db.theme, T.THEMES[1]
	for _, t in ipairs(T.THEMES) do if t.key == key then theme = t end end
	if theme == T.theme then return end
	use(theme)
	for o, name in pairs(named) do put(o, name, alphas[o]) end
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

local texts = setmetatable({}, { __mode = "k" }) -- every font string made here, for T.Redraw

-- T.Text(parent, size, colour, justify, weight): a font string whose SetText picks a font that has the letters
function T.Text(parent, size, colour, justify, weight, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	T.SetFont(fs, size, weight)
	fs.glassSet = fs.SetText
	fs.SetText = setText
	fs:SetJustifyH(justify or "LEFT")
	T.Colour(fs, colour or "text")
	texts[fs] = true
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

-- for words drawn over the game world: a soft shadow
function T.WorldText(fs)
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.6)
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

-- T.Surface(frame, colour, alpha, corner, plain, over): the fill with its rim; plain: no rim; over: a frame of the same size that has
-- the rim. corner: at most half the height.
function T.Surface(frame, colour, alpha, corner, plain, over)
	local s = { fill = nine(frame, "fill", corner, "BACKGROUND", 0) }
	s.fill:SetColor(colour, alpha)
	if not plain then
		s.rim = nine(over or frame, "rim", corner, "BORDER", 1)
		s.rim:SetColor("white", 0.22)
	end
	function s.SetColor(_, c, a) s.fill:SetColor(c, a) end
	function s.SetShown(_, on)
		s.fill:SetShown(on)
		if s.rim then s.rim:SetShown(on) end
	end
	return s
end

-- The see-through panels (the window, a notice, the big button): their fill follows the opacity in Settings
local panels = {}
-- db.glass: how much of the world shows through, in percent (0 to 60)
function T.GlassShare()
	local g = W.Num(W.db and W.db.glass) or 20
	return math.max(0, math.min(60, g)) / 100
end
function T.Glass(frame, corner, over)
	local s = T.Surface(frame, "glass", 1 - T.GlassShare(), corner or 16, nil, over)
	s.sheen = nine(frame, "sheen", corner or 16, "BACKGROUND", 1)
	s.sheen:SetColor("white", 0.13)
	s.rim:SetColor("white", 0.42)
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
	local r, g, b = T.RGB("text")
	tip:SetText(title, r, g, b, 1, true)
	for _, line in ipairs(type(lines) == "table" and lines or { lines }) do
		local text, colour = line, "muted"
		if type(line) == "table" then text, colour = line[1], line[2] end
		if type(text) == "string" and text ~= "" then
			r, g, b = T.RGB(colour)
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
