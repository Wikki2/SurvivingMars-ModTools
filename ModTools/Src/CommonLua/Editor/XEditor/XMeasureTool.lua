if FirstLoad then
	EditorMeasureLines = false
end

function AddEditorMeasureLine(line)
	EditorMeasureLines = EditorMeasureLines or {}
	EditorMeasureLines[#EditorMeasureLines + 1] = line
end

function DestroyEditorMeasureLines()
	DoneObjects(EditorMeasureLines, "clear")
end

function UpdateEditorMeasureLines()
	for _, line in ipairs(EditorMeasureLines) do
		line:Move(line.point0, line.point1)
	end
end

OnMsg.EditorHeightChanged = UpdateEditorMeasureLines
OnMsg.EditorPassabilityChanged = UpdateEditorMeasureLines
OnMsg.ChangeMap = DestroyEditorMeasureLines


----- XMeasureTool

DefineClass.XMeasureTool = {
	__parents = { "XEditorTool" },
	properties = {
		persisted_setting = true,
		{ id = "CamDist", editor = "help", default = false, persisted_setting = false,
			help = function(self)
				local frac = self.cam_dist % guim
				return string.format("Distance to screen: %d.%0".. (#tostring(guim) - 1) .."dm", self.cam_dist / guim, frac)
			end
		},
		{ id = "Slope", editor = "help", default = false, persisted_setting = false,
			help = function(self)
				return string.format("Terrain slope: %.1f°", self.slope / 60.0)
			end
		},
		{ id = "MeasureInSlabs", name = "Measure in slabs", editor = "bool", default = false, no_edit = not const.SlabSizeZ },
		{ id = "UseVisualDist", name = "Visual Pos", editor = "bool", default = false, },
		{ id = "FollowTerrain", name = "Follow terrain", editor = "bool", default = false, no_edit = PropGetter("UseVisualDist") },
		{ id = "IgnoreWalkables", name = "Ignore walkables", editor = "bool", default = false, no_edit = PropGetter("UseVisualDist") },
		{ id = "MeasurePath", name = "Measure path", editor = "bool", default = false },
		{ id = "StayOnScreen", name = "Stay on screen", editor = "bool", default = false, },
	},
	ToolTitle = "Measure",
	Description = {
		"Measures distance between two points.",
		"The path found using the pathfinder and slope in degrees are also displayed.",
	},
	ActionSortKey = "1",
	ActionIcon = "CommonAssets/UI/Editor/Tools/MeasureTool.tga", 
	ActionShortcut = "Alt-M",
	ToolSection = "Misc",
	UsesCodeRenderables = true,
	
	measure_line = false,
	measure_cam_dist_thread = false,
	cam_dist = 0,
	slope = 0,
	cursor_pos = false,
}

function XMeasureTool:Init()
	self.measure_cam_dist_thread = CreateRealTimeThread(function()
		local last_update_pos, last_screen_pos
		local GetRenderFrame, GetMousePos, WaitPreciseCursorPos = GetRenderFrame, terminal.GetMousePos, WaitPreciseCursorPos
		self.use_visual_dist = self:GetUseVisualDist()
		local use_visual_dist = self.use_visual_dist
		while true do
			local frame = GetRenderFrame()
			local mouse_pos = GetMousePos()
			if use_visual_dist ~= self.use_visual_dist then
				use_visual_dist = self.use_visual_dist
				last_update_pos, last_screen_pos = false, false
			end
			if last_screen_pos ~= mouse_pos and mouse_pos:InBox2D(terminal.desktop.box) then
				local cursor_pos = use_visual_dist and WaitPreciseCursorPos(mouse_pos) or GetTerrainCursor()
				self.cursor_pos = cursor_pos
				if cursor_pos ~= last_update_pos then
					last_update_pos = cursor_pos
					last_screen_pos = mouse_pos
					self.cam_dist = camera.GetEye():Dist2D(cursor_pos)
					self.slope = terrain.GetTerrainSlope(CurrentMap, cursor_pos)
					if use_visual_dist then
						self:UpdatePoints()
					end
					ObjModified(self)
				end
			end
			if GetRenderFrame() == frame then
				WaitMsg("OnRender", 30)
			end
		end
	end)
end

function XMeasureTool:Done()
	if not self:GetStayOnScreen() then
		DestroyEditorMeasureLines()
	end
	DeleteThread(self.measure_cam_dist_thread)
end

function XMeasureTool:OnMouseButtonDown(pt, button)
	if button == "L" then
		if self.measure_line then
			self.measure_line = false
		else
			if not self:GetStayOnScreen() then
				DestroyEditorMeasureLines()
			end
			self.measure_line = PlaceObject("MeasureLine", {
				measure_in_slabs = self:GetMeasureInSlabs(),
				follow_terrain = self:GetFollowTerrain(),
				ignore_walkables = self:GetIgnoreWalkables(),
				show_path = self:GetMeasurePath()
			}, CurrentMap)
			if self.use_visual_dist then
				self.measure_line:Move(self.cursor_pos, self.cursor_pos, true)
			else
				local terrain_cursor = GetTerrainCursor()
				self.measure_line:Move(terrain_cursor, terrain_cursor)
			end
			AddEditorMeasureLine(self.measure_line)
		end
		return "break"
	end
	return XEditorTool.OnMouseButtonDown(self, pt, button)
end

function XMeasureTool:UpdatePoints()
	local obj = self.measure_line
	if obj and IsValid(obj) then
		if self.use_visual_dist then
			obj:Move(obj.point0, self.cursor_pos, true)
		else
			obj:Move(obj.point0, GetTerrainCursor())
		end
		obj:UpdatePath()
	end
end

function XMeasureTool:OnMousePos(pt, button)
	if not self.use_visual_dist then
		self:UpdatePoints()
	end
end

function XMeasureTool:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "MeasureInSlabs" then
		for _, line in ipairs(EditorMeasureLines) do
			line.measure_in_slabs = self:GetMeasureInSlabs()
			line:UpdateText()
		end
	elseif prop_id == "FollowTerrain" then
		for _, line in ipairs(EditorMeasureLines) do
			line.follow_terrain = self:GetFollowTerrain()
			line:Move(line.point0, line.point1, self.use_visual_dist)
		end
	elseif prop_id == "IgnoreWalkables" then
		for _, line in ipairs(EditorMeasureLines) do
			line.ignore_walkables = self:GetIgnoreWalkables()
			line:Move(line.point0, line.point1, self.use_visual_dist)
		end
	elseif prop_id == "UseVisualDist" then
		self.use_visual_dist = self:GetUseVisualDist()
	elseif prop_id == "MeasurePath" then
		for _, line in ipairs(EditorMeasureLines) do
			line.show_path = self:GetMeasurePath()
			line:UpdatePath()
		end
	end
	if prop_id == "StayOnScreen" and not self:GetStayOnScreen() then
		DestroyEditorMeasureLines()
		self.measure_line = false
	end
end


----- MeasureLine

DefineClass.MeasureLine = {
	__parents = { "Object" },

	point0 = point30,
	point1 = point30,
	path_distance = -1,
	line_distance = -1,
	horizontal_distance = -1,
	vertical_distance = -1,
	measure_in_slabs = false,
	show_path = false,
	follow_terrain = true,
}

function MeasureLine:Init()
	self.line = false
	self.path = false
	self.label = PlaceObject("ProcText", nil, self)
end

function MeasureLine:Done()
	DoneObject(self.line)
	DoneObject(self.path)
	DoneObject(self.label)
end

function MeasureLine:DistanceToString(dist, slab_size, skip_slabs)
	dist = Max(0, dist)
	if self.measure_in_slabs then
		local whole = dist / slab_size
		return string.format(skip_slabs and "%d.%d" or "%d.%d slabs", whole, dist * 10 / slab_size - whole * 10)
	else
		local frac = dist % guim
		return string.format("%d.%0".. (#tostring(guim) - 1) .."dm", dist / guim, frac)
	end
end

function MeasureLine:UpdateText()
	local dist_string
	if self.measure_in_slabs then
		local x = self:DistanceToString(abs(self.point0:x() - self.point1:x()), const.SlabSizeX, true)
		local y = self:DistanceToString(abs(self.point0:y() - self.point1:y()), const.SlabSizeY, true)
		local z = self:DistanceToString(self.vertical_distance, const.SlabSizeZ, true)
		dist_string = string.format("x%s, y%s, z%s", x, y, z)
	else
		local h = self:DistanceToString(self.horizontal_distance)
		local v = self:DistanceToString(self.vertical_distance)
		dist_string = string.format("h%s, v%s", h, v)
	end
	local angle = atan(self.vertical_distance, self.horizontal_distance) / 60.0
	local l = self:DistanceToString(self.line_distance, const.SlabSizeX)
	if self.show_path then
		local p = "No path"
		if self.show_path and self.path_distance ~= -1 then
			p = self:DistanceToString(self.path_distance, const.SlabSizeX)
		end
		self.label:SetText(string.format("%s (%s, %.1f°) : %s", l, dist_string, angle, p), true)
	else
		self.label:SetText(string.format("%s (%s, %.1f°)", l, dist_string, angle), true)
	end
end

function MeasureLine:_GetZ(pt, ignore_walkables)
	if ignore_walkables then
		return terrain.GetHeight(self, pt)
	else
		return GetWalkableZ(self, pt)
	end
end

function MeasureLine:Move(point0, point1, visual)
	local point0t
	local point1t
	local points, colors
	local offset = visual and 0 or guim
	if visual then
		point0 = ValidateZ(self, point0)
		point1 = ValidateZ(self, point1)
		self.point0 = point0
		self.point1 = point1
		point0t = point0
		point1t = point1
	else
		self.point0 = point0:SetInvalidZ()
		self.point1 = point1:SetInvalidZ()
		point0t = point(point0:x(), point0:y(), self:_GetZ(point0))
		point1t = point(point1:x(), point1:y(), self:_GetZ(point1))
	end
	local points = {
		point0t,
		point0t + point(0, 0, 5 * guim),
		point0t + point(0, 0, offset)
	}
	local colors = {
		yellow,
		yellow,
		white
	}
	if visual then
		table.insert(points, 1, point0t:SetZ(self:_GetZ(point0)))
		table.insert(colors, 1, blue)
	end
	local len = (point0t - point1t):Len()
	local steps = len / (guim / 2)
	steps = steps > 0 and steps or 1
	local distance = 0
	local prev_point = point0t + point(0, 0, offset)
	for i = 0, steps do
		local pt = point0t + MulDivTrunc(point1t - point0t, i, steps)
		if not visual and self.follow_terrain then
			pt = point(pt:x(), pt:y(), self:_GetZ(pt, self.ignore_walkables))
			distance = distance + (prev_point - point(0, 0, offset)):Dist(pt)
		end
		prev_point = pt + point(0, 0, offset)
		points[#points + 1] = prev_point
		colors[#colors + 1] = white
		if visual then
			points[#points + 1] = prev_point:SetZ(self:_GetZ(prev_point))
			colors[#colors + 1] = blue
			points[#points + 1] = prev_point
			colors[#colors + 1] = white
		end
	end
	
	table.append_tuple(points, 
		point1t + point(0, 0, offset),
		point1t + point(0, 0, 5 * guim),
		point1t)
	table.append_tuple(colors, 
		white,
		yellow,
		yellow)
	if visual then
		points[#points + 1] = point1t:SetZ(self:_GetZ(point1t))
		colors[#colors + 1] = blue
	end
	
	self.line = PlacePolyLineProc(self, points, colors, self.line)
	
	-- update text label
	local middlePoint = self.line:GetPos()
	if self.path then
		self.path:SetPos(middlePoint)
	end
	self.label:SetPos(middlePoint + point(0, 0, 4 * guim))
	self.label:SetTextStyleId("EditorTextBold")

	self.line_distance = not visual and self.follow_terrain and distance or len
	self.horizontal_distance = (point0t - point1t):Len2D()
	self.vertical_distance = abs(point0t:z() - point1t:z())
	self:UpdateText()
end

local function SetWalkableHeight(map, pt)
	return pt:SetZ(GetWalkableZ(map, pt))
end

-- will create a red line if *delayed* == true and a green line if *delayed* == false
function MeasureLine:SetPath(path, delayed)
	local points = {}
	if path and #path > 0 then
		table.append_tuple(points, 
			SetWalkableHeight(self, self.point0), 
			SetWalkableHeight(self, self.point0))
		local dist = 0
		for i = 1, #path do
			points[#points+1] = SetWalkableHeight(self, path[i])
			if i > 1 then
				dist = dist + path[i]:Dist(path[i - 1])
			end
		end
		self.path_distance = dist
	else
		table.append_tuple(points, self.point0, self.point0)
		self.path_distance = -1
	end
	
	self.path = PlacePolyLineProc(self, points, delayed and const.clrRed or const.clrGreen, self.path)
	self:UpdateText()
end

function MeasureLine:UpdatePath()
	if self.show_path then
		local pts, delayed = pf.GetPosPath(self, self.point0, self.point1)
		self:SetPath(pts, delayed)
	else
		self:UpdateText()
		if self.path then
			DoneObject(self.path)
			self.path = false
	end
end
end
