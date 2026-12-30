-- Loads every file in the toc against a stub WoW API, then checks that drivers rank by price alone.
-- usage: lua5.1 tools/test.lua [addonDir] [tocName]
local dir, toc = arg[1] or ".", arg[2] or "Wyft.toc"
local stub
stub = setmetatable({}, {
	__index = function() return stub end, __call = function() return stub end, __newindex = function() end,
	__concat = function() return "" end, __add = function() return 0 end, __sub = function() return 0 end,
	__mul = function() return 0 end, __div = function() return 0 end, __unm = function() return 0 end,
	__lt = function() return false end, __le = function() return false end, __len = function() return 0 end,
})
local api = { CreateFrame = true, hooksecurefunc = true, C_Timer = true, C_AddOns = true, C_ChatInfo = true, Enum = true }
setmetatable(_G, { __index = function(_, k)
	if api[k] or k:match("^C_") or k == "UIParent" or k == "GameTooltip" then return stub end
end })
unpack = unpack or table.unpack
bit = { band = function() return 0 end, bor = function() return 0 end, bxor = function() return 0 end, lshift = function() return 0 end, rshift = function() return 0 end }
strsplit = function(sep, s) return s end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
GetTime = function() return 1000 end
time, date = os.time, os.date
GetLocale = function() return "enUS" end
tinsert, wipe = table.insert, function(t) for k in pairs(t) do t[k] = nil end return t end
UISpecialFrames, SlashCmdList, StaticPopupDialogs = {}, {}, {}
format, floor, max, min, abs = string.format, math.floor, math.max, math.min, math.abs
strlower, strupper, strfind, strsub, strlen, strmatch, gsub = string.lower, string.upper, string.find, string.sub, string.len, string.match, string.gsub

local W, failed = {}, 0
for line in io.lines(dir .. "/" .. toc) do
	local file = line:gsub("\r", ""):match("^([^#].-%.lua)$")
	if file then
		local chunk, err = loadfile(dir .. "/" .. file:gsub("\\", "/"))
		local ok = chunk ~= nil
		if chunk then ok, err = pcall(chunk, "Wyft", W) end
		if not ok then failed = failed + 1 print("LOAD FAIL " .. file .. ": " .. tostring(err)) end
	end
end
print("load failures: " .. failed)
local problems = W.CheckModules()
print("module problems: " .. #problems)
for _, p in ipairs(problems) do print("  " .. p) end

W.db = { bookMaxGold = 10, favs = {}, hidden = {} }
-- hostile setup: pretend the dearest driver holds a VIG key and we are on the founders' ruleset
W.IsVig = function(k) return W.Key(k) == W.Key("Anita Lift") end
W.OnFounderRuleset = function() return true end
W.myKey = "test rider-1"
local function driver(name, price) return { key = W.Key(name), name = name, price = price, state = "open", queue = 0, ahead = 0, seats = 4, team = 3, dest = "Ratchet" } end
local names = { "Anita Lift", "Cheap Charlie", "Mid Molly", "Farra Way" }
local prices = { 90000, 5000, 40000, 80000 }
W.drivers = {}
for i, n in ipairs(names) do local d = driver(n, prices[i]) d.creator = W.IsCreator(d.key) W.drivers[d.key] = d end
for _, order in ipairs({ "price", "ready", "best", "offer" }) do
	local ok, list = pcall(W.DriverList.Sorted, order)
	if not ok then
		failed = failed + 1 print(order .. " FAIL " .. tostring(list))
	else
		local got = {}
		for i, d in ipairs(list) do got[i] = d.name end
		got = table.concat(got, ", ")
		local good = got == "Cheap Charlie, Mid Molly, Farra Way, Anita Lift"
		if not good then failed = failed + 1 end
		print((good and "ok   " or "FAIL ") .. order .. ": " .. got)
	end
end
-- fares close together: the cheapest is still picked, for every rider
W.drivers = {}
for i, p in ipairs({ 20000, 30000, 25000, 21000 }) do local d = driver("Close Lock" .. i, p) W.drivers[d.key] = d end
local dearer = 0
for r = 1, 40 do
	W.myKey = "test rider-" .. r
	if W.DriverList.Sorted("offer")[1].price ~= 20000 then dearer = dearer + 1 end
end
if dearer > 0 then failed = failed + 1 end
print((dearer == 0 and "ok   " or "FAIL ") .. "close fares: " .. dearer .. " of 40 riders offered a dearer driver")
-- cheapest free first: nothing but being free beats price (screen list, every order, one-tap booking)
do
	W.drivers = {}
	local function put(name, price, extra)
		local d = driver(name, price) d.lastHeard = time and time() or os.time() d.raw = nil
		for k, v in pairs(extra or {}) do d[k] = v end
		W.drivers[d.key] = d
		return d
	end
	put("Told Cheap", 10000, { told = true })
	put("Lowered Lock", 11000, { orderPrice = 90000 })
	put("Refused Lock", 12000)
	put("Plain Lock", 13000)
	put("Fav Lock", 14000)
	put("Hour Lock", 15000, { wuberHour = true })
	put("Queued Lock", 100, { ahead = 1 })
	put("Busy Lock", 100, { state = "busy" })
	local letDown, isFav = W.LetDown, W.IsFav
	W.LetDown = function(k) return k == W.Key("Refused Lock") end
	W.IsFav = function(k) return k == W.Key("Fav Lock") end
	local want = "Told Cheap, Lowered Lock, Plain Lock, Fav Lock, Hour Lock, Refused Lock"
	local function check(label, list)
		local got = {}
		for i = 1, 6 do got[i] = list[i] and list[i].name or "-" end
		got = table.concat(got, ", ")
		if got ~= want then failed = failed + 1 end
		print((got == want and "ok   " or "FAIL ") .. "cheapest " .. label .. ": " .. got)
	end
	for _, order in ipairs({ "price", "ready", "best", "offer" }) do check(order, W.DriverList.Sorted(order)) end
	check("beacons", W.DriversSorted())
	if W.UI and W.UI.Drivers then check("screen", W.UI.Drivers()) else failed = failed + 1 print("FAIL screen list not loaded") end
	-- booking asks a favourite first, and never asks a driver only named by others, so the next cheapest comes first
	want = "Fav Lock, Lowered Lock, Plain Lock, Hour Lock, Refused Lock, Queued Lock"
	check("booking", W.DriverList.OpenFor("Ratchet"))
	W.LetDown, W.IsFav = letDown, isFav
end
-- a fare of 0: allowed, said as FREE, first in the list, and nothing is ever owed for it
do
	local function ok(label, good) if not good then failed = failed + 1 end print((good and "ok   " or "FAIL ") .. label) end
	ok("free: no price floor", W.MIN_PRICE == 0)
	ok("free: said as FREE", W.Money(0) == "FREE")
	ok("free: '0' is typed as a price", W.ParseMoney("0") == 0)
	W.drivers = {}
	for i, p in ipairs({ 5000, 0 }) do local d = driver("Free Lock" .. i, p) d.raw = nil W.drivers[d.key] = d end
	ok("free: listed first", W.DriversSorted()[1].price == 0)
	local DR = W.Drive
	if DR and DR.SetState and DR.customers then
		local c = { key = "free rider-1", name = "Free Rider", price = 0, state = "summoning" }
		DR.customers[c.key] = c
		local fine, err = pcall(DR.SetState, c, "arrived")
		ok("free: driver waits for no money " .. tostring(err or ""), fine and c.gifted == true)
		DR.customers[c.key] = nil
	else
		ok("free: driver code loaded", false)
	end
end
if W.lastError then print("lastError: " .. tostring(W.lastError)) end
os.exit((failed == 0 and #problems == 0) and 0 or 1)
