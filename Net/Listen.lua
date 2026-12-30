-- Wuber's channel, beside Wyft's own (Net.Channels). Wuber drivers are heard there, and what Wyft says on its own channel is
-- said once there too (Net.Transport), so Wuber riders and older Wyft versions still find Wyft drivers. Nothing that goes wrong
-- on it touches Wyft's own channel: a change to Wuber's cannot cut Wyft users off from each other.
local _, W = ...

local WAIT = 20 -- s a message may wait for the join of Wuber's channel
local waiting = {} -- kind -> { at, args }

function W.WuberChannel()
	local f = W.Str(W.Faction and W.Faction() or "")
	f = f and f:sub(1, 1):upper()
	if f ~= "H" and f ~= "A" then return nil end
	return "WuberRide" .. f
end

function W.IsWuberChannel(name)
	name = W.Str(name)
	local ours = W.WuberChannel()
	return name ~= nil and ours ~= nil and name:lower():gsub("^%d+%.%s*", "") == ours:lower()
end

local function joined(name)
	local ok, id = pcall(GetChannelName, name)
	return ok and type(id) == "number" and id > 0
end

-- The channel to send a copy on, else nil. The message is kept a moment when the join has not taken yet.
function W.WuberCopyOn(kind, args)
	local name = W.WuberChannel()
	if not name then return nil end
	if joined(name) then return name end
	waiting[kind == "X" and "D" or kind] = { at = GetTime(), kind = kind, args = args }
	return nil
end

-- In while Wyft is on its own channel, out when it leaves (never out while the Wuber addon runs and needs it).
function W.ListenWuber()
	local name = W.WuberChannel()
	if not name then return end
	if W.OnNetwork() then
		if joined(name) then
			if next(waiting) then
				local due = waiting
				waiting = {}
				if W.HideChannel then W.HideChannel(name) end
				for _, m in pairs(due) do
					if GetTime() - m.at <= WAIT then W.CopyToWuber(m.kind, unpack(m.args, 1, m.args.n)) end
				end
			end
			return
		end
		if W.InBattleground and W.InBattleground() then return end
		local join = JoinTemporaryChannel or JoinChannelByName
		if join then pcall(join, name) end
		if W.HideChannel then W.HideChannel(name) end
	elseif joined(name) and LeaveChannelByName and not C_AddOns.IsAddOnLoaded("Wuber") then
		waiting = {}
		pcall(LeaveChannelByName, name)
	end
end

W.Listen("NETWORK", function(on)
	if not on then return end
	W.ListenWuber()
	W.After(2, W.ListenWuber) -- (the join takes a moment; then what waited goes)
	W.After(5, W.ListenWuber)
end)
W.OnLogin(function() W.Every(10, W.ListenWuber) end)
