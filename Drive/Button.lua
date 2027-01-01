-- Module: Drive.Button
-- Purpose: The secure WuberDriveButton: size, place, key binding, dock/float, paint, clicks, look,
--   DR.BuildButton, Skip, start-up.
-- API: DR.AutoScale, DR.Scale, DR.SetScale, DR.ResetPosition, DR.ApplyBinding, DR.SetKey, B.Place,
--   B.Dock, B.Floating, B.Docked, B.SetShown, B.SetLocked, B.Locked, B.CanMove, B.StartDrag, B.StopDrag,
--   B.KeepClosed, B.PlacedBox, B.Refresh, B.Clicked, B.CombatView,
--   DR.BuildButton, DR.SkipTarget, DR.Skip
-- Place: docked in the Drive tab's slot while that is on screen, else floating. A place the player gave it
--   (W.Char().btnPos, per character; the account's old btnDB().pos is taken once) is never moved for the window: it lies
--   above the window there, and the window opens beside it (UI.Toggle). At its default place it keeps clear of the open
--   window. A wanted floating button that is hidden, faded or off the screen is placed again (the watch).
-- Uses: Drive.Cast, Drive.Plan; Glass.State
-- Events: listens On PLAYER_REGEN_DISABLED, On PLAYER_REGEN_ENABLED, login, DRIVE, DRIVE_CREW, PROVIDER, WINDOW_DRAG,
--   WINDOW_SHOWN, On DISPLAY_SIZE_CHANGED, On UI_SCALE_CHANGED; fires DRIVE_BUTTON_STALE
--
local ADDON, W = ...
local Mod = W.Module("Drive.Button", { "Drive.Cast", "Drive.Plan" })
local CastMod = W.Mod("Drive.Cast")
local PlanMod = W.Mod("Drive.Plan")
local kit = W.Mod("Glass.State")
local COLORS, HEIGHT, WIDTH, btnDB = CastMod.COLORS, CastMod.HEIGHT, CastMod.WIDTH, CastMod.btnDB
local call, calls, isLeader, mode = CastMod.call, CastMod.calls, CastMod.isLeader, CastMod.mode
local now, raidTold, sorted, state = CastMod.now, CastMod.raidTold, CastMod.sorted, CastMod.state
local units = CastMod.units
local hook = PlanMod.hook
local DR = W.Drive

local plain, num, str = W.Plain, W.Num, W.Str

local B = DR.Button

-- The words: a title on one line (a smaller size when it is long), a line or two under it, both centred in the button.
-- Only font strings move here, never the secure button, so this is right in a fight too.
local function layoutWords(b)
	local T, w = W.Theme, num(b:GetWidth()) or WIDTH
	T.Fit(b.title, w - 32, T.SIZE.body)
	b.sub:SetWidth(w - 32)
	local th, sh = num(b.title:GetStringHeight()) or 24, num(b.sub:GetStringHeight()) or 0
	b.title:ClearAllPoints()
	b.title:SetPoint("TOPLEFT", b, "LEFT", 16, math.floor((th + (sh > 0 and 4 + sh or 0)) / 2 + 0.5))
	b.sub:ClearAllPoints()
	b.sub:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -4)
end

---------------------------------------------------------------------------
-- Size, place, key
---------------------------------------------------------------------------

-- Until a size is chosen, a small game window gets a bigger button: the game shrinks
-- everything with the window, so a window half as tall as a 4K screen draws it at ~1.7.
-- Not on game windows 1280 px wide or less (several windows on one screen): there it stays 1.0.
-- (2.6.5) Nor on ones 800 px tall or less (a 1366x768 laptop drew it at 2.2, half the screen with its console).
function DR.AutoScale()
	if type(GetPhysicalScreenSize) ~= "function" then return 1 end
	local ok, w, h = pcall(GetPhysicalScreenSize)
	w = ok and num(w) or nil
	h = ok and num(h) or nil
	if not h or h <= 0 then return 1 end
	if w and w > 0 and w <= 1280 then return 1 end
	if h <= 800 then return 1 end
	return math.max(1, math.min(2.2, math.floor(1800 / h * 10 + 0.5) / 10))
end

-- (2.6.5) Small game windows: until a size is chosen, the button takes a limited share of the screen (T.ScreenShare).
-- A size the player chose is kept as chosen.
local SHARE_SHORT, SHARE_TALL, SHARE_MIN = { 0.30, 0.45 }, { 0.40, 0.75 }, 0.8
local function shareCap()
	local T = W.Theme
	local s = T and T.ScreenShare and T.ScreenShare(WIDTH, HEIGHT + 300, SHARE_SHORT, SHARE_TALL)
	return s and math.max(SHARE_MIN, s) or nil
end

function DR.Scale()
	local b = btnDB()
	if b.sizeSet then return math.max(0.5, math.min(3, tonumber(b.scale) or 1)) end
	local s, cap = DR.AutoScale(), shareCap()
	-- on the Big button size slider's 10% steps (never above the cap), so the slider shows the size in use
	if cap and cap < s then s = math.max(SHARE_MIN, math.floor(cap * 10 + 1e-6) / 10) end
	return s
end

-- A size chosen (0.5 to 3), or nil: back to fitting the window.
function DR.SetScale(n)
	local b = btnDB()
	n = tonumber(n)
	if n then
		b.scale, b.sizeSet = math.max(0.5, math.min(3, n)), true
	else
		b.sizeSet = false
	end
	B.Place()
	call("Changed")
	return DR.Scale()
end

-- (You Drive, You Decide) the place the player gave the big button is kept per character (W.Char().btnPos), and
-- the main window never moves it. A character with none of its own takes the account's old place (btnDB().pos)
-- once, so nobody's button jumps after the update; false: this character reset it (it is automatic again).
local function validPos(p) return type(p) == "table" and type(p[1]) == "string" end
local function charStore()
	if not W.myKey or W.myKey == "?" or type(W.Char) ~= "function" then return nil end
	local ok, c = pcall(W.Char)
	return ok and type(c) == "table" and c or nil
end
local function placedPos()
	local c = charStore()
	if not c then
		local p = btnDB().pos
		return validPos(p) and p or nil
	end
	if c.btnPos == nil then
		local a = btnDB().pos
		if not validPos(a) then return nil end
		c.btnPos = { a[1], a[2], a[3], a[4] }
	end
	return validPos(c.btnPos) and c.btnPos or nil
end

-- the place the player gave the big button (this character's), or nil: automatic
function DR.PlacedPosition() return placedPos() end

-- puts a place back (Settings' Undo of Reset place); nil or not a place: automatic
function DR.SetPlacedPosition(p)
	if not validPos(p) then p = nil end
	local c = charStore()
	if c then c.btnPos = p or false end
	btnDB().pos = p
	state.sig = nil
	B.Place()
end

function DR.ResetPosition()
	local c = charStore()
	if c then c.btnPos = false end
	btnDB().pos = nil
	state.sig = nil
	B.Place()
end

local function savePosition()
	local b = DR.button
	if not b then return end
	local point, _, relative, x, y = b:GetPoint(1)
	if point then
		-- (AUD-103) the offsets are in the button's own scale (shrunk beside the open phone); placeFloating
		-- reads them at the chosen size, so convert
		local k = (tonumber(plain(b:GetScale())) or 1) / DR.Scale()
		local p = { point, relative or point, (tonumber(x) or 0) * k, (tonumber(y) or 0) * k }
		local c = charStore()
		if c then c.btnPos = p end
		-- the account's last placed place: the seed for a character that has none yet
		btnDB().pos = { p[1], p[2], p[3], p[4] }
	end
end

-- The key that presses the button. The key is account-wide, so it is bound only on a
-- character where Wuber's engine runs (no Ritual Rides or other provider driving, a Warlock or
-- a crew member): on any other character the key keeps its own action.
function DR.ApplyBinding()
	W.AfterCombat(function()
		local b = DR.button
		if not b or type(ClearOverrideBindings) ~= "function" then return end
		ClearOverrideBindings(b)
		local active = call("Lock") == nil and call("Active") == true
		state.bindActive = active
		if not active then return end
		local key = btnDB().key
		if type(key) == "string" and key ~= "" and type(SetOverrideBindingClick) == "function" then
			SetOverrideBindingClick(b, true, key, "WuberDriveButton", "LeftButton")
		end
	end)
end

-- A key for the button ("F5", "SHIFT-1"), or nil to clear it.
function DR.SetKey(key)
	key = str(key)
	if key then
		key = key:upper():gsub("%s+", "")
		if key == "" or key == "NONE" or key == "ESCAPE" then key = nil end
	end
	btnDB().key = key
	DR.ApplyBinding()
	call("Changed")
	return key
end

---------------------------------------------------------------------------
-- Showing, docking, floating
---------------------------------------------------------------------------

local function N(v)
	v = plain(v)
	return type(v) == "number" and v or nil
end

-- Whether the button belongs on screen at all, docked or floating.
local function wanted()
	if call("Lock") ~= nil then return false end
	if call("Active") ~= true then return false end
	local b = btnDB()
	if state.dockedNow then return true end -- (AUD-104) the slot is really in use, not just handed over
	if b.shown == false then return false end
	if not call("IsOpen") and not b.keepClosed then
		local n = 0
		for _ in pairs(DR.customers or {}) do n = n + 1 end
		if n == 0 then return false end
	end
	return true
end

local function placeDocked(b, slot)
	-- (issue 11) while the window is dragged out of combat the card is anchored to its slot, so it moves with
	-- the window every frame; nothing here moves it until the drag ends
	if state.following then return true end
	local l, bt = N(slot:GetLeft()), N(slot:GetBottom())
	local w, h = N(slot:GetWidth()), N(slot:GetHeight())
	local se = N(slot:GetEffectiveScale())
	local ue = N(UIParent:GetEffectiveScale())
	if not (l and bt and w and h and se and ue) or w <= 0 or h <= 0 or ue <= 0 then return false end
	local s = se / ue
	local win = WuberFrame
	-- (the author 18 Nov) a strata above the window, like its other secure overlays: WuberFrame is a
	-- toplevel frame, which the game raises above every frame of its own strata whenever it is
	-- shown or clicked, so in that strata the button ended under its slot and clicks fell on the
	-- slot. Frame levels stop at 10000.
	local strata = "FULLSCREEN_DIALOG"
	local level = math.min(10000, ((win and N(win:GetFrameLevel())) or 0) + 100)
	-- the open world map too: it is raised to the top of its layer when the game opens it, which may be after the
	-- button was placed (the Drive tab up, then the map): the button goes above it, and back when the map shuts
	strata, level = kit.OverMap(strata, level)
	-- (2.9.5) over the open map the window shares this strata and may be raised to the very top (levels stop at 10000): with
	-- no room left above it there, the button goes one strata up, or it lay behind the window (no words, no click)
	if win and strata ~= "TOOLTIP" then
		local wr, sr = kit.StrataRank(win:GetFrameStrata()), kit.StrataRank(strata)
		local wl = N(win:GetFrameLevel()) or 0
		if wr > sr or (wr == sr and level < wl + 100) then
			strata, level = "TOOLTIP", wr > kit.StrataRank("FULLSCREEN_DIALOG") and math.min(10000, wl + 100) or 1
		end
	end
	local sx, sy = kit.ScreenOrigin()
	local sig = ("D%.1f:%.1f:%.1f:%.1f:%.4f:%s:%d:%.1f:%.1f"):format(l, bt, w, h, s, tostring(strata), level, sx, sy)
	-- (the live layer too: the game moves levels by itself when it raises a window, so what was set last proves nothing)
	if state.sig ~= sig or b:GetFrameStrata() ~= strata or N(b:GetFrameLevel()) ~= level then
		b:SetFrameStrata(strata)
		b:SetFrameLevel(level)
		b:SetScale(s)
		b:ClearAllPoints()
		-- (2.9.1) from UIParent's corner, wherever a UI addon put it, as Glass.Secure's overlays
		b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l - sx / se, bt - sy / se)
		b:SetSize(w, h)
		state.sig = sig
		layoutWords(b)
	end
	return true
end

-- a shown frame's box in UIParent units { left, right, bottom, top }, or nil
local function boxOf(f)
	local ue = N(UIParent:GetEffectiveScale())
	if type(f) ~= "table" or type(f.IsShown) ~= "function" or not f:IsShown() or not ue or ue <= 0 then return nil end
	local l, r, bt, tp, e = N(f:GetLeft()), N(f:GetRight()), N(f:GetBottom()), N(f:GetTop()), N(f:GetEffectiveScale())
	if not (l and r and bt and tp and e) then return nil end
	local k = e / ue
	return { l * k, r * k, bt * k, tp * k }
end
local function meet(a, b) return a and b and a[1] < b[2] and a[2] > b[1] and a[3] < b[4] and a[4] > b[3] end

-- At its default place the button moves (never the saved place) to the nearest side of the open window with room for it.
-- True when there is none, or the player placed it there: then it goes above the window.
local function keepClear(b, s, placed)
	local win, box = boxOf(WuberFrame), boxOf(b)
	if not meet(win, box) then return false end
	local sw, sh = N(UIParent:GetWidth()), N(UIParent:GetHeight())
	if placed or not (sw and sh) then return true end
	local w, h = box[2] - box[1], box[4] - box[3]
	local x, y = box[1], box[3]
	if win[2] + 8 + w <= sw then x = win[2] + 8
	elseif win[1] - 8 - w >= 0 then x = win[1] - 8 - w
	elseif win[4] + 8 + h <= sh then y = win[4] + 8
	elseif win[3] - 8 - h >= 0 then y = win[3] - 8 - h
	else return true end
	b:ClearAllPoints()
	b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
	return false
end

-- (You Drive, You Decide) where a placed floating button stands, for the main window to open
-- beside (UI.Toggle); nil: not placed, docked or not shown
function B.PlacedBox()
	local b = DR.button
	if not (b and placedPos()) or state.dockedNow then return nil end
	return boxOf(b)
end

local function placeFloating(b)
	local pos, s = placedPos(), DR.Scale()
	local key = pos and table.concat({ tostring(pos[1]), tostring(pos[2]), tostring(pos[3]), tostring(pos[4]) }, ":") or "auto"
	local win = boxOf(WuberFrame)
	local wk = win and ("%.0f:%.0f:%.0f:%.0f"):format(win[1], win[2], win[3], win[4]) or "-"
	local sig = ("F%s:%.3f:%s:%s"):format(key, s, wk, tostring(select(3, kit.OverMap("MEDIUM", 0)) or ""))
	if state.sig == sig then return end
	b:SetFrameStrata("MEDIUM")
	b:SetScale(s)
	b:SetSize(WIDTH, HEIGHT)
	b:ClearAllPoints()
	if pos then
		b:SetPoint(pos[1], UIParent, type(pos[2]) == "string" and pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
	else
		b:SetPoint("CENTER", UIParent, "CENTER", 0, 200)
	end
	if keepClear(b, s, pos ~= nil) then
		local strata, level = kit.OverMap("FULLSCREEN_DIALOG", math.min(10000, math.max(800, (N(WuberFrame:GetFrameLevel()) or 0) + 100)))
		b:SetFrameStrata(strata)
		b:SetFrameLevel(level)
	end
	state.sig = sig
	layoutWords(b)
end

-- The words under the title: docked in the Drive tab, plan.here; floating, plan.sub.
local function subWords(plan) return state.dockedNow and plan.here or plan.sub end

-- Places and shows (or hides) the button as things stand. Out of combat only.
function B.Place()
	local b = DR.button
	if not b or W.InCombat() then return end
	local slot = state.docked
	if slot and not (slot.IsVisible and slot:IsVisible()) then slot = nil end
	if slot and not placeDocked(b, slot) then slot = nil end
	state.dockedNow = slot ~= nil
	if not slot then placeFloating(b) end
	-- docked or floating changes the words under the title (plan.here / plan.sub)
	if type(b.plan) == "table" and b.sub then
		local words = subWords(b.plan) or ""
		if words ~= b.words then
			b.words = words
			b.sub:SetText(words)
			layoutWords(b)
		end
	end
	b.face:SetShown(not state.dockedNow) -- (docked: the slot is the face)
	if wanted() then
		if not b:IsShown() then b:Show() end
	elseif b:IsShown() then
		b:Hide()
	end
	if b:IsShown() then
		local plan = b.plan
		local t = plan and plan.acceptTrade
		if t and t == DR.trade and not t.acceptSoundPlayed and t.money >= plan.acceptMin then
			t.acceptSoundPlayed = true
			if not (W.db and W.db.driverSounds == "off") then
				W.Sound("trade")
			end
		end
	end
end

-- (issue 11) the window is being dragged (on = true) or was let go. Out of combat the docked card is
-- anchored to its slot for the drag, so it follows every frame; in combat nothing is moved or anchored (the
-- 1 s look stays the fallback and re-places it once the fight is over).
local function windowDrag(on)
	local b = DR.button
	-- (T243-2) in a fight the window moves away from the button, which cannot follow: its look is taken off at once (alpha and its
	-- own words only), and the 1 s dock check brings it back should the window be put back where it was
	if on and b and W.InCombat() then B.CombatView(false) return end
	if on then
		if not b or W.InCombat() or not state.dockedNow or not state.docked then return end
		local slot = state.docked
		if not (slot.IsVisible and slot:IsVisible()) then return end
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", slot, "BOTTOMLEFT", 0, 0)
		state.following = true
		return
	end
	if not state.following then return end
	state.following = false
	state.sig = nil
	if W.InCombat() then
		W.AfterCombat(function() B.Place() end)
	else
		B.Place()
	end
end
W.Listen("WINDOW_DRAG", windowDrag)

-- The Drive tab hands the slot while it shows (nil otherwise). Out of combat only: a fight
-- freezes the button where it is until it is over.
function B.Dock(slot)
	if slot ~= nil and type(slot) ~= "table" then slot = nil end
	state.docked = slot
	state.sig = nil
	if W.InCombat() then
		W.AfterCombat(function() B.Place() end)
		return
	end
	B.Place()
end

-- Whether the button floats on screen now (not docked in the Drive tab).
function B.Floating()
	local b = DR.button
	return b ~= nil and b:IsShown() and not state.dockedNow
end

function B.Docked() return state.dockedNow == true end

function B.SetShown(on)
	btnDB().shown = on and true or false
	state.sig = nil
	W.AfterCombat(function() B.Place() end)
	call("Changed")
end

function B.SetLocked(on)
	btnDB().locked = on and true or false
end

function B.Locked() return btnDB().locked == true end

-- (2.8.0) whether the floating button may be moved now: not locked, not docked in the Drive tab, not in a fight
function B.CanMove()
	return DR.button ~= nil and not btnDB().locked and not W.InCombat() and not state.dockedNow
end

-- (2.8.0) a drag of the button (with Shift); let go, the place is saved (btnDB().pos) and kept after a reload.
function B.StartDrag()
	local b = DR.button
	if not B.CanMove() then return false end
	b:StartMoving()
	b.moving = true
	return true
end

function B.StopDrag()
	local b = DR.button
	if not (b and b.moving) then return false end
	b.moving = nil
	-- a fight that began mid-drag: the button is let go when it is over
	W.AfterCombat(function()
		b:StopMovingOrSizing()
		savePosition()
		state.sig = nil
	end)
	return true
end

function B.KeepClosed(on)
	btnDB().keepClosed = on and true or false
	W.AfterCombat(function() B.Place() end)
end

---------------------------------------------------------------------------
-- Painting and applying the plan
---------------------------------------------------------------------------

local function paint(b, plan, combat)
	local col = COLORS[plan.color] or COLORS.idle
	-- a still line along the bottom, only while something is on
	b.bar:SetColorTexture(col[1], col[2], col[3], 1)
	b.bar:SetShown(plan.color ~= nil and plan.color ~= "idle" and plan.color ~= "off" and COLORS[plan.color] ~= nil)
	local T = W.Theme
	local size = plan.titleSize and T.SIZE[plan.titleSize] and plan.titleSize or "display"
	if b.titleSize ~= size then
		b.titleSize = size
		T.SetFont(b.title, size, "bold")
	end
	b.title:SetText(plan.title or "")
	local sub = subWords(plan) or ""
	b.words = sub
	-- (the pale red can't be read on a light panel: the words' own colour there)
	local fight = T.C.veil == T.C.white and "|cffff8080" .. W.L["in combat"] .. "|r" or W.L["in combat"]
	b.sub:SetText(((combat and not plan.paused) and (fight .. "  ") or "") .. sub)
	layoutWords(b)
	-- a click is due here and the window is closed: a mark on the minimap button
	local due = (plan.type ~= nil or plan.color == "alert" or plan.lead ~= nil) and not boxOf(WuberFrame)
	if due ~= state.flashing then
		state.flashing = due
		W.UI.FlashMinimap(due)
	end
end

local function apply(b, plan)
	local was = b.applied or {}
	if was.type ~= plan.type or was.macrotext ~= plan.macrotext or was.clickbutton ~= plan.clickbutton then W.Crumb("secure attribute") end
	if was.type ~= plan.type then b:SetAttribute("type", plan.type) end
	if was.macrotext ~= plan.macrotext then b:SetAttribute("macrotext", plan.macrotext) end
	if was.clickbutton ~= plan.clickbutton then b:SetAttribute("clickbutton", plan.clickbutton) end
	b.applied = { type = plan.type, macrotext = plan.macrotext, clickbutton = plan.clickbutton }
	b.plan = plan
end

function B.Refresh()
	local b = DR.button
	if not b then return end
	local plan = DR.Plan()
	if W.InCombat() then
		-- the button cannot be changed now: it says what it holds, not the new plan
		if state.combatHidden then return end -- (#204) its look is off while its slot is gone
		paint(b, b.plan or plan, true)
		return
	end
	apply(b, plan)
	paint(b, plan, false)
	B.Place()
end

-- A fight begins. The game locks the button a moment after this event, and whatever it held
-- would then be repeated by every click: the same whispers again, a target that may have
-- become somebody else. So it is emptied while that is still allowed.
W.On("PLAYER_REGEN_DISABLED", function()
	local b = DR.button
	if not b or W.InCombat() then return end
	-- (T243-2) a fight begins in the middle of a window drag: the button is anchored to its slot for the drag, which would make the slot
	-- (and the window) protected: it goes back to its place on the screen now, while that is still allowed
	if state.following then
		state.following = false
		state.sig = nil
		B.Place()
	end
	local paused = { marks = {}, paused = true, color = "off", title = W.L["Paused during combat"], sub = W.L["the button works again after the fight"] }
	apply(b, paused)
	paint(b, paused, true)
end)

-- (#204) In a fight the button cannot be moved, hidden or docked, and it is docked over the Drive tab's slot. When
-- that slot goes away (another tab, Settings, a pushed page, the window closed or moved) the paused look would stay
-- drawn over whatever is there now. Allowed in combat: alpha and the button's own font strings. on == false hides the
-- look; true brings it back. Only a button that is docked at the moment (state.dockedNow) is touched: a floating one
-- keeps its look, it has its place on the screen. The mouse is not changeable here: a click on it does nothing (the
-- plan is the empty paused one) and the next PLAYER_REGEN_ENABLED restores everything.
function B.CombatView(on)
	local b = DR.button
	if not b or not W.InCombat() then return end
	if on == false then
		if not state.dockedNow or state.combatHidden then return end
		state.combatHidden = true
		b:SetAlpha(0)
		if b.title then b.title:SetText("") end
		if b.sub then b.sub:SetText("") end
		-- (T243-2) the button itself cannot be moved, hidden or made mouse-free now, and it still takes the clicks over the
		-- place it was left: the window (a plain frame) lifts itself above it, so its controls are on top there
		W.Fire("DRIVE_BUTTON_STALE", true)
	elseif state.combatHidden then
		state.combatHidden = nil
		W.Fire("DRIVE_BUTTON_STALE", false)
		b:SetAlpha(1)
		local plan = b.plan
		if type(plan) ~= "table" then plan = { marks = {}, paused = true, color = "off", title = W.L["Paused during combat"], sub = W.L["the button works again after the fight"] } end
		paint(b, plan, true)
	end
end

W.On("PLAYER_REGEN_ENABLED", function()
	if state.combatHidden then
		state.combatHidden = nil
		W.Fire("DRIVE_BUTTON_STALE", false)
		local b = DR.button
		if b then b:SetAlpha(1) end
	end
	state.sig = nil
	B.Refresh()
end)

-- After a click: what the macro just did is noted.
function B.Clicked()
	local b = DR.button
	local plan = b and b.plan
	if not plan then return end
	local t = now()
	if plan.type == "macro" then
		for _, m in ipairs(plan.marks or {}) do
			if m.kind == "cast" then
				-- noted before the click (PreClick); the game's own events tell the rest (in
				-- the test addon's test mode its hook stands in for the cast the macro left out)
				if m.sim then hook("cast", m.c.name, m.c) end
			elseif m.kind == "kick" then
				m.c.kickedAt = t
				m.c.kicks = (m.c.kicks or 0) + 1
				if m.c.entry then
					m.c.entry.kickedAt = t
					m.c.entry.kicks = (m.c.entry.kicks or 0) + 1
				end
				if m.crew and DR.RemoveCrew then DR.RemoveCrew(m.c.name) end
			elseif m.kind == "oops" then
				call("Remove", m.c, "oops")
			elseif m.kind == "callsum" then
				-- the summoner was asked; in a raid the ask is their claim on the raider
				m.c.calledAt = t
				calls[m.summoner] = { name = m.c.name, at = t }
				if mode() == "raid" then call("Do", "CAST", m.c.name, m.summoner) end
			elseif m.kind == "raidsum" then
				raidTold[m.c.key or W.Key(m.c.name) or "?"] = t
			elseif m.kind == "callout" then
				call("MarkSummonCallout", m.c and m.c.name, t)
			elseif DR.MarkSent then
				DR.MarkSent(m.c, m.kind)
			end
		end
	end
	if plan.box and DR.OpenBox then DR.OpenBox(plan.box.c, plan.box.kind, plan.box.mine) end
	-- what was noted is not noted twice, should a second click come before the next plan
	b.plan = { marks = {}, color = plan.color, title = plan.title, sub = plan.sub, type = plan.type, paused = plan.paused }
	call("Changed")
end

local function preClick(self)
	-- (2.4) out of combat the plan is made afresh for this click, after one more look at what the game says about
	-- each waiting rider's summon (DR.SummonLook): a rider who got a summon this second is not cast on. In combat
	-- the button was emptied when the fight began and nothing is changed here.
	if not W.InCombat() then
		call("SummonLook")
		B.Refresh()
	end
	-- What this click is about to do is noted before the game answers: the summon it casts,
	-- and the whispers whose echo ("To Dan: ...") is watched for.
	local plan = self.plan
	if plan and plan.lead and type(plan.lead.run) == "function" then
		-- the lead handover: this click is the hardware event PromoteToLeader needs
		local fix = plan.lead
		self.plan = { marks = {}, color = plan.color, title = plan.title, sub = plan.sub }
		local ok, err = pcall(fix.run)
		if not ok then W.Error("drive lead", err) end
		return
	end
	if not plan or plan.type ~= "macro" then return end
	local told = {}
	for _, m in ipairs(plan.marks or {}) do
		if m.kind == "cast" then
			DR.castIntent = { name = m.c.name, at = now() }
		elseif m.kind ~= "kick" and m.kind ~= "callsum" and m.kind ~= "callout" then
			told[#told + 1] = m.c -- a whisper: its echo is watched (a party/raid line has none)
		end
	end
	if #told > 0 and DR.WatchEcho then DR.WatchEcho(told) end
end

local function tooltip(self)
	-- (design 4) Wuber's own tip card (T.TipShow: not a secure frame, so it may show in combat); the words are
	-- as they were, a line's colour is a theme token
	local Th = W.Theme
	if not (type(Th) == "table" and type(Th.TipShow) == "function") then return end
	local plan = self.plan or {}
	local lines = {}
	local fullSub = subWords(plan) or plan.sub
	if type(fullSub) == "string" and fullSub ~= "" then
		lines[#lines + 1] = { fullSub, "text" }
	end
	if plan.say then
		lines[#lines + 1] = { W.Lf("A click %s.", plan.say), "text" }
	elseif plan.type == "click" then
		lines[#lines + 1] = { W.L["A click presses Trade in the trade window."], "text" }
	else
		lines[#lines + 1] = { W.L["Nothing to click right now: the button says what comes next."], "text" }
	end
	local key = btnDB().key
	lines[#lines + 1] = (key and (W.Lf("Your key %s clicks it too.", key) .. " ") or "") .. W.L["Shift-drag moves it when it floats."]
	if plan.macrotext then
		-- (round 13, I8) the macro as it runs, with what each /cast casts said plainly (whatever
		-- name the macro was built with)
		local shown = ("\n" .. tostring(plan.macrotext)):gsub("\n/cast[^\n]*", function() return "\n" .. W.L["/cast the summoning spell"] end):sub(2)
		lines[#lines + 1] = " "
		lines[#lines + 1] = shown
	end
	Th.TipShow(self, (type(plan.title) == "string" and plan.title ~= "") and plan.title or W.L["Wride driving"], lines, "ANCHOR_TOPLEFT")
end

-- The look: the glass panel, a line along the bottom, a title and the words under it
local function skinButton(b)
	local T = W.Theme
	b.face = T.Glass(b, 18)
	b.bar = b:CreateTexture(nil, "ARTWORK")
	b.bar:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 18, 1)
	b.bar:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -18, 1)
	b.bar:SetHeight(3)
	b.bar:Hide()
	local light = b:CreateTexture(nil, "HIGHLIGHT")
	light:SetAllPoints(b)
	light:SetColorTexture(1, 1, 1, 1)
	T.Colour(light, "veil", 0.05)
	b.title = T.Text(b, "display", "text", "LEFT", "bold")
	b.sub = T.Text(b, "body", "text", "LEFT", "regular")
	b.sub:SetWordWrap(true)
	b.sub:SetMaxLines(3)
	T.WorldText(b.title)
	T.WorldText(b.sub)
end

function DR.BuildButton()
	if DR.button then return DR.button end
	if W.InCombat() then
		W.AfterCombat(DR.BuildButton)
		return nil
	end
	local b = CreateFrame("Button", "WuberDriveButton", UIParent, "SecureActionButtonTemplate")
	DR.button = b
	b:SetSize(WIDTH, HEIGHT)
	b:SetFrameStrata("MEDIUM")
	b:SetClampedToScreen(true)
	b:SetMovable(true)
	b:EnableMouse(true)
	b:RegisterForClicks("LeftButtonUp")
	b:RegisterForDrag("LeftButton")
	-- acts when the key or the mouse button comes up, whatever the action bars are set to
	b:SetAttribute("useOnKeyDown", false)

	skinButton(b)

	b:SetScript("OnDragStart", function(self)
		if not (type(IsShiftKeyDown) == "function" and IsShiftKeyDown()) then return end
		B.StartDrag()
	end)
	b:SetScript("OnDragStop", function() B.StopDrag() end)
	b:SetScript("PreClick", function(self, _, down)
		if down then return end -- the action is on the way up (useOnKeyDown false)
		-- (Design 1) the big button answers with the same soft click as every control. It is a secure button: no
		-- mouse-down script is put on it, so the sound is here, in the script it always had (nothing on it is read)
		W.Sound("click")
		local ok, err = pcall(preClick, self)
		if not ok then W.Error("drive click", err) end
	end)
	b:SetScript("PostClick", function(_, _, down)
		if down then return end
		local ok, err = pcall(B.Clicked)
		if not ok then W.Error("drive click", err) end
	end)
	-- its own tooltip (what the click does, then the macro); marked like a T.Tip for the
	-- "every control has a tip" walk
	b.wuberTip = { title = W.L["The big button"], text = W.L["Does what it says: one click, one step."], own = true }
	b:SetScript("OnEnter", function(self) W.Safe("drive tooltip", tooltip, self) end)
	b:SetScript("OnLeave", function(self)
		local Th = W.Theme
		if type(Th) == "table" and type(Th.TipHide) == "function" then Th.TipHide(self) end
	end)
	b:Hide()
	B.Refresh()
	DR.ApplyBinding()
	return b
end

---------------------------------------------------------------------------
-- Skip: the rider the big button is about to whisper or summon is dropped
---------------------------------------------------------------------------
-- For a name picked up by mistake. Click: off the list (nothing is said to them).
-- Shift-click: blocked as well. Not a secure button: it works in combat too.

-- The customer the next click is about, and what it would do to them.
function DR.SkipTarget()
	local b = DR.button
	local plan = (b and b.plan) or DR.Plan()
	for _, m in ipairs(plan and plan.marks or {}) do
		if m.c and m.kind ~= "kick" then return m.c, m.kind end
	end
	if plan and plan.box and plan.box.c then return plan.box.c, plan.box.kind end
	-- otherwise the next one waiting who has not been summoned yet (AUD-93: sell mode only; a raid
	-- console has its own queue, and a leftover sell customer is not on it)
	if mode() == "raid" then return nil end
	for _, c in ipairs(sorted()) do
		local s = c.state
		if s == "queued" or s == "invited" or s == "joined" or (s == "lead" and (c.wantsPrice or c.busy)) then return c, s end
	end
	return nil
end

function DR.Skip(block)
	local c, kind = DR.SkipTarget()
	if not c then return nil end
	if kind == "refuse" or kind == "moved" or kind == "mailpay" or (type(DR.refusals) == "table" and DR.refusals[c.key] == c)
		or (type(DR.moved) == "table" and DR.moved[c.key] == c) then
		c.told = true -- a blocked player (or one dropped for a place we left; or a rider who left owing, Drive.Mail): just not answered
		call("Changed")
		return c
	end
	if mode() == "raid" then
		-- a raider: off the raid queue (raids have no blocklist)
		call("RaidDrop", c.name, "skip")
		W.Print(W.Lf("%s is off the raid's summon list.", W.ShowName(c.name, "rider", "as")))
		call("Changed")
		return c
	end
	if block then
		call("Blacklist", c.name, "skipped and blocked by hand")
		W.Print(W.Lf("%s is skipped and blocked.", W.ShowName(c.name, "rider", "as")))
	else
		call("Do", "DROP", c.name)
		if units()[c.key] and isLeader() then W.Print(W.Lf("%s is skipped. They are still in the group: right-click their portrait to remove them.", W.ShowName(c.name, "rider", "as")))
		else W.Print(W.Lf("%s is skipped.", W.ShowName(c.name, "rider", "as"))) end
	end
	call("Changed")
	return c
end

---------------------------------------------------------------------------
-- The watch: a floating button that is wanted is always seen
---------------------------------------------------------------------------
-- Another addon or the game can leave the floating button hidden, faded or off the screen. Once a second it is looked at;
-- a fault that holds for two looks is put right (out of combat).

-- Why the floating button cannot be seen now, or nil.
local function unseen(b)
	if not b:IsShown() then return "hidden" end
	-- its own alpha: another addon fading UIParent is not ours to fix
	local a = type(b.GetAlpha) == "function" and N(b:GetAlpha()) or nil
	if a and a < 0.05 then return "faded" end
	local ue, be = N(UIParent:GetEffectiveScale()), N(b:GetEffectiveScale())
	local sw, sh = N(UIParent:GetWidth()), N(UIParent:GetHeight())
	local l, r, bt, tp = N(b:GetLeft()), N(b:GetRight()), N(b:GetBottom()), N(b:GetTop())
	if not (ue and ue > 0 and be and sw and sh and l and r and bt and tp) then return "lost" end
	local k = be / ue
	l, r, bt, tp = l * k, r * k, bt * k, tp * k
	local fits = r - l <= sw + 1 and tp - bt <= sh + 1
	if r - l < 1 or tp - bt < 1 or (fits and (l < -1 or bt < -1 or r > sw + 1 or tp > sh + 1)) then return "off screen" end
	return nil
end

local function watch(b)
	local why = wanted() and unseen(b) or nil
	if state.watchSeen ~= why or not why then
		state.watchSeen = why
		return
	end
	state.watchSeen = nil
	if why == "faded" then b:SetAlpha(1) end
	state.sig = nil
	B.Place()
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

W.OnLogin(function()
	DR.BuildButton()
end)

W.Listen("DRIVE", function() B.Refresh() end)
-- (2.6.5) the game window or the UI scale changed: the size that fits the screen is worked out again (B.Place waits out a fight)
W.On("DISPLAY_SIZE_CHANGED", function() B.Place() end)
W.On("UI_SCALE_CHANGED", function() B.Place() end)
W.Listen("DRIVE_CREW", function()
	state.sig = nil
	B.Refresh()
	-- joining or leaving a crew can turn the engine on or off here: the key follows
	if DR.button and state.bindActive ~= (call("Lock") == nil and call("Active") == true) then DR.ApplyBinding() end
end)
-- the window opened, closed or was put elsewhere
W.Listen("WINDOW_SHOWN", function() B.Refresh() end)
W.Listen("PROVIDER", function()
	-- (AUD-92) another driver took over (or gave back): the button is re-placed, so it leaves the screen
	state.sig = nil
	B.Refresh()
	if DR.button and state.bindActive ~= (call("Lock") == nil and call("Active") == true) then DR.ApplyBinding() end
end)

W.OnLogin(function()
	W.Every(1, function()
		local b = DR.button
		if not b or W.InCombat() or b.moving then return end
		if state.dockedNow then B.Place() else W.Safe("drive button watch", watch, b) end
	end)
end)
