local type_tile = const.TypeTileSize
local MatchThreeStateSet = MatchThreeStateSet
local empty_box = empty_box
local empty_func = empty_func
local IsKeyPressed = terminal.IsKeyPressed
local GetMousePressed = terminal.IsLRMMouseButtonPressed
local IsValid = IsValid

DefineClass.XPlacePrefabBrush = {
	__parents = { "XEditorTool" },
	properties = {
		persisted_setting = true, small_font = true,
		{ id = "RemoveObjs",      name = "Remove Objs", editor = "bool",        default = false },
		{ id = "Favorites",       name = "Favorites",   editor = "bool",        default = false },
		{ id = "PrefabType",      name = "Type",        editor = "choice",      default = "", items = function(self) return self.ptypes_list end, },
		{ id = "PrefabTags",      name = "Tags",        editor = "set",         default = set(), items = FuncResolver("PrefabTagsCombo"), three_state = true, name_on_top = true },
		{ id = "PrefabName",      name = "Name",        editor = "text",        default = "", translate = false, name_on_top = true },
		{ id = "Prefabs",         name = "Prefabs",     editor = "text_picker", default = false,
			filter_by_prop = "PrefabName", virtual_items = true, bookmark_fn = "SetBookmark", name_on_top = true,
			items = function(self) return self:GetPrefabsList() end, },

		{ id = "_",  editor = "buttons", buttons = { { name = "Clear bookmarks", func = "ClearBookmarks" } }, },
	},
	FocusPropertyInSettings = "Filter",
	ToolSection = "Objects",
	ToolTitle = "Prefab Brush",
	Description = {
		"Select prefab and place it like a single entity.",
		"<style GedHighlight>hold Shift</style> Rotate <style GedHighlight>hold +/-</style> Fine Rotate \n<style GedHighlight>MMB</style> Rotate Align <style GedHighlight>LMB</style> Confirm <style GedHighlight>RMB</style> Cancel"
	},
	ActionSortKey = "16",
	ActionIcon = "CommonAssets/UI/Editor/Tools/Patch", 
	ActionShortcut = "Ctrl-,",
	
	HasSnapSetting = true,

	prefab_angle = 0,
	prefab_name = "",
	last_screen = false,
	prefab_rotate = false,
	prefab_update_forced = false,
	place_params = false,
	mouse_move = false,
	mouse_moved = 0,
	prefab_list = false,
	ptypes_list = false,
}

function XPlacePrefabBrush:Init()
	XShortcutsTarget:SetStatusTextRight("Prefab Brush Editor")
	self:CreatePrefabsList()
	self:StartPlacingPrefab()
end

function XPlacePrefabBrush:Done()
	self:CancelOperation()
end

function XPlacePrefabBrush:SetBookmark(id, value)
	local bookmarks = LocalStorage.PrefabBookmarks or {}
	bookmarks[id] = value or nil
	LocalStorage.PrefabBookmarks = bookmarks
	SaveLocalStorage()
	ObjModified(self)
end

function XPlacePrefabBrush:ClearBookmarks()
	LocalStorage.PrefabBookmarks = {}
	SaveLocalStorage()
	ObjModified(self)
end

function XPlacePrefabBrush:CreatePrefabsList()
	local all_prefabs = PrefabMarkers
	local exported = ExportedPrefabs
	local prefabs = {}
	local ptype_to_prefabs = {}
	for _, prefab in ipairs(all_prefabs) do
		local name = all_prefabs[prefab]
		if exported[name] then
			prefabs[#prefabs + 1] = prefab
			ptype_to_prefabs[prefab.type] = table.create_add(ptype_to_prefabs[prefab.type], prefab)
		end
	end
	ptype_to_prefabs[""] = prefabs
	local ptypes = table.keys(ptype_to_prefabs, true)
	table.insert(ptypes, 1, "")
	self.ptypes_list = ptypes
	self.ptype_to_prefabs = ptype_to_prefabs
end

function XPlacePrefabBrush:GetPrefabsList()
	local all_prefabs = PrefabMarkers
	local prefabs = {}
	local favorites_only = self:GetProperty("Favorites")
	local tags_all = self:GetProperty("PrefabTags")
	local ptype = self:GetProperty("PrefabType") or ""
	local bookmarks = LocalStorage.PrefabBookmarks or {}
	for _, prefab in ipairs(self.ptype_to_prefabs[ptype]) do
		if MatchThreeStateSet(prefab.tags, nil, tags_all) then
			local name = all_prefabs[prefab]
			local bookmarked = bookmarks[name]
			if not favorites_only or bookmarked then
				prefabs[#prefabs + 1] = {
					id = name,
					text = name,
					bookmarked = bookmarked,
				}
			end
		end
	end
	return prefabs
end

function XPlacePrefabBrush:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Prefabs" then
		self:StartPlacingPrefab()
	end
end

local name_to_invalidate = {
	height = terrain.InvalidateHeight,
	terrain_type = terrain.InvalidateType,
}

function XPlacePrefabBrush:InvalidateTerrain(inv_bbox)
	inv_bbox = Extend(inv_bbox or empty_box, self.inv_bbox or empty_box)
	if inv_bbox == empty_box then return end
	inv_bbox:InplaceGrow(type_tile)
	local map = CurrentMap
	for _, name in pairs(self.prefab_grids) do
		local invalidate = name_to_invalidate[name] or empty_func
		invalidate(map, inv_bbox)
	end
end

function XPlacePrefabBrush:PlacePrefab()
	local params = self.place_params
	if not params then
		params = {
			dont_clamp_objects = true,
			dont_invalidate = true,
			def_to_obj = {},
			hidden_objs = {},
			dont_rem_classes = { "WaterObj" },
		}
		self.place_params = params
	end
	if self.prefab_placed then
		DoneObjects(params.objs)
		params.objs = nil
		params.def_to_obj = nil
		params.remove_objects = self:GetProperty("RemoveObjs")
		params.create_undo = true
		params.move_time = nil
		for obj, opacity in pairs(params.hidden_objs) do
			if IsValid(obj) then
				obj:SetOpacity(opacity)
			end
		end
		params.hidden_objs = nil
	else
		params.hide_objects = self:GetProperty("RemoveObjs")
		params.ignore_objs = table.invert(params.objs)
		params.move_time = 10
	end
	local pos, angle = self.prefab_pos, self.prefab_angle
	local settings = XEditorSettings
	if settings:GetSnapEnabled() then
		pos = settings:PosSnap(pos)
		angle = settings:AngleSnap(angle)
	end
	local _, err, objs, inv_bbox, radius, defs, raster_cache, obj_cache, obj_opacity = procall(PlacePrefab, CurrentMap, self.prefab_name, pos, angle, self.place_seed, params)
	params.defs = defs
	params.objs = objs
	params.raster_params = raster_cache
	params.def_to_obj = obj_cache
	params.hidden_objs = obj_opacity
	self:InvalidateTerrain(inv_bbox)
	return err, inv_bbox
end

local function IsMouseButtonPressed()
	local l, m, r = GetMousePressed()
	return l or m or r
end

function XPlacePrefabBrush:UpdatePrefab()
	local final = self.prefab_placed
	local rotate = not final and self.last_screen and IsKeyPressed(const.vkShift) and not IsMouseButtonPressed()
	if self.prefab_rotate ~= rotate then
		self.prefab_rotate = rotate
		SetMouseDeltaMode(rotate)
	end
	local da = 0
	local grids = self.prefab_grids
	local pt 
	if next(grids) then
		pt = GetTerrainCursor()
	else
		pt = GetCursorPos()
	end
	local map = CurrentMap
	local _, screen_pos = GameToScreen(pt)
	self.mouse_move = nil
	self.mouse_moved = RealTime()
	if final or self.prefab_update_forced then
		self.prefab_update_forced = nil
	elseif rotate then
		local delta = GetMouseDelta()
		da = delta:Len2D()
		if da == 0 then
			return
		end
		if delta:x() < 0 then da = -da end 
	elseif self.last_screen == screen_pos then
		return
	end

	config.IgnoreGridChanges = not final
	map:SuspendPassEdits("XPlacePrefabBrush", true)
	map:SuspendPartialPassEdits("XPlacePrefabBrush")
	map:SuspendTerrainInvalidations("XPlacePrefabBrush")
	NetPauseUpdateHash("XPlacePrefabBrush")
	
	local backup = self.backup
	if not backup then
		backup = {}
		self.backup = backup
		for _, name in ipairs(grids) do
			backup[name] = editor.GetGridRef(map, name):clone()
		end
		self.place_seed = AsyncRand()
	else
		for name, grid in pairs(backup) do
			editor.GetGridRef(map, name):copy(grid)
		end
		if backup.height then
			map:MapForEach(self.inv_bbox, "no_clutter", "attached", false, CObject.ClearCachedZ)
		end
	end

	if rotate then
		self.prefab_angle = self.prefab_angle + 30 * da
	elseif next(grids) then
		local stable_pt = terrain.IntersectRay(map, camera.GetEye(), pt) or pt
		self.prefab_pos = stable_pt:SetInvalidZ()
	else
		self.prefab_pos = pt
	end
	self.last_screen = screen_pos
	local err, inv_bbox = self:PlacePrefab()
	if err then
		print("Place prefab error:", err)
		self:CancelOperation()
	elseif final then
		ApplyAllWaterObjects(map, inv_bbox, true)
		if backup.height then
			terrain.RebuildPassability(map, inv_bbox)
		end
		map:ApplyPassEdits("XPlacePrefabBrush", true)
		self.backup = nil
		self.inv_bbox = nil
		self.place_params = nil
		self.prefab_placed = nil
	else
		self.inv_bbox = inv_bbox
	end
	map:ResumeTerrainInvalidations("XPlacePrefabBrush")
end

function XPlacePrefabBrush:CancelOperation()
	local map = CurrentMap
	map:SuspendPassEdits("XPlacePrefabBrush", true)
	if self.inv_bbox then
		for name, grid in pairs(self.backup) do
			editor.GetGridRef(map, name):copy(grid)
		end
		self:InvalidateTerrain()
	end
	local params = self.place_params
	if params then
		DoneObjects(params.objs)
		params.objs = nil
		for obj, opacity in pairs(params.hidden_objs) do
			if IsValid(obj) then
				obj:SetOpacity(opacity)
			end
		end
	end
	if self.prefab_rotate then
		SetMouseDeltaMode(false)
		self.prefab_rotate = nil
	end
	self.prefab_name = nil
	self.place_params = nil
	self.backup = nil
	self.inv_bbox = nil
	self.prefab_pos = nil
	self.last_screen = nil
	self.prefab_placed = nil
	map:ResumePassEdits("XPlacePrefabBrush", true)
	map:ResumePartialPassEdits("XPlacePrefabBrush")
	NetResumeUpdateHash("XPlacePrefabBrush")
	config.IgnoreGridChanges = false
	self:DeleteThread("PlacePrefabThread", true)
end

function XPlacePrefabBrush:StartPlacingPrefab()
	self:CancelOperation()
	local prefab_name = self:GetProperty("Prefabs")
	local prefab = PrefabMarkers[prefab_name]
	if not prefab then
		print("No such prefab!")
		return
	end
	if not ExportedPrefabs[prefab_name] then
		print("No such exported prefab!")
		return
	end
	self.prefab_name = prefab_name
	self.prefab_radius = prefab.max_radius * type_tile
	local grids = {}
	if prefab.height_hash or (prefab.obj_surf_mask & EntitySurfaces.Height) ~= 0 then grids[#grids + 1] = "height" end
	if prefab.type_hash or (prefab.obj_surf_mask & EntitySurfaces.Terrain) ~= 0 then grids[#grids + 1] = "terrain_type" end
	if prefab.grass_hash then grids[#grids + 1] = "grass_density" end
	self.prefab_grids = grids
	self:CreateThread("PlacePrefabThread", function(self)
		while self.prefab_name ~= "" do
			local frames = GetRenderFrame()
			local st = GetPreciseTicks()
			self:UpdatePrefab()
			while not self.prefab_update_forced do
				local mouse_move = self.mouse_move
				local delay = mouse_move and mouse_move - RealTime()
				if delay and delay <= 0 then
					break
				end
				WaitWakeup(delay)
		   end
		end
	end, self)
end

function XPlacePrefabBrush:ForceUpdate()
	self.prefab_update_forced = true
	self:WakeupThread("PlacePrefabThread")
end

function XPlacePrefabBrush:OnMouseButtonDown(screen_point, button)
	if self.prefab_name ~= "" then
		if button == "R" then
			self:CancelOperation()
		elseif button == "M" then
			if not IsKeyPressed(const.vkControl) and not IsKeyPressed(const.vkAlt) and not IsKeyPressed(const.vkShift) then
				local step = 90*60
				self.prefab_angle = round(self.prefab_angle + step, step)
				self:ForceUpdate()
			end
		elseif button == "L" then
			self.prefab_placed = true
			self:ForceUpdate()
			return "break"
		end
	end
	return XEditorTool.OnMouseButtonDown(self, screen_point, button)
end

function XPlacePrefabBrush:OnKbdKeyDown(key, ...)
	if self.prefab_name then
		if key == const.vkEsc then
			self:CancelOperation()
		elseif key == const.vkPlus or key == const.vkMinus then
			local speed = 15
			local settings = XEditorSettings
			if settings:GetSnapEnabled() then
				speed = settings:GetSnapAngle()
				if speed == 0 then
					speed = 15
				end
			end
			local dir = key == const.vkMinus and -1 or 1
			self.prefab_angle = self.prefab_angle + dir*speed
			self:ForceUpdate()
			return "break"
		end
	end
	return XEditorTool.OnKbdKeyDown(self, key, ...)
end

function XPlacePrefabBrush:OnMousePos()
	if not self.mouse_move then
		self.mouse_move = self.mouse_moved + 10
		self:WakeupThread("PlacePrefabThread")
	end
end