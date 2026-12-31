-- Draws the still glass textures of the window (Media/glass/*.tga). Run once, from the addon's folder:
--   lua5.1 tools/make_glass.lua .
-- White with alpha, 64 x 64, corner radius 16: Glass/Theme.lua cuts them in nine and tints them.
local root = arg[1] or "."
local N, R, SS = 64, 16, 4

local function inside(x, y, inset) -- a point in the rounded square, inset from its edge
	local lo, hi, r = inset, N - inset, R - inset
	if x < lo or x > hi or y < lo or y > hi then return false end
	local cx = x < lo + r and lo + r or (x > hi - r and hi - r or x)
	local cy = y < lo + r and lo + r or (y > hi - r and hi - r or y)
	return (x - cx) ^ 2 + (y - cy) ^ 2 <= r * r
end

local function cover(px, py, test)
	local n = 0
	for i = 0, SS - 1 do
		for j = 0, SS - 1 do
			if test(px + (i + 0.5) / SS, py + (j + 0.5) / SS) then n = n + 1 end
		end
	end
	return n / (SS * SS)
end

local function write(name, alpha, size)
	local N = size or N
	local f = assert(io.open(root .. "/Media/glass/" .. name .. ".tga", "wb"))
	-- uncompressed 32-bit, top-left origin
	f:write(string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, N % 256, math.floor(N / 256), N % 256, math.floor(N / 256), 32, 0x28))
	for y = 0, N - 1 do
		local row = {}
		for x = 0, N - 1 do
			row[#row + 1] = string.char(255, 255, 255, math.floor(alpha(x, y) * 255 + 0.5))
		end
		f:write(table.concat(row))
	end
	f:close()
end

-- the shape
write("fill", function(x, y) return cover(x, y, function(a, b) return inside(a, b, 0) end) end)
-- the bright rim: strongest along the top, faint at the bottom, as light falling on an edge
write("rim", function(x, y)
	local ring = cover(x, y, function(a, b) return inside(a, b, 0) and not inside(a, b, 1.5) end)
	local t = y / (N - 1)
	return ring * (1 - 0.72 * math.min(1, t * 1.6))
end)
-- the sheen: light in the top of the glass, gone half way down
write("sheen", function(x, y)
	local t = y / (N - 1)
	return cover(x, y, function(a, b) return inside(a, b, 0) end) * (1 - t) ^ 2
end)
-- the swirl of the addon's icon (docs/icon.svg) as two thin arms. 32 x 32, near the size it is shown at: the game would
-- draw a bigger one with ragged edges
local SW, arms = 32, {}
for i = 0, 60 do
	local t = i / 60
	local r, a = 14 * (0.30 + 0.62 * t), math.rad(-90 + 230 * t)
	for turn = 0, 1 do
		arms[#arms + 1] = { SW / 2 + r * math.cos(a + turn * math.pi), SW / 2 + r * math.sin(a + turn * math.pi) }
	end
end
write("swirl", function(x, y)
	return cover(x, y, function(a, b)
		for _, p in ipairs(arms) do
			if (a - p[1]) ^ 2 + (b - p[2]) ^ 2 <= 1.25 ^ 2 then return true end
		end
		return false
	end)
end, SW)
-- the close button's cross, in lines as thin as the swirl's: a letter of the font would not sit in the middle
write("cross", function(x, y)
	return cover(x, y, function(a, b)
		a, b = math.abs(a - SW / 2), math.abs(b - SW / 2)
		local on = math.min((a + b) / 2, 7) -- (the nearest point of the arm, which goes 7 out both ways)
		return (a - on) ^ 2 + (b - on) ^ 2 <= 1.25 ^ 2
	end)
end, SW)
-- the lower right half of a round dot, for the colour themes in Settings: its other half is the dot under it
write("half", function(x, y)
	return cover(x, y, function(a, b)
		return a + b >= SW and (a - SW / 2) ^ 2 + (b - SW / 2) ^ 2 <= (SW / 2) ^ 2
	end)
end, SW)
-- the plus and the minus of a value in Settings, for the same reason
local function bar(along, across) return math.max(0, along - 8) ^ 2 + across ^ 2 <= 1.25 ^ 2 end
for name, both in pairs({ plus = true, minus = false }) do
	write(name, function(x, y)
		return cover(x, y, function(a, b)
			a, b = math.abs(a - SW / 2), math.abs(b - SW / 2)
			return bar(a, b) or both and bar(b, a)
		end)
	end, SW)
end
