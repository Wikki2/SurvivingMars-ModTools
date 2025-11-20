if FirstLoad then
	g_GamepadObjects = false
end

config.DebugGamepadTerrainObjects = false

DefineClass.GamepadTerrainObjects =
{
	__parents = { "InitDone" },
	
	--visual state
	cursor_state = "idle", --cursor image
	actions = false, --allowed actions (mapped to buttons)
	
	--selected objlists
	units = false, --drones and colonists
	objects = false, --everything else
	
	--internals
	update_thread = false, --handle to update thread
	last_selection = false, --keeps last selected object

	pos = false,		-- cursor world pos
	width = false,		-- cursor world width
	height = false,		-- cursor world height
	
	cursor_disappear_time = 5*1000, --time after last xinput
}

function PlaceGamepadTerrainObjects()
	if IsValid(g_GamepadObjects) then 
		g_GamepadObjects:delete()
	end
	if IsUIStyleUsingGamepad() and HasGameLogic(CurrentMap) then
		g_GamepadObjects = PlaceObject("GamepadTerrainObjects", nil, CurrentMap.slot)
	else
		g_GamepadObjects = false
	end
end

OnMsg.GamepadUIStyleChanged = PlaceGamepadTerrainObjects
OnMsg.LoadGame = PlaceGamepadTerrainObjects
OnMsg.CurrentMapChangeDone = PlaceGamepadTerrainObjects

function GamepadTerrainObjects:Init()
	self.units = {}
	self.objects = {}
	self.actions = {}
	
	self.update_thread = CurrentMap:CreateRealTimeThread(function(self)
		while true do
			WaitMsg("OnRender")
			self:Update()
		end
	end, self)
end

function GamepadTerrainObjects:Done()
	DeleteThread(self.update_thread)
end

local function PropagateObjectList(objects)
	local result = {}

	for i,obj in ipairs(objects) do
		local remapped_obj = SelectionPropagate(obj)
		if IsKindOf(remapped_obj, "SurfaceDeposit") then
			local group = remapped_obj:GetDepositGroup()
			remapped_obj = group and group.holder or remapped_obj
		end
		if not table.find(result, remapped_obj) then
			result[#result + 1] = remapped_obj
		end
	end
	
	return result
end

function GamepadTerrainObjects:GetCursorWorldSize(xcursor)
	local cam_pos = cameraRTS.GetPosLookAt()
	local dist = cam_pos:Dist(self.pos)
	local cursor_w, cursor_h = xcursor.box:size():xy()

	local screen_width, screen_height = UIL.GetScreenSize():xy()
	local fov_x = hr.FovAngle
	local sx, cx = sincos(fov_x / 2)

	local precision = 4096
	local tan_half_fovx = MulDivTrunc(sx, precision, cx)
	local tan_half_fovy = MulDivTrunc(tan_half_fovx, screen_height, screen_width)

	local half_w = MulDivTrunc(dist, tan_half_fovx, precision)
	local half_h = MulDivTrunc(dist, tan_half_fovy, precision)	

	local ui_scale = GetUIScale()		-- precision scale for UI is 1000
	local cursor_w_pixels = MulDivTrunc(cursor_w, ui_scale, 1000)
	local cursor_h_pixels = MulDivTrunc(cursor_h, ui_scale, 1000)
	local cursor_w_world = MulDivTrunc(half_w, cursor_w_pixels, screen_width)
	local cursor_h_world = MulDivTrunc(half_h, cursor_h_pixels, screen_height)
	
	local _, cam_up = cameraRTS.GetRightUp()
	local pitch = 90 * 60 - CalcAngleBetween(cam_up, axis_z)
	local _, pitch_cos = sincos(pitch)
	--local pitch_cos = MulDivTrunc(Dot(cam_up, axis_z), precision, cam_up:Len() * axis_z:Len())

	return cursor_w_world, MulDivTrunc(cursor_h_world, pitch_cos, precision)
end

function GamepadTerrainObjects:Update()
	local xcursor = GetGamepadCursor()
	if not xcursor then
		return
	end
	
	local extend = const.GridExtendDist or 0
	local xpos = GetTerrainGamepadCursor(-extend)
	if not xpos or xpos == InvalidPos() or not CurrentMap:IsPointInBounds(xpos, -extend) then
		return
	end
	
	self.pos = xpos
	self.width, self.height = self:GetCursorWorldSize(xcursor)

	if config.DebugGamepadTerrainObjects then
		DbgClear()
		local pt_half_size = point(self.width, self.height)
		DbgAddTerrainRect(box(xpos - pt_half_size, xpos + pt_half_size))
	end

	local game_mode = GetInGameInterfaceMode() or "none"
	local mode_dialog = GetInGameInterfaceModeDlg()
	
	--selection or not using UnitControl
	if game_mode == "selection" and not mode_dialog.interaction_mode then
		self.units = PropagateObjectList(self:GatherUnits())
		local cable_recharging = IsKindOf(SelectedObj, "BaseRover")
		self.objects = PropagateObjectList(self:GatherObjects(cable_recharging))
		
		self:SetState("idle", {
			SelectObj = #self.objects > 0 or #self.units > 0,
			SelectUnit = false,
		})
	--using UnitControl
	elseif mode_dialog:IsKindOf("UnitDirectionModeDialog") and mode_dialog.interaction_mode then
		self.objects = PropagateObjectList(self:GatherObjects("cables"))
		self:FindInteractableObj()
		--actions that require a target
		if mode_dialog.interaction_obj then
			self:SetState("action2", {
				SelectObj = #self.objects > 0,
			})
		--actions that don't require a target, but a location
		else
			self:SetState("action", {
		--		SelectObj = true
			})
		end
	elseif game_mode == "demolish" then
		local center = mode_dialog.box:Center()
		local obj = SelectionGamepadObj(center)
		local can_demolish = obj and mode_dialog:CanDemolish(nil, obj)
		self:SetState(obj and can_demolish and "action2" or "action", { })
		UpdateCursorText(GetDemolishCursorText(can_demolish, obj, true), "force")
	end
	
	--Deselect objects that are outside the gamepad cursor
	-- do not deselect objects when moving away with camera
	-- self:CheckSelectionLost(self.last_selection)
end

function GamepadTerrainObjects:FindInteractableObj()
	local mode_dialog = GetInGameInterfaceModeDlg() or false
	if not mode_dialog or not mode_dialog:IsKindOf("UnitDirectionModeDialog") then return end
	
	local pos = GetTerrainGamepadCursor()
	mode_dialog.interaction_obj = false
		
	for i = 1, #self.objects do
		local o = self.objects[i]
		if IsValid(o) then
			mode_dialog:UpdateInteractionObj(o, pos)
			if mode_dialog.interaction_obj then
				break
			end
		end
	end
	if not mode_dialog.interaction_obj then
		mode_dialog:UpdateInteractionObj(false, pos)
	end
end

function GamepadTerrainObjects:CheckSelectionLost(sel_obj)
	sel_obj = sel_obj or self.last_selection 
	if not IsValid(sel_obj) then return end
	
	if sel_obj:HasMember("gamepad_auto_deselect") and sel_obj.gamepad_auto_deselect then
		while IsValid(sel_obj) do
			if self.units:Find(sel_obj) or self.objects:Find(sel_obj) then
				return --found, do nothing
			end
			sel_obj = sel_obj:GetParent()			
		end
		
		-- the object, or any of its parents were not found, so it's not under the cursor any more - deselect
		SelectObj()
	end
end

local StateToImage =
{
	idle = "Cursor",
	action = "CursorAction",
	action2 = "CursorAction_2",
}

function GamepadTerrainObjects:GetCursorStateImage()
	return StateToImage[self.cursor_state]
end

local ButtonToAction =
{
	ButtonA = "SelectObj",
	ButtonY = "SelectUnit",
}

function GamepadTerrainObjects:IsButtonActive(button)
	return self.actions[ButtonToAction[button]]
end

function GamepadTerrainObjects:GetCursorText()
	local txt = ""
	if next(HideGamepadCursorReasons) then
		return
	end	
	if self:IsButtonActive("ButtonA") then
		local btn = T(7518, "<ButtonA>")
		txt = txt.."\n"..T{360328293586, "<imagescale_small><shortcut> Select object", shortcut = btn}
	end
--[[	if self:IsButtonActive("ButtonA") then
		local btn = T(7518, "<ButtonA>")
		txt = txt.."\n"..T{360328293586, "<imagescale_small><shortcut> Select object", shortcut = btn}
	end
	if self:IsButtonActive("ButtonA") then
		local btn = T(242382081557, "<ButtonA>")
		txt = txt.."\n"..T{615520699006, "<imagescale_small><shortcut> Select unit", shortcut = btn}
	end
--]]
	if self:IsButtonActive("ButtonA") 
		and #self.units>0 
		and (not SelectedObj or table.find(self.units,SelectedObj) ) 
	then
		local btn = T(242382081557, "<ButtonA>")
		txt = txt.."\n"..T{615520699006, "<imagescale_small><shortcut>(hold) Select multiple", shortcut = btn}
	end
	return txt
end

function GamepadTerrainObjects:SetState(cursor_state, actions)
	self.cursor_state = cursor_state or "idle"
	self.actions = actions or { }
	UpdateCursorText()
	ObjModified(self)
end

function OnMsg.SelectionAdded(obj)
	if not g_GamepadObjects then return end
	if not obj or not obj.gamepad_auto_deselect then
		g_GamepadObjects.last_selection = false
	end
	local mode_dialog = GetInGameInterfaceModeDlg()
	if IsKindOf(mode_dialog, "UnitDirectionModeDialog") then
		mode_dialog:UpdateCursorText()
	else
		UpdateCursorText()
	end	
end

function OnMsg.SelectionRemoved(obj)
	if not g_GamepadObjects then return end
	g_GamepadObjects.last_selection = false
	local mode_dialog = GetInGameInterfaceModeDlg()
	if IsKindOf(mode_dialog, "UnitDirectionModeDialog") then
		mode_dialog:UpdateCursorText()
	else
		UpdateCursorText()
	end
end

local function PointInsideEllipse(pt, ellipse_center, width, height)
	local dx = pt:x() - ellipse_center:x()
	local dy = pt:y() - ellipse_center:y()
	
	local w2 = width * width + 1   -- to avoid division by zero
	local h2 = height * height + 1 -- to avoid division by zero
	
	return (MulDivTrunc(1000 * dx, dx, w2) + MulDivTrunc(1000 * dy, dy, h2)) <= 1000
end

-- checks if a point lies in the cursor ellipse
function GamepadTerrainObjects:PointInside(pt, width, height)
	if not pt:IsValid() then
		assert(pt == InvalidPos())
		return false
	end

	width = width or self.width
	height = height or self.height
	
	return height and PointInsideEllipse(pt, self.pos, width, height)
end

local function propagate_object_list(list)
	local objset = { }
	local result = { }
	for i=1,#list do
		local obj = SelectionPropagate(list[i])
		if IsValid(obj) and not objset[obj] then
			objset[obj] = true
			result[#result + 1] = obj
		end
	end
	
	return result
end

local UnitClasses = {"Drone", "Colonist", "BasePet", "Shuttle"}

function GamepadTerrainObjects:GatherUnits()
	local objs = { }
	self:GatherObjectsUnderCursor(objs, "Shuttle")
	self:GatherObjectsOfTypes(objs, UnitClasses, nil)
	
	--@@@msg GamepadGatherSelectedUnits,gamepad_terrain_objects, objects- use this message to queue custom units for gamepad selection.
	Msg("GamepadGatherSelectedUnits", self, objs)
	
	return propagate_object_list(objs)
end

function GamepadTerrainObjects:GetObjectsAtGridPos(pos, cables)
	local object_hex_grid = GetActiveObjectHexGrid()
	local q, r = WorldToHex(pos)
	local objs = object_hex_grid:GetObjects(q, r)
	local objs_map = {}
	for _, obj in ipairs(objs) do
		if obj:GetVisible() then
			obj = self:FilterBuilding(obj, cables) or obj
			objs_map[obj] = true
		end
	end

	return objs_map
end

function GamepadTerrainObjects:SortObjects(objs, cables)
	local height = self.height
	local vecx = point(self.width, 0, 0)
	local left = self.pos - vecx
	local right = self.pos + vecx
	local vecy = height and Rotate(point(height, 0, 0), 90 * 60)
	local top = height and (self.pos - vecy)
	local bottom = height and (self.pos + vecy)

	if config.DebugGamepadTerrainObjects then
		--DbgClear()
		DbgAddVector(left, axis_z)
		DbgAddVector(right, axis_z)
		if height then
			DbgAddVector(top, axis_z)
			DbgAddVector(bottom, axis_z)
		end
	end

	local objs_left = self:GetObjectsAtGridPos(left, cables)
	local objs_right = self:GetObjectsAtGridPos(right, cables)
	local objs_top = height and self:GetObjectsAtGridPos(top, cables)
	local objs_bottom = height and self:GetObjectsAtGridPos(bottom, cables)
	local whole_cursor = {}
	for _, obj in ipairs(objs) do
		if objs_left[obj] and objs_right[obj] and (not height or (objs_top[obj] and objs_bottom[obj])) then
			whole_cursor[obj] = true
		end
	end

	local dist2 = {}
	for _, obj in ipairs(objs) do
		dist2[obj] = whole_cursor[obj] and 0 or (obj:IsValidPos() and self.pos:Dist2D2(obj) or max_int)
	end
	table.sort(objs, function(o1, o2)
		local d1 = dist2[o1]
		local d2 = dist2[o2]
		if d1 ~= d2 then
			return d1 < d2
		else
			local _, r1 = o1:GetBSphere()
			local _, r2 = o2:GetBSphere()

			return r1 < r2
		end
	end)
end

local SelectionClasses = {"ResourceStockpileBase", "Deposit", "Unit", "AlienDigger"}

function GamepadTerrainObjects:GatherObjects(...)
	--gather standard objects
	local objs = { }
	self:GatherBuildings(objs, ...)
	self:GatherObjectsUnderCursor(objs, "FlyingObject")
	self:GatherObjectsOfTypes(objs, SelectionClasses, "Drone", "Colonist", "FlyingObject", "BasePet", "Shuttle")
	
	--@@@msg GamepadGatherSelectedObjects,gamepad_terrain_objects, objects- use this message to queue custom big objects for gamepad selection.
	Msg("GamepadGatherSelectedObjects", self, objs)

	self:SortObjects(objs, ...)
	
	return propagate_object_list(objs)
end

function GamepadTerrainObjects:FilterBuilding(obj, include_cables)
	if IsKindOf(obj, "DomeInterior") then
		obj = obj.dome
	end
	
	if IsKindOf(obj, "Building") and not obj.disable_selection then
		local propagated_obj = SelectionPropagate(obj)
		obj = IsKindOf(propagated_obj, "Building") and propagated_obj or obj
		return obj
	elseif IsKindOf(obj, "SupplyGridSwitch") and obj.is_switch then
		return obj
	elseif include_cables and IsKindOf(obj, "ElectricityGridElement") then
		return obj
	elseif IsKindOf(obj, "LifeSupportGridElement") and obj.pillar then
		return obj
	elseif IsKindOf(obj, "ToxicPool") and obj:CanBeCleaned() then
		return obj
	end
end

local building_additional_range = const.GridSpacing * 2 / 3

function GamepadTerrainObjects:GatherBuildings(buildings, cables)
	local xpos, width = self.pos, self.width
	local range = Clamp((width + building_additional_range) / const.GridSpacing, 0, 8)
	
	local blds
	local q, r = WorldToHex(xpos)
	local object_hex_grid = GetActiveObjectHexGrid()
	if range == 0 then
		blds = object_hex_grid:GetObjects(q, r)
	else
		blds = HexGridGetObjectsInRange(object_hex_grid, q, r, range)
	end
	
	--handle buildings
	for i=1,#blds do
		local bld = blds[i]
		if bld:GetVisible() then
			bld = self:FilterBuilding(bld, cables)
			if bld then
				table.insert_unique(buildings, bld)
			end
		end
	end
		
	-- look for rockets and and tracks and treat them as buildings
	self:GatherObjectsOfTypes(buildings, "RocketBase")
	self:GatherObjectsOfTypes(buildings, "TrackGridElement")
end

function GamepadTerrainObjects:GatherObjectsUnderCursor(objs, objclass)
	--precise, but slow - use only for low number of objects
	local cursor_point1  = camera.GetEye()
	local cursor_point2  = GetTerrainGamepadCursor()
	local cursor_radius = 20*guim
	local candidates = CurrentMap:MapGet(cursor_point2, cursor_radius, objclass) or empty_table
	
	local xcursor_box = GetGamepadCursor().box
	local center = xcursor_box:Center()
	local width, height = xcursor_box:sizexyz()
	
	local obj = ClosestObjInsideEllipse(candidates, empty_table, center, width/2, height/2)
	if obj then
		table.insert_unique(objs, obj)
	end
end

function GamepadTerrainObjects:GatherObjectsOfTypes(objs, classes, ...)
	--12 meters is the maximum step length that the pathfinder allows (bug:0132040)
	local query_width = self.width + 12 * guim
	local query_filter = function(obj, gamepad_objs, width, ...)
		local pos = obj:GetVisualPos()
		if not terrain.IsPointInBounds(CurrentMap, pos) or IsKindOfClasses(obj, ...) then
			return false
		end
		return gamepad_objs:PointInside(pos, width)
	end
	local new_objs = CurrentMap:MapGet(self.pos, query_width, classes, const.efSelectable + const.efVisible, query_filter, self, query_width, ...)
	for i=1,#new_objs do
		table.insert_unique(objs, new_objs[i])
	end
end

local function GetNextObj(list, obj)
	return list[(table.find(list, obj) or 0) + 1] or list[1] or false
end

function GamepadTerrainObjects:GetNextClosestUnit(current_unit)
	return GetNextObj(table.validate(self.units), current_unit)
end

function GamepadTerrainObjects:GetNextClosestObject(current_object)
	return GetNextObj(table.validate(self.objects), current_object)
end

function GamepadTerrainObjects:GetNextClosestObjectOrUnit(current_object)
	local list_obj = table.validate(self.objects)
	local obj = list_obj[(table.find(list_obj, current_object) or 0) + 1]
	if obj then return obj end
	
	local list_unit = table.validate(self.units)
	local obj  = list_unit[(table.find(list_unit, current_object) or 0) + 1]
	if obj then return obj end
	
	return list_obj[1] or false
end

function GamepadTerrainObjects:GetObject()
	local closest_obj = self:GetNextClosestObject(SelectedObj)
	local obj = SelectionPropagate(closest_obj)
	self.last_selection = obj
	return obj
end

function GamepadTerrainObjects:GetUnit()
	local closest_unit = self:GetNextClosestUnit(SelectedObj)
	local obj = SelectionPropagate(closest_unit)
	self.last_selection = obj
	return obj
end

function GamepadTerrainObjects:GetObjectOrUnit()
	local closest_obj = self:GetNextClosestObjectOrUnit(SelectedObj)
	local obj = SelectionPropagate(closest_obj)
	self.last_selection = obj
	return obj
end

function SelectionPropagate(obj)
	local topmost = GetTopmostParent(obj)
	local prev = topmost
	while IsValid(topmost) and topmost.SelectionPropagate do
		topmost = topmost:SelectionPropagate()
		if prev == topmost then break end
		prev = topmost or prev
	end
	return prev
end
