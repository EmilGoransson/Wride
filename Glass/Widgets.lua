-- Module: Glass.Widgets
-- Purpose: the few controls every screen is made of: button, row, text field, switch, stepper, scroll area. Still: a
--   control only changes when it is told to.
-- API: W.Glass (G): G.Script, G.Button, G.Round, G.Box, G.Field, G.Switch, G.Stepper, G.Scroll
local _, W = ...
W.Module("Glass.Widgets", { "Glass.Theme" })
local T = W.Theme
local G = {}
W.Glass = G

-- a script whose error is noted, not thrown
function G.Script(frame, script, fn)
	frame:SetScript(script, function(...) W.Safe("glass " .. script, fn, ...) end)
end

---------------------------------------------------------------------------
-- Button: styles "main" (accent), "plain", "danger"
---------------------------------------------------------------------------

local STYLE = {
	main = { "accent", 0.92, "ink" },
	plain = { "white", 0.10, "white" },
	danger = { "red", 0.22, "white" },
}
local OFF = { "white", 0.05, "muted" }

local function paint(b)
	local s = b.inactive and OFF or STYLE[b.style]
	b.surface:SetColor(s[1], (b.over and not b.inactive) and math.min(1, s[2] + 0.08) or s[2])
	b.label:SetTextColor(T.RGB(s[3]))
end
local function setLabel(b, text) b.label:SetText(text) end
local function setStyle(b, style)
	if b.style == style then return end
	b.style = style
	paint(b)
end
-- an inactive button is dim; its click still runs (it may say why)
local function setActive(b, on)
	local off = not on or nil
	if b.inactive == off then return end
	b.inactive = off
	paint(b)
end

function G.Button(parent, w, h, style, text, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	b.style = style or "plain"
	b.surface = T.Surface(b, "white", 0.1, math.min(12, h / 2))
	b.label = T.Text(b, h >= 36 and "body" or "sub", "white", "CENTER", "medium")
	b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
	T.Fit(b.label, w - 12)
	b.SetLabel, b.SetStyle, b.SetActive = setLabel, setStyle, setActive
	b:SetScript("OnEnter", function(self) self.over = true paint(self) end)
	b:SetScript("OnLeave", function(self) self.over = nil paint(self) end)
	b:SetScript("OnHide", function(self) self.over = nil paint(self) end)
	b:RegisterForClicks("LeftButtonUp")
	if onClick then
		G.Script(b, "OnClick", function(self)
			W.Sound("click")
			onClick(self)
		end)
	end
	paint(b)
	b.label:SetText(text)
	return b
end

-- a round button with a picture of Media/glass in place of words, grey until the pointer is on it. picture: its size;
-- colour, alpha: its glass. b:SetLit(on): the picture in the accent colour
function G.Round(parent, size, file, picture, colour, alpha, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.surface = T.Surface(b, colour, alpha, size / 2)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(picture, picture)
	b.icon:SetPoint("CENTER")
	b.icon:SetTexture(T.MEDIA .. "glass\\" .. file)
	local function look() b.icon:SetVertexColor(T.RGB(b.lit and "accent" or b.over and "white" or "muted")) end
	function b.SetLit(_, on) b.lit = on == true look() end
	b:SetScript("OnEnter", function() b.over = true look() end)
	b:SetScript("OnLeave", function() b.over = nil look() end)
	b:SetScript("OnHide", function() b.over = nil look() end)
	b:RegisterForClicks("LeftButtonUp")
	G.Script(b, "OnClick", function()
		W.Sound("click")
		onClick(b)
	end)
	b:SetLit(false)
	return b
end

-- a quiet panel for a row or a group
function G.Box(parent, w, h, kind)
	local f = CreateFrame(kind or "Frame", nil, parent)
	f:SetSize(w, h)
	f.surface = T.Surface(f, "white", 0.06, 12)
	return f
end

---------------------------------------------------------------------------
-- Text field: opts { hint, max, numeric?, onChange(text), onDone(text), get() }
---------------------------------------------------------------------------

function G.Field(parent, w, h, opts)
	local f = G.Box(parent, w, h)
	f.surface:SetColor("white", 0.09)
	local e = CreateFrame("EditBox", nil, f)
	f.edit = e
	e.glassField = true
	e:SetPoint("TOPLEFT", f, "TOPLEFT", 12, 0)
	e:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -30, 0)
	e:SetAutoFocus(false)
	e:SetMaxLetters(opts.max or 48)
	T.SetFont(e, "body", "regular")
	e:SetTextColor(1, 1, 1)
	f.hint = T.Text(f, "body", "muted", "LEFT", "regular")
	f.hint:SetPoint("LEFT", f, "LEFT", 12, 0)
	T.Fit(f.hint, w - 44)
	f.hint:SetText(opts.hint)
	local clear = CreateFrame("Button", nil, f)
	clear:SetSize(28, h)
	clear:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	clear.x = T.Text(clear, "heading", "muted", "CENTER", "regular")
	clear.x:SetPoint("CENTER")
	clear.x:SetText("\195\151")
	clear:Hide()
	f.clear = clear

	local function look()
		local text = e:GetText() or ""
		if text == "" then f.hint:Show() clear:Hide() else f.hint:Hide() clear:Show() end
	end
	-- f:Set(text): from the code; the field's own onChange is not called
	function f.Set(_, text)
		text = text or ""
		if e:GetText() == text then return end
		f.setting = true
		e.glassText = text -- (the font follows the letters)
		T.SetFont(e, "body", "regular")
		e:SetText(text)
		f.setting = nil
		look()
	end
	local function done()
		if opts.onDone and not f.dropped then opts.onDone(e:GetText() or "") end
		f.dropped = nil
	end
	G.Script(e, "OnTextChanged", function(self, user)
		look()
		if user and not f.setting then
			self.glassText = self:GetText()
			T.SetFont(self, "body", "regular")
			if opts.onChange then opts.onChange(self:GetText() or "") end
		end
	end)
	G.Script(e, "OnEnterPressed", function(self) self:ClearFocus() end)
	G.Script(e, "OnEscapePressed", function(self)
		if opts.get then f.dropped = true f:Set(opts.get()) end
		self:ClearFocus()
	end)
	G.Script(e, "OnEditFocusLost", function(self)
		self:HighlightText(0, 0)
		done()
	end)
	-- the rest of the panel puts the cursor in the field
	f:EnableMouse(true)
	G.Script(f, "OnMouseDown", function() e:SetFocus() end)
	G.Script(clear, "OnClick", function()
		f:Set("")
		if opts.onChange then opts.onChange("") end
		if opts.onDone and not e:HasFocus() then opts.onDone("") end
	end)
	look()
	return f
end

---------------------------------------------------------------------------
-- Settings rows
---------------------------------------------------------------------------

local function line(parent, w, text)
	local f = CreateFrame("Button", nil, parent)
	f:SetSize(w, 36)
	f.label = T.Text(f, "body", "white", "LEFT", "regular")
	f.label:SetPoint("LEFT", f, "LEFT", 0, 0)
	T.Fit(f.label, w - 130)
	f.label:SetText(text)
	return f
end

-- a labelled switch: get() -> on; set(on)
function G.Switch(parent, w, text, get, set)
	local f = line(parent, w, text)
	local track = CreateFrame("Frame", nil, f)
	track:SetSize(42, 24)
	track:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	track.surface = T.Surface(track, "white", 0.12, 12)
	local knob = CreateFrame("Frame", nil, track)
	knob:SetSize(18, 18)
	T.Surface(knob, "white", 0.95, 9, true)
	function f.Sync()
		local on = get() == true
		f.on = on
		track.surface:SetColor(on and "accent" or "white", on and 0.9 or 0.12)
		knob:ClearAllPoints()
		knob:SetPoint(on and "RIGHT" or "LEFT", track, on and "RIGHT" or "LEFT", on and -3 or 3, 0)
	end
	G.Script(f, "OnClick", function()
		W.Sound("click")
		set(not get())
		f.Sync()
	end)
	f.Sync()
	return f
end

-- a labelled value with - and +: say() -> the value's words; step(-1 | 1)
function G.Stepper(parent, w, text, say, step)
	local f = line(parent, w, text)
	f.more = G.Round(f, 26, "plus", 16, "white", 0.1, function() step(1) f.Sync() end)
	f.more:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	f.value = T.Text(f, "body", "white", "CENTER", "medium")
	f.value:SetPoint("RIGHT", f.more, "LEFT", -4, 0)
	T.Fit(f.value, 56)
	f.less = G.Round(f, 26, "minus", 16, "white", 0.1, function() step(-1) f.Sync() end)
	f.less:SetPoint("RIGHT", f.value, "LEFT", -4, 0)
	function f.Sync() f.value:SetText(say()) end
	f.Sync()
	return f
end

---------------------------------------------------------------------------
-- A list that scrolls by the wheel, a step at a time (no glide)
---------------------------------------------------------------------------

-- G.Scroll(parent, w, h, step, onScroll) -> frame, body (put the rows on body); frame:SetContent(height). step: a row's height with
-- its gap; h a whole number of steps, so a row is never cut (a secure button lies over a whole button or none)
function G.Scroll(parent, w, h, step, onScroll)
	local s = CreateFrame("ScrollFrame", nil, parent)
	s:SetSize(w, h)
	local body = CreateFrame("Frame", nil, s)
	body:SetSize(w, h)
	s:SetScrollChild(body)
	s.at, s.content = 0, h
	local bar = s:CreateTexture(nil, "OVERLAY")
	bar:SetColorTexture(1, 1, 1, 0.25)
	bar:SetWidth(2)
	local function place()
		local view = W.Num(s:GetHeight()) or h
		local most = math.ceil(math.max(0, s.content - view) / step - 0.01) * step
		s.at = math.max(0, math.min(most, s.at))
		s:SetVerticalScroll(s.at)
		if most < 1 then bar:Hide() return end
		local len = math.max(20, view * view / s.content)
		bar:ClearAllPoints()
		bar:SetHeight(len)
		bar:SetPoint("TOPRIGHT", s, "TOPRIGHT", 6, -(view - len) * s.at / most)
		bar:Show()
	end
	function s.SetContent(_, height)
		s.content = height
		body:SetHeight(math.max(1, height))
		place()
	end
	function s.Top() s.at = 0 place() end
	s:EnableMouseWheel(true)
	function s.Wheel(delta)
		s.at = s.at - (delta > 0 and step or -step)
		place()
		if onScroll then onScroll() end
	end
	G.Script(s, "OnMouseWheel", function(_, delta) s.Wheel(delta) end)
	place()
	return s, body
end
