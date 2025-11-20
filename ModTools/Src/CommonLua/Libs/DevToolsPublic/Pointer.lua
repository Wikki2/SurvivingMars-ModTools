if Platform.cmdline then return end

MapVar("g_debug_pointers_list", false)

if FirstLoad then
	g_TrackerTexts = {}
	g_TrackerTextsThread = false
end

function OnMsg.PostDoneMap()
	g_TrackerTextsThread = false
end

function StartUpdateTrackerObjs()
	if IsValidThread(g_TrackerTextsThread) then
		Wakeup(g_TrackerTextsThread)
		return
	end
	g_TrackerTextsThread = CurrentMap and CurrentMap:CreateRealTimeThread(function()
		local thread = CurrentThread()
		while g_TrackerTextsThread == thread do
			PauseInfiniteLoopDetection("UpdateTrackerObjs")
			local sleep = UpdateTrackerObjs()
			ResumeInfiniteLoopDetection("UpdateTrackerObjs")
			WaitWakeup(sleep)
		end
	end)
end

OnMsg.NewMap = StartUpdateTrackerObjs
OnMsg.PostLoadGame = StartUpdateTrackerObjs

local function GetDebugPointers()
	if not CurrentMap then return {} end
	local ptrs = CurrentMap.g_debug_pointers_list or {}
	CurrentMap.g_debug_pointers_list = ptrs
	return ptrs
end

local function AddTrackerDbgText(t)
	table.insert(g_TrackerTexts, t)
	StartUpdateTrackerObjs()
end

DefineClass.RealTimePoint = {
	__parents = { "ProcRenderable" },
	time_used = -60000,
	depth_test = false,
	vector = false,
}

function RealTimePoint:Init()
	NetTempObject(self)
	local dbg_ptrs = GetDebugPointers()
	dbg_ptrs[#dbg_ptrs + 1] = self
	self.Material = ProcMaterial:new(nil, "mesh_linelist")
	self.Mesh = ProcMesh:new(nil, CreateSphereGeom(guim / 2))
	self:UpdateRenderData()
end

function RealTimePoint:Done(done_map)
	if done_map then return end
	table.remove_value(GetDebugPointers(), self)
	if IsValid(self.vector) then
		self.vector:delete()
	end
end

function RealTimePoint:SetUp(x0, y0, z0, x1, y1, z1, color)
	self.Mesh = ProcMesh:new(nil, CreateSphereGeom(guim / 2, white))
	self:UpdateRenderData()
	ProcRenderable.SetPos(self, x1, y1, z1)
	if not self.vector then
		self.vector = Vector:new(nil, CurrentMap)
	end
	self.vector:SetXYZ(x0, y0, z0, x1, y1, z1, color or green)
end

function RealTimePoint:SetUpPoints(a, b, color)
	local x0, y0, z0 = a:xyz()
	local x1, y1, z1 = b:xyz()
	if not z0 then
		z0 = GetWalkableZ(self, x0, y0) + guic
	end
	if not z1 then
		z1 = GetWalkableZ(self, x1, y1) + guic
	end
	self:SetUp(x0, y0, z0, x1, y1, z1, color)
end

function RealTimePoint:SetPos(pt, ...)
	local x1, y1, z1, color
	if type(pt) == "number" then
		x1 = pt
		y1, z1 = ...
	else
		x1, y1, z1 = pt:xyz()
	end
	if z1 then
		color = white
	else
		color = green
		z1 = terrain.GetHeight(self, x1, y1)
	end
	if x1 == pt then
		ProcRenderable.SetPos(self, x1, y1, z1, select(3, ...))
	else
		ProcRenderable.SetPos(self, x1, y1, z1, ...)
	end
	self.Mesh = ProcMesh:new(nil, CreateSphereGeom(guim / 2, color))
	self:UpdateRenderData()
	if self.vector then
		local x0, y0, z0 = self.vector:GetPosXYZ()
		self.vector:SetXYZ(x0, y0, z0, x1, y1, z1, green)
	end
end

function RealTimePoint:DetachFromMap()
	ProcRenderable.DetachFromMap(self)
	if IsValid(self.vector) then
		self.vector:delete()
		self.vector = false
	end
end


DefineClass.RealTimeText = {
	__parents = {"ProcText", "InitDone"},
	time_used = -60000,
	TextStyleId = "EditorTextBold",
}

function RealTimeText:Init()
	NetTempObject(self)
	local dbg_ptrs = GetDebugPointers()
	dbg_ptrs[#dbg_ptrs + 1] = self
end

function RealTimeText:Done(done_map)
	if done_map then return end
	table.remove_entry(GetDebugPointers(), self)
end

function AddTrackerText(root, expression)
	if not IsValid(root) then
		local arrow = string.find(expression, "->")
		if arrow then
			local f
			root = string.sub(expression, 1, arrow-1)
			local class_name = string.trim_spaces(root)
			if g_Classes[class_name] then
				root = function () return CurrentMap:MapGet("map", class_name) or empty_table end
			else
				local r, err = load("return " .. root)
				if err then
					printf("Error while evaluating %s\n%s", string.trim(root, 24, "..."), err)
					return
				end
				root = r
			end
			local e = string.sub(expression, arrow+2)
			if string.find(e, "return") then
				local r, err = load("return function(o) " .. e .. " end" )
				if err then
					printf("Error while evaluating %s\n%s", string.trim(e, 24, "..."), err)
					return
				end
				f = r()
			else
				local r, err = load("return function(o) return " .. e .. " end" )
				if err then
					printf("Error while evaluating %s\n%s", string.trim(e, 24, "..."), err)
					return
				end
				f = r()
			end
			AddTrackerDbgText { id = expression, root = root, to_eval = f }
		else
			local init = 1
			while true do
				local i = string.find(expression, "[:.]", init)
				if i then
					init = i + 1
					root = string.sub(expression, 1, i-1)
				else
					printf("Not a valid expression to track")
					return
				end
				
				local class_name = string.trim_spaces(root)
				if g_Classes[class_name] then
					root = function () return CurrentMap:MapGet("map", class_name) or empty_table end
					break
				else
					local r, err = load("return " .. root)
					if not err then
						root = r
						break
					end
				end
			end
			if not root then
				printf("Can't deduce the root object from %s\n", string.trim(expression, 24, "..."))
				return
			end
			local object_expression = string.sub(expression, init-1)
			local r, err = load("return function(o) return o" .. object_expression .. " end")
			if not err then
				AddTrackerDbgText{ id = expression, root = root, to_eval = r() }
				return
			end
		end
	else
		local r, err = load("return function(o) return "     .. expression .. " end")
		if r then
			AddTrackerDbgText{ id = expression, root = root, to_eval = r() }
			return
		else
			printf("Error while evaluating %s\n%s", string.trim(expression, 24, "..."), err)
			return
		end
	end
end

function ShowPoint(o, pt, label, time)
	AddTrackerDbgText{
		id = pt,
		root = o,
		to_eval = function()
			return pt, label
		end,
		expire_time = GameTime() + (time or 2000),
	}
end

local clrTrackedObj = RGBA(96, 96, 255, 64)
local clrTrackedObjElement = clrTrackedObj
local clrTrackedElement = RGBA(255, 96, 96, 64)

local function AddLiveText(obj, text, objs_text)
	local txt = string.trim(tostring(text), 30, "...")
	local t = objs_text[obj]
	if t then
		if type(t) == "table" then
			t[#t + 1] = txt
		else
			objs_text[obj] = { t, txt }
		end
	else
		objs_text[obj] = txt
	end
end

local function AddLivePointer(obj, x, y, z, color, live_pointers)
	local pointer = #live_pointers > 0 and table.remove(live_pointers) or RealTimePoint:new(nil, CurrentMap)
	local x0, y0, z0 = obj:GetVisualPosXYZ()
	if x0 == x and y0 == y and z0 == z then z0 = z - guic end -- avoid errors
	pointer:SetUp(x0, y0, z0, x, y, z, color)
	pointer.time_used = RealTime()
	return pointer
end

local function UpdateTrackedObj(obj, value, text, color, objs_text, live_pointers, resolving_table)
	if IsValid(value) then
		if value:IsValidPos() and value:IsOnCurrentMap() then
			local x, y, z = value:GetVisualPosXYZ()
			local pointer = AddLivePointer(obj, x, y, z, color or clrTrackedObj, live_pointers)
			if pointer and text and text ~= "" then
				AddLiveText(pointer, text, objs_text)
			end
		end
	elseif IsPoint(value) then
		if value:IsValid() then
			local x, y, z = value:xyz()
			if not z then z = GetWalkableZ(obj, x, y) + guic end
			local pointer = AddLivePointer(obj, x, y, z, color, live_pointers)
			if pointer and text and text ~= "" then
				AddLiveText(pointer, text, objs_text)
			end
		end
	elseif type(value) == "table" then
		if IsValid(value[1]) then
			for _, v in ipairs(value) do
				UpdateTrackedObj(obj, v, text, clrTrackedObjElement, objs_text, live_pointers, true)
			end
		elseif not resolving_table then
			if #value > 0 then
				for _, v in ipairs(value) do
					UpdateTrackedObj(obj, v, text, clrTrackedElement, objs_text, live_pointers, true)
				end
			elseif next(value) then
				for v, t in pairs(value) do
					UpdateTrackedObj(obj, v, text or tostring(t), clrTrackedElement, objs_text, live_pointers, true)
				end
			end
		end
	elseif value ~= "" and not resolving_table then
		AddLiveText(obj, value, objs_text)
	end
end

function UpdateTrackerObjs()
	local map = Maps[ThreadGetMapSlot(CurrentThread())]
	assert(map, "UpdateTrackerObjs() map invalid!")

	local texts = g_TrackerTexts
	local now = RealTime()
	local game_time = GameTime()
	local objs_text = {}
	local live_pointers = map:MapFilter(GetDebugPointers(), "map", "RealTimePoint")
	for i = #texts, 1, -1  do
		local tracker_text = texts[i]
		if (tracker_text.expire_time or game_time) - game_time < 0 then
			table.remove(texts, i)
		else
			local root = tracker_text.root
			if type(root) == "function" then
				root = select(2, pcall(root))
			end
			if IsValid(root) then
				if root:IsValidPos() then
					local ok, value, text = pcall(tracker_text.to_eval, root)
					if ok and value ~= "" then
						UpdateTrackedObj(root, value, text, nil, objs_text, live_pointers)
					end
				end
			elseif type(root) == "table" then
				local to_eval = tracker_text.to_eval
				for _, obj in ipairs(root) do
					if IsValid(obj) and obj:IsValidPos() then
						local ok, value, text = pcall(to_eval, obj)
						if ok and value ~= "" then
							UpdateTrackedObj(obj, value, text, nil, objs_text, live_pointers)
						end
					end
				end
			end
		end
	end

	local live_texts = map:MapFilter(GetDebugPointers(), "map", "RealTimeText")
	for o, t in pairs(objs_text) do
		if IsValid(o) and o:IsValidPos() then
			local text
			if #live_texts > 0 then
				text = table.remove(live_texts)
			else
				text = RealTimeText:new(nil, map)
			end
			text:SetText(type(t) == "table" and table.concat(t, "\n") or t)
			text:SetPos(o:GetVisualPosXYZ())
			text.time_used = now
		end
	end
	if #texts == 0 then
		DoneObjects(live_texts)
		DoneObjects(live_pointers)
		return
	end
	for i = #live_texts, 1, -1 do
		local o = live_texts[i]
		if now - o.time_used >= 30000 then
			DoneObject(o)
			table.remove(live_texts, i)
		else
			o:DetachFromMap()
		end
	end
	for i = #live_pointers, 1, -1 do
		local o = live_pointers[i]
		if now - o.time_used > 30000 then
			DoneObject(o)
			table.remove(live_pointers, i)
		else
			o:DetachFromMap()
		end
	end
	return 50 --  live and positioned texts/pts - fast update
end

function ClearTextTrackers(expression)
	if expression then
		table.remove_value(g_TrackerTexts, "id", expression)
	else
		g_TrackerTexts = {}
	end
end

function HasTextTrackers(expression)
	return table.find(g_TrackerTexts, "id", expression) and true or false
end

function ToggleTextTrackers(expression, description)
	if HasTextTrackers(expression) then
		ClearTextTrackers(expression)
		if (description or "") ~= "" then
			printf("Show %s: OFF", description)
		end
	else
		AddTrackerText(false, expression)
		if (description or "") ~= "" then
			printf("Show %s: ON", description)
		end
	end
end
