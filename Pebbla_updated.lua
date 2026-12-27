-- Rblx Phone
-- Put this in a LocalScript inside StarterPlayer > StarterPlayerScripts.

local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CAS = game:GetService("ContextActionService")
local TweenService = game:GetService("TweenService")
local CaptureService = game:GetService("CaptureService")

local player = Players.LocalPlayer
local ALBUM = "Rblx Phone"

---------------------------------------------------------------- shared state
local gui, phone, content
local cleanups = {}      -- things to undo when an app closes
local phoneCons = {}     -- connections that live as long as the phone is open
local gallery = {}       -- captures saved this session
local recording = false

local settings = {wall = 1, body = 1, size = 100}
local applyLook -- set while the phone is open
local WALLS = { -- name, sky top, sky middle, sky bottom, sun
	{"Sunset", {16, 14, 54}, {110, 50, 130}, {255, 150, 90}, {255, 214, 120}},
	{"Ocean", {6, 24, 48}, {20, 90, 130}, {120, 220, 210}, {235, 250, 255}},
	{"Forest", {10, 30, 24}, {40, 100, 70}, {200, 220, 130}, {255, 240, 170}},
	{"Midnight", {2, 2, 10}, {16, 20, 52}, {60, 70, 120}, {220, 225, 240}},
	{"Candy", {120, 60, 160}, {240, 120, 180}, {255, 200, 210}, {255, 250, 230}},
	{"Lava", {20, 4, 4}, {110, 20, 10}, {255, 100, 20}, {255, 200, 60}},
	{"Mint", {20, 70, 90}, {60, 170, 150}, {200, 245, 210}, {255, 255, 230}},
	{"Space", {0, 0, 0}, {30, 8, 60}, {90, 30, 130}, {150, 200, 255}},
	{"City", {10, 8, 40}, {90, 40, 110}, {255, 120, 120}, {255, 225, 130}, "city"},
	{"Bubbles", {10, 40, 90}, {20, 110, 170}, {90, 220, 220}, {220, 250, 255}, "bubbles"},
	{"Neon Grid", {8, 0, 25}, {60, 0, 90}, {20, 0, 40}, {255, 60, 200}, "grid"},
	{"Planet", {0, 0, 8}, {15, 12, 45}, {45, 20, 70}, {240, 160, 90}, "planet"},
}
local BODIES = {
	{"Black", Color3.fromRGB(12, 12, 14)}, {"Silver", Color3.fromRGB(150, 155, 165)},
	{"Blue", Color3.fromRGB(30, 60, 120)}, {"Pink", Color3.fromRGB(190, 80, 130)},
}

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end

local function corner(o, r)
	new("UICorner", {CornerRadius = UDim.new(0, r or 8)}, o)
	return o
end

local function frame(parent, x, y, w, h, color, radius)
	local f = new("Frame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color or Color3.new(), BorderSizePixel = 0,
	}, parent)
	if radius then corner(f, radius) end
	return f
end

local function label(parent, text, x, y, w, h, size, color)
	return new("TextLabel", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1, Text = text, TextSize = size or 16,
		Font = Enum.Font.GothamBold, TextColor3 = color or Color3.new(1, 1, 1),
		TextWrapped = true,
	}, parent)
end

local function button(parent, text, x, y, w, h, color, onClick)
	local b = new("TextButton", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color or Color3.fromRGB(50, 50, 60), BorderSizePixel = 0,
		Text = text, TextSize = 16, Font = Enum.Font.GothamBold,
		TextColor3 = Color3.new(1, 1, 1),
	}, parent)
	corner(b, 8)
	if onClick then b.Activated:Connect(onClick) end
	return b
end

local function glide(obj, goal, time, style)
	TweenService:Create(obj, TweenInfo.new(time or 0.12, style or Enum.EasingStyle.Quad), goal):Play()
end

local function pop(obj)
	local sc = obj:FindFirstChild("Pop") or new("UIScale", {Name = "Pop"}, obj)
	sc.Scale = 0.4
	glide(sc, {Scale = 1}, 0.22, Enum.EasingStyle.Back)
end

local function scrollScreen(color, height)
	return new("ScrollingFrame", {
		Size = UDim2.fromOffset(284, 506), BackgroundColor3 = color, BorderSizePixel = 0,
		CanvasSize = UDim2.fromOffset(0, height), ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6, ElasticBehavior = Enum.ElasticBehavior.Never,
	}, content)
end

local function onCleanup(fn) table.insert(cleanups, fn) end

local function runCleanups()
	local list = cleanups
	cleanups = {}
	for i = #list, 1, -1 do pcall(list[i]) end
end

local function getControls()
	local ok, module = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
	end)
	return ok and module:GetControls() or nil
end

local openHome -- defined below
local MORE = {} -- one table, so the script stays under Luau's limit on locals

---------------------------------------------------------------- phone date, time and event hats
MORE.offset = 0 -- seconds away from real time (0 = real time)
function MORE.date(format) return os.date(format, os.time() + MORE.offset) end

function MORE.hat(parent, x, y) -- one hat for every month
	local month = MORE.date("*t").month
	local rgb = Color3.fromRGB
	local h = frame(parent, 0, 0, 80, 70, Color3.new(1, 1, 1))
	h.Name, h.BackgroundTransparency, h.ZIndex = "EventHat", 1, 200
	h.AnchorPoint, h.Position, h.Rotation = Vector2.new(0.5, 0.5), UDim2.fromOffset(x, y), 18
	local function box(bx, by, w, ht, color, radius) return frame(h, bx, by, w, ht, color, radius or 3) end
	local function cone(color, stripe)
		for i = 0, 7 do box(36 - i * 3.5, 4 + i * 6, 8 + i * 7, 8, (stripe and i % 2 == 1) and stripe or color) end
	end
	if month == 12 then -- Santa
		cone(rgb(215, 40, 45))
		box(4, 50, 72, 14, Color3.new(1, 1, 1), 7)
		box(31, -4, 18, 18, Color3.new(1, 1, 1), 9)
	elseif month == 1 then -- New Year party hat
		cone(rgb(70, 110, 230), rgb(255, 215, 60))
		box(33, -2, 14, 14, rgb(255, 90, 160), 7)
	elseif month == 2 then -- heart
		box(14, 14, 30, 30, rgb(235, 50, 90), 15)
		box(36, 14, 30, 30, rgb(235, 50, 90), 15)
		box(25, 22, 30, 30, rgb(235, 50, 90), 4).Rotation = 45
	elseif month == 3 then -- St. Patrick's
		box(20, 10, 40, 44, rgb(30, 150, 70))
		box(20, 40, 40, 9, rgb(25, 25, 25))
		box(34, 39, 12, 11, rgb(255, 205, 50))
		box(6, 52, 68, 10, rgb(30, 150, 70), 5)
	elseif month == 4 then -- Easter bunny ears
		for i, bx in ipairs({18, 44}) do
			box(bx, 4, 18, 56, Color3.new(1, 1, 1), 9).Rotation = i == 1 and -10 or 10
			box(bx + 5, 12, 8, 38, rgb(255, 160, 185), 4).Rotation = i == 1 and -10 or 10
		end
		box(10, 56, 60, 8, rgb(150, 110, 200), 4)
	elseif month == 5 then -- flower crown
		box(6, 48, 68, 10, rgb(60, 160, 70), 5)
		for i, c in ipairs({rgb(255, 110, 160), rgb(255, 215, 60), rgb(180, 120, 255), rgb(255, 110, 160)}) do
			box(i * 17 - 12, 38, 18, 18, c, 9)
			box(i * 17 - 6, 44, 6, 6, Color3.new(1, 1, 1), 3)
		end
	elseif month == 6 then -- summer straw hat
		box(20, 22, 40, 34, rgb(225, 190, 110), 16)
		box(20, 42, 40, 9, rgb(230, 70, 70))
		box(-2, 50, 84, 11, rgb(235, 200, 120), 5)
	elseif month == 7 then -- pirate
		box(14, 22, 52, 34, rgb(30, 30, 35), 18)
		box(0, 48, 80, 13, rgb(30, 30, 35), 6)
		box(34, 30, 12, 12, Color3.new(1, 1, 1), 6)
		box(30, 43, 20, 4, Color3.new(1, 1, 1), 2)
	elseif month == 8 then -- propeller cap
		box(16, 28, 48, 32, rgb(50, 130, 235), 18)
		box(36, 28, 8, 30, rgb(255, 215, 60))
		box(12, 54, 56, 8, rgb(230, 70, 70), 4)
		box(38, 16, 4, 14, rgb(60, 60, 60))
		box(16, 12, 24, 8, rgb(230, 70, 70), 4)
		box(40, 12, 24, 8, rgb(60, 190, 90), 4)
	elseif month == 9 then -- graduation cap
		box(22, 36, 36, 24, rgb(30, 30, 40), 8)
		box(4, 26, 72, 14, rgb(45, 45, 60), 2)
		box(64, 32, 4, 24, rgb(255, 205, 50), 1)
		box(60, 52, 12, 10, rgb(255, 205, 50), 3)
	elseif month == 11 then -- chef hat
		box(8, 10, 32, 32, Color3.new(1, 1, 1), 16)
		box(40, 10, 32, 32, Color3.new(1, 1, 1), 16)
		box(22, 0, 36, 36, Color3.new(1, 1, 1), 18)
		box(18, 26, 44, 34, rgb(245, 245, 245), 4)
		box(18, 50, 44, 4, rgb(200, 200, 210), 1)
	else -- October witch
		cone(rgb(50, 30, 75))
		box(17, 40, 46, 9, rgb(255, 130, 20))
		box(-4, 52, 88, 10, rgb(50, 30, 75), 5)
	end
	return h
end

function MORE.refreshHats()
	if not phone then return end
	local old = phone:FindFirstChild("EventHat")
	if old then old:Destroy() end
	MORE.hat(phone, 292, 6)
end

function MORE.clockSettings(back)
	local page = frame(content, 0, 0, 284, 506, Color3.fromRGB(28, 30, 38))
	label(page, "Date & Time", 0, 10, 284, 30, 22)
	local now = label(page, "", 0, 46, 284, 44, 16)
	local function refresh() now.Text = MORE.date("%A, %B %d %Y\n%H:%M") end
	local function changed()
		refresh()
		MORE.refreshHats()
		MORE.paint()
	end
	for i, field in ipairs({{"Year", "year"}, {"Month", "month"}, {"Day", "day"}, {"Hour", "hour"}, {"Minute", "min"}}) do
		local y = 52 + i * 52
		label(page, field[1], 92, y, 100, 40, 17)
		for _, side in ipairs({{-1, "-", 30}, {1, "+", 204}}) do
			button(page, side[2], side[3], y, 50, 40, nil, function()
				local t, key, by = MORE.date("*t"), field[2], side[1]
				local span = {month = {1, 12}, hour = {0, 23}, min = {0, 59}}
				if key == "year" then t.year = math.clamp(t.year + by, 1971, 2099)
				elseif key ~= "day" then
					local lo, hi = span[key][1], span[key][2]
					t[key] = lo + (t[key] - lo + by) % (hi - lo + 1)
				end
				local leap = t.year % 4 == 0 and (t.year % 100 ~= 0 or t.year % 400 == 0)
				local days = ({31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31})[t.month]
				if key == "day" then t.day = (t.day - 1 + by) % days + 1 else t.day = math.min(t.day, days) end
				MORE.offset = DateTime.fromLocalTime(t.year, t.month, t.day, t.hour, t.min, t.sec).UnixTimestamp - os.time()
				changed()
			end).TextSize = 24
		end
	end
	button(page, "Reset to real time", 42, 376, 200, 40, Color3.fromRGB(180, 60, 60), function()
		MORE.offset = 0
		changed()
	end)
	button(page, "Back", 82, 430, 120, 40, nil, function() page:Destroy() back() end)
	task.spawn(function()
		while now.Parent do refresh() task.wait(1) end
	end)
end

---------------------------------------------------------------- wallpaper
local function drawWallpaper(parent)
	local theme = WALLS[settings.wall]
	local base = Color3.fromRGB(table.unpack(theme[3]))
	local bg = frame(parent, 0, 0, 284, 506, Color3.new(1, 1, 1))
	bg.ClipsDescendants = true
	new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(table.unpack(theme[2]))),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(table.unpack(theme[3]))),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(table.unpack(theme[4]))),
		}),
	}, bg)
	local rng = Random.new(7)
	for _ = 1, 45 do
		local s = rng:NextInteger(1, 3)
		local star = frame(bg, rng:NextInteger(0, 280), rng:NextInteger(0, 230), s, s, Color3.new(1, 1, 1), 2)
		star.BackgroundTransparency = rng:NextNumber(0, 0.6)
	end
	frame(bg, 97, 265, 90, 90, Color3.fromRGB(table.unpack(theme[5])), 45)
	local style, glow = theme[6], Color3.fromRGB(table.unpack(theme[5]))
	if style then -- scenes without the sun and mountains
		for _, f in ipairs(bg:GetChildren()) do
			if f:IsA("Frame") and f.Size.X.Offset == 90 then f:Destroy() end
		end
		if style == "city" then
			for x = 0, 280, 36 do
				local h = rng:NextInteger(120, 300)
				frame(bg, x, 506 - h, 32, h, Color3.fromRGB(16, 12, 34))
				for y = 516 - h, 490, 18 do
					if rng:NextNumber() < 0.6 then frame(bg, x + rng:NextInteger(4, 20), y, 7, 8, glow) end
				end
			end
		elseif style == "bubbles" then
			for _ = 1, 28 do
				local d = rng:NextInteger(12, 70)
				frame(bg, rng:NextInteger(-20, 260), rng:NextInteger(0, 480), d, d, glow, d / 2).BackgroundTransparency = 0.75
			end
		elseif style == "grid" then
			for i = 0, 11 do frame(bg, 0, 280 + i * i * 2, 284, 2, glow) end
			for i = -5, 5 do
				local line = frame(bg, 141 + i * 38, 270, 2, 260, glow)
				line.Rotation = -i * 11
			end
		else
			local ring = frame(bg, 22, 273, 240, 16, Color3.fromRGB(200, 180, 255), 8)
			frame(bg, 67, 206, 150, 150, glow, 75)
			ring.Rotation, ring.ZIndex = -18, 2
		end
		return bg
	end
	local function mountain(cx, top, halfW, color)
		for y = top, 506, 3 do
			local w = math.floor(math.min(halfW, (y - top) * 0.9))
			frame(bg, cx - w, y, w * 2 + 1, 3, color)
		end
	end
	mountain(50, 320, 170, base:Lerp(Color3.new(), 0.35))
	mountain(240, 345, 180, base:Lerp(Color3.new(), 0.5))
	mountain(140, 410, 220, base:Lerp(Color3.new(), 0.72))
	return bg
end

---------------------------------------------------------------- chess engine
--[[ENGINE]]
local VALUE = {100, 320, 330, 500, 900, 0}
local KNIGHT = {{-2,-1},{-2,1},{-1,-2},{-1,2},{1,-2},{1,2},{2,-1},{2,1}}
local DIAG = {{-1,-1},{-1,1},{1,-1},{1,1}}
local ORTH = {{-1,0},{1,0},{0,-1},{0,1}}
local ALL = {{-1,-1},{-1,1},{1,-1},{1,1},{-1,0},{1,0},{0,-1},{0,1}}

local function idx(r, c)
	if r < 1 or r > 8 or c < 1 or c > 8 then return nil end
	return (r - 1) * 8 + c
end

local function newGame()
	local b = {}
	for i = 1, 64 do b[i] = 0 end
	local back = {4, 2, 3, 5, 6, 3, 2, 4}
	for c = 1, 8 do
		b[c] = -back[c]; b[8 + c] = -1; b[48 + c] = 1; b[56 + c] = back[c]
	end
	return {b = b, turn = 1, wk = true, wq = true, bk = true, bq = true, ep = 0, half = 0}
end

local function attacked(b, sq, by)
	local r, c = math.floor((sq - 1) / 8) + 1, (sq - 1) % 8 + 1
	for _, dc in ipairs({-1, 1}) do
		local i = idx(r + by, c + dc)
		if i and b[i] == by then return true end
	end
	for _, d in ipairs(KNIGHT) do
		local i = idx(r + d[1], c + d[2])
		if i and b[i] == 2 * by then return true end
	end
	for _, d in ipairs(ALL) do
		local i = idx(r + d[1], c + d[2])
		if i and b[i] == 6 * by then return true end
	end
	local function ray(dirs, a)
		for _, d in ipairs(dirs) do
			local rr, cc = r + d[1], c + d[2]
			while idx(rr, cc) do
				local p = b[idx(rr, cc)]
				if p ~= 0 then
					if p == a * by or p == 5 * by then return true end
					break
				end
				rr, cc = rr + d[1], cc + d[2]
			end
		end
		return false
	end
	return ray(DIAG, 3) or ray(ORTH, 4)
end

local function inCheck(s, side)
	for i = 1, 64 do
		if s.b[i] == 6 * side then return attacked(s.b, i, -side) end
	end
	return false
end

local function pseudoMoves(s)
	local b, side, list = s.b, s.turn, {}
	local function add(f, t, extra)
		local m = {f = f, t = t}
		if extra then m[extra] = true end
		list[#list + 1] = m
	end
	for f = 1, 64 do
		local p = b[f] * side
		if p > 0 then
			local r, c = math.floor((f - 1) / 8) + 1, (f - 1) % 8 + 1
			if p == 1 then
				local d = -side
				local one = idx(r + d, c)
				if one and b[one] == 0 then
					add(f, one)
					if r == (side == 1 and 7 or 2) and b[idx(r + 2 * d, c)] == 0 then
						add(f, idx(r + 2 * d, c), "double")
					end
				end
				for _, dc in ipairs({-1, 1}) do
					local t = idx(r + d, c + dc)
					if t then
						if b[t] * side < 0 then add(f, t)
						elseif t == s.ep then add(f, t, "enpassant") end
					end
				end
			elseif p == 2 or p == 6 then
				for _, d in ipairs(p == 2 and KNIGHT or ALL) do
					local t = idx(r + d[1], c + d[2])
					if t and b[t] * side <= 0 then add(f, t) end
				end
				if p == 6 then
					local row = side == 1 and 8 or 1
					local base = (row - 1) * 8
					if f == base + 5 and not attacked(b, f, -side) then
						local short = (side == 1 and s.wk) or (side == -1 and s.bk)
						local long = (side == 1 and s.wq) or (side == -1 and s.bq)
						if short and b[base + 8] == 4 * side and b[base + 6] == 0 and b[base + 7] == 0
							and not attacked(b, base + 6, -side) then add(f, base + 7, "castle") end
						if long and b[base + 1] == 4 * side and b[base + 2] == 0 and b[base + 3] == 0
							and b[base + 4] == 0 and not attacked(b, base + 4, -side) then add(f, base + 3, "castle") end
					end
				end
			else
				local dirs = p == 3 and DIAG or p == 4 and ORTH or ALL
				for _, d in ipairs(dirs) do
					local rr, cc = r + d[1], c + d[2]
					while idx(rr, cc) do
						local t = idx(rr, cc)
						if b[t] * side <= 0 then add(f, t) end
						if b[t] ~= 0 then break end
						rr, cc = rr + d[1], cc + d[2]
					end
				end
			end
		end
	end
	return list
end

local function apply(s, m)
	local b = {}
	for i = 1, 64 do b[i] = s.b[i] end
	local n = {b = b, turn = -s.turn, wk = s.wk, wq = s.wq, bk = s.bk, bq = s.bq, ep = 0, half = s.half + 1}
	local p, f, t = b[m.f], m.f, m.t
	if math.abs(p) == 1 or b[t] ~= 0 then n.half = 0 end
	b[t], b[f] = p, 0
	if m.enpassant then b[t + 8 * s.turn] = 0 end
	if m.double then n.ep = (f + t) / 2 end
	if m.castle then
		if t > f then b[t - 1], b[t + 1] = b[t + 1], 0
		else b[t + 1], b[t - 2] = b[t - 2], 0 end
	end
	if math.abs(p) == 1 and (t <= 8 or t >= 57) then b[t] = 5 * s.turn end -- auto queen
	if f == 61 then n.wk, n.wq = false, false end
	if f == 5 then n.bk, n.bq = false, false end
	if f == 64 or t == 64 then n.wk = false end
	if f == 57 or t == 57 then n.wq = false end
	if f == 8 or t == 8 then n.bk = false end
	if f == 1 or t == 1 then n.bq = false end
	return n
end

local function legalMoves(s)
	local out = {}
	for _, m in ipairs(pseudoMoves(s)) do
		if not inCheck(apply(s, m), s.turn) then out[#out + 1] = m end
	end
	return out
end

local function evaluate(s)
	local score = 0
	for i = 1, 64 do
		local p = s.b[i]
		if p ~= 0 then
			local a = math.abs(p)
			local side = p > 0 and 1 or -1
			local r, c = math.floor((i - 1) / 8) + 1, (i - 1) % 8 + 1
			local center = 7 - (math.abs(r - 4.5) + math.abs(c - 4.5))
			local bonus = 0
			if a == 1 then bonus = (side == 1 and 7 - r or r - 2) * 6 + center * 2
			elseif a == 2 or a == 3 then bonus = center * 7
			elseif a == 6 then bonus = -center * 4 end
			score = score + side * (VALUE[a] + bonus)
		end
	end
	return score * s.turn
end

local function order(s, moves)
	for _, m in ipairs(moves) do
		local victim = math.abs(s.b[m.t])
		m.o = victim > 0 and (VALUE[victim] * 10 - VALUE[math.abs(s.b[m.f])]) or 0
	end
	table.sort(moves, function(x, y) return x.o > y.o end)
	return moves
end

local function think(s, elo, pause)
	local start, nodes, stop = os.clock(), 0, false
	local limit = 0.3 + elo / 3200 * 2.7
	local function tick()
		nodes = nodes + 1
		if nodes % 150 == 0 then
			if pause then pause() end
			if os.clock() - start > limit then stop = true end
		end
	end
	local function quiet(st, a, b, depth)
		tick()
		local stand = evaluate(st)
		if stand >= b or depth == 0 or stop then return stand end
		a = math.max(a, stand)
		for _, m in ipairs(order(st, pseudoMoves(st))) do
			if st.b[m.t] ~= 0 then
				local n = apply(st, m)
				if not inCheck(n, st.turn) then
					local v = -quiet(n, -b, -a, depth - 1)
					if v >= b then return v end
					a = math.max(a, v)
				end
			end
		end
		return a
	end
	local function search(st, depth, a, b)
		if depth == 0 then
			if elo < 900 then return evaluate(st) end
			return quiet(st, a, b, 4)
		end
		tick()
		local any = false
		for _, m in ipairs(order(st, pseudoMoves(st))) do
			local n = apply(st, m)
			if not inCheck(n, st.turn) then
				any = true
				local v = -search(n, depth - 1, -b, -a)
				if v >= b then return v end
				a = math.max(a, v)
				if stop then break end
			end
		end
		if not any then
			return inCheck(st, st.turn) and (-100000 - depth) or 0
		end
		return a
	end

	local moves = order(s, legalMoves(s))
	if #moves == 0 then return nil end
	-- weaker players sometimes just play anything
	if math.random() < math.max(0, (1400 - elo) / 1400) * 0.55 then
		return moves[math.random(#moves)]
	end
	local maxDepth = elo < 800 and 1 or elo < 1800 and 2 or 3
	local noise = (3200 - elo) / 3200 * 220
	local pick = moves[1]
	for depth = 1, maxDepth do
		local best, bestNoisy, choice = -math.huge, -math.huge, nil
		for _, m in ipairs(moves) do
			local alpha = best == -math.huge and -math.huge or best - 2 * noise - 1
			local v = -search(apply(s, m), depth - 1, -math.huge, -alpha)
			if stop then break end
			best = math.max(best, v)
			local noisy = v + (math.random() * 2 - 1) * noise
			if noisy > bestNoisy then bestNoisy, choice = noisy, m end
		end
		if stop then break end
		pick = choice
	end
	return pick
end
-- standard chess notation (e4, Nf3, O-O, Qxf7#)
local function squareName(i)
	local c = (i - 1) % 8 + 1
	return string.sub("abcdefgh", c, c) .. math.floor(8 - math.floor((i - 1) / 8))
end

local function notation(s, m)
	local piece = math.abs(s.b[m.f])
	local text
	if m.castle then
		text = m.t > m.f and "O-O" or "O-O-O"
	else
		local capture = s.b[m.t] ~= 0 or m.enpassant
		if piece == 1 then
			text = capture and (squareName(m.f):sub(1, 1) .. "x") or ""
		else
			text = ({"", "N", "B", "R", "Q", "K"})[piece]
			-- say which piece moved if two of them could reach the square
			local other, sameFile, sameRank = false, false, false
			for _, o in ipairs(legalMoves(s)) do
				if o.t == m.t and o.f ~= m.f and s.b[o.f] == s.b[m.f] then
					other = true
					if (o.f - 1) % 8 == (m.f - 1) % 8 then sameFile = true end
					if math.floor((o.f - 1) / 8) == math.floor((m.f - 1) / 8) then sameRank = true end
				end
			end
			if other then
				local name = squareName(m.f)
				if not sameFile then text = text .. name:sub(1, 1)
				elseif not sameRank then text = text .. name:sub(2)
				else text = text .. name end
			end
			if capture then text = text .. "x" end
		end
		text = text .. squareName(m.t)
		if piece == 1 and (m.t <= 8 or m.t >= 57) then text = text .. "=Q" end
	end
	local after = apply(s, m)
	if inCheck(after, after.turn) then
		text = text .. (#legalMoves(after) == 0 and "#" or "+")
	end
	return text
end

-- compares the move that was played with the best one the engine can find
local function grade(s, played, pause)
	local last = os.clock()
	local function tick()
		if pause and os.clock() - last > 0.012 then
			pause()
			last = os.clock()
		end
	end
	local function quiet(st, a, b, depth)
		tick()
		local stand = evaluate(st)
		if stand >= b or depth == 0 then return stand end
		a = math.max(a, stand)
		for _, m in ipairs(order(st, pseudoMoves(st))) do
			if st.b[m.t] ~= 0 then
				local n = apply(st, m)
				if not inCheck(n, st.turn) then
					local v = -quiet(n, -b, -a, depth - 1)
					if v >= b then return v end
					a = math.max(a, v)
				end
			end
		end
		return a
	end
	local function search(st, depth, a, b)
		if depth == 0 then
			if inCheck(st, st.turn) and #legalMoves(st) == 0 then return -100000 end
			return quiet(st, a, b, 4)
		end
		tick()
		local any = false
		for _, m in ipairs(order(st, pseudoMoves(st))) do
			local n = apply(st, m)
			if not inCheck(n, st.turn) then
				any = true
				local v = -search(n, depth - 1, -b, -a)
				if v >= b then return v end
				a = math.max(a, v)
			end
		end
		if not any then
			return inCheck(st, st.turn) and (-100000 - depth) or 0
		end
		return a
	end
	local function clamp(v) return math.max(-3000, math.min(3000, v)) end

	local after = apply(s, played)
	local mine = clamp(-search(after, 2, -math.huge, math.huge))
	local best = mine
	local moves = order(s, legalMoves(s))
	for _, m in ipairs(moves) do
		if m.f ~= played.f or m.t ~= played.t then
			-- only needs an exact score if it beats the best so far
			local v = clamp(-search(apply(s, m), 2, -math.huge, -best))
			if v > best then best = v end
		end
	end
	local loss = best - mine

	if loss <= 15 then
		-- brilliant: a sound sacrifice of a piece
		local piece = math.abs(s.b[played.f])
		local taken = math.abs(s.b[played.t])
		local given = VALUE[piece] - (taken > 0 and VALUE[taken] or 0)
		if piece > 1 and piece < 6 and given >= 180 and #moves > 1 and mine >= -50 and (mine < 900 or mine >= 3000)
			and attacked(after.b, played.t, after.turn) then
			return "brilliant"
		end
		return "best"
	elseif loss <= 60 then return "good"
	elseif loss <= 200 then return "mistake"
	end
	return "blunder"
end
--[[END ENGINE]]

local GREEN = Color3.fromRGB(60, 150, 80)
local RED = Color3.fromRGB(160, 60, 55)

---------------------------------------------------------------- chess app
local chess = {history = nil, elo = 800, id = 0, human = 1} -- human: 1 white, -1 black

local GRADES = {
	brilliant = {"Brilliant", Color3.fromRGB(110, 215, 255)},
	best = {"Best", Color3.fromRGB(40, 170, 60)},
	good = {"Excellent / good", Color3.fromRGB(165, 215, 60)},
	mistake = {"Mistake / inaccuracy", Color3.fromRGB(245, 145, 30)},
	blunder = {"Blunder", Color3.fromRGB(225, 40, 40)},
}
local THEMES = {
	normal = {Color3.fromRGB(235, 222, 190), Color3.fromRGB(136, 104, 76)},
	bright = {Color3.fromRGB(255, 255, 255), Color3.fromRGB(120, 220, 255)},
}

local function openChess()
	local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(32, 34, 40))
	local alive = true
	local viewId = 0 -- changes whenever the screen changes
	onCleanup(function() alive = false; chess.id = chess.id + 1; viewId = viewId + 1 end)

	local pickElo, showGame, showAnalysis, showReview

	local function clear()
		viewId = viewId + 1
		root:ClearAllChildren()
	end

	local function makeBoard(parent, y, onTap)
		local board = frame(parent, 6, y, 272, 272)
		local squares = {}
		for i = 1, 64 do
			local view = chess.human == 1 and i - 1 or 64 - i -- flip the board for Black
			local r, c = math.floor(view / 8), view % 8
			local sq = button(board, "", c * 34, r * 34, 34, 34, nil, onTap and function() onTap(i) end)
			sq:FindFirstChildOfClass("UICorner"):Destroy()
			sq.TextSize = 24
			sq.AutoButtonColor = false
			squares[i] = sq
		end
		return board, squares
	end

	local function paint(squares, s, theme, marks)
		local icons = {"P", "N", "B", "R", "Q", "K"}
		for i = 1, 64 do
			local r, c = math.floor((i - 1) / 8), (i - 1) % 8
			local sq, p = squares[i], s.b[i]
			sq.BackgroundColor3 = marks[i] or theme[(r + c) % 2 + 1]
			sq.Text = p == 0 and "" or icons[math.abs(p)]
			sq.TextColor3 = p > 0 and Color3.new(1, 1, 1) or Color3.new(0, 0, 0)
			sq.TextStrokeColor3 = p > 0 and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
			sq.TextStrokeTransparency = p > 0 and 0 or 0.4
		end
	end

	-- selecting and moving, shared by the game and analysis boards
	local function selection(s, sel, marks, targets)
		if not sel then return end
		marks[sel] = Color3.fromRGB(110, 190, 110)
		for _, m in ipairs(legalMoves(s)) do
			if m.f == sel then
				targets[m.t] = m
				marks[m.t] = Color3.fromRGB(90, 170, 225)
			end
		end
	end

	local function outcome(s)
		if #legalMoves(s) == 0 then
			if not inCheck(s, s.turn) then return "Stalemate. Draw." end
			if chess.solo then return s.turn == 1 and "Checkmate. Black wins!" or "Checkmate. White wins!" end
			return s.turn == chess.human and "Checkmate. Bot wins!" or "Checkmate. You win!"
		end
		if s.half >= 100 then return "Draw (50-move rule)" end
	end

	local function addMove(m)
		local s = chess.history[#chess.history].state
		local n = apply(s, m)
		table.insert(chess.history, {state = n, move = m, san = notation(s, m)})
		chess.result = outcome(n)
	end

	-- can the person tap pieces of the side to move?
	local function yourTurn(s) return chess.solo or s.turn == chess.human end

	local function newMatch(side, solo)
		chess.id = chess.id + 1
		chess.solo = solo == true
		chess.human, chess.history = side, {{state = newGame()}}
		chess.result, chess.grades, chess.hint = nil, {}, nil
		chess.undos, chess.hints = 2, 2
		showGame()
	end

	pickElo = function()
		clear()
		chess.id = chess.id + 1
		chess.history = nil
		label(root, "New game", 0, 14, 284, 28, 22)
		button(root, "Play by myself", 30, 52, 224, 48, GREEN, function() newMatch(1, true) end)
		label(root, "or play the bot. Pick its ELO:", 0, 118, 284, 22, 14)
		local value = label(root, tostring(chess.elo), 0, 146, 284, 54, 44, Color3.fromRGB(255, 214, 120))
		local function set(v)
			chess.elo = math.clamp(v, 100, 3200)
			value.Text = tostring(chess.elo)
		end
		button(root, "-100", 30, 210, 105, 40, nil, function() set(chess.elo - 100) end)
		button(root, "+100", 149, 210, 105, 40, nil, function() set(chess.elo + 100) end)
		for i, v in ipairs({100, 800, 1600, 2400, 3200}) do
			button(root, tostring(v), 8 + (i - 1) * 54, 260, 50, 34, nil, function() set(v) end).TextSize = 13
		end
		local white = button(root, "Play as White", 30, 318, 224, 48, Color3.fromRGB(235, 235, 235), function() newMatch(1) end)
		white.TextColor3 = Color3.new()
		button(root, "Play as Black", 30, 376, 224, 48, Color3.fromRGB(10, 10, 10), function() newMatch(-1) end)
	end

	showGame = function()
		clear()
		local view = viewId
		local selected, targets = nil, {}
		local hinting = false
		local squares, board, draw, botMove
		local status = label(root, "", 50, 8, 228, 40, 15)
		local undoButton, hintButton, reviewButton, menu

		local function current() return chess.history[#chess.history].state end
		local shown = chess.history[#chess.history].move

		local function slide(m)
			local from, to = squares[m.f], squares[m.t]
			local ghost = label(board, to.Text, 0, 0, 34, 34, 24, to.TextColor3)
			ghost.Position, ghost.ZIndex = from.Position, 4
			ghost.TextStrokeColor3, ghost.TextStrokeTransparency = to.TextStrokeColor3, to.TextStrokeTransparency
			to.TextTransparency = 1
			glide(ghost, {Position = to.Position}, 0.35, Enum.EasingStyle.Quad)
			task.delay(0.36, function()
				ghost:Destroy()
				if to.Parent then to.TextTransparency = 0 end
			end)
		end

		-- is there a move of yours to take back?
		local function canUndo()
			if chess.solo then return #chess.history > 1 end
			for i = 1, #chess.history - 1 do
				if chess.history[i].state.turn == chess.human then return true end
			end
			return false
		end

		draw = function()
			if view ~= viewId then return end
			local s = current()
			local last = chess.history[#chess.history].move
			local marks = {}
			targets = {}
			if last then
				marks[last.f], marks[last.t] = Color3.fromRGB(205, 200, 90), Color3.fromRGB(205, 200, 90)
			end
			if chess.hint then marks[chess.hint] = Color3.fromRGB(200, 100, 230) end
			selection(s, selected, marks, targets)
			paint(squares, s, THEMES.normal, marks)
			if last ~= shown then
				shown = last
				if last then slide(last) end
			end
			if chess.result then
				status.Text = chess.result
			elseif not yourTurn(s) then
				status.Text = "Bot (" .. chess.elo .. ") is thinking..."
			elseif hinting then
				status.Text = "Finding a hint..."
			else
				if chess.solo then
					local name = s.turn == 1 and "White" or "Black"
					status.Text = inCheck(s, s.turn) and ("Check! " .. name .. " to move") or (name .. " to move")
				else
					status.Text = inCheck(s, chess.human) and "Check! Your move" or ("Your move  |  Bot " .. chess.elo)
				end
			end
			undoButton.Text = "Undo (" .. chess.undos .. ")"
			hintButton.Text = "Hint (" .. chess.hints .. ")"
			undoButton.Visible = not chess.result
			hintButton.Visible = not chess.result
			reviewButton.Visible = chess.result ~= nil
			local usable = Color3.fromRGB(60, 110, 160)
			local off = Color3.fromRGB(70, 70, 78)
			undoButton.BackgroundColor3 = chess.undos > 0 and canUndo() and usable or off
			hintButton.BackgroundColor3 = chess.hints > 0 and yourTurn(s) and usable or off
		end

		botMove = function()
			if chess.result or yourTurn(current()) then return end
			chess.id = chess.id + 1
			local id = chess.id
			task.spawn(function()
				task.wait(0.3)
				if id ~= chess.id then return end
				local m = think(current(), chess.elo, task.wait)
				if id ~= chess.id or not alive then return end
				if m then addMove(m) end
				draw() -- does nothing if another screen is showing
			end)
		end

		board, squares = makeBoard(root, 56, function(i)
			local s = current()
			if chess.result or not yourTurn(s) then return end
			if targets[i] then
				local m = targets[i]
				selected, chess.hint, hinting = nil, nil, false
				addMove(m)
				draw()
				botMove()
				return
			end
			selected = s.b[i] * s.turn > 0 and i or nil
			draw()
		end)

		undoButton = button(root, "", 16, 342, 122, 42, nil, function()
			if chess.result or chess.undos <= 0 or not canUndo() then return end
			chess.id = chess.id + 1 -- stops the bot if it is thinking
			repeat table.remove(chess.history) until yourTurn(current())
			chess.undos = chess.undos - 1
			selected, chess.hint, hinting = nil, nil, false
			shown = chess.history[#chess.history].move
			draw()
		end)

		hintButton = button(root, "", 146, 342, 122, 42, nil, function()
			local s = current()
			if chess.result or hinting or chess.hint or chess.hints <= 0 or not yourTurn(s) then return end
			hinting = true
			draw()
			task.spawn(function()
				local m = think(s, 3200, task.wait)
				-- throw the hint away if the position changed meanwhile
				if view ~= viewId or current() ~= s or not hinting then return end
				hinting = false
				if m then
					chess.hint = m.f -- only the piece, never where it should go
					chess.hints = chess.hints - 1
				end
				draw()
			end)
		end)

		reviewButton = button(root, "Game review", 42, 390, 200, 46, GREEN, function() showReview() end)

		-- three line options menu
		local open = button(root, "", 6, 8, 40, 40, nil, function() menu.Visible = true end)
		for i = 0, 2 do frame(open, 10, 11 + i * 8, 20, 3, Color3.new(1, 1, 1), 2) end

		menu = button(root, "", 0, 0, 284, 506, Color3.fromRGB(20, 21, 26))
		menu.AutoButtonColor = false
		menu.Visible = false
		label(menu, "Options", 0, 80, 284, 30, 22)
		button(menu, "New game", 42, 140, 200, 48, GREEN, pickElo)
		button(menu, "Analysis", 42, 200, 200, 48, Color3.fromRGB(60, 110, 160), function() showAnalysis() end)
		local sure = false
		local resign
		resign = button(menu, "Resign", 42, 260, 200, 48, RED, function()
			if chess.result then menu.Visible = false return end
			if not sure then
				sure = true
				resign.Text = "Tap again to resign"
				return
			end
			chess.id = chess.id + 1
			if chess.solo then
				chess.result = current().turn == 1 and "White resigned. Black wins!" or "Black resigned. White wins!"
			else
				chess.result = "You resigned. Bot wins!"
			end
			selected, chess.hint, hinting, sure = nil, nil, false, false
			resign.Text = "Resign"
			menu.Visible = false
			draw()
		end)
		button(menu, "Close", 82, 350, 120, 38, nil, function()
			sure = false
			resign.Text = "Resign"
			menu.Visible = false
		end)
		menu.ZIndex = 10
		for _, item in ipairs(menu:GetDescendants()) do
			if item:IsA("GuiObject") then item.ZIndex = 11 end
		end

		draw()
		botMove()
	end

	-- a free copy of the position: move both colours, the real game is untouched
	showAnalysis = function()
		local start = chess.history[#chess.history].state
		clear()
		local s, selected, targets = start, nil, {}
		local squares, draw, info
		label(root, "Analysis mode", 0, 10, 284, 34, 21, Color3.fromRGB(120, 220, 255))
		button(root, "X", 236, 8, 40, 40, RED, function() showGame() end)
		local _
		_, squares = makeBoard(root, 56, function(i)
			if targets[i] then
				s, selected = apply(s, targets[i]), nil
			else
				selected = s.b[i] * s.turn > 0 and i or nil
			end
			draw()
		end)
		info = label(root, "", 0, 338, 284, 40, 15)
		draw = function()
			local marks = {}
			targets = {}
			selection(s, selected, marks, targets)
			paint(squares, s, THEMES.bright, marks)
			if #legalMoves(s) == 0 then
				info.Text = inCheck(s, s.turn) and "Checkmate" or "Stalemate"
			else
				info.Text = (s.turn == 1 and "White" or "Black") .. " to move"
			end
		end
		button(root, "Reset position", 62, 390, 160, 40, nil, function()
			s, selected = start, nil
			draw()
		end)
		draw()
	end

	showReview = function()
		clear()
		local view = viewId
		local history, grades = chess.history, chess.grades
		local count = #history - 1
		local rowsTop = 424
		local height = rowsTop + math.ceil(count / 2) * 34 + 64
		local page = new("ScrollingFrame", {
			Size = UDim2.fromOffset(284, 506), BackgroundTransparency = 1, BorderSizePixel = 0,
			CanvasSize = UDim2.fromOffset(0, height), ScrollBarThickness = 5,
			ScrollingDirection = Enum.ScrollingDirection.Y,
		}, root)
		local progress = label(page, "", 0, 4, 284, 24, 15)
		local _, squares = makeBoard(page, 30)
		local info = label(page, "Tap a move in the PGN below", 4, 306, 276, 24, 14)

		local n = 0
		for _, key in ipairs({"brilliant", "best", "good", "mistake", "blunder"}) do
			local x, y = 14 + (n % 2) * 132, 334 + math.floor(n / 2) * 18
			frame(page, x, y + 2, 12, 12, GRADES[key][2], 3)
			label(page, GRADES[key][1], x + 16, y, 120, 16, 10).TextXAlignment = Enum.TextXAlignment.Left
			n = n + 1
		end
		label(page, "PGN", 8, 394, 34, 24, 14, Color3.fromRGB(255, 214, 120))
		label(page, "White", 46, 394, 110, 24, 14)
		label(page, "Black", 162, 394, 110, 24, 14)

		local buttons, dots = {}, {}
		local at = count -- which move the board is showing

		local function show(ply)
			at = ply
			local entry = history[ply + 1]
			local marks = {}
			local key = grades[ply]
			if entry.move then
				local color = key and GRADES[key][2] or Color3.fromRGB(205, 200, 90)
				marks[entry.move.f] = color:Lerp(Color3.new(1, 1, 1), 0.4)
				marks[entry.move.t] = color
				local number = math.ceil(ply / 2) .. (ply % 2 == 1 and ". " or "... ")
				info.Text = number .. entry.san .. "  -  " .. (key and GRADES[key][1] or "checking...")
			end
			paint(squares, entry.state, THEMES.normal, marks)
			for i, b in ipairs(buttons) do
				b.BackgroundColor3 = i == at and Color3.fromRGB(105, 110, 140) or Color3.fromRGB(50, 50, 60)
			end
		end

		for ply = 1, count do
			local row, col = math.floor((ply - 1) / 2), (ply - 1) % 2
			local y = rowsTop + row * 34
			if col == 0 then label(page, (row + 1) .. ".", 8, y, 34, 30, 13) end
			local b = button(page, history[ply + 1].san, 46 + col * 116, y, 110, 30, nil, function() show(ply) end)
			b.TextSize = 14
			buttons[ply] = b
			dots[ply] = frame(b, 8, 8, 14, 14, Color3.fromRGB(110, 110, 120), 3)
		end
		button(page, "New game", 62, height - 52, 160, 44, GREEN, pickElo)
		show(count)

		task.spawn(function()
			for ply = 1, count do
				if view ~= viewId or not alive then return end
				progress.Text = "Reviewing move " .. ply .. " of " .. count .. "..."
				if not grades[ply] then
					local key = grade(history[ply].state, history[ply + 1].move, task.wait)
					if view ~= viewId or not alive then return end
					grades[ply] = key
					task.wait()
					if view ~= viewId then return end
				end
				dots[ply].BackgroundColor3 = GRADES[grades[ply]][2]
				if ply == at then show(ply) end
			end
			progress.Text = count == 0 and "No moves to review" or "Game review"
		end)
	end

	if chess.history then showGame() else pickElo() end
end

---------------------------------------------------------------- orb muncher
local MAZE = {
	"###################",
	"#o...............o#",
	"#.###.##.#.##.###.#",
	"#.#.............#.#",
	"#.#.##.#####.##.#.#",
	"#......#...#......#",
	"###.##.#.#.#.##.###",
	"#...#.........#...#",
	"#.#.#.## # ##.#.#.#",
	"..#....#   #....#..",
	"#.#.#.#######.#.#.#",
	"#...#.........#...#",
	"###.##.##.##.##.###",
	"#.................#",
	"#.##.###.#.###.##.#",
	"#o.#...........#.o#",
	"##.#.##.###.##.#.##",
	"#....#.......#....#",
	"#.####.##.##.####.#",
	"#.................#",
	"###################",
}
local DIRS = {Up = {0, -1}, Down = {0, 1}, Left = {-1, 0}, Right = {1, 0}}
local bestScore = 0

local function openMuncher()
	local CELL = 14
	local root = scrollScreen(Color3.new(), 590)
	local info = label(root, "", 0, 4, 284, 22, 14)
	local field = frame(root, 9, 30, 19 * CELL, 21 * CELL, Color3.new())
	field.ClipsDescendants = true
	local message = label(field, "", 0, 11 * CELL, 19 * CELL, 30, 18, Color3.fromRGB(120, 230, 120))
	message.ZIndex = 5

	local function open(x, y)
		local row = MAZE[y]
		if not row then return false end
		x = (x - 1) % 19 + 1
		return row:sub(x, x) ~= "#"
	end

	local dots, left, score, lives, level = {}, 0, 0, 3, 1
	local pac, ghosts, want, fright, over, ready = nil, {}, "Left", 0, false, 0

	local function loadDots()
		for _, d in pairs(dots) do d.obj:Destroy() end
		dots, left = {}, 0
		for y, row in ipairs(MAZE) do
			for x = 1, 19 do
				local ch = row:sub(x, x)
				if ch == "." or ch == "o" then
					local s = ch == "o" and 8 or 3
					local o = frame(field, (x - 1) * CELL + (CELL - s) / 2, (y - 1) * CELL + (CELL - s) / 2,
						s, s, Color3.fromRGB(150, 255, 200), 4)
					dots[x .. "," .. y] = {obj = o, power = ch == "o"}
					left = left + 1
				end
			end
		end
	end

	for y, row in ipairs(MAZE) do
		for x = 1, 19 do
			if row:sub(x, x) == "#" then
				frame(field, (x - 1) * CELL + 1, (y - 1) * CELL + 1, CELL - 2, CELL - 2, Color3.fromRGB(30, 110, 110), 3)
			end
		end
	end

	local function actor(color)
		local f = frame(field, 0, 0, CELL - 1, CELL - 1, color, 3)
		f.ZIndex = 3
		return {obj = f, color = color, x = 1, y = 1, dir = "Left"}
	end

	local function place(a, smooth)
		local goal = UDim2.fromOffset((a.x - 1) * CELL, (a.y - 1) * CELL)
		if a.tween then a.tween:Cancel(); a.tween = nil end
		if smooth then
			a.tween = TweenService:Create(a.obj, TweenInfo.new(smooth, Enum.EasingStyle.Linear), {Position = goal})
			a.tween:Play()
		else
			a.obj.Position = goal
		end
	end

	pac = actor(Color3.fromRGB(120, 230, 120))
	local mouth = frame(pac.obj, 0, 0, 7, 4, Color3.new()) -- the robot's visor
	mouth.ZIndex = 4

	local colors = {Color3.fromRGB(180, 90, 255), Color3.fromRGB(255, 120, 60),
		Color3.fromRGB(230, 70, 140), Color3.fromRGB(200, 200, 80)}
	for i = 1, 4 do
		local g = actor(colors[i])
		for _, ex in ipairs({3, 8}) do
			local eye = frame(g.obj, ex, 3, 3, 4, Color3.new(1, 1, 1), 2)
			eye.ZIndex = 4
		end
		g.obj.Rotation = 45 -- drones are diamonds
		ghosts[i] = g
	end
	local starts = {{10, 8}, {9, 10}, {10, 10}, {11, 10}}

	local function resetActors()
		pac.x, pac.y, pac.dir, want = 10, 16, "Left", "Left"
		place(pac)
		for i, g in ipairs(ghosts) do
			g.x, g.y, g.dir = starts[i][1], starts[i][2], "Up"
			g.wait = (i - 1) * 8
			place(g)
		end
		fright, ready = 0, 10
	end

	local function restart()
		score, lives, level, over = 0, 3, 1, false
		loadDots()
		resetActors()
	end

	local function step(a, dir, duration)
		local d = DIRS[dir]
		local nx, ny = a.x + d[1], a.y + d[2]
		if not open(nx, ny) then return false end
		local wrapped = nx < 1 or nx > 19
		a.x, a.y, a.dir = (nx - 1) % 19 + 1, ny, dir
		place(a, not wrapped and duration or nil)
		return true
	end

	local reverse = {Up = "Down", Down = "Up", Left = "Right", Right = "Left"}

	local function ghostStep(g, i)
		if g.wait > 0 then g.wait = g.wait - 1; return end
		local options = {}
		for name, d in pairs(DIRS) do
			if open(g.x + d[1], g.y + d[2]) and name ~= reverse[g.dir] then table.insert(options, name) end
		end
		if #options == 0 then options = {reverse[g.dir]} end
		local tx, ty = pac.x, pac.y
		if i == 2 then tx, ty = pac.x + DIRS[pac.dir][1] * 4, pac.y + DIRS[pac.dir][2] * 4 end
		local choice = options[math.random(#options)]
		local smart = math.min(0.85, 0.45 + level * 0.1)
		if math.random() < smart then
			local best = math.huge
			for _, name in ipairs(options) do
				local d = DIRS[name]
				local dist = (g.x + d[1] - tx) ^ 2 + (g.y + d[2] - ty) ^ 2
				if fright > 0 then dist = -dist end
				if dist < best then best, choice = dist, name end
			end
		end
		step(g, choice, 0.15)
	end

	local function collide(before)
		for i, g in ipairs(ghosts) do
			local same = g.x == pac.x and g.y == pac.y
			local swapped = before and g.x == before.px and g.y == before.py
				and before[i][1] == pac.x and before[i][2] == pac.y
			if same or swapped then
				if fright > 0 then
					score = score + 200
					g.x, g.y, g.wait = 10, 10, 15
					place(g)
				else
					lives = lives - 1
					if lives <= 0 then
						over = true
						message.Text = "GAME OVER"
					else
						resetActors()
					end
					return
				end
			end
		end
	end

	local ticks = 0
	local function tick()
		if over then return end
		if ready > 0 then
			ready = ready - 1
			message.Text = ready > 0 and "READY!" or ""
			return
		end
		ticks = ticks + 1
		local before = {px = pac.x, py = pac.y}
		for i, g in ipairs(ghosts) do before[i] = {g.x, g.y} end

		if not step(pac, want, 0.15) then step(pac, pac.dir, 0.15) end
		local key = pac.x .. "," .. pac.y
		local dot = dots[key]
		if dot then
			score = score + (dot.power and 50 or 10)
			if dot.power then fright = 45 end
			dot.obj:Destroy()
			dots[key] = nil
			left = left - 1
		end
		local lives0 = lives
		collide()
		if lives == lives0 and not over then
			for i, g in ipairs(ghosts) do
				-- frightened ghosts move at half speed
				if fright == 0 or ticks % 2 == 0 then ghostStep(g, i) end
			end
			collide(before)
		end
		if fright > 0 then fright = fright - 1 end
		if left == 0 then
			level = level + 1
			loadDots()
			resetActors()
		end
	end

	local function visuals()
		for _, g in ipairs(ghosts) do
			g.obj.BackgroundColor3 = fright > 0 and Color3.fromRGB(40, 70, 255) or g.color
		end
		local d = DIRS[pac.dir]
		mouth.Position = UDim2.fromOffset(3 + d[1] * 5, 4 + d[2] * 5)
		mouth.Size = d[1] ~= 0 and UDim2.fromOffset(7, 4) or UDim2.fromOffset(4, 7)
		mouth.Visible = ticks % 2 == 0
		bestScore = math.max(bestScore, score)
		info.Text = string.format("Score %d   Best %d   Lives %d   Lv %d", score, bestScore, lives, level)
	end

	-- controls: on-screen pad, arrows or WASD
	local function pad(text, x, y, dir)
		button(root, text, x, y, 70, 44, nil, function() want = dir end).TextSize = 24
	end
	pad("▲", 107, 328, "Up")
	pad("◀", 33, 376, "Left")
	pad("▶", 181, 376, "Right")
	pad("▼", 107, 424, "Down")
	label(root, "Scroll down for Restart", 0, 486, 284, 16, 11, Color3.fromRGB(150, 150, 160))
	button(root, "Restart", 82, 540, 120, 36, Color3.fromRGB(150, 70, 60), restart)

	-- swipe on the maze to steer
	field.Active = true
	local finger, from
	field.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.Touch then
			finger, from = i, i.Position
			root.ScrollingEnabled = false
		end
	end)
	field.InputEnded:Connect(function(i)
		if i == finger then root.ScrollingEnabled = true end
	end)
	local release = UIS.TouchEnded:Connect(function() root.ScrollingEnabled = true end)
	onCleanup(function() release:Disconnect() end)
	field.InputChanged:Connect(function(i)
		if i ~= finger then return end
		local d = i.Position - from
		if d.Magnitude < 14 then return end
		if math.abs(d.X) > math.abs(d.Y) then
			want = d.X > 0 and "Right" or "Left"
		else
			want = d.Y > 0 and "Down" or "Up"
		end
		from = i.Position
	end)

	local keys = {
		[Enum.KeyCode.W] = "Up", [Enum.KeyCode.Up] = "Up",
		[Enum.KeyCode.S] = "Down", [Enum.KeyCode.Down] = "Down",
		[Enum.KeyCode.A] = "Left", [Enum.KeyCode.Left] = "Left",
		[Enum.KeyCode.D] = "Right", [Enum.KeyCode.Right] = "Right",
	}
	CAS:BindActionAtPriority("PhoneMuncher", function(_, state, input)
		if state == Enum.UserInputState.Begin then want = keys[input.KeyCode] end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
		Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right)

	restart()
	visuals()
	local acc = 0
	local loop = RunService.Heartbeat:Connect(function(dt)
		acc = acc + math.min(dt, 0.1)
		if acc >= 0.16 then
			acc = acc - 0.16
			tick()
			visuals()
		end
	end)
	onCleanup(function()
		loop:Disconnect()
		CAS:UnbindAction("PhoneMuncher")
	end)
end

---------------------------------------------------------------- camera app
local function openCamera()
	phone.Visible = false
	local camera = workspace.CurrentCamera
	local hud = new("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1}, gui)
	local mode = "Normal"
	local oldMode, oldMin, oldMax = player.CameraMode, player.CameraMinZoomDistance, player.CameraMaxZoomDistance
	local controls = getControls()
	local freeCon, yaw, pitch, pos
	local held = {}
	local cons = {}

	local toast = label(hud, "", 0, 0, 0, 0, 16)
	toast.Size = UDim2.new(1, 0, 0, 30)
	toast.Position = UDim2.fromScale(0, 0.12)
	toast.TextStrokeTransparency = 0
	local toastId = 0
	local function say(text)
		toastId = toastId + 1
		local id = toastId
		toast.Text = text
		task.delay(3, function() if id == toastId and toast.Parent then toast.Text = "" end end)
	end

	local bar = frame(hud, 0, 0, 340, 56, Color3.new(), 14)
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -90)
	bar.BackgroundTransparency = 0.35

	local movePad = frame(hud, 0, 0, 168, 112)
	movePad.AnchorPoint = Vector2.new(0, 1)
	movePad.Position = UDim2.new(0, 16, 1, -170)
	movePad.BackgroundTransparency = 1
	movePad.Visible = false
	local function moveButton(text, x, y, vector)
		local b = button(movePad, text, x, y, 52, 52, Color3.fromRGB(20, 20, 20))
		b.BackgroundTransparency = 0.35
		b.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
				held[i] = vector
			end
		end)
	end
	moveButton("Down", 0, 0, Vector3.new(0, -1, 0))
	moveButton("▲", 56, 0, Vector3.new(0, 0, -1))
	moveButton("Up", 112, 0, Vector3.new(0, 1, 0))
	moveButton("◀", 0, 56, Vector3.new(-1, 0, 0))
	moveButton("▼", 56, 56, Vector3.new(0, 0, 1))
	moveButton("▶", 112, 56, Vector3.new(1, 0, 0))

	local function stopModes()
		if freeCon then
			freeCon:Disconnect()
			freeCon = nil
			camera.CameraType = Enum.CameraType.Custom
			UIS.MouseBehavior = Enum.MouseBehavior.Default
			if controls then controls:Enable() end
		end
		if mode == "First" then
			player.CameraMode = oldMode
			player.CameraMaxZoomDistance = oldMax
			player.CameraMinZoomDistance = math.min(10, oldMax) -- push the camera back out
			task.delay(0.1, function() player.CameraMinZoomDistance = oldMin end)
		end
		movePad.Visible = false
		held = {}
		mode = "Normal"
	end

	local looking = nil
	table.insert(cons, UIS.InputBegan:Connect(function(i, processed)
		if processed or not freeCon then return end
		if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton2 then
			looking = i
			if i.UserInputType == Enum.UserInputType.MouseButton2 then
				UIS.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
			end
		end
	end))
	table.insert(cons, UIS.InputChanged:Connect(function(i)
		if not freeCon or not looking then return end
		local mouse = i.UserInputType == Enum.UserInputType.MouseMovement
			and looking.UserInputType == Enum.UserInputType.MouseButton2
		if mouse or i == looking then
			yaw = yaw - i.Delta.X * 0.005
			pitch = math.clamp(pitch - i.Delta.Y * 0.005, -1.5, 1.5)
		end
	end))
	table.insert(cons, UIS.InputEnded:Connect(function(i)
		held[i] = nil
		-- a mouse button gives a new InputObject on some devices, so match by type too
		if looking and (i == looking or i.UserInputType == Enum.UserInputType.MouseButton2) then
			looking = nil
			UIS.MouseBehavior = Enum.MouseBehavior.Default
		end
		if i.UserInputType == Enum.UserInputType.MouseButton1 then
			for k in pairs(held) do
				if k.UserInputType == Enum.UserInputType.MouseButton1 then held[k] = nil end
			end
		end
	end))

	local function startFreecam()
		pos = camera.CFrame.Position
		local rx, ry = camera.CFrame:ToOrientation()
		pitch, yaw = rx, ry
		camera.CameraType = Enum.CameraType.Scriptable
		if controls then controls:Disable() end
		movePad.Visible = true
		local keys = {
			[Enum.KeyCode.W] = Vector3.new(0, 0, -1), [Enum.KeyCode.S] = Vector3.new(0, 0, 1),
			[Enum.KeyCode.A] = Vector3.new(-1, 0, 0), [Enum.KeyCode.D] = Vector3.new(1, 0, 0),
			[Enum.KeyCode.E] = Vector3.new(0, 1, 0), [Enum.KeyCode.Q] = Vector3.new(0, -1, 0),
		}
		freeCon = RunService.RenderStepped:Connect(function(dt)
			local move = Vector3.new()
			for key, v in pairs(keys) do
				if UIS:IsKeyDown(key) then move = move + v end
			end
			for _, v in pairs(held) do move = move + v end
			local rot = CFrame.fromOrientation(pitch, yaw, 0)
			local speed = UIS:IsKeyDown(Enum.KeyCode.LeftShift) and 80 or 25
			pos = pos + rot:VectorToWorldSpace(move) * speed * dt
			camera.CFrame = CFrame.new(pos) * rot
		end)
		say("Freecam: WASD + Q/E, right-drag to look")
	end

	local function saveCapture(capture, kind)
		CaptureService:PromptSaveCapturesToGallery({capture}, function(results)
			local saved = false
			for _, ok in pairs(results) do saved = saved or ok end
			if saved then
				table.insert(gallery, {
					name = string.format("%s/%s_%03d", ALBUM, kind, #gallery + 1),
					time = MORE.date("%H:%M:%S"), capture = capture, kind = kind,
				})
				if toast.Parent then say("Saved to " .. ALBUM) end
			end
		end)
	end

	local function screenshot()
		local ok = pcall(function()
			CaptureService:TakeScreenshotCaptureAsync(function(result, shot)
				if result == Enum.ScreenshotCaptureResult.Success and shot then
					saveCapture(shot, "IMG")
				elseif toast.Parent then
					say("Screenshot failed: " .. result.Name)
				end
			end, {UICaptureMode = Enum.UICaptureMode.None})
		end)
		if not ok then say("Screenshots aren't available here") end
	end

	local recordButton
	local function setRecording(on)
		recording = on
		if recordButton.Parent then
			recordButton.Text = on and "Stop" or "Record"
			recordButton.BackgroundColor3 = on and Color3.fromRGB(220, 40, 40) or Color3.fromRGB(140, 50, 50)
		end
	end

	local function toggleRecord()
		if recording then
			CaptureService:StopVideoCapture()
			return
		end
		setRecording(true)
		task.spawn(function()
			local ok, started = pcall(function()
				return CaptureService:StartVideoCaptureAsync(function(result, video)
					setRecording(false)
					if video and (result == Enum.VideoCaptureResult.Success
						or result == Enum.VideoCaptureResult.TimeLimitReached) then
						saveCapture(video, "VID")
					end
				end, {})
			end)
			if not ok or started ~= Enum.VideoCaptureStartedResult.Success then
				setRecording(false)
				if toast.Parent then say("Couldn't start recording on this device") end
			else
				say("Recording (30 seconds max)")
			end
		end)
	end

	local album
	local function toggleAlbum()
		if album then album:Destroy(); album = nil; return end
		album = frame(hud, 0, 0, 280, 300, Color3.fromRGB(28, 28, 34), 14)
		album.AnchorPoint = Vector2.new(0.5, 0.5)
		album.Position = UDim2.fromScale(0.5, 0.45)
		label(album, ALBUM .. " (" .. #gallery .. ")", 0, 6, 280, 30, 18)
		local list = new("ScrollingFrame", {
			Position = UDim2.fromOffset(10, 44), Size = UDim2.fromOffset(260, 246),
			BackgroundTransparency = 1, BorderSizePixel = 0,
			CanvasSize = UDim2.fromOffset(0, #gallery * 70),
		}, album)
		for i, item in ipairs(gallery) do
			local y = (i - 1) * 70
			local thumb = new("ImageLabel", {
				Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(96, 60),
				BackgroundColor3 = Color3.fromRGB(60, 60, 70), BorderSizePixel = 0,
			}, list)
			if item.kind == "IMG" then
				pcall(function() thumb.ImageContent = Content.fromObject(item.capture) end)
			end
			label(list, item.name .. "\n" .. item.time, 102, y, 150, 60, 12)
		end
	end

	local modeButton
	modeButton = button(bar, "Normal", 8, 8, 74, 40, nil, function()
		local nextMode = mode == "Normal" and "First" or mode == "First" and "Free" or "Normal"
		stopModes()
		mode = nextMode
		if mode == "First" then
			player.CameraMode = Enum.CameraMode.LockFirstPerson
		elseif mode == "Free" then
			startFreecam()
		end
		modeButton.Text = mode
	end)
	modeButton.Modal = true -- keeps the mouse free so the buttons work in first person
	button(bar, "Photo", 86, 8, 66, 40, Color3.fromRGB(60, 120, 200), screenshot)
	recordButton = button(bar, "Record", 156, 8, 70, 40, Color3.fromRGB(140, 50, 50), toggleRecord)
	button(bar, "Album", 230, 8, 62, 40, nil, toggleAlbum)
	button(bar, "o", 296, 8, 36, 40, nil, function() openHome() end)

	onCleanup(function()
		if recording then pcall(function() CaptureService:StopVideoCapture() end) end
		stopModes()
		for _, c in ipairs(cons) do c:Disconnect() end
		hud:Destroy()
		if phone then phone.Visible = true end
	end)
end

---------------------------------------------------------------- mystery app
local function openMystery()
	local root = scrollScreen(Color3.fromRGB(18, 30, 44), 590)
	local dark = Color3.fromRGB(90, 200, 210)
	label(root, "NUMBER MERGE", 0, 8, 284, 28, 20, dark)
	local info = label(root, "", 0, 40, 284, 24, 15, dark)
	local board = frame(root, 12, 72, 260, 260, Color3.fromRGB(30, 52, 70), 8)
	board.Active = true

	local tiles, grid, score, over = {}, {}, 0, false
	local moving, run = {}, 0

	local function spot(i)
		return UDim2.fromOffset(8 + (i - 1) % 4 * 63, 8 + math.floor((i - 1) / 4) * 63)
	end
	for i = 1, 16 do
		local x, y = (i - 1) % 4, math.floor((i - 1) / 4)
		local t = frame(board, 8 + x * 63, 8 + y * 63, 55, 55, Color3.new(), 6)
		tiles[i] = label(t, "", 0, 0, 55, 55, 22)
	end

	local function draw()
		for i = 1, 16 do
			local v, t = grid[i], tiles[i]
			local level = v == 0 and 0 or math.floor(math.log(v, 2) + 0.5)
			t.Parent.BackgroundColor3 = v == 0 and Color3.fromRGB(44, 70, 90)
				or Color3.fromHSV((0.45 + level * 0.06) % 1, 0.6, 0.8)
			t.Text = v == 0 and "" or tostring(v)
			t.TextColor3 = Color3.new(1, 1, 1)
		end
		info.Text = over and ("No moves left! Score " .. score) or ("Score " .. score)
	end

	local function spawnTile()
		local empty = {}
		for i = 1, 16 do
			if grid[i] == 0 then table.insert(empty, i) end
		end
		if #empty == 0 then return end
		local i = empty[math.random(#empty)]
		grid[i] = math.random() < 0.9 and 2 or 4
		return i
	end

	local function canMove()
		for i = 1, 16 do
			if grid[i] == 0 then return true end
			if i % 4 ~= 0 and grid[i] == grid[i + 1] then return true end
			if i <= 12 and grid[i] == grid[i + 4] then return true end
		end
		return false
	end

	local function move(dir)
		if over then return end
		for _, m in ipairs(moving) do m:Destroy() end
		moving, run = {}, run + 1
		local changed, slides, joined = false, {}, {}
		for line = 0, 3 do
			local cells = {}
			for k = 0, 3 do
				if dir == "Left" then cells[k + 1] = line * 4 + k + 1
				elseif dir == "Right" then cells[k + 1] = line * 4 + 4 - k
				elseif dir == "Up" then cells[k + 1] = k * 4 + line + 1
				else cells[k + 1] = (3 - k) * 4 + line + 1 end
			end
			local out, merged = {}, false
			for _, i in ipairs(cells) do
				local v = grid[i]
				if v ~= 0 then
					if not merged and out[#out] == v then
						table.insert(slides, {from = i, to = cells[#out], v = v})
						table.insert(joined, cells[#out])
						out[#out] = v * 2
						score = score + v * 2
						merged = true
					else
						table.insert(out, v)
						table.insert(slides, {from = i, to = cells[#out], v = v})
						merged = false
					end
				end
			end
			for k, i in ipairs(cells) do
				local v = out[k] or 0
				if grid[i] ~= v then grid[i], changed = v, true end
			end
		end
		if not changed then draw() return end
		local born = spawnTile()
		over = not canMove()
		for i = 1, 16 do
			tiles[i].Text = ""
			tiles[i].Parent.BackgroundColor3 = Color3.fromRGB(44, 70, 90)
		end
		for _, m in ipairs(slides) do
			local f = frame(board, 0, 0, 55, 55, Color3.fromRGB(70, 150, 170), 6)
			f.Position, f.ZIndex = spot(m.from), 3
			label(f, tostring(m.v), 0, 0, 55, 55, 22, dark).ZIndex = 4
			glide(f, {Position = spot(m.to)}, 0.12)
			table.insert(moving, f)
		end
		local mine = run
		task.delay(0.13, function()
			if mine ~= run or not board.Parent then return end
			for _, m in ipairs(moving) do m:Destroy() end
			moving = {}
			draw()
			for _, i in ipairs(joined) do pop(tiles[i].Parent) end
			if born then pop(tiles[born].Parent) end
		end)
	end

	local function restart()
		for i = 1, 16 do grid[i] = 0 end
		for _, m in ipairs(moving) do m:Destroy() end
		moving, run = {}, run + 1
		score, over = 0, false
		spawnTile()
		spawnTile()
		draw()
	end

	local function pad(text, x, y, dir)
		button(root, text, x, y, 70, 40, dark, function() move(dir) end).TextSize = 22
	end
	pad("▲", 107, 340, "Up")
	pad("◀", 33, 384, "Left")
	pad("▶", 181, 384, "Right")
	pad("▼", 107, 428, "Down")
	label(root, "Scroll down for Restart", 0, 486, 284, 16, 11, dark)
	button(root, "Restart", 82, 540, 120, 36, Color3.fromRGB(60, 110, 140), restart)

	-- swipe (touch or mouse drag)
	local press, from
	board.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
			press, from = i, i.Position
			root.ScrollingEnabled = false
		end
	end)
	local release = UIS.InputEnded:Connect(function(i)
		if not press then return end
		if i ~= press and i.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		local d = i.Position - from
		press = nil
		root.ScrollingEnabled = true
		if d.Magnitude < 20 then return end
		if math.abs(d.X) > math.abs(d.Y) then
			move(d.X > 0 and "Right" or "Left")
		else
			move(d.Y > 0 and "Down" or "Up")
		end
	end)

	local keys = {
		[Enum.KeyCode.W] = "Up", [Enum.KeyCode.Up] = "Up",
		[Enum.KeyCode.S] = "Down", [Enum.KeyCode.Down] = "Down",
		[Enum.KeyCode.A] = "Left", [Enum.KeyCode.Left] = "Left",
		[Enum.KeyCode.D] = "Right", [Enum.KeyCode.Right] = "Right",
	}
	CAS:BindActionAtPriority("PhoneMystery", function(_, state, input)
		if state == Enum.UserInputState.Begin then move(keys[input.KeyCode]) end
		return Enum.ContextActionResult.Sink
	end, false, 3000, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
		Enum.KeyCode.Up, Enum.KeyCode.Down, Enum.KeyCode.Left, Enum.KeyCode.Right)

	onCleanup(function()
		release:Disconnect()
		CAS:UnbindAction("PhoneMystery")
	end)
	restart()
end

---------------------------------------------------------------- helpers for the games below
local WHITE = Color3.new(1, 1, 1)
local DIFFS = {"Easy", "Medium", "Hard"}

local function screen(color)
	return frame(content, 0, 0, 284, 506, color)
end

local function loop(fn)
	local c = RunService.Heartbeat:Connect(function(dt) fn(math.min(dt, 1 / 30)) end)
	onCleanup(function() c:Disconnect() end)
	return c
end

local function bindKeys(map, fn)
	local list = {}
	for key in pairs(map) do table.insert(list, key) end
	CAS:BindActionAtPriority("PhoneKeys", function(_, state, input)
		if state == Enum.UserInputState.Begin then fn(map[input.KeyCode]) end
		return Enum.ContextActionResult.Sink
	end, false, 3000, table.unpack(list))
	onCleanup(function() CAS:UnbindAction("PhoneKeys") end)
end

local ARROWS = {
	[Enum.KeyCode.W] = "Up", [Enum.KeyCode.Up] = "Up",
	[Enum.KeyCode.S] = "Down", [Enum.KeyCode.Down] = "Down",
	[Enum.KeyCode.A] = "Left", [Enum.KeyCode.Left] = "Left",
	[Enum.KeyCode.D] = "Right", [Enum.KeyCode.Right] = "Right",
}

local function isPress(i)
	return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
end

-- arrow pad, keyboard and swipe all call move(direction)
local function controls(root, area, y, move)
	local function pad(text, x, py, dir)
		button(root, text, x, py, 70, 38, nil, function() move(dir) end).TextSize = 22
	end
	pad("▲", 107, y, "Up")
	pad("◀", 33, y + 41, "Left")
	pad("▶", 181, y + 41, "Right")
	pad("▼", 107, y + 41, "Down")
	bindKeys(ARROWS, move)
	area.Active = true
	local press, from
	area.InputBegan:Connect(function(i)
		if isPress(i) then
			press, from = i, i.Position
			if root:IsA("ScrollingFrame") then root.ScrollingEnabled = false end
		end
	end)
	local c = UIS.InputEnded:Connect(function(i)
		if not press or not isPress(i) then return end
		local d = i.Position - from
		press = nil
		if root:IsA("ScrollingFrame") then root.ScrollingEnabled = true end
		if d.Magnitude < 20 then return end
		if math.abs(d.X) > math.abs(d.Y) then move(d.X > 0 and "Right" or "Left")
		else move(d.Y > 0 and "Down" or "Up") end
	end)
	onCleanup(function() c:Disconnect() end)
end

-- row of Easy / Medium / Hard buttons, keeps the choice in settings.diff
local function diffPicker(root, y, settings)
	local list = {}
	local function refresh()
		for i, b in ipairs(list) do
			b.BackgroundColor3 = settings.diff == i and Color3.fromRGB(220, 140, 40) or Color3.fromRGB(50, 50, 60)
		end
	end
	for i, name in ipairs(DIFFS) do
		list[i] = button(root, name, 14 + (i - 1) * 88, y, 80, 40, nil, function()
			settings.diff = i
			refresh()
		end)
	end
	refresh()
end

---------------------------------------------------------------- paddle duel
local paddleSettings = {diff = 2, goal = 5}

local function openPaddles()
	local root = screen(Color3.fromRGB(15, 18, 28))
	label(root, "PADDLE DUEL", 0, 40, 284, 40, 34)
	label(root, "Difficulty", 0, 110, 284, 20)
	diffPicker(root, 136, paddleSettings)
	label(root, "Winning score", 0, 200, 284, 20)
	local goalText = label(root, tostring(paddleSettings.goal), 92, 228, 100, 44, 32)
	local function setGoal(v)
		paddleSettings.goal = math.clamp(v, 1, 21)
		goalText.Text = tostring(paddleSettings.goal)
	end
	button(root, "-", 40, 230, 50, 40, nil, function() setGoal(paddleSettings.goal - 1) end).TextSize = 24
	button(root, "+", 194, 230, 50, 40, nil, function() setGoal(paddleSettings.goal + 1) end).TextSize = 24

	button(root, "Start", 62, 320, 160, 48, GREEN, function()
		root:ClearAllChildren()
		local info = label(root, "", 0, 6, 284, 24, 15)
		local field = frame(root, 12, 34, 260, 420, Color3.fromRGB(30, 36, 52))
		field.Active = true
		frame(field, 0, 209, 260, 2, Color3.fromRGB(90, 90, 110))
		local top = frame(field, 105, 10, 50, 8, Color3.fromRGB(255, 90, 90), 4)
		local bottom = frame(field, 105, 402, 50, 8, Color3.fromRGB(90, 170, 255), 4)
		local ball = frame(field, 126, 206, 8, 8, WHITE, 4)
		local botSpeed = ({80, 125, 175})[paddleSettings.diff]
		local ballSpeed = ({160, 200, 240})[paddleSettings.diff]
		local px, bx, x, y, vx, vy = 130, 130, 130, 210, 0, 0
		local you, bot, wait, over = 0, 0, 1, false

		local function serve(dir)
			x, y, wait = 130, 210, 1
			vx, vy = math.random(-90, 90), ballSpeed * dir
		end
		serve(1)

		local drag
		local function follow(i)
			px = math.clamp((i.Position.X - field.AbsolutePosition.X) / field.AbsoluteSize.X * 260, 25, 235)
		end
		field.InputBegan:Connect(function(i)
			if isPress(i) then drag = i; follow(i) end
		end)
		local c1 = UIS.InputChanged:Connect(function(i)
			if drag and (i == drag or i.UserInputType == Enum.UserInputType.MouseMovement) then follow(i) end
		end)
		local c2 = UIS.InputEnded:Connect(function(i)
			if isPress(i) then drag = nil end
		end)
		onCleanup(function() c1:Disconnect(); c2:Disconnect() end)

		local function bounce(paddleX, dir)
			local speed = math.min(math.abs(vy) * 1.05, 380)
			vy = speed * dir
			vx = (x - paddleX) * 7
		end

		loop(function(dt)
			if over then return end
			if UIS:IsKeyDown(Enum.KeyCode.A) or UIS:IsKeyDown(Enum.KeyCode.Left) then px = math.max(25, px - 220 * dt) end
			if UIS:IsKeyDown(Enum.KeyCode.D) or UIS:IsKeyDown(Enum.KeyCode.Right) then px = math.min(235, px + 220 * dt) end
			bx = math.clamp(bx + math.clamp(x - bx, -botSpeed * dt, botSpeed * dt), 25, 235)
			if wait > 0 then
				wait = wait - dt
			else
				x, y = x + vx * dt, y + vy * dt
				if x < 4 then x, vx = 4, math.abs(vx) elseif x > 256 then x, vx = 256, -math.abs(vx) end
				if vy > 0 and y >= 398 and y <= 410 and math.abs(x - px) <= 30 then bounce(px, -1) end
				if vy < 0 and y <= 22 and y >= 10 and math.abs(x - bx) <= 30 then bounce(bx, 1) end
				if y < -8 then you = you + 1; serve(-1) elseif y > 428 then bot = bot + 1; serve(1) end
				if you >= paddleSettings.goal or bot >= paddleSettings.goal then
					over = true
					label(field, you > bot and "You win!" or "Bot wins!", 0, 150, 260, 40, 28)
				end
			end
			top.Position = UDim2.fromOffset(bx - 25, 10)
			bottom.Position = UDim2.fromOffset(px - 25, 402)
			ball.Position = UDim2.fromOffset(x - 4, y - 4)
			info.Text = string.format("Bot %d  :  %d You   (first to %d)", bot, you, paddleSettings.goal)
		end)
		button(root, "New game", 82, 462, 120, 34, RED, function()
			runCleanups()
			content:ClearAllChildren()
			openPaddles()
		end)
	end)
end

---------------------------------------------------------------- balloon hop
local balloonBest = 0

local function openBalloon()
	local root = screen(Color3.fromRGB(30, 34, 44))
	local info = label(root, "", 0, 8, 284, 28, 16)
	local field = button(root, "", 12, 42, 260, 420, Color3.fromRGB(40, 40, 90))
	field.AutoButtonColor = false
	field.ClipsDescendants = true
	local bird = frame(field, 50, 200, 20, 18, Color3.fromRGB(235, 80, 110), 9)
	bird.ZIndex = 3
	frame(bird, 8, 0, 4, 18, Color3.fromRGB(255, 225, 120), 2).ZIndex = 4
	frame(bird, 6, 19, 8, 6, Color3.fromRGB(150, 100, 60), 1).ZIndex = 4 -- basket
	frame(field, 0, 400, 260, 20, Color3.fromRGB(60, 50, 70)).ZIndex = 2
	local message = label(field, "", 0, 110, 260, 50, 20)
	message.TextStrokeTransparency = 0
	message.ZIndex = 5

	local pipes, y, v, score, state, timer = {}, 200, 0, 0, "ready", 0

	local function reset()
		for _, p in ipairs(pipes) do p.top:Destroy(); p.bottom:Destroy() end
		pipes, y, v, score, state, timer = {}, 200, 0, 0, "ready", 0
		bird.Position = UDim2.fromOffset(50, 200)
		message.Text = "Tap or Space to puff"
	end

	local function flap()
		if state == "dead" then
			if timer > 0.6 then reset() end
			return
		end
		state, v = "play", -210
		message.Text = ""
	end
	field.InputBegan:Connect(function(i) if isPress(i) then flap() end end)
	bindKeys({[Enum.KeyCode.Space] = true}, flap)

	local function addPipe()
		local gap = math.random(50, 240)
		local green = Color3.fromRGB(150, 120, 170)
		table.insert(pipes, {x = 260, gap = gap,
			top = frame(field, 260, 0, 40, gap, green), bottom = frame(field, 260, gap + 110, 40, 282 - gap, green)})
	end

	reset()
	loop(function(dt)
		timer = timer + dt
		info.Text = "Score " .. score .. "   Best " .. balloonBest
		if state ~= "play" then return end
		v = v + 600 * dt
		y = math.max(0, y + v * dt)
		if #pipes == 0 or pipes[#pipes].x < 120 then addPipe() end
		local dead = y + 25 >= 400
		for i = #pipes, 1, -1 do
			local p = pipes[i]
			p.x = p.x - 90 * dt
			p.top.Position = UDim2.fromOffset(p.x, 0)
			p.bottom.Position = UDim2.fromOffset(p.x, p.gap + 118)
			if p.x < 68 and p.x + 40 > 52 and (y + 2 < p.gap or y + 24 > p.gap + 118) then dead = true end
			if not p.passed and p.x + 40 < 50 then
				p.passed = true
				score = score + 1
				balloonBest = math.max(balloonBest, score)
			end
			if p.x < -40 then
				p.top:Destroy(); p.bottom:Destroy()
				table.remove(pipes, i)
			end
		end
		bird.Position = UDim2.fromOffset(50, y)
		if dead then
			state, timer = "dead", 0
			message.Text = "Game over! Tap to retry"
		end
	end)
end

---------------------------------------------------------------- neon hop
local function openNeonHop()
	local root = screen(Color3.fromRGB(24, 16, 48))
	label(root, "NEON HOP", 0, 16, 284, 30, 24)
	local info = label(root, "", 0, 52, 284, 24, 15)
	local field = button(root, "", 12, 90, 260, 220, Color3.fromRGB(60, 40, 120))
	field.AutoButtonColor = false
	field.ClipsDescendants = true
	frame(field, 0, 170, 260, 50, Color3.fromRGB(30, 20, 70))
	frame(field, 0, 170, 260, 2, WHITE)
	local cube = frame(field, 50, 152, 18, 18, Color3.fromRGB(255, 170, 50), 9)
	frame(cube, 3, 4, 4, 4, Color3.new())
	frame(cube, 11, 4, 4, 4, Color3.new())
	local world = frame(field, 0, 0, 260, 220)
	world.BackgroundTransparency = 1
	label(root, "Hold the game or Space to hop over crystals", 0, 330, 284, 30, 14)

	-- same level every time so you can learn it
	local spikes, rng, x = {}, Random.new(12), 320
	while x < 3600 do
		local count = x > 900 and rng:NextInteger(1, 2) or 1
		table.insert(spikes, {x = x, w = count * 16})
		for n = 0, count - 1 do -- glowing crystal pillars
			frame(world, x + n * 16 + 3, 154, 10, 16, Color3.fromRGB(80, 230, 255), 4)
		end
		x = x + rng:NextInteger(115, 190) + count * 16
	end
	local finish = x + 60
	frame(world, finish, 90, 8, 80, Color3.fromRGB(255, 220, 60))

	local dist, height, v, attempt, holding, done, pause = 0, 0, 0, 1, false, false, 0.5
	local function press()
		if done then dist, height, v, attempt, done, pause = 0, 0, 0, 1, false, 0.3 end
		if height == 0 and pause <= 0 then v = 340 end
	end
	field.InputBegan:Connect(function(i)
		if isPress(i) then holding = true; press() end
	end)
	local c = UIS.InputEnded:Connect(function(i)
		if isPress(i) then holding = false end
	end)
	onCleanup(function() c:Disconnect() end)
	bindKeys({[Enum.KeyCode.Space] = true, [Enum.KeyCode.Up] = true}, press)

	loop(function(dt)
		if done then return end
		if pause > 0 then
			pause = pause - dt
		else
			dist = dist + 130 * dt
			if height == 0 and (holding or UIS:IsKeyDown(Enum.KeyCode.Space)) then v = 340 end
			if v ~= 0 or height > 0 then
				height = height + v * dt
				v = v - 1100 * dt
				if height <= 0 then height, v = 0, 0 end
			end
			for _, s in ipairs(spikes) do
				local left = s.x - dist
				if left + 4 < 68 and left + s.w - 4 > 50 and height < 12 then
					dist, height, v, pause = 0, 0, 0, 0.5
					attempt = attempt + 1
					break
				end
			end
		end
		world.Position = UDim2.fromOffset(-dist, 0)
		cube.Position = UDim2.fromOffset(50, 152 - height)
		cube.Size = height > 0 and UDim2.fromOffset(16, 20) or UDim2.fromOffset(18, 18)
		local percent = math.min(100, math.floor(dist / (finish - 60) * 100))
		info.Text = "Attempt " .. attempt .. "   " .. percent .. "%"
		if dist >= finish - 60 then
			done = true
			info.Text = "Level complete! Tap to replay"
		end
	end)
end

---------------------------------------------------------------- whack a mole
local moleSettings = {diff = 2}
local moleBest = {0, 0, 0}

local function openMole()
	local root = screen(Color3.fromRGB(70, 120, 60))

	local menu, play
	menu = function()
		root:ClearAllChildren()
		label(root, "WHACK A MOLE", 0, 80, 284, 40, 26)
		label(root, "Difficulty", 0, 160, 284, 20)
		diffPicker(root, 188, moleSettings)
		label(root, "3 escaped moles ends the game", 0, 245, 284, 20, 13)
		button(root, "Start", 62, 300, 160, 48, Color3.fromRGB(200, 120, 40), function() play() end)
	end

	play = function()
		root:ClearAllChildren()
		local diff = moleSettings.diff
		local info = label(root, "", 0, 12, 284, 44, 16)
		local holes, mole, timer, lives, score, over = {}, nil, 0.8, 3, 0, false
		local function hide()
			if mole then
				glide(holes[mole].Mole, {Position = UDim2.fromOffset(10, 80)}, 0.14)
			end
			mole = nil
		end
		for i = 1, 9 do
			local hx, hy = (i - 1) % 3, math.floor((i - 1) / 3)
			holes[i] = button(root, "", 18 + hx * 86, 70 + hy * 86, 76, 76, Color3.fromRGB(70, 45, 25), function()
				if over or mole ~= i then return end
				score = score + 1
				pop(holes[i])
				moleBest[diff] = math.max(moleBest[diff], score)
				hide()
				timer = 0.2
			end)
			holes[i]:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
			holes[i].AutoButtonColor = false
			holes[i].ClipsDescendants = true
			local m = frame(holes[i], 10, 80, 56, 68, Color3.fromRGB(165, 110, 70), 26)
			m.Name = "Mole"
			frame(m, 13, 18, 8, 9, Color3.new(), 4)
			frame(m, 35, 18, 8, 9, Color3.new(), 4)
			frame(m, 20, 31, 16, 11, Color3.fromRGB(240, 140, 160), 6)
		end
		button(root, "New game", 72, 350, 140, 42, RED, menu)

		-- the loop outlives this round, so it stops itself once the board is gone
		local c
		c = loop(function(dt)
			if not holes[1].Parent then c:Disconnect(); return end
			info.Text = over and ("Game over! Score " .. score)
				or ("Score " .. score .. "   Lives " .. lives .. "   Best " .. moleBest[diff])
			if over then return end
			timer = timer - dt
			if timer > 0 then return end
			if mole then
				lives = lives - 1
				hide()
				timer = 0.3
				over = lives <= 0
			else
				mole = math.random(9)
				glide(holes[mole].Mole, {Position = UDim2.fromOffset(10, 12)}, 0.22, Enum.EasingStyle.Back)
				-- gets faster with every hit
				local start = ({1.5, 1.15, 0.9})[diff]
				local fastest = ({0.75, 0.55, 0.42})[diff]
				timer = math.max(fastest, start * 0.97 ^ score)
			end
		end)
	end

	menu()
end

---------------------------------------------------------------- hedgehog crossing
local hogBest = 0

local function openHedgehog()
	local C = 28
	local root = scrollScreen(Color3.fromRGB(30, 34, 44), 590)
	local info = label(root, "", 0, 4, 284, 24, 15)
	local field = frame(root, 16, 30, 9 * C, 12 * C, Color3.fromRGB(190, 160, 110))
	field.ClipsDescendants = true
	local hog = frame(field, 0, 0, 20, 20, Color3.fromRGB(140, 100, 70), 10)
	hog.ZIndex = 4
	frame(hog, 5, -3, 10, 10, Color3.fromRGB(230, 200, 160), 5).ZIndex = 5
	frame(hog, 12, 5, 4, 4, Color3.new(), 2).ZIndex = 5
	local message = label(field, "", 0, 120, 9 * C, 60, 20)
	message.ZIndex = 6
	message.TextStrokeTransparency = 0

	local rows, made, col, row, top, path, grassRun, dead = {}, 0, 5, 0, 0, 5, 0, false

	local function makeRow()
		local i = made
		made = made + 1
		local road = i > 1 and (grassRun >= 2 or math.random() < 0.65)
		local f = frame(field, 0, 0, 9 * C, C, road and Color3.fromRGB(55, 65, 95) or Color3.fromRGB(190, 160, 110))
		local r = {f = f, road = road, cars = {}, trees = {}}
		if road then
			grassRun = 0
			path = math.random(1, 9) -- trees above keep this column clear
			local dir = math.random() < 0.5 and -1 or 1
			r.speed = dir * (math.random(35, 75) + math.min(i, 80) * 0.6)
			local color = Color3.fromHSV(math.random(), 0.7, 0.95)
			local offset = math.random(0, 150)
			for n = 0, 1 do
				local car = {x = (offset + n * 160) % 320}
				car.f = frame(f, car.x - 40, 4, 40, C - 8, color, 5)
				table.insert(r.cars, car)
			end
		else
			grassRun = grassRun + 1
			if i > 1 then
				for c = 1, 9 do
					if c ~= path and math.random() < 0.2 then
						r.trees[c] = true
						frame(f, (c - 1) * C + 4, 3, C - 8, C - 6, Color3.fromRGB(120, 90, 130), 8)
					end
				end
			end
		end
		rows[i] = r
	end

	local function layout()
		while made <= row + 12 do makeRow() end
		local camera = math.max(0, top - 2)
		for i, r in pairs(rows) do
			if i < camera - 2 then
				r.f:Destroy()
				rows[i] = nil
			else
				local goal = UDim2.fromOffset(0, (11 - (i - camera)) * C)
				if r.placed then glide(r.f, {Position = goal}) else r.f.Position, r.placed = goal, true end
			end
		end
		glide(hog, {Position = UDim2.fromOffset((col - 1) * C + 4, (11 - (row - camera)) * C + 4)})
		info.Text = "Score " .. top .. "   Best " .. hogBest
	end

	local function restart()
		for _, r in pairs(rows) do r.f:Destroy() end
		rows, made, col, row, top, path, grassRun, dead = {}, 0, 5, 0, 0, 5, 0, false
		message.Text = ""
		layout()
	end

	local function move(dir)
		if dead then return end
		local c, r = col, row
		if dir == "Up" then r = r + 1 elseif dir == "Down" then r = r - 1
		elseif dir == "Left" then c = c - 1 else c = c + 1 end
		if c < 1 or c > 9 or r < math.max(0, top - 2) or not rows[r] or rows[r].trees[c] then return end
		col, row = c, r
		pop(hog)
		top = math.max(top, row)
		hogBest = math.max(hogBest, top)
		layout()
	end

	controls(root, field, 374, move)
	label(root, "Scroll down for Restart", 0, 486, 284, 16, 11)
	button(root, "Restart", 82, 540, 120, 36, RED, restart)
	restart()

	loop(function(dt)
		for i, r in pairs(rows) do
			for _, car in ipairs(r.cars) do
				car.x = (car.x + r.speed * dt) % 320
				local left = car.x - 40
				car.f.Position = UDim2.fromOffset(left, 4)
				local cx = (col - 1) * C + 4
				if not dead and i == row and left < cx + 18 and left + 40 > cx + 2 then
					dead = true
					message.Text = "Splat! Press Restart"
				end
			end
		end
	end)
end

---------------------------------------------------------------- maze puzzle
local mazeSettings = {diff = 1}

local function openMaze()
	local root = screen(Color3.fromRGB(20, 24, 36))
	label(root, "MAZE", 0, 80, 284, 40, 32)
	label(root, "Difficulty", 0, 160, 284, 20)
	diffPicker(root, 188, mazeSettings)

	button(root, "Start", 62, 280, 160, 48, GREEN, function()
		root:Destroy()
		root = scrollScreen(Color3.fromRGB(20, 24, 36), 590)
		local n = ({9, 15, 21})[mazeSettings.diff]
		local size = math.floor(264 / n)
		local info = label(root, "", 0, 6, 284, 24, 15)
		local field = frame(root, (284 - n * size) / 2, 34, n * size, n * size, Color3.fromRGB(70, 80, 130))

		-- carve the maze (depth first), so there is always a way out
		local open = {}
		local function key(x, y) return (y - 1) * n + x end
		open[key(1, 1)] = true
		local stack = {{1, 1}}
		while #stack > 0 do
			local cell = stack[#stack]
			local choices = {}
			for _, d in ipairs({{2, 0}, {-2, 0}, {0, 2}, {0, -2}}) do
				local x, y = cell[1] + d[1], cell[2] + d[2]
				if x >= 1 and x <= n and y >= 1 and y <= n and not open[key(x, y)] then
					table.insert(choices, {x, y})
				end
			end
			if #choices == 0 then
				table.remove(stack)
			else
				local next = choices[math.random(#choices)]
				open[key(next[1], next[2])] = true
				open[key((cell[1] + next[1]) / 2, (cell[2] + next[2]) / 2)] = true
				table.insert(stack, next)
			end
		end
		for y = 1, n do
			for x = 1, n do
				if open[key(x, y)] then
					frame(field, (x - 1) * size, (y - 1) * size, size, size, Color3.fromRGB(225, 228, 240))
				end
			end
		end
		frame(field, (n - 1) * size + 1, (n - 1) * size + 1, size - 2, size - 2, Color3.fromRGB(60, 190, 90), 3)
		local dot = frame(field, 1, 1, size - 2, size - 2, Color3.fromRGB(230, 70, 60), size)
		dot.ZIndex = 3

		local x, y, moves, won, started = 1, 1, 0, false, os.clock()
		controls(root, field, 374, function(dir)
			if won then return end
			local nx, ny = x, y
			if dir == "Up" then ny = y - 1 elseif dir == "Down" then ny = y + 1
			elseif dir == "Left" then nx = x - 1 else nx = x + 1 end
			if nx < 1 or nx > n or ny < 1 or ny > n or not open[key(nx, ny)] then return end
			x, y, moves = nx, ny, moves + 1
			glide(dot, {Position = UDim2.fromOffset((x - 1) * size + 1, (y - 1) * size + 1)}, 0.14)
			won = x == n and y == n
		end)
		label(root, "Scroll down for New maze", 0, 486, 284, 16, 11)
		button(root, "New maze", 82, 540, 120, 36, RED, function()
			runCleanups()
			content:ClearAllChildren()
			openMaze()
		end)
		local finished
		loop(function()
			if won and not finished then finished = math.floor(os.clock() - started) end
			info.Text = won and ("Solved in " .. finished .. "s with " .. moves .. " moves!")
				or ("Reach green   " .. math.floor(os.clock() - started) .. "s")
		end)
	end)
end

---------------------------------------------------------------- block stacker
local stackBest = 0
local SHAPES = {
	{n = 1, c = Color3.fromRGB(255, 120, 170), {0, 0}},
	{n = 2, c = Color3.fromRGB(120, 220, 190), {0, 0}, {1, 0}},
	{n = 3, c = Color3.fromRGB(255, 190, 90), {0, 1}, {1, 1}, {2, 1}},
	{n = 2, c = Color3.fromRGB(170, 150, 255), {0, 0}, {0, 1}, {1, 1}},
	{n = 3, c = Color3.fromRGB(110, 180, 255), {1, 0}, {0, 1}, {1, 1}, {2, 1}, {1, 2}},
	{n = 3, c = Color3.fromRGB(210, 230, 100), {0, 0}, {2, 0}, {0, 1}, {1, 1}, {2, 1}},
}

local function openStacker()
	local W, H, C = 9, 17, 21
	local root = scrollScreen(Color3.fromRGB(16, 18, 28), 590)
	local info = label(root, "", 0, 4, 284, 24, 14)
	local board = frame(root, 8, 30, W * C, H * C, Color3.fromRGB(32, 36, 52))
	label(root, "NEXT", 214, 34, 64, 20, 13)
	local preview = frame(root, 222, 58, 48, 48, Color3.fromRGB(32, 36, 52), 6)
	local message = label(board, "", 0, 130, W * C, 60, 22)
	message.ZIndex, message.TextStrokeTransparency = 5, 0

	local cells, field = {}, {}
	for y = 0, H - 1 do
		for x = 0, W - 1 do
			cells[y * W + x + 1] = frame(board, x * C + 1, y * C + 1, C - 2, C - 2, Color3.new(), 3)
		end
	end

	local piece, nextShape, px, py, lines, score, elapsed, acc, over, flashing
	local function level() return 1 + math.floor(lines / 5) + math.floor(elapsed / 45) end

	local function fits(shape, x, y)
		for _, c in ipairs(shape) do
			local cx, cy = x + c[1], y + c[2]
			if cx < 0 or cx >= W or cy >= H or (cy >= 0 and field[cy * W + cx + 1]) then return false end
		end
		return true
	end

	local function draw()
		for i = 1, W * H do
			cells[i].BackgroundTransparency = field[i] and 0 or 1
			if field[i] then cells[i].BackgroundColor3 = field[i] end
		end
		if not over and not flashing then
			for _, c in ipairs(piece) do
				local y = py + c[2]
				if y >= 0 then
					local f = cells[y * W + px + c[1] + 1]
					f.BackgroundTransparency, f.BackgroundColor3 = 0, piece.c
				end
			end
		end
		info.Text = "Score " .. score .. "  Lv " .. level() .. "  Best " .. stackBest
	end

	local function spawn()
		piece, nextShape = nextShape, SHAPES[math.random(#SHAPES)]
		px, py = 3, 0
		preview:ClearAllChildren()
		corner(preview, 6)
		for _, c in ipairs(nextShape) do
			frame(preview, c[1] * 11 + 3, c[2] * 11 + 12, 10, 10, nextShape.c, 2)
		end
		if not fits(piece, px, py) then
			over = true
			message.Text = "GAME OVER"
		end
	end

	local function restart()
		field, lines, score, elapsed, acc, over, flashing = {}, 0, 0, 0, 0, false, nil
		message.Text = ""
		nextShape = SHAPES[math.random(#SHAPES)]
		spawn()
		draw()
	end

	local function lock()
		for _, c in ipairs(piece) do
			local y = py + c[2]
			if y >= 0 then field[y * W + px + c[1] + 1] = piece.c end
		end
		local full = {}
		for y = 0, H - 1 do
			local all = true
			for x = 0, W - 1 do
				if not field[y * W + x + 1] then all = false end
			end
			if all then table.insert(full, y) end
		end
		if #full == 0 then spawn() return end
		flashing = {rows = full, time = 0.25}
		draw()
		for _, y in ipairs(full) do
			for x = 0, W - 1 do
				local f = cells[y * W + x + 1]
				f.BackgroundColor3 = Color3.new(1, 1, 1)
				glide(f, {BackgroundTransparency = 1}, 0.24)
			end
		end
	end

	local function clearRows()
		for _, row in ipairs(flashing.rows) do
			for y = row, 0, -1 do
				for x = 0, W - 1 do
					field[y * W + x + 1] = y > 0 and field[(y - 1) * W + x + 1] or nil
				end
			end
		end
		lines = lines + #flashing.rows
		score = score + ({100, 300, 500, 800})[#flashing.rows]
		flashing = nil
		spawn()
	end

	local function move(dir)
		if over or flashing then return end
		if dir == "Left" and fits(piece, px - 1, py) then px = px - 1
		elseif dir == "Right" and fits(piece, px + 1, py) then px = px + 1
		elseif dir == "Down" and fits(piece, px, py + 1) then py, score = py + 1, score + 1
		elseif dir == "Up" then
			local turned = {n = piece.n, c = piece.c}
			for _, c in ipairs(piece) do table.insert(turned, {piece.n - 1 - c[2], c[1]}) end
			for _, kick in ipairs({0, -1, 1, -2, 2}) do
				if fits(turned, px + kick, py) then
					piece, px = turned, px + kick
					break
				end
			end
		end
		draw()
	end

	controls(root, board, 400, move)
	label(root, "▲ turns the block", 0, 486, 284, 16, 11)
	button(root, "Restart", 82, 540, 120, 36, RED, restart)
	restart()

	loop(function(dt)
		if over then return end
		elapsed = elapsed + dt
		if flashing then
			flashing.time = flashing.time - dt
			if flashing.time <= 0 then clearRows(); draw() end
			return
		end
		acc = acc + dt
		if acc >= math.max(0.08, 0.7 - 0.06 * (level() - 1)) then
			acc = 0
			if fits(piece, px, py + 1) then py = py + 1 else lock() end
			stackBest = math.max(stackBest, score)
			if not flashing then draw() end
		end
	end)
end

---------------------------------------------------------------- snake
local snakeBest = 0

local function openSnake()
	local W, H, C = 17, 19, 15
	local root = scrollScreen(Color3.fromRGB(14, 24, 18), 590)
	local info = label(root, "", 0, 4, 284, 24, 15)
	local board = frame(root, 14, 30, W * C, H * C, Color3.fromRGB(28, 48, 34))
	local food = frame(board, 0, 0, C - 3, C - 3, Color3.fromRGB(235, 70, 60), 7)
	local message = label(board, "", 0, 110, W * C, 60, 22)
	message.ZIndex, message.TextStrokeTransparency = 5, 0

	local body, dir, moved, fx, fy, score, acc, over = {}, "Right", "Right", 0, 0, 0, 0, false
	local opposite = {Up = "Down", Down = "Up", Left = "Right", Right = "Left"}
	local step = {Up = {0, -1}, Down = {0, 1}, Left = {-1, 0}, Right = {1, 0}}
	local function spot(x, y) return UDim2.fromOffset(x * C + 1, y * C + 1) end

	local function onSnake(x, y, skipTail)
		for i = 1, #body - (skipTail and 1 or 0) do
			if body[i].x == x and body[i].y == y then return true end
		end
		return false
	end

	local function placeFood()
		repeat fx, fy = math.random(0, W - 1), math.random(0, H - 1) until not onSnake(fx, fy)
		food.Position = spot(fx, fy) + UDim2.fromOffset(1, 1)
		pop(food)
	end

	local function segment(x, y, at)
		local f = frame(board, 0, 0, C - 2, C - 2, Color3.fromRGB(90, 210, 90), 5)
		f.Position = spot(x, y)
		table.insert(body, at or (#body + 1), {x = x, y = y, f = f})
	end

	local function restart()
		for _, b in ipairs(body) do b.f:Destroy() end
		body, dir, moved, score, acc, over = {}, "Right", "Right", 0, 0, false
		for i = 0, 2 do segment(6 - i, 9) end
		message.Text = ""
		info.Text = "Score 0   Best " .. snakeBest
		placeFood()
	end

	controls(root, board, 330, function(d)
		if d ~= opposite[moved] then dir = d end
	end)
	label(root, "Scroll down for Restart", 0, 486, 284, 16, 11)
	button(root, "Restart", 82, 540, 120, 36, RED, restart)
	restart()

	loop(function(dt)
		if over then return end
		acc = acc + dt
		local interval = math.max(0.08, 0.18 - score * 0.004)
		if acc < interval then return end
		acc = 0
		local head = body[1]
		local x, y = head.x + step[dir][1], head.y + step[dir][2]
		local eating = x == fx and y == fy
		if x < 0 or x >= W or y < 0 or y >= H or onSnake(x, y, not eating) then
			over = true
			message.Text = "GAME OVER"
			return
		end
		moved = dir
		if eating then
			segment(head.x, head.y, 1)
			body[1].x, body[1].y = x, y
		else
			local tail = table.remove(body)
			tail.x, tail.y = x, y
			table.insert(body, 1, tail)
			tail.f.Position = spot(head.x == x and head.y == y and x or body[2].x, body[2].y)
		end
		for i, b in ipairs(body) do
			b.f.BackgroundColor3 = i == 1 and Color3.fromRGB(180, 255, 120) or Color3.fromRGB(90, 210, 90)
		end
		glide(body[1].f, {Position = spot(x, y)}, interval, Enum.EasingStyle.Linear)
		if eating then
			score = score + 1
			snakeBest = math.max(snakeBest, score)
			info.Text = "Score " .. score .. "   Best " .. snakeBest
			placeFood()
		end
	end)
end

-- difficulty screen shared by the two arena games
local function ioMenu(title, settings, color, start)
	local root = screen(color)
	label(root, title, 0, 80, 284, 40, 30)
	label(root, "Difficulty", 0, 160, 284, 20)
	diffPicker(root, 188, settings)
	button(root, "Start", 62, 290, 160, 48, GREEN, function()
		root:Destroy()
		start()
	end)
end

local function reopen(app)
	runCleanups()
	content:ClearAllChildren()
	app()
end

---------------------------------------------------------------- glow worms
local wormSettings = {diff = 2}
local wormBest = 0

local function openWorms()
	ioMenu("GLOW WORMS", wormSettings, Color3.fromRGB(20, 22, 40), function()
		local SIZE, diff = 700, wormSettings.diff
		local root = screen(Color3.fromRGB(10, 10, 18))
		local info = label(root, "", 0, 4, 284, 24, 14)
		local view = frame(root, 12, 30, 260, 410, Color3.fromRGB(90, 30, 40))
		view.ClipsDescendants, view.Active = true, true
		local world = frame(view, 0, 0, SIZE, SIZE, Color3.fromRGB(24, 28, 48))
		button(root, "New game", 82, 462, 120, 34, RED, function() reopen(openWorms) end)

		local snakes, food = {}, {}

		local function dot(x, y, size, color, z)
			local f = frame(world, x - size / 2, y - size / 2, size, size, color, size)
			f.ZIndex = z or 2
			return f
		end

		local function addFood(f, x, y)
			f.x, f.y = x or math.random(15, SIZE - 15), y or math.random(15, SIZE - 15)
			f.f.Position = UDim2.fromOffset(f.x - 3, f.y - 3)
		end
		for i = 1, 90 do
			food[i] = {f = dot(0, 0, 6, Color3.fromHSV(math.random(), 0.6, 1), 1)}
			addFood(food[i])
		end

		local function spawn(s)
			local x, y = SIZE / 2, SIZE / 2
			if not s.me then
				-- bots appear along the edges, away from the middle
				x = math.random() < 0.5 and math.random(60, 150) or math.random(SIZE - 150, SIZE - 60)
				y = math.random(60, SIZE - 60)
			end
			s.x, s.y, s.angle, s.aim, s.len, s.parts, s.dead = x, y, math.random() * 6.28, nil, 10, {}, nil
			s.head = dot(x, y, 14, s.color, 3)
			dot(9, 4, 4, Color3.new(1, 1, 1)).Parent = s.head
			dot(9, 10, 4, Color3.new(1, 1, 1)).Parent = s.head
		end

		local me = {me = true, color = Color3.fromRGB(90, 220, 255)}
		table.insert(snakes, me)
		spawn(me)
		for i = 1, ({3, 4, 6})[diff] do
			local bot = {color = Color3.fromHSV((i * 0.17) % 1, 0.75, 0.95)}
			table.insert(snakes, bot)
			spawn(bot)
		end

		local function kill(s)
			for i, part in ipairs(s.parts) do
				-- some of the body turns back into food
				if i % 3 == 0 then
					addFood(food[math.random(#food)], part.x, part.y)
				end
				part.f:Destroy()
			end
			s.head:Destroy()
			s.parts = {}
			s.dead = 3
		end

		local finger
		local function steer(i)
			local center = view.AbsolutePosition + view.AbsoluteSize / 2
			local dx, dy = i.Position.X - center.X, i.Position.Y - center.Y
			if dx * dx + dy * dy > 25 then me.aim = math.atan2(dy, dx) end
		end
		view.InputBegan:Connect(function(i)
			if isPress(i) then finger = i; steer(i) end
		end)
		local c1 = UIS.InputChanged:Connect(function(i)
			if i == finger or i.UserInputType == Enum.UserInputType.MouseMovement then steer(i) end
		end)
		local c2 = UIS.InputEnded:Connect(function(i)
			if isPress(i) then finger = nil end
		end)
		onCleanup(function() c1:Disconnect(); c2:Disconnect() end)
		bindKeys(ARROWS, function(d)
			me.aim = ({Right = 0, Down = math.pi / 2, Left = math.pi, Up = -math.pi / 2})[d]
		end)

		local function danger(s, x, y)
			if x < 20 or y < 20 or x > SIZE - 20 or y > SIZE - 20 then return true end
			for _, o in ipairs(snakes) do
				if o ~= s and not o.dead then
					for _, p in ipairs(o.parts) do
						if (p.x - x) ^ 2 + (p.y - y) ^ 2 < 260 then return true end
					end
				end
			end
			return false
		end

		local function think(s)
			local best, target = math.huge, nil
			for _, f in ipairs(food) do
				local d = (f.x - s.x) ^ 2 + (f.y - s.y) ^ 2
				if d < best then best, target = d, f end
			end
			s.aim = math.atan2(target.y - s.y, target.x - s.x)
			-- hard bots sometimes try to cut in front of you
			if diff == 3 and not me.dead and (me.x - s.x) ^ 2 + (me.y - s.y) ^ 2 < 14000 then
				s.aim = math.atan2(me.y + math.sin(me.angle) * 50 - s.y, me.x + math.cos(me.angle) * 50 - s.x)
			end
			local reach = ({18, 28, 40})[diff]
			for _, turn in ipairs({0, 0.9, -0.9, 1.8, -1.8, 3.14}) do
				local a = s.aim + turn
				if not danger(s, s.x + math.cos(a) * reach, s.y + math.sin(a) * reach) then
					s.aim = a
					break
				end
			end
		end

		local timer = 0
		loop(function(dt)
			if me.dead then return end
			timer = timer + dt
			local thinkNow = timer > ({0.3, 0.18, 0.1})[diff]
			if thinkNow then timer = 0 end
			for _, s in ipairs(snakes) do
				if s.dead then
					s.dead = s.dead - dt
					if s.dead <= 0 then spawn(s) end
				else
					if not s.me and thinkNow then think(s) end
					if s.aim then
						local diffAngle = (s.aim - s.angle + math.pi) % (2 * math.pi) - math.pi
						s.angle = s.angle + math.clamp(diffAngle, -4.5 * dt, 4.5 * dt)
					end
					local speed = s.me and 80 or ({55, 68, 80})[diff]
					s.x = s.x + math.cos(s.angle) * speed * dt
					s.y = s.y + math.sin(s.angle) * speed * dt
					s.head.Position = UDim2.fromOffset(s.x - 7, s.y - 7)
					s.head.Rotation = math.deg(s.angle)
					local first = s.parts[1]
					if not first or (first.x - s.x) ^ 2 + (first.y - s.y) ^ 2 >= 49 then
						local part = #s.parts >= s.len and table.remove(s.parts) or {f = dot(s.x, s.y, 12, s.color)}
						part.x, part.y = s.x, s.y
						part.f.Position = UDim2.fromOffset(s.x - 6, s.y - 6)
						table.insert(s.parts, 1, part)
					end
					for _, f in ipairs(food) do
						if (f.x - s.x) ^ 2 + (f.y - s.y) ^ 2 < 121 then
							s.len = math.min(70, s.len + 1)
							addFood(f)
						end
					end
				end
			end
			for _, s in ipairs(snakes) do
				if not s.dead then
					local hit = s.x < 6 or s.y < 6 or s.x > SIZE - 6 or s.y > SIZE - 6
					for _, o in ipairs(snakes) do
						if o ~= s and not o.dead then
							for _, p in ipairs(o.parts) do
								if (p.x - s.x) ^ 2 + (p.y - s.y) ^ 2 < 110 then hit = true break end
							end
						end
						if hit then break end
					end
					if hit then
						if s.me then s.dead = 1 else kill(s) end
					end
				end
			end
			world.Position = UDim2.fromOffset(130 - me.x, 205 - me.y)
			wormBest = math.max(wormBest, me.len)
			info.Text = me.dead and ("You died! Length " .. me.len)
				or ("Length " .. me.len .. "   Best " .. wormBest .. "   (drag to steer)")
		end)
	end)
end

---------------------------------------------------------------- turf claim
local turfSettings = {diff = 2}

local function openTurf()
	ioMenu("TURF CLAIM", turfSettings, Color3.fromRGB(40, 44, 60), function()
		local W, H, C, diff = 32, 40, 8, turfSettings.diff
		local root = scrollScreen(Color3.fromRGB(24, 26, 36), 590)
		local info = label(root, "", 0, 4, 284, 22, 14)
		local board = frame(root, 14, 28, W * C, H * C, Color3.fromRGB(40, 48, 66))
		local message = label(board, "", 0, 130, W * C, 60, 20, Color3.new(1, 1, 1))
		message.ZIndex, message.TextStrokeTransparency = 6, 0

		local blank = Color3.fromRGB(40, 48, 66)
		local cells, owner, trail = {}, {}, {}
		for i = 1, W * H do
			cells[i] = frame(board, (i - 1) % W * C, math.floor((i - 1) / W) * C, C, C, blank)
		end
		local players = {}

		local function paint(i, fade)
			local color = blank
			if trail[i] then color = players[trail[i]].color:Lerp(blank, 0.55)
			elseif owner[i] then color = players[owner[i]].color end
			if fade then glide(cells[i], {BackgroundColor3 = color}, 0.35) else cells[i].BackgroundColor3 = color end
		end

		local function around(i)
			local x, list = (i - 1) % W, {}
			if x > 0 then list.Left = i - 1 end
			if x < W - 1 then list.Right = i + 1 end
			if i > W then list.Up = i - W end
			if i <= W * (H - 1) then list.Down = i + W end
			return list
		end

		local function spot(i)
			return UDim2.fromOffset((i - 1) % W * C - 1, math.floor((i - 1) / W) * C - 1)
		end

		local function spawn(id)
			local p = players[id]
			local x = ({16, 6, 25, 6, 25})[id]
			local y = ({32, 7, 7, 22, 22})[id]
			for dy = -1, 1 do
				for dx = -1, 1 do
					local i = (y + dy) * W + x + dx + 1
					owner[i], trail[i] = id, nil
					paint(i)
				end
			end
			p.at, p.dir, p.dead, p.out = y * W + x + 1, "Up", nil, 0
			p.head = frame(board, 0, 0, 10, 10, p.color:Lerp(Color3.new(), 0.4), 3)
			p.head.Position, p.head.ZIndex = spot(p.at), 4
		end

		local function die(id)
			local p = players[id]
			if p.dead then return end
			p.dead = 3
			p.head:Destroy()
			for i = 1, W * H do
				if owner[i] == id or trail[i] == id then
					if owner[i] == id then owner[i] = nil end
					if trail[i] == id then trail[i] = nil end
					paint(i, true)
				end
			end
		end

		-- claim the trail and everything it closed off
		local function capture(id)
			for i = 1, W * H do
				if trail[i] == id then trail[i], owner[i] = nil, id end
			end
			local outside, queue = {}, {}
			local function add(i)
				if not outside[i] and owner[i] ~= id then
					outside[i] = true
					table.insert(queue, i)
				end
			end
			for i = 1, W * H do
				local x = (i - 1) % W
				if x == 0 or x == W - 1 or i <= W or i > W * (H - 1) then add(i) end
			end
			local n = 1
			while queue[n] do
				for _, j in pairs(around(queue[n])) do add(j) end
				n = n + 1
			end
			for i = 1, W * H do
				if not outside[i] then owner[i] = id end
				if owner[i] == id then paint(i, true) end
			end
		end

		-- first step of the shortest safe path to a cell that matches
		local function path(id, wanted)
			local seen, queue = {[players[id].at] = true}, {}
			for d, j in pairs(around(players[id].at)) do
				if trail[j] ~= id then
					seen[j] = true
					table.insert(queue, {j, d, 1})
				end
			end
			local n = 1
			while queue[n] do
				local i, first, dist = queue[n][1], queue[n][2], queue[n][3]
				if wanted(i) then return first, dist end
				for _, j in pairs(around(i)) do
					if not seen[j] and trail[j] ~= id then
						seen[j] = true
						table.insert(queue, {j, first, dist + 1})
					end
				end
				n = n + 1
			end
		end

		local function botDir(id)
			local p = players[id]
			if diff > 1 then
				local d, dist = path(id, function(i) return trail[i] and trail[i] ~= id end)
				if d and dist <= (diff == 3 and 9 or 4) then return d end
			end
			local limit = ({6, 10, 14})[diff]
			if p.out >= limit then
				local d = path(id, function(i) return owner[i] == id end)
				if d then return d end
			end
			local options = {}
			for d, j in pairs(around(p.at)) do
				if trail[j] ~= id then
					table.insert(options, d)
					if d == p.dir then
						for _ = 1, 5 do table.insert(options, d) end
					end
				end
			end
			return options[math.random(#options + (#options == 0 and 1 or 0))] or p.dir
		end

		players[1] = {color = Color3.fromRGB(50, 130, 240)}
		local botColors = {Color3.fromRGB(230, 70, 70), Color3.fromRGB(60, 180, 90),
			Color3.fromRGB(240, 160, 40), Color3.fromRGB(160, 80, 210)}
		for i = 1, diff + 1 do players[i + 1] = {color = botColors[i]} end
		for id = 1, #players do spawn(id) end

		local want = "Up"
		controls(root, board, 360, function(d) want = d end)
		label(root, "Scroll down for New game", 0, 486, 284, 16, 11)
		button(root, "New game", 82, 540, 120, 36, RED, function() reopen(openTurf) end)

		local acc, over = 0, false
		loop(function(dt)
			if over then return end
			acc = acc + dt
			if acc < 0.14 then return end
			acc = 0
			for id, p in ipairs(players) do
				if p.dead then
					if id > 1 then
						p.dead = p.dead - 0.14
						if p.dead <= 0 then spawn(id) end
					end
				else
					p.dir = id == 1 and want or botDir(id)
					local j = around(p.at)[p.dir]
					if j then
						if trail[j] then die(trail[j]) end -- crossing a trail cuts its owner
						if not p.dead then
							p.at = j
							glide(p.head, {Position = spot(j)}, 0.14, Enum.EasingStyle.Linear)
							if owner[j] == id then
								if p.out > 0 then capture(id) end
								p.out = 0
							else
								trail[j] = id
								p.out = p.out + 1
								paint(j)
							end
						end
					end
				end
			end
			local mine = 0
			for i = 1, W * H do
				if owner[i] == 1 then mine = mine + 1 end
			end
			local percent = math.floor(mine / (W * H) * 100)
			info.Text = "You own " .. percent .. "%   (get 50% to win)"
			if players[1].dead then
				over = true
				message.Text = "You were cut off!"
			elseif percent >= 50 then
				over = true
				message.Text = "You win!"
			end
		end)
	end)
end

---------------------------------------------------------------- settings
local function openSettings()
	local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(28, 30, 38))
	label(root, "Settings", 0, 10, 284, 30, 22)

	local function choices(title, y, list, key)
		label(root, title, 0, y, 284, 22, 15)
		local buttons = {}
		local function refresh()
			for i, b in ipairs(buttons) do
				b.BackgroundColor3 = settings[key] == i and Color3.fromRGB(220, 140, 40) or Color3.fromRGB(55, 58, 72)
			end
		end
		for i, item in ipairs(list) do
			local x, row = (i - 1) % 2, math.floor((i - 1) / 2)
			buttons[i] = button(root, item[1], 16 + x * 130, y + 28 + row * 46, 122, 38, nil, function()
				settings[key] = i
				if key == "wall" then settings.drawing = nil end
				refresh()
				if applyLook then applyLook() end
			end)
		end
		refresh()
	end

	choices("Wallpaper (more in Album)", 52, {WALLS[1], WALLS[2], WALLS[3], WALLS[4]}, "wall")
	choices("Phone color", 184, BODIES, "body")

	label(root, "Phone size", 0, 320, 284, 22, 15)
	local value = label(root, settings.size .. "%", 92, 350, 100, 40, 22)
	local function resize(step)
		settings.size = math.clamp(settings.size + step, 70, 130)
		value.Text = settings.size .. "%"
		if applyLook then applyLook() end
	end
	button(root, "-", 40, 350, 50, 40, nil, function() resize(-10) end).TextSize = 24
	button(root, "+", 194, 350, 50, 40, nil, function() resize(10) end).TextSize = 24
	label(root, "The phone never grows past your screen height.", 20, 400, 244, 36, 12)
	button(root, "Security lock", 16, 450, 122, 40, Color3.fromRGB(70, 90, 160), function()
		MORE.security(root)
	end)
	button(root, "Date & time", 146, 450, 122, 40, Color3.fromRGB(60, 130, 100), function()
		content:ClearAllChildren()
		MORE.clockSettings(openSettings)
	end)
end

---------------------------------------------------------------- notes
local notes = {} -- kept until you leave the game

local function openNotes()
	local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(250, 240, 190))
	local ink = Color3.fromRGB(60, 50, 20)
	local showList, edit

	showList = function()
		root:ClearAllChildren()
		label(root, "Notes", 0, 10, 284, 30, 22, ink)
		local list = new("ScrollingFrame", {
			Position = UDim2.fromOffset(10, 50), Size = UDim2.fromOffset(264, 390),
			BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
			CanvasSize = UDim2.fromOffset(0, #notes * 50),
		}, root)
		for i, note in ipairs(notes) do
			local first = note.text:match("[^\n]+") or "Empty note"
			local b = button(list, first, 0, (i - 1) * 50, 254, 44, Color3.fromRGB(190, 150, 60), function() edit(note) end)
			b.TextTruncate = Enum.TextTruncate.AtEnd
		end
		button(root, "+ New note", 72, 452, 140, 40, Color3.fromRGB(150, 110, 30), function()
			local note = {text = ""}
			table.insert(notes, 1, note)
			edit(note)
		end)
	end

	edit = function(note)
		root:ClearAllChildren()
		button(root, "< Save", 10, 10, 80, 34, Color3.fromRGB(150, 110, 30), showList)
		button(root, "Delete", 194, 10, 80, 34, RED, function()
			table.remove(notes, table.find(notes, note))
			showList()
		end)
		local box = new("TextBox", {
			Position = UDim2.fromOffset(10, 54), Size = UDim2.fromOffset(264, 240),
			BackgroundColor3 = Color3.new(1, 1, 1), TextColor3 = ink, Text = note.text,
			PlaceholderText = "Write here...", TextSize = 16, Font = Enum.Font.Gotham,
			MultiLine = true, ClearTextOnFocus = false, TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		}, root)
		corner(box, 8)
		-- saves as you type, so closing the phone loses nothing
		box:GetPropertyChangedSignal("Text"):Connect(function()
			if #box.Text > 600 then box.Text = box.Text:sub(1, 600) return end
			note.text = box.Text
		end)
	end

	showList()
end

---------------------------------------------------------------- calculator
local function calculate(text)
	local nums, ops = {}, {}
	local i = 1
	while i <= #text do
		local number = text:match("^%-?%d*%.?%d*[eE][%+%-]?%d+", i) or text:match("^%-?%d*%.?%d*", i)
		if not tonumber(number) then return nil end
		table.insert(nums, tonumber(number))
		i = i + #number
		if i <= #text then
			local op = text:sub(i, i)
			if not op:match("[%+%-%*/]") then return nil end
			table.insert(ops, op)
			i = i + 1
		end
	end
	if #nums == 0 or #ops >= #nums then return nil end
	-- multiply and divide first
	local k = 1
	while k <= #ops do
		if ops[k] == "*" or ops[k] == "/" then
			local value = ops[k] == "*" and nums[k] * nums[k + 1] or nums[k] / nums[k + 1]
			nums[k] = value
			table.remove(nums, k + 1)
			table.remove(ops, k)
		else
			k = k + 1
		end
	end
	local total = nums[1]
	for n, op in ipairs(ops) do
		total = op == "+" and total + nums[n + 1] or total - nums[n + 1]
	end
	return total
end

local function openCalculator()
	local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(18, 18, 22))
	local entry, finished = "", false
	local display = label(root, "0", 12, 30, 260, 110, 34)
	display.TextXAlignment = Enum.TextXAlignment.Right

	local function show()
		display.Text = entry == "" and "0" or (entry:gsub("%*", "×"):gsub("/", "÷"))
		display.TextSize = #entry > 12 and 22 or 34
	end

	local function press(key)
		if key == "C" then
			entry = ""
		elseif key == "DEL" then
			entry = finished and "" or entry:sub(1, -2)
		elseif key == "=" then
			local result = calculate(entry)
			if not result or result ~= result or math.abs(result) == math.huge then
				display.Text, entry, finished = "Error", "", false
				return
			end
			entry, finished = string.format("%.10g", result), true
			show()
			return
		elseif key == "%" then
			local head, number = entry:match("^(.-)(%d*%.?%d+)$")
			if number then entry = head .. string.format("%.10g", tonumber(number) / 100) end
		elseif key:match("^[%+%-%*/]$") then
			if entry == "" or entry:match("[%+%-%*/]$") then
				if key == "-" and not entry:match("%-$") then entry = entry .. key
				elseif #entry > 1 then entry = entry:gsub("[%+%-%*/]+$", "") .. key end
			else
				entry = entry .. key
			end
		else
			if finished then entry = "" end
			local current = entry:match("[%d%.]*$")
			if key ~= "." or not current:find("%.") then
				if #entry < 24 then entry = entry .. key end
			end
		end
		finished = false
		show()
	end

	local keys = {
		{"C", "C"}, {"DEL", "⌫"}, {"%", "%"}, {"/", "÷"},
		{"7"}, {"8"}, {"9"}, {"*", "×"},
		{"4"}, {"5"}, {"6"}, {"-", "−"},
		{"1"}, {"2"}, {"3"}, {"+", "+"},
		{"0"}, {"00"}, {"."}, {"=", "="},
	}
	for i, k in ipairs(keys) do
		local x, y = (i - 1) % 4, math.floor((i - 1) / 4)
		local color = x == 3 and Color3.fromRGB(230, 140, 30) or y == 0 and Color3.fromRGB(110, 110, 120) or nil
		button(root, k[2] or k[1], 12 + x * 66, 160 + y * 66, 60, 60, color, function() press(k[1]) end).TextSize = 24
	end
end

---------------------------------------------------------------- ai helper (built-in advice, not a real AI model)
local TOPICS = {
	-- serious topics are checked first
	{words = {"suicid", "kill myself", "want to die", "self harm", "self-harm", "hurt myself", "end my life"}, replies = {
		"I'm really sorry you're feeling this way. Please tell a parent or another adult you trust right now. If you're in danger, call your local emergency number. In the Philippines you can call the NCMH crisis line at 1553."}},
	{words = {"abuse", "hitting me", "touched me", "secret from my", "meet up", "my address"}, replies = {
		"Please tell a trusted adult about this soon. You won't be in trouble for speaking up. Don't share personal details or meet anyone from online. If you're in danger, call your local emergency number."}},
	{words = {"bully", "bullied", "mean to me"}, replies = {
		"You don't deserve that. Save proof, block and report them, and tell an adult you trust."}},
	{words = {"study", "exam", "test", "homework", "school"}, replies = {
		"Try 25 minutes of focus, then a 5 minute break. Start with the hardest part.",
		"Close your notes and explain the lesson out loud. The gaps show you what to review."}},
	{words = {"friend", "fight", "argu"}, replies = {
		"Give it a little time, then talk calmly. Say how you felt and listen to their side."}},
	{words = {"sad", "lonely", "cry", "stress", "anxious", "worried", "angry"}, replies = {
		"That sounds hard. Take a few slow breaths, and talk to someone you trust about it.",
		"It's okay to feel that way. A short walk or a chat with someone close can help."}},
	{words = {"sleep", "tired"}, replies = {
		"Keep a regular bedtime and put screens away a while before sleeping."}},
	{words = {"bored", "boring"}, replies = {
		"Try a chess match, beat your maze time, or learn something new for 10 minutes."}},
	{words = {"money", "save", "robux"}, replies = {
		"Save a little first, wait a day before buying, and never trust free Robux offers."}},
	{words = {"game", "chess", "win"}, replies = {
		"In chess, control the center, develop your knights and bishops, and castle early."}},
	{words = {"hello", "hi", "hey"}, replies = {"Hi! What would you like advice about?"}},
}

local function advise(text)
	local lower = " " .. text:lower() .. " "
	for _, topic in ipairs(TOPICS) do
		for _, word in ipairs(topic.words) do
			-- short words must match whole words only
			local found
			if #word <= 3 then found = lower:find("%f[%a]" .. word .. "%f[%A]")
			else found = lower:find(word, 1, true) end
			if found then return topic.replies[math.random(#topic.replies)] end
		end
	end
	return "I only know simple advice. Try asking about school, friends, stress, sleep, boredom, money or games."
end

local function openAI()
	local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(22, 26, 44))
	label(root, "AI Helper", 0, 10, 284, 30, 22)
	label(root, "Simple built-in advice", 0, 40, 284, 18, 12, Color3.fromRGB(160, 170, 210))
	local box = new("TextBox", {
		Position = UDim2.fromOffset(10, 66), Size = UDim2.fromOffset(198, 42),
		BackgroundColor3 = Color3.new(1, 1, 1), TextColor3 = Color3.new(), Text = "",
		PlaceholderText = "What's on your mind?", TextSize = 14, Font = Enum.Font.Gotham,
		ClearTextOnFocus = false, TextWrapped = true,
	}, root)
	corner(box, 8)
	local answer = label(root, "Hi! Ask me for advice.", 16, 130, 252, 300, 17)
	answer.Font = Enum.Font.Gotham
	answer.TextYAlignment = Enum.TextYAlignment.Top
	local function ask()
		if box.Text:match("^%s*$") then return end
		answer.Text = advise(box.Text)
		box.Text = ""
	end
	button(root, "Ask", 214, 66, 60, 42, GREEN, ask)
	box.FocusLost:Connect(function(enter) if enter then ask() end end)
end

---------------------------------------------------------------- music app
-- the Sound lives outside the phone, so songs keep playing after you leave the app
local openMusic, openRhythm
do
	local SoundService = game:GetService("SoundService")
	local SONGS = { -- name, audio id
		{"It's Raining Tacos", 142376088},
		{"Crab Rave", 5410086218},
		{"Paradise Falls", 1837879082},
		{"Life in an Elevator", 1841647093},
		{"Stadium Rave", 1846368080},
		{"Collider", 1841905171},
		{"Hijacked", 1842559618},
		{"Night Vision", 1837849285},
		{"Crystal Clear", 1837848642},
		{"Cause Of Death", 1844280917},
		{"Tokyo Machine - Play", 5410085763},
		{"Moshi", 7024340270},
		{"Pegboard Nerds - Shaku", 7024332460},
		{"Stonebank - Fire", 7028985831},
		{"Nitro Fun - Easter Egg", 7024220835},
		{"Nitro Fun - Safe & Sound", 7024233823},
		{"Conro - All I Want", 7023680426},
		{"Play It Cool", 7029017448},
		{"Morning Mood", 1846088038},
		{"Clair De Lune", 1838457617},
		{"Traumerei", 1842155223},
		{"Trap The Beat", 1847869523},
		{"Night Out", 1843324953},
		{"Tokyo Drift", 1837015626},
		{"Running", 1843436418},
		{"Happy Song", 1843403987},
		{"Funky Fanfare", 1840511219},
		{"Deja Vu", 1837021402},
		{"Horror Pantomime", 1836272467},
		{"Ghostly Night", 1841592252},
		{"Classic Easter", 1836009208},
		{"A Christmas Fantasy", 1841343148},
		{"Boombox Jazz", 1842612641},
		{"Deck The Halls Funk", 1839292801},
		{"Chill Jazz", 1845341094},
		{"Sunset Chill", 9046862941},
		{"Weekend Party", 1836654266},
		{"Best Times Of My Life", 1836654318},
		{"Turntables Of Destruction", 1836654226},
	}
	MORE.songs = SONGS
	local current, paused, shuffle, repeatOne, volume = 0, false, false, false, 5
	local status = "Pick a song"
	local token = 0
	local sound
	local refresh -- redraws the app while it is open

	local function update()
		if refresh then refresh() end
	end

	local play

	local function step(dir)
		if #SONGS == 0 then return end
		local i = current + dir
		if shuffle and #SONGS > 1 then
			repeat i = math.random(#SONGS) until i ~= current
		end
		play((i - 1) % #SONGS + 1)
	end

	local function getSound()
		if sound and sound.Parent then return sound end
		sound = new("Sound", {Name = "RblxPhoneMusic", Volume = volume / 10}, SoundService)
		sound.Ended:Connect(function()
			if not repeatOne then step(1) end
		end)
		return sound
	end

	play = function(i)
		if not SONGS[i] then return end
		local s = getSound()
		token = token + 1
		local mine = token
		current, paused, status = i, false, "Loading..."
		s:Stop()
		s.SoundId = "rbxassetid://" .. SONGS[i][2]
		s.TimePosition = 0
		s.Looped = repeatOne
		s:Play()
		update()
		task.spawn(function()
			local waited = 0
			while mine == token and not s.IsLoaded and waited < 10 do
				waited = waited + task.wait(0.2)
			end
			if mine ~= token then return end
			status = s.IsLoaded and "" or "Can't load this song here. Try another."
			update()
		end)
	end

	local function toggle()
		if current == 0 then play(1) return end
		local s = getSound()
		paused = not paused
		if paused then s:Pause() else s:Resume() end
		update()
	end

	local function stop()
		token = token + 1
		if sound then sound:Stop() end
		current, paused, status = 0, false, "Pick a song"
		update()
	end

	local function clock(t)
		return string.format("%d:%02d", math.floor(t / 60), math.floor(t % 60))
	end

	local function clean(text) -- lower case, no punctuation
		return (text:lower():gsub("'", ""):gsub("[%p%s]+", " "):match("^ ?(.-) ?$"))
	end

	-- number of typos between two words (swapped letters count as one)
	local function typos(a, b)
		local before, last = nil, {}
		for j = 0, #b do last[j] = j end
		for i = 1, #a do
			local row = {[0] = i}
			for j = 1, #b do
				local cost = a:byte(i) == b:byte(j) and 0 or 1
				row[j] = math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + cost)
				if i > 1 and j > 1 and a:byte(i) == b:byte(j - 1) and a:byte(i - 1) == b:byte(j) then
					row[j] = math.min(row[j], before[j - 2] + 1)
				end
			end
			before, last = last, row
		end
		return last[#b]
	end

	-- higher score = better match, nil = no match
	local function score(song, query)
		local name = clean(song[1])
		if tostring(song[2]):find(query, 1, true) then return 100 end
		local total = 0
		local initials = ""
		for word in name:gmatch("%S+") do initials = initials .. word:sub(1, 1) end
		for part in query:gmatch("%S+") do
			local best = 0
			for word in name:gmatch("%S+") do
				if word:sub(1, #part) == part then
					best = math.max(best, 10)
				elseif #part >= 3 then
					local allowed = #part >= 6 and 2 or 1
					local wrong = math.min(typos(part, word), typos(part, word:sub(1, #part)))
					if wrong <= allowed then best = math.max(best, 6 - wrong) end
				end
			end
			if best == 0 and name:gsub(" ", ""):find(part, 1, true) then best = 5 end
			if best == 0 and #part >= 2 and initials:find(part, 1, true) then best = 4 end
			if best == 0 then return nil end -- every typed word has to match something
			total = total + best
		end
		return total
	end

	local function search(text)
		local query, found = clean(text), {}
		for i, song in ipairs(SONGS) do
			local points = query == "" and 0 or score(song, query)
			if points then table.insert(found, {i = i, points = points}) end
		end
		table.sort(found, function(a, b)
			if a.points ~= b.points then return a.points > b.points end
			return a.i < b.i
		end)
		return found
	end

	openMusic = function()
		local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(24, 18, 36))
		local accent = Color3.fromRGB(190, 80, 200)
		local grey = Color3.fromRGB(55, 50, 70)
		label(root, "Music", 0, 6, 284, 24, 20)

		local card = frame(root, 12, 34, 260, 96, Color3.fromRGB(44, 32, 64), 12)
		local title = label(card, "", 8, 6, 244, 22, 16)
		title.TextTruncate = Enum.TextTruncate.AtEnd
		local info = label(card, "", 8, 30, 244, 30, 12, Color3.fromRGB(200, 180, 220))
		local bar = frame(card, 12, 66, 236, 6, grey, 3)
		local fill = frame(bar, 0, 0, 0, 6, accent, 3)

		button(root, "|<", 12, 138, 70, 40, grey, function() step(-1) end)
		local playButton = button(root, "Play", 90, 138, 104, 40, accent, toggle)
		button(root, ">|", 202, 138, 70, 40, grey, function() step(1) end)

		local shuffleButton, repeatButton
		shuffleButton = button(root, "Shuffle", 12, 186, 72, 32, grey, function()
			shuffle = not shuffle
			update()
		end)
		repeatButton = button(root, "Repeat", 90, 186, 68, 32, grey, function()
			repeatOne = not repeatOne
			if sound then sound.Looped = repeatOne end
			update()
		end)
		shuffleButton.TextSize, repeatButton.TextSize = 13, 13
		button(root, "Stop", 164, 186, 46, 32, RED, stop).TextSize = 13

		local function setVolume(change)
			volume = math.clamp(volume + change, 0, 10)
			if sound then sound.Volume = volume / 10 end
			update()
		end
		button(root, "-", 216, 186, 26, 32, grey, function() setVolume(-1) end)
		button(root, "+", 246, 186, 26, 32, grey, function() setVolume(1) end)

		local function input(parent, x, y, w, h, text, hint)
			local box = new("TextBox", {
				Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
				BackgroundColor3 = Color3.new(1, 1, 1), TextColor3 = Color3.new(), Text = text,
				PlaceholderText = hint, TextSize = 14, Font = Enum.Font.Gotham,
				ClearTextOnFocus = false,
			}, parent)
			corner(box, 8)
			return box
		end

		local searchBox = input(root, 12, 226, 224, 32, "", "Search name or ID")
		button(root, "X", 242, 226, 30, 32, grey, function() searchBox.Text = "" end)

		local list = new("ScrollingFrame", {
			Position = UDim2.fromOffset(12, 264), Size = UDim2.fromOffset(260, 192),
			BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
			ScrollingDirection = Enum.ScrollingDirection.Y,
		}, root)
		local rows = {}
		local editor
		local drawList

		local function closeEditor()
			if editor then editor:Destroy() end
			editor = nil
		end

		local function openEditor(i)
			closeEditor()
			local song = SONGS[i]
			editor = frame(root, 0, 32, 284, 474, Color3.fromRGB(24, 18, 36))
			editor.Active, editor.ZIndex = true, 5
			local page = frame(editor, 0, 0, 284, 474)
			page.BackgroundTransparency, page.ZIndex = 1, 6
			label(page, "Edit song", 0, 12, 284, 24, 18)
			label(page, "Name", 20, 48, 244, 18, 13)
			local nameBox = input(page, 20, 70, 244, 38, song[1], "Song name")
			label(page, "Audio ID", 20, 120, 244, 18, 13)
			local idBox = input(page, 20, 142, 244, 38, tostring(song[2]), "Numbers only")
			local warning = label(page, "", 20, 186, 244, 36, 12, Color3.fromRGB(255, 130, 130))

			button(page, "Save", 20, 230, 118, 40, GREEN, function()
				local name = nameBox.Text:match("^%s*(.-)%s*$")
				local id = idBox.Text:match("^%s*(%d+)%s*$") or idBox.Text:match("^%s*rbxassetid://(%d+)%s*$")
				if name == "" then warning.Text = "Type a name first." return end
				if not id then warning.Text = "The ID must be numbers only." return end
				local changed = tonumber(id) ~= song[2]
				song[1], song[2] = name:sub(1, 60), tonumber(id)
				closeEditor()
				drawList()
				if changed and current == i then play(i) else update() end
			end)
			button(page, "Cancel", 146, 230, 118, 40, grey, closeEditor)

			local sure = false
			local remove
			remove = button(page, "Delete song", 20, 300, 244, 40, RED, function()
				if not sure then
					sure = true
					remove.Text = "Tap again to delete"
					return
				end
				table.remove(SONGS, i)
				if current == i then stop() elseif current > i then current = current - 1 end
				closeEditor()
				drawList()
				update()
			end)
			-- raise everything above the list behind it
			for _, item in ipairs(page:GetDescendants()) do
				if item:IsA("GuiObject") then item.ZIndex = 7 end
			end
		end

		drawList = function()
			list:ClearAllChildren()
			rows = {}
			local found = search(searchBox.Text)
			for n, hit in ipairs(found) do
				local i = hit.i
				local row = button(list, SONGS[i][1], 0, (n - 1) * 40, 208, 36, grey, function() play(i) end)
				row.TextSize = 14
				row.TextTruncate = Enum.TextTruncate.AtEnd
				rows[i] = row
				button(list, "Edit", (210), (n - 1) * 40, 40, 36, grey, function() openEditor(i) end).TextSize = 12
			end
			if #found == 0 then
				label(list, #SONGS == 0 and "No songs. Add one below." or "No matching songs", 0, 10, 250, 24, 13)
			end
			list.CanvasSize = UDim2.fromOffset(0, #found * 40)
		end

		searchBox:GetPropertyChangedSignal("Text"):Connect(function()
			list.CanvasPosition = Vector2.new(0, 0)
			drawList()
			update()
		end)
		drawList()

		local box = input(root, 12, 462, 190, 34, "", "Add song by audio ID")
		button(root, "Add", 208, 462, 64, 34, GREEN, function()
			local id = tonumber(box.Text:match("%d+"))
			if not id then return end
			table.insert(SONGS, {"My song " .. id, id})
			box.Text = ""
			searchBox.Text = ""
			drawList()
			play(#SONGS)
		end)

		refresh = function()
			title.Text = current == 0 and "Nothing playing" or SONGS[current][1]
			playButton.Text = (current == 0 or paused) and "Play" or "Pause"
			shuffleButton.BackgroundColor3 = shuffle and accent or grey
			repeatButton.BackgroundColor3 = repeatOne and accent or grey
			for i, row in pairs(rows) do
				row.BackgroundColor3 = i == current and accent or grey
			end
		end
		onCleanup(function() refresh = nil end)
		refresh()

		loop(function()
			local length = sound and current > 0 and sound.TimeLength or 0
			local at = length > 0 and sound.TimePosition or 0
			fill.Size = UDim2.fromOffset(length > 0 and math.floor(236 * math.min(1, at / length)) or 0, 6)
			local time = clock(at) .. " / " .. clock(length) .. "   Vol " .. volume
			info.Text = status == "" and time or status
		end)
	end

	---------------------------------------------------- beat arrows (rhythm game)
	local bpm, level, best = 120, 2, {}

	openRhythm = function()
		stop() -- the music player and the game shouldn't play over each other
		local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(20, 14, 34))
		local song, run -- run holds the round in progress
		local menu, start

		local function endRun()
			if not run then return end
			if run.connection then run.connection:Disconnect() end
			run.sound:Destroy()
			run = nil
		end
		onCleanup(endRun)

		menu = function()
			endRun()
			root:ClearAllChildren()
			label(root, "BEAT ARROWS", 0, 6, 284, 28, 22)
			label(root, "Speed of the beat (BPM)", 0, 38, 284, 18, 12)
			local value = label(root, tostring(bpm), 92, 58, 100, 34, 24)
			local function change(n)
				bpm = math.clamp(bpm + n, 60, 200)
				value.Text = tostring(bpm)
			end
			button(root, "-5", 40, 58, 50, 34, nil, function() change(-5) end)
			button(root, "+5", 194, 58, 50, 34, nil, function() change(5) end)
			local choices = {}
			local function refresh()
				for i, b in ipairs(choices) do
					b.BackgroundColor3 = level == i and Color3.fromRGB(220, 140, 40) or Color3.fromRGB(50, 50, 60)
				end
			end
			for i, name in ipairs({"Easy", "Medium", "Hard"}) do
				choices[i] = button(root, name, 14 + (i - 1) * 88, 100, 80, 34, nil, function()
					level = i
					refresh()
				end)
			end
			refresh()
			label(root, "Pick a song", 0, 142, 284, 20, 14)
			local list = new("ScrollingFrame", {
				Position = UDim2.fromOffset(12, 166), Size = UDim2.fromOffset(260, 332),
				BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
				CanvasSize = UDim2.fromOffset(0, #SONGS * 40),
			}, root)
			for i, item in ipairs(SONGS) do
				local b = button(list, item[1], 0, (i - 1) * 40, 250, 36, Color3.fromRGB(90, 55, 130), function()
					start(item)
				end)
				b.TextSize = 14
				b.TextTruncate = Enum.TextTruncate.AtEnd
			end
		end

		start = function(item)
			endRun()
			song = item
			root:ClearAllChildren()
			local info = label(root, "", 0, 2, 284, 36, 13)
			local field = frame(root, 12, 40, 260, 360, Color3.fromRGB(32, 24, 52))
			field.ClipsDescendants = true
			local judge = label(field, "Loading...", 0, 120, 260, 60, 24)
			judge.ZIndex, judge.TextStrokeTransparency = 5, 0

			local sound = new("Sound", {SoundId = "rbxassetid://" .. item[2], Volume = 0.6}, game:GetService("SoundService"))
			run = {sound = sound}
			local mine = run

			local ARROW = {"◀", "▼", "▲", "▶"}
			local COLOR = {Color3.fromRGB(190, 80, 200), Color3.fromRGB(70, 190, 240),
				Color3.fromRGB(80, 210, 100), Color3.fromRGB(235, 80, 80)}
			local LINE, TRAVEL = 310, 1.6 -- hit line, and seconds a note takes to reach it
			local notes, score, combo, hits, total, ended = {}, 0, 0, 0, 0, false
			local beat = 60 / bpm
			local gap = ({beat * 2, beat, beat / 2})[level]
			local nextAt, lane = TRAVEL, 1

			for i = 1, 4 do
				local spot = label(field, ARROW[i], (i - 1) * 65 + 6, LINE - 24, 52, 48, 30, Color3.fromRGB(120, 110, 140))
				spot.ZIndex = 2
			end

			local function say(text)
				judge.Text = text
				pop(judge)
			end

			local function press(i)
				if ended or run ~= mine then return end
				local now = sound.TimePosition
				local found, off = nil, 0.2
				for n, note in ipairs(notes) do
					local d = math.abs(note.at - now)
					if note.lane == i and d < off then found, off = n, d end
				end
				if not found then
					combo = 0
					say("Miss")
					return
				end
				notes[found].f:Destroy()
				table.remove(notes, found)
				combo, hits = combo + 1, hits + 1
				score = score + (off < 0.08 and 100 or 50) + math.min(combo, 50)
				say(off < 0.08 and "Perfect!" or "Good")
			end

			for i = 1, 4 do
				local pad = button(root, ARROW[i], 12 + (i - 1) * 66, 406, 62, 56, COLOR[i])
				pad.TextSize = 26
				pad.InputBegan:Connect(function(input) if isPress(input) then press(i) end end)
			end
			button(root, "Songs", 82, 468, 120, 32, RED, menu)
			bindKeys({[Enum.KeyCode.D] = 1, [Enum.KeyCode.F] = 2, [Enum.KeyCode.J] = 3, [Enum.KeyCode.K] = 4,
				[Enum.KeyCode.Left] = 1, [Enum.KeyCode.Down] = 2, [Enum.KeyCode.Up] = 3, [Enum.KeyCode.Right] = 4}, press)

			local function finish()
				if ended or run ~= mine then return end
				ended = true
				local accuracy = total > 0 and math.floor(hits / total * 100) or 0
				best[item[2]] = math.max(best[item[2]] or 0, score)
				say("Accuracy " .. accuracy .. "%")
				info.Text = "Score " .. score .. "   Best " .. best[item[2]]
			end
			sound.Ended:Connect(finish)

			task.spawn(function()
				local waited = 0
				while run == mine and not sound.IsLoaded and waited < 10 do
					waited = waited + task.wait(0.2)
				end
				if run ~= mine then return end
				if not sound.IsLoaded then
					ended = true
					judge.Text = "Can't load this song"
					return
				end
				judge.Text = "GO!"
				sound:Play()
				run.connection = RunService.Heartbeat:Connect(function()
					if ended then return end
					local now = sound.TimePosition
					-- notes follow the song's own clock, so they stay on the beat
					while nextAt <= now + TRAVEL and nextAt < sound.TimeLength - 0.5 do
						lane = (lane + math.random(0, 2)) % 4 + 1
						local f = label(field, ARROW[lane], (lane - 1) * 65 + 6, -60, 52, 48, 30)
						f.BackgroundTransparency, f.BackgroundColor3 = 0, COLOR[lane]
						corner(f, 10)
						f.ZIndex = 3
						table.insert(notes, {f = f, lane = lane, at = nextAt})
						total = total + 1
						nextAt = nextAt + gap
					end
					for n = #notes, 1, -1 do
						local note = notes[n]
						note.f.Position = UDim2.fromOffset((note.lane - 1) * 65 + 6, LINE - 24 - (note.at - now) / TRAVEL * LINE)
						if now - note.at > 0.2 then
							note.f:Destroy()
							table.remove(notes, n)
							combo = 0
							say("Miss")
						end
					end
					info.Text = item[1] .. "\nScore " .. score .. "   Combo " .. combo
				end)
			end)
		end

		menu()
	end
end

---------------------------------------------------------------- more games

do -- word guess
	local WORDS = {}
	for w in ([[
about above actor adult after again agent agree ahead alarm album alive allow alone along angel angle angry
apple arena argue arise armor award aware badge baker basic beach beard beast begin being below bench berry
birth black blade blame blank blast blaze blend bless blind block blood bloom board boast bonus boost booth
brain brake brand brave bread break brick bride brief bring broad brown brush build bunch burst cabin cable
camel candy cargo carry catch cause chain chair chalk champ chant charm chart chase cheap check cheek cheer
chess chest chief child chill chime choir chunk civil claim clash class clean clear clerk click cliff climb
clock close cloth cloud clown coach coast coral couch could count court cover crack craft crane crash crawl
crazy cream creek crime crisp cross crowd crown cruel crush curve cycle daily dairy dance death delay depth
diary dirty doubt dough draft drain drama dream dress drift drill drink drive eager eagle early earth eight
elbow elder empty enemy enjoy enter entry equal error event every exact exist extra faint fairy faith false
fancy fault feast fence fever fiber field fifth fifty fight final first flame flash fleet flesh float flock
flood floor flour fluid flush focus force forge forth forum found frame fresh front frost fruit fully funny
ghost giant given glass globe glory glove grace grade grain grand grant grape graph grass grave great green
greet grief grill grind groan group grove grown guard guess guest guide happy harsh haste heart heavy hello
honey honor horse hotel house human humor ideal image index inner input issue ivory jelly jewel joint judge
juice knife knock known label labor large laser later laugh layer learn lease least leave legal lemon level
light limit linen liver local lodge logic loose lower loyal lucky lunch magic major maker mango maple march
match maybe mayor medal media melon mercy merge merit metal meter might minor minus mixed model money month
moral motor mount mouse mouth movie music naked nasty nerve never newly night noble noise north novel nurse
ocean offer often olive onion opera orbit order organ other ought outer owner paint panel panic paper party
pasta patch pause peace peach pearl pedal penny phase phone photo piano piece pilot pinch pitch pizza place
plain plane plant plate plaza point polar porch pound power press price pride prime print prior prize probe
proof proud prove pulse punch pupil puppy purse queen query quest queue quick quiet quilt quite quote radar
radio rainy raise ranch range rapid ratio reach react ready realm rebel refer reign relax reply rider ridge
rifle right rigid rinse risky rival river roast robot rocky rough round route royal rugby ruler rural salad
sauce scale scare scarf scene scent scope score scout scrap sense serve seven shade shake shall shame shape
share shark sharp sheep sheet shelf shell shift shine shiny shirt shock shoot shore short shout shown sight
silly since sixth sixty skate skill skirt skull slate sleep slice slide slope small smart smell smile smoke
snack snake sneak solar solid solve sorry sound south space spare spark speak spear speed spell spend spice
spike spine spite split spoke spoon sport spray squad stack staff stage stain stair stake stamp stand stare
start state steam steel steep steer stick stiff still sting stock stone stool store storm story stove strap
straw strip stuck study stuff style sugar suite sunny super surge swamp swarm swear sweat sweep sweet swift
swing sword table taste teach teeth thank theft their theme there these thick thief thing think third those
three threw throw thumb tiger tight timer tired title toast today token tooth topic torch total touch tough
towel tower toxic trace track trade trail train trait trash treat trend trial tribe trick truck truly trunk
trust truth tulip twice twist uncle under union unite unity until upper upset urban usage usual valid value
vapor vault venue verse video villa vinyl viral virus visit vital vivid vocal voice voter wagon waist waste
watch water weary weave wedge weigh weird whale wheat wheel where which while white whole whose widen width
witch woman world worry worse worst worth would wound woven wrist write wrong yacht yield young youth zebra
]]):gmatch("%a+") do WORDS[#WORDS + 1] = w:upper() end
	MORE.words = WORDS

	-- green = right place, yellow = in the word, grey = not there
	function MORE.judge(guess, answer)
		local result, left = {}, {}
		for i = 1, 5 do
			local a = answer:sub(i, i)
			if guess:sub(i, i) == a then result[i] = 3 else left[a] = (left[a] or 0) + 1 end
		end
		for i = 1, 5 do
			local g = guess:sub(i, i)
			if not result[i] then
				if (left[g] or 0) > 0 then
					result[i], left[g] = 2, left[g] - 1
				else
					result[i] = 1
				end
			end
		end
		return result
	end

	local wins, streak = 0, 0

	function MORE.openWord()
		local root = screen(Color3.fromRGB(18, 18, 20))
		local COLORS = {Color3.fromRGB(70, 70, 76), Color3.fromRGB(190, 160, 40), Color3.fromRGB(70, 150, 70)}
		label(root, "WORD GUESS", 0, 4, 284, 24, 18)
		local info = label(root, "", 0, 28, 284, 20, 13)
		local cells, keys, state = {}, {}, {}
		for r = 1, 6 do
			cells[r] = {}
			for c = 1, 5 do
				local box = frame(root, 47 + (c - 1) * 39, 52 + (r - 1) * 39, 35, 35, Color3.fromRGB(45, 45, 50), 6)
				cells[r][c] = label(box, "", 0, 0, 35, 35, 22)
			end
		end

		local answer = WORDS[math.random(#WORDS)]
		MORE.answer = answer
		local row, typed, over = 1, "", false

		local function show()
			if over then return end
			for c = 1, 5 do cells[row][c].Text = typed:sub(c, c) end
		end

		local function press(key)
			if over then return end
			if key == "DEL" then
				typed = typed:sub(1, -2)
				info.Text = ""
			elseif key == "OK" then
				if #typed < 5 then info.Text = "Type 5 letters" return end
				if not typed:find("[AEIOUY]") then info.Text = "That isn't a word" return end
				local result = MORE.judge(typed, answer)
				for c = 1, 5 do
					local letter = typed:sub(c, c)
					cells[row][c].Parent.BackgroundColor3 = COLORS[result[c]]
					pop(cells[row][c].Parent)
					state[letter] = math.max(state[letter] or 0, result[c])
					keys[letter].BackgroundColor3 = COLORS[state[letter]]
				end
				if typed == answer then
					over, wins, streak = true, wins + 1, streak + 1
					info.Text = "You got it!  Wins " .. wins .. "  Streak " .. streak
				elseif row == 6 then
					over, streak = true, 0
					info.Text = "The word was " .. answer
				else
					row, typed = row + 1, ""
					info.Text = ""
				end
				return
			elseif #typed < 5 then
				typed = typed .. key
			end
			show()
		end

		for r, line in ipairs({"QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"}) do
			local start = ({7, 21, 48})[r]
			for i = 1, #line do
				local letter = line:sub(i, i)
				keys[letter] = button(root, letter, start + (i - 1) * 27, 292 + (r - 1) * 46, 25, 42, nil, function() press(letter) end)
			end
		end
		button(root, "OK", 7, 384, 39, 42, GREEN, function() press("OK") end).TextSize = 13
		button(root, "DEL", 238, 384, 39, 42, RED, function() press("DEL") end).TextSize = 12
		button(root, "New word", 82, 450, 120, 36, nil, function() reopen(MORE.openWord) end)

		local map = {[Enum.KeyCode.Return] = "OK", [Enum.KeyCode.Backspace] = "DEL"}
		for i = 65, 90 do map[Enum.KeyCode[string.char(i)]] = string.char(i) end
		bindKeys(map, press)
	end
end

do -- rail dash: three lane endless runner
	local best = 0

	function MORE.openDash()
		local root = screen(Color3.fromRGB(24, 26, 40))
		local info = label(root, "", 0, 4, 284, 24, 14)
		local field = frame(root, 12, 30, 260, 340, Color3.fromRGB(110, 190, 235))
		field.ClipsDescendants = true
		frame(field, 0, 70, 260, 270, Color3.fromRGB(90, 80, 72))

		-- t is how close something is: 0 = horizon, 1 = bottom of the screen
		local function place(lane, t)
			local size = 0.25 + 0.75 * t
			return 130 + (lane - 2) * 82 * size, 70 + 240 * t * t, size
		end
		for _, edge in ipairs({0.5, 1.5, 2.5, 3.5}) do
			for n = 1, 24 do
				local x, y, s = place(edge, n / 22)
				frame(field, x - 2 * s, y, math.max(1, 4 * s), 12 * s + 3, Color3.fromRGB(200, 200, 210))
			end
		end

		local runner = frame(field, 0, 0, 30, 46, Color3.fromRGB(255, 140, 40), 10)
		runner.ZIndex = 110
		local head = frame(runner, 6, -16, 18, 18, Color3.fromRGB(250, 205, 165), 9)
		head.ZIndex = 111
		frame(runner, 0, 14, 30, 6, Color3.fromRGB(40, 60, 140)).ZIndex = 111
		local message = label(field, "", 0, 110, 260, 70, 20)
		message.ZIndex, message.TextStrokeTransparency = 130, 0

		local things, lane, x, air, roll, run, coins, speed, nextRow, over

		local function restart()
			for _, o in ipairs(things or {}) do o.f:Destroy() end
			things, lane, x, air, roll = {}, 2, 130, 0, 0
			run, coins, speed, nextRow, over = 0, 0, 0.45, 0.3, false
			message.Text = ""
		end

		local LOOK = { -- width, height, lift, color
			train = {70, 80, 0, Color3.fromRGB(200, 60, 60)}, -- change lanes
			fence = {64, 22, 0, Color3.fromRGB(240, 220, 60)}, -- jump
			beam = {70, 20, 42, Color3.fromRGB(170, 90, 220)}, -- roll under
			coin = {18, 18, 10, Color3.fromRGB(255, 205, 30)},
		}
		local function add(kind, at)
			local look = LOOK[kind]
			local f = frame(field, -100, 0, 1, 1, look[4], kind == "coin" and 20 or 5)
			table.insert(things, {kind = kind, lane = at, t = 0, f = f})
		end

		local function spawnRow()
			local free = math.random(1, 3) -- this lane never gets a train
			for l = 1, 3 do
				local r = math.random()
				if l ~= free and r < 0.3 then add("train", l)
				elseif r < 0.45 then add("fence", l)
				elseif r < 0.6 then add("beam", l)
				elseif r < 0.8 then add("coin", l) end
			end
		end

		local function move(dir)
			if over then return end
			if dir == "Left" then lane = math.max(1, lane - 1)
			elseif dir == "Right" then lane = math.min(3, lane + 1)
			elseif dir == "Up" and air <= 0 then air, roll = 0.65, 0
			elseif dir == "Down" then roll, air = 0.65, 0 end
		end

		controls(root, field, 378, move)
		button(root, "Restart", 82, 466, 120, 34, RED, restart)
		restart()

		loop(function(dt)
			if over then return end
			run = run + dt
			speed = math.min(1.5, 0.45 + run * 0.012) -- faster and faster
			air, roll = math.max(0, air - dt), math.max(0, roll - dt)
			nextRow = nextRow - speed * dt
			if nextRow <= 0 then
				spawnRow()
				nextRow = 0.45 + speed * 0.18
			end

			local targetX = place(lane, 0.92)
			x = x + (targetX - x) * math.min(1, dt * 18)
			local jump = math.sin(air / 0.65 * math.pi) * 55
			local h = roll > 0 and 22 or 46
			local floor = 70 + 240 * 0.92 * 0.92
			runner.Size = UDim2.fromOffset(30, h)
			runner.Position = UDim2.fromOffset(x - 15, floor - h - jump)
			head.Position = UDim2.fromOffset(6, roll > 0 and -10 or -16)

			for i = #things, 1, -1 do
				local o = things[i]
				o.t = o.t + speed * dt
				local look = LOOK[o.kind]
				local ox, oy, s = place(o.lane, o.t)
				local w, ht = look[1] * s, look[2] * s
				o.f.Size = UDim2.fromOffset(w, ht)
				o.f.Position = UDim2.fromOffset(ox - w / 2, oy - ht - look[3] * s)
				o.f.ZIndex = math.floor(o.t * 100) + 2
				local gone = o.t > 1.12
				if o.lane == lane and o.t >= 0.88 and o.t <= 0.96 then
					if o.kind == "coin" then
						coins, gone = coins + 1, true
					elseif o.kind == "train" or (o.kind == "fence" and jump < 14) or (o.kind == "beam" and roll <= 0) then
						over = true
						message.Text = "CRASH!\nPress Restart"
					end
				end
				if gone then
					o.f:Destroy()
					table.remove(things, i)
				end
			end
			local score = math.floor(run * 10) + coins * 25
			best = math.max(best, score)
			info.Text = string.format("Score %d  Coins %d  Speed x%.1f  Best %d", score, coins, speed / 0.45, best)
		end)
	end
end

do -- star defense: shoot the alien fleet
	local best = 0

	function MORE.openStars()
		local root = screen(Color3.fromRGB(8, 8, 20))
		local info = label(root, "", 0, 4, 284, 24, 14)
		local field = frame(root, 12, 30, 260, 420, Color3.fromRGB(14, 16, 36))
		field.ClipsDescendants, field.Active = true, true
		for _ = 1, 40 do
			frame(field, math.random(0, 258), math.random(0, 418), 2, 2, Color3.fromRGB(150, 150, 190))
		end
		local ship = frame(field, 116, 388, 28, 14, Color3.fromRGB(80, 220, 120), 4)
		frame(ship, 10, -8, 8, 10, Color3.fromRGB(80, 220, 120), 3)
		local message = label(field, "", 0, 170, 260, 70, 20)
		message.ZIndex, message.TextStrokeTransparency = 5, 0

		local aliens, shots, bombs, px, dir, wave, score, lives, fire, drop, over = {}, {}, {}, 130, 1, 1, 0, 3, 0, 1, false

		local function clear(list)
			for i = #list, 1, -1 do
				list[i].f:Destroy()
				list[i] = nil
			end
		end

		local function fleet()
			clear(aliens); clear(shots); clear(bombs)
			dir = 1
			local colors = {Color3.fromRGB(235, 80, 160), Color3.fromRGB(180, 110, 255),
				Color3.fromRGB(80, 200, 255), Color3.fromRGB(255, 180, 60)}
			for row = 1, 4 do
				for col = 1, 6 do
					local f = frame(field, 0, 0, 22, 16, colors[row], 6)
					frame(f, 4, 4, 4, 5, Color3.new())
					frame(f, 14, 4, 4, 5, Color3.new())
					table.insert(aliens, {f = f, x = 14 + (col - 1) * 36, y = 16 + (row - 1) * 28})
				end
			end
		end

		local function restart()
			wave, score, lives, over, px, fire, drop = 1, 0, 3, false, 130, 0, 1
			message.Text = ""
			fleet()
		end

		local finger
		local function follow(i)
			px = math.clamp((i.Position.X - field.AbsolutePosition.X) / field.AbsoluteSize.X * 260, 14, 246)
		end
		field.InputBegan:Connect(function(i) if isPress(i) then finger = i; follow(i) end end)
		local c1 = UIS.InputChanged:Connect(function(i)
			if finger and (i == finger or i.UserInputType == Enum.UserInputType.MouseMovement) then follow(i) end
		end)
		local c2 = UIS.InputEnded:Connect(function(i) if isPress(i) then finger = nil end end)
		onCleanup(function() c1:Disconnect(); c2:Disconnect() end)

		button(root, "Restart", 82, 462, 120, 34, RED, restart)
		restart()

		loop(function(dt)
			if over then return end
			if UIS:IsKeyDown(Enum.KeyCode.A) or UIS:IsKeyDown(Enum.KeyCode.Left) then px = math.max(14, px - 200 * dt) end
			if UIS:IsKeyDown(Enum.KeyCode.D) or UIS:IsKeyDown(Enum.KeyCode.Right) then px = math.min(246, px + 200 * dt) end
			ship.Position = UDim2.fromOffset(px - 14, 388)

			-- the ship fires by itself
			fire = fire - dt
			if fire <= 0 then
				fire = 0.4
				table.insert(shots, {f = frame(field, 0, -20, 4, 10, Color3.fromRGB(255, 255, 120), 2), x = px, y = 378})
			end

			-- fewer aliens and later waves move faster
			local speed = 18 + wave * 6 + (24 - #aliens) * 2.5
			local turn = false
			for _, a in ipairs(aliens) do
				a.x = a.x + dir * speed * dt
				if (dir > 0 and a.x > 234) or (dir < 0 and a.x < 4) then turn = true end
			end
			if turn then dir = -dir end
			for _, a in ipairs(aliens) do
				if turn then a.y = a.y + 12 end
				a.f.Position = UDim2.fromOffset(a.x, a.y)
				if a.y + 16 >= 380 then over = true end
			end

			drop = drop - dt
			if drop <= 0 and #aliens > 0 then
				drop = math.max(0.35, 1.3 - wave * 0.12)
				local a = aliens[math.random(#aliens)]
				table.insert(bombs, {f = frame(field, 0, -20, 5, 9, Color3.fromRGB(255, 80, 70), 2), x = a.x + 11, y = a.y + 16})
			end

			for i = #shots, 1, -1 do
				local b = shots[i]
				b.y = b.y - 320 * dt
				b.f.Position = UDim2.fromOffset(b.x - 2, b.y)
				local used = b.y < -10
				for j = #aliens, 1, -1 do
					local a = aliens[j]
					if not used and b.x >= a.x and b.x <= a.x + 22 and b.y <= a.y + 16 and b.y + 10 >= a.y then
						a.f:Destroy()
						table.remove(aliens, j)
						score, used = score + 10 * wave, true
					end
				end
				if used then
					b.f:Destroy()
					table.remove(shots, i)
				end
			end
			for i = #bombs, 1, -1 do
				local b = bombs[i]
				b.y = b.y + (120 + wave * 15) * dt
				b.f.Position = UDim2.fromOffset(b.x - 2, b.y)
				local hit = b.y + 9 >= 384 and b.y <= 402 and math.abs(b.x - px) <= 15
				if hit then
					lives = lives - 1
					if lives <= 0 then over = true end
				end
				if hit or b.y > 420 then
					b.f:Destroy()
					table.remove(bombs, i)
				end
			end

			if #aliens == 0 and not over then
				wave = wave + 1
				fleet()
			end
			if over then message.Text = "GAME OVER\nPress Restart" end
			best = math.max(best, score)
			info.Text = string.format("Score %d  Lives %d  Wave %d  Best %d", score, math.max(0, lives), wave, best)
		end)
	end
end

do -- mine sweeper
	local settings = {diff = 1}

	function MORE.openMines()
		local root = screen(Color3.fromRGB(28, 34, 44))
		local info = label(root, "", 0, 6, 284, 24, 15)
		local total = ({10, 15, 20})[settings.diff]
		local cells, mine, open, flag = {}, {}, {}, {}
		local started, over, flagging, left = false, false, false, 81 - total
		MORE.mine = mine

		local function near(i)
			local x, y, list = (i - 1) % 9, math.floor((i - 1) / 9), {}
			for dy = -1, 1 do
				for dx = -1, 1 do
					local nx, ny = x + dx, y + dy
					if (dx ~= 0 or dy ~= 0) and nx >= 0 and nx < 9 and ny >= 0 and ny < 9 then
						table.insert(list, ny * 9 + nx + 1)
					end
				end
			end
			return list
		end

		local function status()
			local flags = 0
			for _ in pairs(flag) do flags = flags + 1 end
			info.Text = "Mines " .. total .. "   Flags " .. flags
		end

		local function place(first) -- never on or next to your first tap
			local safe = {[first] = true}
			for _, j in ipairs(near(first)) do safe[j] = true end
			local n = 0
			while n < total do
				local i = math.random(81)
				if not mine[i] and not safe[i] then mine[i], n = true, n + 1 end
			end
		end

		local function reveal(i)
			if open[i] or flag[i] then return end
			open[i], left = true, left - 1
			local count = 0
			for _, j in ipairs(near(i)) do
				if mine[j] then count = count + 1 end
			end
			cells[i].BackgroundColor3 = Color3.fromRGB(215, 215, 220)
			cells[i].Text = count > 0 and tostring(count) or ""
			cells[i].TextColor3 = Color3.fromHSV((0.62 + (count - 1) * 0.17) % 1, 0.9, 0.65)
			if count == 0 then
				for _, j in ipairs(near(i)) do reveal(j) end
			end
		end

		local function tap(i)
			if over or open[i] then return end
			if flagging then
				flag[i] = not flag[i] or nil
				cells[i].Text = flag[i] and "🚩" or ""
				status()
				return
			end
			if flag[i] then return end
			if not started then started = true; place(i) end
			if mine[i] then
				over = true
				for j in pairs(mine) do cells[j].Text = "💣" end
				cells[i].BackgroundColor3 = RED
				info.Text = "Boom! Try again"
				return
			end
			reveal(i)
			status()
			if left == 0 then
				over = true
				info.Text = "You cleared the field!"
			end
		end

		for i = 1, 81 do
			local x, y = (i - 1) % 9, math.floor((i - 1) / 9)
			cells[i] = button(root, "", 12 + x * 29, 36 + y * 29, 27, 27, Color3.fromRGB(90, 110, 150), function() tap(i) end)
			cells[i].TextSize = 16
		end
		status()
		local mode
		mode = button(root, "Tap: Dig", 62, 304, 160, 40, GREEN, function()
			flagging = not flagging
			mode.Text = flagging and "Tap: Flag 🚩" or "Tap: Dig"
			mode.BackgroundColor3 = flagging and Color3.fromRGB(220, 140, 40) or GREEN
		end)
		diffPicker(root, 354, settings)
		label(root, "Difficulty applies on New game", 0, 398, 284, 18, 11)
		button(root, "New game", 82, 428, 120, 36, RED, function() reopen(MORE.openMines) end)
	end
end

do -- memory match
	local best

	function MORE.openPairs()
		local root = screen(Color3.fromRGB(40, 28, 60))
		label(root, "MEMORY MATCH", 0, 10, 284, 28, 20)
		local info = label(root, "", 0, 42, 284, 22, 14)
		local faces = {"🍎", "🍌", "🍇", "🍓", "🚀", "⭐", "🐶", "🎲"}
		local deck = {}
		for _, f in ipairs(faces) do
			table.insert(deck, f)
			table.insert(deck, f)
		end
		for i = #deck, 2, -1 do
			local j = math.random(i)
			deck[i], deck[j] = deck[j], deck[i]
		end
		MORE.deck = deck

		local cards, done, first, busy, moves, found = {}, {}, nil, false, 0, 0
		local hidden = Color3.fromRGB(110, 80, 170)
		local function status()
			info.Text = found == 8 and ("Done in " .. moves .. " moves!  Best " .. best)
				or ("Moves " .. moves .. "   Pairs " .. found .. "/8")
		end

		for i = 1, 16 do
			local x, y = (i - 1) % 4, math.floor((i - 1) / 4)
			cards[i] = button(root, "?", 14 + x * 66, 74 + y * 76, 58, 68, hidden, function()
				if busy or done[i] or first == i then return end
				cards[i].Text, cards[i].BackgroundColor3 = deck[i], Color3.fromRGB(240, 235, 250)
				pop(cards[i])
				if not first then first = i return end
				local other = first
				first, moves = nil, moves + 1
				if deck[other] == deck[i] then
					done[other], done[i], found = true, true, found + 1
					if found == 8 then best = math.min(best or moves, moves) end
					status()
				else
					busy = true
					status()
					task.delay(0.8, function()
						for _, n in ipairs({other, i}) do
							if cards[n].Parent then cards[n].Text, cards[n].BackgroundColor3 = "?", hidden end
						end
						busy = false
					end)
				end
			end)
			cards[i].TextSize = 30
			cards[i].TextColor3 = Color3.new(1, 1, 1)
		end
		status()
		button(root, "New game", 82, 400, 120, 36, RED, function() reopen(MORE.openPairs) end)
	end
end

do -- tower stack: drop each block on the one below
	local best = 0

	function MORE.openTower()
		local root = screen(Color3.fromRGB(20, 30, 50))
		local info = label(root, "", 0, 6, 284, 24, 15)
		local field = button(root, "", 12, 36, 260, 410, Color3.fromRGB(30, 45, 75))
		field.AutoButtonColor = false
		field.ClipsDescendants = true
		local message = label(field, "", 0, 60, 260, 60, 20)
		message.ZIndex, message.TextStrokeTransparency = 5, 0

		local blocks, moving, x, width, dir, score, over = {}, nil, 0, 120, 1, 0, false
		local top = {x = 70, w = 120}

		local function color(n) return Color3.fromHSV((n * 0.07) % 1, 0.65, 0.95) end

		local function newBlock()
			x, dir = 0, 1
			moving = frame(field, 0, 0, width, 22, color(score + 1), 3)
		end

		local function layout()
			-- keep the top of the tower in view
			local lift = math.max(0, #blocks - 11) * 24
			for i, b in ipairs(blocks) do
				b.f.Position = UDim2.fromOffset(b.x, 386 - (i - 1) * 24 + lift)
			end
			moving.Position = UDim2.fromOffset(x, 386 - #blocks * 24 + lift)
		end

		local function restart()
			for _, b in ipairs(blocks) do b.f:Destroy() end
			if moving then moving:Destroy() end
			blocks, width, score, over, top = {}, 120, 0, false, {x = 70, w = 120}
			table.insert(blocks, {f = frame(field, 70, 0, 120, 22, color(0), 3), x = 70})
			message.Text = "Tap to drop"
			newBlock()
			layout()
		end

		local function drop()
			if over then return end
			local left = math.max(x, top.x)
			local right = math.min(x + width, top.x + top.w)
			if math.abs(x - top.x) <= 4 then left, right = top.x, top.x + width end -- perfect drop
			moving:Destroy()
			moving = nil
			if right <= left then
				over = true
				message.Text = "Missed! Press Restart"
				return
			end
			width, score = right - left, score + 1
			best = math.max(best, score)
			top = {x = left, w = width}
			table.insert(blocks, {f = frame(field, left, 0, width, 22, color(score), 3), x = left})
			message.Text = ""
			newBlock()
			layout()
		end

		field.InputBegan:Connect(function(i) if isPress(i) then drop() end end)
		bindKeys({[Enum.KeyCode.Space] = true}, drop)
		button(root, "Restart", 82, 458, 120, 34, RED, restart)
		restart()

		loop(function(dt)
			info.Text = "Height " .. score .. "   Best " .. best
			if over then return end
			x = x + dir * math.min(280, 110 + score * 6) * dt
			if x > 260 - width then x, dir = 260 - width, -1 elseif x < 0 then x, dir = 0, 1 end
			layout()
		end)
	end
end

---------------------------------------------------------------- drawing + album
do
	local W, H = 40, 71 -- same shape as the phone screen
	local CELL = 5
	local PALETTE = {
		{0, 0, 0}, {255, 255, 255}, {130, 130, 140}, {225, 50, 50}, {245, 140, 30}, {250, 215, 40},
		{70, 185, 70}, {30, 150, 150}, {60, 130, 240}, {100, 70, 200}, {240, 110, 180}, {140, 90, 55},
	}
	local SHAPES_ = {"Round", "Square", "Diamond"}
	local saved = {} -- {name, cells}; kept until you leave the game
	local work = {cells = {}, source = nil, color = 1, size = 2, shape = 1, eraser = false}
	local made = 0
	MORE.saved, MORE.work = saved, work

	local function rgb(n) return Color3.fromRGB(table.unpack(PALETTE[n])) end
	local function copy(cells)
		local out = {}
		for k, v in pairs(cells) do out[k] = v end
		return out
	end

	-- draws a picture at any size, joining same-colored cells so it uses fewer frames
	local function picture(parent, x, y, w, h, cells)
		local holder = frame(parent, x, y, w, h, Color3.new(1, 1, 1))
		holder.ClipsDescendants = true
		for row = 0, H - 1 do
			local col = 0
			while col < W do
				local c = cells[row * W + col + 1]
				local last = col + 1
				while last < W and cells[row * W + last + 1] == c do last = last + 1 end
				if c then
					local f = frame(holder, 0, 0, 0, 0, rgb(c))
					f.Position = UDim2.fromScale(col / W, row / H)
					f.Size = UDim2.new((last - col) / W, 1, 1 / H, 1)
				end
				col = last
			end
		end
		return holder
	end
	MORE.picture = picture

	local function nameBox(parent, x, y, w, item)
		local box = new("TextBox", {
			Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 28),
			BackgroundColor3 = Color3.new(1, 1, 1), TextColor3 = Color3.new(), Text = item.name,
			TextSize = 13, Font = Enum.Font.Gotham, ClearTextOnFocus = false,
		}, parent)
		corner(box, 6)
		box.FocusLost:Connect(function()
			local name = box.Text:match("^%s*(.-)%s*$")
			if name ~= "" then item.name = name:sub(1, 30) end
			box.Text = item.name
		end)
	end

	function MORE.openDraw()
		local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(30, 32, 40))
		local painting, showGallery

		painting = function()
			root:ClearAllChildren()
			local title = label(root, "", 0, 4, 284, 24, 13)
			local board = frame(root, 8, 32, W * CELL, H * CELL, Color3.new(1, 1, 1))
			board.Active = true
			local pixels = {}
			for i = 1, W * H do
				local f = frame(board, (i - 1) % W * CELL, math.floor((i - 1) / W) * CELL, CELL, CELL, Color3.new(1, 1, 1))
				f.BackgroundTransparency = 1
				pixels[i] = f
			end
			local function set(i, c)
				work.cells[i] = c
				pixels[i].BackgroundTransparency = c and 0 or 1
				if c then pixels[i].BackgroundColor3 = rgb(c) end
			end
			for i, c in pairs(work.cells) do set(i, c) end
			local function status()
				title.Text = work.source and ("Editing: " .. work.source.name) or "New canvas"
			end
			status()

			local function stamp(cx, cy)
				local half = (work.size - 1) / 2
				local color = (not work.eraser) and work.color or nil
				for y = math.floor(cy - half), math.ceil(cy + half) do
					for x = math.floor(cx - half), math.ceil(cx + half) do
						local dx, dy = math.abs(x - cx), math.abs(y - cy)
						local inside = dx <= half + 0.25 and dy <= half + 0.25
						if work.shape == 1 then inside = dx * dx + dy * dy <= (half + 0.35) ^ 2
						elseif work.shape == 3 then inside = dx + dy <= half + 0.25 end
						if inside and x >= 0 and x < W and y >= 0 and y < H then set(y * W + x + 1, color) end
					end
				end
			end

			local drawing, lx, ly
			local function point(i)
				local x = math.floor((i.Position.X - board.AbsolutePosition.X) / board.AbsoluteSize.X * W)
				local y = math.floor((i.Position.Y - board.AbsolutePosition.Y) / board.AbsoluteSize.Y * H)
				return math.clamp(x, 0, W - 1), math.clamp(y, 0, H - 1)
			end
			local function moveTo(i)
				local x, y = point(i)
				if x == lx and y == ly then return end
				-- fill the gap so fast strokes stay solid
				local steps = math.max(math.abs(x - lx), math.abs(y - ly))
				for n = 1, steps do
					stamp(math.floor(lx + (x - lx) * n / steps + 0.5), math.floor(ly + (y - ly) * n / steps + 0.5))
				end
				lx, ly = x, y
			end
			board.InputBegan:Connect(function(i)
				if isPress(i) then
					drawing = i
					lx, ly = point(i)
					stamp(lx, ly)
				end
			end)
			local c1 = UIS.InputChanged:Connect(function(i)
				if drawing and board.Parent and (i == drawing or i.UserInputType == Enum.UserInputType.MouseMovement) then moveTo(i) end
			end)
			local c2 = UIS.InputEnded:Connect(function(i) if isPress(i) then drawing = nil end end)
			onCleanup(function() c1:Disconnect(); c2:Disconnect() end)

			-- tools down the right side
			local brush, eraser, shape, sizeText, chosen
			local swatches = {}
			local function refresh()
				brush.BackgroundColor3 = work.eraser and Color3.fromRGB(55, 58, 72) or Color3.fromRGB(220, 140, 40)
				eraser.BackgroundColor3 = work.eraser and Color3.fromRGB(220, 140, 40) or Color3.fromRGB(55, 58, 72)
				shape.Text = SHAPES_[work.shape]
				sizeText.Text = tostring(work.size)
				for n, b in ipairs(swatches) do b.Text = (n == work.color and not work.eraser) and "*" or "" end
			end
			brush = button(root, "Brush", 214, 32, 62, 30, nil, function() work.eraser = false; refresh() end)
			eraser = button(root, "Eraser", 214, 66, 62, 30, nil, function() work.eraser = true; refresh() end)
			shape = button(root, "", 214, 100, 62, 30, nil, function() work.shape = work.shape % 3 + 1; refresh() end)
			brush.TextSize, eraser.TextSize, shape.TextSize = 13, 13, 13
			button(root, "-", 214, 134, 22, 28, nil, function() work.size = math.max(1, work.size - 1); refresh() end)
			sizeText = label(root, "", 236, 134, 18, 28, 14)
			button(root, "+", 254, 134, 22, 28, nil, function() work.size = math.min(9, work.size + 1); refresh() end)
			for n = 1, #PALETTE do
				local b = button(root, "", 214 + (n - 1) % 2 * 33, 168 + math.floor((n - 1) / 2) * 33, 29, 29, rgb(n), function()
					work.color, work.eraser = n, false
					refresh()
				end)
				b.TextColor3 = n == 2 and Color3.new() or Color3.new(1, 1, 1)
				swatches[n] = b
			end
			refresh()

			local sure = false
			local clearButton
			clearButton = button(root, "Clear", 8, 396, 130, 34, RED, function()
				if not sure then
					sure = true
					clearButton.Text = "Tap again"
					return
				end
				sure, clearButton.Text = false, "Clear"
				for i = 1, W * H do
					if work.cells[i] then set(i, nil) end
				end
			end)
			button(root, "Save", 146, 396, 130, 34, GREEN, function()
				if work.source then
					work.source.cells = copy(work.cells)
				else
					made = made + 1
					work.source = {name = "Canvas " .. made, cells = copy(work.cells)}
					table.insert(saved, work.source)
				end
				status()
				title.Text = "Saved " .. work.source.name
			end)
			button(root, "My canvases", 8, 438, 268, 34, Color3.fromRGB(60, 110, 160), function() showGallery() end)
		end

		local function edit(item)
			work.source = item
			work.cells = item and copy(item.cells) or {}
			painting()
		end

		showGallery = function()
			root:ClearAllChildren()
			label(root, "My canvases", 0, 6, 284, 26, 18)
			button(root, "Back", 8, 6, 54, 28, nil, painting)
			button(root, "+ New canvas", 72, 40, 140, 34, GREEN, function() edit(nil) end)
			local list = new("ScrollingFrame", {
				Position = UDim2.fromOffset(8, 82), Size = UDim2.fromOffset(268, 418),
				BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
				CanvasSize = UDim2.fromOffset(0, #saved * 104),
			}, root)
			if #saved == 0 then label(list, "Nothing saved yet", 0, 10, 260, 24, 14) end
			for n, item in ipairs(saved) do
				local y = (n - 1) * 104
				picture(list, 0, y, 54, 96, item.cells)
				nameBox(list, 62, y + 8, 196, item)
				button(list, "Edit", 62, y + 48, 94, 34, Color3.fromRGB(60, 110, 160), function() edit(item) end)
				local sure = false
				local remove
				remove = button(list, "Delete", 164, y + 48, 94, 34, RED, function()
					if not sure then
						sure = true
						remove.Text = "Sure?"
						return
					end
					table.remove(saved, table.find(saved, item))
					if work.source == item then work.source = nil end
					showGallery()
				end)
			end
		end

		painting()
	end

	function MORE.openAlbum()
		local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(24, 26, 34))
		local drawings, presets

		local function top(active)
			root:ClearAllChildren()
			local on, off = Color3.fromRGB(220, 140, 40), Color3.fromRGB(55, 58, 72)
			button(root, "My drawings", 8, 8, 130, 34, active == 1 and on or off, function() drawings() end)
			button(root, "Presets", 146, 8, 130, 34, active == 2 and on or off, function() presets() end)
			return new("ScrollingFrame", {
				Position = UDim2.fromOffset(8, 50), Size = UDim2.fromOffset(268, 450),
				BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
				CanvasSize = UDim2.fromOffset(0, 0),
			}, root)
		end

		local function preview(item)
			root:ClearAllChildren()
			label(root, item.name, 0, 6, 284, 24, 16)
			picture(root, 37, 34, 210, 373, item.cells)
			local use
			use = button(root, "Set as wallpaper", 37, 416, 210, 40, GREEN, function()
				settings.drawing = copy(item.cells)
				use.Text = "Wallpaper set ✓"
			end)
			button(root, "Back", 82, 462, 120, 34, nil, function() drawings() end)
		end

		drawings = function()
			local list = top(1)
			if #saved == 0 then label(list, "Save something in the Draw app first", 0, 20, 260, 40, 14) end
			for n, item in ipairs(saved) do
				local x, y = (n - 1) % 2 * 134, math.floor((n - 1) / 2) * 254
				picture(list, x + 2, y, 124, 220, item.cells)
				button(list, item.name, x + 2, y + 222, 124, 28, nil, function() preview(item) end).TextSize = 12
			end
			list.CanvasSize = UDim2.fromOffset(0, math.ceil(#saved / 2) * 254)
		end

		presets = function()
			local list = top(2)
			for n, theme in ipairs(WALLS) do
				local x, y = (n - 1) % 2 * 134, math.floor((n - 1) / 2) * 110
				local active = not settings.drawing and settings.wall == n
				local b = button(list, theme[1] .. (active and " ✓" or ""), x + 2, y, 124, 100, Color3.new(1, 1, 1), function()
					settings.wall, settings.drawing = n, nil
					presets()
				end)
				new("UIGradient", {Rotation = 90, Color = ColorSequence.new(
					Color3.fromRGB(table.unpack(theme[3])), Color3.fromRGB(table.unpack(theme[4])))}, b)
				b.TextStrokeTransparency = 0
			end
			list.CanvasSize = UDim2.fromOffset(0, math.ceil(#WALLS / 2) * 110)
		end

		drawings()
	end
end

do -- block world: a small 3D world to mine and build in
	local N, TOP = 20, 12 -- ground size and height limit
	local TYPES = { -- name, color
		{"Grass", Color3.fromRGB(134, 96, 67)}, {"Dirt", Color3.fromRGB(134, 96, 67)},
		{"Stone", Color3.fromRGB(128, 128, 132)}, {"Wood", Color3.fromRGB(105, 78, 46)},
		{"Leaf", Color3.fromRGB(52, 120, 50)}, {"Sand", Color3.fromRGB(222, 205, 140)},
		{"Brick", Color3.fromRGB(165, 75, 62)}, {"Snow", Color3.fromRGB(240, 244, 250)},
	}
	local world, player -- kept until you leave the game

	local function key(x, y, z) return (y * N + z) * N + x end

	local function get(x, y, z)
		if x < 0 or x >= N or z < 0 or z >= N or y < 0 or y >= TOP then return nil end
		return world[key(x, y, z)]
	end

	local function solid(x, y, z) -- the world's edges are walls you can't walk through
		if x < 0 or x >= N or z < 0 or z >= N or y < 0 then return true end
		return get(x, y, z) ~= nil
	end

	local function generate()
		world = {}
		local seed = math.random() * 100
		for x = 0, N - 1 do
			for z = 0, N - 1 do
				local h = math.clamp(math.floor(3 + math.noise(x / 9 + seed, z / 9 + seed) * 4), 2, 5)
				for y = 0, h - 1 do
					world[key(x, y, z)] = (y == h - 1 and 1) or (y >= h - 2 and 2) or 3
				end
			end
		end
		for _ = 1, 6 do -- trees, away from the middle where you start
			local x, z = math.random(2, N - 3), math.random(2, N - 3)
			if math.abs(x - 10) > 2 or math.abs(z - 10) > 2 then
				local y = 0
				while get(x, y, z) do y = y + 1 end
				for dx = -1, 1 do
					for dz = -1, 1 do
						for dy = 2, 3 do world[key(x + dx, y + dy, z + dz)] = 5 end
					end
				end
				world[key(x, y + 4, z)] = 5
				for dy = 0, 2 do world[key(x, y + dy, z)] = 4 end
			end
		end
		local y = TOP - 1
		while y > 0 and not get(10, y - 1, 10) do y = y - 1 end
		player = {x = 10.5, y = y, z = 10.5, vy = 0, yaw = 0, pitch = -0.35}
	end

	-- is the player's body inside a block at this spot?
	local function blocked(x, y, z)
		for bx = math.floor(x - 0.3), math.floor(x + 0.3) do
			for by = math.floor(y), math.floor(y + 1.7) do
				for bz = math.floor(z - 0.3), math.floor(z + 0.3) do
					if solid(bx, by, bz) then return true end
				end
			end
		end
		return false
	end

	-- walk along a ray one block face at a time; returns the block hit and the empty cell before it
	local function raycast(ox, oy, oz, dx, dy, dz, reach)
		local x, y, z = math.floor(ox), math.floor(oy), math.floor(oz)
		local function setup(o, d, cell)
			if d > 0 then return 1, (cell + 1 - o) / d, 1 / d end
			if d < 0 then return -1, (o - cell) / -d, -1 / d end
			return 0, math.huge, math.huge
		end
		local sx, tx, ux = setup(ox, dx, x)
		local sy, ty, uy = setup(oy, dy, y)
		local sz, tz, uz = setup(oz, dz, z)
		while true do
			local px, py, pz, t = x, y, z, nil
			if tx <= ty and tx <= tz then x, t, tx = x + sx, tx, tx + ux
			elseif ty <= tz then y, t, ty = y + sy, ty, ty + uy
			else z, t, tz = z + sz, tz, tz + uz end
			if t > reach then return nil end
			if get(x, y, z) then return {x, y, z}, {px, py, pz} end
		end
	end

	function MORE.openBlocks()
		local root = screen(Color3.fromRGB(24, 26, 34))
		if not world then generate() end
		local placing, chosen = false, 1

		local view = new("ViewportFrame", {
			Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(284, 320),
			BackgroundColor3 = Color3.fromRGB(135, 200, 245), BorderSizePixel = 0,
			Ambient = Color3.fromRGB(150, 150, 160), LightColor = Color3.fromRGB(255, 250, 235),
			LightDirection = Vector3.new(-0.4, -1, -0.6),
		}, root)
		local camera = new("Camera", {FieldOfView = 70}, view)
		view.CurrentCamera = camera

		local parts = {}
		local function part(size, position, color)
			return new("Part", {Anchored = true, Size = size, Position = position, Color = color,
				TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth}, view)
		end

		-- only blocks that touch air get drawn, which keeps it fast on phones
		local function refresh(x, y, z)
			if x < 0 or x >= N or z < 0 or z >= N or y < 0 or y >= TOP then return end
			local k = key(x, y, z)
			if parts[k] then
				for _, p in ipairs(parts[k]) do p:Destroy() end
				parts[k] = nil
			end
			local kind = world[k]
			if not kind then return end
			if get(x + 1, y, z) and get(x - 1, y, z) and get(x, y + 1, z) and get(x, y, z + 1)
				and get(x, y, z - 1) and (y == 0 or get(x, y - 1, z)) then return end
			-- alternate the shade so neighboring blocks can be told apart
			local shade = (x + y + z) % 2 == 0 and 0 or 0.09
			local color = TYPES[kind][2]:Lerp(Color3.new(), shade)
			parts[k] = {part(Vector3.new(1, 1, 1), Vector3.new(x + 0.5, y + 0.5, z + 0.5), color)}
			if kind == 1 then -- green top on grass
				table.insert(parts[k], part(Vector3.new(1.02, 0.22, 1.02), Vector3.new(x + 0.5, y + 0.9, z + 0.5),
					Color3.fromRGB(95, 170, 65):Lerp(Color3.new(), shade)))
			end
		end

		local function drawAll()
			for y = 0, TOP - 1 do
				for z = 0, N - 1 do
					for x = 0, N - 1 do refresh(x, y, z) end
				end
			end
		end

		local function look()
			local cp = math.cos(player.pitch)
			return Vector3.new(-math.sin(player.yaw) * cp, math.sin(player.pitch), -math.cos(player.yaw) * cp)
		end

		local function aim()
			local eye = Vector3.new(player.x, player.y + 1.5, player.z)
			camera.CFrame = CFrame.lookAt(eye, eye + look())
		end

		local info

		-- sx, sy: where you tapped, from -1 to 1 across the view
		local function use(sx, sy)
			local f = look()
			local right = Vector3.new(math.cos(player.yaw), 0, -math.sin(player.yaw))
			local up = right:Cross(f)
			local tan = math.tan(math.rad(35))
			local d = (f + right * (sx * tan * 284 / 320) + up * (sy * tan)).Unit
			local hit, empty = raycast(player.x, player.y + 1.5, player.z, d.X, d.Y, d.Z, 6)
			if not hit then info.Text = "Too far away" return end
			local x, y, z
			if placing then
				x, y, z = empty[1], empty[2], empty[3]
				if x < 0 or x >= N or z < 0 or z >= N or y < 0 or y >= TOP then info.Text = "Edge of the world" return end
				world[key(x, y, z)] = chosen
				if blocked(player.x, player.y, player.z) then -- not on top of yourself
					world[key(x, y, z)] = nil
					info.Text = "You're standing there"
					return
				end
			else
				x, y, z = hit[1], hit[2], hit[3]
				if y == 0 then info.Text = "Bottom layer can't be broken" return end
				world[key(x, y, z)] = nil
			end
			info.Text = ""
			refresh(x, y, z)
			refresh(x + 1, y, z); refresh(x - 1, y, z)
			refresh(x, y + 1, z); refresh(x, y - 1, z)
			refresh(x, y, z + 1); refresh(x, y, z - 1)
		end

		-- drag the view to look around, tap a block to break or place
		local pad = button(view, "", 0, 0, 284, 320)
		pad.BackgroundTransparency, pad.AutoButtonColor = 1, false
		local finger, last, moved
		pad.InputBegan:Connect(function(i)
			if isPress(i) and not finger then finger, last, moved = i, i.Position, 0 end
		end)
		info = label(view, "Drag to look, tap a block", 0, 6, 284, 18, 12)
		info.TextStrokeTransparency = 0.3

		local held = {} -- direction -> the input holding it
		local c1 = UIS.InputChanged:Connect(function(i)
			if not finger or not (i == finger or i.UserInputType == Enum.UserInputType.MouseMovement) then return end
			local dx, dy = i.Position.X - last.X, i.Position.Y - last.Y
			last, moved = i.Position, moved + math.abs(dx) + math.abs(dy)
			player.yaw = player.yaw - dx * 0.011
			player.pitch = math.clamp(player.pitch - dy * 0.011, -1.45, 1.45)
		end)
		local c2 = UIS.InputEnded:Connect(function(i)
			if not isPress(i) then return end
			for dir, input in pairs(held) do
				if input == i then held[dir] = nil end
			end
			if finger and (i == finger or i.UserInputType == Enum.UserInputType.MouseButton1) then
				finger = nil
				if moved < 8 then
					local sx = (i.Position.X - view.AbsolutePosition.X) / view.AbsoluteSize.X * 2 - 1
					local sy = 1 - (i.Position.Y - view.AbsolutePosition.Y) / view.AbsoluteSize.Y * 2
					if math.abs(sx) <= 1 and math.abs(sy) <= 1 then use(sx, sy) end
				end
			end
		end)
		onCleanup(function() c1:Disconnect(); c2:Disconnect() end)

		local KEYS = {[Enum.KeyCode.W] = "forward", [Enum.KeyCode.S] = "back", [Enum.KeyCode.A] = "left",
			[Enum.KeyCode.D] = "right", [Enum.KeyCode.Space] = "jump"}
		CAS:BindActionAtPriority("PhoneKeys", function(_, state, input)
			held[KEYS[input.KeyCode]] = state == Enum.UserInputState.Begin and "key" or nil
			return Enum.ContextActionResult.Sink
		end, false, 3000, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Space)
		onCleanup(function() CAS:UnbindAction("PhoneKeys") end)

		local function hold(text, x, y, w, dir)
			local b = button(root, text, x, y, w, 38, nil)
			b.InputBegan:Connect(function(i) if isPress(i) then held[dir] = i end end)
			return b
		end
		hold("▲", 52, 372, 42, "forward")
		hold("◀", 8, 414, 42, "left")
		hold("▼", 52, 414, 42, "back")
		hold("▶", 96, 414, 42, "right")
		hold("Jump", 150, 414, 126, "jump")

		local hotbar = {}
		local mode
		local function choose()
			mode.Text = placing and ("Place " .. TYPES[chosen][1]) or "Break"
			mode.BackgroundColor3 = placing and GREEN or RED
			for i, b in ipairs(hotbar) do b.Text = (placing and chosen == i) and "*" or "" end
		end
		for i, kind in ipairs(TYPES) do
			hotbar[i] = button(root, "", 6 + (i - 1) * 34, 328, 32, 32,
				i == 1 and Color3.fromRGB(95, 170, 65) or kind[2], function()
					placing, chosen = true, i
					choose()
				end)
			hotbar[i].TextStrokeTransparency = 0
		end
		mode = button(root, "", 150, 372, 126, 38, RED, function()
			placing = not placing
			choose()
		end)
		mode.TextSize = 14
		choose()

		local sure = false
		local fresh
		fresh = button(root, "New world", 82, 466, 120, 32, nil, function()
			if not sure then
				sure = true
				fresh.Text = "Tap again"
				return
			end
			world = nil
			reopen(MORE.openBlocks)
		end)
		fresh.TextSize = 13

		drawAll()
		aim()

		loop(function(dt)
			local forward = (held.forward and 1 or 0) - (held.back and 1 or 0)
			local side = (held.right and 1 or 0) - (held.left and 1 or 0)
			local speed = 4 * dt
			local sin, cos = math.sin(player.yaw), math.cos(player.yaw)
			local nx = player.x + (-sin * forward + cos * side) * speed
			local nz = player.z + (-cos * forward - sin * side) * speed
			if not blocked(nx, player.y, player.z) then player.x = nx end
			if not blocked(player.x, player.y, nz) then player.z = nz end

			player.vy = math.max(-15, player.vy - 20 * dt)
			local ny = player.y + player.vy * dt
			if blocked(player.x, ny, player.z) then
				if player.vy < 0 then
					player.y, player.vy = math.floor(player.y + 0.001), 0 -- land on the block
					if held.jump then player.vy = 7 end
				else
					player.vy = 0
				end
			else
				player.y = ny
			end
			aim()
		end)
	end

	MORE.blockTest = {get = get, blocked = blocked, player = function() return player end}
end

---------------------------------------------------------------- articles app
do
	local dark = false

	local source = [==[
Topic: {
Topic_Color: "#2F80FF"
Title: "Welcome"
Description: "Start here"
Topic: "\HHello!\nTap §R+§r to add a topic.\nTap §R...§r to edit every topic at once.\nUse the top left button for §Pdark mode§r."
}

Topic: {
Topic_Color: "#AA0000"
Title: "Roblox Fun Facts"
Description: "Did you know?"
Topic: "\hLaunch\nRoblox officially launched in §B2006§r.\n\hTix\nA second currency called §OTickets§r was removed in 2016.\n\hLuau\nRoblox's scripting language grew out of §9Lua 5.1§r."
}

Topic: {
Topic_Color: "#34C759"
Title: "Text Codes"
Description: "Style your articles"
Topic: "\bBold\r, \iitalic\r, \b\iboth\r.\n§4Dark red§r, §Ggreen§r, §Bblue§r.\n\hSmall heading\nBackslash: \\ Section sign: §§"
}

Topic: {
Topic_Color: "#AF52DE"
Title: "Phone Ideas"
Description: "What could come next"
Topic: "1. A photo frame for your captures.\n2. A to-do list with checkboxes.\n3. A stopwatch."
}

Topic: {
Topic_Color: "#FF9500"
Title: "New: 10 Apps"
Description: "Latest update"
Topic: "\HBig update!\nStopwatch, To-Do, Tic Tac, Dice, RPS, Reaction, Guess, Lights, Memory and Tapper are on your home screen."
}

Topic: {
Topic_Color: "#2F6F8F"
Title: "Story: The Last Percent"
Description: "A long story about a phone at 1%"
Topic: "\HThe Last Percent\n\hChapter 1: Found\nPip was a small phone with a cracked corner and a very good memory. One evening its owner, Mara, set it down on a park bench, got up to chase her runaway kite, and did not come back before dark.\n\nThe screen woke once. §R7%§r.\n\nPip knew the rules. A bright screen used power. Searching for signal used power. Worrying, as far as Pip could tell, used the most power of all. So it dimmed itself, closed every app, and thought.\n\n\hChapter 2: The Robot\nAt nine o'clock a park cleaning robot rolled up, humming to itself. It was old and square, and one of its brushes turned more slowly than the other.\n\nPip lit its screen and showed a single line: Can you help me get home?\n\nThe robot read it twice. It had been asked to pick up cans, wrappers and one very large sock, but never to carry someone home. It decided it liked the new job.\n\n\hChapter 3: The Map\nPip had no map, but it had photos. There was a red door, a bakery with a yellow sign, and a dog asleep beside a blue mailbox. Pip showed them one at a time, going dark between each to save power.\n\nThe robot knew the bakery. It swept that street on Tuesdays.\n\nThey set off past the fountain and over the little bridge. It started to rain, so the robot held a lost umbrella over its passenger with its one good arm. §O3%§r.\n\n\hChapter 4: The Wrong Door\nThere were four red doors on Mara's street. At the first, nobody answered. At the second, a cat looked at them through the window and offered no help. §42%§r.\n\nPip thought about its photos again. Near the red door, in the corner of one picture, was a paper star taped to a window. The robot turned slowly until its lamp found it.\n\n\hChapter 5: The Last Percent\n§41%§r.\n\nPip had enough power for one thing. It could keep its screen on a little longer, or it could ring.\n\nIt rang.\n\nUpstairs a light came on. Feet thumped down the stairs, the red door opened, and there was Mara in her socks, holding a torn kite. Pip saw her face for half a second, and then everything went black.\n\n\hAfterwards\nWhen Pip woke, it was warm and plugged in. §G100%§r. There was a new photo in its memory: Mara, grinning, beside a square robot wearing a paper star.\n\n\iThe end."
}
]==]

	local COLORS = {
		["0"]="#000000", ["1"]="#0000AA", ["2"]="#00AA00", ["3"]="#00AAAA",
		["4"]="#AA0000", ["5"]="#AA00AA", ["6"]="#FFAA00", ["7"]="#AAAAAA",
		["8"]="#555555", ["9"]="#5555FF", a="#55FF55", b="#55FFFF",
		c="#FF5555", d="#FF55FF", e="#FFFF55", f="#FFFFFF",
		-- capital letters
		R="#FF3B30", G="#34C759", B="#2F80FF", Y="#FFE14D", O="#FF9500",
		P="#AF52DE", M="#FF6FB5", C="#32D5E6", W="#FFFFFF", K="#000000",
	}

	local function escapeRich(s)
		return (s:gsub("[&<>\"']", {["&"]="&amp;", ["<"]="&lt;", [">"]="&gt;",
			['"']="&quot;", ["'"]="&apos;"}))
	end

	-- turns the custom codes into Roblox RichText (and a plain copy for searching)
	local function format(raw)
		local rich, plain, run = {}, {}, {}
		local color, bold, italic, size

		local function flush()
			if #run == 0 then return end
			local text = table.concat(run)
			run = {}
			table.insert(plain, text)
			local out = escapeRich(text)
			if bold then out = "<b>" .. out .. "</b>" end
			if italic then out = "<i>" .. out .. "</i>" end
			if size then out = '<font size="' .. size .. '"><b>' .. out .. "</b></font>" end
			if color then out = '<font color="' .. color .. '">' .. out .. "</font>" end
			table.insert(rich, out)
		end

		local function newline()
			flush()
			size = nil -- headings last until the end of the line
			table.insert(rich, "\n")
			table.insert(plain, " ")
		end

		local i = 1
		while i <= #raw do
			local ch = raw:sub(i, i)
			if ch == "\\" then
				local c = raw:sub(i + 1, i + 1)
				if c == "n" then newline()
				elseif c == "b" then flush() bold = true
				elseif c == "i" then flush() italic = true
				elseif c == "H" then flush() size = 26
				elseif c == "h" then flush() size = 20
				elseif c == "r" then flush() bold, italic, size = false, false, nil
				else table.insert(run, c) end -- \\ and \"
				i += 2
			elseif raw:sub(i, i + 1) == "§" then -- § is 2 bytes
				local c = raw:sub(i + 2, i + 2)
				if raw:sub(i + 2, i + 3) == "§" then
					table.insert(run, "§")
					i += 4
				elseif c == "r" then
					flush() color = nil
					i += 3
				elseif COLORS[c] then
					flush() color = COLORS[c]
					i += 3
				else
					table.insert(run, "§")
					i += 2
				end
			elseif ch == "\n" then newline() i += 1
			elseif ch == "\r" then i += 1
			else
				table.insert(run, ch)
				i += 1
			end
		end
		flush()
		return table.concat(rich), table.concat(plain)
	end

	-- reads every Topic: { Key: "value" } block, in file order
	local function parse(source)
		local blocks, pos = {}, 1
		while true do
			local from, open = source:find("Topic%s*:%s*{", pos)
			if not open then break end
			pos = open + 1
			local fields = {}
			while true do
				local _, quote, key = source:find('^[%s,]*([%a_]+)%s*:%s*"', pos)
				if not quote then break end
				local i = quote + 1
				while i <= #source and source:sub(i, i) ~= '"' do
					i += source:sub(i, i) == "\\" and 2 or 1
				end
				fields[key] = source:sub(quote + 1, i - 1)
				if key == "Title" then fields.titleFrom, fields.titleTo = quote + 1, i - 1 end
				pos = i + 1
			end
			local _, close = source:find("^[%s,]*}", pos)
			if close then pos = close + 1 end
			fields.from, fields.to = from, pos - 1
			if fields.Title then table.insert(blocks, fields) end
		end
		return blocks
	end


	-- AI article: lives outside "source", so it can't be edited, renamed or deleted
	local AI = {every = 600, title = "Writing...", body = "", by = ""}

	function AI.pick(list) return list[math.random(#list)] end

	-- the phone's own AI: builds sentences from word rules, so articles keep changing
	local WORDS = {
		hero = {"Pip", "Nova", "Milo", "Juno", "Tala", "Bolt", "a shy robot", "a lost penguin", "a retired wizard"},
		place = {"under the old bridge", "on the moon", "inside a vending machine", "behind the library", "at the last bus stop", "in a floating market"},
		thing = {"a glowing key", "a map with no names", "a talking sandwich", "a tiny door", "a clock that ran backwards", "an umbrella that rained inside"},
		trouble = {"the lights went out all over town", "every dog started singing", "the floor turned to jelly", "a huge shadow covered the sky", "nobody could remember Tuesday"},
		action = {"asked a stranger for help", "followed the humming noise", "built a ladder out of spoons", "told the truth for once", "waited very patiently", "did a ridiculous dance"},
		ending = {"everything went back to normal, almost.", "a new friend was waiting with snacks.", "it turned out to be a birthday surprise.", "the town still argues about it today.", "that was only the beginning."},
		when = {"One quiet morning", "Late one night", "Just after lunch", "On the windiest day of the year"},
		sky = {"sunny", "foggy", "drizzly", "windy", "snowy", "oddly purple"},
		extra = {"a chance of flying socks", "polite thunder", "rainbows in pairs", "a light shower of confetti", "clouds shaped like noodles"},
		town = {"Blockville", "Noob Harbor", "Pixel Peaks", "Brickburg"},
		goal = {"focus on homework", "tidy your room", "learn something new", "beat a hard level", "fall asleep on time", "make a new friend"},
		step = {"Put away one thing that distracts you.", "Set a short timer.", "Start with the easiest part.", "Write down what done looks like.", "Take one slow breath.", "Ask someone who has done it.", "Drink some water.", "Try once, badly, then improve."},
		why = {"Small wins build speed.", "Your brain likes a clear start.", "Waiting to feel ready takes forever.", "Practice beats luck."},
		creature = {"a cheese-powered dragon", "a duck with a job", "an invisible giraffe", "a sock-collecting ghost"},
	}

	-- each fact is used once before any of them repeats
	local FACTS = {
		"An octopus has three hearts. Two push blood through the gills and one pumps it round the body.",
		"A day on Venus is longer than its year. One spin takes about 243 Earth days, but one orbit takes about 225.",
		"Bananas are berries to a botanist, but strawberries are not.",
		"Sharks were swimming in the oceans before the first trees grew on land.",
		"Wombats make cube-shaped droppings, which stay put better on rocks and logs.",
		"The Eiffel Tower gets a little taller on hot days, because metal expands when heated.",
		"Honey can last a very long time because it holds little water and is acidic.",
		"Light from the Sun takes a bit more than eight minutes to reach Earth.",
	}
	local unused = {}

	function AI.pick(list) return list[math.random(#list)] end

	-- swaps every #word# for a random choice
	function AI.fill(text, chosen)
		text = text:gsub("#(%a+)#", function(key)
			return chosen and chosen[key] or AI.pick(WORDS[key])
		end)
		text = text:gsub("^%l", string.upper):gsub("([%.!?]%s+)(%l)", function(gap, letter)
			return gap .. letter:upper()
		end)
		return text
	end

	function AI.offline()
		local me = {hero = AI.pick(WORDS.hero), thing = AI.pick(WORDS.thing), town = AI.pick(WORDS.town), goal = AI.pick(WORDS.goal)}
		local function write(title, body) return AI.fill(title, me), AI.fill(body, me) end
		local kind = math.random(6)
		if kind == 1 then
			return write("#hero# and #thing#", "#when#, #hero# found #thing# #place#. Then #trouble#.\n\n#hero# #action#. It did not work. So #hero# #action#, and #trouble#!\n\nFinally, #hero# used #thing#, and #ending#")
		elseif kind == 2 then
			return write("#town# Weather", "Today in #town#: #sky# and " .. math.random(-5, 35) .. " degrees, with #extra#.\n\nTonight: #sky#, then #extra#.\n\n(Pretend forecast, straight from the phone's imagination.)")
		elseif kind == 3 then
			return write("How to #goal#", "\\hStep 1\n#step#\n\\hStep 2\n#step#\n\\hStep 3\n#step#\n\\hWhy it helps\n#why#")
		elseif kind == 4 then
			return write("Advice: #goal#", "If you want to #goal#, try this. #step# #why#\n\nAnd if it goes wrong, that is fine. #step#")
		elseif kind == 5 then
			local facts = {}
			for _ = 1, 3 do
				if #unused == 0 then unused = table.clone(FACTS) end
				table.insert(facts, table.remove(unused, math.random(#unused)))
			end
			return "Random Facts", table.concat(facts, "\n\n")
		end
		me.creature = AI.pick(WORDS.creature)
		return write("Breaking: #creature# seen in #town#", "Witnesses say #creature# appeared #place#. Soon after, #trouble#.\n\nLocal hero #hero# #action#. Officials report that #ending#\n\n(Totally made-up news.)")
	end

	-- tries Roblox's AI from this LocalScript; returns nothing if it isn't allowed
	function AI.roblox()
		local ok, text = pcall(function()
			if not AI.model then
				AI.model = Instance.new("TextGenerator")
				AI.model.SystemPrompt = "Write short family-safe articles. Title alone on the first line, plain text, under 200 words."
				AI.model.Parent = workspace
			end
			local kind = AI.pick({"a tiny story", "a true fact", "a tutorial", "some advice", "a made-up weather report", "something unexpected"})
			return AI.model:GenerateTextAsync({UserPrompt = "Write " .. kind .. ".", MaxTokens = 400}).GeneratedText
		end)
		if not ok then return end
		local title, body = text:match("^%s*([^\n]+)\n(.+)$")
		if not title then return end
		return (title:gsub("[#*\\]", "")), (body:gsub("\\", ""))
	end

	function AI.publish(title, body, by)
		AI.title, AI.body, AI.by = title, body, by
		if AI.refresh then task.spawn(AI.refresh) end
	end

	-- starts now, then a new article every 10 minutes
	task.spawn(function()
		while true do
			local title, body = AI.offline()
			if AI.body == "" then AI.publish(title, body, "Written by the phone's own AI.") end
			local nextAt = os.clock() + AI.every
			local smartTitle, smartBody = AI.roblox()
			if smartTitle then
				AI.publish(smartTitle, smartBody, "Written by Roblox AI. It may be wrong.")
			else
				AI.publish(title, body, "Written by the phone's own AI.")
			end
			task.wait(math.max(0, nextAt - os.clock()))
		end
	end)

	MORE.openArticles = function()
		local root = frame(content, 0, 0, 284, 506)
		local ink, paper, field
		local showMenu, showArticle

		local function clear()
			AI.refresh = nil
			root:ClearAllChildren()
			ink = dark and Color3.new(1, 1, 1) or Color3.fromRGB(20, 20, 24)
			paper = dark and Color3.fromRGB(18, 18, 24) or Color3.fromRGB(245, 245, 248)
			field = dark and Color3.fromRGB(45, 45, 58) or Color3.fromRGB(255, 255, 255)
			root.BackgroundColor3 = paper
		end

		local function splice(from, to, new_)
			source = source:sub(1, from - 1) .. new_ .. source:sub(to + 1)
		end

		local function scroller(y, h)
			local s = new("ScrollingFrame", {
				Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(264, h),
				BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
				ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarImageColor3 = ink,
				CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
			}, root)
			new("UIListLayout", {Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder}, s)
			return s
		end

		local function textBox(parent, value, y, h, hint)
			local box = new("TextBox", {
				Position = UDim2.fromOffset(10, y), Size = UDim2.fromOffset(264, h),
				BackgroundColor3 = field, BorderSizePixel = 0, TextColor3 = ink, Text = value,
				PlaceholderText = hint or "", TextSize = 14, Font = Enum.Font.Gotham,
				ClearTextOnFocus = false,
			}, parent)
			corner(box, 8)
			return box
		end

		local function bigBox(value, y, h)
			local TextService = game:GetService("TextService")
			local WIDTH, SIZE, FONT = 254, 14, Enum.Font.Code -- every letter has the same width
			local s = scroller(y, h)
			s.AutomaticCanvasSize = Enum.AutomaticSize.None
			local box = textBox(s, value, 0, h)
			box.Font, box.TextSize = FONT, SIZE
			box.MultiLine, box.TextWrapped = true, true
			box.TextXAlignment = Enum.TextXAlignment.Left
			box.TextYAlignment = Enum.TextYAlignment.Top

			-- make the box as tall as all of its text
			local function fitHeight()
				local text = TextService:GetTextSize(box.Text, SIZE, FONT, Vector2.new(WIDTH, 100000))
				local height = math.max(h, text.Y + 120)
				box.Size = UDim2.fromOffset(WIDTH, height)
				s.CanvasSize = UDim2.fromOffset(0, height)
			end
			box:GetPropertyChangedSignal("Text"):Connect(fitHeight)
			fitHeight()

			-- which letter is at this row and column (follows the word wrapping)
			local function positionAt(row, col)
				local text = box.Text
				local perLine = math.max(1, math.floor(WIDTH / (TextService:GetTextSize(
					string.rep("M", 20), SIZE, FONT, Vector2.new(1000, 100)).X / 20)))
				local start, line = 1, 0
				while true do
					local newline = text:find("\n", start, true)
					local stop = newline or #text + 1
					local i = start
					repeat
						local j, count, space = i, 0, nil
						while j < stop and count < perLine do
							if text:sub(j, j) == " " then space = j end
							j = utf8.offset(text, 2, j) or stop
							count += 1
						end
						local nextStart = j
						if j < stop and space and text:sub(j, j) ~= " " then nextStart = space + 1 end
						if line == row then
							local c = i
							for _ = 1, col do
								if c >= nextStart then break end
								c = utf8.offset(text, 2, c) or nextStart
							end
							if c >= nextStart and nextStart < stop then c = nextStart - 1 end
							return math.min(c, stop)
						end
						line += 1
						i = nextStart
					until i >= stop
					if not newline then return #text + 1 end
					start = newline + 1
				end
			end

			-- see-through cover: drag to scroll, tap to type right where you tapped
			local cover = new("TextButton", {
				Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "",
				ZIndex = box.ZIndex + 1,
			}, box)
			local startY, tap = 0, nil
			cover.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1 then
					startY = s.CanvasPosition.Y
					local scale = box.AbsoluteSize.X / WIDTH
					tap = (Vector2.new(input.Position.X, input.Position.Y) - box.AbsolutePosition) / scale
				end
			end)
			cover.Activated:Connect(function()
				if not tap or math.abs(s.CanvasPosition.Y - startY) >= 4 then return end
				local row = math.max(0, math.floor(tap.Y / SIZE))
				local letter = TextService:GetTextSize("M", SIZE, FONT, Vector2.new(100, 100)).X
				local col = math.max(0, math.floor(tap.X / letter + 0.5))
				local position = positionAt(row, col)
				box:CaptureFocus()
				task.defer(function() box.CursorPosition = position end)
			end)
			box.Focused:Connect(function() cover.Visible = false end)
			box.FocusLost:Connect(function() cover.Visible = true end)
			return box
		end

		local function paragraph(parent, value, size, order)
			return new("TextLabel", {
				Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1, RichText = true, Text = value, TextSize = size,
				Font = Enum.Font.Gotham, TextColor3 = ink, TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = order,
			}, parent)
		end

		local function editOne(index)
			local block = parse(source)[index]
			clear()
			button(root, "< Cancel", 10, 10, 90, 32, nil, function() showArticle(index) end)
			local box = bigBox(source:sub(block.from, block.to), 90, 406)
			local status = label(root, "", 10, 50, 264, 34, 12, ink)
			button(root, "Save", 194, 10, 80, 32, Color3.fromRGB(40, 140, 70), function()
				if #parse(box.Text) ~= 1 then
					status.Text = 'Keep one Topic: { } with a Title: "..."'
					return
				end
				splice(block.from, block.to, box.Text)
				showArticle(index)
			end)
		end

		local function rename(index)
			local block = parse(source)[index]
			clear()
			label(root, "Rename", 0, 80, 284, 30, 22, ink)
			local box = textBox(root, block.Title, 130, 40, "New title")
			button(root, "Cancel", 30, 190, 100, 36, nil, function() showArticle(index) end)
			button(root, "Save", 154, 190, 100, 36, Color3.fromRGB(40, 140, 70), function()
				local title = box.Text:gsub('\\"', '"'):gsub('"', '\\"')
				if #title:match("\\*$") % 2 == 1 then title ..= "\\" end
				splice(block.titleFrom, block.titleTo, title)
				showArticle(index)
			end)
		end

		showArticle = function(index)
			local block = parse(source)[index]
			clear()
			button(root, "< Back", 6, 10, 66, 32, nil, function() showMenu() end)
			button(root, "Edit", 78, 10, 56, 32, Color3.fromRGB(40, 110, 200), function() editOne(index) end)
			button(root, "Rename", 140, 10, 72, 32, Color3.fromRGB(150, 110, 30), function() rename(index) end)
			local sure = false
			local del
			del = button(root, "Delete", 218, 10, 60, 32, Color3.fromRGB(180, 50, 50), function()
				if not sure then
					sure, del.Text = true, "Sure?"
					return
				end
				splice(block.from, block.to, "")
				showMenu()
			end)
			local body = scroller(52, 446)
			paragraph(body, "<b>" .. format(block.Title) .. "</b>", 22, 1)
			paragraph(body, format(block.Description or ""), 14, 2).TextTransparency = 0.25
			paragraph(body, format(block.Topic or ""), 16, 3)
		end

		local function showAI()
			clear()
			button(root, "< Back", 6, 10, 66, 32, nil, function() showMenu() end)
			local body = scroller(52, 446)
			paragraph(body, "<b>" .. format(AI.title) .. "</b>", 22, 1)
			paragraph(body, AI.by, 12, 2).TextTransparency = 0.35
			paragraph(body, format(AI.body), 16, 3)
			AI.refresh = function()
				if root:IsDescendantOf(game) then showAI() end
			end
		end

		local function editAll()
			clear()
			label(root, "All topics", 80, 10, 194, 32, 18, ink)
			local box = bigBox(source, 50, 446)
			button(root, "< Back", 10, 10, 70, 32, nil, function()
				source = box.Text
				showMenu()
			end)
		end

		showMenu = function()
			clear()
			label(root, "Articles", 60, 8, 164, 32, 22, ink)
			button(root, dark and "Lit" or "Dark", 10, 8, 44, 32, nil, function()
				dark = not dark
				showMenu()
			end)
			button(root, "...", 230, 8, 44, 32, nil, editAll)
			local search = textBox(root, "", 46, 34, "Search...")
			local list = scroller(88, 410)

			local function draw()
				for _, child in ipairs(list:GetChildren()) do
					if child:IsA("GuiObject") then child:Destroy() end
				end
				local query = search.Text:lower()
				local blocks = parse(source)
				if query == "" or (AI.title .. " " .. AI.body):lower():find(query, 1, true) then
					local pinned = button(list, format("AI: " .. AI.title), 0, 0, 254, 48, Color3.fromRGB(90, 60, 160), showAI)
					pinned.RichText, pinned.TextWrapped, pinned.LayoutOrder = true, true, 0
				end
				for i, block in ipairs(blocks) do
					local title, plain = format(block.Title)
					local _, words = format(block.Topic or "")
					if query == "" or (plain .. " " .. words):lower():find(query, 1, true) then
						local ok, color = pcall(Color3.fromHex, block.Topic_Color or "")
						if not ok then color = Color3.fromRGB(60, 60, 80) end
						local b = button(list, title, 0, 0, 254, 48, color, function() showArticle(i) end)
						b.RichText, b.TextWrapped, b.LayoutOrder = true, true, i
						if color.R * 0.3 + color.G * 0.6 + color.B * 0.1 > 0.6 then
							b.TextColor3 = Color3.new()
						end
					end
				end
				local add = button(list, "+", 0, 0, 254, 40, Color3.fromRGB(110, 110, 125), function()
					source ..= '\n\nTopic: {\nTopic_Color: "#2F80FF"\nTitle: "New topic"\nDescription: ""\nTopic: ""\n}'
					editOne(#parse(source))
				end)
				add.TextSize, add.LayoutOrder = 26, #blocks + 1
			end

			search:GetPropertyChangedSignal("Text"):Connect(draw)
			draw()
			AI.refresh = function()
				if root:IsDescendantOf(game) then draw() end
			end
		end

		showMenu()
	end
end

---------------------------------------------------------------- phone pet
do
	local pet = {Food = 70, Fun = 70, Energy = 70}
	local last = os.clock()

	local function tick_()
		local passed = os.clock() - last
		last = os.clock()
		pet.Food = math.max(0, pet.Food - passed * 0.5)
		pet.Fun = math.max(0, pet.Fun - passed * 0.4)
		pet.Energy = math.max(0, pet.Energy - passed * 0.3)
	end

	MORE.openPet = function()
		local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(35, 40, 70))
		label(root, "Phone Pet", 0, 10, 284, 30, 22)
		local face = label(root, "^_^", 0, 55, 284, 110, 70)
		local mood = label(root, "", 0, 170, 284, 28, 16)
		local bars = {}

		local function draw()
			tick_()
			for name, bar in pairs(bars) do
				bar.Size = UDim2.fromOffset(2.4 * pet[name], 14)
			end
			if pet.Food < 25 then mood.Text = "I'm hungry!"
			elseif pet.Energy < 25 then mood.Text = "So sleepy..."
			elseif pet.Fun < 25 then mood.Text = "Play with me!"
			else mood.Text = "I'm happy!" end
		end

		for i, name in ipairs({"Food", "Fun", "Energy"}) do
			local y = 210 + (i - 1) * 55
			label(root, name, 22, y, 240, 20, 14)
			local back = frame(root, 22, y + 24, 240, 14, Color3.fromRGB(70, 75, 100))
			bars[name] = frame(back, 0, 0, 0, 14, Color3.fromRGB(90, 210, 120))
		end

		local function action(text, x, stat, color)
			button(root, text, x, 400, 80, 48, color, function()
				tick_()
				if stat == "Fun" and pet.Energy < 10 then
					mood.Text = "Too tired to play"
					return
				end
				pet[stat] = math.min(100, pet[stat] + 20)
				if stat == "Fun" then pet.Energy = math.max(0, pet.Energy - 8) end
				draw()
				face.TextSize = 82
				task.delay(0.15, function() face.TextSize = 70 end)
			end)
		end
		action("Feed", 12, "Food", Color3.fromRGB(200, 120, 50))
		action("Play", 102, "Fun", Color3.fromRGB(60, 130, 210))
		action("Sleep", 192, "Energy", Color3.fromRGB(120, 80, 180))

		task.spawn(function()
			while root.Parent do
				draw()
				task.wait(1)
			end
		end)
	end
end

---------------------------------------------------------------- weather (just for fun)
MORE.openWeather = function()
	local Lighting = game:GetService("Lighting")
	local root = frame(content, 0, 0, 284, 506, Color3.new())
	local icon = label(root, "", 0, 50, 284, 100, 80)
	local temp = label(root, "", 0, 160, 284, 50, 42)
	local sky = label(root, "", 0, 215, 284, 30, 18)
	local when = label(root, "", 0, 250, 284, 24, 14)
	label(root, "Next hours", 0, 310, 284, 24, 16)
	local KINDS = {{"SUN", "Sunny", 28}, {"CLOUD", "Cloudy", 23}, {"RAIN", "Rainy", 19}, {"STORM", "Storm", 17}}
	local function kindAt(hour)
		return KINDS[Random.new(hour + 11):NextInteger(1, #KINDS)]
	end
	local nextLabels = {}
	for i = 1, 3 do
		nextLabels[i] = label(root, "", 12 + (i - 1) * 90, 345, 80, 70, 16)
	end
	task.spawn(function()
		while root.Parent do
			local time = Lighting.ClockTime
			local hour = math.floor(time) % 24
			local night = hour < 6 or hour >= 18
			local kind = kindAt(hour)
			root.BackgroundColor3 = night and Color3.fromRGB(20, 24, 55) or Color3.fromRGB(60, 140, 210)
			icon.TextSize = 46
			icon.Text = (night and kind[2] == "Sunny") and "MOON" or kind[1]
			temp.Text = (kind[3] - (night and 6 or 0)) .. "°C"
			sky.Text = (night and kind[2] == "Sunny") and "Clear night" or kind[2]
			when.Text = string.format("Game time %02d:%02d", hour, math.floor(time % 1 * 60))
			for i, l in ipairs(nextLabels) do
				local h = (hour + i) % 24
				l.Text = string.format("%02d:00\n%s", h, kindAt(h)[1])
			end
			task.wait(1)
		end
	end)
end

---------------------------------------------------------------- lock screen + security
MORE.lockType, MORE.lockCode = "Swipe", nil
MORE.pos = UDim2.fromScale(0.72, 0.5)

do
	-- one screen for entering a Pattern, PIN or Password
	function MORE.codeEntry(parent, kind, title, onDone, onBack)
		local page = frame(parent, 0, 0, 284, 506, Color3.fromRGB(24, 26, 38))
		page.Active, page.ZIndex = true, 10
		label(page, title, 10, 30, 264, 44, 18)
		local note = label(page, "", 10, 76, 264, 22, 13, Color3.fromRGB(255, 170, 120))
		button(page, "Back", 100, 455, 84, 36, nil, onBack)

		if kind == "PIN" then
			local pin = ""
			local shown = label(page, "", 0, 105, 284, 34, 28)
			local keys = {"1", "2", "3", "4", "5", "6", "7", "8", "9", "DEL", "0", "OK"}
			for i, key in ipairs(keys) do
				button(page, key, 34 + (i - 1) % 3 * 76, 150 + math.floor((i - 1) / 3) * 70, 64, 58, nil, function()
					if key == "DEL" then
						pin = pin:sub(1, -2)
					elseif key == "OK" then
						if #pin < 4 then note.Text = "Use at least 4 digits" return end
						onDone(pin)
						return
					elseif #pin < 6 then
						pin ..= key
					end
					shown.Text = string.rep("*", #pin)
				end)
			end
		elseif kind == "Password" then
			local box = new("TextBox", {
				Position = UDim2.fromOffset(30, 140), Size = UDim2.fromOffset(224, 40),
				BackgroundColor3 = Color3.fromRGB(50, 54, 72), TextColor3 = Color3.new(1, 1, 1),
				Text = "", PlaceholderText = "Password", TextSize = 18, Font = Enum.Font.Code,
				ClearTextOnFocus = false, TextTransparency = 1,
			}, page)
			corner(box, 8)
			local dots = label(page, "", 30, 140, 224, 40, 16)
			dots.ZIndex = 2
			box:GetPropertyChangedSignal("Text"):Connect(function()
				dots.Text = string.rep("*", math.min(utf8.len(box.Text) or #box.Text, 16))
				box.PlaceholderText = box.Text == "" and "Password" or ""
			end)
			button(page, "OK", 92, 195, 100, 38, Color3.fromRGB(40, 140, 70), function()
				if #box.Text < 4 then note.Text = "Use at least 4 characters" return end
				onDone(box.Text)
			end)
		else -- Pattern: drag across the dots
			local dots, path, drawing = {}, {}, false
			for i = 1, 9 do
				dots[i] = frame(page, 58 + (i - 1) % 3 * 72, 150 + math.floor((i - 1) / 3) * 72,
					24, 24, Color3.fromRGB(110, 115, 140), 12)
				dots[i].Active = true
			end
			local function add(i)
				if table.find(path, i) then return end
				table.insert(path, i)
				dots[i].BackgroundColor3 = Color3.fromRGB(90, 200, 255)
				note.Text = "Dots: " .. table.concat(path, " - ")
			end
			local function isPress(input)
				return input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
			end
			for i, dot in ipairs(dots) do
				dot.InputBegan:Connect(function(input)
					if isPress(input) then drawing = true add(i) end
				end)
			end
			local moved = UIS.InputChanged:Connect(function(input)
				if not drawing then return end
				local at = Vector2.new(input.Position.X, input.Position.Y)
				for i, dot in ipairs(dots) do
					if (dot.AbsolutePosition + dot.AbsoluteSize / 2 - at).Magnitude < dot.AbsoluteSize.X then
						add(i)
					end
				end
			end)
			local ended = UIS.InputEnded:Connect(function(input)
				if not drawing or not isPress(input) then return end
				drawing = false
				local code = table.concat(path)
				table.clear(path)
				for _, dot in ipairs(dots) do dot.BackgroundColor3 = Color3.fromRGB(110, 115, 140) end
				if #code < 4 then note.Text = "Connect at least 4 dots" return end
				onDone(code)
			end)
			page.Destroying:Connect(function()
				moved:Disconnect()
				ended:Disconnect()
			end)
		end
		return page, note
	end

	-- the Settings page for choosing a lock
	function MORE.security(root)
		local page = frame(root, 0, 0, 284, 506, Color3.fromRGB(28, 30, 38))
		page.Active, page.ZIndex = true, 5
		label(page, "Security lock", 0, 20, 284, 30, 22)
		label(page, "Now using: " .. MORE.lockType, 0, 58, 284, 24, 14)

		local function finish(kind, code)
			MORE.lockType, MORE.lockCode = kind, code
			page:ClearAllChildren()
			label(page, kind .. " lock saved", 0, 200, 284, 40, 20)
			button(page, "OK", 92, 260, 100, 40, nil, function() page:Destroy() end)
		end

		local function setUp(kind)
			local first, confirm
			first = MORE.codeEntry(page, kind, "Make a new " .. kind, function(code)
				first:Destroy()
				local note
				confirm, note = MORE.codeEntry(page, kind, "Confirm your " .. kind, function(again)
					if again == code then
						confirm:Destroy()
						finish(kind, code)
					else
						note.Text = "That didn't match, try again"
					end
				end, function() confirm:Destroy() end)
			end, function() first:Destroy() end)
		end

		for i, kind in ipairs({"Swipe", "Pattern", "PIN", "Password"}) do
			button(page, kind, 62, 90 + (i - 1) * 56, 160, 44, nil, function()
				if kind == "Swipe" then finish(kind, nil) else setUp(kind) end
			end)
		end
		button(page, "Back", 100, 440, 84, 36, nil, function() page:Destroy() end)
	end
end

---------------------------------------------------------------- ten more apps
do
	local WHITE, BLUE = Color3.new(1, 1, 1), Color3.fromRGB(55, 110, 200)
	local GREY = Color3.fromRGB(60, 64, 82)

	local function screen(title)
		local root = frame(content, 0, 0, 284, 506, Color3.fromRGB(26, 28, 40))
		label(root, title, 0, 10, 284, 30, 22)
		return root
	end

	local function grid(root, size, y, onTap) -- square grid of buttons
		local cells, w = {}, math.floor(252 / size)
		for i = 1, size * size do
			cells[i] = button(root, "", 16 + (i - 1) % size * w, y + math.floor((i - 1) / size) * w,
				w - 6, w - 6, GREY, function() onTap(i) end)
		end
		return cells
	end

	function MORE.openStopwatch()
		local root = screen("Stopwatch")
		local shown = label(root, "0.00", 0, 90, 284, 70, 52)
		local laps = label(root, "", 0, 250, 284, 230, 16)
		local total, started, list = 0, nil, {}
		local function now() return total + (started and os.clock() - started or 0) end
		local start
		start = button(root, "Start", 16, 190, 80, 44, BLUE, function()
			if started then total, started = now(), nil else started = os.clock() end
			start.Text = started and "Stop" or "Start"
		end)
		button(root, "Lap", 102, 190, 80, 44, GREY, function()
			table.insert(list, 1, string.format("%.2f s", now()))
			list[9] = nil
			laps.Text = table.concat(list, "\n")
		end)
		button(root, "Reset", 188, 190, 80, 44, GREY, function()
			total, started, list = 0, nil, {}
			start.Text, laps.Text = "Start", ""
		end)
		task.spawn(function()
			while root.Parent do
				shown.Text = string.format("%.2f", now())
				task.wait(0.03)
			end
		end)
	end

	local todos = {}
	function MORE.openTodo()
		local root = screen("To-Do")
		local box = new("TextBox", {Position = UDim2.fromOffset(12, 48), Size = UDim2.fromOffset(200, 36),
			BackgroundColor3 = GREY, TextColor3 = WHITE, Text = "", PlaceholderText = "New task",
			TextSize = 15, ClearTextOnFocus = false}, root)
		local list = new("ScrollingFrame", {Position = UDim2.fromOffset(12, 94), Size = UDim2.fromOffset(260, 400),
			BackgroundTransparency = 1, BorderSizePixel = 0}, root)
		local function draw()
			list:ClearAllChildren()
			list.CanvasSize = UDim2.fromOffset(0, #todos * 46)
			for i, item in ipairs(todos) do
				local y = (i - 1) * 46
				button(list, (item.done and "[x] " or "[ ] ") .. item.text, 0, y, 204, 40, GREY, function()
					item.done = not item.done
					draw()
				end).TextTruncate = Enum.TextTruncate.AtEnd
				button(list, "X", 210, y, 40, 40, Color3.fromRGB(170, 60, 60), function()
					table.remove(todos, i)
					draw()
				end)
			end
		end
		button(root, "Add", 218, 48, 54, 36, BLUE, function()
			if box.Text:match("%S") then
				table.insert(todos, {text = box.Text})
				box.Text = ""
				draw()
			end
		end)
		draw()
	end

	function MORE.openTicTac()
		local root = screen("Tic Tac Toe")
		local status = label(root, "You are X", 0, 50, 284, 30, 16)
		local board, over, cells = {}, false, nil
		local LINES = {{1,2,3},{4,5,6},{7,8,9},{1,4,7},{2,5,8},{3,6,9},{1,5,9},{3,5,7}}
		local function finishing(mark) -- an empty cell that completes a line
			for _, l in ipairs(LINES) do
				local count, empty = 0, nil
				for _, i in ipairs(l) do
					if board[i] == mark then count += 1 elseif not board[i] then empty = i end
				end
				if count == 2 and empty then return empty end
			end
		end
		local function place(i, mark)
			board[i], cells[i].Text = mark, mark
			for _, l in ipairs(LINES) do
				if board[l[1]] == mark and board[l[2]] == mark and board[l[3]] == mark then
					status.Text, over = mark == "X" and "You win!" or "Phone wins!", true
				end
			end
		end
		cells = grid(root, 3, 100, function(i)
			if over or board[i] then return end
			place(i, "X")
			if over then return end
			local free = {}
			for n = 1, 9 do if not board[n] then table.insert(free, n) end end
			if #free == 0 then status.Text, over = "Draw!", true return end
			place(finishing("O") or finishing("X") or free[math.random(#free)], "O")
		end)
		for _, c in ipairs(cells) do c.TextSize = 36 end
		button(root, "Again", 92, 420, 100, 40, BLUE, function()
			board, over, status.Text = {}, false, "You are X"
			for _, c in ipairs(cells) do c.Text = "" end
		end)
	end

	function MORE.openDice()
		local root = screen("Dice")
		local FACES = {"1", "2", "3", "4", "5", "6"}
		local a = label(root, "1", 24, 120, 112, 112, 70, Color3.new())
		local b = label(root, "1", 148, 120, 112, 112, 70, Color3.new())
		a.BackgroundTransparency, b.BackgroundTransparency = 0, 0
		a.BackgroundColor3, b.BackgroundColor3 = Color3.new(1, 1, 1), Color3.new(1, 1, 1)
		corner(a, 16)
		corner(b, 16)
		local total = label(root, "Tap Roll", 0, 270, 284, 30, 20)
		local rolling = false
		button(root, "Roll", 72, 340, 140, 52, BLUE, function()
			if rolling then return end
			rolling = true
			local x, y
			for _ = 1, 10 do
				x, y = math.random(6), math.random(6)
				a.Text, b.Text = FACES[x], FACES[y]
				task.wait(0.07)
			end
			total.Text = "Total: " .. (x + y)
			rolling = false
		end)
	end

	function MORE.openRPS()
		local root = screen("Rock Paper Scissors")
		local ICONS = {"Rock", "Paper", "Cut"}
		local theirs = label(root, "?", 0, 70, 284, 110, 80)
		local result = label(root, "Pick one", 0, 200, 284, 30, 20)
		local score = label(root, "You 0 - 0 Phone", 0, 240, 284, 30, 16)
		local me, phoneScore = 0, 0
		for i, icon in ipairs(ICONS) do
			button(root, icon, 16 + (i - 1) * 88, 320, 76, 76, GREY, function()
				local other = math.random(3)
				theirs.Text = ICONS[other]
				local outcome = (i - other) % 3
				if outcome == 1 then me += 1 result.Text = "You win!"
				elseif outcome == 2 then phoneScore += 1 result.Text = "You lose"
				else result.Text = "Tie" end
				score.Text = "You " .. me .. " - " .. phoneScore .. " Phone"
			end).TextSize = 18
		end
	end

	local bestReaction
	function MORE.openReaction()
		local root = screen("Reaction")
		local state, round, began = "idle", 0, 0
		local pad
		pad = button(root, "Tap to start", 16, 70, 252, 350, GREY, function()
			round += 1
			if state == "idle" then
				state = "waiting"
				pad.Text, pad.BackgroundColor3 = "Wait for green...", Color3.fromRGB(170, 60, 60)
				local mine = round
				task.delay(1.5 + math.random() * 3, function()
					if round == mine and pad.Parent then
						state, began = "go", os.clock()
						pad.Text, pad.BackgroundColor3 = "TAP!", Color3.fromRGB(50, 170, 90)
					end
				end)
				return
			end
			if state == "go" then
				local ms = math.floor((os.clock() - began) * 1000)
				bestReaction = math.min(ms, bestReaction or ms)
				pad.Text = ms .. " ms\nBest: " .. bestReaction .. " ms\nTap to retry"
			else
				pad.Text = "Too soon!\nTap to retry"
			end
			state, pad.BackgroundColor3 = "idle", GREY
		end)
		pad.TextSize = 22
	end

	function MORE.openGuess()
		local root = screen("Guess 1-100")
		local hint = label(root, "I picked a number", 0, 60, 284, 40, 18)
		local shown = label(root, "50", 0, 120, 284, 70, 52)
		local secret, guess, tries = math.random(100), 50, 0
		for i, step in ipairs({-10, -1, 1, 10}) do
			button(root, (step > 0 and "+" or "") .. step, 16 + (i - 1) * 64, 220, 58, 44, GREY, function()
				guess = math.clamp(guess + step, 1, 100)
				shown.Text = guess
			end)
		end
		button(root, "Guess", 72, 300, 140, 48, BLUE, function()
			tries += 1
			if guess == secret then
				hint.Text = "Correct in " .. tries .. "! New number picked"
				secret, tries = math.random(100), 0
			else
				hint.Text = guess < secret and "Higher" or "Lower"
			end
		end)
	end

	function MORE.openLights()
		local root = screen("Lights Out")
		local status = label(root, "Turn every light off", 0, 50, 284, 30, 16)
		local on, cells = {}, nil
		local function toggle(i)
			local r, c = math.floor((i - 1) / 4), (i - 1) % 4
			for _, d in ipairs({{0,0},{1,0},{-1,0},{0,1},{0,-1}}) do
				local y, x = r + d[1], c + d[2]
				if y >= 0 and y < 4 and x >= 0 and x < 4 then
					local n = y * 4 + x + 1
					on[n] = not on[n]
					cells[n].BackgroundColor3 = on[n] and Color3.fromRGB(255, 210, 70) or GREY
				end
			end
		end
		local function scramble()
			for _ = 1, 6 do toggle(math.random(16)) end
			status.Text = "Turn every light off"
		end
		cells = grid(root, 4, 100, function(i)
			toggle(i)
			for n = 1, 16 do if on[n] then return end end
			status.Text = "You did it!"
		end)
		scramble()
		button(root, "Mix", 92, 420, 100, 40, BLUE, scramble)
	end

	function MORE.openSimon()
		local root = screen("Color Memory")
		local status = label(root, "Press Start", 0, 50, 284, 30, 18)
		local COLORS = {Color3.fromRGB(150, 40, 40), Color3.fromRGB(40, 130, 60),
			Color3.fromRGB(40, 70, 150), Color3.fromRGB(150, 130, 30)}
		local order, step, ready, busy, pads = {}, 1, false, false, {}
		local function flash(i)
			pads[i].BackgroundColor3 = COLORS[i]:Lerp(WHITE, 0.6)
			task.wait(0.35)
			pads[i].BackgroundColor3 = COLORS[i]
			task.wait(0.15)
		end
		local function nextRound()
			ready, busy = false, true
			table.insert(order, math.random(4))
			status.Text = "Watch: round " .. #order
			task.wait(0.6)
			for _, i in ipairs(order) do
				if not root.Parent then return end
				flash(i)
			end
			step, ready, busy, status.Text = 1, true, false, "Your turn"
		end
		for i = 1, 4 do
			pads[i] = button(root, "", 16 + (i - 1) % 2 * 130, 100 + math.floor((i - 1) / 2) * 130,
				122, 122, COLORS[i], function()
					if not ready then return end
					if order[step] ~= i then
						ready, status.Text = false, "Game over at round " .. #order
						return
					end
					step += 1
					if step > #order then
						ready = false
						task.spawn(nextRound)
					end
					task.spawn(flash, i)
				end)
		end
		button(root, "Start", 92, 400, 100, 44, BLUE, function()
			if busy then return end
			order = {}
			task.spawn(nextRound)
		end)
	end

	local bestTaps = 0
	function MORE.openTapper()
		local root = screen("Tap Frenzy")
		local info = label(root, "10 seconds. Best: " .. bestTaps, 0, 60, 284, 30, 16)
		local count, running, over = 0, false, false
		local pad
		pad = button(root, "TAP", 42, 130, 200, 200, BLUE, function()
			if over then return end
			if not running then
				running = true
				task.spawn(function()
					for t = 10, 1, -1 do
						info.Text = t .. " seconds left"
						task.wait(1)
						if not root.Parent then return end
					end
					running, over = false, true
					bestTaps = math.max(bestTaps, count)
					info.Text = "Score " .. count .. ". Best " .. bestTaps
				end)
			end
			count += 1
			pad.Text = count
		end)
		pad.TextSize = 40
		button(root, "Again", 92, 400, 100, 44, GREY, function()
			if running then return end
			count, over, pad.Text, info.Text = 0, false, "TAP", "10 seconds. Best: " .. bestTaps
		end)
	end
end

---------------------------------------------------------------- transitions
do
	-- stops every press while something is moving
	function MORE.block(seconds)
		local shield = new("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
			Text = "", ZIndex = 1000}, gui)
		task.delay(seconds, function() shield:Destroy() end)
	end

	local function black(parent, transparency)
		local f = frame(parent, 0, 0, 0, 0, Color3.new(), 16)
		f.Size, f.ZIndex, f.BackgroundTransparency = UDim2.fromScale(1, 1), 100, transparency
		return f
	end

	-- fade to black, turn and resize, fade back in
	function MORE.turn(toLandscape, root, screen, landScale)
		if MORE.finish then MORE.finish() end
		local upright = phone:FindFirstChildOfClass("UIScale")
		local small = upright and upright.Scale or 1
		local shell, cover, flyer
		local done = false
		if toLandscape then
			local old = root:FindFirstChild("EventHat")
			if old then old:Destroy() end
			MORE.hat(root, 592, 6)
		end

		local function finish()
			if done then return end
			done, MORE.finish = true, nil
			if shell then shell:Destroy() end
			if cover then cover:Destroy() end
			if flyer then flyer:Destroy() end
			phone.Visible = not toLandscape
			if toLandscape then
				root.Visible = true
			else
				root:Destroy()
			end
		end
		MORE.finish = finish
		MORE.block(0.95)

		local function size(scale) return UDim2.fromOffset(300 * scale, 600 * scale) end

		task.spawn(function()
			cover = black(toLandscape and phone or screen, 1)
			glide(cover, {BackgroundTransparency = 0}, 0.2)
			task.wait(0.22)
			if done then return end
			cover:Destroy()

			shell = frame(gui, 0, 0, 0, 0, Color3.fromRGB(14, 15, 22), 30)
			shell.AnchorPoint = Vector2.new(0.5, 0.5)
			shell.Position = toLandscape and MORE.pos or MORE.landPos
			shell.Size = size(toLandscape and small or landScale)
			shell.Rotation = toLandscape and 0 or -90
			local glass = black(shell, 0)
			glass.Position, glass.Size = UDim2.fromScale(0.03, 0.015), UDim2.fromScale(0.94, 0.97)
			phone.Visible, root.Visible = false, false
			local up = MORE.pos + UDim2.fromOffset(142 * small, -294 * small)
			local side = MORE.landPos + UDim2.fromOffset(292 * landScale, -144 * landScale)
			local from, to = toLandscape and up or side, toLandscape and side or up
			flyer = MORE.hat(gui, 0, 0)
			if flyer then
				local zoom = new("UIScale", {Scale = toLandscape and small or landScale}, flyer)
				flyer.Position = from
				glide(zoom, {Scale = toLandscape and landScale or small}, 0.45)
				glide(flyer, {Position = from:Lerp(to, 0.5) + UDim2.fromOffset(0, -70)}, 0.22)
				task.delay(0.22, function()
					if flyer.Parent then glide(flyer, {Position = to}, 0.23) end
				end)
			end
			glide(shell, {Rotation = toLandscape and -90 or 0, Size = size(toLandscape and landScale or small),
				Position = toLandscape and MORE.landPos or MORE.pos}, 0.45)
			task.wait(0.47)
			if done then return end
			shell:Destroy()

			if toLandscape then root.Visible = true else phone.Visible = true end
			cover = black(toLandscape and screen or phone, 0)
			glide(cover, {BackgroundTransparency = 1}, 0.25)
			task.wait(0.26)
			finish()
		end)
	end
end

---------------------------------------------------------------- 3D shooter (landscape)
MORE.landPos = UDim2.fromScale(0.5, 0.5)
do
	local Run = game:GetService("RunService")
	local CAS = game:GetService("ContextActionService")
	local SoundService = game:GetService("SoundService")
	local Debris = game:GetService("Debris")
	local N, CELL, WALL = 25, 8, 10 -- N changes with every map
	local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new()
	local RED, BLUE = Color3.fromRGB(220, 70, 60), Color3.fromRGB(70, 140, 235)
	local DARK, AMBER = Color3.fromRGB(16, 19, 16), Color3.fromRGB(240, 180, 50)
	local OLIVE, METAL = Color3.fromRGB(78, 92, 56), Color3.fromRGB(38, 40, 44)

	-- swap in your own audio IDs ("rbxassetid://...") for better sounds
	local SFX = {
		shot = "rbxasset://sounds/action_jump_land.mp3",
		step = "rbxasset://sounds/action_footsteps_plastic.mp3",
		jump = "rbxasset://sounds/action_jump.mp3",
		land = "rbxasset://sounds/action_jump_land.mp3",
		click = "rbxasset://sounds/clickfast.wav",
		switch = "rbxasset://sounds/switch.wav",
	}
	local GUNS = {
		{name = "M9", class = "Pistol", cost = 0, damage = 26, delay = 0.35, pellets = 1, spread = 0.012, mag = 12, reload = 1, length = 1.1, pitch = 1.7},
		{name = "Deagle", class = "Pistol", cost = 60, damage = 55, delay = 0.6, pellets = 1, spread = 0.02, mag = 7, reload = 1.4, length = 1.4, pitch = 1.1},
		{name = "Auto-9", class = "Pistol", cost = 70, damage = 16, delay = 0.14, pellets = 1, spread = 0.04, mag = 20, reload = 1.2, length = 1.2, pitch = 1.9},
		{name = "MP5", class = "SMG", cost = 70, damage = 17, delay = 0.1, pellets = 1, spread = 0.04, mag = 30, reload = 1.5, length = 1.8, pitch = 1.6},
		{name = "Uzi", class = "SMG", cost = 60, damage = 13, delay = 0.07, pellets = 1, spread = 0.065, mag = 32, reload = 1.4, length = 1.3, pitch = 1.85},
		{name = "P90", class = "SMG", cost = 130, damage = 16, delay = 0.08, pellets = 1, spread = 0.038, mag = 50, reload = 2, length = 1.7, pitch = 1.75},
		{name = "AK-47", class = "Rifle", cost = 100, damage = 30, delay = 0.15, pellets = 1, spread = 0.035, mag = 30, reload = 1.9, length = 2.5, pitch = 1.15},
		{name = "M4", class = "Rifle", cost = 110, damage = 23, delay = 0.11, pellets = 1, spread = 0.022, mag = 30, reload = 1.7, length = 2.4, pitch = 1.4},
		{name = "M249", class = "LMG", cost = 190, damage = 20, delay = 0.09, pellets = 1, spread = 0.05, mag = 100, reload = 4, length = 2.9, pitch = 1.2},
		{name = "MG42", class = "LMG", cost = 240, damage = 19, delay = 0.065, pellets = 1, spread = 0.065, mag = 120, reload = 4.6, length = 3.1, pitch = 1.3},
		{name = "Pump", class = "Shotgun", cost = 90, damage = 16, delay = 0.85, pellets = 7, spread = 0.1, mag = 6, reload = 2.1, length = 2.2, pitch = 0.7},
		{name = "Auto-12", class = "Shotgun", cost = 180, damage = 12, delay = 0.32, pellets = 6, spread = 0.12, mag = 10, reload = 2.6, length = 2.3, pitch = 0.85},
		{name = "Scout", class = "Sniper", cost = 100, damage = 70, delay = 0.9, pellets = 1, spread = 0, mag = 8, reload = 2, length = 2.9, pitch = 0.8},
		{name = "AWP", class = "Sniper", cost = 200, damage = 110, delay = 1.4, pellets = 1, spread = 0, mag = 5, reload = 2.6, length = 3.3, pitch = 0.5},
	}
	local ITEMS = {
		{key = "nade", name = "Grenade", cost = 30, info = "Big blast damage"},
		{key = "flash", name = "Flashbang", cost = 25, info = "Blinds enemies"},
		{key = "med", name = "Health kit", cost = 120, info = "Restores full health"},
	}
	local stock = {nade = 1, flash = 1, med = 0}
	local DIFF = {
		Easy = {hit = 0.2, damage = 8, wait = 1.3, speed = 8},
		Medium = {hit = 0.38, damage = 11, wait = 0.9, speed = 10},
		Hard = {hit = 0.55, damage = 15, wait = 0.65, speed = 12},
	}
	local THEMES = {
		{name = "DESERT", sky = Color3.fromRGB(150, 195, 235), ground = Color3.fromRGB(196, 168, 112),
			wall = Color3.fromRGB(172, 134, 90), trim = Color3.fromRGB(128, 96, 64), leaf = Color3.fromRGB(110, 140, 60)},
		{name = "JUNGLE", sky = Color3.fromRGB(125, 170, 185), ground = Color3.fromRGB(78, 104, 58),
			wall = Color3.fromRGB(96, 104, 90), trim = Color3.fromRGB(62, 72, 56), leaf = Color3.fromRGB(40, 110, 50)},
		{name = "SNOW", sky = Color3.fromRGB(180, 195, 215), ground = Color3.fromRGB(228, 232, 240),
			wall = Color3.fromRGB(130, 144, 164), trim = Color3.fromRGB(240, 244, 250), leaf = Color3.fromRGB(70, 110, 90)},
		{name = "CITY", sky = Color3.fromRGB(105, 115, 145), ground = Color3.fromRGB(82, 84, 90),
			wall = Color3.fromRGB(150, 84, 68), trim = Color3.fromRGB(190, 186, 176), leaf = Color3.fromRGB(70, 120, 60)},
		{name = "NIGHT", sky = Color3.fromRGB(18, 22, 48), ground = Color3.fromRGB(48, 58, 62),
			wall = Color3.fromRGB(70, 76, 100), trim = Color3.fromRGB(110, 200, 210), leaf = Color3.fromRGB(30, 80, 70)},
		{name = "VOLCANO", sky = Color3.fromRGB(120, 60, 50), ground = Color3.fromRGB(56, 46, 46),
			wall = Color3.fromRGB(90, 66, 60), trim = Color3.fromRGB(235, 110, 40), leaf = Color3.fromRGB(120, 80, 40)},
	}
	-- theme and layout are positions in THEMES and LAYOUTS; the seed keeps a map the same every time
	local MAPS = {
		{name = "Dune Outpost", theme = 1, layout = 1, size = 33, seed = 11},
		{name = "Deep Jungle", theme = 2, layout = 2, size = 37, seed = 22},
		{name = "Frozen Depot", theme = 3, layout = 3, size = 29, seed = 33},
		{name = "Downtown", theme = 4, layout = 1, size = 37, seed = 44},
		{name = "Night Maze", theme = 5, layout = 4, size = 29, seed = 55},
		{name = "Lava Fort", theme = 6, layout = 5, size = 33, seed = 66},
		{name = "Snow Fort", theme = 3, layout = 5, size = 29, seed = 77},
		{name = "Sand Maze", theme = 1, layout = 4, size = 33, seed = 88},
	}
	local chosenMap -- nil means a new random map every match
	local coins, owned, gun = 0, {M9 = true}, GUNS[1]
	local scopedSens, scopeButton = 0.6, true
	local sensitivity, layout = 1, {} -- your settings, kept until you leave
	local NAMES = {"Alex", "Rex", "Maya", "Bruno", "Kai", "Nina", "Diego", "Viktor", "Sam", "Zara",
		"Leo", "Hana", "Omar", "Ivy", "Finn", "Rosa", "Duke", "Mika", "Jett", "Tara"}
	local SKINS = {Color3.fromRGB(244, 204, 165), Color3.fromRGB(222, 170, 126),
		Color3.fromRGB(184, 128, 86), Color3.fromRGB(128, 86, 58)}
	local HAIR = {Color3.fromRGB(30, 24, 20), Color3.fromRGB(100, 64, 34),
		Color3.fromRGB(200, 165, 90), Color3.fromRGB(150, 150, 150)}
	local function newFace()
		return {
			skin = SKINS[math.random(#SKINS)], hair = HAIR[math.random(#HAIR)],
			mustache = math.random() < 0.3, beard = math.random() < 0.3, boldBrows = math.random() < 0.4,
			top = ({"helmet", "helmet", "bald", "hair"})[math.random(4)],
		}
	end
	local myFace = newFace()

	local function touch(input)
		return input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	local function cellPos(x, z) return Vector3.new((x - 0.5) * CELL, 0, (z - 0.5) * CELL) end
	local function cellOf(p) return math.floor(p.X / CELL) + 1, math.floor(p.Z / CELL) + 1 end
	-- top of whatever covers this spot and starts no higher than p.Y + reach
	local function heightAt(map, p, reach)
		local x, z = cellOf(p)
		if x < 1 or x > N or z < 1 or z > N then return WALL * 3 end
		local top, limit = 0, p.Y + (reach or 0)
		local ground = map[x + z * N]
		if ground then top = ground end
		for _, s in ipairs(map.solids[x + z * N] or {}) do
			if p.X >= s[1] and p.X <= s[2] and p.Z >= s[5] and p.Z <= s[6] and s[3] <= limit then
				local y = s[4]
				if s.rise then -- ramp
					local t = math.clamp((p.X - s[1]) / (s[2] - s[1]), 0, 1)
					y = s[3] + s.rise * (s.flip and 1 - t or t)
				end
				top = math.max(top, y)
			end
		end
		return top
	end

	local function addBuilding(map, bx, bz)
		local ox, oz, floors = (bx - 1) * CELL, (bz - 1) * CELL, math.random(2, 3)
		local b = {x = ox, z = oz, floors = floors, ramps = {}, boxes = {}}
		local function solid(x0, x1, y0, y1, z0, z1, rise, flip)
			local s = {ox + x0, ox + x1, y0, y1, oz + z0, oz + z1, rise = rise, flip = flip}
			table.insert(b.boxes, s)
			for cx = bx + math.floor(x0 / CELL), bx + math.floor((x1 - 0.01) / CELL) do
				for cz = bz + math.floor(z0 / CELL), bz + math.floor((z1 - 0.01) / CELL) do
					local k = cx + cz * N
					map.solids[k] = map.solids[k] or {}
					table.insert(map.solids[k], s)
				end
			end
		end
		for level = 0, floors do
			local y, roof = level * 7, level == floors
			local function wall(x, z, alongX, door)
				local function piece(from, to, y0, y1)
					if alongX then solid(x + from, x + to, y0, y1, z, z + 1)
					else solid(x, x + 1, y0, y1, z + from, z + to) end
				end
				if roof then piece(0, 8, y, y + 2.5) return end
				piece(0, 1.5, y, y + 6.5)
				piece(6.5, 8, y, y + 6.5)
				if not door then piece(1.5, 6.5, y, y + 2.5) end
				piece(1.5, 6.5, y + 5.5, y + 6.5)
			end
			for i = 0, 3 do
				wall(i * 8, 0, true, false)
				wall(i * 8, 23, true, level == 0 and (i == 1 or i == 2))
			end
			for i = 0, 2 do
				wall(0, i * 8, false, level == 0 and i == 1)
				wall(31, i * 8, false, level == 0 and i == 1)
			end
			if level > 0 then -- floor slab with a hole above the ramp below
				local north = level % 2 == 1
				local z0, z1 = north and 0 or 16, north and 8 or 24
				solid(0, 32, y - 0.5, y, north and 8 or 0, north and 24 or 16)
				solid(0, 8, y - 0.5, y, z0, z1)
				solid(24, 32, y - 0.5, y, z0, z1)
			end
			if not roof then
				local north = level % 2 == 0
				local z0, z1 = north and 1 or 17, north and 7 or 23
				solid(8, 24, y, y + 7, z0, z1, 7, not north)
				local low, high = north and 6 or 26, north and 26 or 6
				b.ramps[level] = {Vector3.new(ox + low, y, oz + (z0 + z1) / 2),
					Vector3.new(ox + high, y + 7, oz + (z0 + z1) / 2)}
			end
		end
		map.ramped[bx + 1 + bz * N], map.ramped[bx + 2 + bz * N] = true, true
		table.insert(map.buildings, b)
	end

	local function insideOf(map, p)
		for _, b in ipairs(map.buildings) do
			if p.X >= b.x and p.X <= b.x + 32 and p.Z >= b.z and p.Z <= b.z + 24 then return b end
		end
	end

	local function flood(map, x, z) -- only tall things block the way; low cover can be jumped
		local dist, queue, head = {[x + z * N] = 0}, {{x, z}}, 1
		while queue[head] do
			local c = queue[head]
			head += 1
			for _, d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
				local a, b = c[1] + d[1], c[2] + d[2]
				local k = a + b * N
				if a >= 1 and a <= N and b >= 1 and b <= N and (map[k] or 0) < WALL and not map.ramped[k] and not dist[k]
					and heightAt(map, (cellPos(c[1], c[2]) + cellPos(a, b)) / 2, 4) <= 1.2 then -- no wall between
					dist[k] = dist[c[1] + c[2] * N] + 1
					table.insert(queue, {a, b})
				end
			end
		end
		return dist, queue
	end

	-- heights: nil open, 3 sandbags, 3.4 barrels, 3.6 crate, 10 wall, rock or tree
	local HEIGHT = {bags = 3, barrel = 3.4, crate = 3.6}
	local LAYOUTS = {
		{name = "OUTPOST", walls = 0.014, crate = 0.035, bags = 0.03, barrel = 0.015, tree = 0.02, rock = 0.01},
		{name = "FOREST", walls = 0.004, crate = 0.012, bags = 0.015, barrel = 0.005, tree = 0.11, rock = 0.03},
		{name = "WAREHOUSE", walls = 0.012, crate = 0.11, bags = 0.01, barrel = 0.05, tree = 0, rock = 0},
		{name = "MAZE", walls = 0.045, crate = 0.01, bags = 0.02, barrel = 0.01, tree = 0, rock = 0},
		{name = "FORTRESS", walls = 0.008, crate = 0.025, bags = 0.04, barrel = 0.02, tree = 0.01, rock = 0.01, fort = true},
	}
	local function makeMap(pick)
		N = pick and pick.size or ({29, 33, 37})[math.random(3)]
		local style = LAYOUTS[pick and pick.layout or math.random(#LAYOUTS)]
		while true do
			local map, kind = {solids = {}, buildings = {}, ramped = {}}, {}
			local function set(x, z, k)
				if x > 1 and x < N and z > 1 and z < N then
					map[x + z * N] = HEIGHT[k] or WALL
					kind[x + z * N] = k
				end
			end
			for i = 1, N do
				for _, k in ipairs({i + N, i + N * N, 1 + i * N, N + i * N}) do
					map[k], kind[k] = WALL, "wall"
				end
			end
			for _ = 1, math.floor(N * N * style.walls) do
				local x, z, along = math.random(3, N - 3), math.random(3, N - 3), math.random() < 0.5
				for i = 0, math.random(1, 4) do
					set(x + (along and i or 0), z + (along and 0 or i), "wall")
				end
			end
			for _, name in ipairs({"crate", "bags", "barrel", "tree", "rock"}) do
				for _ = 1, math.floor(N * N * style[name]) do
					local x, z = math.random(2, N - 1), math.random(2, N - 1)
					if not map[x + z * N] then set(x, z, name) end
				end
			end
			local mid = math.ceil(N / 2)
			for dx = -4, 4 do
				for dz = -4, 4 do
					local edge = math.max(math.abs(dx), math.abs(dz))
					if style.fort and edge == 4 and math.abs(dx) > 1 and math.abs(dz) > 1 then
						set(mid + dx, mid + dz, "wall")
					elseif edge <= 2 then -- the middle stays open
						map[mid + dx + (mid + dz) * N], kind[mid + dx + (mid + dz) * N] = nil, nil
					end
				end
			end
			for _, c in ipairs({3, N - 2}) do -- the two bases
				for dx = -1, 1 do
					for dz = -1, 1 do
						map[c + dx + (c + dz) * N], kind[c + dx + (c + dz) * N] = nil, nil
					end
				end
			end
			local dist = flood(map, 3, 3)
			local open, sealed = {}, false
			for x = 2, N - 1 do
				for z = 2, N - 1 do
					if not map[x + z * N] then
						if dist[x + z * N] then table.insert(open, {x, z}) else sealed = true end
					end
				end
			end
			if not sealed then
				local wanted, placed = style.name == "OUTPOST" and 6 or math.random(3, 4), {}
				for _ = 1, 80 do
					if #placed >= wanted then break end
					local bx, bz = math.random(3, N - 6), math.random(3, N - 5)
					local ok = not (bx < 7 and bz < 7) and not (bx > N - 10 and bz > N - 9)
						and not (bx < mid + 3 and bx + 4 > mid - 2 and bz < mid + 3 and bz + 3 > mid - 2)
					for _, o in ipairs(placed) do
						if math.abs(o[1] - bx) < 5 and math.abs(o[2] - bz) < 4 then ok = false end
					end
					if ok then
						table.insert(placed, {bx, bz})
						for x = bx - 1, bx + 4 do
							for z = bz - 1, bz + 3 do
								if x > 1 and x < N and z > 1 and z < N then map[x + z * N], kind[x + z * N] = nil, nil end
							end
						end
						addBuilding(map, bx, bz)
					end
				end
				for i = #open, 1, -1 do
					local c = open[i]
					if map[c[1] + c[2] * N] or insideOf(map, cellPos(c[1], c[2])) then table.remove(open, i) end
				end
				return map, kind, open, style.name
			end
		end
	end

	local function sees(map, a, b)
		local d = b - a
		local steps = math.ceil(d.Magnitude / 0.8)
		for i = 1, steps do
			local p = a + d * (i / steps)
			if heightAt(map, p) > p.Y then return false end
		end
		return true
	end

	local function move(map, p, step) -- slide along anything taller than your feet
		local r = 1.2
		if heightAt(map, p + Vector3.new(step.X + math.sign(step.X) * r, 0, 0), 4) <= p.Y + 1.2 then
			p += Vector3.new(step.X, 0, 0)
		end
		if heightAt(map, p + Vector3.new(0, 0, step.Z + math.sign(step.Z) * r), 4) <= p.Y + 1.2 then
			p += Vector3.new(0, 0, step.Z)
		end
		return p
	end

	local function clearPath(map, a, b)
		local way = (b - a) * Vector3.new(1, 0, 1)
		if way.Magnitude < 0.1 then return true end
		local side = Vector3.new(-way.Unit.Z, 0, way.Unit.X) * 1.2
		for i = 1, math.ceil(way.Magnitude) do
			local q = a + way * (i / math.ceil(way.Magnitude))
			if heightAt(map, q + side, 4) > a.Y + 3.8 or heightAt(map, q - side, 4) > a.Y + 3.8 then return false end
		end
		return true
	end

	function MORE.openQuest()
		MORE.hero = MORE.hero or {level = 1, xp = 0, points = 0, weapon = "Sword", power = 0, hp = 0, speed = 0, ability = "Blast", owned = {Blast = true}, boss = 0}
		local me, rgb = MORE.hero, Color3.fromRGB
		local root = frame(gui, 0, 0, 600, 300, rgb(14, 15, 22), 26)
		root.AnchorPoint, root.Position, root.Active = Vector2.new(0.5, 0.5), MORE.landPos, true
		local scale = new("UIScale", {Scale = math.min(1.3, (gui.AbsoluteSize.X - 24) / 620, (gui.AbsoluteSize.Y - 24) / 320) / 1.175}, root)
		local screen = frame(root, 10, 10, 580, 280, rgb(120, 180, 230), 16)
		screen.ClipsDescendants, root.Visible = true, false
		MORE.turn(true, root, screen, scale.Scale)
		local view = new("ViewportFrame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = rgb(150, 150, 160)}, screen)
		local cam = new("Camera", {FieldOfView = 50}, view)
		view.CurrentCamera = cam
		local hud = label(screen, "", 50, 4, 480, 20, 13, Color3.new(1, 1, 1))
		hud.TextStrokeTransparency = 0
		local panel, world, units, mode, me3, keys, stick, conns = nil, nil, {}, "lobby", nil, {}, Vector2.zero, {}
		local bots, cool = 3, 0
		local lobby, start, menu

		local function part(parent, size, color, shape)
			return new("Part", {Size = size, Color = color, Anchored = true, Material = Enum.Material.SmoothPlastic, Shape = shape or Enum.PartType.Block}, parent)
		end
		local function unit(name, color, pos, size, hp, dmg, weapon, team, kind)
			local u = {name = name, pos = pos, size = size, hp = hp, max = hp, dmg = dmg, weapon = weapon, team = team, kind = kind,
				face = Vector3.new(0, 0, -1), y = 0, vy = 0, cool = 1, swing = 0, slide = 0, cast = 0, walk = 0, dead = 0, kills = 0, parts = {}}
			local skin = kind and color or rgb(240, 200, 160)
			for n, v in pairs({body = {2, 2, 1, color}, head = {1.3, 1.3, 1.3, skin}, la = {0.7, 2, 0.7, skin}, ra = {0.7, 2, 0.7, skin},
				ll = {0.8, 2, 0.8, rgb(45, 45, 60)}, rl = {0.8, 2, 0.8, rgb(45, 45, 60)},
				gear = weapon == "Bow" and {0.25, 3, 0.5, rgb(130, 85, 40)} or {0.25, 0.4, 3, rgb(210, 215, 225)}}) do
				u.parts[n] = part(world, Vector3.new(v[1], v[2], v[3]) * size, v[4])
			end
			if kind == "goblin" or kind == "boss" then
				u.parts.ears = part(world, Vector3.new(2.6, 0.4, 0.3) * size, color)
			end
			table.insert(units, u)
			return u
		end
		-- poses: walking, weapon swing, bow draw, ability spin, slide lean and falling over
		local function animate(u)
			local s, P = u.size, u.parts
			local base = CFrame.lookAt(u.pos, u.pos + u.face) * CFrame.new(0, u.y, 0)
			if u.cast > 0 then base *= CFrame.Angles(0, u.cast * 14, 0) end
			if u.dead > 0 then base *= CFrame.Angles(math.min(u.dead * 4, 1.5), 0, 0)
			elseif u.slide > 0 then base *= CFrame.new(0, -s, 0) * CFrame.Angles(1, 0, 0) end
			local step = math.sin(u.walk * 9) * 0.8
			local function limb(p, x, y, angle)
				p.CFrame = base * CFrame.new(x * s, y * s, 0) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -s, 0)
			end
			P.body.CFrame = base * CFrame.new(0, 3 * s, 0)
			P.head.CFrame = base * CFrame.new(0, 4.7 * s, 0)
			if P.ears then P.ears.CFrame = P.head.CFrame end
			limb(P.ll, -0.5, 2, step)
			limb(P.rl, 0.5, 2, -step)
			local arm = -step
			if u.swing > 0 then arm = u.weapon == "Bow" and 1.6 or 0.2 + u.swing * 9 end
			if u.cast > 0 then arm = 3 end
			limb(P.la, -1.4, 4, u.weapon == "Bow" and u.swing > 0 and 1.6 or step)
			limb(P.ra, 1.4, 4, arm)
			P.gear.CFrame = P.ra.CFrame * CFrame.new(0, -s, u.weapon == "Bow" and 0 or -1.2 * s)
		end
		local function clear()
			if panel then panel:Destroy() panel = nil end
		end
		local function build(ground)
			clear()
			if world then world:Destroy() end
			world, units, stick = new("WorldModel", {}, view), {}, Vector2.zero
			part(world, Vector3.new(90, 1, 90), ground).Position = Vector3.new(0, -0.5, 0)
			for i = 1, 24 do
				local a = i / 24 * math.pi * 2
				part(world, Vector3.new(4, 5 + i % 3 * 2, 4), rgb(110, 110, 125)).Position = Vector3.new(math.cos(a) * 45, 2, math.sin(a) * 45)
			end
		end
		local function hero(pos)
			me3 = unit("You", rgb(60, 130, 240), pos, 1, 100 + me.hp * 25, 20 + me.power * 8 + me.level, me.weapon, "A")
		end
		function lobby()
			mode = "lobby"
			build(rgb(90, 150, 90))
			hero(Vector3.new(0, 0, 14))
			for i, c in ipairs({rgb(230, 70, 70), rgb(160, 90, 240)}) do
				local x = i == 1 and -12 or 12
				local p = part(world, Vector3.new(1, 9, 9), c, Enum.PartType.Cylinder)
				p.CFrame, p.Transparency = CFrame.new(x, 4.5, -8) * CFrame.Angles(0, math.pi / 2, 0), 0.25
			end
		end
		local function box(title)
			clear()
			panel = frame(screen, 130, 24, 320, 232, rgb(25, 27, 40), 14)
			panel.ZIndex = 5
			label(panel, title, 0, 4, 320, 26, 18, Color3.new(1, 1, 1))
		end
		local function option(text, i, fn)
			button(panel, text, 20, 8 + i * 30, 280, 26, rgb(60, 90, 160), fn).TextSize = 13
		end
		local function finish(won)
			mode = "over"
			box(won and "VICTORY!" or "DEFEAT")
			local list = {}
			for _, u in ipairs(units) do table.insert(list, u) end
			table.sort(list, function(a, b) return a.kills > b.kills end)
			local lines = {}
			for i = 1, math.min(#list, 9) do lines[i] = list[i].name .. " - " .. list[i].kills .. " KOs" end
			label(panel, table.concat(lines, "\n"), 0, 34, 320, 160, 13, won and rgb(120, 240, 140) or rgb(255, 130, 130))
			option("Back to lobby", 6, lobby)
		end
		function start(kind)
			mode = kind
			build(kind == "adventure" and rgb(80, 120, 70) or rgb(180, 160, 120))
			hero(Vector3.new(0, 0, 25))
			if kind ~= "adventure" then
				for i = 1, bots do
					local a = i / (bots + 1) * math.pi * 2 + math.pi / 2
					local team = kind == "Teams" and (i % 2 == 0 and "A" or "B") or i
					unit("Bot " .. i, team == "A" and rgb(70, 170, 230) or rgb(220, 80, 70), Vector3.new(math.cos(a) * 25, 0, math.sin(a) * 25),
						1, 100, 12, math.random(2) == 1 and "Sword" or "Bow", team)
				end
			end
		end
		function menu(kind)
			mode = "menu"
			if kind == "pvp" then
				box("PvP Portal")
				option("Bots: " .. bots .. "  (tap to change, max 8)", 1, function() bots = bots % 8 + 1 menu("pvp") end)
				option("Free For All - first to 5 KOs", 2, function() start("FFA") end)
				option("Teams - first team to 10 KOs", 3, function() start("Teams") end)
				option("Last Stand - one life each", 4, function() start("Last Stand") end)
				option("Back", 6, lobby)
				return
			end
			box("Level " .. me.level .. "  |  Skill points " .. me.points)
			local function buy(text, i, key)
				option(text, i, function()
					if me.points > 0 then me.points -= 1 me[key] += 1 end
					menu("shop")
				end)
			end
			option("Start adventure", 1, function() start("adventure") end)
			option("Weapon slot: " .. me.weapon, 2, function() me.weapon = me.weapon == "Sword" and "Bow" or "Sword" menu("shop") end)
			buy("Upgrade weapon +" .. me.power, 3, "power")
			buy("Skill: health +" .. me.hp, 4, "hp")
			buy("Skill: speed +" .. me.speed, 5, "speed")
			local nextOne = {Blast = "Heal", Heal = "Dash", Dash = "Blast"}
			option("Ability slot: " .. me.ability .. " (tap for next, unlock 1pt)", 6, function()
				local n = nextOne[me.ability]
				if not me.owned[n] then
					if me.points < 1 then n = "Blast" else me.points -= 1 me.owned[n] = true end
				end
				me.ability = n
				menu("shop")
			end)
		end
		local function hit(a, t, dmg)
			if t.dead > 0 or t.slide > 0 then return end
			t.hp -= dmg
			if t.hp > 0 then return end
			t.dead, a.kills = 0.01, a.kills + 1
			if mode == "adventure" and a == me3 then
				me.xp += t.kind == "boss" and 200 or 25
				if t.kind == "boss" then me.boss += 1 end
				while me.xp >= 40 + me.level * 10 do
					me.xp -= 40 + me.level * 10
					me.level += 1
					me.points += 1
				end
			end
		end
		local function foes(u)
			local best, far = nil, math.huge
			for _, t in ipairs(units) do
				local d = (t.pos - u.pos).Magnitude
				if t.team ~= u.team and t.dead == 0 and d < far then best, far = t, d end
			end
			return best, far
		end
		local function attack(u)
			if u.cool > 0 or u.dead > 0 or mode == "lobby" then return end
			local t, d = foes(u)
			local bow = u.weapon == "Bow"
			u.cool, u.swing = bow and 0.8 or 0.5, 0.3
			new("Sound", {SoundId = "rbxasset://sounds/swordslash.wav", Volume = u == me3 and 0.6 or 0.15, PlayOnRemove = true}, screen):Destroy()
			if not t or d > (bow and 35 or 4 + 2 * u.size) then return end
			u.face = ((t.pos - u.pos) * Vector3.new(1, 0, 1)).Unit
			if bow then
				local arrow = part(world, Vector3.new(0.2, 0.2, 2), rgb(255, 230, 120))
				arrow.CFrame = CFrame.lookAt(u.pos + Vector3.new(0, 3, 0), t.pos + Vector3.new(0, 3, 0))
				glide(arrow, {CFrame = arrow.CFrame.Rotation + t.pos + Vector3.new(0, 3, 0)}, 0.15)
				task.delay(0.16, function() arrow:Destroy() end)
			end
			hit(u, t, u.dmg)
		end
		local function jump(u) if u.y == 0 and u.dead == 0 then u.vy = 25 end end
		local function slide(u) if u.slide <= 0 and u.dead == 0 then u.slide = 0.45 end end
		local function ability(u, name)
			if u.dead > 0 or mode == "lobby" then return end
			u.cast = 0.45
			if name == "Heal" then u.hp = math.min(u.max, u.hp + u.max * 0.5)
			elseif name == "Dash" then u.pos += u.face * 14
			else
				local ball = part(world, Vector3.one, rgb(255, 170, 60), Enum.PartType.Ball)
				ball.Position, ball.Transparency = u.pos + Vector3.new(0, 3, 0), 0.4
				glide(ball, {Size = Vector3.one * 22, Transparency = 1}, 0.4)
				task.delay(0.4, function() ball:Destroy() end)
				for _, t in ipairs(units) do
					if t.team ~= u.team and (t.pos - u.pos).Magnitude < 11 then hit(u, t, u.dmg * 2) end
				end
			end
		end
		local function special()
			if cool <= 0 then cool = 6 ability(me3, me.ability) end
		end

		-- controls
		local pad = button(screen, "MOVE", 16, 180, 84, 84, rgb(40, 40, 55), function() end)
		local finger
		pad.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then finger = i end
		end)
		table.insert(conns, UIS.InputChanged:Connect(function(i)
			if finger and (i == finger or i.UserInputType == Enum.UserInputType.MouseMovement) then
				local v = (Vector2.new(i.Position.X, i.Position.Y) - pad.AbsolutePosition - pad.AbsoluteSize / 2) / (pad.AbsoluteSize.X / 2)
				stick = v.Magnitude > 1 and v.Unit or v
			end
		end))
		table.insert(conns, UIS.InputEnded:Connect(function(i)
			if i == finger or i.UserInputType == Enum.UserInputType.MouseButton1 then finger, stick = nil, Vector2.zero end
			keys[i.KeyCode] = nil
		end))
		local skill
		for _, b in ipairs({{"ATTACK", 504, 196, 66, function() attack(me3) end}, {"JUMP", 512, 130, 54, function() jump(me3) end},
			{"SLIDE", 436, 212, 54, function() slide(me3) end}, {"SKILL", 440, 148, 54, special}}) do
			skill = button(screen, b[1], b[2], b[3], b[4], b[4], rgb(200, 80, 60), b[5])
			skill.TextSize = 11
		end
		local binds = {[Enum.KeyCode.F] = function() attack(me3) end, [Enum.KeyCode.Space] = function() jump(me3) end,
			[Enum.KeyCode.C] = function() slide(me3) end, [Enum.KeyCode.E] = special}
		table.insert(conns, UIS.InputBegan:Connect(function(i)
			keys[i.KeyCode] = true
			if binds[i.KeyCode] then binds[i.KeyCode]() end
		end))
		button(screen, "X", 544, 6, 30, 26, rgb(180, 50, 50), function()
			runCleanups()
			content:ClearAllChildren()
			openHome()
		end)

		local controls = getControls()
		if controls then controls:Disable() end
		lobby()
		table.insert(conns, game:GetService("RunService").RenderStepped:Connect(function(dt)
			cool = math.max(0, cool - dt)
			skill.Text = cool > 0 and math.ceil(cool) or me.ability:upper()
			local playing = mode ~= "menu" and mode ~= "over"
			local enemies, rivals, best = 0, {}, 0
			for i = #units, 1, -1 do
				local u = units[i]
				if playing then
					u.cool, u.swing, u.slide, u.cast = u.cool - dt, u.swing - dt, u.slide - dt, u.cast - dt
					u.vy -= 70 * dt
					u.y = math.max(0, u.y + u.vy * dt)
					local move = Vector3.zero
					if u.dead > 0 then
						u.dead += dt
					elseif u == me3 then
						local k = Enum.KeyCode
						move = Vector3.new(stick.X + (keys[k.D] and 1 or 0) - (keys[k.A] and 1 or 0), 0, stick.Y + (keys[k.S] and 1 or 0) - (keys[k.W] and 1 or 0))
					else
						local t, d = foes(u)
						if t then
							local to = (t.pos - u.pos) * Vector3.new(1, 0, 1)
							if d > (u.weapon == "Bow" and 20 or 3 + u.size) then move = to.Unit * 0.7 else attack(u) end
							if to.Magnitude > 0 then u.face = to.Unit end
							if math.random() < dt * 0.15 then (math.random(2) == 1 and jump or slide)(u) end
							if (not u.kind or u.kind == "boss") and d < 10 and math.random() < dt * 0.12 then ability(u, "Blast") end
						end
					end
					if move.Magnitude > 0.1 then u.face, u.walk = move.Unit, u.walk + dt end
					local speed = (u == me3 and 16 + me.speed * 2 or 13) * (u.slide > 0 and 2 or 1)
					if u.slide > 0 then move = u.face end
					u.pos += move * speed * dt
					if u.pos.Magnitude > 41 then u.pos = u.pos.Unit * 41 end
				end
				animate(u)
				-- respawns in FFA and Teams; monsters vanish
				if u.dead > 2 and u.kind then
					for _, p in pairs(u.parts) do p:Destroy() end
					table.remove(units, i)
				elseif u.dead > 2 and (mode == "FFA" or mode == "Teams") then
					u.dead, u.hp, u.pos = 0, u.max, Vector3.new(math.random(-30, 30), 0, math.random(-30, 30))
				end
			end
			for _, u in ipairs(units) do
				if u.team ~= "A" and u.dead == 0 then enemies += 1 end
				rivals[u.team] = (rivals[u.team] or 0) + u.kills
				if u.team ~= "A" then best = math.max(best, u.kills) end
			end
			if mode == "lobby" then
				hud.Text = "LOBBY: walk into the red portal (PvP) or purple portal (Adventure)"
				if (me3.pos - Vector3.new(-12, 0, -8)).Magnitude < 4 then menu("pvp")
				elseif (me3.pos - Vector3.new(12, 0, -8)).Magnitude < 4 then menu("shop") end
			elseif mode == "adventure" then
				hud.Text = "LV " .. me.level .. "  XP " .. me.xp .. "  HP " .. math.ceil(math.max(0, me3.hp))
				local at = Vector3.new(math.random(-30, 30), 0, -30)
				if me3.dead > 1 then finish(false)
				elseif me.level >= (me.boss + 1) * 10 then
					local boss
					for _, u in ipairs(units) do
						if u.kind == "boss" then boss = u end
					end
					if not boss then
						unit("Boss", rgb(150, 30, 40), at, 2.4, 500 + me.boss * 400, 22 + me.boss * 8, "Sword", "B", "boss")
						end
				elseif enemies < 4 then
					local goblin = math.random(2) == 1
					unit(goblin and "Goblin" or "Monster", goblin and rgb(90, 170, 60) or rgb(130, 80, 170), at,
						goblin and 0.7 or 1.2, 40 + me.level * 5, 4 + me.level, "Sword", "B", goblin and "goblin" or "monster")
				end
			elseif playing then
				hud.Text = mode .. "  |  HP " .. math.ceil(math.max(0, me3.hp)) .. "  |  Your KOs " .. me3.kills
				if mode == "Last Stand" then
					if me3.dead > 1 then finish(false) elseif enemies == 0 then finish(true) end
				elseif mode == "Teams" then
					if (rivals.A or 0) >= 10 then finish(true) elseif (rivals.B or 0) >= 10 then finish(false) end
				elseif me3.kills >= 5 then finish(true)
				elseif best >= 5 then finish(false) end
			end
			cam.CFrame = CFrame.lookAt(me3.pos + Vector3.new(0, 22, 30), me3.pos + Vector3.new(0, 2, 0))
		end))
		onCleanup(function()
			for _, c in ipairs(conns) do c:Disconnect() end
			if controls then controls:Enable() end
			if gui.Enabled and not MORE.hiding then
				MORE.turn(false, root, screen, scale.Scale)
			else
				if MORE.finish then MORE.finish() end
				root:Destroy()
				phone.Visible = true
			end
		end)
	end

	function MORE.openRunner(car)
		local rgb, V = Color3.fromRGB, Vector3.new
		local root = frame(gui, 0, 0, 600, 300, rgb(14, 15, 22), 26)
		root.AnchorPoint, root.Position, root.Active = Vector2.new(0.5, 0.5), MORE.landPos, true
		local scale = new("UIScale", {Scale = math.min(1.3, (gui.AbsoluteSize.X - 24) / 620, (gui.AbsoluteSize.Y - 24) / 320) / 1.175}, root)
		local screen = frame(root, 10, 10, 580, 280, Color3.new(1, 1, 1), 16)
		screen.ClipsDescendants, screen.Active, root.Visible = true, true, false
		new("UIGradient", {Rotation = 90, Color = car and ColorSequence.new(rgb(20, 5, 50), rgb(255, 90, 130))
			or ColorSequence.new(rgb(60, 140, 255), rgb(215, 240, 255))}, screen)
		MORE.turn(true, root, screen, scale.Scale)
		local view = new("ViewportFrame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = rgb(160, 160, 170)}, screen)
		local cam = new("Camera", {FieldOfView = 70}, view)
		view.CurrentCamera = cam
		local hud = label(screen, "", 50, 4, 440, 20, 14, Color3.new(1, 1, 1))
		local note = label(screen, "", 40, 28, 500, 22, 15, rgb(255, 230, 90))
		hud.TextStrokeTransparency, note.TextStrokeTransparency = 0, 0
		local world, panel, me, menu
		local mode, clock, noteTime, bots, laps, level = "menu", 0, 0, 3, 3, 2
		local keys, conns, controlsList = {}, {}, {}
		local first, camYaw, camPitch, lookOffset = false, 0, -0.3, 0
		local stickInput, lookInput, lookLast, jumpAt = nil, nil, nil, -1
		local stickX, stickY, nitroHeld = 0, 0, false
		local function notify(text) note.Text, noteTime = text, 2.5 end
		local function sfx(name, volume, pitch)
			new("Sound", {SoundId = "rbxasset://sounds/" .. name, Volume = volume or 0.6, PlaybackSpeed = pitch or 1, PlayOnRemove = true}, screen):Destroy()
		end
		local function part(size, color, cf, neon)
			return new("Part", {Size = size, Color = color, CFrame = cf or CFrame.new(), Anchored = true,
				Material = neon and Enum.Material.Neon or Enum.Material.SmoothPlastic}, world)
		end

		---------------- controls: stick to move, drag to turn the camera
		local base = frame(screen, 14, 176, 90, 90, rgb(30, 30, 50), 45)
		local knob = frame(base, 27, 27, 36, 36, Color3.new(1, 1, 1), 18)
		base.BackgroundTransparency, knob.BackgroundTransparency, base.Active = 0.45, 0.25, true
		table.insert(controlsList, base)
		local function pointer(i)
			return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
		end
		local function moveStick(pos)
			local r = base.AbsoluteSize.X / 2
			local d = (Vector2.new(pos.X, pos.Y) - base.AbsolutePosition - Vector2.new(r, r)) / r
			if d.Magnitude > 1 then d = d.Unit end
			stickX, stickY = d.X, -d.Y
			knob.Position = UDim2.fromOffset(27 + d.X * 30, 27 + d.Y * 30)
		end
		base.InputBegan:Connect(function(i)
			if pointer(i) then stickInput = i moveStick(i.Position) end
		end)
		screen.InputBegan:Connect(function(i)
			if not (pointer(i) or i.UserInputType == Enum.UserInputType.MouseButton2) then return end
			if panel then return end
			for _, c in ipairs(controlsList) do
				local p, s = c.AbsolutePosition, c.AbsoluteSize
				if i.Position.X >= p.X and i.Position.X <= p.X + s.X and i.Position.Y >= p.Y and i.Position.Y <= p.Y + s.Y then return end
			end
			lookInput, lookLast = i, i.Position
		end)
		table.insert(conns, UIS.InputChanged:Connect(function(i)
			local mouse = i.UserInputType == Enum.UserInputType.MouseMovement
			if stickInput and (i == stickInput or (mouse and stickInput.UserInputType == Enum.UserInputType.MouseButton1)) then
				moveStick(i.Position)
			elseif lookInput and (i == lookInput or (mouse and lookInput.UserInputType ~= Enum.UserInputType.Touch)) then
				local d = i.Position - lookLast
				lookLast = i.Position
				if car and first then lookOffset = math.clamp(lookOffset - d.X * 0.008, -2.6, 2.6)
				else camYaw -= d.X * 0.008 end
				camPitch = math.clamp(camPitch - d.Y * 0.006, -1.2, 0.6)
			end
		end))
		local function toggleView()
			first, lookOffset = not first, 0
			notify(first and "First person (shift lock on)" or "Third person (shift lock on)")
			if car then notify(first and "Cockpit view (locked to car)" or "Chase view (free camera)") end
		end
		local function tap(text, x, y, w, h, fn)
			local b = button(screen, text, x, y, w, h, rgb(30, 30, 50), function() end)
			b.BackgroundTransparency, b.TextSize = 0.3, 13
			b.InputBegan:Connect(function(i) if pointer(i) then fn(true, i) end end)
			table.insert(controlsList, b)
			return b
		end
		tap("VIEW", 500, 40, 72, 30, toggleView)
		local nitroInput
		if car then tap("NITRO", 502, 208, 68, 60, function(_, i) nitroHeld, nitroInput = true, i end)
		else tap("JUMP", 502, 208, 68, 60, function() jumpAt = os.clock() end) end
		table.insert(conns, UIS.InputEnded:Connect(function(i)
			keys[i.KeyCode] = nil
			local mouse = i.UserInputType == Enum.UserInputType.MouseButton1
			if stickInput and (i == stickInput or mouse) then
				stickInput, stickX, stickY = nil, 0, 0
				knob.Position = UDim2.fromOffset(27, 27)
			end
			if lookInput and (i == lookInput or mouse or i.UserInputType == Enum.UserInputType.MouseButton2) then lookInput = nil end
			if nitroInput and (i == nitroInput or mouse) then nitroHeld, nitroInput = false, nil end
		end))
		table.insert(conns, UIS.InputBegan:Connect(function(i)
			keys[i.KeyCode] = true
			if i.KeyCode == Enum.KeyCode.Space then jumpAt = os.clock() end
			if i.KeyCode == Enum.KeyCode.V then toggleView() end
		end))
		local function axis()
			local x = stickX + (keys[Enum.KeyCode.D] and 1 or 0) - (keys[Enum.KeyCode.A] and 1 or 0)
			local y = stickY + (keys[Enum.KeyCode.W] and 1 or 0) - (keys[Enum.KeyCode.S] and 1 or 0)
			return math.clamp(x, -1, 1), math.clamp(y, -1, 1)
		end

		---------------- menus
		local function box(title, sub)
			if panel then panel:Destroy() end
			panel = frame(screen, 110, 14, 360, 252, Color3.new(1, 1, 1), 18)
			panel.ZIndex, panel.Active = 5, true
			new("UIGradient", {Rotation = 70, Color = ColorSequence.new(car and rgb(70, 15, 90) or rgb(20, 80, 130), rgb(10, 10, 24))}, panel)
			label(panel, title, 0, 6, 360, 30, 26, Color3.new(1, 1, 1)).Font = Enum.Font.GothamBlack
			label(panel, sub or "", 10, 38, 340, 18, 12, rgb(200, 220, 255))
		end
		local function option(text, i, fn)
			button(panel, text, 30, 32 + i * 34, 300, 30, car and rgb(180, 40, 140) or rgb(30, 140, 110), fn).TextSize = 14
		end
		local function finish(title, lines)
			mode = "over"
			box(title, "GAME RESULTS")
			label(panel, table.concat(lines, "\n"), 10, 58, 340, 150, 12, Color3.new(1, 1, 1))
			option("Play again", 5, menu)
			sfx("electronicpingshort.wav", 0.8)
		end
		local fx, streaks = {}, {}
		local function puff(pos, vel, size, color, life, fall)
			if #fx >= 120 then return end
			local p = part(Vector3.new(size, size, size), color, CFrame.new(pos), true)
			table.insert(fx, {p = p, v = vel, s = size, t = life, life = life, fall = fall or 0})
		end
		local function burst(pos, color, n, power)
			for _ = 1, n do
				puff(pos, Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5) * power, 0.7, color, 0.5, 30)
			end
		end
		local tint = Color3.new(1, 1, 1)
		local function flash(color) tint = color end
		local function effects(dt, speed)
			tint = tint:Lerp(Color3.new(1, 1, 1), math.min(1, dt * 4))
			view.ImageColor3 = tint
			for i = #fx, 1, -1 do
				local f = fx[i]
				f.t -= dt
				if f.t <= 0 then
					f.p:Destroy()
					table.remove(fx, i)
				else
					f.v -= Vector3.new(0, f.fall * dt, 0)
					local s = f.s * f.t / f.life
					f.p.Size = Vector3.new(s, s, s)
					f.p.CFrame += f.v * dt
				end
			end
			-- speed lines that rush past the camera
			for _, l in ipairs(streaks) do
				l.z += dt * speed * 2
				if l.z > 0 then l.z, l.x, l.y = -60 - math.random() * 40, (math.random() < 0.5 and -1 or 1) * (8 + math.random() * 9), math.random() * 16 - 7 end
				l.p.CFrame = cam.CFrame * CFrame.new(l.x, l.y, l.z)
				l.p.Transparency = speed > 28 and 0.45 or 1
			end
		end
		local function reset(kind)
			table.clear(fx)
			table.clear(streaks)
			view.ImageColor3, tint = Color3.new(1, 1, 1), Color3.new(1, 1, 1)
			if panel then panel:Destroy() panel = nil end
			if world then world:Destroy() end
			world = new("WorldModel", {}, view)
			mode, clock, jumpAt = kind, 0, -1
			camYaw, camPitch, lookOffset = 0, -0.3, 0
			for _ = 1, 14 do
				local p = part(Vector3.new(0.12, 0.12, 6), Color3.new(1, 1, 1), nil, true)
				p.Transparency = 1
				table.insert(streaks, {p = p, x = 10, y = 0, z = -math.random() * 90})
			end
		end
		local function turnToward(a, b, k)
			return a + ((b - a + math.pi) % (math.pi * 2) - math.pi) * math.min(1, k)
		end

		local step, start
		if not car then
			---------------- SKY SPRINT: highway parkour
			local RUN, GRAVITY, JUMP = 34, 110, 40 -- the death wall also moves at RUN
			local plats, rivals, goal = {}, {}, nil
			local skin, LAVA = rgb(240, 200, 160), rgb(255, 80, 20)
			local heading, bend, bendLeft = 0, 0, 0
			local function fwd(yaw) return V(-math.sin(yaw), 0, -math.cos(yaw)) end
			local function side(yaw) return V(math.cos(yaw), 0, -math.sin(yaw)) end
			local function inside(q, p) -- sideways and forward distance from a deck's middle
				local rel = p - V(q.x, p.Y, q.z)
				return rel:Dot(side(q.yaw)), rel:Dot(fwd(q.yaw))
			end
			local function at(q, along, across, up) -- a point measured from the start of a deck
				return V(q.x, q.y + (up or 0), q.z) + fwd(q.yaw) * (along - q.d / 2) + side(q.yaw) * (across or 0)
			end
			local function deck(q, size, color, along, across, up, neon)
				local p = part(size, color, CFrame.new(at(q, along, across, up)) * CFrame.Angles(0, q.yaw, 0), neon)
				table.insert(q.parts, p)
				return p
			end
			local function road(gap, d, w, rise, shift)
				local last = plats[#plats]
				local y = math.max(0, (last and last.y or 0) + rise)
				local start = V(0, 0, 0)
				if last then start = at(last, last.d + gap, shift or 0) end
				local mid = start + fwd(heading) * (d / 2)
				local q = {x = mid.X, y = y, z = mid.Z, w = w, d = d, yaw = heading, parts = {}, bricks = {},
					n = #plats + 1, s0 = last and last.s0 + last.d + gap or 0}
				deck(q, V(w, 1.5, d + 1.5), rgb(55, 58, 72), d / 2, 0, -0.75)
				for s = -1, 1, 2 do deck(q, V(0.5, 0.3, d + 1.5), rgb(0, 230, 255), d / 2, s * (w / 2 - 0.25), 0.1, true) end
				for z = 3, d - 3, 8 do deck(q, V(0.4, 0.1, 3), rgb(255, 225, 60), z, 0, 0.06, true) end
				table.insert(plats, q)
				return q
			end
			local function lavaBrick(q, along, across, width)
				deck(q, V(width, 2.4, 2), LAVA, along, across, 1.2, true)
				for x = -width / 2 + 2, width / 2 - 1, 3 do deck(q, V(0.2, 2.5, 2.1), rgb(90, 20, 10), along, across + x, 1.2) end
				table.insert(q.bricks, {along = along, across = across, w = width})
			end
			local function turnRoad() -- long sweeping bends, never doubling back
				if bendLeft <= 0 then
					bend = ({-0.14, -0.09, 0, 0.09, 0.14})[math.random(5)]
					bendLeft = math.random(3, 6)
				end
				bendLeft -= 1
				if math.abs(heading + bend) > 1.3 then bend = -bend end
				heading += bend
			end
			local function addSection()
				local hard = math.min(1, #plats / 50)
				local pick = math.random(6)
				turnRoad()
				if pick == 1 then -- highway curve
					for _ = 1, 4 do turnRoad() road(0, 12, 11, 0) end
				elseif pick == 2 then -- long jump
					road(12 + 5 * hard + math.random() * 2, 30, 10, ({-3, 0, 2})[math.random(3)])
				elseif pick == 3 then -- lava bricks: jump them or run around
					local q = road(9, 52, 12, 0)
					lavaBrick(q, 14, -3, 6)
					lavaBrick(q, 28, 0, 12)
					lavaBrick(q, 42, 3, 6)
				elseif pick == 4 then -- ladder or truss up to a higher road
					local low = road(8, 20, 10, 0)
					local q = road(0, 34, 10, 10)
					q.ladder = low.y
					local color = math.random() < 0.5 and rgb(230, 150, 40) or rgb(170, 180, 200)
					for x = -4, 4, 4 do deck(q, V(0.5, 11, 0.5), color, -0.4, x, -4.5) end
					for h = -9, 0, 1.5 do deck(q, V(8.5, 0.3, 0.3), color, -0.4, 0, h) end
				elseif pick == 5 then -- stepping stones over lava
					for i = 1, 3 do
						local q = road(10 + 3 * hard, 7, 7 - 1.5 * hard, ({0, 1.5, 2.5})[math.random(3)], i % 2 == 0 and -4 or 4)
						deck(q, V(16, 0.5, 16), LAVA, 3.5, 0, -9, true)
					end
					road(11, 26, 10, -3)
				else -- boost straight
					local q = road(10, 40, 10, -2)
					q.boost = 14
					for i = 0, 2 do deck(q, V(7, 0.2, 1.5), rgb(60, 255, 120), 12 + i * 3, 0, 0.12, true) end
				end
			end
			local function findRoad(s) -- the deck at a distance along the highway
				for i = #plats, 1, -1 do
					if plats[i].s0 <= s then return plats[i], plats[i + 1] end
				end
				return plats[1], plats[2]
			end
			local function body(color, lane)
				local r = {pos = V(0, 0, 0), vy = 0, yaw = 0, walk = 0, move = 0, s = 24, lane = lane, parts = {}}
				local function add(name, size, c) r.parts[name] = part(size, c) end
				add("torso", V(1.9, 2, 1), color)
				add("head", V(1.3, 1.3, 1.3), skin)
				for s = -1, 1, 2 do
					add("thigh" .. s, V(0.75, 1.1, 0.75), rgb(50, 50, 70))
					add("shin" .. s, V(0.65, 1.1, 0.65), rgb(30, 30, 45))
					add("arm" .. s, V(0.6, 1.1, 0.6), color)
					add("hand" .. s, V(0.5, 1.1, 0.5), skin)
				end
				return r
			end
			local function show(r, hidden)
				local m = r.move
				local bob = r.air and 0 or math.abs(math.sin(r.walk)) * 0.35 * m
				local base = CFrame.new(r.pos + V(0, bob, 0)) * CFrame.Angles(0, r.yaw, 0)
				local hip = base * CFrame.new(0, 2.2, 0)
				local chest = hip * CFrame.Angles(r.climb and 0 or -0.28 * m, 0, 0)
				local p = r.parts
				local function place(name, cf)
					p[name].CFrame = cf
					p[name].Transparency = hidden and 1 or 0
				end
				place("torso", chest * CFrame.new(0, 1, 0))
				place("head", chest * CFrame.new(0, 2.7, 0))
				for s = -1, 1, 2 do
					local swing = math.sin(r.walk) * s * m
					local leg, knee = swing * 1.1, -(0.25 + math.max(0, math.cos(r.walk) * s) * 1.5) * m
					local arm, elbow = -swing * 1.2, 0.2 + 1.2 * m
					if r.climb then
						leg, knee, arm, elbow = 0.6 + swing * 0.5, -1.1, 2.6 + swing * 0.4, 0.3
					elseif r.air then
						leg, knee, arm, elbow = s == 1 and 1.2 or -0.4, -1.3, s == 1 and -0.8 or 1.6, 1
					end
					local thigh = hip * CFrame.new(s * 0.5, 0, 0) * CFrame.Angles(leg, 0, 0)
					place("thigh" .. s, thigh * CFrame.new(0, -0.55, 0))
					place("shin" .. s, thigh * CFrame.new(0, -1.1, 0) * CFrame.Angles(knee, 0, 0) * CFrame.new(0, -0.55, 0))
					local upper = chest * CFrame.new(s * 1.3, 1.9, 0) * CFrame.Angles(arm, 0, 0)
					place("arm" .. s, upper * CFrame.new(0, -0.5, 0))
					place("hand" .. s, upper * CFrame.new(0, -1, 0) * CFrame.Angles(elbow, 0, 0) * CFrame.new(0, -0.5, 0))
				end
			end
			local wallS, wallParts, safe, coyote, prog, boost, started, dustAt
			function start(kind)
				reset(kind)
				plats, rivals, heading, bendLeft = {}, {}, 0, 0
				road(0, 48, 14, 0)
				goal = nil
				if kind == "race" then
					for _ = 1, laps * 6 do addSection() end
					local q = road(8, 30, 14, 0)
					deck(q, V(14, 0.3, 4), rgb(255, 215, 40), 8, 0, 0.15, true)
					goal = q.n
				else
					for _ = 1, 6 do addSection() end
				end
				safe, coyote, prog, boost, started, dustAt, wallS = plats[1], 0, 24, 0, false, 0, -22
				me = body(rgb(50, 140, 255), 0)
				me.pos = at(plats[1], 24)
				for i = 1, bots do
					local r = body(Color3.fromHSV(i / 8, 0.8, 1), (i % 2 == 0 and 1 or -1) * math.ceil(i / 2) * 1.6)
					r.name, r.pos = "Bot " .. i, at(plats[1], 24, r.lane)
					table.insert(rivals, r)
				end
				wallParts = {}
				if not goal then
					for i = 0, 8 do
						local p = part(V(i == 0 and 46 or 5, i == 0 and 30 or 8, 1), i == 0 and rgb(255, 30, 20) or rgb(255, 160, 30), nil, true)
						p.Transparency = i == 0 and 0.45 or 0.2
						wallParts[i] = p
					end
				end
				notify(goal and "Race to the gold line!" or "RUN! The wall is as fast as you")
			end
			local function die()
				sfx("uuhhh.mp3", 1)
				burst(me.pos + V(0, 2, 0), LAVA, 24, 30)
				flash(rgb(255, 80, 60))
				if goal then
					me.pos, me.vy, boost = at(safe, 2), 0, 0
					camYaw = safe.yaw
					notify("Ouch! Back to the last checkpoint")
					return
				end
				local reached = math.floor(prog)
				local best = MORE.best or 0
				MORE.best = math.max(best, reached)
				finish(reached > best and "NEW HIGHSCORE!" or "YOU DIED",
					{"You reached " .. reached .. " studs", "Highscore: " .. MORE.best})
			end
			local function rival(r, dt)
				r.s += RUN * ({0.76, 0.85, 0.93})[level] * dt
				local q, nxt = findRoad(r.s)
				local along = r.s - q.s0
				local p = at(q, math.min(along, q.d), r.lane)
				r.air, r.climb = false, false
				if along > q.d and nxt then -- jumping the gap
					local k = math.clamp((along - q.d) / math.max(0.1, nxt.s0 - q.s0 - q.d), 0, 1)
					p = p:Lerp(at(nxt, 0, r.lane), k) + V(0, math.sin(k * math.pi) * 5, 0)
					r.air = true
				end
				if nxt and nxt.ladder and q.s0 + q.d - r.s < 5 and along <= q.d then
					local k = 1 - (q.d - along) / 5
					p += V(0, (nxt.y - q.y) * k, 0)
					r.climb = true
				end
				for _, h in ipairs(q.bricks) do
					local near = math.abs(along - h.along)
					if near < 6 then p += V(0, (1 - (near / 6) ^ 2) * 5, 0) r.air = true end
				end
				r.pos, r.yaw, r.move = p, q.yaw, 1
				r.walk += dt * 15
				if goal and q.n >= goal and not r.done then r.done = true notify(r.name .. " finished!") end
				if r.done then r.s, r.move = plats[goal].s0 + 10, 0 end
			end
			function step(dt)
				local speed = 0
				if mode == "race" or mode == "endless" then
					clock += dt
					local ix, iy = axis()
					local flat = CFrame.Angles(0, camYaw, 0)
					local dir = flat.LookVector * iy + flat.RightVector * ix
					if dir.Magnitude > 1 then dir = dir.Unit end
					if dir.Magnitude > 0.1 then started = true end
					boost = math.max(0, boost - dt)
					speed = dir.Magnitude * RUN * (boost > 0 and 1.4 or 1)
					local old, now = me.pos, os.clock()
					if now - jumpAt < 0.15 and now - coyote < 0.12 then
						me.vy, jumpAt, coyote = JUMP, -1, 0
						burst(old, rgb(220, 230, 255), 6, 10)
						sfx("action_jump.mp3")
					end
					me.vy -= GRAVITY * dt
					local p = old + dir * speed * dt + V(0, me.vy * dt, 0)
					local landed = false
					for i = math.max(1, safe.n - 2), math.min(#plats, safe.n + 4) do
						local q = plats[i]
						local x, f = inside(q, p)
						if me.vy <= 0 and old.Y >= q.y - 0.05 and p.Y <= q.y
							and math.abs(x) <= q.w / 2 + 0.7 and math.abs(f) <= q.d / 2 + 0.8 then
							p, me.vy, coyote, safe, landed = V(p.X, q.y, p.Z), 0, now, q, true
							break
						end
					end
					me.climb = false
					local up = plats[safe.n + 1]
					if up and up.ladder then
						local x, f = inside(up, p)
						local past = f + up.d / 2
						if past > -1.8 and past < 2 and math.abs(x) <= up.w / 2 + 1 and p.Y < up.y and p.Y > up.ladder - 3 then
							p -= fwd(up.yaw) * (past + 0.8)
							p = V(p.X, old.Y + RUN * dt, p.Z)
							me.vy, me.climb = 0, true
							if p.Y >= up.y then
								p = V(p.X, up.y, p.Z) + fwd(up.yaw) * 2.5
								safe, coyote, me.climb = up, now, false
							end
						end
					end
					if landed and me.air then burst(p, rgb(220, 230, 255), 8, 12) end
					me.air = not landed and not me.climb
					me.pos, me.yaw = p, camYaw
					me.move = math.min(1, dir.Magnitude)
					me.walk += me.move * dt * (me.climb and 12 or 15)
					if landed and speed > 10 and now - dustAt > 0.07 then
						dustAt = now
						puff(p + V(0, 0.3, 0), V(0, 3, 0), boost > 0 and 1.1 or 0.6, boost > 0 and rgb(60, 255, 120) or rgb(230, 230, 240), 0.35)
					end
					local x, f = inside(safe, p)
					prog = safe.s0 + math.clamp(f + safe.d / 2, 0, safe.d + 25)
					if landed and safe.boost and math.abs(f + safe.d / 2 - safe.boost) < 4 and boost < 1 then
						boost = 1.6
						flash(rgb(150, 255, 180))
						sfx("electronicpingshort.wav", 0.6, 1.4)
					end
					if not lookInput and me.move > 0.3 then -- camera follows the bends
						camYaw = turnToward(camYaw, safe.yaw, dt * 2.5)
					end
					local burned = false
					for _, h in ipairs(safe.bricks) do
						if p.Y < safe.y + 2.3 and math.abs(x - h.across) < h.w / 2 + 0.4 and math.abs(f + safe.d / 2 - h.along) < 1.4 then burned = true end
						if math.random() < dt * 3 then puff(at(safe, h.along, h.across, 2.5), V(0, 6, 0), 0.5, rgb(255, 190, 40), 0.6) end
					end
					while not goal and plats[#plats].s0 < prog + 260 do addSection() end
					for _, r in ipairs(rivals) do rival(r, dt) end
					if not goal then
						if started then wallS = math.max(wallS + RUN * dt, prog - 80) end
						local q = findRoad(wallS)
						local cf = CFrame.new(at(q, wallS - q.s0, 0, p.Y - q.y + 4)) * CFrame.Angles(0, q.yaw, 0)
						wallParts[0].CFrame = cf
						for i = 1, 8 do
							wallParts[i].CFrame = cf * CFrame.new((i - 4.5) * 5.5, -8 + math.sin(clock * 9 + i * 2) * 4, -0.8)
						end
						for _, o in ipairs(plats) do
							if not o.gone and o.s0 + o.d < wallS - 8 then
								for _, piece in ipairs(o.parts) do piece:Destroy() end
								o.gone = true
							end
						end
					end
					local low = safe.y
					if up then low = math.min(low, up.y) end
					if burned or p.Y < low - 14 or (not goal and wallS >= prog) then die()
					elseif goal and safe.n >= goal then
						finish("YOU WIN!", {string.format("Finished in %.1fs", clock)})
					end
					hud.Text = goal and string.format("%d%%   %.1fs", math.min(100, prog / plats[goal].s0 * 100), clock)
						or string.format("%d studs   wall %d behind", prog, math.max(0, prog - wallS))
				end
				if not me then return end
				show(me, first)
				for _, r in ipairs(rivals) do show(r) end
				local turn = CFrame.fromOrientation(camPitch, camYaw, 0)
				cam.CFrame = first and CFrame.new(me.pos + V(0, 5, 0)) * turn
					or CFrame.new(me.pos + V(0, 5, 0)) * turn * CFrame.new(0, 0, 17)
				cam.FieldOfView += (70 + speed * 0.35 - cam.FieldOfView) * math.min(1, dt * 6)
				effects(dt, speed)
			end
			function menu()
				mode = "menu"
				box("SKY SPRINT", "Highway parkour. Best: " .. (MORE.best or 0) .. " studs")
				option("Rivals: " .. bots, 1, function() bots = (bots + 1) % 7 menu() end)
				option("Race length: " .. laps * 6 .. " sections", 2, function() laps = laps % 5 + 1 menu() end)
				option("Rival skill: " .. ({"Easy", "Normal", "Hard"})[level], 3, function() level = level % 3 + 1 menu() end)
				option("ENDLESS MODE", 4, function() start("endless") end)
				option("RACE MODE", 5, function() start("race") end)
			end
		else
			---------------- TURBO ZERO: wide highway with ramps and slow pads
			local N, L, W = 160, 14, 44
			local pts, racers = {}, {}
			for i = 0, N - 1 do
				local a = i / N * math.pi * 2
				local r = N * L / (math.pi * 2) * (1 + 0.03 * math.sin(a * 3))
				pts[i] = V(math.cos(a) * r, 0, -math.sin(a) * r)
			end
			local features = {} -- [segment] = ramp or slow pad, each covers only part of the road
			for k, f in ipairs({{14, -13, true}, {30, 12, false}, {46, 0, true}, {62, -12, false}, {78, 13, true},
				{94, 0, false}, {110, -13, true}, {126, 12, false}, {144, 0, true}}) do
				features[f[1]] = {off = f[2], ramp = f[3]}
			end
			local function yawOf(d) return math.atan2(-d.X, -d.Z) end
			local function segment(i)
				local a, b = pts[i % N], pts[(i + 1) % N]
				return CFrame.lookAt(a, b), (b - a).Magnitude
			end
			local function locate(pos) -- segment number, distance along it, distance from the middle
				local best, bi = math.huge, 0
				for i = 0, N - 1 do
					local d = (pos - (pts[i] + pts[(i + 1) % N]) / 2).Magnitude
					if d < best then best, bi = d, i end
				end
				local cf, len = segment(bi)
				local rel = cf:PointToObjectSpace(pos)
				return bi, math.clamp(-rel.Z / len, 0, 1), rel.X
			end
			local function car_(name, color, lane)
				local d = pts[1] - pts[0]
				local r = {name = name, yaw = yawOf(d), speed = 0, s = 0, passed = 0, nitro = 3, parts = {}, lane = lane,
					target = lane, y = 0, vy = 0, boost = 0, slow = 0}
				r.pos = pts[0] + CFrame.Angles(0, r.yaw, 0).RightVector * lane
				local function add(x, y, z, size, c, neon)
					table.insert(r.parts, {p = part(size, c, nil, neon), off = V(x, y, z)})
				end
				add(0, 1.2, 0, V(4, 1.2, 7), color)
				add(0, 1.3, -3.9, V(3.6, 0.7, 1), color)
				add(0, 2.3, 0.6, V(3, 1.2, 3), rgb(30, 40, 60))
				add(0, 2.4, 3.4, V(4.4, 0.3, 1), color)
				add(0, 0.6, 0, V(4.3, 0.2, 6), color, true)
				for s = -1, 1, 2 do
					add(s * 1.3, 1.3, -4.45, V(0.8, 0.4, 0.1), rgb(255, 250, 200), true)
					add(s * 1.3, 1.3, 3.55, V(0.8, 0.4, 0.1), rgb(255, 30, 30), true)
				end
				for _, w in ipairs({{-2.2, -2.3}, {2.2, -2.3}, {-2.2, 2.3}, {2.2, 2.3}}) do add(w[1], 0.8, w[2], V(1, 1.6, 1.6), rgb(20, 20, 20)) end
				table.insert(racers, r)
				return r
			end
			local function mark(k) return pts[math.floor(k % 8 * N / 8)] end -- 8 checkpoints a lap
			local place
			function start(kind)
				reset(kind)
				for i = 0, N - 1 do
					local cf, len = segment(i)
					local at = cf * CFrame.new(0, 0, -len / 2)
					part(V(W, 1, len + 1.5), rgb(45, 45, 60), at * CFrame.new(0, -0.6, 0))
					for s = -1, 1, 2 do
						part(V(1, 2, len + 1), i % 2 == 0 and rgb(0, 230, 255) or rgb(255, 60, 200), at * CFrame.new(s * (W / 2 + 0.5), 0.5, 0), true)
						if i % 2 == 0 then part(V(0.4, 0.1, 6), rgb(230, 230, 240), at * CFrame.new(s * 7, 0, 0), true) end
					end
					if i % 12 == 0 then -- glowing arches
						for s = -1, 1, 2 do part(V(1, 16, 1), rgb(150, 90, 255), at * CFrame.new(s * (W / 2 + 2), 8, 0), true) end
						part(V(W + 5, 1, 1), rgb(150, 90, 255), at * CFrame.new(0, 16, 0), true)
					end
					local f = features[i]
					if f then
						local mid = at * CFrame.new(f.off, 0, 0)
						if f.ramp then
							local slope = mid * CFrame.Angles(0.18, 0, 0) * CFrame.new(0, 0.7, 0)
							part(V(14, 0.6, 12), rgb(30, 190, 110), slope)
							for z = -3, 3, 3 do part(V(10, 0.15, 1), rgb(120, 255, 170), slope * CFrame.new(0, 0.38, z), true) end
						else
							part(V(14, 0.2, len), rgb(255, 190, 0), mid * CFrame.new(0, 0, 0), true)
							for z = -5, 5, 3.3 do part(V(14, 0.22, 1.5), rgb(20, 20, 20), mid * CFrame.new(0, 0.03, z)) end
							for s = -1, 1, 2 do part(V(0.6, 4, 0.6), rgb(255, 40, 40), mid * CFrame.new(s * 7.5, 2, 0), true) end
						end
					end
				end
				part(V(W, 0.2, 3), rgb(255, 255, 255), CFrame.lookAt(pts[0], pts[1]), true)
				racers, place = {}, 0
				me = car_("You", rgb(50, 140, 255), 0)
				for i = 1, bots do car_("Bot " .. i, Color3.fromHSV(i / 8, 0.8, 1), (i % 2 == 0 and 1 or -1) * math.ceil(i / 2) * 5) end
				camYaw = me.yaw
				notify("Green ramps boost. Striped yellow pads slow you")
			end
			local function done(r)
				place += 1
				r.done = true
				if r == me then
					finish(place <= 3 and "YOU WIN!" or "YOU LOSE", {"Your place: " .. place, string.format("Time: %.1fs", clock)})
				else notify(r.name .. " finished!") end
			end
			local function touch(r, i, off, dt) -- ramps and slow pads, same rules for everyone
				r.boost, r.slow = math.max(0, r.boost - dt), math.max(0, r.slow - dt)
				local f = features[i]
				if f and r.y <= 0.1 and math.abs(off - f.off) < 8 then
					if f.ramp and r.boost < 1 then
						r.boost, r.vy, r.slow = 2, 30, 0
						if r == me then flash(rgb(160, 255, 190)) sfx("action_jump.mp3", 1, 0.7) end
					elseif not f.ramp then
						if r == me and r.slow <= 0 then flash(rgb(255, 170, 60)) notify("Slowed!") end
						r.slow, r.boost = 1.3, 0
					end
				end
				r.vy -= 70 * dt
				r.y += r.vy * dt
				if r.y <= 0 then
					if r.vy < -15 then burst(r.pos, rgb(255, 230, 120), 10, 18) end
					r.y, r.vy = 0, 0
				end
			end
			local function trail(r, dt)
				if r.boost <= 0 and not r.nitroOn then return end
				local cf = CFrame.new(r.pos + V(0, r.y, 0)) * CFrame.Angles(0, r.yaw, 0)
				for s = -1, 1, 2 do
					if math.random() < dt * 30 then
						puff(cf * V(s * 1.2, 1.1, 4), V(0, 1, 0), 1.3, r.nitroOn and rgb(80, 180, 255) or rgb(255, 150, 30), 0.3)
					end
				end
			end
			local function drive(dt)
				local ix, iy = axis()
				local top = 110
				me.nitroOn = false
				if nitroHeld or keys[Enum.KeyCode.LeftShift] then
					if me.nitro > 0 then top, me.nitro, iy, me.nitroOn = top + 40, me.nitro - dt, 1, true end
				else me.nitro = math.min(3, me.nitro + dt * 0.3) end
				if me.boost > 0 then top, iy = math.max(top, 155), math.max(iy, 1) end
				if me.slow > 0 then top = 45 end
				local want = iy > 0 and top * iy or 35 * iy
				me.speed += math.clamp(want - me.speed, -110 * dt, (me.boost > 0 and 140 or 55) * dt)
				me.yaw -= ix * 1.7 * dt * math.clamp(me.speed / 30, -1, 1)
				me.pos += CFrame.Angles(0, me.yaw, 0).LookVector * me.speed * dt
				local i, _, off = locate(me.pos)
				local limit = W / 2 - 2.5
				if math.abs(off) > limit then -- barrier keeps you on the road
					local cf = segment(i)
					me.pos -= cf.RightVector * (off - math.clamp(off, -limit, limit))
					me.speed *= 1 - 0.8 * dt
					me.yaw = turnToward(me.yaw, yawOf(cf.LookVector), dt * 3)
					burst(me.pos + cf.RightVector * math.sign(off) * 2 + V(0, 1, 0), rgb(255, 220, 80), 2, 16)
				end
				touch(me, i, off, dt)
				if math.abs(ix) > 0.6 and me.speed > 70 and me.y <= 0 and math.random() < dt * 25 then
					puff(me.pos + CFrame.Angles(0, me.yaw, 0) * V(-2 * math.sign(ix), 0.5, 3), V(0, 3, 0), 1.4, rgb(200, 200, 215), 0.5)
				end
				if (me.pos - mark(me.passed + 1)).Magnitude < W then
					me.passed += 1
					if me.passed % 8 == 0 then
						if me.passed >= laps * 8 then done(me)
						else notify("Lap " .. me.passed // 8 + 1) end
					end
				end
			end
			function step(dt)
				if mode == "race" then
					clock += dt
					drive(dt)
					trail(me, dt)
					for _, r in ipairs(racers) do
						if r ~= me and not r.done then
							local i = math.floor(r.s / L)
							local ahead = (i + 4) % N
							local f = features[ahead]
							if f and r.picked ~= ahead then -- smarter bots take ramps and dodge pads
								r.picked = ahead
								if math.random() < ({0.3, 0.55, 0.8})[level] then
									r.target = f.ramp and f.off or (f.off > 0 and -10 or f.off < 0 and 10 or (r.lane > 0 and 14 or -14))
								end
							end
							r.lane += math.clamp(r.target - r.lane, -14 * dt, 14 * dt)
							local top = 110 * ({0.76, 0.86, 0.95})[level]
							if r.boost > 0 then top += 40 end
							if r.slow > 0 then top = 45 end
							r.speed += math.clamp(top - r.speed, -110 * dt, (r.boost > 0 and 140 or 45) * dt)
							r.s += r.speed * dt
							i = math.floor(r.s / L)
							local a, b = pts[i % N], pts[(i + 1) % N]
							r.yaw = yawOf(b - a)
							r.pos = a:Lerp(b, (r.s / L) % 1) + CFrame.Angles(0, r.yaw, 0).RightVector * r.lane
							touch(r, i % N, r.lane, dt)
							trail(r, dt)
							if i >= laps * N then done(r) end
						end
					end
					if not lookInput and me.speed > 5 then camYaw = turnToward(camYaw, me.yaw, dt * 3) end
					hud.Text = string.format("LAP %d/%d   %.1fs   %d speed   nitro %.1f",
						math.min(laps, me.passed // 8 + 1), laps, clock, math.abs(me.speed), math.max(0, me.nitro))
				end
				if not me then return end
				for _, r in ipairs(racers) do
					local at = CFrame.new(r.pos + V(0, r.y, 0)) * CFrame.Angles(0, r.yaw, 0) * CFrame.Angles(r.vy * 0.008, 0, 0)
					for _, q in ipairs(r.parts) do
						q.p.CFrame = at * CFrame.new(q.off)
						q.p.Transparency = (first and r == me and q.off.Y > 2) and 1 or 0
					end
				end
				local speed = mode == "race" and math.abs(me.speed) or 0
				cam.FieldOfView = 65 + speed / 7
				local eye = me.pos + V(0, me.y, 0)
				if first then
					cam.CFrame = CFrame.new(eye + V(0, 3.4, 0)) * CFrame.fromOrientation(camPitch * 0.6, me.yaw + lookOffset, 0)
				else
					cam.CFrame = CFrame.new(eye + V(0, 4, 0)) * CFrame.fromOrientation(camPitch, camYaw, 0) * CFrame.new(0, 0, 24)
				end
				effects(dt, speed > 90 and speed or 0)
			end
			function menu()
				mode = "menu"
				box("TURBO ZERO", "Stick: gas, brake, steer. Drag: turn the camera.")
				option("Difficulty: " .. ({"Easy", "Normal", "Hard"})[level], 1, function() level = level % 3 + 1 menu() end)
				option("Laps: " .. laps, 2, function() laps = laps % 5 + 1 menu() end)
				option("Rivals: " .. bots, 3, function() bots = bots % 6 + 1 menu() end)
				option("START RACE", 5, function() start("race") end)
			end
		end

		button(screen, "X", 544, 6, 30, 26, rgb(180, 50, 50), function()
			runCleanups()
			content:ClearAllChildren()
			openHome()
		end)
		local controls = getControls()
		if controls then controls:Disable() end
		menu()
		table.insert(conns, game:GetService("RunService").RenderStepped:Connect(function(dt)
			dt = math.min(dt, 0.05)
			noteTime -= dt
			if noteTime <= 0 then note.Text = "" end
			step(dt)
		end))
		onCleanup(function()
			for _, c in ipairs(conns) do c:Disconnect() end
			if controls then controls:Enable() end
			if gui.Enabled and not MORE.hiding then
				MORE.turn(false, root, screen, scale.Scale)
			else
				if MORE.finish then MORE.finish() end
				root:Destroy()
				phone.Visible = true
			end
		end)
	end

	function MORE.openShooter()
		local alive, match, song = true, nil, nil
		local connections = {}
		local root = frame(gui, 0, 0, 600, 300, Color3.fromRGB(14, 15, 22), 26)
		root.AnchorPoint, root.Position, root.Active = Vector2.new(0.5, 0.5), MORE.landPos, true
		local scale = new("UIScale", {}, root)
		scale.Scale = math.min(1.3, (gui.AbsoluteSize.X - 24) / 620, (gui.AbsoluteSize.Y - 24) / 320) / 1.175
		local screen = frame(root, 10, 10, 580, 280, DARK, 16)
		screen.ClipsDescendants = true

		local paused, bindKeys, releaseKeys, holding = false, nil, nil, false
		root.Visible = false
		MORE.turn(true, root, screen, scale.Scale)

		local function sound(name, volume, pitch)
			if paused or volume <= 0.02 then return end
			local s = new("Sound", {SoundId = SFX[name], Volume = volume, PlaybackSpeed = pitch or 1}, SoundService)
			s:Play()
			Debris:AddItem(s, 2)
		end

		-- firing sounds only: {asset id, pitch}
		local FIRE = {
			["M9"] = {1905367471, 1}, ["Deagle"] = {1905367471, 0.75}, ["Auto-9"] = {1905367471, 1.25},
			["MP5"] = {138651783706047, 1.05}, ["Uzi"] = {138651783706047, 1.25}, ["P90"] = {138651783706047, 1.15},
			["AK-47"] = {127881022189244, 0.9}, ["M4"] = {127881022189244, 1.1},
			["M249"] = {138651783706047, 0.8}, ["MG42"] = {138651783706047, 0.95},
			["Pump"] = {108351465141904, 0.75}, ["Auto-12"] = {108351465141904, 0.95},
			["Scout"] = {140374131796632, 0.9}, ["AWP"] = {140374131796632, 0.65},
		}
		local loaded = {}
		for _, info in pairs(FIRE) do -- load them early so the first shot plays
			loaded[info[1]] = loaded[info[1]] or new("Sound", {SoundId = "rbxassetid://" .. info[1]}, SoundService)
		end

		local function fireSound(g, volume)
			if paused or volume <= 0.02 then return end
			local info = g and FIRE[g.name] or FIRE["M4"]
			if not loaded[info[1]].IsLoaded then -- blocked or removed: use the built-in sound
				sound("shot", volume, g and g.pitch)
				return
			end
			local s = loaded[info[1]]:Clone()
			s.Volume, s.PlaybackSpeed, s.Parent = volume, info[2], SoundService
			s:Play()
			Debris:AddItem(s, 1.5)
		end

		local away = UDim2.fromScale(0, 1)
		local function stopMatch()
			if MORE.savedGun then gun, MORE.savedGun = MORE.savedGun, nil end
			if match then
				for _, c in ipairs(match) do c:Disconnect() end
				match = nil
				CAS:UnbindAction("PhoneShooter")
			end
		end

		MORE.land = {
			hide = function()
				if MORE.finish then MORE.finish() end
				paused = true
				if match then
					CAS:UnbindAction("PhoneShooter")
					releaseKeys()
				end
				MORE.block(0.3)
				glide(root, {Position = MORE.landPos + away}, 0.3)
			end,
			show = function()
				MORE.block(0.4)
				root.Position = MORE.landPos + away
				glide(root, {Position = MORE.landPos}, 0.4, Enum.EasingStyle.Back)
				paused = false
				if match then bindKeys() end
			end,
		}

		onCleanup(function()
			alive = false
			stopMatch()
			for _, c in ipairs(connections) do c:Disconnect() end
			if song then song:Destroy() end
			MORE.land = nil
			if gui.Enabled and not MORE.hiding then
				MORE.turn(false, root, screen, scale.Scale)
			else
				if MORE.finish then MORE.finish() end
				root:Destroy()
				phone.Visible = true
			end
		end)

		local drag, from, startPos
		for _, e in ipairs({{0, 0, 600, 12}, {0, 288, 600, 12}, {0, 12, 12, 276}, {588, 12, 12, 276}}) do
			local edge = new("TextButton", {Position = UDim2.fromOffset(e[1], e[2]),
				Size = UDim2.fromOffset(e[3], e[4]), BackgroundTransparency = 1, Text = ""}, root)
			edge.InputBegan:Connect(function(input)
				if touch(input) and input.UserInputState == Enum.UserInputState.Begin and not holding then
					drag, from, startPos = input, input.Position, root.Position
				end
			end)
		end
		table.insert(connections, UIS.InputChanged:Connect(function(input)
			if drag and (input == drag or input.UserInputType == Enum.UserInputType.MouseMovement) then
				local d = input.Position - from
				root.Position = startPos + UDim2.fromOffset(d.X, d.Y)
				MORE.landPos = root.Position
			end
		end))
		table.insert(connections, UIS.InputEnded:Connect(function(input)
			if touch(input) then drag = nil end
		end))

		local function text(parent, value, x, y, w, h, size, color)
			local t = label(parent, value, x, y, w, h, size, color)
			t.TextStrokeTransparency = 0.5
			return t
		end

		local function tactical(parent, value, x, y, w, h, color, fn)
			local b = button(parent, value, x, y, w, h, color, fn)
			b.Font = Enum.Font.GothamBlack
			new("UIStroke", {Color = WHITE, Transparency = 0.75, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
			return b
		end

		local menu, play, roster

		local function ranking(parent, y, h) -- most kills first, then fewest deaths
			local list = table.clone(roster)
			table.sort(list, function(x, z)
				if x.kills ~= z.kills then return x.kills > z.kills end
				return (x.deaths or 0) < (z.deaths or 0)
			end)
			local scroll = new("ScrollingFrame", {Position = UDim2.fromOffset(90, y), Size = UDim2.fromOffset(400, h),
				BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5,
				CanvasSize = UDim2.fromOffset(0, #list * 20)}, parent)
			for i, f in ipairs(list) do
				local color = f.player and AMBER or f.team == "Blue" and BLUE or f.team == "Red" and RED or WHITE
				local row = (i - 1) * 20
				text(scroll, i .. ".  " .. f.name, 0, row, 270, 20, 12, color).TextXAlignment = Enum.TextXAlignment.Left
				text(scroll, "K " .. f.kills, 270, row, 60, 20, 12, color)
				text(scroll, "D " .. (f.deaths or 0), 330, row, 60, 20, 12, color)
			end
			return list[1]
		end

		local function results(won)
			screen:ClearAllChildren()
			text(screen, (won and "VICTORY" or "DEFEAT") .. "  -  ROUNDS " .. (MORE.lastScore or ""), 0, 6, 580, 26, 18, won and AMBER or RED)
			local mvp = ranking(screen, 58, 168)
			text(screen, "MVP: " .. mvp.name .. "  (" .. mvp.kills .. " kills, " .. (mvp.deaths or 0) .. " deaths)",
				0, 32, 580, 22, 13, AMBER)
			tactical(screen, "NEW GAME", 200, 232, 180, 40, OLIVE, function() menu() end)
		end

		local function ending(won)
			stopMatch()
			screen:ClearAllChildren()
			local page = frame(screen, 0, 0, 580, 280, won and Color3.fromRGB(32, 52, 30) or Color3.fromRGB(45, 24, 26))
			local title = text(page, won and "VICTORY" or "DEFEAT", 0, 90, 580, 70, 1, won and AMBER or RED)
			title.Font = Enum.Font.GothamBlack
			glide(title, {TextSize = 60}, 0.8, Enum.EasingStyle.Back)
			text(page, won and "Mission complete" or "Mission failed", 0, 170, 580, 26, 16)
			for i = 1, 40 do
				local bit = frame(page, math.random(0, 570), math.random(-280, -10), won and 8 or 2, won and 8 or 16,
					won and Color3.fromHSV(i / 40, 0.8, 1) or Color3.fromRGB(110, 140, 220))
				glide(bit, {Position = UDim2.fromOffset(bit.Position.X.Offset, 300), Rotation = won and 360 or 0},
					2 + math.random() * 3, Enum.EasingStyle.Linear)
			end
			local names = won and {"Happy Song", "Funky Fanfare", "Weekend Party", "Best Times Of My Life", "It's Raining Tacos"}
				or {"Clair De Lune", "Traumerei", "Ghostly Night"}
			local choices = {}
			for _, item in ipairs(MORE.songs or {}) do
				if table.find(names, item[1]) then table.insert(choices, item[2]) end
			end
			if #choices > 0 then
				song = new("Sound", {SoundId = "rbxassetid://" .. choices[math.random(#choices)], Volume = 0.6}, SoundService)
				song:Play()
			end
			task.delay(4, function()
				if not alive then return end
				if song then glide(song, {Volume = 0}, 2) end
				task.wait(2)
				if not alive then return end
				if song then song:Destroy() song = nil end
				results(won)
			end)
		end

		play = function(mode, side, level, bots, bluePercent)
			screen:ClearAllChildren()
			match, holding = {}, false
			local diff, theme = DIFF[level], THEMES[chosenMap and chosenMap.theme or math.random(#THEMES)]
			if chosenMap then math.randomseed(chosenMap.seed) end
			local map, kind, open, layoutName = makeMap(chosenMap)
			math.randomseed(os.time() + math.floor(os.clock() * 1000)) -- back to random play
			local mid = math.ceil(N / 2)
			local bases = {Blue = cellPos(3, 3), Red = cellPos(N - 2, N - 2)}
			local hill = cellPos(mid, mid)
			local teamScore, frozen = {Blue = 0, Red = 0}, false
			local rd = {need = MORE.rounds or 3, limit = MORE.seconds or 150, num = 1, wins = {}}
			rd.time = rd.limit
			local flags = {}

			local viewport = new("ViewportFrame", {Size = UDim2.fromScale(1, 1), BorderSizePixel = 0,
				BackgroundColor3 = theme.sky, Ambient = Color3.fromRGB(125, 125, 135),
				LightColor = Color3.fromRGB(255, 240, 215), LightDirection = Vector3.new(-1, -2, -0.6)}, screen)
			local world = new("WorldModel", {}, viewport)
			local camera = new("Camera", {FieldOfView = 72}, viewport)
			viewport.CurrentCamera = camera

			local function part(size, cf, color, parent, shape)
				local p = new("Part", {Size = size, Color = color, Anchored = true,
					Material = Enum.Material.SmoothPlastic}, parent or world)
				if shape then p.Shape = shape end
				p.CFrame = cf
				return p
			end
			local function shade(c) return c:Lerp(math.random() < 0.5 and WHITE or BLACK, math.random() * 0.12) end

			-- scenery built from parts
			local size = N * CELL
			part(Vector3.new(size, 1, size), CFrame.new(size / 2, -0.5, size / 2), theme.ground)
			for _ = 1, 110 do -- ground patches
				part(Vector3.new(math.random(2, 7), 0.05, math.random(2, 7)),
					CFrame.new(math.random(8, size - 8), 0.03, math.random(8, size - 8)) * CFrame.Angles(0, math.random() * 6, 0),
					shade(theme.ground))
			end
			for x = 1, N do
				for z = 1, N do
					local k, c = kind[x + z * N], cellPos(x, z)
					local function box(w, h, d, ox, oy, oz, color, shape)
						return part(Vector3.new(w, h, d), CFrame.new(c + Vector3.new(ox, oy, oz)), color, nil, shape)
					end
					if k == "wall" then
						box(CELL, WALL, CELL, 0, WALL / 2, 0, shade(theme.wall))
						box(CELL + 0.3, 0.7, CELL + 0.3, 0, WALL, 0, theme.trim)
						for row = 1, 4 do box(CELL + 0.1, 0.12, CELL + 0.1, 0, row * 2.2, 0, theme.trim) end
					elseif k == "crate" then
						local wood = Color3.fromRGB(150, 108, 60)
						box(CELL - 0.6, 3.5, CELL - 0.6, 0, 1.75, 0, shade(wood))
						for _, y in ipairs({0.3, 3.35}) do box(CELL - 0.4, 0.5, CELL - 0.4, 0, y, 0, Color3.fromRGB(96, 68, 38)) end
						for _, o in ipairs({{-1,-1},{1,-1},{-1,1},{1,1}}) do
							box(0.7, 3.6, 0.7, o[1] * 3.45, 1.8, o[2] * 3.45, Color3.fromRGB(96, 68, 38))
						end
					elseif k == "bags" then
						for row = 0, 2 do
							for i = -1, 1 do
								box(2.7, 1, CELL - 0.8 - row, i * 2.6 + (row % 2) * 0.4 - 0.2, 0.5 + row, 0,
									shade(Color3.fromRGB(168, 148, 108)))
							end
						end
					elseif k == "barrel" then
						for _, o in ipairs({{-1.8, -1.6}, {1.9, -1}, {-0.2, 2}}) do
							box(3.4, 3.2, 3.2, o[1], 1.7, o[2], shade(Color3.fromRGB(150, 60, 45)),
								Enum.PartType.Cylinder).CFrame *= CFrame.Angles(0, 0, math.pi / 2)
						end
						box(CELL - 1, 0.3, CELL - 1, 0, 3.3, 0, METAL)
					elseif k == "rock" then
						box(CELL, 6, CELL, 0, 3, 0, shade(Color3.fromRGB(110, 110, 112)))
						box(6, 5, 6, 1, 7, -0.5, shade(Color3.fromRGB(130, 128, 126)))
					elseif k == "tree" then
						box(1.6, 8, 1.6, 0, 4, 0, Color3.fromRGB(94, 66, 42))
						for _, o in ipairs({{0, 9, 0, 7}, {1.8, 7.8, 1, 4.5}, {-1.6, 8, -1.2, 5}}) do
							box(o[4], o[4], o[4], o[1], o[2], o[3], shade(theme.leaf), Enum.PartType.Ball)
						end
					end
				end
			end

			for _, b in ipairs(map.buildings) do
				local paint = shade(theme.wall:Lerp(WHITE, 0.15))
				for _, q in ipairs(b.boxes) do
					local w, d = q[2] - q[1], q[6] - q[5]
					if q.rise then
						local from = Vector3.new(q.flip and q[2] or q[1], q[3], (q[5] + q[6]) / 2)
						local to = Vector3.new(q.flip and q[1] or q[2], q[3] + q.rise, from.Z)
						part(Vector3.new(d, 0.4, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), theme.trim)
					else
						part(Vector3.new(w, q[4] - q[3], d), CFrame.new((q[1] + q[2]) / 2, (q[3] + q[4]) / 2, (q[5] + q[6]) / 2),
							w > 1.5 and d > 1.5 and theme.trim or paint)
					end
				end
			end

			local function randomSpawn(others)
				local best, bestDistance
				for _ = 1, 10 do
					local c = open[math.random(#open)]
					local p, nearest = cellPos(c[1], c[2]), 999
					for _, o in ipairs(others) do
						if o.health > 0 then nearest = math.min(nearest, (o.pos - p).Magnitude) end
					end
					if not best or nearest > bestDistance then best, bestDistance = p, nearest end
				end
				return best
			end

			-- soldiers: helmet, vest, camo, boots and rifle
			local function soldier(f, teamColor)
				if f.model then f.model:Destroy() end
				local parts = {}
				local model = new("Model", {}, world)
				local function add(name, w, h, d, color, shape)
					parts[name] = part(Vector3.new(w, h, d), CFrame.new(), color, model, shape)
				end
				add("torso", 1.9, 1.9, 1, OLIVE)
				add("vest", 1.7, 1.35, 1.25, Color3.fromRGB(58, 62, 42))
				add("pouch", 1.2, 0.45, 0.3, Color3.fromRGB(44, 46, 32))
				add("camo1", 0.7, 0.5, 1.04, Color3.fromRGB(110, 96, 64))
				add("camo2", 0.6, 0.6, 1.06, Color3.fromRGB(46, 58, 34))
				add("head", 1.05, 1.05, 1.05, Color3.fromRGB(232, 190, 148))
				add("helmet", 1.3, 0.62, 1.35, Color3.fromRGB(64, 76, 46))
				add("band", 1.34, 0.18, 1.39, teamColor)
				for _, n in ipairs({"L", "R"}) do
					add("leg" .. n, 0.75, 1.7, 0.8, Color3.fromRGB(88, 84, 58))
					add("boot" .. n, 0.82, 0.55, 1.15, Color3.fromRGB(34, 28, 22))
					add("arm" .. n, 0.55, 0.6, 1.9, OLIVE)
					add("badge" .. n, 0.6, 0.66, 0.4, teamColor)
				end
				add("gun", 0.3, 0.45, 2.6, METAL)
				local face = f.face
				parts.head.Color = face.skin
				add("eyeL", 0.16, 0.14, 0.06, Color3.fromRGB(25, 25, 30))
				add("eyeR", 0.16, 0.14, 0.06, Color3.fromRGB(25, 25, 30))
				local thick = face.boldBrows and 0.14 or 0.05
				add("browL", 0.34, thick, 0.07, face.hair)
				add("browR", 0.34, thick, 0.07, face.hair)
				add("mouth", 0.36, 0.06, 0.06, Color3.fromRGB(120, 60, 55))
				if face.mustache then add("mustache", 0.5, 0.11, 0.1, face.hair) end
				if face.beard then add("beard", 0.98, 0.36, 0.2, face.hair) end
				if face.top == "hair" then add("hair", 1.14, 0.3, 1.14, face.hair) end
				if face.top ~= "helmet" then
					parts.helmet.Transparency, parts.band.Transparency = 1, 1
				end
				add("flash", 0.7, 0.7, 0.7, Color3.fromRGB(255, 210, 90), Enum.PartType.Ball)
				parts.flash.Material, parts.flash.Transparency = Enum.Material.Neon, 1
				if f.zombie then
					local skin = Color3.fromRGB(120, 170, 90)
					parts.head.Color = skin
					parts.eyeL.Color, parts.eyeR.Color = RED, RED
					parts.torso.Color = Color3.fromRGB(90, 70, 60)
					for _, n in ipairs({"helmet", "band", "vest", "pouch", "gun"}) do parts[n].Transparency = 1 end
					parts.armL.Color, parts.armR.Color = skin, skin
				end
				f.model, f.parts = model, parts
			end

			local function pose(f, dt)
				local P = f.parts
				local moving = f.moving and f.health > 0
				f.phase += dt * (moving and (f.crouch and 7 or 12) or 0)
				local air = f.vy ~= 0
				local low = f.crouch and 1 or 0
				local base = CFrame.new(f.pos) * CFrame.Angles(0, f.yaw, 0)
				if f.health <= 0 then -- fall over
					f.fall = math.min(1, f.fall + dt * 2.5)
					base *= CFrame.new(0, f.fall * 0.5, 0) * CFrame.Angles(f.fall * math.pi / 2, 0, 0)
				end
				local bob = moving and math.abs(math.sin(f.phase)) * 0.18 or 0
				local body = base * CFrame.new(0, 3.2 - low * 1.15 + bob, 0) * CFrame.Angles(-low * 0.3, 0, 0)
				P.torso.CFrame = body
				P.vest.CFrame = body * CFrame.new(0, 0.1, 0)
				P.pouch.CFrame = body * CFrame.new(0, -0.35, -0.75)
				P.camo1.CFrame = body * CFrame.new(-0.5, -0.6, 0)
				P.camo2.CFrame = body * CFrame.new(0.6, 0.55, 0)
				P.head.CFrame = body * CFrame.new(0, 1.5, 0)
				P.helmet.CFrame = body * CFrame.new(0, 2.13, 0)
				P.band.CFrame = body * CFrame.new(0, 1.95, 0)
				local head = P.head.CFrame
				local function onFace(name, x, y, z)
					if P[name] then P[name].CFrame = head * CFrame.new(x, y, z) end
				end
				onFace("eyeL", -0.22, 0.1, -0.54)
				onFace("eyeR", 0.22, 0.1, -0.54)
				onFace("browL", -0.22, 0.27, -0.55)
				onFace("browR", 0.22, 0.27, -0.55)
				onFace("mouth", 0, -0.29, -0.54)
				onFace("mustache", 0, -0.18, -0.57)
				onFace("beard", 0, -0.46, -0.48)
				onFace("hair", 0, 0.52, 0.02)
				local hold = body * CFrame.new(0, 0.35, -0.2)
				P.armR.CFrame = hold * CFrame.new(1.05, 0, -0.55) * CFrame.Angles(-0.15, 0.25, 0)
				P.armL.CFrame = hold * CFrame.new(-0.7, -0.1, -0.85) * CFrame.Angles(-0.1, -0.65, 0)
				if f.zombie then -- arms reaching out
					P.armR.CFrame = hold * CFrame.new(0.85, 0.1, -0.95)
					P.armL.CFrame = hold * CFrame.new(-0.85, 0.1, -0.95)
				end
				P.badgeR.CFrame = P.armR.CFrame * CFrame.new(0, 0, 0.55)
				P.badgeL.CFrame = P.armL.CFrame * CFrame.new(0, 0, 0.55)
				P.gun.CFrame = hold * CFrame.new(0.4, 0.05, -1.7)
				P.flash.CFrame = hold * CFrame.new(0.4, 0.1, -3.2)
				for side, n in pairs({[-1] = "L", [1] = "R"}) do
					local swing = moving and math.sin(f.phase) * 0.75 * side or 0
					if air then swing = side * 0.5 + 0.3 end
					local hip = base * CFrame.new(side * 0.48, 2.3 - low * 1.05, 0)
						* CFrame.Angles(swing + low * (side * 0.6 + 0.3), 0, 0)
					local length = 1.7 - low * 0.55
					P["leg" .. n].Size = Vector3.new(0.75, length, 0.8)
					P["leg" .. n].CFrame = hip * CFrame.new(0, -length / 2, 0)
					P["boot" .. n].CFrame = hip * CFrame.new(0, -length - 0.2, -0.15)
				end
			end

			local fighters = {}
			local zombies = mode == "Zombie"
			local solo = mode == "FFA" or mode == "GunGame" or mode == "Vampire"
			rd.kills = solo or mode == "Team" or mode == "OneTap" or mode == "Snipers" or mode == "Heads"
			rd.lives = (mode == "Elim" or mode == "Bomb") and 1 or mode == "Lives" and 3 or nil
			rd.locked = mode == "GunGame" or mode == "Snipers"
			local function spawnFor(f)
				if mode == "CTF" or mode == "Bomb" then
					return bases[f.team] + Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))
				end
				return randomSpawn(fighters)
			end
			local function addFighter(team, color, name, isPlayer)
				local f = {team = team, name = name, player = isPlayer, health = 100, kills = 0, cool = 1.5,
					yaw = 0, vy = 0, phase = 0, fall = 0, step = 0, crouch = false}
				f.color, f.zombie = color, zombies and team == "Red"
				f.team0, f.color0 = team, color
				f.lives = rd.lives
				f.face = isPlayer and myFace or newFace()
				f.pos = spawnFor(f)
				soldier(f, color)
				if isPlayer then f.model.Parent = nil end -- only seen when you're down
				table.insert(fighters, f)
				return f
			end
			local used = {}
			local function prefix(f)
				if solo then return "[FFA] " end
				if zombies then return f.zombie and "[ZOMBIE] " or "[SURVIVOR] " end
				return "[" .. string.upper(f.team) .. "] "
			end
			local me
			if solo then
				me = addFighter(1, AMBER, "You", true)
				for i = 1, bots do addFighter(i + 1, Color3.fromHSV(i / (bots + 1), 0.85, 1), "") end
			else
				local colors = {Red = RED, Blue = BLUE}
				me = addFighter(side, colors[side], "You", true)
				local blue = math.floor(bots * bluePercent / 100 + 0.5)
				-- both teams always get at least one fighter
				if side ~= "Blue" then blue = math.max(blue, 1) end
				if side ~= "Red" then blue = math.min(blue, bots - 1) end
				for i = 1, bots do
					local team = i <= blue and "Blue" or "Red"
					addFighter(team, colors[team], "")
				end
			end
			roster = fighters
			for _, f in ipairs(fighters) do
				if not f.player then
					local name
					repeat name = NAMES[math.random(#NAMES)] until not used[name]
					used[name] = true
					f.base = name
					f.name = prefix(f) .. name
				end
			end
			local goal = mode == "GunGame" and 8 or solo and 10 or rd.kills and 10 + bots or mode == "CTF" and 3
				or mode == "Hill" and 60 or 0
			local pitch, bobTime, recoil, shake = 0, 0, 0, 0

			-- first person arms and gun
			local view = {}
			local function buildGun()
				for _, v in ipairs(view) do v[1]:Destroy() end
				view = {}
				local function add(w, h, d, x, y, z, color)
					local p = part(Vector3.new(w, h, d), CFrame.new(), color)
					table.insert(view, {p, CFrame.new(x, y, z)})
					return p
				end
				if me.zombie then -- claws
					for _, x in ipairs({-1.4, 0}) do
						add(0.45, 0.45, 1.8, x, -0.25, -0.2, Color3.fromRGB(120, 170, 90))
						for i = -1, 1 do add(0.08, 0.08, 0.5, x + i * 0.14, -0.2, -1.3, WHITE) end
					end
					view.flare = add(0.1, 0.1, 0.1, 0, 0, 0, WHITE)
					view.flare.Transparency = 1
					return
				end
				local L = gun.length
				add(0.28, 0.34, L, 0, 0, -L / 2, METAL)
				add(0.14, 0.14, L * 0.5, 0, 0.08, -L - L * 0.2, Color3.fromRGB(20, 20, 22))
				add(0.2, 0.55, 0.28, 0, -0.4, -0.15, Color3.fromRGB(30, 30, 30))
				add(0.08, 0.16, 0.12, 0, 0.25, -L * 0.85, METAL)
				if gun.class ~= "Pistol" then
					add(0.3, 0.36, 0.8, 0, -0.05, 0.35, Color3.fromRGB(105, 74, 44))
					add(0.18, 0.6, 0.35, 0, -0.42, -L * 0.55, METAL)
				end
				if gun.class == "Sniper" then add(0.24, 0.24, 1.1, 0, 0.34, -L * 0.45, Color3.fromRGB(16, 16, 18)) end
				if gun.class == "LMG" then
					add(0.7, 0.55, 0.6, -0.25, -0.35, -L * 0.45, OLIVE) -- ammo box
					add(0.1, 0.7, 0.1, 0.2, -0.35, -L * 0.95, METAL) -- bipod
					add(0.1, 0.7, 0.1, -0.2, -0.35, -L * 0.95, METAL)
				elseif gun.class == "SMG" then
					add(0.16, 0.8, 0.24, 0, -0.55, -L * 0.4, Color3.fromRGB(20, 20, 22))
				elseif gun.class == "Shotgun" then
					add(0.22, 0.22, L * 0.7, 0, -0.18, -L * 0.75, Color3.fromRGB(105, 74, 44))
				end
				add(0.34, 0.34, 1.6, 0.12, -0.55, 0.65, OLIVE)
				add(0.3, 0.3, 0.34, 0.02, -0.38, -0.1, Color3.fromRGB(232, 190, 148))
				add(0.3, 0.3, 1.8, -0.55, -0.5, -L * 0.3, OLIVE).Name = "left"
				view[#view][2] *= CFrame.Angles(0, -0.45, 0)
				local flare = add(0.6, 0.6, 0.6, 0, 0.08, -L * 1.5 - 0.2, Color3.fromRGB(255, 205, 80))
				flare.Shape, flare.Material, flare.Transparency = Enum.PartType.Ball, Enum.Material.Neon, 1
				view.flare = flare
			end
			buildGun()

			local function puff(at, color, count)
				for _ = 1, count do
					local p = part(Vector3.new(0.3, 0.3, 0.3), CFrame.new(at), color)
					p.Material = Enum.Material.Neon
					glide(p, {Position = at + Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5) * 3,
						Transparency = 1}, 0.35)
					Debris:AddItem(p, 0.4)
				end
			end
			local function tracer(a, b)
				if (b - a).Magnitude < 1 then return end
				local p = part(Vector3.new(0.08, 0.08, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b),
					Color3.fromRGB(255, 225, 130))
				p.Material = Enum.Material.Neon
				glide(p, {Transparency = 1}, 0.15)
				Debris:AddItem(p, 0.16)
			end

			-- heads-up display
			local edges = {}
			for _, e in ipairs({{0, 0, 580, 22}, {0, 258, 580, 22}, {0, 0, 26, 280}, {554, 0, 26, 280}}) do
				local f = frame(screen, e[1], e[2], e[3], e[4], RED)
				f.BackgroundTransparency = 1
				table.insert(edges, f)
			end
			local cross = {}
			for _, d in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
				local line = frame(screen, 0, 0, d[1] ~= 0 and 9 or 2, d[1] ~= 0 and 2 or 9, WHITE)
				line.AnchorPoint = Vector2.new(0.5, 0.5)
				table.insert(cross, {line, d})
			end
			local hit = text(screen, "", 265, 125, 50, 30, 30)
			local notice = text(screen, "", 140, 90, 300, 22, 15, AMBER)
			local feed = text(screen, "", 350, 42, 220, 54, 11)
			feed.TextXAlignment = Enum.TextXAlignment.Right
			local lines = {}

			local dot_ = math.max(2, math.floor(88 / N))
			local map_ = frame(screen, 8, 8, N * dot_ + 4, N * dot_ + 4, DARK, 4)
			map_.BackgroundTransparency = 0.35
			for x = 1, N do
				for z = 1, N do
					local h = map[x + z * N]
					if h then
						frame(map_, 2 + (x - 1) * dot_, 2 + (z - 1) * dot_, dot_, dot_,
							h >= WALL and Color3.fromRGB(150, 155, 140) or Color3.fromRGB(96, 100, 80))
					end
				end
			end
			for _, b in ipairs(map.buildings) do
				frame(map_, 2 + b.x / CELL * dot_, 2 + b.z / CELL * dot_, 4 * dot_, 3 * dot_, AMBER).BackgroundTransparency = 0.4
			end
			for _, f in ipairs(fighters) do
				f.dot = frame(map_, 0, 0, 5, 5, f.player and WHITE or f.color, 3)
				f.dot.ZIndex = 2
			end

			local board = frame(screen, 190, 6, 200, 32, DARK, 8)
			board.BackgroundTransparency = 0.3
			local mine_ = text(board, "0", 10, 3, 50, 26, 20, solo and AMBER or me.color)
			local middle = text(board, "", 50, 2, 100, 28, 10)
			local arrow = text(screen, "^", 270, 40, 40, 34, 34, AMBER)
			local arrowInfo = text(screen, "", 190, 72, 200, 16, 10)
			local me_ = text(map_, "^", 0, 0, 12, 12, 16)
			me_.AnchorPoint, me_.ZIndex = Vector2.new(0.5, 0.5), 3

			-- objectives
			local function beam(at, color, w, h)
				local p = part(Vector3.new(w, h, w), CFrame.new(at + Vector3.new(0, h / 2, 0)), color)
				p.Material = Enum.Material.Neon
				return p
			end
			if mode == "CTF" then
				for team, color in pairs({Blue = BLUE, Red = RED}) do
					local pole = beam(bases[team], WHITE, 0.3, 9)
					local cloth = beam(bases[team], color, 2.6, 1.6)
					flags[team] = {home = bases[team], pos = bases[team], pole = pole, cloth = cloth, away = 0,
						dot = frame(map_, 0, 0, 7, 7, color)}
				end
			elseif mode == "Hill" or mode == "Bomb" then
				for i = 0, 15 do
					local angle = i / 16 * math.pi * 2
					beam(hill + Vector3.new(math.cos(angle) * 11, 0, math.sin(angle) * 11), AMBER, 0.8, 0.6)
				end
				frame(map_, (mid - 1.5) * dot_, (mid - 1.5) * dot_, dot_ * 2 + 4, dot_ * 2 + 4, AMBER).BackgroundTransparency = 0.5
			end
			local theirs = text(board, "0", 140, 3, 50, 26, 20, RED)

			local healthBox = frame(screen, 190, 248, 200, 24, DARK, 6)
			healthBox.BackgroundTransparency = 0.3
			local healthBar = frame(healthBox, 4, 4, 192, 16, Color3.fromRGB(100, 200, 90), 4)
			local healthText = text(healthBox, "100", 0, 0, 200, 24, 13)
			healthText.ZIndex = 2
			local ammoText = text(screen, "", 346, 196, 100, 28, 20)
			ammoText.TextXAlignment = Enum.TextXAlignment.Right

			local tags = {}
			for _, f in ipairs(fighters) do
				if not f.player then
					tags[f] = text(screen, "", 0, 0, 130, 12, 10)
					tags[f].AnchorPoint, tags[f].Visible = Vector2.new(0.5, 1), false
				end
			end

			local portrait = frame(screen, 192, 214, 28, 30, myFace.skin, 6)
			for _, x in ipairs({6, 17}) do
				frame(portrait, x, 11, 4, 4, BLACK)
				frame(portrait, x - 1, myFace.boldBrows and 6 or 8, 7, myFace.boldBrows and 3 or 1, myFace.hair)
			end
			frame(portrait, 9, 22, 10, 1, Color3.fromRGB(120, 60, 55))
			if myFace.mustache then frame(portrait, 7, 19, 14, 2, myFace.hair) end
			if myFace.beard then frame(portrait, 2, 23, 24, 7, myFace.hair, 3) end
			if myFace.top == "helmet" then frame(portrait, -2, -4, 32, 9, OLIVE, 4)
			elseif myFace.top == "hair" then frame(portrait, 0, -2, 28, 7, myFace.hair, 3) end

			local watching, watched = 1, nil
			local specLabel = text(screen, "", 165, 178, 250, 20, 13, AMBER)
			local previous = tactical(screen, "<", 130, 172, 30, 30, METAL, function() watching -= 1 end)
			local following = tactical(screen, ">", 420, 172, 30, 30, METAL, function() watching += 1 end)
			specLabel.Visible, previous.Visible, following.Visible = false, false, false

			local function announce(message)
				notice.Text = message
				task.delay(1.2, function() if notice.Text == message then notice.Text = "" end end)
			end

			local ammo, reloading = {}, 0
			for _, g in ipairs(GUNS) do ammo[g.name] = g.mag end
			local function reload()
				if frozen or me.zombie or reloading > 0 or ammo[gun.name] >= gun.mag or me.health <= 0 then return end
				reloading = gun.reload
				sound("switch", 0.7, 0.8)
				announce("RELOADING")
			end

			local thrown, nextThrow = {}, 0
			local function shopFor(f) -- guns first, then supplies
				f.money = f.money or 30
				for _, w in ipairs(rd.locked and {} or GUNS) do
					if f.money >= w.cost and w.cost > (f.gun and f.gun.cost or 0) then
						f.money -= w.cost
						f.gun = w
					end
				end
				for _, item in ipairs(ITEMS) do
					f.items = f.items or {}
					if not f.items[item.key] and f.money >= item.cost then
						f.money -= item.cost
						f.items[item.key] = true
					end
				end
			end

			local function scoreOf(f)
				if solo then return f.kills - (f.start or 0) end
				local total = 0
				for _, o in ipairs(fighters) do
					if o.team == f.team then total += o.kills - (o.start or 0) end
				end
				return total
			end

			local function roundWin(team) -- nil means a draw, so the round is replayed
				if rd.between or not match then return end
				if team then rd.wins[team] = (rd.wins[team] or 0) + 1 end
				if team and rd.wins[team] >= rd.need then
					local best = 0
					for k, v in pairs(rd.wins) do
						if k ~= me.team then best = math.max(best, v) end
					end
					MORE.lastScore = (rd.wins[me.team] or 0) .. "-" .. best
					ending(team == me.team)
					return
				end
				rd.between = 2.5
				announce(not team and "ROUND DRAW" or team == me.team and "ROUND WON" or "ROUND LOST")
			end

			local function equip(f, w)
				f.gun = w
				if f.player then
					MORE.savedGun = MORE.savedGun or gun
					gun, reloading, ammo[w.name] = w, 0, w.mag
					buildGun()
				end
			end
			local ladder, awp = table.clone(GUNS), nil
			table.sort(ladder, function(x, z) return x.cost < z.cost end)
			for _, w in ipairs(GUNS) do
				if w.name == "AWP" then awp = w end
			end
			local function arm() -- the fixed weapons for Gun Game and Snipers
				for _, f in ipairs(fighters) do
					if mode == "GunGame" then equip(f, ladder[math.ceil(#ladder / 8)])
					elseif mode == "Snipers" then equip(f, awp) end
				end
			end

			local function damage(target, amount, attacker, head)
				if target.health <= 0 or not match or rd.between then return end
				if mode == "OneTap" then amount = 1000 end
				if mode == "Heads" then
					head = head or (not attacker.player and math.random() < 0.25)
					if not head then return end
					amount = 1000
				end
				if mode == "Vampire" and attacker ~= target then
					attacker.health = math.min(100, attacker.health + amount * 0.5)
				end
				target.health -= amount
				if target.player then
					shake = 0.25
					for _, f in ipairs(edges) do
						f.BackgroundTransparency = 0.45
						glide(f, {BackgroundTransparency = 1}, 0.6)
					end
				end
				if target.health > 0 then return end
				target.fall, target.back = 0, 4
				target.deaths = (target.deaths or 0) + 1
				attacker.kills += 1
				if mode == "Vampire" and attacker.health > 0 then attacker.health = 100 end
				if mode == "GunGame" and attacker ~= target then
					local tier = math.min(8, scoreOf(attacker) + 1)
					equip(attacker, ladder[math.ceil(#ladder * tier / 8)])
				end
				attacker.money = (attacker.money or 30) + (head and 15 or 10)
				table.insert(lines, attacker.name .. (head and "  [HEADSHOT]  " or "  >  ") .. target.name)
				if #lines > 3 then table.remove(lines, 1) end
				feed.Text = table.concat(lines, "\n")
				if attacker.player then
					coins += head and 15 or 10
					announce(head and "HEADSHOT  +15" or "ENEMY DOWN  +10")
					sound("switch", 0.8, 1.6)
				end
				if rd.kills and scoreOf(attacker) >= goal then
					roundWin(attacker.team)
				elseif rd.lives then
					target.lives -= 1
					if mode == "Bomb" and target.team == "Red" and rd.bomb.planted then return end -- still needs defusing
					for _, f in ipairs(fighters) do
						if f.team == target.team and (f.health > 0 or f.lives > 0) then return end
					end
					roundWin(target.team == "Blue" and "Red" or "Blue")
				elseif zombies and not target.zombie then -- infected
					target.team, target.zombie, target.color = "Red", true, RED
					if not target.player then target.name = prefix(target) .. target.base end
					target.dot.BackgroundColor3 = target.player and WHITE or RED
					if target.player then
						buildGun()
						announce("YOU ARE INFECTED")
					end
					for _, f in ipairs(fighters) do
						if f.team == "Blue" then return end
					end
					roundWin("Red")
				end
			end

			local aiming, charging = false, false
			local function eye(f) return f.pos + Vector3.new(0, f.crouch and 2.5 or 3.9, 0) end

			local function shoot()
				if me.health <= 0 or me.cool > 0 or reloading > 0 or paused or frozen then return end
				if me.zombie then
					me.cool, recoil = 0.7, 1
					new("Sound", {SoundId = "rbxasset://sounds/swordslash.wav", Volume = 0.8, PlayOnRemove = true}, screen):Destroy()
					for i = -1, 1 do -- claws sweep across the view
						local claw = frame(screen, 430 + i * 34, -40, 12, 130, Color3.fromRGB(245, 235, 220), 6)
						claw.Rotation = 40
						glide(claw, {Position = UDim2.fromOffset(120 + i * 34, 190), BackgroundTransparency = 0.8}, 0.22)
						Debris:AddItem(claw, 0.24)
					end
					local forward = Vector3.new(-math.sin(me.yaw), 0, -math.cos(me.yaw))
					for _, f in ipairs(fighters) do
						local to = f.pos - me.pos
						if f.team ~= me.team and f.health > 0 and to.Magnitude < 5 and to:Dot(forward) > 0 then
							damage(f, 45, me)
							return
						end
					end
					return
				end
				if ammo[gun.name] <= 0 then reload() return end
				ammo[gun.name] -= 1
				me.cool, recoil = gun.delay, 1
				fireSound(gun, 0.7)
				sound("click", 0.5, 0.6)
				local shell = part(Vector3.new(0.1, 0.1, 0.3), camera.CFrame * CFrame.new(0.8, -0.6, -1.8), AMBER)
				glide(shell, {CFrame = shell.CFrame * CFrame.new(1.6, -1.2, 0.4) * CFrame.Angles(3, 2, 1)}, 0.4)
				Debris:AddItem(shell, 0.4)
				local flare = view.flare
				flare.Transparency = 0.1
				task.delay(0.05, function() flare.Transparency = 1 end)
				for _ = 1, gun.pellets do
					local spread = gun.spread * (me.crouch and 0.5 or 1) * (aiming and 0.35 or 1) + (me.moving and 0.015 or 0)
					local dir = (CFrame.Angles(0, me.yaw + (math.random() - 0.5) * 2 * spread, 0)
						* CFrame.Angles(pitch + (math.random() - 0.5) * 2 * spread, 0, 0)).LookVector
					local start = eye(me)
					local flat = Vector3.new(dir.X, 0, dir.Z)
					local level_ = flat.Magnitude
					flat = flat.Unit
					local victim, nearest, height = nil, 999, 0
					for _, f in ipairs(fighters) do
						if f ~= me and f.team ~= me.team and f.health > 0 then
							local to = Vector3.new(f.pos.X - start.X, 0, f.pos.Z - start.Z)
							local along = to:Dot(flat)
							local point = start + dir * (along / level_)
							local tall = f.crouch and 3.8 or 5.5
							if along > 0 and along < nearest and (to - flat * along).Magnitude < 1.25
								and point.Y > f.pos.Y and point.Y < f.pos.Y + tall and sees(map, start, point) then
								victim, nearest, height = f, along, point.Y - f.pos.Y
							end
						end
					end
					local finish = start
					if victim then
						finish = start + dir * (nearest / level_)
						local head = height > (victim.crouch and 2.7 or 4.2)
						hit.Text, hit.TextColor3 = "X", head and RED or WHITE
						task.delay(0.12, function() hit.Text = "" end)
						sound("click", 0.8, 1.8)
						puff(finish, Color3.fromRGB(255, 190, 90), 3)
						damage(victim, gun.damage * (head and 1.8 or 1), me, head)
					else -- find the wall or ground the bullet hits
						for i = 1, 90 do
							finish = start + dir * i
							if finish.Y <= 0 or heightAt(map, finish) > finish.Y then break end
						end
						puff(finish, theme.ground, 5)
						local mark = part(Vector3.new(0.35, 0.35, 0.35), CFrame.new(finish - dir * 0.6), BLACK)
						Debris:AddItem(mark, 6)
					end
					if not match then return end
					tracer((camera.CFrame * CFrame.new(0.5, -0.4, -3)).Position, finish)
				end
				if ammo[gun.name] <= 0 then reload() end
			end

			local function jump(f)
				if f.health > 0 and f.vy == 0 and not paused and not frozen then
					f.vy, f.crouch = 24, false
					sound("jump", f.player and 0.5 or math.clamp(1 - (f.pos - me.pos).Magnitude / 50, 0, 0.3))
				end
			end

			-- controls
			local look = new("TextButton", {Position = UDim2.fromOffset(200, 40), Size = UDim2.fromOffset(380, 240),
				BackgroundTransparency = 1, Text = ""}, screen)
			local function round(value, x, y, d, color)
				local b = new("TextButton", {Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(d, d),
					BackgroundColor3 = color, BackgroundTransparency = 0.3, Text = value, TextColor3 = WHITE,
					TextSize = 11, Font = Enum.Font.GothamBlack, AutoButtonColor = false, ZIndex = 3}, screen)
				corner(b, d / 2)
				new("UIStroke", {Color = WHITE, Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border}, b)
				return b
			end
			-- icons drawn from shapes (no emojis): {x, y, width, height, rotation, colour, corner} on a 40x40 grid
			local function icon(b, shapes)
				local holder = new("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(40, 40), BackgroundTransparency = 1, ZIndex = 4}, b)
				new("UIScale", {Scale = b.Size.X.Offset / 50}, holder)
				for _, v in ipairs(shapes) do
					local part = frame(holder, v[1], v[2], v[3], v[4], v[6] or WHITE, v[7] or 2)
					part.AnchorPoint, part.Rotation, part.ZIndex = Vector2.new(0.5, 0.5), v[5] or 0, 4
				end
				return holder
			end
			local function style(b) -- shading, plus the button lights up while pressed
				new("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(130, 130, 140))}, b)
				b.InputBegan:Connect(function(input) if touch(input) then b.BackgroundTransparency = 0 end end)
				b.InputEnded:Connect(function(input) if touch(input) then b.BackgroundTransparency = 0.3 end end)
			end
			local function counter(b)
				local c = label(b, "", b.Size.X.Offset - 16, b.Size.Y.Offset - 14, 18, 14, 12, WHITE)
				c.Font, c.ZIndex, c.TextStrokeTransparency = Enum.Font.GothamBlack, 5, 0
				return c
			end
			local base = round("", 34, 176, 84, DARK)
			local knob = frame(base, 26, 26, 32, 32, WHITE, 16)
			local fire = round("", 496, 172, 68, RED)
			local jumpButton = round("", 516, 110, 50, DARK)
			local crouchButton = round("", 438, 222, 50, DARK)
			local reloadButton = round("", 446, 162, 44, DARK)
			local GOLD, BRASS = Color3.fromRGB(255, 205, 80), Color3.fromRGB(200, 140, 50)
			local bulletIcon = icon(fire, { -- bullet
				{20, 13, 12, 14, 0, GOLD, 6}, {20, 23, 12, 14, 0, BRASS, 0}, {20, 33, 15, 4, 0, GOLD, 1}})
			local clawIcon = icon(fire, { -- three claw slashes
				{10, 21, 5, 32, 30, WHITE, 3}, {20, 20, 6, 36, 30, WHITE, 3}, {30, 19, 5, 32, 30, WHITE, 3}})
			clawIcon.Visible = false
			icon(jumpButton, { -- up arrow
				{14, 13, 6, 18, 45}, {26, 13, 6, 18, -45}, {20, 23, 7, 26}})
			icon(crouchButton, { -- down arrow onto the floor
				{14, 21, 6, 18, -45}, {26, 21, 6, 18, 45}, {20, 11, 7, 18}, {20, 34, 28, 5}})
			local loop = icon(reloadButton, {{29, 12, 5, 13, -55}, {33, 17, 5, 11, 40}}) -- circular arrow
			local ring = frame(loop, 8, 8, 24, 24, WHITE, 12)
			ring.BackgroundTransparency, ring.ZIndex = 1, 4
			new("UIStroke", {Color = WHITE, Thickness = 4}, ring)
			icon(base, {{14, 4, 3, 9, 45}, {26, 4, 3, 9, -45}, {14, 36, 3, 9, -45}, {26, 36, 3, 9, 45},
				{4, 14, 9, 3, -45}, {4, 26, 9, 3, 45}, {36, 14, 9, 3, 45}, {36, 26, 9, 3, -45}})
			knob.ZIndex = 5
			for _, b in ipairs({fire, jumpButton, crouchButton, reloadButton}) do style(b) end

			local stick, stickInput, lookInput, last, fireInput = Vector2.zero, nil, nil, nil, nil
			local scopeView = frame(screen, 0, 0, 580, 280, BLACK)
			scopeView.BackgroundTransparency, scopeView.Visible = 1, false
			local lens = frame(scopeView, 170, 20, 240, 240, BLACK, 120)
			lens.BackgroundTransparency = 1
			new("UIStroke", {Color = BLACK, Thickness = 260}, lens)
			frame(lens, 0, 119, 240, 1, BLACK)
			frame(lens, 119, 0, 1, 240, BLACK)
			local function fresh(input)
				return not frozen and touch(input) and input.UserInputState == Enum.UserInputState.Begin
			end
			local function setStick(input)
				local middle = base.AbsolutePosition + base.AbsoluteSize / 2
				local v = (Vector2.new(input.Position.X, input.Position.Y) - middle) / (base.AbsoluteSize.X / 2)
				if v.Magnitude > 1 then v = v.Unit end
				stick = v
				knob.Position = UDim2.fromOffset(26 + v.X * 28, 26 + v.Y * 28)
			end
			local function crouch()
				if frozen or me.health <= 0 or me.vy ~= 0 then return end
				me.crouch = not me.crouch
				crouchButton.BackgroundColor3 = me.crouch and AMBER or DARK
				sound("step", 0.8, 0.6)
			end
			base.InputBegan:Connect(function(input)
				if fresh(input) then stickInput, holding, drag = input, true, nil setStick(input) end
			end)
			look.InputBegan:Connect(function(input)
				if fresh(input) then lookInput, last = input, input.Position end
			end)
			fire.InputBegan:Connect(function(input)
				if fresh(input) then
					fireInput, holding, drag = input, true, nil
					if not scopeButton then
						aiming = true
						-- shotguns and snipers aim while held and fire on release
						charging = gun.class == "Shotgun" or gun.class == "Sniper"
					end
					if not charging then shoot() end
				end
			end)
			jumpButton.InputBegan:Connect(function(input) if fresh(input) then jump(me) end end)
			crouchButton.InputBegan:Connect(function(input) if fresh(input) then crouch() end end)
			reloadButton.InputBegan:Connect(function(input) if fresh(input) then reload() end end)

			local function same(input, held)
				return held and (input == held or (held.UserInputType == Enum.UserInputType.MouseButton1
					and (input.UserInputType == Enum.UserInputType.MouseMovement
					or input.UserInputType == Enum.UserInputType.MouseButton1)))
			end
			table.insert(match, UIS.InputChanged:Connect(function(input)
				if same(input, stickInput) then setStick(input) end
				if not frozen and same(input, lookInput) then
					local sens = aiming and scopedSens or sensitivity
					me.yaw -= (input.Position.X - last.X) * 0.009 * sens
					pitch = math.clamp(pitch - (input.Position.Y - last.Y) * 0.005 * sens, -0.6, 0.5)
					last = input.Position
				end
			end))
			table.insert(match, UIS.InputEnded:Connect(function(input)
				if same(input, stickInput) then
					stickInput, stick = nil, Vector2.zero
					knob.Position = UDim2.fromOffset(26, 26)
				end
				if same(input, lookInput) then lookInput = nil end
				if same(input, fireInput) then
					fireInput = nil
					if charging and not frozen then shoot() end
					charging = false
					if not scopeButton then aiming = false end
				end
				holding = stickInput ~= nil or fireInput ~= nil
			end))

			-- PC: WASD, Q/E or arrows turn, Space jump, C crouch, F fire, R reload
			local keys = {}
			bindKeys = function()
				CAS:BindActionAtPriority("PhoneShooter", function(_, state, input)
					local key, down = input.KeyCode, state == Enum.UserInputState.Begin
					keys[key] = down or nil
					if down then
						if key == Enum.KeyCode.Space then jump(me)
						elseif key == Enum.KeyCode.C then crouch()
						elseif key == Enum.KeyCode.R then reload()
						elseif key == Enum.KeyCode.G then keys.throw = "nade"
						elseif key == Enum.KeyCode.V then keys.throw = "flash"
						elseif key == Enum.KeyCode.H then keys.heal = true end
					end
					return Enum.ContextActionResult.Sink
				end, false, 3000, Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D,
					Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Left, Enum.KeyCode.Right,
					Enum.KeyCode.Space, Enum.KeyCode.C, Enum.KeyCode.F, Enum.KeyCode.R,
					Enum.KeyCode.G, Enum.KeyCode.V, Enum.KeyCode.H)
			end
			releaseKeys = function() table.clear(keys) end
			if not paused then bindKeys() end

			local shop, tab = nil, "Pistol"
			local refreshItems
			tactical(screen, "SHOP", 394, 6, 54, 30, OLIVE, function()
				if shop then shop:Destroy() shop = nil return end
				shop = new("TextButton", {Position = UDim2.fromOffset(75, 42), Size = UDim2.fromOffset(430, 200),
					BackgroundColor3 = DARK, Text = "", AutoButtonColor = false, ZIndex = 10}, screen)
				local function draw()
					shop:ClearAllChildren()
					corner(shop, 10)
					text(shop, "ARMORY    $" .. coins, 0, 4, 430, 24, 15, AMBER)
					for i, name in ipairs({"Pistol", "SMG", "Rifle", "LMG", "Shotgun", "Sniper", "Items"}) do
						tactical(shop, name, 6 + (i - 1) * 60, 32, 58, 28, tab == name and OLIVE or METAL, function()
							tab = name
							draw()
						end).TextSize = 11
					end
					local shown = 0
					local function card(value, color, fn)
						tactical(shop, value, 10 + shown * 140, 70, 130, 118, color, fn).TextSize = 12
						shown += 1
					end
					if tab == "Items" then
						for _, item in ipairs(ITEMS) do
							card(item.name .. "\n" .. item.info .. "\n\n$" .. item.cost .. "\nYou have " .. stock[item.key],
								METAL, function()
									if coins < item.cost then announce("NOT ENOUGH COINS") return end
									coins -= item.cost
									stock[item.key] += 1
									sound("switch", 0.8)
									refreshItems()
									draw()
								end)
						end
						return
					end
					for _, w in ipairs(GUNS) do
						if w.class == tab then
							local state = gun == w and "EQUIPPED" or owned[w.name] and "OWNED" or "$" .. w.cost
							local damageText = w.pellets > 1 and w.damage .. " x" .. w.pellets or w.damage
							card(w.name .. "\nDamage " .. damageText .. "\nMag " .. w.mag .. "\n\n" .. state,
								gun == w and OLIVE or METAL, function()
									if me.zombie then return end
									if rd.locked then announce("GUNS LOCKED IN THIS MODE") return end
									if not owned[w.name] then
										if coins < w.cost then announce("NOT ENOUGH COINS") return end
										coins -= w.cost
										owned[w.name] = true
									end
									gun, reloading = w, 0
									sound("switch", 0.8)
									buildGun()
									draw()
								end)
						end
					end
				end
				draw()
			end)
			tactical(screen, "MENU", 452, 6, 54, 30, METAL, function()
				stopMatch()
				menu()
			end)

			-- grenades, flashbangs and health kits
			local nadeButton = round("", 392, 228, 42, OLIVE)
			local flashButton = round("", 392, 180, 42, METAL)
			local healButton = round("", 138, 228, 42, Color3.fromRGB(170, 50, 60))
			icon(nadeButton, {{20, 24, 22, 24, 0, Color3.fromRGB(190, 220, 120), 11}, {20, 10, 10, 7}, {27, 12, 5, 16, -35}})
			icon(flashButton, {{23, 13, 8, 20, 30, GOLD}, {20, 21, 18, 6, -10, GOLD}, {17, 29, 7, 20, 30, GOLD}})
			icon(healButton, {{20, 20, 10, 28}, {20, 20, 28, 10}})
			local nadeCount, flashCount, healCount = counter(nadeButton), counter(flashButton), counter(healButton)
			for _, b in ipairs({nadeButton, flashButton, healButton}) do style(b) end
			refreshItems = function()
				nadeCount.Text = stock.nade
				flashCount.Text = stock.flash
				healCount.Text = stock.med
			end
			refreshItems()

			local white = frame(screen, 0, 0, 580, 280, WHITE)
			white.BackgroundTransparency, white.ZIndex = 1, 8

			local function throw(key)
				if frozen or paused or me.zombie or me.health <= 0 or stock[key] <= 0 or os.clock() < nextThrow then return end
				stock[key] -= 1
				nextThrow = os.clock() + 0.8
				refreshItems()
				local dir = (CFrame.Angles(0, me.yaw, 0) * CFrame.Angles(pitch + 0.25, 0, 0)).LookVector
				local body = part(Vector3.new(0.7, 0.9, 0.7), CFrame.new(eye(me)),
					key == "nade" and Color3.fromRGB(60, 80, 40) or Color3.fromRGB(190, 195, 205))
				table.insert(thrown, {owner = me, key = key, part = body, pos = eye(me), v = dir * 45, fuse = key == "nade" and 1.8 or 1.4})
				sound("jump", 0.6, 1.4)
			end

			local function explode(t)
				local at = t.pos + Vector3.new(0, 0.8, 0)
				if t.key == "nade" then
					local boom = part(Vector3.new(1, 1, 1), CFrame.new(at), Color3.fromRGB(255, 150, 50), nil, Enum.PartType.Ball)
					boom.Material = Enum.Material.Neon
					glide(boom, {Size = Vector3.new(16, 16, 16), Transparency = 1}, 0.4)
					Debris:AddItem(boom, 0.45)
					puff(at, Color3.fromRGB(70, 60, 50), 14)
					for _ = 1, 8 do
						local smoke = part(Vector3.new(2, 2, 2), CFrame.new(at), Color3.fromRGB(90, 90, 95), nil, Enum.PartType.Ball)
						glide(smoke, {Position = at + Vector3.new(math.random(-5, 5), math.random(1, 7), math.random(-5, 5)),
							Size = Vector3.new(6, 6, 6), Transparency = 1}, 1.4)
						Debris:AddItem(smoke, 1.45)
					end
					sound("land", 1, 0.3)
					sound("shot", 1, 0.35)
					shake = math.max(shake, math.clamp(0.5 - (at - me.pos).Magnitude / 80, 0, 0.4))
					for _, f in ipairs(fighters) do
						local d = (eye(f) - at).Magnitude
						if f.team ~= t.owner.team and f.health > 0 and d < 14 and sees(map, at, eye(f)) then
							damage(f, 130 * (1 - d / 16), t.owner)
							if not match then return end
						end
					end
				else
					puff(at, WHITE, 18)
					sound("click", 1, 0.4)
					for _, f in ipairs(fighters) do
						local d = (eye(f) - at).Magnitude
						if d < 30 and f.health > 0 and sees(map, at, eye(f)) then
							if f == me and (t.owner == me or t.owner.team ~= me.team) then -- a flash blinds you if you look at it
								local facing = Vector3.new(-math.sin(me.yaw), 0, -math.cos(me.yaw))
								local power = facing:Dot((at - eye(me)).Unit) > 0.3 and 0 or 0.6
								white.BackgroundTransparency = power
								glide(white, {BackgroundTransparency = 1}, power == 0 and 2.5 or 0.8, Enum.EasingStyle.Quad,
									Enum.EasingDirection.In)
							elseif f ~= me and f.team ~= t.owner.team then
								f.blind, f.crouch = 3.5, false
							end
						end
					end
				end
			end

			local function updateThrown(dt)
				for i = #thrown, 1, -1 do
					local t = thrown[i]
					t.fuse -= dt
					t.v -= Vector3.new(0, 60 * dt, 0)
					local nextPos = t.pos + t.v * dt
					if heightAt(map, nextPos) > nextPos.Y then
						if heightAt(map, t.pos) > nextPos.Y or nextPos.Y <= 0 then -- hit the ground or a top
							t.v = Vector3.new(t.v.X * 0.6, -t.v.Y * 0.35, t.v.Z * 0.6)
						else -- bounced off a wall
							t.v = Vector3.new(-t.v.X * 0.4, t.v.Y, -t.v.Z * 0.4)
						end
					else
						t.pos = nextPos
					end
					t.part.CFrame = CFrame.new(t.pos)
					if t.fuse <= 0 then
						table.remove(thrown, i)
						t.part:Destroy()
						explode(t)
						if not match then return end
					end
				end
			end

			local function heal()
				if frozen or paused or me.health <= 0 or me.health >= 100 or stock.med <= 0 then return end
				stock.med -= 1
				me.health = 100
				refreshItems()
				announce("HEALED")
				sound("switch", 1, 1.4)
			end
			nadeButton.InputBegan:Connect(function(input) if fresh(input) then throw("nade") end end)
			flashButton.InputBegan:Connect(function(input) if fresh(input) then throw("flash") end end)
			healButton.InputBegan:Connect(function(input) if fresh(input) then heal() end end)

			local scopeToggle = round("", 520, 56, 46, DARK)
			local sight = icon(scopeToggle, {{20, 8, 4, 13}, {20, 32, 4, 13}, {8, 20, 13, 4}, {32, 20, 13, 4}, {20, 20, 5, 5, 0, RED, 3}})
			local rim = frame(sight, 7, 7, 26, 26, WHITE, 13)
			rim.BackgroundTransparency, rim.ZIndex = 1, 4
			new("UIStroke", {Color = WHITE, Thickness = 3}, rim)
			style(scopeToggle)
			scopeToggle.Visible = scopeButton
			scopeToggle.InputBegan:Connect(function(input)
				if fresh(input) and not me.zombie then aiming = not aiming end
			end)

			-- your button layout
			local buttons = {move = base, fire = fire, jump = jumpButton, crouch = crouchButton, reload = reloadButton,
				nade = nadeButton, flash = flashButton, heal = healButton,
				scope = scopeToggle}
			local defaults = {}
			for name, b in pairs(buttons) do
				defaults[name] = b.Position
				b.Position = layout[name] or b.Position
			end
			local editing, held, heldFrom, heldStart
			for name, b in pairs(buttons) do
				b.InputBegan:Connect(function(input)
					if editing and touch(input) and input.UserInputState == Enum.UserInputState.Begin then
						held, heldFrom, heldStart, drag = name, input.Position, b.Position, nil
					end
				end)
			end
			table.insert(match, UIS.InputChanged:Connect(function(input)
				if not held or (input.UserInputType ~= Enum.UserInputType.Touch
					and input.UserInputType ~= Enum.UserInputType.MouseMovement) then return end
				local b, d = buttons[held], (input.Position - heldFrom) / scale.Scale
				-- clamped, so a button can never leave the screen
				b.Position = UDim2.fromOffset(
					math.clamp(heldStart.X.Offset + d.X, 0, 580 - b.Size.X.Offset),
					math.clamp(heldStart.Y.Offset + d.Y, 0, 280 - b.Size.Y.Offset))
				layout[held] = b.Position
			end))
			table.insert(match, UIS.InputEnded:Connect(function(input)
				if touch(input) then held = nil end
			end))

			local panel
			local function freeze(on)
				frozen, holding = on, on
				stickInput, fireInput, lookInput, stick = nil, nil, nil, Vector2.zero
				knob.Position = UDim2.fromOffset(26, 26)
				if panel then panel:Destroy() panel = nil end
				editing, held = false, nil
			end
			local function settings()
				freeze(true)
				panel = new("TextButton", {Size = UDim2.fromOffset(580, 280), BackgroundColor3 = DARK,
					Text = "", AutoButtonColor = false, BorderSizePixel = 0}, screen) -- blocks presses below
				panel.Active, panel.ZIndex, panel.BackgroundTransparency = true, 20, 0.1
				text(panel, "SETTINGS  (game paused)", 0, 20, 580, 28, 18, AMBER)
				local function slider(y, name, get, set)
					local value = text(panel, "", 190, y, 200, 32, 13)
					local function show() value.Text = name .. " " .. string.format("%.1f", get()) end
					show()
					tactical(panel, "-", 140, y, 44, 32, METAL, function() set(math.max(0.2, get() - 0.1)) show() end)
					tactical(panel, "+", 396, y, 44, 32, METAL, function() set(math.min(3, get() + 0.1)) show() end)
					return show
				end
				slider(54, "Sensitivity", function() return sensitivity end, function(v) sensitivity = v end)
				local showScoped = slider(94, "Scoped", function() return scopedSens end, function(v) scopedSens = v end)
				tactical(panel, "Match", 450, 94, 70, 32, METAL, function() scopedSens = sensitivity showScoped() end)
				local toggle
				toggle = tactical(panel, "Scope button: " .. (scopeButton and "ON" or "OFF"), 190, 134, 200, 32, METAL, function()
					scopeButton = not scopeButton
					scopeToggle.Visible, aiming = scopeButton, false
					toggle.Text = "Scope button: " .. (scopeButton and "ON" or "OFF")
				end)
				tactical(panel, "Move buttons", 90, 176, 195, 36, OLIVE, function()
					-- dim everything under the buttons (ZIndex 3) so only they can be dragged
					panel:ClearAllChildren()
					panel.ZIndex, panel.BackgroundTransparency, editing = 2, 0.35, true
					text(panel, "Drag your buttons", 0, 80, 580, 24, 16)
					tactical(panel, "DONE", 230, 120, 120, 38, OLIVE, settings)
					tactical(panel, "Reset buttons", 220, 168, 140, 34, METAL, function()
						for name, b in pairs(buttons) do b.Position = defaults[name] end
						table.clear(layout)
					end)
				end)
				tactical(panel, "Reset buttons", 295, 176, 195, 36, METAL, function()
					for name, b in pairs(buttons) do b.Position = defaults[name] end
					table.clear(layout)
				end)
				tactical(panel, "RESUME", 230, 228, 120, 38, AMBER, function() freeze(false) end)
			end
			tactical(screen, "SET", 394, 40, 54, 26, METAL, settings)
			local boardPanel
			tactical(screen, "RANK", 452, 40, 54, 26, METAL, function()
				if boardPanel then boardPanel:Destroy() boardPanel = nil return end
				boardPanel = new("TextButton", {Position = UDim2.fromOffset(0, 70), Size = UDim2.fromOffset(580, 160),
					BackgroundColor3 = DARK, BackgroundTransparency = 0.15, Text = "", AutoButtonColor = false,
					ZIndex = 9}, screen)
				ranking(boardPanel, 8, 144)
			end)

			tactical(screen, "MENU", 452, 6, 54, 30, METAL, function()
				stopMatch()
				menu()
			end)

			local function leader() -- who is ahead when the clock hits zero
				if mode == "Zombie" then return "Blue" end -- survivors lasted
				if mode == "Bomb" then return "Blue" end -- never planted
				if mode == "CTF" or mode == "Hill" then
					local b, r = math.floor(teamScore.Blue), math.floor(teamScore.Red)
					return b > r and "Blue" or r > b and "Red" or nil
				end
				local score, health = {}, {}
				for _, f in ipairs(fighters) do
					if rd.lives then
						score[f.team] = (score[f.team] or 0) + f.lives
						health[f.team] = (health[f.team] or 0) + math.max(0, f.health)
					else
						score[f.team] = scoreOf(f)
					end
				end
				local best, top, tie = nil, -1, false
				for team, v in pairs(score) do
					local value = v * 100000 + (health[team] or 0)
					if value > top then best, top, tie = team, value, false
					elseif value == top then tie = true end
				end
				if not tie then return best end
				return nil
			end

			local function setBomb() -- one attacker starts with it
				if mode ~= "Bomb" then return end
				local b = rd.bomb
				if not b then
					b = {part = part(Vector3.new(2, 1.2, 1.4), CFrame.new(), BLACK),
						lamp = part(Vector3.new(0.6, 0.6, 0.6), CFrame.new(), RED)}
					rd.bomb = b
				end
				local reds = {}
				for _, f in ipairs(fighters) do
					if f.team == "Red" then table.insert(reds, f) end
				end
				b.carrier = me.team == "Red" and me or reds[math.random(#reds)]
				b.pos, b.planted, b.progress, b.fuse, b.beep = b.carrier.pos, false, 0, 40, 0
			end

			local function updateBomb(dt)
				local b = rd.bomb
				local function near(f, team, range)
					return f.team == team and f.health > 0 and (f.pos - b.pos).Magnitude < range
				end
				if not b.planted then
					if b.carrier and b.carrier.health <= 0 then
						b.carrier, b.progress = nil, 0
						announce("BOMB DROPPED")
					end
					if not b.carrier then
						for _, f in ipairs(fighters) do
							if near(f, "Red", 4) then b.carrier = f break end
						end
					end
					if b.carrier then
						b.pos = b.carrier.pos
						b.progress = (b.pos - hill).Magnitude < 10 and b.progress + dt or 0
						if b.progress >= 3 then
							b.planted, b.carrier, b.progress = true, nil, 0
							announce("BOMB PLANTED")
						end
					end
				else
					local defusing = false
					for _, f in ipairs(fighters) do
						if near(f, "Blue", 6) then defusing = true end
					end
					b.progress = defusing and b.progress + dt or 0
					b.fuse -= dt
					b.beep -= dt
					if b.beep <= 0 then
						b.beep = math.max(0.2, b.fuse / 30)
						sound("click", 0.7, 2)
					end
					if b.progress >= 5 then roundWin("Blue") return end
					if b.fuse <= 0 then
						puff(b.pos + Vector3.new(0, 2, 0), AMBER, 40)
						roundWin("Red")
						return
					end
				end
				local at = b.pos + Vector3.new(0, b.carrier and 6 or 0.6, 0)
				b.part.CFrame = CFrame.new(at)
				b.lamp.CFrame = CFrame.new(at + Vector3.new(0, 0.9, 0))
				b.lamp.Color = os.clock() % 0.6 < 0.3 and RED or WHITE
			end

			local function newRound()
				rd.between, rd.time, rd.num = nil, rd.limit, rd.num + 1
				teamScore.Blue, teamScore.Red = 0, 0
				for _, t in ipairs(thrown) do t.part:Destroy() end
				table.clear(thrown)
				for _, flag in pairs(flags) do flag.carrier, flag.pos, flag.away = nil, flag.home, 0 end
				for _, f in ipairs(fighters) do
					f.start, f.lives = f.kills, rd.lives
					if zombies and f.team ~= f.team0 then -- cure the infected
						f.team, f.color, f.zombie = f.team0, f.color0, false
						if not f.player then f.name = prefix(f) .. f.base end
						f.dot.BackgroundColor3 = f.player and WHITE or f.color0
						soldier(f, f.color0)
						if f.player then buildGun() end
					end
					f.pos, f.health, f.next, f.vy, f.crouch = spawnFor(f), 100, nil, 0, false
					f.blind, f.climbing, f.fall, f.cool = nil, nil, 0, 1.5
					f.wanderTime, f.stuck, f.lastPos, f.spin = 0, 0, nil, 0
					if not f.player then shopFor(f) end
					f.model.Parent = not f.player and world or nil
				end
				reloading, ammo[gun.name] = 0, gun.mag
				crouchButton.BackgroundColor3 = DARK
				arm()
				setBomb()
				announce("ROUND " .. rd.num)
			end

			arm()
			setBomb()
			table.insert(match, Run.Heartbeat:Connect(function(dt)
				if paused or frozen then return end
				dt = math.min(dt, 0.05)
				if rd.between then
					rd.between -= dt
					if rd.between <= 0 then newRound() end
					return
				end
				recoil = math.max(0, recoil - dt * 7)
				shake = math.max(0, shake - dt)
				if reloading > 0 then
					reloading -= dt
					if reloading <= 0 then
						ammo[gun.name] = gun.mag
						sound("click", 1, 0.8)
					end
				end
				if keys.throw then throw(keys.throw) keys.throw = nil end
				if keys.heal then heal() keys.heal = nil end
				updateThrown(dt)
				if not match then return end
				-- objectives
				if mode == "CTF" then
					for team, flag in pairs(flags) do
						local carrier = flag.carrier
						if carrier and carrier.health <= 0 then
							flag.carrier, carrier = nil, nil
						end
						for _, f in ipairs(fighters) do
							if f.health > 0 and not flag.carrier and (f.pos - flag.pos).Magnitude < 4 then
								if f.team ~= team then
									flag.carrier, flag.away = f, 0
									announce(f.name .. " took the " .. team .. " flag")
								elseif flag.pos ~= flag.home then
									flag.pos = flag.home
									announce(team .. " flag returned")
								end
							end
						end
						if flag.carrier then
							flag.pos = flag.carrier.pos
							local other = flag.carrier.team
							if (flag.pos - bases[other]).Magnitude < 5 and flags[other].pos == flags[other].home then
								teamScore[other] += 1
								flag.carrier, flag.pos = nil, flag.home
								announce(other .. " captured the flag!")
								if teamScore[other] >= goal then roundWin(other) return end
							end
						elseif flag.pos ~= flag.home then
							flag.away += dt
							if flag.away > 10 then flag.pos = flag.home end
						end
						local lift = flag.carrier and 3 or 0
						flag.pole.CFrame = CFrame.new(flag.pos + Vector3.new(0, 4.5 + lift, 0))
						flag.cloth.CFrame = CFrame.new(flag.pos + Vector3.new(1.4, 8 + lift, 0))
						flag.dot.Position = UDim2.fromOffset(flag.pos.X / CELL * dot_, flag.pos.Z / CELL * dot_)
					end
				elseif mode == "Hill" then
					local inside = {}
					for _, f in ipairs(fighters) do
						if f.health > 0 and (f.pos - hill).Magnitude < 12 then inside[f.team] = true end
					end
					local owner = inside.Blue ~= inside.Red and (inside.Blue and "Blue" or "Red")
					if owner then
						teamScore[owner] += dt
						if teamScore[owner] >= goal then roundWin(owner) return end
					end
				end
				if mode == "Bomb" then
					updateBomb(dt)
					if not match or rd.between then return end
				end
				if rd.limit > 0 and not (rd.bomb and rd.bomb.planted) then
					rd.time -= dt
					if rd.time <= 0 then roundWin(leader()) return end
				end
				for _, f in ipairs(fighters) do
					f.cool -= dt
					if f.health <= 0 then
						f.back -= dt
						f.moving = false
						if f.back <= 0 and (not rd.lives or f.lives > 0) then
							f.pos, f.health, f.next, f.vy, f.crouch = spawnFor(f), 100, nil, 0, false
							f.blind, f.climbing = nil, nil
							f.wanderTime, f.stuck, f.lastPos, f.spin = 0, 0, nil, 0
							if not f.player then shopFor(f) end
							if f.zombie then soldier(f, RED) end
							if f.player then f.model.Parent = nil else f.model.Parent = world end
							if f.player then
								reloading, ammo[gun.name] = 0, gun.mag
								crouchButton.BackgroundColor3 = DARK
							end
						end
					elseif f.player then
						local turn = ((keys[Enum.KeyCode.Q] or keys[Enum.KeyCode.Left]) and 1 or 0)
							- ((keys[Enum.KeyCode.E] or keys[Enum.KeyCode.Right]) and 1 or 0)
						f.yaw += turn * 2.4 * dt
						local x = stick.X + (keys[Enum.KeyCode.D] and 1 or 0) - (keys[Enum.KeyCode.A] and 1 or 0)
						local z = stick.Y + (keys[Enum.KeyCode.S] and 1 or 0) - (keys[Enum.KeyCode.W] and 1 or 0)
						local step = CFrame.Angles(0, f.yaw, 0):VectorToWorldSpace(Vector3.new(x, 0, z))
						if step.Magnitude > 1 then step = step.Unit end
						f.moving = step.Magnitude > 0.15
						f.pos = move(map, f.pos, step * (f.crouch and 7 or f.zombie and 16 or gun.class == "LMG" and 11 or 14) * dt)
						if (fireInput and not charging) or keys[Enum.KeyCode.F] then shoot() end
						if not match then return end
					elseif f.blind and f.blind > 0 then -- flashed: stumbles around, cannot see or attack
						f.blind -= dt
						f.moving, f.next = false, nil
						f.yaw += math.sin(f.blind * 9) * 4 * dt
					else
						local target, distance = nil, 999
						for _, o in ipairs(fighters) do
							local d = (o.pos - f.pos).Magnitude
							if o.team ~= f.team and o.health > 0 and d < distance then target, distance = o, d end
						end
						f.moving = false
						-- where this bot wants to be
						local objective = target and target.pos
						local carrying = false
						if mode == "CTF" then
							local own = flags[f.team]
							local theirFlag = flags[f.team == "Blue" and "Red" or "Blue"]
							carrying = theirFlag.carrier == f
							if carrying then objective = bases[f.team]
							elseif own.carrier then objective = own.carrier.pos
							elseif not theirFlag.carrier then objective = theirFlag.pos end
						elseif mode == "Hill" and (f.pos - hill).Magnitude > 8 then
							objective = hill
						elseif mode == "Bomb" then
							local b = rd.bomb
							if b.carrier == f then
								objective, carrying = hill, true
							elseif f.team == "Red" and not b.planted and not b.carrier then
								objective, carrying = b.pos, true
							elseif f.team == "Blue" and b.planted then
								objective, carrying = b.pos, true
							elseif (f.pos - hill).Magnitude > 14 then
								objective = hill
							end
							if carrying and (f.pos - objective).Magnitude < 3 then objective, carrying = nil, false end
						end
						-- not getting anywhere? go somewhere else for a moment
						local wandering = (f.wanderTime or 0) > 0
						if wandering then
							f.wanderTime -= dt
							objective = f.wander
						end
						-- take ramps to reach another floor
						local direct
						if objective then
							local mineB, goalB = insideOf(map, f.pos), insideOf(map, objective)
							local level = math.floor((f.pos.Y + 1) / 7)
							if goalB and objective.Y > f.pos.Y + 3 and goalB.ramps[level] then
								local ramp = goalB.ramps[level]
								if (f.pos - ramp[1]).Magnitude < 3 then f.climbing = ramp end
								objective, direct = ramp[1], level > 0
							elseif mineB and objective.Y < f.pos.Y - 3 and mineB.ramps[level - 1] then
								local ramp = mineB.ramps[level - 1]
								if (f.pos - ramp[2]).Magnitude < 3 then f.climbing = {ramp[2], ramp[1]} end
								objective, direct = ramp[2], true
							elseif f.pos.Y > 3 then direct = true end
							if f.climbing then
								objective, direct = f.climbing[2], true
								if (f.pos - objective).Magnitude < 2.5 then f.climbing = nil end
							end
						end
						local aim = objective
						local visible = target and distance < 55 and sees(map, eye(f), eye(target))
						local fighting = false
						if f.zombie then
							if target and distance < 4 and f.cool <= 0 then
								f.cool = 1
								damage(target, diff.damage * 2, f)
								if not match then return end
							end
						elseif visible then
							fighting, aim = true, target.pos
							if math.random() < dt * 0.6 then f.crouch = not f.crouch end
							if math.random() < dt * 0.3 then jump(f) end
							local off = math.atan2(f.pos.X - target.pos.X, f.pos.Z - target.pos.Z) - f.yaw
							if f.cool <= 0 and math.cos(off) > 0.96 then
								f.cool = diff.wait + math.random() * 0.4
								local lands = math.random() < diff.hit * (target.crouch and 0.65 or 1)
								local flare = f.parts.flash
								flare.Transparency = 0.1
								task.delay(0.06, function() flare.Transparency = 1 end)
								tracer(flare.Position, eye(target) + Vector3.new(0, -1, 0)
									+ (lands and Vector3.zero or Vector3.new(math.random(-4, 4), 1, math.random(-4, 4))))
								fireSound(f.gun, math.clamp(0.6 - distance / 100, 0, 0.5))
								local power = 1 + (f.gun and math.min(f.gun.cost, 200) / 300 or 0)
								if lands then damage(target, diff.damage * power, f) end
								if not match then return end
							end
						end
						if visible and distance > 14 and f.items and math.random() < dt * 0.4 then
							local key = f.items.nade and "nade" or f.items.flash and "flash"
							if key then
								f.items[key] = nil
								local v = (target.pos - f.pos).Unit * math.min(45, distance * 1.3) + Vector3.new(0, 16, 0)
								local body = part(Vector3.new(0.7, 0.9, 0.7), CFrame.new(eye(f)), Color3.fromRGB(60, 80, 40))
								table.insert(thrown, {owner = f, key = key, part = body, pos = eye(f), v = v, fuse = 1.6})
							end
						end
						if f.items and f.items.med and f.health < 35 then
							f.items.med, f.health = nil, 100
						end
						local travel = objective and (carrying or f.climbing or wandering or not fighting)
						f.stuck = travel and (f.stuck or 0) + dt or 0
						if f.stuck >= 1 then
							if f.lastPos and (f.pos - f.lastPos).Magnitude < 2.5 then
								local c = open[math.random(#open)]
								f.wander, f.wanderTime = cellPos(c[1], c[2]), 2.5
								f.next, f.climbing = nil, nil
							end
							f.stuck, f.lastPos = 0, f.pos
						end
						if travel then
							f.crouch = false
							if not f.next or ((f.next - f.pos) * Vector3.new(1, 0, 1)).Magnitude < 0.6 then
								local dist = flood(map, cellOf(objective))
								local x, z = cellOf(f.pos)
								local best = dist[x + z * N] or 999
								f.next = cellPos(x, z)
								for _, d in ipairs({{1,0},{-1,0},{0,1},{0,-1}}) do
									local v = dist[x + d[1] + (z + d[2]) * N]
									if v and v < best then best, f.next = v, cellPos(x + d[1], z + d[2]) end
								end
								if direct or (best == 0 and (objective - f.pos).Magnitude > 0.5) then
									f.next = objective
								elseif not clearPath(map, f.pos, f.next) then
									f.next = cellPos(x, z) -- step back to the middle of this square first
								end
							end
							local way = (f.next - f.pos) * Vector3.new(1, 0, 1)
							if way.Magnitude > 0.1 then
								local ahead = heightAt(map, f.pos + way.Unit * 2.5, 4)
								if ahead > f.pos.Y + 1.2 and ahead <= f.pos.Y + 4 then jump(f) end
								local speed = diff.speed * (f.zombie and 1.25 or 1)
								f.pos = move(map, f.pos, way.Unit * math.min(speed * dt, way.Magnitude))
								f.moving = true
								if not fighting then aim = f.next end
							end
						end
						if aim then
							local flat = (aim - f.pos) * Vector3.new(1, 0, 1)
							if flat.Magnitude > 0.1 then
								-- a spring: eases in, then eases out or overshoots a little
								local turn = (math.atan2(-flat.X, -flat.Z) - f.yaw + math.pi) % (math.pi * 2) - math.pi
								local snap = level == "Easy" and 70 or level == "Medium" and 140 or 280
								f.damp = f.damp or 0.45 + math.random() * 0.55 -- low = bouncy, high = smooth
								f.spin = (f.spin or 0) + (turn * snap - (f.spin or 0) * 2 * math.sqrt(snap) * f.damp) * dt
								f.yaw += f.spin * dt
							end
						end
					end
					if not f.player and f.health > 0 then -- bots keep a little distance from each other
						for _, o in ipairs(fighters) do
							local apart = (f.pos - o.pos) * Vector3.new(1, 0, 1)
							if o ~= f and o.health > 0 and apart.Magnitude < 2.6 and math.abs(f.pos.Y - o.pos.Y) < 3 then
								local push = apart.Magnitude > 0.05 and apart.Unit
									or Vector3.new(math.random() - 0.5, 0, math.random() - 0.5)
								f.pos = move(map, f.pos, push * 7 * dt)
							end
						end
					end
					-- gravity, landing and footsteps
					if f.health > 0 then
						local floor = heightAt(map, f.pos, 1.2)
						if f.vy == 0 and floor > f.pos.Y and floor <= f.pos.Y + 1.3 then
							f.pos = Vector3.new(f.pos.X, floor, f.pos.Z)
						end
						if f.vy > 0 and heightAt(map, f.pos + Vector3.new(0, 4.5, 0)) > f.pos.Y + 4.5 then f.vy = 0 end
						if f.vy ~= 0 or f.pos.Y > floor + 0.01 then
							f.vy -= 60 * dt
							local y = f.pos.Y + f.vy * dt
							if y <= floor and f.vy < 0 then
								y, f.vy = floor, 0
								sound("land", f.player and 0.4 or 0, 1.2)
							end
							f.pos = Vector3.new(f.pos.X, y, f.pos.Z)
						end
						f.step -= dt
						if f.moving and f.vy == 0 and f.step <= 0 then
							f.step = f.crouch and 0.55 or 0.3
							local near = f.player and 0.5 or math.clamp(0.35 - (f.pos - me.pos).Magnitude / 110, 0, 0.3)
							sound("step", near * (f.crouch and 0.4 or 1), f.crouch and 1.1 or 1.8)
						end
					end
					if f.player and f.health <= 0 and not f.model.Parent then f.model.Parent = world end
					pose(f, dt)
					f.dot.Position = UDim2.fromOffset(f.pos.X / CELL * dot_, f.pos.Z / CELL * dot_)
					f.dot.Visible = f.health > 0
				end

				-- camera and first person gun
				local moving = me.moving and me.vy == 0 and me.health > 0
				if moving then bobTime += dt * (me.crouch and 7 or 12) end
				local bob = moving and math.sin(bobTime) * 0.12 or 0
				local height = me.health <= 0 and 1 or me.crouch and 2.5 or 3.9
				camera.CFrame = CFrame.new(me.pos + Vector3.new(0, height + math.abs(bob), 0))
					* CFrame.Angles(0, me.yaw, 0)
					* CFrame.Angles(pitch + recoil * 0.025, 0, math.sin(shake * 60) * shake * 0.1)
				local dead = me.health <= 0
				watched = nil
				if dead then
					local list = {}
					for _, f in ipairs(fighters) do
						if f ~= me and f.health > 0 and (solo or f.team == me.team) then
							table.insert(list, f)
						end
					end
					if #list > 0 then
						watched = list[(watching - 1) % #list + 1]
						-- stay behind them without going inside a wall
						local head = watched.pos + Vector3.new(0, 4, 0)
						local back = CFrame.Angles(0, watched.yaw, 0):VectorToWorldSpace(Vector3.new(0, 0, 1))
						local spot = head
						for i = 1, 14 do
							local try = head + back * (i * 0.5) + Vector3.new(0, i * 0.2, 0)
							if heightAt(map, try) > try.Y then break end
							spot = try
						end
						camera.CFrame = CFrame.lookAt(spot, head + back * -4)
					end
					specLabel.Text = watched and "Watching " .. watched.name or "No teammates alive"
				end
				specLabel.Visible, previous.Visible, following.Visible = dead, dead, dead
				for _, c in ipairs(cross) do c[1].Visible = not dead end

				-- name tags, placed by projecting each head onto the screen
				local focal = 140 / math.tan(math.rad(camera.FieldOfView / 2))
				for f, tag in pairs(tags) do
					local top = f.pos + Vector3.new(0, f.crouch and 4.3 or 5.9, 0)
					local rel = camera.CFrame:PointToObjectSpace(top)
					local show = f.health > 0 and rel.Z < -2 and rel.Magnitude < 60
						and sees(map, camera.CFrame.Position, top)
					tag.Visible = show
					if show then
						tag.Position = UDim2.fromOffset(290 - rel.X / rel.Z * focal, 140 + rel.Y / rel.Z * focal)
						tag.Text = f.name
						tag.TextColor3 = solo and f.color or f.team == "Blue" and BLUE or RED
					end
				end

				if dead or me.zombie or reloading > 0 then aiming = false end
				local sniper = aiming and gun.class == "Sniper"
				local fov = sniper and 22 or aiming and 48 or 72
				camera.FieldOfView += (fov - camera.FieldOfView) * math.min(1, dt * 14)
				scopeView.Visible = sniper
				scopeToggle.BackgroundColor3 = aiming and AMBER or DARK
				if sniper then
					for _, c in ipairs(cross) do c[1].Visible = false end
				end

				local dip = reloading > 0 and math.sin(math.clamp(1 - reloading / gun.reload, 0, 1) * math.pi) or 0
				local hold = camera.CFrame * CFrame.new(0.75 + bob * 0.5, -0.75 - dip + math.abs(bob) * 0.5,
					-1.5 + recoil * 0.35) * CFrame.Angles(recoil * 0.12 - dip * 0.8, 0, dip * 0.5)
				if aiming and not sniper then hold = camera.CFrame * CFrame.new(0, -0.42, -1.3 + recoil * 0.3) end
				if dead or sniper then hold = CFrame.new(0, -100, 0) end -- hide your gun
				for _, v in ipairs(view) do v[1].CFrame = hold * v[2] end

				local gap = 8 + recoil * 9 + (me.moving and 4 or 0) - (me.crouch and 3 or 0)
				for _, c in ipairs(cross) do
					c[1].Position = UDim2.fromOffset(290 + c[2][1] * gap, 140 + c[2][2] * gap)
				end
				-- score board
				local other = me.team == "Blue" and "Red" or "Blue"
				if rd.kills then
					local best = 0
					for _, f in ipairs(fighters) do
						if f.team ~= me.team then best = math.max(best, scoreOf(f)) end
					end
					mine_.Text, theirs.Text = scoreOf(me), best
					middle.Text = "FIRST TO " .. goal
				elseif zombies or rd.lives then
					local count = {Blue = 0, Red = 0}
					for _, f in ipairs(fighters) do
						count[f.team] += zombies and 1 or f.lives or 0
					end
					mine_.Text = zombies and count.Blue or count[me.team]
					theirs.Text = zombies and count.Red or count[other]
					middle.Text = zombies and "SURVIVE" or mode == "Lives" and "LIVES LEFT" or "ELIMINATE"
				else
					mine_.Text, theirs.Text = math.floor(teamScore[me.team]), math.floor(teamScore[other])
					middle.Text = (mode == "CTF" and "CAPTURE " or "HOLD HILL ") .. goal
				end
				if mode == "Bomb" then
					local b = rd.bomb
					middle.Text = b.planted and "BOMB " .. math.max(0, math.ceil(b.fuse)) .. "s"
						or (me.team == "Red" and "PLANT THE BOMB" or "DEFEND SITE")
				end
				local theirWins = 0
				for k, v in pairs(rd.wins) do
					if k ~= me.team then theirWins = math.max(theirWins, v) end
				end
				middle.Text ..= "\nR" .. rd.num .. "  " .. (rd.wins[me.team] or 0) .. "-" .. theirWins
					.. (rd.limit > 0 and not (rd.bomb and rd.bomb.planted) and "  " .. math.max(0, math.ceil(rd.time)) .. "s" or "")

				-- the arrow points where you should head
				local where, info = nil, ""
				if mode == "CTF" then
					if flags[other].carrier == me then where, info = bases[me.team], "BRING IT HOME"
					else where, info = flags[other].pos, "ENEMY FLAG" end
				elseif mode == "Bomb" then
					local b = rd.bomb
					if me.team == "Blue" then
						where, info = b.planted and b.pos or hill, b.planted and "DEFUSE: STAND ON IT" or "BOMB SITE"
					elseif b.planted then where, info = b.pos, "GUARD THE BOMB"
					elseif b.carrier == me then where, info = hill, "PLANT: STAND HERE"
					elseif not b.carrier then where, info = b.pos, "PICK UP THE BOMB"
					else where, info = hill, "BOMB SITE" end
					if b.progress > 0 then
						info = b.planted and "DEFUSING " .. math.floor(b.progress * 20) .. "%"
							or "PLANTING " .. math.floor(b.progress * 33) .. "%"
					end
				elseif mode == "Hill" then
					where, info = hill, "THE HILL"
				end
				arrow.Visible = where ~= nil
				arrowInfo.Visible = where ~= nil
				if where then
					local to = where - me.pos
					arrow.Rotation = -math.deg(math.atan2(-to.X, -to.Z) - me.yaw)
					arrowInfo.Text = info .. "  " .. math.floor(to.Magnitude) .. "m"
				end
				me_.Position = UDim2.fromOffset(2 + me.pos.X / CELL * dot_, 2 + me.pos.Z / CELL * dot_)
				me_.Rotation = -math.deg(me.yaw)

				local hp = math.max(0, math.ceil(me.health))
				healthBar.Size = UDim2.fromOffset(192 * hp / 100, 16)
				healthBar.BackgroundColor3 = hp > 35 and Color3.fromRGB(100, 200, 90) or RED
				healthText.Text = hp > 0 and "+ " .. hp or "RESPAWNING"
				bulletIcon.Visible, clawIcon.Visible = not me.zombie, me.zombie == true
				ammoText.Text = me.zombie and "CLAWS" or ammo[gun.name] .. " / " .. gun.mag .. "\n" .. gun.name:upper()
				ammoText.TextSize = 13
			end))
		end

		menu = function()
			screen:ClearAllChildren()
			local back = frame(screen, 0, 0, 580, 280, DARK)
			new("UIGradient", {Rotation = 35, Color = ColorSequence.new(WHITE, Color3.fromRGB(150, 170, 120))}, back)
			for i = 0, 12 do -- camo stripes
				local s = frame(screen, i * 52 - 30, -40, 16, 380, OLIVE)
				s.Rotation, s.BackgroundTransparency = 30, 0.82
			end
			text(screen, "ARENA STRIKE", 0, 12, 580, 36, 30, AMBER).Font = Enum.Font.GothamBlack
			text(screen, "SELECT YOUR MISSION", 0, 46, 580, 16, 11)
			local mode, side, level, bots, blue = "FFA", "Blue", "Easy", 5, 50
			local function row(y, title, names, current, width, pick)
				text(screen, title, 20, y, 90, 30, 11)
				local made = {}
				for i, name in ipairs(names) do
					made[i] = tactical(screen, name, 115 + (i - 1) * (width + 6), y, width, 30,
						name == current and OLIVE or METAL, function()
							pick(name)
							for _, b in ipairs(made) do b.BackgroundColor3 = b.Text == name and OLIVE or METAL end
						end)
					made[i].TextSize = 12
				end
			end
			local function stepper(x, y, get, change)
				local value = text(screen, get(), x + 34, y, 112, 30, 12)
				tactical(screen, "-", x, y, 30, 30, METAL, function() change(-1) value.Text = get() end)
				tactical(screen, "+", x + 150, y, 30, 30, METAL, function() change(1) value.Text = get() end)
			end
			local MODES = {{"FFA", "Everyone for themselves"}, {"Team", "Team deathmatch"}, {"CTF", "Capture the flag"},
				{"Zombie", "Blue survives, Red infects"}, {"Hill", "Hold the hill"}, {"Elim", "One life each"},
				{"OneTap", "Any hit kills"}, {"GunGame", "New gun every kill"}, {"Snipers", "AWP only"},
				{"Heads", "Only headshots count"}, {"Vampire", "Hits heal you"}, {"Lives", "Three lives each"}, {"Bomb", "Red plants, Blue defuses"}}
			text(screen, "MODE", 20, 66, 90, 30, 11)
			local modeButton
			modeButton = tactical(screen, mode .. "  -  tap to change", 115, 66, 446, 30, OLIVE, function()
				local picker = new("TextButton", {Size = UDim2.fromOffset(580, 280), BackgroundColor3 = DARK,
					Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 20}, screen)
				text(picker, "SELECT A GAMEMODE", 0, 8, 580, 26, 18, AMBER)
				for i, m in ipairs(MODES) do
					local b = tactical(picker, m[1] .. "\n" .. m[2], 14 + (i - 1) % 4 * 139, 40 + math.floor((i - 1) / 4) * 58,
						135, 52, m[1] == mode and OLIVE or METAL, function()
							mode = m[1]
							modeButton.Text = mode .. "  -  tap to change"
							picker:Destroy()
						end)
					b.TextSize = 10
				end
			end)
			modeButton.TextSize = 12
			row(102, "YOUR TEAM", {"Blue", "Red"}, side, 80, function(v) side = v end)
			row(138, "DIFFICULTY", {"Easy", "Medium", "Hard"}, level, 80, function(v) level = v end)
			local function numberBox(title, x, key, default, low, high)
				text(screen, title, x, 138, 62, 30, 10)
				local box = new("TextBox", {Position = UDim2.fromOffset(x + 62, 138), Size = UDim2.fromOffset(40, 30),
					BackgroundColor3 = METAL, BorderSizePixel = 0, TextColor3 = WHITE, Font = Enum.Font.GothamBlack,
					TextSize = 12, ClearTextOnFocus = false, Text = tostring(MORE[key] or default)}, screen)
				local function save()
					MORE[key] = math.clamp(math.floor(tonumber(box.Text) or default), low, high)
				end
				box:GetPropertyChangedSignal("Text"):Connect(save)
				box.FocusLost:Connect(function()
					save()
					box.Text = tostring(MORE[key])
				end)
			end
			numberBox("ROUNDS", 368, "rounds", 3, 1, 99)
			numberBox("SECONDS", 472, "seconds", 150, 0, 999)
			text(screen, "PLAYERS", 20, 174, 90, 30, 11)
			stepper(115, 174, function() return "Bots: " .. bots end,
				function(d) bots = math.clamp(bots + d, 1, 21) end)
			stepper(325, 174, function() return "Blue " .. blue .. "% / Red " .. 100 - blue .. "%" end,
				function(d) blue = math.clamp(blue + d * 10, 0, 100) end)
			local mapButton
			mapButton = tactical(screen, "MAP: " .. (chosenMap and chosenMap.name or "Random"), 20, 222, 170, 42, METAL, function()
				local picker = new("TextButton", {Size = UDim2.fromOffset(580, 280), BackgroundColor3 = DARK,
					Text = "", AutoButtonColor = false, BorderSizePixel = 0, ZIndex = 20}, screen)
				text(picker, "SELECT A MAP", 0, 12, 580, 28, 20, AMBER)
				local function choose(map)
					chosenMap = map
					mapButton.Text = "MAP: " .. (map and map.name or "Random")
					picker:Destroy()
				end
				for i, map in ipairs(MAPS) do
					local theme = THEMES[map.theme]
					tactical(picker, map.name, 100 + (i - 1) % 2 * 195, 48 + math.floor((i - 1) / 2) * 44, 185, 38,
						theme.wall:Lerp(BLACK, 0.3), function() choose(map) end)
				end
				tactical(picker, "RANDOM MAP", 200, 230, 180, 40, AMBER, function() choose(nil) end)
			end)
			mapButton.TextSize = 12
			tactical(screen, "DEPLOY", 200, 222, 180, 42, Color3.fromRGB(190, 120, 30), function()
				play(mode, side, level, bots, blue)
			end)
			tactical(screen, "X", 534, 8, 38, 32, RED, function() openHome() end)
		end
		menu()
	end
end

---------------------------------------------------------------- power + battery
MORE.battery, MORE.on, MORE.charging = 100, true, false
MORE.DRAIN = 6      -- seconds for 1% to run out
MORE.CHARGE = 0.3   -- seconds for 1% to charge
MORE.BRAND = "PEBBLA"

do
	local TOP = 50 -- layer number above all apps

	local function clearLayer()
		if MORE.layer then MORE.layer:Destroy() MORE.layer = nil end
		MORE.percent, MORE.bigFill = nil, nil
	end

	local function newLayer(h, transparency)
		clearLayer()
		MORE.layer = new("TextButton", { -- a button, so nothing under it can be pressed
			Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(284, h),
			BackgroundColor3 = Color3.new(), BackgroundTransparency = transparency or 0,
			BorderSizePixel = 0, Text = "", AutoButtonColor = false, ZIndex = TOP,
		}, phone)
		corner(MORE.layer, 12)
		return MORE.layer
	end

	-- the brand intro; reverse = shutting down
	local function intro(reverse, after)
		local layer = newLayer(584)
		layer.ClipsDescendants = true
		MORE.busy = true
		local function later(t, f) task.delay(t, function() if layer.Parent then f() end end) end
		local function dot(x, y, d, color)
			local f = frame(layer, x, y, d, d, color, d / 2)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			return f
		end
		local BLUE, PINK, MINT = Color3.fromRGB(90, 180, 255), Color3.fromRGB(255, 110, 190), Color3.fromRGB(100, 240, 200)
		local Back, In = Enum.EasingStyle.Back, Enum.EasingStyle.Quint

		local sky = frame(layer, 0, 0, 284, 584, Color3.new(1, 1, 1), 12)
		new("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(34, 22, 78), Color3.fromRGB(3, 5, 16))}, sky)
		for i = 1, 30 do -- drifting stars
			local star = dot(math.random(5, 279), math.random(5, 579), math.random(2, 4), Color3.new(1, 1, 1))
			star.BackgroundTransparency = 0.4
			glide(star, {Position = star.Position + UDim2.fromOffset(0, reverse and 60 or -60)}, 3)
		end

		-- the logo: three stacked pebbles
		local parts = {{142, 262, 104, 44, BLUE}, {142, 224, 78, 36, PINK}, {142, 192, 48, 28, MINT}}
		local stones = {}
		for i, v in ipairs(parts) do
			local f = frame(layer, v[1], v[2], v[3], v[4], v[5], v[4] / 2)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			new("UIGradient", {Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 180))}, f)
			stones[i] = f
		end
		local letters = {}
		for i = 1, #MORE.BRAND do
			letters[i] = label(layer, MORE.BRAND:sub(i, i), 142 - #MORE.BRAND * 16 + (i - 1) * 32, 320, 32, 40, 32, Color3.new(1, 1, 1))
			letters[i].Font = Enum.Font.GothamBlack
		end

		if reverse then
			for i, l in ipairs(letters) do
				later(i * 0.06, function() glide(l, {Position = l.Position + UDim2.fromOffset(0, 300), Rotation = math.random(-90, 90)}, 0.5, In) end)
			end
			for i, f in ipairs(stones) do
				later(0.3 + (4 - i) * 0.12, function() glide(f, {Position = UDim2.fromOffset(142, 292), Size = UDim2.fromOffset(0, 0)}, 0.4, In) end)
			end
			later(1, function() -- the screen collapses like an old TV
				local top, bottom = frame(layer, 0, 0, 284, 0), frame(layer, 0, 584, 284, 0)
				bottom.AnchorPoint = Vector2.new(0, 1)
				local line = dot(142, 292, 4, Color3.new(1, 1, 1))
				line.Size, line.ZIndex = UDim2.fromOffset(284, 3), 3
				top.ZIndex, bottom.ZIndex = 2, 2
				glide(top, {Size = UDim2.fromOffset(284, 292)}, 0.35)
				glide(bottom, {Size = UDim2.fromOffset(284, 292)}, 0.35)
				later(0.35, function() glide(line, {Size = UDim2.fromOffset(0, 3)}, 0.3) end)
			end)
		else
			local from = {{-80, 420}, {360, 120}, {142, -60}}
			for i, f in ipairs(stones) do -- pebbles fly in and stack up
				local home = f.Position
				f.Position, f.Rotation = UDim2.fromOffset(from[i][1], from[i][2]), 180
				later((i - 1) * 0.3, function() glide(f, {Position = home, Rotation = 0}, 0.55, Back) end)
			end
			for _, l in ipairs(letters) do l.Position -= UDim2.fromOffset(0, 400) end
			later(1.15, function() -- shockwave and sparks
				for n, color in ipairs({BLUE, PINK}) do
					local ring = dot(142, 232, 20, color)
					ring.BackgroundTransparency = 1
					local edge = new("UIStroke", {Color = color, Thickness = 5}, ring)
					glide(ring, {Size = UDim2.fromOffset(300 + n * 80, 300 + n * 80)}, 0.5 + n * 0.2)
					glide(edge, {Transparency = 1}, 0.5 + n * 0.2)
				end
				for i = 1, 16 do
					local a = i / 16 * math.pi * 2
					local spark = dot(142, 232, 8, ({BLUE, PINK, MINT})[i % 3 + 1])
					glide(spark, {Position = UDim2.fromOffset(142 + math.cos(a) * 160, 232 + math.sin(a) * 160), Size = UDim2.fromOffset(0, 0)}, 0.8)
				end
			end)
			for i, l in ipairs(letters) do
				later(1.2 + i * 0.09, function() glide(l, {Position = l.Position + UDim2.fromOffset(0, 400)}, 0.45, Back) end)
			end
			local track = frame(layer, 62, 440, 160, 6, Color3.fromRGB(55, 55, 85), 3)
			local bar = frame(track, 0, 0, 0, 6, MINT, 3)
			later(1.4, function() glide(bar, {Size = UDim2.fromOffset(160, 6)}, 1.6) end)
		end
		task.delay(reverse and 2 or 3.3, function()
			MORE.busy = false
			if MORE.layer == layer then after() end
		end)
	end

	local function suspend() -- apps that hold controls or the camera let go
		if #cleanups > 0 then
			MORE.resume = MORE.app
			runCleanups()
			content:ClearAllChildren()
		end
	end

	local function unlock()
		MORE.locked = false
		clearLayer()
		MORE.resume = nil
		openHome()
	end

	function MORE.lockScreen()
		suspend()
		MORE.locked, MORE.asleep = true, false
		local box = UIS:GetFocusedTextBox()
		if box then box:ReleaseFocus() end
		local layer = newLayer(506)
		layer.Position = UDim2.fromOffset(8, 42)
		layer.ClipsDescendants = true
		drawWallpaper(layer)
		local clock = label(layer, MORE.date("%H:%M"), 0, 50, 284, 60, 52)
		label(layer, MORE.date("%A, %B %d"), 0, 112, 284, 24, 15)
		label(layer, "^\nSwipe up to unlock", 0, 420, 284, 50, 15)
		local pad = new("TextButton", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
			Text = "", ZIndex = 5}, layer)
		local startY, page
		pad.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1 then
				startY = input.Position.Y
			end
		end)
		local ended = UIS.InputEnded:Connect(function(input)
			if not startY or (page and page.Parent) then startY = nil return end
			if input.UserInputType ~= Enum.UserInputType.Touch
				and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
			local up = startY - input.Position.Y
			startY = nil
			if up < 60 then return end
			if MORE.lockType == "Swipe" then unlock() return end
			local note
			page, note = MORE.codeEntry(layer, MORE.lockType, "Enter your " .. MORE.lockType, function(code)
				if code == MORE.lockCode then unlock() else note.Text = "Wrong, try again" end
			end, function() page:Destroy() end)
		end)
		layer.Destroying:Connect(function() ended:Disconnect() end)
		task.spawn(function()
			while clock.Parent do
				clock.Text = MORE.date("%H:%M")
				task.wait(1)
			end
		end)
	end

	local function sleep()
		suspend()
		MORE.asleep = true
		newLayer(584)
	end

	local function putAway()
		if MORE.locked then MORE.lockScreen() else clearLayer() end
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then humanoid:UnequipTools() end
	end

	local function offScreen()
		local layer = newLayer(584)
		layer.BackgroundTransparency = 0
		if MORE.charging then
			local shell = frame(layer, 92, 180, 100, 170, Color3.fromRGB(45, 48, 58), 16)
			frame(layer, 124, 168, 36, 12, Color3.fromRGB(45, 48, 58), 4)
			MORE.bigFill = frame(shell, 8, 162, 84, 0, Color3.fromRGB(70, 220, 120), 10)
			MORE.bigFill.AnchorPoint = Vector2.new(0, 1)
			label(shell, "+", 0, 55, 100, 60, 44).ZIndex = 3
			MORE.percent = label(layer, "", 0, 360, 284, 50, 36)
			label(layer, "Charging", 0, 412, 284, 24, 15)
			MORE.paint()
		end
	end

	local function boot()
		MORE.on, MORE.charging = true, false
		intro(false, function()
			clearLayer()
			openHome()
			MORE.lockScreen()
		end)
	end

	local function shutdown(after)
		MORE.on = false
		MORE.app, MORE.resume = nil, nil
		MORE.locked, MORE.asleep = false, false
		local box = game:GetService("UserInputService"):GetFocusedTextBox()
		if box then box:ReleaseFocus() end
		runCleanups()
		content:ClearAllChildren()
		intro(true, after or offScreen)
	end

	local function plug()
		if MORE.busy or (MORE.on and MORE.layer) then return end
		if MORE.on then openHome() return end
		MORE.charging = not MORE.charging
		local cable, charging = MORE.cable, MORE.charging
		if charging then cable.Visible = true end
		glide(cable, {Position = UDim2.fromOffset(115, charging and 612 or 900)}, 0.6)
		if not charging then
			task.delay(0.6, function()
				if not MORE.charging then cable.Visible = false end
			end)
		end
		if not MORE.charging and MORE.battery >= 100 then
			boot()
		else
			offScreen()
		end
	end

	local function menu()
		if MORE.busy then return end
		if not MORE.on then
			if not MORE.charging and MORE.battery > 0 then boot() end
			return
		end
		if MORE.asleep then MORE.lockScreen() return end
		if MORE.layer and not MORE.locked then return end
		local layer = newLayer(584, 0.3)
		local function choice(text, y, color, fn)
			local b = button(layer, text, 62, y, 160, 48, color, fn)
			b.ZIndex = TOP + 1
		end
		choice("Power off", 130, Color3.fromRGB(190, 60, 60), function() shutdown() end)
		choice("Restart", 188, Color3.fromRGB(50, 120, 200), function() shutdown(boot) end)
		choice("Sleep", 246, Color3.fromRGB(110, 80, 170), sleep)
		choice("Put away", 304, Color3.fromRGB(50, 140, 90), putAway)
		choice("Back", 362, Color3.fromRGB(80, 80, 95), function()
			if MORE.locked then MORE.lockScreen() else clearLayer() end
		end)
	end

	function MORE.paint()
		local n = math.floor(MORE.battery)
		if MORE.clock and MORE.clock.Parent then
			MORE.clock.Text = MORE.date("%H:%M")
			MORE.meter.Text = n .. "%"
			MORE.fill.Size = UDim2.fromOffset(18 * n / 100, 8)
			MORE.fill.BackgroundColor3 = n <= 20 and Color3.fromRGB(230, 70, 70) or Color3.fromRGB(90, 210, 110)
		end
		if MORE.percent then MORE.percent.Text = n .. "%" end
		if MORE.bigFill then MORE.bigFill.Size = UDim2.fromOffset(84, 154 * n / 100) end
	end

	function MORE.addHardware(top)
		MORE.clock = label(top, "", 4, 6, 50, 20, 12)
		label(top, "Wi", 188, 6, 20, 20, 12)
		MORE.meter = label(top, "", 208, 6, 42, 20, 11)
		local cell = frame(top, 253, 10, 22, 12, Color3.fromRGB(60, 60, 68), 3)
		frame(top, 275, 13, 3, 6, Color3.fromRGB(60, 60, 68))
		MORE.fill = frame(cell, 2, 2, 18, 8)

		-- charger: hidden until you plug in, and never covers the phone
		MORE.cable = frame(phone, 115, 900, 70, 40, Color3.new(1, 1, 1), 10)
		MORE.cable.Visible = false
		new("UIGradient", {Rotation = 90, Color = ColorSequence.new(
			Color3.fromRGB(250, 250, 252), Color3.fromRGB(180, 184, 196))}, MORE.cable)
		new("UIStroke", {Color = Color3.fromRGB(130, 135, 150), Thickness = 1}, MORE.cable)
		frame(MORE.cable, 22, -9, 26, 9, Color3.fromRGB(175, 180, 190), 3) -- metal tip
		label(MORE.cable, "+", 0, 5, 70, 30, 20, Color3.fromRGB(40, 170, 90))
		frame(MORE.cable, 27, 40, 16, 16, Color3.fromRGB(190, 194, 204), 4) -- collar
		frame(MORE.cable, 31, 56, 8, 260, Color3.fromRGB(230, 232, 238), 4) -- cord
		local home = button(phone, "o", 126, 551, 48, 44, Color3.fromRGB(40, 40, 46), plug)
		home.TextSize, home.ZIndex = 24, TOP + 5
		local power = button(phone, "", 297, 140, 10, 70, Color3.fromRGB(150, 150, 165), menu)
		power.ZIndex = TOP + 5
		MORE.paint()
	end

	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.1)
			local now = os.clock()
			local passed, step = now - last, 0
			last = now
			if MORE.on then
				MORE.battery = math.max(0, MORE.battery - passed / MORE.DRAIN)
				if MORE.battery <= 0 then
					if gui then
						shutdown()
					else
						MORE.on = false
					end
				end
			elseif MORE.charging then
				MORE.battery = math.min(100, MORE.battery + passed / MORE.CHARGE)
			end
			MORE.paint()
		end
	end)
end

---------------------------------------------------------------- home + phone shell
openHome = function()
	MORE.app = nil
	runCleanups()
	content:ClearAllChildren()
	if settings.drawing then
		MORE.picture(content, 0, 0, 284, 506, settings.drawing)
	else
		drawWallpaper(content)
	end
	local clock = label(content, MORE.date("%H:%M"), 0, 30, 284, 60, 52)
	clock.TextStrokeTransparency = 0.3
	label(content, MORE.date("%A, %B %d"), 0, 92, 284, 24, 15).TextStrokeTransparency = 0.3
	task.spawn(function()
		while clock.Parent do
			clock.Text = MORE.date("%H:%M")
			task.wait(1)
		end
	end)
	local apps = {
		{"Camera", "📷", Color3.fromRGB(70, 70, 80), openCamera},
		{"Chess", "♞", Color3.fromRGB(70, 130, 80), openChess},
		{"Muncher", "🤖", Color3.fromRGB(20, 70, 70), openMuncher},
		{"Merge", "2+2", Color3.fromRGB(230, 150, 50), openMystery},
		{"Paddles", "🏓", Color3.fromRGB(40, 60, 110), openPaddles},
		{"Balloon", "🎈", Color3.fromRGB(60, 160, 200), openBalloon},
		{"Neon Hop", "*", Color3.fromRGB(90, 50, 160), openNeonHop},
		{"Moles", "🔨", Color3.fromRGB(70, 120, 60), openMole},
		{"Hedgehog", "🦔", Color3.fromRGB(200, 90, 70), openHedgehog},
		{"Maze", "▦", Color3.fromRGB(70, 80, 130), openMaze},
		{"Stacker", "▙", Color3.fromRGB(100, 60, 150), openStacker},
		{"Snake", "🐍", Color3.fromRGB(40, 110, 60), openSnake},
		{"Worms", "〰", Color3.fromRGB(30, 40, 90), openWorms},
		{"Turf", "▧", Color3.fromRGB(50, 130, 200), openTurf},
		{"Settings", "⚙", Color3.fromRGB(90, 95, 110), openSettings},
		{"Notes", "📝", Color3.fromRGB(190, 150, 40), openNotes},
		{"Calc", "±", Color3.fromRGB(230, 140, 30), openCalculator},
		{"AI", "AI", Color3.fromRGB(70, 90, 190), openAI},
		{"Music", "🎵", Color3.fromRGB(190, 80, 200), openMusic},
		{"Words", "Ab", Color3.fromRGB(70, 130, 70), MORE.openWord},
		{"Rail Dash", "🏃", Color3.fromRGB(210, 110, 40), MORE.openDash},
		{"Stars", "👾", Color3.fromRGB(40, 30, 90), MORE.openStars},
		{"Mines", "💣", Color3.fromRGB(90, 110, 150), MORE.openMines},
		{"Pairs", "🃏", Color3.fromRGB(120, 70, 160), MORE.openPairs},
		{"Beats", "🎤", Color3.fromRGB(170, 60, 160), openRhythm},
		{"Tower", "🧱", Color3.fromRGB(50, 90, 150), MORE.openTower},
		{"Draw", "🎨", Color3.fromRGB(220, 90, 90), MORE.openDraw},
		{"Album", "🖼", Color3.fromRGB(60, 120, 180), MORE.openAlbum},
		{"Blocks", "⛏", Color3.fromRGB(80, 140, 60), MORE.openBlocks},
		{"Articles", "Aa", Color3.fromRGB(50, 100, 170), MORE.openArticles},
		{"Pet", "^_^", Color3.fromRGB(180, 130, 80), MORE.openPet},
		{"Weather", "Sky", Color3.fromRGB(70, 150, 220), MORE.openWeather},
		{"Stopwatch", "0:00", Color3.fromRGB(90, 100, 120), MORE.openStopwatch},
		{"To-Do", "[x]", Color3.fromRGB(60, 140, 100), MORE.openTodo},
		{"Tic Tac", "XO", Color3.fromRGB(150, 70, 90), MORE.openTicTac},
		{"Dice", "D6", Color3.fromRGB(120, 90, 60), MORE.openDice},
		{"RPS", "RPS", Color3.fromRGB(100, 80, 150), MORE.openRPS},
		{"Reaction", "GO", Color3.fromRGB(190, 130, 30), MORE.openReaction},
		{"Guess", "?", Color3.fromRGB(50, 120, 150), MORE.openGuess},
		{"Lights", "ON", Color3.fromRGB(110, 110, 50), MORE.openLights},
		{"Memory", "123", Color3.fromRGB(50, 70, 140), MORE.openSimon},
		{"Tapper", "TAP", Color3.fromRGB(180, 70, 50), MORE.openTapper},
		{"Arena 3D", "3D", Color3.fromRGB(90, 70, 60), MORE.openShooter},
		{"Quest", "RPG", Color3.fromRGB(100, 70, 150), MORE.openQuest},
		{"Sprint", "RUN", Color3.fromRGB(30, 140, 110), function() MORE.openRunner(false) end},
		{"Turbo Zero", "GT", Color3.fromRGB(180, 40, 140), function() MORE.openRunner(true) end},
	}
	local list = new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 122), Size = UDim2.fromOffset(284, 384),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		CanvasSize = UDim2.fromOffset(0, math.ceil(#apps / 3) * 92 + 8),
	}, content)
	for i, app in ipairs(apps) do
		local x = 22 + (i - 1) % 3 * 86
		local y = 6 + math.floor((i - 1) / 3) * 92
		local icon = button(list, app[2], x, y, 68, 68, app[3], function()
			runCleanups()
			content:ClearAllChildren()
			MORE.app = app[4]
			app[4]()
		end)
		icon.TextSize = app[1] == "Merge" and 22 or 34
				label(list, app[1], x - 8, y + 70, 84, 20, 13).TextStrokeTransparency = 0.3
	end
end

local function closePhone()
	runCleanups()
	for _, c in ipairs(phoneCons) do c:Disconnect() end
	phoneCons = {}
	if gui then gui:Destroy() end
	gui, phone, content = nil, nil, nil
end

local function slideIn()
	MORE.anim = (MORE.anim or 0) + 1
	phone.Position = MORE.pos + UDim2.fromScale(0, 1)
	glide(phone, {Position = MORE.pos}, 0.45, Enum.EasingStyle.Back)
end

function MORE.hide()
	if not gui or not gui.Enabled or MORE.hiding then return end
	MORE.hiding = true
	MORE.anim = (MORE.anim or 0) + 1
	local token = MORE.anim
	local box = UIS:GetFocusedTextBox()
	if box then box:ReleaseFocus() end
	if MORE.finish then MORE.finish() end
	if MORE.land then
		MORE.land.hide()
		task.delay(0.3, function()
			if MORE.anim == token and gui then gui.Enabled = false end
		end)
		return
	end
	MORE.block(0.3)
	if #cleanups > 0 then
		MORE.resume = MORE.app
		runCleanups()
		content:ClearAllChildren()
	end
	glide(phone, {Position = MORE.pos + UDim2.fromScale(0, 1)}, 0.3)
	task.delay(0.3, function()
		if MORE.anim == token and gui then gui.Enabled = false end
	end)
end

local function showPhone()
	MORE.hiding = false
	if gui and gui.Parent then
		gui.Enabled = true
		if MORE.land then
			MORE.anim = (MORE.anim or 0) + 1
			MORE.land.show()
			return
		end
		MORE.block(0.45)
		slideIn()
		if MORE.resume and MORE.on and not MORE.locked and not MORE.asleep then
			MORE.resume()
			MORE.resume = nil
		end
		return
	end
	closePhone()
	gui = new("ScreenGui", {Name = "RblxPhoneGui", ResetOnSpawn = false, DisplayOrder = 10, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling},
		player:WaitForChild("PlayerGui"))
	phone = frame(gui, 0, 0, 300, 600, Color3.fromRGB(12, 12, 14), 34)
	phone.AnchorPoint = Vector2.new(0.5, 0.5)
	phone.Position = MORE.pos
	phone.Active = true
	new("UIStroke", {Color = Color3.fromRGB(110, 110, 120), Thickness = 2}, phone)
	local scale = new("UIScale", {}, phone)
	local function fit()
		scale.Scale = math.min(settings.size / 100, (workspace.CurrentCamera.ViewportSize.Y - 16) / 720) -- room for the charger
	end
	fit()
	table.insert(phoneCons, workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit))

	local top = frame(phone, 8, 8, 284, 34, Color3.fromRGB(12, 12, 14), 12)
	top.Active = true
	frame(top, 102, 8, 80, 16, Color3.fromRGB(35, 35, 40), 8) -- notch / drag handle
	label(top, "=", 62, 6, 30, 20, 16, Color3.fromRGB(150, 150, 160)) -- drag

	applyLook = function()
		phone.BackgroundColor3 = BODIES[settings.body][2]
		top.BackgroundColor3 = BODIES[settings.body][2]
		fit()
	end
	applyLook()

	MORE.refreshHats()

	content = frame(phone, 8, 42, 284, 506)
	content.ClipsDescendants = true

	MORE.addHardware(top)

	local dragging, startInput, startPos
	table.insert(phoneCons, top.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
			dragging, startInput, startPos = i, i.Position, phone.Position
		end
	end))
	table.insert(phoneCons, UIS.InputChanged:Connect(function(i)
		if not dragging then return end
		if i.UserInputType == Enum.UserInputType.MouseMovement or i == dragging then
			local d = i.Position - startInput
			phone.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
				startPos.Y.Scale, startPos.Y.Offset + d.Y)
			MORE.pos = phone.Position
		end
	end))
	table.insert(phoneCons, UIS.InputEnded:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseButton1 or i == dragging then dragging = nil end
	end))

	openHome()
	if MORE.on then
		MORE.lockScreen()
	else -- battery died while the phone was put away
		content:ClearAllChildren()
		frame(content, 0, 0, 284, 506)
	end
	slideIn()
end

---------------------------------------------------------------- the tool
local function giveTool()
	local backpack = player:WaitForChild("Backpack")
	if backpack:FindFirstChild("Phone") then return end
	local tool = new("Tool", {Name = "Phone", CanBeDropped = false, ToolTip = "Rblx Phone",
		Grip = CFrame.new(0, -0.3, 0)}, nil)
	local handle = new("Part", {Name = "Handle", Size = Vector3.new(0.7, 1.3, 0.12),
		Color = Color3.fromRGB(20, 20, 24), Material = Enum.Material.SmoothPlastic,
		CanCollide = false, Massless = true}, tool)
	local face = new("SurfaceGui", {Face = Enum.NormalId.Back, CanvasSize = Vector2.new(70, 130)}, handle)
	new("Frame", {Position = UDim2.fromScale(0.08, 0.05), Size = UDim2.fromScale(0.84, 0.9),
		BackgroundColor3 = Color3.fromRGB(110, 50, 130), BorderSizePixel = 0}, face)
	local equips = {}
	tool.Equipped:Connect(function()
		-- equip 4 times within 3 seconds to bring a lost phone back
		table.insert(equips, os.clock())
		if #equips > 4 then table.remove(equips, 1) end
		if #equips == 4 and os.clock() - equips[1] <= 3 then
			MORE.pos = UDim2.fromScale(0.72, 0.5)
			MORE.landPos = UDim2.fromScale(0.5, 0.5)
			table.clear(equips)
		end
		showPhone()
	end)
	tool.Unequipped:Connect(MORE.hide)
	tool.AncestryChanged:Connect(function(_, parent)
		if not parent then MORE.hide() end
	end)
	tool.Parent = backpack
end

player.CharacterAdded:Connect(function()
	MORE.hide()
	task.wait(0.5)
	giveTool()
end)
if player.Character then giveTool() end
