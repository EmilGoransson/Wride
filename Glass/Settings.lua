-- Module: Glass.Settings
-- Purpose: one short page. Every other saved choice of an older version keeps its value and its effect; it just has no row.
local _, W = ...
W.Module("Glass.Settings", { "Glass.Window" })
local Win, S = W.Mod("Glass.Window"), W.Mod("Glass.State")
local G, UI = W.Glass, W.UI

local function set(key, value)
	W.db[key] = value
	W.Fire("SETTINGS", key)
end
local function step(v, dir, by, lo, hi) return math.max(lo, math.min(hi, math.floor(v / by + 0.5) * by + dir * by)) end

Win.Page("Settings", function(body)
	local rows, y = {}, 0
	local function add(row)
		row:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
		y = y + 44
		rows[#rows + 1] = row
		return row
	end
	local w = Win.INNER
	add(G.Stepper(body, w, W.L["Window size"], function() return ("%d%%"):format(UI.WantedScale() * 100 + 0.5) end,
		function(dir) set("scale", step((W.Num(W.db.scale) or UI.WantedScale()) * 100, dir, 10, 50, 200) / 100) end))
	-- how solid the glass is: 40% (the world shows through) to 100%
	add(G.Stepper(body, w, W.L["Glass"], function() return ("%d%%"):format(100 - W.Theme.GlassShare() * 100 + 0.5) end,
		function(dir) set("glass", 100 - step(100 - W.Theme.GlassShare() * 100, dir, 10, 40, 100)) end))
	add(G.Dots(body, w, W.L["Colours"], W.Theme.THEMES, function() return W.Theme.theme end, function(theme) set("theme", theme.key) end))
	add(G.Switch(body, w, W.L["Sounds"], function() return W.db.sound == true end, function(on) set("sound", on) end))
	add(G.Switch(body, w, W.L["Minimap button"], function() return not W.db.minimapHidden end, function(on) set("minimapHidden", not on) end))
	add(G.Stepper(body, w, W.L["Most I'll pay for a one-tap ride"], function() return (W.Num(W.db.bookMaxGold) or 10) .. "g" end,
		function(dir) set("bookMaxGold", step(W.Num(W.db.bookMaxGold) or 10, dir, 1, 1, 20)) end))
	-- (driving) one whisper back to a clear public request for my place
	add(G.Switch(body, w, W.L["Whisper back to public requests"], function() return S.call(W.Drive.Opt, "autoReply") ~= false end,
		function(on) S.call(W.Drive.SetOpt, "autoReply", on) end))
	return { Draw = function() for _, r in ipairs(rows) do r.Sync() end return false end }
end)
