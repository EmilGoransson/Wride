-- Module: Glass.Commands
-- Purpose: /wride and /ride, and the names of the two key bindings (Bindings.xml).
-- API: W.SlashCommand, W.MissingParts, SLASH_WRIDE1, SLASH_WRIDE2, SLASH_WRIDE3, SlashCmdList.WRIDE, BINDING_HEADER_WUBER, BINDING_NAME_WUBER_TOGGLE
-- From: Wuber's UI/Commands.lua
--
-- /wride opens or closes the window; "/wride <place>" lists the Warlocks who go there; settings, drive [command], price, ping,
-- minimap, status. For testing: mem, advanced, updates, findlog, debug, perf, language.
local _, W = ...
W.Module("Glass.Commands", { "Glass.Window", "Glass.Driver" })
local S = W.Mod("Glass.State")
local UI = W.UI
local str, num, say = W.Str, W.Num, W.Print
local Y, R = "|cffffd200", "|r"

local function trim(s) return ((str(s) or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function engineOn() return S.call(W.Drive.Active) == true end

-- "/wride drive" opens the Drive tab; with words after it, the driver engine's own commands (Drive/Commands.lua)
local function drive(rest)
	local low, provider = rest:lower(), W.Provider()
	if rest == "" or not provider and (engineOn() or low ~= "on" and low ~= "off") then
		W.Drive.Command(rest)
		return
	end
	if provider then
		say(W.Lf("You drive with %s. Use its own window.", provider))
		return
	end
	local ok, why = W.SetDriving(low == "on")
	if not ok then
		say(why == "class" and W.Lf("Set up driving in the Drive tab first (%s): pick the Warlock who summons for you.", Y .. "/wride drive" .. R)
			or W.L["You can't drive right now."])
	else
		say(low == "on" and W.Lf("You're online as a driver at %s.", W.Money(W.Char().price)) or W.L["You're offline."])
	end
end

local function price(arg)
	local provider, c = W.Provider(), W.Char()
	if provider then say(W.Lf("%s sets your price.", provider)) return end
	if arg == "" then
		say(W.Lf("Your price is %s. Change it with %s.", W.Money(c.price), Y .. "/wride price 50s" .. R))
		return
	end
	local copper = W.ParseMoney(arg)
	if not copper then
		say(W.Lf("That isn't a price. Try %s or %s.", Y .. "/wride price 50s" .. R, Y .. "/wride price 1g" .. R))
	elseif copper < W.MIN_PRICE then
		say(W.Lf("The lowest fare on Wride is %s. A driver's time is worth it.", W.Money(W.MIN_PRICE)))
	elseif copper > 99999999 then -- (the most the network carries)
		say(W.Lf("The highest fare on Wride is %s.", W.Money(99999999)))
	else
		if engineOn() then W.Safe("price", W.Drive.SetPrice, copper) end
		c.price = copper
		W.Fire("SETTINGS", "price")
		W.SendBeacon()
		say(W.Lf("Your price is now %s.", W.Money(copper)))
	end
end

local function ping()
	local sent, why = W.Ping()
	if sent then say(W.L["Drivers have been asked to check in."])
	elseif why == "offline" then say(S.OnNetwork() and W.L["Can't ping right now"] or W.L["Wride can't send messages right now."])
	else say(W.Lf("Wait %s s before asking again.", tostring(why))) end
end

local function status()
	say(W.Lf("version %s.", tostring(W.VERSION)))
	for _, line in ipairs(W.NetStatusLines()) do say(line) end
	local provider, r, n = W.Provider(), W.ride, W.net
	if provider then say(W.Lf("Driving: with %s.", provider))
	elseif W.DriverBeacon() then say(W.Lf("Driving: online at %s. Requests waiting: %s.", W.Money(W.Char().price), #W.incoming))
	else say(W.L["Driving: offline."]) end
	if r then say(W.Lf("Your ride: %s, %s with %s.", tostring(r.state), W.PlaceLabel(tostring(r.dest)), W.ShowName(r.driver, "driver"))) end
	-- (the Request button's secure overlay: ready, or what keeps it off the button)
	say(W.Lf("Messages: %s sent, %s heard, %s failed, %s waiting.", n.sent, n.heard, n.failed, W.QueueLength()) .. " " .. (str(UI.RequestButtonLine()) or ""))
end

local function mem()
	local kb
	if type(UpdateAddOnMemoryUsage) == "function" and type(GetAddOnMemoryUsage) == "function" then
		pcall(UpdateAddOnMemoryUsage)
		kb = num(S.call(GetAddOnMemoryUsage, "Wride"))
	end
	if not kb then say(W.L["Memory usage isn't available right now."])
	elseif kb >= 1024 then say(W.Lf("Wride memory: %.2f MB (%d KB).", kb / 1024, math.floor(kb + 0.5)))
	else say(W.Lf("Wride memory: %.0f KB.", kb)) end
end

local COMMANDS = {
	[""] = function() UI.Toggle() end,
	drive = drive, price = price, ping = ping, status = status, mem = mem,
	settings = function() UI.Show("settings") end,
	minimap = function()
		W.db.minimapHidden = not W.db.minimapHidden
		W.Fire("SETTINGS", "minimapHidden")
		say(W.db.minimapHidden and W.Lf("%s: off.", W.L["Minimap button"]) or W.Lf("%s: on.", W.L["Minimap button"]))
	end,
	advanced = function()
		W.SetAdvanced(not W.Advanced())
		say(W.Advanced() and W.L["Advanced mode: on."] or W.L["Advanced mode: off."])
	end,
	updates = function(rest)
		local v = rest:lower()
		if v == "on" or v == "off" then
			W.db.updateNotes = v == "on"
			W.Fire("SETTINGS", "updateNotes")
		end
		say(W.db.updateNotes ~= false and W.L["Update notes: on."] or W.L["Update notes: off."])
	end,
	findlog = function(rest) if W.FindLog then (rest:lower() == "clear" and W.FindLog.Clear or W.FindLog.Print)() end end,
	debug = function() for _, l in ipairs(S.call(W.Drive.PortalFactLines) or {}) do say(l) end end,
	perf = function(rest) if W.Perf then W.Perf.Command(rest) end end,
	language = function(rest) W.Locale.Command(rest) end,
}
COMMANDS.help, COMMANDS.options = COMMANDS.settings, COMMANDS.settings

local function run(msg)
	msg = trim(msg)
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	local fn = COMMANDS[cmd:lower()]
	if fn then fn(rest) return end
	-- a place, or a name: the list of those Warlocks. Nothing is asked: that takes the player's own click
	local place, _, words = W.PlaceFromWords(msg)
	UI.SetSearch(place and place.name or words)
	UI.Show("list")
end
W.SlashCommand = run

---------------------------------------------------------------------------
-- A /reload after an update that added files loads only the old ones
---------------------------------------------------------------------------

local PARTS = { "Glass.Ride", "Glass.Drive", "Glass.Settings", "Glass.Pay", "Glass.Notice", "Drive.Core", "Drive.Button", "Drive.Commands", "Net.Channels" }
local RINGS = { { "Rings", "tick" }, { "RingBudget", "arrange" }, { "RingGuard", "drop" }, { "RingRider", "tick" }, { "RingTurn", "step" },
	{ "RingList", "tick" }, { "RingTrust", "tick" } }
function W.MissingParts()
	local out = {}
	for _, name in ipairs(PARTS) do if not W.modules[name] then out[#out + 1] = (name:gsub("%.", "_")) end end
	if W.RINGS_WAS_ON then
		for _, p in ipairs(RINGS) do
			if not W.modules["Net." .. p[1]] or type(W.Mod("Net." .. p[1])[p[2]]) ~= "function" then out[#out + 1] = "Net_" .. p[1] end
		end
	end
	return out
end
-- the ring network runs whole or not at all
local function checkRings()
	if not W.RINGS_ON then return end
	W.RINGS_WAS_ON = true
	for _, n in ipairs(W.MissingParts()) do if n:find("^Net_Ring") then W.RINGS_ON, W.RINGS_LISTS_ON = false, false end end
end
checkRings()
W.OnLogin(function()
	checkRings()
	local missing = W.MissingParts()
	if #missing == 0 then return end
	W.Debug("update", "not loaded: " .. table.concat(missing, ", "))
	W.After(3, function() UI.Toast(W.L["Restart the game to finish updating Wride."], "warn") end)
end)

-- with the game's Gamepad UI on no slash command is registered (the chat box would close itself inside the addon's code)
if not W.GamepadUI() then
	SLASH_WRIDE1 = "/wride"
	SLASH_WRIDE2 = "/ride"
	SLASH_WRIDE3 = "/wyft" -- the old name
end
BINDING_HEADER_WUBER = "Wride"
W.LWords(function() -- (the game reads these two globals: set again when the language changes)
	BINDING_NAME_WUBER_TOGGLE = W.L["Open or close Wride"]
	_G["BINDING_NAME_CLICK WuberDriveButton:LeftButton"] = W.L["Key for the big button"]
end)
-- (also with the Gamepad UI: the key binding calls it)
if type(SlashCmdList) == "table" then SlashCmdList["WRIDE"] = function(msg) W.Safe("/wride", run, msg) end end
