-- There are several reasons for which an object could be hidden:
--  a) it is manually hidden with the "Hide selected/unselected" functionality
--  b) it is hidden by making an editor filter button red, e.g. you hide all Rocks
--  c) it is hidden by the floor filter
--
-- We keep a separate table (with object keys) for each "hide reason" and update the
-- objects hidden state according to these tables.

local function reset_filters()
	editor.XFiltersInitedForCurrentMap = false
	editor.HiddenManually = {}
	editor.HiddenByFilter = {}
	editor.HiddenByFloor = {}
	editor.Unselectable = {}
end

if FirstLoad then
	reset_filters()
end

local update_hidden_state

local function CheckFilteredCategories()
	if not LocalStorage.FilteredCategories["All"] then LocalStorage.FilteredCategories["All"] = "visible" end
	if LocalStorage.FilteredCategories["Roofs"] == nil then LocalStorage.FilteredCategories["Roofs"] = true end
	if not LocalStorage.FilteredCategories["HideFloor"] or type(LocalStorage.FilteredCategories["HideFloor"]) ~= "number" then LocalStorage.FilteredCategories["HideFloor"] = 0 end
	SaveLocalStorage()
end

function XEditorFiltersApply()
	if GetDialog("XEditor") and not editor.XFiltersInitedForCurrentMap then
		CheckFilteredCategories()
		XEditorFilters:ActivateFilters()
		editor.XFiltersInitedForCurrentMap = true
	else
		XEditorFiltersUpdateVisibility()
	end
	EngineSetObjectDetail("High", "dont apply filters")
end

function XEditorFiltersReset(map)
	reset_filters()
	if IsEditorActive() and map ~= "" then
		XEditorFiltersApply()
	end
end

function XEditorFiltersUpdateVisibility()
	CurrentMap:SuspendPassEdits("XEditorFiltersUpdateVisibility")
	CurrentMap:MapForEach("map", "attached", false, update_hidden_state)
	CurrentMap:ResumePassEdits("XEditorFiltersUpdateVisibility")
end

OnMsg.ChangeMapDone = XEditorFiltersReset
OnMsg.GameEnterEditor = XEditorFiltersApply
OnMsg.GameExitEditor = GameToolsRestoreObjectsVisibility
OnMsg.PreSaveMap = GameToolsRestoreObjectsVisibility
OnMsg.PostSaveMap = XEditorFiltersApply

update_hidden_state = function(obj)
	local hide = editor.HiddenManually[obj] or editor.HiddenByFilter[obj] or editor.HiddenByFloor[obj]
	if hide then
		GameToolsHideObject(obj)
		return true
	else
		GameToolsShowObject(obj)
		return false
	end
end

----- Manually showing/hiding objects

function editor.ShowHidden()
	CurrentMap:SuspendPassEdits("ShowHidden")
	local hidden = editor.HiddenManually
	editor.HiddenManually = setmetatable({}, weak_keys_meta)
	for obj in pairs(hidden) do
		update_hidden_state(obj)
	end
	CurrentMap:ResumePassEdits("ShowHidden")
end

function editor.HideUnselected()
	CurrentMap:SuspendPassEdits("HideUnselected")
	CurrentMap:MapForEach("map", "attached", false, "CObject", nil, const.efVisible, function(obj)
		if not editor.IsSelected(obj) and not editor.HiddenManually[obj] then
			editor.HiddenManually[obj] = true
			GameToolsHideObject(obj)
		end
	end)
	CurrentMap:ResumePassEdits("HideUnselected")
end

function editor.HideSelected()
	CurrentMap:SuspendPassEdits("HideSelected")
	local objs = XEditorPropagateChildObjects(editor.GetSel()) -- hide the room if the room marker is selected
	for _, obj in ipairs(objs) do
		if not editor.HiddenManually[obj] then
			editor.HiddenManually[obj] = true
			GameToolsHideObject(obj)
		end
	end
	editor.ClearSel()
	CurrentMap:ResumePassEdits("HideSelected")
end


----- Object categorization, category cache

DefineClass("XEditorFilters")

local EditorFilterCategories = false
function OnMsg.DataLoaded()
	EditorFilterCategories = false
	-- remove non-existent stored categories
	local cats = table.invert(XEditorFilters:GetCategories())
	local stored = LocalStorage.FilteredCategories
	for cat in pairs(stored) do
		if not cats[cat] then
			stored[cat] = nil
		end
	end
end

function GetEditorFilterNonLeafMarkerClasses()
	return {}
end

local veg_prefix = "Veg"
function XEditorFilters.GetCategories()
	if not Platform.developer or Platform.console then return end
	local categories = EditorFilterCategories
	if not categories then
		-- PLEASE, PLEASE, PLEASE, add NARROW categories before WIDE ones in case of overlap!!!
		categories = {}
		table.insert(categories, "All")
		table.insert(categories, "Light")
		table.insert(categories, "ParSystem")
		table.insert(categories, "SoundSource")
		table.insert(categories, "TwoPointsAttach")
		table.insert(categories, "BakedTerrainDecal")
		if g_Classes.AqueductBase then
			table.insert(categories, "Aqueducts")
		end
		if g_Classes.BezierRoadSegment then
			table.insert(categories, "Roads")
		end
		if const.SlabSizeX then
			table.insert(categories, "Room")
			table.insert(categories, "EditorLineGuide")
			table.insert(categories, "DestroyedSlabMarker")
		end
		if g_Classes.Building then
			table.insert(categories, "Building")
		end
		table.insert(categories, "WaterObj")
		
		-- REPEAT N1, add NARROW categories before WIDE ones in case of overlap!!!
		local classes = ClassLeafDescendantsList("EditorMarker")
		classes = table.union(classes, GetEditorFilterNonLeafMarkerClasses())
		table.sort(classes)
		categories = table.union(categories, classes)
		-- ALL MARKER categories MUST be added by this point, because the code below adds the wider "Markers" category coming from the Art Spec
		
		-- REPEAT N2, add NARROW categories before WIDE ones in case of overlap!!!
		local artConfig = rawget(_G, "ArtSpecConfig") or empty_table
		local artSpecCategories = table.copy(artConfig.Categories)
		table.sort(artSpecCategories)
		for _, cat in ipairs(artSpecCategories) do
			if cat == "Vegs" then
				for _, subcat in ipairs(artConfig.VegsCategories) do
					if subcat ~= "Other" then
						table.insert(categories, veg_prefix..subcat)
					end
				end
				table.insert(categories, "Vegs")
			elseif cat ~= "Other" then
				table.insert(categories, cat)
			end
		end
		
		-- REPEAT N3, add NARROW categories before WIDE ones in case of overlap!!!
		if g_Classes.HideTop then table.insert(categories, "HideTop") end
		
		ClassDescendants("EditorFilteredObject", function(class, classdef)
			if classdef.EditorFilterCategory then
				categories[#categories + 1] = classdef.EditorFilterCategory
			end
		end)
		
		-- let the game modify editor filter categories
		Msg("EditorFilterCategories", categories)
	end
	categories = table.get_unique(categories)
	EditorFilterCategories = categories
	return categories
end

DefineClass.EditorFilteredObject = {
	EditorFilterCategory = false
}
	
local function is_obj_of_category(o, category)
	if o.EditorFilterCategory == category then
		return true
	end
	
	-- count some marker objects based on class and everything in art category "Markers" as markers
	local entityData = EntityData[o:GetEntity()]
	if category == "Markers" then
		return o:IsKindOfClasses("EditorVisibleObject", "EditorEntityObject") or entityData and entityData.editor_category == "Markers"
	end
	
	-- custom, non-class name categories
	if category == "Aqueducts" and g_Classes.AqueductBase then
		return IsKindOf(o, "AqueductBase")
	elseif category == "Roads" and g_Classes.BezierRoadSegment then
		return IsKindOf(o, "BezierRoadSegment")
	end
	
	local artConfig = rawget(_G, "ArtSpecConfig") or empty_table
	if category == "Slab" or (not table.find(artConfig.Categories, category) and g_Classes[category]) then
		if category == "HideTop" then
			local parent = o:GetParent()
			if parent and parent:IsKindOf(category) and parent.Top and o == parent.Top and parent:GetGameFlags(const.gofSolidShadow) == 0 then
				return true
			end
		elseif category == "ParSystem" then
			if g_Classes.DecorStateFXObjectWithSound then
				return IsKindOfClasses(o, "ParSystem", "DecorStateFXObjectNoSound", "DecorStateFXObjectWithSound")
			else
				return IsKindOfClasses(o, "ParSystem")
			end
		elseif category == "Building" then
			return o:IsKindOf("Building") or entityData and entityData.editor_category == "Structure"
		else
			return o:IsKindOf(category)
		end
	else
		if category == "Effects" and IsKindOf(o, "FXSource") then
			return true
		end
		if type(entityData) == "table" and entityData.editor_category then
			if category ~= "Vegs" and category:starts_with(veg_prefix) then
				return entityData.editor_subcategory == category:sub(#veg_prefix + 1)
			end
			return entityData.editor_category == category
		end
	end
end

XEditorFiltersClassToCategory = {}

function XEditorFilters:GetObjCategory(o)
	local result = XEditorFiltersClassToCategory[o.class]
	if result then
		return result
	end
	
	result = "All"
	for _, category in ipairs(XEditorFilters.GetCategories()) do
		if LocalStorage.FilteredCategories[category] and is_obj_of_category(o, category) then
			result = category
			break 
		end
	end
	XEditorFiltersClassToCategory[o.class] = result
	return result
end

function XEditorFilters:GetFilter(category)
	return LocalStorage.FilteredCategories[category]
end


----- Toggling filters and visibility updates

function XEditorFilters:ToggleFilter(category, visibility)
	local cat = type(category) == "table" and "All" or category
	if not LocalStorage.FilteredCategories[cat] then return end
	
	local cur_filter = LocalStorage.FilteredCategories[cat]
	local new_filter
	if visibility then
		new_filter = cur_filter == "invisible" and "visible" or "invisible"
	else
		new_filter = cur_filter == "visible" and "unselectable" or "visible"
	end
	
	if type(category) == "table" then
		for cat, locked in pairs(LocalStorage.LockedCategories) do 
			if locked then category[cat] = true end
		end
	end
	self:UpdateVisibility(category, new_filter)
end

function XEditorFilters:GetObjects(category)
	local objs
	if type(category) == "table" then
		objs = CurrentMap:MapGet("map", "no_clutter", "attached", false, function(o)
			-- this 'not' seems to make the things to work, no idea why :(
			return not category[XEditorFilters:GetObjCategory(o)]
		end)
	else
		objs = CurrentMap:MapGet("map", "no_clutter", "attached", category == "HideTop", function(o)
			return XEditorFilters:GetObjCategory(o) == category
		end)
	end
	objs = objs or {}
	if type(category) == "table" and not category.HideTop and g_Classes.HideTop then
		return table.iappend(objs, CurrentMap:MapGet("map", "attached", true, "HideTop"))
	end
	return objs
end

local function UpdateStorage(category, filter, categories)
	if LocalStorage.FilteredCategories[category] ~= filter then
		LocalStorage.FilteredCategories[category] = filter
		Msg("EditorCategoryFilterChanged", category, filter)
	end
	if type(categories) == "table" then
		for c in pairs(LocalStorage.FilteredCategories) do
			if not categories[c] and c ~= "Roofs" and c ~= "HideFloor" then
				if LocalStorage.FilteredCategories[c] ~= filter then
					LocalStorage.FilteredCategories[c] = filter
					Msg("EditorCategoryFilterChanged", c, filter)
				end
			end
		end
	end
	Msg("EditorFiltersChanged")
end

function XEditorFilters:UpdateVisibility(category, filter)
	CurrentMap:SuspendPassEdits("UpdateVisibility")
	
	local objs = XEditorFilters:GetObjects(category)
	local filtered, unselectable = editor.HiddenByFilter, editor.Unselectable
	if filter == "visible" then
		for _, obj in ipairs(objs) do
			if filtered[obj] then
				filtered[obj] = nil
				update_hidden_state(obj)
			end
			unselectable[obj] = nil
		end
	elseif filter == "invisible" then
		for _, obj in ipairs(objs) do
			filtered[obj] = true
			unselectable[obj] = true
			GameToolsHideObject(obj)
		end
		editor.RemoveFromSel(objs)
	else -- "unselectable"
		for _, obj in ipairs(objs) do
			if filtered[obj] then
				filtered[obj] = nil
				update_hidden_state(obj)
			end
			unselectable[obj] = true
		end
		editor.RemoveFromSel(objs)
	end
	
	CurrentMap:ResumePassEdits("UpdateVisibility")
	
	UpdateStorage(type(category) == "table" and "All" or category, filter, category)
	XEditorUpdateToolbars()
	EngineSetObjectDetail("High", "dont apply filters")
	SaveLocalStorage()
end

function XEditorFilters:Add(categories)
	XEditorFiltersClassToCategory = {} -- clear class => category cache
	for _, category in ipairs(categories) do
		if not LocalStorage.FilteredCategories[category] and table.find(self:GetCategories(), category) then
			LocalStorage.FilteredCategories[category] = "visible"
			LocalStorage.LockedCategories[category] = false
			self:UpdateVisibility(category, "visible")
		end
	end
	XEditorUpdateToolbars()
end

function XEditorFilters:Remove(categories)
	XEditorFiltersClassToCategory = {} -- clear class => category cache
	for _, category in ipairs(categories) do
		self:UpdateVisibility(category, "visible")
		LocalStorage.FilteredCategories[category] = nil
		LocalStorage.LockedCategories[category] = nil
	end
	XEditorUpdateToolbars()
end

function XEditorFilters:CanSelect(obj)
	return not editor.Unselectable[obj] and obj:GetGameFlags(const.gofSolidShadow) == 0
end

function XEditorFilters:IsVisible(obj)
	return obj:GetEnumFlags(const.efVisible) ~= 0 and obj:GetGameFlags(const.gofSolidShadow) == 0
end

local get_category = XEditorFilters.GetObjCategory
local filter_state = LocalStorage.FilteredCategories

function XEditorFilters:IsObjectHidden(obj)
	return self:GetObjectMode(obj) == "invisible"
end

function XEditorFilters:GetObjectMode(obj)
	local category = get_category(XEditorFilters, obj)
	return filter_state[category]
end

function XEditorFilters:UpdateObject(obj)
	-- WARNING: Optimized version below when we are processing all objects!
	local mode = XEditorFilters.GetObjectMode(XEditorFilters, obj)
	if mode == "invisible" or mode == "unselectable" then
		editor.HiddenByFilter[obj] = mode == "invisible"
		editor.Unselectable[obj] = true
		editor.RemoveObjFromSel(obj)
		update_hidden_state(obj)
	end
	if filter_state["HideTop"] == "invisible" and obj:IsKindOf("HideTop") and obj.Top then
		editor.HiddenByFilter[obj.Top] = true
		editor.Unselectable[obj.Top] = true
		GameToolsHideObject(obj.Top)
	end
end

function XEditorFilters:UpdateObjectList(objs)
	for _, obj in ipairs(objs) do
		XEditorFilters:UpdateObject(obj)
	end
end

-- optimized version of calling XEditorFilters:UpdateObject for each object on the map
function XEditorFilters:UpdateObjects()
	CurrentMap:MapForEach("map", "no_clutter", "attached", false, function(obj, unselectable, filtered, XEditorFilters, get_mode, tops_invisible)
		local mode = get_mode(XEditorFilters, obj)
		if mode == "invisible" then
			filtered[obj] = true
			unselectable[obj] = true
			GameToolsHideObject(obj)
		elseif mode == "unselectable" then
			unselectable[obj] = true
		end
		if tops_invisible and obj:IsKindOf("HideTop") and obj.Top then
			filtered[obj.Top] = true
			unselectable[obj.Top] = true
			GameToolsHideObject(obj.Top)
		end
	end, editor.Unselectable, editor.HiddenByFilter, XEditorFilters, XEditorFilters.GetObjectMode, filter_state["HideTop"] == "invisible")
end

function XEditorFilters:ActivateFilters()
	if CurrentMap then
		CurrentMap:SuspendPassEdits("ActivateFilters")
		XEditorFilters:UpdateObjects()
		XEditorFilters:UpdateHiddenRoofsAndFloors()
		for obj in pairs(editor.HiddenManually) do
			GameToolsHideObject(obj)
		end
		CurrentMap:ResumePassEdits("ActivateFilters")
	end
end

XEditorFilters.UpdateHiddenRoofsAndFloors = empty_func

local highlighed_category, highlighs_suspended

function XEditorFilters:HighlightObjects(category, highlight)
	if highlighs_suspended or not XEditorSettings:GetFilterHighlight() then return end
	
	local method = highlight and CObject.SetHierarchyGameFlags or CObject.ClearHierarchyGameFlags
	local objects = XEditorFilters:GetObjects(category)
	local flag = const.gofWhiteColored
	for _, obj in pairs(objects) do
		local col = obj:GetCollection()
		local locked = col and col:GetLocked() or not Collection.GetLockedCollection()
		if locked then
			method(obj, flag)
		end
	end
	highlighed_category = highlight and category
end

function XEditorFilters:SuspendHighlights()
	XEditorFilters:HighlightObjects(highlighed_category, false)
	highlighs_suspended = true
end

function XEditorFilters:ResumeHighlights()
	highlighs_suspended = false
end

function OnMsg.EditorCallback(id, objs)
	if id == "EditorCallbackPlace" or id == "EditorCallbackClone" then
		XEditorFilters:UpdateObjectList(objs)
	end
end
