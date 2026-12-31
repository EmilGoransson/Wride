-- Module: Glass.Window
-- Purpose: the one window: its frame, the tabs, opening and closing, when it draws, and the minimap button.
-- API: UI.Toggle, UI.Show, UI.ShowDrive, UI.SelectTab, UI.IsShown, UI.Opens, UI.Refresh, UI.RefreshNow, UI.ApplyScale, UI.FlashMinimap,
--   UI.SyncMinimap; from this module: Page(tab, build, shown), AskDrivers, SyncFoot, INNER, BODY, REACH, CORNER, Below
-- Drawing: a page draws on events only, at most ten times a second. A page that shows a countdown answers true, and is then
--   drawn again a second later; that is the only timer.
local _, W = ...
local Mod = W.Module("Glass.Window", { "Glass.State", "Glass.Widgets", "Glass.Secure", "Glass.Conflict" })
local S, Con = W.Mod("Glass.State"), W.Mod("Glass.Conflict")
local T, G, UI, ui = W.Theme, W.Glass, W.UI, S.ui
local call, inCombat, N = S.call, S.inCombat, W.Num

local WIDTH, HEIGHT, PAD, TOP = 380, 500, 16, 56
Mod.INNER, Mod.BODY = WIDTH - PAD * 2, HEIGHT - TOP - PAD
-- A page may reach over its body's sides, to the outer line of the window's rim, which lies over the pages: REACH; the round corners there
local ROUND = 20
Mod.REACH, Mod.CORNER = PAD - 1, ROUND - 1

local ORDER = { "Ride", "Map", "Drive", "Settings" }
local WIDE = { Ride = 66, Map = 62, Drive = 74, Settings = 94 } -- (their width while there is room: tabWidths)
local pages = {} -- tab -> { build(body) -> page { Draw() -> countdown?, Wheel? }, shown() }

function Mod.Page(tab, build, shown) pages[tab] = { build = build, shown = shown } end
function Mod.PageOf(tab) return pages[tab].page end -- (tools/test_glass.lua)

local function tabShown(tab)
	local p = pages[tab]
	return p ~= nil and (p.shown == nil or p.shown() == true)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

-- All four tabs (a Warlock's window) leave too little room beside the two round buttons: each is then as wide as its word,
-- with the same room round every word. Settled once the font is there (its words measure nothing before).
local BUTTON, BETWEEN = 28, 6
local settled
local function tabWidths()
	local shown, sum = {}, 0
	for _, tab in ipairs(ORDER) do
		if tabShown(tab) then shown[#shown + 1] = tab sum = sum + WIDE[tab] end
	end
	if settled == #shown then return end
	local room = Mod.INNER - 2 * (BUTTON + BETWEEN) - (#shown - 1) * BETWEEN
	local words, total = {}, 0
	for _, tab in ipairs(shown) do
		local label = ui.win.tabs[tab].label
		T.Fit(label, WIDTH)
		words[tab] = N((label.GetUnboundedStringWidth or label.GetStringWidth)(label)) or 0
		total = total + words[tab]
	end
	local known = true
	for _, tab in ipairs(shown) do
		known = known and words[tab] > 0
	end
	for _, tab in ipairs(shown) do
		local w = WIDE[tab]
		if sum > room then w = known and words[tab] + (room - total) / #shown or w * room / sum end
		ui.win.tabs[tab]:SetWidth(w)
		T.Fit(ui.win.tabs[tab].label, w - 12)
	end
	settled = known and #shown or nil
end

local function drawTabs()
	local x = PAD
	tabWidths()
	for _, tab in ipairs(ORDER) do
		local b = ui.win.tabs[tab]
		local on = tabShown(tab)
		b:SetShown(on)
		if on then
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", ui.win, "TOPLEFT", x, -14)
			b:SetStyle(tab == ui.tab and "main" or "plain")
			x = x + b:GetWidth() + BETWEEN
		end
	end
end

local ticking
function UI.RefreshNow()
	ui.dirty = nil
	if not UI.IsShown() then return end
	if not tabShown(ui.tab) then ui.tab = "Ride" end
	drawTabs()
	Mod.SyncFoot()
	for _, tab in ipairs(ORDER) do
		local p = pages[tab]
		if p and tab == ui.tab and not p.page then
			local body = CreateFrame("Frame", nil, ui.win)
			body:SetSize(Mod.INNER, Mod.BODY)
			body:SetPoint("TOPLEFT", ui.win, "TOPLEFT", PAD, -TOP)
			p.body, p.page = body, p.build(body)
		end
		if p and p.body then p.body:SetShown(tab == ui.tab) end
	end
	local page = pages[ui.tab].page
	ui.onWheel = page.Wheel
	local ok, counts = pcall(page.Draw)
	if not ok then W.Error("draw " .. ui.tab, counts) end
	UI.SyncSecure()
	if inCombat() and W.Driver and W.Driver.SyncDock then W.Driver.SyncDock() end
	if ok and counts and not ticking then
		ticking = true
		W.After(1, function() ticking = nil UI.RefreshNow() end)
	end
end

function UI.Refresh()
	if ui.dirty or not UI.IsShown() then return end
	ui.dirty = true
	W.After(0.1, function() if ui.dirty then UI.RefreshNow() end end)
end

---------------------------------------------------------------------------
-- Size, place, layer
---------------------------------------------------------------------------

-- the saved size (Settings), never larger than the screen
function UI.WantedScale()
	local s = math.max(0.5, math.min(2, N(W.db and W.db.scale) or 1))
	local fits = T.ScreenShare(WIDTH, HEIGHT, { 0.96, 0.96 })
	return fits and math.min(s, fits) or s
end

-- The banner of Glass.Conflict has a room of its own under the pages: the window is taller while it shows. The pages, the saved place
-- and the size in Settings know nothing of it.
local FOOT = 40
local foot = 0 -- its height now
-- how far a page may reach under its body: to the rim, or with the banner there to a little above it (the Map ends there in a straight line)
function Mod.Below() return foot > 0 and 4 or Mod.REACH end
local base = 1 -- the scale without it, which the saved place is counted in
local function footScale() -- (a window as tall as the screen has to be a little smaller with it)
	local fits = foot > 0 and T.ScreenShare(WIDTH, HEIGHT + foot, { 0.96, 0.96 })
	return fits and math.min(base, fits) or base
end
-- The offsets from this anchor at which the top left corner stays where it was: k: the old scale by the new, tall: the old height.
-- (what lies left of the anchor, and above it, has another size now)
local function keepCorner(point, x, y, k, tall)
	local left = point:find("LEFT", 1, true) and 0 or point:find("RIGHT", 1, true) and 1 or 0.5
	local above = point:find("TOP", 1, true) and 0 or point:find("BOTTOM", 1, true) and 1 or 0.5
	return x * k - left * WIDTH * (k - 1), y * k + above * (tall * k - HEIGHT - foot)
end

local function place()
	local win = ui.win
	local k = base / (N(win:GetScale()) or base)
	win:ClearAllPoints()
	local p = W.db and W.db.pos
	if type(p) == "table" and type(p[1]) == "string" and type(p[2]) == "string" and tonumber(p[3]) and tonumber(p[4])
		and pcall(win.SetPoint, win, p[1], UIParent, p[2], keepCorner(p[1], tonumber(p[3]), tonumber(p[4]), k, HEIGHT)) then return end
	win:ClearAllPoints()
	win:SetPoint("CENTER", UIParent, "CENTER", keepCorner("CENTER", 0, 0, k, HEIGHT))
end

-- gives the banner its room, or takes it back; never in a fight (the secure buttons lie on the window): RefreshNow comes again after it
function Mod.SyncFoot()
	local win, want = ui.win, Con.BannerDue() and FOOT or 0
	if want ~= foot and not inCombat() and not ui.moving then
		local tall = HEIGHT + foot
		foot = want
		if win then
			win:SetHeight(HEIGHT + foot)
			local point, rel, relPoint, x, y = win:GetPoint(1)
			if win:IsShown() and point then -- (a closed one is placed as it opens)
				local s = footScale()
				local k = (N(win:GetScale()) or s) / s
				win:SetScale(s)
				win:ClearAllPoints()
				win:SetPoint(point, rel or UIParent, relPoint, keepCorner(point, x, y, k, tall))
				W.Fire("WINDOW_SHOWN", true) -- (Drive.Button makes room)
			end
		end
	end
	if win then Con.DrawBanner(win, foot > 0) end
end

local function savePlace()
	local win = ui.win
	local l, t, uh = N(win:GetLeft()), N(win:GetTop()), N(UIParent:GetHeight())
	local ue, we = N(UIParent:GetEffectiveScale()), N(win:GetEffectiveScale())
	if l and t and uh and ue and we and we > 0 and W.db then
		local k = (N(win:GetScale()) or base) / base
		W.db.pos = { "TOPLEFT", "TOPLEFT", math.floor(l * k + 0.5), math.floor((t - uh * ue / we) * k + 0.5) }
	end
end

function UI.ApplyScale()
	local win = ui.win
	if not win then return end
	local s, was = UI.WantedScale(), base
	base = s
	local shown = footScale()
	if math.abs(was - s) < 0.0001 and math.abs((N(win:GetScale()) or 1) - shown) < 0.0001 then return end
	-- its top left corner stays where it is
	local p = W.db and W.db.pos
	if type(p) == "table" and p[1] == "TOPLEFT" and p[2] == "TOPLEFT" and win:IsShown() then
		W.db.pos = { p[1], p[2], math.floor((tonumber(p[3]) or 0) * was / s + 0.5), math.floor((tonumber(p[4]) or 0) * was / s + 0.5) }
	end
	win:SetScale(shown)
	place()
	UI.SyncSecure()
end

-- HIGH; above the open world map; and above a big button that the fight froze where the window has gone since
local stale
local function raise()
	local strata, level = "HIGH", 10
	if stale then strata, level = "FULLSCREEN_DIALOG", 600 end
	strata, level = S.OverMap(strata, level)
	ui.win:SetFrameStrata(strata)
	ui.win:SetFrameLevel(level)
end
W.Listen("DRIVE_BUTTON_STALE", function(on)
	stale = on and true or nil
	if ui.win then raise() end
end)

-- The game's world map opens or shuts while the window is up: the window goes over it (or back), and the secure buttons with it.
-- They lie above the map, so a window left under it would leave them there unseen.
local mapHooked
local function followMap()
	if not UI.IsShown() then return end
	raise()
	UI.SyncSecure()
end
local function hookMap()
	if mapHooked or type(WorldMapFrame) ~= "table" or type(WorldMapFrame.HookScript) ~= "function" then return end
	mapHooked = true
	local function changed()
		W.Safe("map", followMap)
		W.After(0.35, function() W.Safe("map", followMap) end) -- (a map addon may move it to another layer a moment later)
	end
	WorldMapFrame:HookScript("OnShow", changed)
	WorldMapFrame:HookScript("OnHide", changed)
end
W.OnLogin(hookMap)
W.On("ADDON_LOADED", function(addon) if addon == "Blizzard_WorldMap" then hookMap() end end)

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local function drag(on)
	local win = ui.win
	if on == (ui.moving == true) then return end
	if on then
		ui.moving = true
		UI.HideSecure()
		W.Fire("WINDOW_DRAG", true)
		win:StartMoving()
	else
		win:StopMovingOrSizing()
		ui.moving = nil
		savePlace()
		W.Fire("WINDOW_DRAG", false)
		W.Fire("WINDOW_SHOWN", true) -- (Drive.Button makes room)
		UI.SyncSecure()
	end
end

-- asks every driver for their place, price and state now; the lists follow as they answer. -> whether they were asked
function Mod.AskDrivers()
	local ok, why = call(W.Ping)
	if ok then
		W.Sound("ping")
		UI.Toast(why == "recent" and W.L["Drivers were just asked - they're answering"] or W.L["Asked every driver to check in"], "info")
	elseif tonumber(why) then UI.Toast(W.Lf("You can ping again in %s s", why), "info")
	else UI.Toast(W.L["Can't ping right now"], "warn") end
	return ok == true
end

-- the round button that asks them, at one place on every tab; its swirl has the accent's colour while the answers come in
local function newRefresh(win)
	local asked = 0
	local b = G.Round(win, BUTTON, "swirl", 18, "white", 0.1, function(b)
		UI.Refresh()
		if not Mod.AskDrivers() then return end
		asked = asked + 1
		local mine = asked
		b:SetLit(true)
		W.After(3, function() if asked == mine then b:SetLit(false) end end)
	end)
	T.Tip(b, W.L["Refresh"])
	return b
end

local function build()
	if ui.win then return ui.win end
	local win = CreateFrame("Frame", "WuberFrame", UIParent)
	ui.win = win
	win:Hide()
	win:SetSize(WIDTH, HEIGHT + foot)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	local over = CreateFrame("Frame", nil, win) -- (its rim, above the picture of the Map tab)
	over:SetAllPoints(win)
	over:SetFrameLevel(win:GetFrameLevel() + 4)
	win.surface = T.Glass(win, ROUND, over)
	win:RegisterForDrag("LeftButton")
	G.Script(win, "OnDragStart", function() drag(true) end)
	G.Script(win, "OnDragStop", function() drag(false) end)

	win.tabs = {}
	local words = { Ride = W.L["Ride"], Map = W.L["Map"], Drive = W.L["Drive"], Settings = W.L["Settings"] }
	for _, tab in ipairs(ORDER) do
		local b = G.Button(win, WIDE[tab], 28, "plain", words[tab], function() UI.SelectTab(tab) end)
		win.tabs[tab] = b
	end
	win.close = G.Round(win, BUTTON, "cross", 18, "white", 0.1, function() UI.Toggle(false) end)
	win.close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD, -14)
	T.Tip(win.close, W.L["Close"])
	win.refresh = newRefresh(win)
	win.refresh:SetPoint("RIGHT", win.close, "LEFT", -BETWEEN, 0)

	G.Script(win, "OnShow", function()
		ui.opens = ui.opens + 1
		W.Sound("open")
		if W.FindLog then call(W.FindLog.Window, true) end
	end)
	G.Script(win, "OnHide", function()
		if ui.moving then drag(false) end
		ui.peek = nil
		UI.HideSecure()
		if W.Driver and W.Driver.SyncDock then W.Driver.SyncDock() end
		W.Fire("WINDOW_SHOWN", false)
		W.Sound("close")
		if W.FindLog then call(W.FindLog.Window, false) end
	end)
	if type(UISpecialFrames) == "table" and not W.GamepadUI() then table.insert(UISpecialFrames, "WuberFrame") end
	return win
end

function UI.IsShown() return ui.win ~= nil and ui.win:IsShown() == true end
function UI.Opens() return ui.opens end

-- the window beside a big button the player placed themselves (that one never moves for it)
local function besideButton()
	local B = W.Drive and W.Drive.Button
	local box = type(B) == "table" and call(B.PlacedBox)
	local win = ui.win
	local ue, we = N(UIParent:GetEffectiveScale()), N(win:GetEffectiveScale())
	local l, r, b, t = N(win:GetLeft()), N(win:GetRight()), N(win:GetBottom()), N(win:GetTop())
	local sw, sh = N(UIParent:GetWidth()), N(UIParent:GetHeight())
	if not (box and ue and we and l and r and b and t and sw and sh) then return end
	local k = we / ue
	l, r, b, t = l * k, r * k, b * k, t * k
	if not (l < box[2] and r > box[1] and b < box[4] and t > box[3]) then return end
	local w = r - l
	local x = box[2] + 8 + w <= sw and box[2] + 8 or (box[1] - 8 - w >= 0 and box[1] - 8 - w) or nil
	if not x then return end
	win:ClearAllPoints()
	win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / k, (t - sh) / k)
end

-- UI.Toggle(true | false | nil): nil flips
function UI.Toggle(show)
	local win = build()
	if show == nil then show = not win:IsShown() end
	if not show then
		win:Hide()
		return
	end
	raise()
	if win:IsShown() then return end
	Mod.SyncFoot()
	base = UI.WantedScale()
	win:SetScale(footScale())
	place()
	win:Show()
	besideButton()
	UI.RefreshNow()
	if ui.opens <= 3 then T.RedrawSoon() end -- (its first words may be older than their font)
	W.Fire("WINDOW_SHOWN", true)
end

function UI.SelectTab(tab)
	if tab == "Clickers" then tab = "Drive" end -- (the crew part of the Drive tab)
	if not pages[tab] then return end
	if tab == "Ride" and ui.tab == "Ride" then ui.peek = nil end
	ui.tab = tab
	UI.RefreshNow()
end

-- UI.Show("list" | "ride" | "confirm", driver key | "drive" | "settings"): opens the window there
function UI.Show(screen, arg)
	screen = tostring(screen or "home"):lower()
	build()
	local tab = "Ride"
	if screen == "drive" then tab = "Drive"
	elseif screen == "settings" or screen == "help" then tab = "Settings"
	elseif screen == "list" or screen == "confirm" then
		-- a look at the list, also over a ride under way or one that is over: until its next step, a click on Ride or the window shuts
		local rv = S.RideView()
		ui.peek = rv and rv.id or "list"
		local d = screen == "confirm" and UI.Driver(arg)
		if d then ui.filter, ui.searched = { key = d.key, text = d.short }, true end
	else
		ui.peek = nil
	end
	ui.tab = tab
	UI.Toggle(true)
	UI.RefreshNow()
end
-- the Drive tab, on its page ("console") or its crew ("crew", "wizard")
function UI.ShowDrive(screen)
	ui.driveCrew = (screen == "crew" or screen == "wizard") or nil
	UI.Show("drive")
end

---------------------------------------------------------------------------
-- What draws it again
---------------------------------------------------------------------------

for _, name in ipairs({ "DRIVERS", "RIDE", "NETWORK", "PROVIDER", "REQUESTS", "DRIVE", "DRIVE_CREW", "DRIVE_MODE", "DRIVE_LOG", "RITUAL",
	"WUBER_HOUR_CHANGED", "CLICKERS", "ADVERT", "DRIVE_RAID" }) do
	W.Listen(name, function() UI.Refresh() end)
end
W.Listen("SETTINGS", function(key)
	if key == "scale" then UI.ApplyScale() end
	if key == "glass" then T.ApplyGlass() end
	if key == "theme" then
		T.ApplyTheme()
		UI.RefreshNow() -- (the map lays its picture anew; nothing keeps the old colours for a moment)
	end
	if key == "minimapHidden" then UI.SyncMinimap() end
	UI.Refresh()
end)
for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA", "PARTY_INVITE_REQUEST" }) do W.On(event, function() UI.Refresh() end) end
-- a fight begins: the secure buttons are put away while that is still allowed (this event comes just before the lockdown)
W.On("PLAYER_REGEN_DISABLED", function() UI.HideSecure() UI.Refresh() end)
W.On("PLAYER_REGEN_ENABLED", function() UI.Refresh() end)
W.On("DISPLAY_SIZE_CHANGED", function() if UI.IsShown() then UI.ApplyScale() end end)
-- a click outside the window lets go of its text field
W.On("GLOBAL_MOUSE_DOWN", function()
	if not UI.IsShown() then return end
	local e = call(GetCurrentKeyBoardFocus)
	if type(e) == "table" and e.glassField and not W.Plain(call(e.IsMouseOver, e)) then e:ClearFocus() end
end)

-- Net.Beacons asks: does the open window's empty list just get its first driver? Then it is drawn without delay.
W.Mod("Net.Beacons").firstSoon = function()
	return ui.listEmpty == true and UI.IsShown() and UI.Drivers(1)[1] ~= nil
end

---------------------------------------------------------------------------
-- The minimap button: left click the window, right click the Drive tab, drag moves it round the rim
---------------------------------------------------------------------------

local mini
local function placeMini()
	if mini:GetParent() ~= Minimap then return end -- (a button collector has it)
	local angle = math.rad(N(W.db and W.db.minimapAngle) or 215)
	local r = (N(Minimap:GetWidth()) or 140) / 2 + 10
	mini:ClearAllPoints()
	mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function buildMini()
	if mini or type(Minimap) ~= "table" then return end
	local b = CreateFrame("Button", "WuberMinimapButton", Minimap)
	mini = b
	ui.minimap = b
	b:SetSize(32, 32)
	b:SetFrameStrata("DIALOG")
	T.Surface(b, "glass", 0.9, 16)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(20, 20)
	b.icon:SetPoint("CENTER")
	b.icon:SetTexture(T.MEDIA .. "icon")
	-- a still mark: a click is due (the summon, or the big button while the window is shut)
	b.mark = CreateFrame("Frame", nil, b)
	b.mark:SetSize(10, 10)
	b.mark:SetPoint("TOPRIGHT", b, "TOPRIGHT", 0, 0)
	T.Surface(b.mark, "amber", 1, 5, true)
	b.mark:Hide()
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	G.Script(b, "OnClick", function(_, button)
		if button == "RightButton" and tabShown("Drive") then
			if UI.IsShown() and ui.tab == "Drive" then UI.Toggle(false) else UI.ShowDrive("console") end
		else
			UI.Toggle()
		end
	end)
	-- it goes to where the pointer lets it go: nothing runs meanwhile
	G.Script(b, "OnDragStart", function() T.TipHide(b) end)
	G.Script(b, "OnDragStop", function()
		local mx, my = Minimap:GetCenter()
		local x, y = GetCursorPosition()
		local scale = N(Minimap:GetEffectiveScale())
		mx, my, x, y = N(mx), N(my), N(x), N(y)
		if mx and my and x and y and scale and scale > 0 then
			W.db.minimapAngle = math.floor(math.deg(math.atan2(y / scale - my, x / scale - mx)) + 0.5)
			placeMini()
		end
	end)
	T.Tip(b, "Wride", function()
		local open = 0
		for _, d in ipairs(UI.Drivers()) do if d.state == "open" then open = open + 1 end end
		return W.Plural(open, "%d driver open now", "%d drivers open now")
	end)
	UI.SyncMinimap()
end
function UI.SyncMinimap()
	if not mini then return end
	placeMini()
	mini:SetShown(not W.db.minimapHidden)
end
function UI.FlashMinimap(on) if mini then mini.mark:SetShown(on and true or false) end end
W.OnLogin(buildMini)
