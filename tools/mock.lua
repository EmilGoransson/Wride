-- A small WoW client for tests: frames with real rectangles, scripts, a clock, and combat lockdown for protected frames.
-- local M = dofile("tools/mock.lua"); M.load(dir, toc) -> W; M.login(); M.run(seconds); M.fire(event, ...); M.combat(true | false)
C_Map, C_MapExplorationInfo, CreateVector2D = nil, nil, nil -- (M.map gives them)
local M = { frames = {}, errors = {}, blocked = {}, now = 1000, texts = {}, unknown = {} }

-- every error a pcall in the addon catches is kept (the addon itself hides most of them)
function pcall(fn, ...)
	local args, n, where = { ... }, select("#", ...), nil
	local r = { xpcall(function() return fn(unpack(args, 1, n)) end, function(e) where = debug.traceback("", 2) return e end) }
	if not r[1] then M.errors[#M.errors + 1] = tostring(r[2]) .. (where or "") end
	return unpack(r, 1, table.maxn(r))
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local lockdown = false
local Methods = {}
local GUARDED = { Show = 1, Hide = 1, SetShown = 1, SetPoint = 1, ClearAllPoints = 1, SetAllPoints = 1, SetSize = 1, SetWidth = 1, SetHeight = 1, SetScale = 1,
	SetAttribute = 1, SetFrameStrata = 1, SetFrameLevel = 1, EnableMouse = 1, SetParent = 1, StartMoving = 1, StopMovingOrSizing = 1, RegisterForClicks = 1 }
local NOOP = {}
for name in ([[SetClampedToScreen SetMovable RegisterForDrag RegisterForClicks SetToplevel SetAutoFocus SetMaxLetters SetNumeric EnableMouseWheel
	HighlightText SetTextInsets SetMultiLine SetCountInvisibleLetters EnableKeyboard SetPropagateKeyboardInput SetJustifyV SetMaxLines SetNonSpaceWrap SetSpacing
	SetShadowOffset SetHitRectInsets RegisterUnitEvent UnregisterAllEvents SetClipsChildren SetUserPlaced
	SetDontSavePosition Raise Lower SetIgnoreParentScale SetSnapToPixelGrid SetTexelSnappingBias LockHighlight UnlockHighlight SetHyperlinksEnabled
	SetPassThroughButtons SetMouseClickEnabled SetMouseMotionEnabled SetFlattensRenderLayers SetIgnoreParentAlpha]]):gmatch("%S+") do NOOP[name] = function() end end

local meta = { __index = function(self, k)
	if type(k) ~= "string" then return nil end
	local m = Methods[k] or NOOP[k]
	if not m then
		-- a method the game does not have: nil, as there; remembered, so a test can say so
		if k:match("^[A-Z]%l+[A-Z]") then M.unknown[k] = true end
		return nil
	end
	if GUARDED[k] and self.kind ~= "texture" and self.kind ~= "font" then
		return function(f, ...)
			if lockdown and f.protected then M.blocked[#M.blocked + 1] = k .. " on " .. tostring(f.name) error("ADDON_ACTION_BLOCKED " .. k .. " " .. tostring(f.name), 2) end
			return m(f, ...)
		end
	end
	return m
end }

local function new(kind, name, parent, template)
	local f = setmetatable({ kind = kind, name = name, parent = parent, points = {}, w = 0, h = 0, shown = true, scale = 1, alpha = 1, scripts = {}, attrs = {},
		events = {}, kids = {}, level = parent and (parent.level or 0) + 1 or 0, color = { 1, 1, 1, 1 }, text = nil }, meta)
	f.protected = template and tostring(template):find("Secure") and true or nil
	if parent then parent.kids[#parent.kids + 1] = f end
	if name then rawset(_G, name, f) end
	M.frames[#M.frames + 1] = f
	return f
end

local ANCHOR = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
	BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }

local function charWidth(px) return px * 0.55 end
local function textWidth(f) return #((f.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\128-\191]", "")) * charWidth(f.px or 12) end
local function eff(f) local s = 1 while f do s = s * f.scale f = f.parent end return s end

-- the rectangle in screen units: left, bottom, width, height; nil while it has no place
local function rect(f, depth)
	depth = depth or 0
	if f == UIParent then return 0, 0, 1366, 768 end
	if depth > 40 then error("anchor loop") end
	local s = eff(f)
	local xs, ys = {}, {}
	for _, p in ipairs(f.points) do
		local l, b, w, h = rect(p[2], depth + 1)
		if not l then return nil end
		local a, r = ANCHOR[p[1]], ANCHOR[p[3]]
		local x, y = l + w * r[1] + p[4] * s, b + h * r[2] + p[5] * s
		if not (p[1] == "TOP" or p[1] == "BOTTOM" or p[1] == "CENTER") or #f.points == 1 then xs[a[1]] = x end
		if not (p[1] == "LEFT" or p[1] == "RIGHT" or p[1] == "CENTER") or #f.points == 1 then ys[a[2]] = y
		elseif p[1] ~= "CENTER" then ys[0.5] = y end -- (between two sides: the middle, while no other point says more)
	end
	if #f.points == 0 then return nil end
	local w, h = f.w * s, f.h * s
	if f.kind == "font" then
		local tw, lines = textWidth(f) * s, 1
		if f.wrap ~= false and w > 0 and tw > w then lines = math.ceil(tw / w) end
		if f.maxLines and f.maxLines > 0 then lines = math.min(lines, f.maxLines) end
		if w == 0 then w = tw end
		if h == 0 then h = (f.text or "") == "" and 0 or lines * (f.px or 12) * 1.2 * s end
	end
	if xs[0] and xs[1] then w = xs[1] - xs[0] end
	if ys[0] and ys[1] then h = ys[1] - ys[0] end
	local l = xs[0] or (xs[1] and xs[1] - w) or (xs[0.5] and xs[0.5] - w / 2)
	local b = ys[0] or (ys[1] and ys[1] - h) or (ys[0.5] and ys[0.5] - h / 2)
	if not l or not b then return nil end
	-- a scroll frame's child hangs from its top left
	return l, b, w, h
end
M.rect = rect

local function visible(f) while f do if not f.shown then return false end f = f.parent end return true end
M.visible = visible
local function runScript(f, name, ...)
	local fn = f.scripts[name]
	if fn then fn(f, ...) end
	for _, h in ipairs(f.hooks and f.hooks[name] or {}) do h(f, ...) end
end
M.script = runScript
local function shownTree(f, name)
	runScript(f, name)
	for _, k in ipairs(f.kids) do if k.shown then shownTree(k, name) end end
end

function Methods.Show(f) if not f.shown then f.shown = true if visible(f) then shownTree(f, "OnShow") end end end
function Methods.Hide(f) if f.shown then local v = visible(f) f.shown = false if v then shownTree(f, "OnHide") end end end
function Methods.SetShown(f, on) if on then Methods.Show(f) else Methods.Hide(f) end end
function Methods.IsShown(f) return f.shown end
Methods.IsVisible = visible
function Methods.SetPoint(f, p, rel, relp, x, y)
	if type(rel) == "number" then x, y, rel, relp = rel, relp, nil, nil end
	if type(rel) == "string" then rel = _G[rel] end
	if type(relp) == "number" then x, y, relp = relp, x, nil end
	assert(ANCHOR[p], "bad point " .. tostring(p))
	rel = rel or f.parent or UIParent
	assert(type(rel) == "table" and rel.points, "bad anchor")
	for i, q in ipairs(f.points) do if q[1] == p then table.remove(f.points, i) break end end
	f.points[#f.points + 1] = { p, rel, relp or p, x or 0, y or 0 }
	-- what a protected frame hangs from is protected too
	local r = f.protected and rel
	while r and r ~= UIParent do r.protected = r.protected or "anchor" r = r.parent end
end
function Methods.SetAllPoints(f, o) f.points = {} o = (type(o) == "table" and o) or f.parent Methods.SetPoint(f, "TOPLEFT", o) Methods.SetPoint(f, "BOTTOMRIGHT", o) end
function Methods.ClearAllPoints(f)
	for _, p in ipairs(f.points) do local r = p[2] while r and r ~= UIParent do if r.protected == "anchor" then r.protected = nil end r = r.parent end end
	f.points = {}
end
function Methods.GetPoint(f, i) local p = f.points[i or 1] if p then return unpack(p) end end
function Methods.GetNumPoints(f) return #f.points end
function Methods.SetSize(f, w, h) f.w, f.h = w, h end
function Methods.SetWidth(f, w) f.w = w end
function Methods.SetHeight(f, h) f.h = h end
local function side(i) return function(f)
	local l, b, w, h = rect(f)
	if not l then return nil end
	local s = eff(f)
	return ({ l, l + w, b, b + h, w, h })[i] / s
end end
Methods.GetLeft, Methods.GetRight, Methods.GetBottom, Methods.GetTop = side(1), side(2), side(3), side(4)
function Methods.GetWidth(f) return side(5)(f) or f.w end
function Methods.GetHeight(f) return side(6)(f) or f.h end
function Methods.GetSize(f) return Methods.GetWidth(f), Methods.GetHeight(f) end
function Methods.GetCenter(f) local l, b, w, h = rect(f) if l then local s = eff(f) return (l + w / 2) / s, (b + h / 2) / s end end
function Methods.SetScale(f, s) assert(s > 0) f.scale = s end
function Methods.GetScale(f) return f.scale end
Methods.GetEffectiveScale = eff
function Methods.SetAlpha(f, a) f.alpha = a end
function Methods.GetAlpha(f) return f.alpha end
function Methods.GetEffectiveAlpha(f) local a = 1 while f do a = a * f.alpha f = f.parent end return a end
function Methods.SetFrameStrata(f, s) f.strata = s end
function Methods.GetFrameStrata(f) while f do if f.strata then return f.strata end f = f.parent end return "MEDIUM" end
function Methods.SetFrameLevel(f, n) -- (its children keep their distance, as in the game)
	local by = n - f.level
	f.level = n
	for _, k in ipairs(f.kids) do if k.kind ~= "texture" and k.kind ~= "font" then Methods.SetFrameLevel(k, k.level + by) end end
end
function Methods.GetFrameLevel(f) return f.level end
function Methods.GetParent(f) return f.parent end
function Methods.SetParent(f, p) f.parent = p end
function Methods.GetName(f) return f.name end
function Methods.GetObjectType(f) return f.kind end
function Methods.IsObjectType(f, k) return f.kind == k end
function Methods.GetChildren(f) local t = {} for _, k in ipairs(f.kids) do if k.kind ~= "texture" and k.kind ~= "font" then t[#t + 1] = k end end return unpack(t) end
function Methods.SetScript(f, n, fn) f.scripts[n] = fn end
function Methods.GetScript(f, n) return f.scripts[n] end
function Methods.HasScript() return true end
function Methods.HookScript(f, n, fn) f.hooks = f.hooks or {} f.hooks[n] = f.hooks[n] or {} table.insert(f.hooks[n], fn) end
function Methods.SetAttribute(f, k, v) f.attrs[k] = v end
function Methods.GetAttribute(f, k) return f.attrs[k] end
function Methods.RegisterEvent(f, e) f.events[e] = true end
function Methods.UnregisterEvent(f, e) f.events[e] = nil end
function Methods.IsEventRegistered(f, e) return f.events[e] == true end
function Methods.IsMouseOver(f) return M.mouse == f end
function Methods.IsProtected(f) return f.protected ~= nil end
function Methods.EnableMouse(f, on) f.mouse = on end
function Methods.IsMouseEnabled(f) return f.mouse == true or f.kind == "Button" or f.kind == "EditBox" end
function Methods.StartMoving() end
function Methods.StopMovingOrSizing() end
function Methods.CreateTexture(f, name, layer, _, sub) local t = new("texture", name, f) t.layer, t.sub = layer, sub return t end
function Methods.SetDrawLayer(f, layer, sub) f.layer, f.sub = layer, sub end
function Methods.CreateFontString(f, name, layer) local t = new("font", name, f) t.layer = layer return t end
function Methods.CreateAnimationGroup() M.animated = true error("animation") end
function Methods.SetTexture(f, t) f.file = t return true end
function Methods.GetTexture(f) return f.file end
function Methods.SetTexCoord(f, ...) f.coord = { ... } end
function Methods.SetColorTexture(f, ...) f.file, f.color, f.gradient = "color", { ... }, nil end
function Methods.SetBlendMode(f, mode) f.blend = mode end
function Methods.SetVertexColor(f, ...) f.color, f.gradient = { ... }, nil end
-- (min: the bottom or the left end, as in the game)
function Methods.SetGradient(f, way, min, max)
	assert((way == "VERTICAL" or way == "HORIZONTAL") and min.r and max.r, "SetGradient")
	f.gradient = { way, min, max }
	f.color = { min.r, min.g, min.b, min.a }
end
function Methods.SetDesaturated(f, on) f.desaturated = on end
function Methods.SetText(f, t) assert(t == nil or type(t) == "string" or type(t) == "number", "SetText " .. type(t)) f.text = t and tostring(t) or "" if f.kind == "EditBox" then runScript(f, "OnTextChanged", false) end end
function Methods.GetText(f) return f.text or "" end
function Methods.SetFormattedText(f, ...) f.text = string.format(...) end
function Methods.SetFont(f, p, px) f.font, f.px = p, px return true end
function Methods.GetFont(f) return f.font, f.px, "" end
function Methods.SetTextColor(f, ...) f.color = { ... } end
function Methods.SetShadowColor(f, ...) f.shadow = { ... } end
function Methods.GetTextColor(f) return unpack(f.color) end
function Methods.SetJustifyH(f, j) f.justify = j end
function Methods.SetWordWrap(f, on) f.wrap = on end
function Methods.SetMaxLines(f, n) f.maxLines = n end
function Methods.GetStringWidth(f) return textWidth(f) end
Methods.GetUnboundedStringWidth = Methods.GetStringWidth
function Methods.GetStringHeight(f) local s = eff(f) local _, _, _, h = rect(f) return h and h / s or ((f.text or "") == "" and 0 or (f.px or 12) * 1.2) end
function Methods.IsTruncated(f) return f.w > 0 and textWidth(f) > f.w end
function Methods.SetFocus(f) M.focus = f end
function Methods.ClearFocus(f) if M.focus == f then M.focus = nil runScript(f, "OnEditFocusLost") end end
function Methods.HasFocus(f) return M.focus == f end
function Methods.SetScrollChild(f, c) f.child = c c.parent = f c.points = { { "TOPLEFT", f, "TOPLEFT", 0, 0 } } end
function Methods.SetVerticalScroll(f, y) f.child.points[1][5] = y end
function Methods.GetVerticalScroll(f) return f.child.points[1][5] end
function Methods.SetEnabled(f, on) f.disabled = not on end
function Methods.Enable(f) f.disabled = nil end
function Methods.Disable(f) f.disabled = true end
function Methods.IsEnabled(f) return not f.disabled end

---------------------------------------------------------------------------
-- The game
---------------------------------------------------------------------------

UIParent = new("Frame", "UIParent")
UIParent.w, UIParent.h = 1366, 768
WorldFrame = new("Frame", "WorldFrame", UIParent)
Minimap = new("Frame", "Minimap", UIParent)
Minimap:SetSize(140, 140)
Minimap:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -20, -20)
WorldMapFrame = new("Frame", "WorldMapFrame", UIParent)
WorldMapFrame.shown = false
TradeFrame = new("Frame", "TradeFrame", UIParent)
TradeFrame:SetSize(384, 512)
TradeFrame:SetPoint("LEFT", UIParent, "LEFT", 20, 0)
TradeFrame.shown = false
GameTooltip = new("GameTooltip", "GameTooltip", UIParent)
GameTooltip.SetOwner = function(self, o, anchor) self.owner, self.anchor, self.lines = o, anchor, {} end
GameTooltip.IsOwned = function(self, o) return self.owner == o end
GameTooltip.AddLine = function(self, t) assert(type(t) == "string") self.lines[#self.lines + 1] = t end
GameTooltip.SetText = function(self, t) assert(type(t) == "string") self.lines = { t } end
function CreateColor(r, g, b, a) return { r = r, g = g, b = b, a = a } end
function CreateFrame(kind, name, parent, template) return new(kind, name, parent, template) end

local timers = {}
C_Timer = {
	After = function(s, fn) timers[#timers + 1] = { at = M.now + s, fn = fn } end,
	NewTicker = function(s, fn, n) local t = { at = M.now + s, fn = fn, every = s, left = n } t.Cancel = function() t.dead = true end timers[#timers + 1] = t return t end,
	NewTimer = function(s, fn) local t = { at = M.now + s, fn = fn } t.Cancel = function() t.dead = true end timers[#timers + 1] = t return t end,
}
local quiet = {}
setmetatable(_G, { __index = function(_, k) if type(k) == "string" and (k:match("^C_") or k == "Enum") then
	quiet[k] = quiet[k] or setmetatable({}, { __index = function() return k == "Enum" and {} or function() return nil end end })
	return quiet[k]
end end })
unpack = unpack or table.unpack
local function bits(op) return function(a, b) local r, p = 0, 1 a, b = a % 2 ^ 32, b % 2 ^ 32 while a > 0 or b > 0 do local x, y = a % 2, b % 2 if op(x, y) then r = r + p end a, b, p = (a - x) / 2, (b - y) / 2, p * 2 end return r end end
bit = { band = bits(function(x, y) return x + y == 2 end), bor = bits(function(x, y) return x + y > 0 end), bxor = bits(function(x, y) return x ~= y end),
	lshift = function(a, n) return a * 2 ^ n % 2 ^ 32 end, rshift = function(a, n) return math.floor(a % 2 ^ 32 / 2 ^ n) end }
function strsplit(sep, s, n) local out, at = {}, 1 while true do local i = s:find(sep, at, true) if not i or (n and #out + 1 >= n) then out[#out + 1] = s:sub(at) break end out[#out + 1] = s:sub(at, i - 1) at = i + #sep end return unpack(out) end
function strtrim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function GetTime() return M.now end
time, date = function(t) return t and os.time(t) or 1700000000 + math.floor(M.now) end, os.date
function GetServerTime() return time() end
function GetLocale() return "enUS" end
tinsert, tremove, wipe = table.insert, table.remove, function(t) for k in pairs(t) do t[k] = nil end return t end
UISpecialFrames, SlashCmdList, StaticPopupDialogs = {}, {}, {}
STATICPOPUP_NUMDIALOGS = 4
format, floor, max, min, abs, random = string.format, math.floor, math.max, math.min, math.abs, math.random
strlower, strupper, strfind, strsub, strlen, strmatch, gsub = string.lower, string.upper, string.find, string.sub, string.len, string.match, string.gsub
function InCombatLockdown() return lockdown end
function UnitAffectingCombat() return lockdown end
M.me = { name = "Tester", class = "MAGE" }
M.units = {} -- unit -> name, or { name, class }
function UnitName(u) if u == "player" then return M.me.name end local x = M.units[u] return x and (x.name or x) or nil end
UnitFullName = function(u) return UnitName(u), "Realm" end
function UnitClass(u) if u == "player" then return M.me.class, M.me.class end local x = M.units[u] if x then return x.class or "WARRIOR", x.class or "WARRIOR" end end
function UnitExists(u) return u == "player" or M.units[u] ~= nil end
function UnitFactionGroup() return "Horde", "Horde" end
function UnitRace() return "Orc", "Orc" end
function UnitLevel() return 60 end
function UnitGUID(u) return UnitExists(u) and "Player-1-" .. tostring(UnitName(u)) or nil end
function UnitIsConnected() return true end
function UnitIsDeadOrGhost() return false end
function UnitIsGroupLeader(u) return u == "player" end
function GetRealmName() return "Realm" end
function GetNormalizedRealmName() return "Realm" end
function GetNumGroupMembers() local n = 0 for _ in pairs(M.units) do n = n + 1 end return n > 0 and n + 1 or 0 end
GetNumSubgroupMembers = function() return math.max(0, GetNumGroupMembers() - 1) end
function IsInGroup() return next(M.units) ~= nil end
function IsInRaid() return false end
function IsShiftKeyDown() return M.shift == true end
function GetMoney() return 1000000 end
function GetZoneText() return "Orgrimmar" end
GetRealZoneText, GetSubZoneText, GetMinimapZoneText = GetZoneText, function() return "" end, GetZoneText
function GetCursorPosition() if M.cursor then return M.cursor[1], M.cursor[2] end return 400, 300 end
function GetPhysicalScreenSize() return 1920, 1080 end
function GetScreenWidth() return 1366 end
function GetScreenHeight() return 768 end
function PlaySound(id) assert(id) return true end
function hooksecurefunc(t, name, fn) if type(t) == "string" then t, name, fn = _G, t, name end local old = rawget(t, name) if old then rawset(t, name, function(...) local r = { old(...) } fn(...) return unpack(r) end) end end
function GetCurrentKeyBoardFocus() return M.focus end
M.popups = {}
function StaticPopup_Show(which, a, b, data) M.popups[which] = { which = which, data = data } return M.popups[which] end
function StaticPopup_Hide(which) M.popups[which] = nil end
function StaticPopup_FindVisible(which) return M.popups[which] end
function StaticPopup_Visible(which) return M.popups[which] and which or nil end
DEFAULT_CHAT_FRAME = new("Frame", "DEFAULT_CHAT_FRAME", UIParent)
M.chat = {}
DEFAULT_CHAT_FRAME.AddMessage = function(_, t) M.chat[#M.chat + 1] = t end
NUM_CHAT_WINDOWS = 1
KEY_BUTTON2 = "Right Mouse Button"
-- The other addons. M.addons[folder] = true: loaded, and on for every character; M.off[folder]: who it is off for ("all": everyone).
-- M.stuck[folder]: a disable does nothing. M.did: what was asked, in order. A reload is only written down; M.noReload: it is refused
M.addons, M.off, M.stuck, M.did = {}, {}, {}, {}
C_AddOns = {
	IsAddOnLoaded = function(name) local is = M.addons[name] == true return is, is end,
	GetAddOnEnableState = function(name, who)
		local off = M.off[name] or {}
		return M.addons[name] and not off.all and not off[who or "all"] and 2 or 0
	end,
	DisableAddOn = function(name, who)
		M.did[#M.did + 1] = "off " .. name .. " " .. (who or "all")
		if not M.stuck[name] then M.off[name] = M.off[name] or {} M.off[name][who or "all"] = true end
	end,
	SaveAddOns = function() M.did[#M.did + 1] = "save" end,
}
C_UI = { Reload = function()
	assert(not lockdown, "a reload in a fight")
	M.did[#M.did + 1] = "reload"
	if M.noReload then M.fire("ADDON_ACTION_BLOCKED", "Wride", "Reload()") end
end }
M.override = {}
function SetOverrideBindingClick(_, _, key, name, button) M.override[key] = name .. ":" .. button end
function ClearOverrideBindings() M.override = {} end

---------------------------------------------------------------------------

function M.files(dir, toc)
	local out = {}
	for line in io.lines(dir .. "/" .. toc) do
		local file = line:gsub("\r", ""):match("^([^#].-%.lua)$")
		if file then out[#out + 1] = (file:gsub("\\", "/")) end
	end
	return out
end
function M.load(dir, toc)
	local W = {}
	for _, file in ipairs(M.files(dir, toc)) do assert(loadfile(dir .. "/" .. file))("Wride", W) end
	return W
end
-- The game's maps. M.maps[id] = { name, mapType, parent, continent, left, right (world y), top, bottom (world x) }, as in the Classic
-- client tables. opts: getxy (a position answers GetXY only, no x and y fields), noart, noworld (no world positions), nokids, noat,
-- nolight (no highlights), noexplore (no function for the explored pieces)
-- M.arts[id]: the map's art ID (none: no pieces are known for it). M.explored[id]: its explored pieces, as the game gives them
M.maps = {
	[947] = { "Azeroth", 1, 946 }, [1414] = { "Kalimdor", 2, 947, 1, 17066.6, -19733.2, 12799.9, -11733.3 },
	[1415] = { "Eastern Kingdoms", 2, 947, 0, 16000, -19199.9, 7466.6, -15999.9 },
	[1454] = { "Orgrimmar", 3, 1414, 1, -3680.6, -5083.2, 2273.9, 1338.5 }, [1411] = { "Durotar", 3, 1414, 1, -1962.5, -7250, 1808.3, -1716.7 },
	[1413] = { "The Barrens", 3, 1414, 1, 2622.9, -7510.4, 1612.5, -5143.8 }, [1446] = { "Tanaris", 3, 1414, 1, -218.75, -7118.75, -5875, -10475 },
	[1434] = { "Stranglethorn Vale", 3, 1415, 0, 2220.8, -4160.4, 1168.75, -3085.4 },
	[9001] = { "A cave", 5, 1446, 1, -3000, -3300, -8000, -8200 },
}
M.arts, M.explored = {}, {}
function M.map(opts)
	opts = opts or {}
	local maps = M.maps
	M.asked = 0
	local function vec(x, y)
		if opts.getxy then return { GetXY = function() return x, y end } end
		return { x = x, y = y, GetXY = function(v) return v.x, v.y end }
	end
	local function info(id) local m = maps[id] return m and { mapID = id, name = m[1], mapType = m[2], parentMapID = m[3] } or nil end
	CreateVector2D = vec
	C_Map = {
		GetMapInfo = info,
		GetMapChildrenInfo = not opts.nokids and function(id)
			local out = {}
			for k, m in pairs(maps) do if m[3] == id then out[#out + 1] = info(k) end end
			return out
		end or nil,
		GetWorldPosFromMapPos = not opts.noworld and function(id, v)
			local m = maps[id]
			local x, y = v:GetXY()
			if m and m[4] then return m[4], vec(m[7] + (m[8] - m[7]) * y, m[5] + (m[6] - m[5]) * x) end
		end or nil,
		-- the smallest map there, as the game names a city before the zone around it
		GetMapInfoAtPosition = not opts.noat and function(id, u, v)
			local m, best, size = maps[id], nil, nil
			local wx, wy = m[7] + (m[8] - m[7]) * v, m[5] + (m[6] - m[5]) * u
			for k, o in pairs(maps) do
				if o[4] == m[4] and wy < o[5] and wy > o[6] and wx < o[7] and wx > o[8] then
					local a = (o[5] - o[6]) * (o[7] - o[8])
					if not size or a < size then best, size = k, a end
				end
			end
			return info(best)
		end or nil,
		-- the zone's box in shares of the open map; its picture fills 0.8 x 0.6 of the file
		GetMapHighlightInfoAtPosition = not opts.nolight and function(id, u, v)
			M.lit = (M.lit or 0) + 1
			local at = C_Map.GetMapInfoAtPosition(id, u, v)
			local m, o = maps[id], at and at.mapType == 3 and maps[at.mapID]
			if not o then return end
			local w, h = m[5] - m[6], m[7] - m[8]
			return at.mapID * 1000, nil, 0.8, 0.6, (o[5] - o[6]) / w, (o[7] - o[8]) / h, (m[5] - o[5]) / w, (m[7] - o[7]) / h
		end or nil,
		GetMapArtLayers = function(id)
			M.asked = M.asked + 1
			return not opts.noart and maps[id] and { { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 } } or nil
		end,
		GetMapArtID = function(id) return M.arts[id] end,
		GetMapArtLayerTextures = function(id) local t = {} for i = 1, 12 do t[i] = id * 100 + i end return t end,
		GetBestMapForUnit = function() return M.here and M.here[1] end,
		GetPlayerMapPosition = function(id) if M.here and M.here[1] == id and M.here[2] then return vec(M.here[2], M.here[3]) end end,
	}
	C_MapExplorationInfo = not opts.noexplore and { GetExploredMapTextures = function(id) return M.explored[id] end } or {}
end
function M.fire(event, ...)
	for i = 1, #M.frames do
		local f = M.frames[i]
		if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
	end
end
function M.run(seconds)
	local stop = M.now + seconds
	while true do
		local best
		for i, t in ipairs(timers) do if t.at <= stop and (not best or t.at < timers[best].at) then best = i end end
		if not best then break end
		local t = timers[best]
		M.now = math.max(M.now, t.at)
		if t.dead then table.remove(timers, best)
		else
			if t.every and (not t.left or t.left > 1) then t.at = t.at + t.every if t.left then t.left = t.left - 1 end else table.remove(timers, best) end
			t.fn()
		end
		-- frames with an OnUpdate run too
		for i = 1, #M.frames do local f = M.frames[i] if f.scripts.OnUpdate and visible(f) then f.scripts.OnUpdate(f, 0.02) end end
	end
	M.now = stop
end
-- the lockdown starts just after PLAYER_REGEN_DISABLED, and ends before PLAYER_REGEN_ENABLED
function M.combat(on)
	if on then M.fire("PLAYER_REGEN_DISABLED") lockdown = true else lockdown = false M.fire("PLAYER_REGEN_ENABLED") end
end
-- the pointer goes to a point of the screen, with no click. -> the frame it is on
function M.point(x, y)
	M.cursor = { x, y }
	local at = M.top(x, y)
	if at ~= M.mouse then
		if M.mouse then runScript(M.mouse, "OnLeave") end
		M.mouse = at
		if at then runScript(at, "OnEnter") end
	end
	return at
end
-- a mouse click on whatever is on top at a frame's middle, as the game sends it. -> the frame that took it
local ORDER = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local function clipped(f, x, y) -- (what a scroll frame cuts off takes no click)
	f = f.parent
	while f do
		if f.child then
			local l, b, w, h = rect(f)
			if not l or x < l or x > l + w or y < b or y > b + h then return true end
		end
		f = f.parent
	end
	return false
end
function M.top(x, y)
	local best, rank
	for _, f in ipairs(M.frames) do
		if (f.kind == "Button" or f.kind == "EditBox" or f.mouse) and visible(f) then
			local l, b, w, h = rect(f)
			if l and x > l and x < l + w and y > b and y < b + h and not clipped(f, x, y) then
				local r = ORDER[f:GetFrameStrata()] * 100000 + f.level
				if not rank or r >= rank then best, rank = f, r end
			end
		end
	end
	return best
end
function M.click(target, button)
	local l, b, w, h = rect(target)
	assert(l and visible(target), "not on screen: " .. tostring(target.name or (target.label and target.label.text)))
	return M.clickAt(l + w / 2, b + h / 2, button)
end
function M.clickAt(x, y, button)
	button = button or "LeftButton"
	M.cursor = { x, y }
	-- the pointer comes first (a secure button may be laid under it then), the click half a second later
	local f
	for _ = 1, 3 do
		local at = M.top(x, y)
		if at == f then break end
		if M.mouse and M.mouse ~= at then runScript(M.mouse, "OnLeave") end
		f = at
		M.mouse = f
		runScript(f, "OnEnter")
	end
	M.run(1)
	f = M.top(x, y)
	runScript(f, "PreClick", button, false)
	f.did = f.attrs.type == "macro" and f.attrs.macrotext or nil
	runScript(f, "OnClick", button, false)
	runScript(f, "PostClick", button, false)
	return f, f.did
end
return M
