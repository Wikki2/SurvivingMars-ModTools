function ResetColorModifier(parentEditor, object, property, ...)
	object:SetProperty(property, const.clrNoModifier)
end

function GetCollectionNames()
	local names = table.keys(CurrentMap.CollectionsByName, "sort")
	table.insert(names, 1, "")
	return names
end

local function OnCollisionWithCameraItems(obj)
	local class_become_transparent = GetClassEnumFlags(obj.class, const.efCameraMakeTransparent) ~= 0
	local class_repulse_camera   = GetClassEnumFlags(obj.class, const.efCameraRepulse) ~= 0	
	local items = {
		{ text = "no action", value = "no action"}, 
		{ text = "repulse camera", value = "repulse camera"}, 
		{ text = "become transparent", value = "become transparent"},
		{ text = "repulse camera & become transparent", value = "repulse camera & become transparent"},
	}
	if class_repulse_camera then
		items[2] = { text = "repulse camera (class default)", value = false }
	elseif class_become_transparent then
		items[3] = { text = "become transparent (class default)", value = false }
	else
		items[1] = { text = "no action (class default)", value = false }
	end
	return items
end

OCCtoFlags = {
	["repulse camera"] = { efCameraMakeTransparent = false, efCameraRepulse = true },
	["become transparent"] = { efCameraMakeTransparent = true, efCameraRepulse = false },
}

if FirstLoad then
	FlagsByBits = {
		Game = {},
		Enum = {},
		Class = {},
		Component = {}
	}
	local const_keys = table.keys(const)
	local const_vars = EnumEngineVars("const.")
	for key in pairs(const_vars) do
		const_keys[#const_keys + 1] = key
	end
	for i = 1, #const_keys do
		local key = const_keys[i]
		local flags
		if string.starts_with(key, "gof") then
			flags = FlagsByBits.Game
		elseif string.starts_with(key, "ef") then
			flags = FlagsByBits.Enum
		elseif string.starts_with(key, "cf") then
			flags = FlagsByBits.Class
		elseif string.starts_with(key, "cof") then
			flags = FlagsByBits.Component
		end
		if flags then
			local value = const[key]
			if value ~= 0 then
				if not flags[LastSetBit(value)] or not string.find_lower(key, "GameSpecific") then
					flags[LastSetBit(value)] = key
				end
			end
		end
	end
	FlagsByBits.Enum[1] = { name = "efAlive", read_only = true }
end

local efVisible = const.efVisible
local gofWarped = const.gofWarped
local efShadow = const.efShadow
local efSunShadow = const.efSunShadow

function GetSurfaceByBits()
	local flags = {}
	for name, flag in pairs(EntitySurfaces) do
		if IsPowerOf2(flag) then
			flags[LastSetBit(flag)] = name
		end
	end
	return flags
end

function AllSpotsIndexesCombo(entity)
	local spots = { { text = "Origin", value = GetSpotBeginIndex(entity, "Origin") } }
	for spot_name, indices in sorted_pairs(GetEntitySpots(entity)) do
		if spot_name ~= "Origin" then
			if #indices == 1 then
				spots[#spots + 1] = { text = spot_name, value = indices[1] }
			else
				for i = 1, #indices do
					spots[#spots + 1] = { text = string.format("%s %d", spot_name, i), value = indices[i] }
				end
			end
		end
	end
	return spots
end

function GetSpotsCombo(entity)
	local spots = { "Origin" }
	for spot_name in sorted_pairs(GetEntitySpots(entity)) do
		if spot_name ~= "Origin" then
			spots[#spots + 1] = spot_name
		end
	end
	return spots
end


-- MapObject is a base class for all objects that are on the map.
-- Only classes that inherit MapObject can be passed to Map enumeration functions.
DefineClass.MapObject = {
	__parents = { "PropertyObject" },
	GetEntity = empty_func,
	persist_baseclass = "class",
	UnpersistMissingClass = function(self, id, permanents) return self end,
	
	MapGet = _MapGet,
	MapGetFirst = _MapGetFirst,
	MapCount = _MapCount,
	MapForEach = _MapForEach,
	MapFindNearest = _MapFindNearest,
	MapFindMin = _MapFindMin,
	MapFilter = _MapFilter,
	MapFindShortestPath = _MapFindShortestPath,
	MapDelete = _MapDelete,
	MapSetEnumFlags = _MapSetEnumFlags,
	MapClearEnumFlags = _MapClearEnumFlags,
	MapClearGameFlags = _MapClearGameFlags,
	MapSetGameFlags = _MapSetGameFlags,
	MapSetHierarchyEnumFlags = _MapSetHierarchyEnumFlags,
	MapClearHierarchyEnumFlags = _MapClearHierarchyEnumFlags,
	MapSetCollectionIndex = _MapSetCollectionIndex,

	GetMap = function(self) return Maps[self] end,
	IsValid = IsValid,
}

function MapObject:CreateRealTimeThread(...)
	local thread = CreateRealTimeThread(...)
	ThreadSetMapSlot(thread, self:GetMapSlot())
	return thread
end

function MapObject:CreateGameTimeThread(...)
	local thread = CreateGameTimeThread(...)
	ThreadSetMapSlot(thread, self:GetMapSlot())
	return thread
end

local PlaceObject = PlaceObject
function MapObject:PlaceObject(class, luaobj, components, pos)
	return PlaceObject(class, luaobj, self, components, pos)
end

RecursiveCallMethods.OnTransferToMap = "call"
MapObject.OnTransferToMap = empty_func -- parameters: new_map, new_pos
function OnMsg.TransferToMap(obj, new_map, new_pos)
	obj:OnTransferToMap(new_map, new_pos)
end

RecursiveCallMethods.OnTransferToMapDone = "call"
MapObject.OnTransferToMapDone = empty_func -- parameters: old_map
function OnMsg.TransferToMapDone(obj, old_map)
	obj:OnTransferToMapDone(old_map)
end

local SetObjPropertyList = SetObjPropertyList
-- this function gets called when an Object saved on a map becomes a simple CObject/MapObject
function MapObject:__fromluacode(props, arr, handle, map_slot)
	assert(not self.StoreAsTable) -- objects should be saved as prop and array lists only
	local obj = self:new(arr, map_slot)
	SetObjPropertyList(obj, props)
	return obj
end


--[[@@@
@class CObject
CObjects are objects, accessible to Lua, which have a counterpart in the C++ side of the engine.
They do not have allocated memory in the Lua side, and therefore cannot store any information.
Reference: [CObject](LuaCObject.md.html)
--]]
DefineClass.CObject =
{
	__parents = { "MapObject", "ColorizableObject", "FXObject" },
	__hierarchy_cache = true,
	entity = false,
	flags = {
		efSelectable = true, efVisible = true, efWalkable = true, efCollision = true, 
		efApplyToGrids = true, efShadow = true, efSunShadow = true,
		gofScaleSurfaces = true,
	},
	radius = 0,
	texture = "",
	material_type = false,
	template_class = "",
	distortion_scale = 0,
	max_allowed_radius = const.GameObjectMaxRadius or 60*guim,
	variable_entity = false,

	-- Properties, editable in the editor's property window (Ctrl+O)
	properties = {
		{ id = "ClassFlagsProp", name = "ClassFlags", editor = "flags",
			items = FlagsByBits.Class, default = 0, dont_save = true, read_only = true },
		{ id = "ComponentFlagsProp", name = "ComponentFlags", editor = "flags",
			items = FlagsByBits.Component, default = 0, dont_save = true, read_only = true },
		{ id = "EnumFlagsProp", name = "EnumFlags", editor = "flags",
			items = FlagsByBits.Enum, default = 1, dont_save = true },
		{ id = "GameFlagsProp", name = "GameFlags", editor = "flags",
			items = FlagsByBits.Game, default = 0, dont_save = true, size = 64 },
		{ id = "SurfacesMask", name = "Surfaces", editor = "flags",
			items = GetSurfaceByBits, default = 0, dont_save = true, read_only = true },
		{ id = "DetailClass", name = "Detail class", editor = "dropdownlist",
			items = {"From Entity", "Essential", "Optional", "Eye Candy"}, default = "From Entity",
			help = function(self)
				return
					"Entity Detail Class: " .. self:GetDetailClassFromEntity() .. "\n" ..
					"Class Detail Class: " .. self:GetDetailClassFromClass() .. "\n\n" ..
					"Controls the graphic details level set from the options that can hide the object. Essential objects are never hidden."
			end,
		},
		
		{ id = "Entity", editor = "text", default = "", read_only = true, dont_save = true },
		-- The default values MUST be the values these properties are initialized with at object creation
		{ id = "Pos", name = "Pos", editor = "point", default = InvalidPos(), scale = "m",
			buttons = {{ name = "View", func = "GedViewPosButton" }}, },
		{ id = "Angle", editor = "number", default = 0, min = 0, max = 360*60 - 1, slider = true, scale = "deg", no_validate = true }, -- GetAngle can return -360..+360, skip validation
		{ id = "Scale", editor = "number", default = 100, slider = true,
			min = function(self) return self:GetMinScale() end,
			max = function(self) return self:GetMaxScale() end,
		},
		{ id = "Axis",  editor = "point", default = axis_z, local_space = true,
			buttons = {{ name = "View", func = "GedViewPosButton" }}, },
		{ id = "Opacity", editor = "number", default = 100, min = 0, max = 100, slider = true },
		{ id = "StateCategory", editor = "choice", items = function() return ArtSpecConfig and ArtSpecConfig.ReturnAnimationCategories end, default = "All", dont_save = true },
		{ id = "StateText", name = "State/Animation", editor = "combo", default = "idle", items = function(obj) return obj:GetStatesTextTable(obj.StateCategory) end, show_recent_items = 7,
			help = "Sets the mesh state or animation of the object.",
			buttons = {
				{name = "Show test tools", func = function(self) rawset(self, "_state_test", true) end, is_hidden = function(self) return rawget(self, "_state_test") end, },
				{name = "Hide test tools", func = function(self) rawset(self, "_state_test", nil ) end, is_hidden = function(self) return not rawget(self, "_state_test") end,},
			},
		},
		{ id = "TestStateButtons", editor = "buttons", buttons = {
			{name = "Play once(c)", func = "BtnTestOnce"},
			{name = "Loop(c)", func = "BtnTestLoop"},
			{name = "Test(c)", func = "BtnTestState"}, 
			{name = "Play once", func = "BtnTestOnce", param = "no_compensate"},
			{name = "Loop", func = "BtnTestLoop", param = "no_compensate"},
			{name = "Test", func = "BtnTestState", param = "no_compensate"},
		}, no_edit = MemberNotTrueFn("_state_test"), },
		{ no_edit = MemberNotTrueFn("_state_test"), id = "TestAttachSpot1", editor = "choice", default = false, dont_save = true, items = AllSpotsIndexesCombo },
		{ no_edit = MemberNotTrueFn("_state_test"), id = "TestAttachEntity1", editor = "choice", default = false, dont_save = true, items = GetAllEntitiesCombo, },
		{ no_edit = MemberNotTrueFn("_state_test"), id = "TestAttachSpot2", editor = "choice", default = false, dont_save = true, items = AllSpotsIndexesCombo },
		{ no_edit = MemberNotTrueFn("_state_test"), id = "TestAttachEntity2", editor = "choice", default = false, dont_save = true, items = GetAllEntitiesCombo, },
		{ id = "ForcedLOD", name = "Visualise LOD", editor = "number", default = 0, min = 0, slider = true, dont_save = true, help = "Forces specific lod to show.",
			max = function(obj)
				return obj:IsKindOf("GedMultiSelectAdapter") and 0 or (Max(obj:GetLODsCount(), 1) - 1)
			end,
			no_edit = function(obj) return not IsValid(obj) or not obj:HasEntity() or obj:GetEntity() == "InvisibleObject" end
		},
		{ id = "ForcedLODState", name = "Forced LOD", editor = "dropdownlist",
			items = function(obj) return obj:GetLODsTextTable() end, default = "Automatic",
		},
		{ id = "Groups", editor = "string_list", default = false, items = function(obj) return GetGroupNames(ResolveMap(obj)) end, arbitrary_value = true,
			help = "Assigns the object under one or more different names, by which it is referenced from the gameplay logic via markers or Lua code.",
		},
		
		{ id = "ColorModifier", editor = "rgbrm", default = RGB(100, 100, 100) },
		{ id = "Saturation", name = "Saturation (debug)", editor = "number", slider = true, min = 0, max = 255, default = 128 },
		{ id = "Gamma", name = "Gamma (debug)", editor = "color", default = RGB(128, 128, 128) },
		
		{ id = "SIModulation", editor = "number", default = 100, min = 0, max = 255, slider = true},
		{ id = "SIModulationManual", editor = "bool", default = false, read_only = true},
		
		{ id = "Occludes", editor = "bool", default = false },
		{ id = "Walkable", editor = "bool", default = true },
		{ id = "ApplyToGrids", editor = "bool", default = true },
		{ id = "IgnoreHeightSurfaces", editor = "bool", default = false, },
		{ id = "Collision", editor = "bool", default = true },
		{ id = "Visible",   editor = "bool", default = true, dont_save = true },
		{ id = "SunShadow", name = "Shadow from sun", editor = "bool", default = function(obj) return GetClassEnumFlags(obj.class, efSunShadow) ~= 0 end },
		{ id = "CastShadow", name = "Shadow from all", editor = "bool", default = function(obj) return GetClassEnumFlags(obj.class, efShadow) ~= 0 end },
		{ id = "Mirrored", name = "Mirrored", editor = "bool", default = false },
		
		{ id = "SkewX",     name = "Skew X",       editor = "number", default = 0, scale = const.SkewScale },
		{ id = "SkewY",     name = "Skew Y",       editor = "number", default = 0, scale = const.SkewScale },
		{ id = "ClipPlane",      name = "Clip plane",       editor = "number", default = 0, read_only = true, dont_save = true },
		{ id = "ClipPlaneBase",  name = "Clip plane base",  editor = "point",  default = point30, scale = "m", dont_save = true },
		{ id = "ClipPlaneNorm",  name = "Clip plane norm",  editor = "point",  default = point30, scale = 4096, dont_save = true },
		{ id = "ClipPlaneLocal", name = "Clip plane local", editor = "bool",   default = false, dont_save = true },
		{ id = "Radius",    name = "Radius (m)",   editor = "number", default = 0, scale = guim, read_only = true, dont_save = true },

		{ id = "AnimSpeedModifier", name = "Anim speed modifier", editor = "number", default = 1000, min = 0, max = 65535, slider = true },
		
		{ id = "OnCollisionWithCamera", editor = "choice", default = false, items = OnCollisionWithCameraItems, },
		{ id = "Warped", editor = "bool", default = function (obj) return GetClassGameFlags(obj.class, gofWarped) ~= 0 end },
		
		-- Required for map saving purposes only.
		{ id = "CollectionIndex", name = "Collection index", editor = "number", default = 0, read_only = true },
		{ id = "CollectionName", name = "Collection name", editor = "choice",
			items = GetCollectionNames, default = "", dont_save = true,
			buttons = {{ name = "Collection Editor", func = function(self)
				if self:GetRootCollection() then
					OpenCollectionEditorAndSelectCollection(self)
				end
			end }},
		},
	},
	
	SelectionPropagate = empty_func,
	GedTreeCollapsedByDefault = true, -- for Ged object editor (selection properties)
	PropertyTabs = {
		{ TabName = "Object", Categories = { Misc = true, ["Random Map"] = true, Child = true, } },
	},
	IsVirtual = empty_func,
	GetDestlock = empty_func,
}

function CObject:GetClipPlaneBase()
	local norm, base, loc = DecodePlane(self:GetClipPlane())
	return base
end
function CObject:GetClipPlaneNorm()
	local norm, base, loc = DecodePlane(self:GetClipPlane())
	return norm
end
function CObject:GetClipPlaneLocal()
	local norm, base, loc = DecodePlane(self:GetClipPlane())
	return loc
end

function CObject:SetClipPlaneBase(base)
	local norm, _, loc = DecodePlane(self:GetClipPlane())
	self:SetClipPlane(EncodePlane(norm, base, loc))
end
function CObject:SetClipPlaneNorm(norm)
	local _, base, loc = DecodePlane(self:GetClipPlane())
	self:SetClipPlane(EncodePlane(norm, base, loc))
end
function CObject:SetClipPlaneLocal(loc)
	local norm, base = DecodePlane(self:GetClipPlane())
	self:SetClipPlane(EncodePlane(norm, base, loc))
end

function CObject:GetScaleLimits()
	if self:GetMap().mapdata.ArbitraryScale then
		return 10, const.GameObjectMaxScale
	end
	
	local data = EntityData[self:GetEntity() or false]
	local limits = data and rawget(_G, "ArtSpecConfig") and ArtSpecConfig.ScaleLimits
	if limits then
		local cat, sub = data.editor_category, data.editor_subcategory
		local limits =
			cat and sub and limits[cat][sub] or
			cat and limits[cat]
		if limits then
			return limits[1], limits[2]
		end
	end
	return const.MinScale, const.MaxScale
end

function CObject:GetMinScale() return self:GetScaleLimits() end
function CObject:GetMaxScale() return select(2, self:GetScaleLimits()) end
function CObject:SetScaleClamped(scale)
	self:SetScale(Clamp(scale, self:GetScaleLimits()))
end

function CObject:GetEnumFlagsProp()
	return self:GetEnumFlags()
end

function CObject:SetEnumFlagsProp(val)
	self:SetEnumFlags(val)
	self:ClearEnumFlags(bnot(val))
end

function CObject:GetGameFlagsProp()
	return self:GetGameFlags()
end

local gofDetailClass0, gofDetailClass1 = const.gofDetailClass0, const.gofDetailClass1
local gofDetailClassMask = const.gofDetailClassMask
local s_DetailsValue = {
	["From Entity"] = const.gofDetailClassDefaultMask,
	["Essential"] = const.gofDetailClassEssential,
	["Optional"] = const.gofDetailClassOptional,
	["Eye Candy"] = const.gofDetailClassEyeCandy,
}
local s_DetailsName = {}
for name, value in pairs(s_DetailsValue) do
	s_DetailsName[value] = name
end

function GetDetailClassMaskName(mask)
	return s_DetailsName[mask]
end

function CObject:SetGameFlagsProp(val)
	self:SetGameFlags(val)
	self:ClearGameFlags(~val)
	self:SetDetailClass(s_DetailsName[val & gofDetailClassMask])
end

function CObject:GetClassFlagsProp()
	return self:GetClassFlags()
end

function CObject:GetComponentFlagsProp()
	return self:GetComponentFlags()
end

function CObject:GetEnumFlagsProp()
	return self:GetEnumFlags()
end

function CObject:GetDetailClassFromEntity()
	local entity = self.entity or self.class
	local entity_data = entity and (EntityData[entity] or empty_table).entity
	local detail_class = entity_data and entity_data.DetailClass

	return detail_class or "Essential"
end

function CObject:GetDetailClassFromClass()
	local detail_mask = GetClassGameFlags(self.class, gofDetailClassMask)
	local detail_class = GetDetailClassMaskName(detail_mask)

	return detail_class
end

function CObject:GetDetailClass()
	return s_DetailsName[self:GetGameFlags(gofDetailClassMask)]
end

function CObject:SetDetailClass(details)
	if details == "From Entity" then
		details = self:GetDetailClassFromEntity()
	end
	local value = s_DetailsValue[details]
	if band(value, gofDetailClass0) ~= 0 then
		self:SetGameFlags(gofDetailClass0)
	else
		self:ClearGameFlags(gofDetailClass0)
	end
	if band(value, gofDetailClass1) ~= 0 then
		self:SetGameFlags(gofDetailClass1)
	else
		self:ClearGameFlags(gofDetailClass1)
	end
end

function CObject:SetShadowOnly(bSet, time)
	if not time or IsEditorActive() then
		time = 0
	end
	if bSet then
		self:SetHierarchyGameFlags(const.gofSolidShadow)
		self:SetOpacity(0, time)
	else
		self:ClearHierarchyGameFlags(const.gofSolidShadow)
		self:SetOpacity(100, time)
	end
end

function CObject:SetGamma(value)
	local saturation = GetAlpha(self:GetSatGamma())
	self:SetSatGamma(SetA(value, saturation))
end

function CObject:GetGamma()
	return SetA(self:GetSatGamma(), 255)
end

function CObject:SetSaturation(value)
	local old = self:GetSatGamma()
	self:SetSatGamma(SetA(old, value))
end

function CObject:GetSaturation()
	return GetAlpha(self:GetSatGamma())
end

function CObject:OnEditorSetProperty(prop_id, old_value, ged, multi)
	if (prop_id == "Saturation" or prop_id == "Gamma") and hr.UseSatGammaModifier == 0 then
		hr.UseSatGammaModifier = 1
		RecreateRenderObjects()
	elseif prop_id == "ForcedLODState" then
		if self:IsKindOf("AutoAttachObject") then
			self:SetAutoAttachMode(self:GetAutoAttachMode())
		end
	elseif prop_id == "SIModulation" then
		local prop_meta = self:GetPropertyMetadata(prop_id)
		self.SIModulationManual = self:GetProperty(prop_id) ~= prop_meta.default
	elseif prop_id:starts_with("TestAttach") then
		local function attach(map, entity, spot)
			if not g_Classes[entity] or not spot then return end
			local obj = g_Classes[entity]:new(nil, map)
			obj:SetGameFlags(const.gofPermanent) -- use this random flag that should have no effect to mark the attaches
			self:Attach(obj, spot)
		end
		self:DestroyAttaches(function(attach) return attach:GetGameFlags(const.gofPermanent) ~= 0 end)
		attach(self, self.TestAttachEntity1, self.TestAttachSpot1)
		attach(self, self.TestAttachEntity2, self.TestAttachSpot2)
	end
	
	if editor.IsModdingEditor() then
		-- for users modding maps:
		  -- if they are modifying translatable properties which are already translated (from the base game, or from their own localization texts)
		  -- reset the translation ID, so the new string appears untranslated, instead of fetching the old translation
		local new_value = self[prop_id]
		if IsT(new_value) and IsT(old_value) then
			local old_id = TGetID(old_value)
			local new_id = TGetID(new_value)
			if old_id and new_id and old_id == new_id and TranslationTable[old_id] and old_value[2] ~= new_value[2] then
				self[prop_id] = DuplicateT(new_value)
			end
		end
	end
end

if FirstLoad then
	ObjectsShownOnPreSave = false
end

CObject.RestoreOpacityOnPreSave = return_true
CObject.RestoreVisibilityOnPreSave = return_true

function OnMsg.PreSaveMap(map)
	ObjectsShownOnPreSave = {}
	map:MapForEach("map", "CObject", function(o)
		if o:GetGameFlags(const.gofSolidShadow) ~= 0 and o:RestoreOpacityOnPreSave() then
			ObjectsShownOnPreSave[o] = o:GetOpacity()
			o:SetOpacity(100)
		elseif o:GetEnumFlags(const.efVisible) == 0 and o:RestoreVisibilityOnPreSave() then
			ObjectsShownOnPreSave[o] = true
			o:SetEnumFlags(const.efVisible)
		end
		local obj_detail_class = o:GetDetailClass()
		if obj_detail_class == o:GetDetailClassFromEntity() then
			o:SetDetailClass("From Entity")
		end
	end)
end


function OnMsg.PostSaveMap()
	for o, opacity in pairs(ObjectsShownOnPreSave) do
		if IsValid(o) then
			if type(opacity) == "number" then
				o:SetOpacity(opacity)
			else
				o:ClearEnumFlags(const.efVisible)
			end
		end
	end
	ObjectsShownOnPreSave = false
end

function CObject:GetOnCollisionWithCamera()
	local become_transparent_default = GetClassEnumFlags(self.class, const.efCameraMakeTransparent) ~= 0
	local repulse_camera_default     = GetClassEnumFlags(self.class, const.efCameraRepulse) ~= 0
	local become_transparent         = self:GetEnumFlags(const.efCameraMakeTransparent) ~= 0
	local repulse_camera             = self:GetEnumFlags(const.efCameraRepulse) ~= 0
	if become_transparent_default == become_transparent and repulse_camera_default == repulse_camera then
		return false
	end
	if repulse_camera and not become_transparent then
		return "repulse camera"
	end
	if become_transparent and not repulse_camera then
		return "become transparent"
	end
	if become_transparent and repulse_camera then
		return "repulse camera & become transparent"
	end
	return "no action"
end

function CObject:SetOnCollisionWithCamera(value)
	local cmt, cr
	if value then
		local flags = OCCtoFlags[value]
		cmt = flags and flags.efCameraMakeTransparent 
		cr = flags and flags.efCameraRepulse
	end
	if cmt == nil then
		cmt = GetClassEnumFlags(self.class, const.efCameraMakeTransparent) ~= 0 -- class default
	end
	if cmt then
		self:SetEnumFlags(const.efCameraMakeTransparent)
	else
		self:ClearEnumFlags(const.efCameraMakeTransparent)
	end
	if cr == nil then
		cr = GetClassEnumFlags(self.class, const.efCameraRepulse) ~= 0 -- class default
	end
	if cr then
		self:SetEnumFlags(const.efCameraRepulse)
	else
		self:ClearEnumFlags(const.efCameraRepulse)
	end
end

function CObject:GetCollectionName()
	local col = self:GetCollection()
	return col and col.Name or ""
end

function CObject:SetCollectionName(name)
	local col = ResolveMap(self).CollectionsByName[name]
	local prev_col = self:GetCollection()
	if prev_col ~= col then
		self:SetCollection(col)
	end
end

function CObject:GetEditorRelatedObjects()
	-- return objects that are "connected to", or "a part of" this object
	-- these objects "go together" in undo and copy logic; e.g. is it assumed changes to the Room can update/delete/create its child Slabs
end

function CObject:GetEditorParentObject()
	-- return an object that "owns" this object logically, e.g. a Room owns all its Slabs
	-- changes to the "parent" will be tracked by undo when the "child" is updated/deleted/created
	-- it is also assumed that moving the "parent" will auto-move the "childen"
end

function CObject:IsEditorHelperObject()
	-- helper objects are not tracked by the undo logic, only their "parent" is (see GetEditorParentObject above)
end

-- Used to identify objects on existing maps that don't have a handle, e.g. in map patches.
-- Returns a hash of the basic object properties, but some classes like Container and Slab
-- this is not sufficient, and they have separate implementations.
function CObject:GetObjIdentifier()
	return xxhash(self.class, self.entity, self:GetPos(), self:GetAxis(), self:GetAngle(), self:GetScale())
end

function CObject:GetMaterialType()
	return self.material_type
end

-- copy functions exported from C
for name, value in pairs(g_CObjectFuncs) do
	CObject[name] = value
end

-- table used for keeping references in the C code to Lua objects
if FirstLoad then
	__cobjectToCObject = setmetatable({}, weak_keyvalues_meta)
end
PersistableGlobals.__cobjectToCObject = true

-- table with destroyed objects
if FirstLoad then
	DeletedCObjects = setmetatable({}, weak_keyvalues_meta)
end

function CreateLuaObject(luaobj, map_slot)
	return luaobj.new(getmetatable(luaobj), luaobj, map_slot)
end

local __PlaceObject = __PlaceObject
local GetClassGameFlags = GetClassGameFlags
local gofDetailClassDefaultMask = const.gofDetailClassDefaultMask

function CObject.new(class, luaobj, map, components, pos)
	if luaobj and luaobj[true] then -- constructed from C
		return luaobj
	end

	map = ResolveMap(map)
	local class_name = class.class
	assert(map and map:IsValid() and map.changing ~= "destroying")
	local cobject = __PlaceObject(class_name, map or CurrentMap, components or 0, pos) -- remove CurrentMap
	assert(cobject)
	if cobject then
		if luaobj then
			luaobj[true] = cobject
		else
			luaobj = { [true] = cobject }
		end
		__cobjectToCObject[cobject] = luaobj
	end
	setmetatable(luaobj, class)
		
	-- after map change HideObjectsByDetailClass() will transfer DetailClass from entity(if needed)
	if not ChangingMap and GetClassGameFlags(class_name, gofDetailClassMask) == gofDetailClassDefaultMask then
		luaobj:SetDetailClass("From Entity")
	end

	return luaobj
end

function CObject:delete(fromC)
	if not self[true] then return end
	self:RemoveLuaReference()
	self:SetCollectionIndex(0)

	DeletedCObjects[self] = true
	if not fromC then
		__DestroyObject(self)
	end
	__cobjectToCObject[self[true]] = nil
	self[true] = false
end

function CObject:GetCollection()
	local idx = self:GetCollectionIndex()
	return idx ~= 0 and ResolveMap(self).Collections[idx] or false
end

function CObject:GetRootCollection()
	local idx = Collection.GetRoot(self:GetCollectionIndex())
	return idx ~= 0 and ResolveMap(self).Collections[idx] or false
end

function CObject:SetCollection(collection)
	return self:SetCollectionIndex(collection and collection.Index or false)
end

function CObject:GetVisible()
	return self:GetEnumFlags( efVisible ) ~= 0
end

function CObject:SetVisible(value)
	if value then
		self:SetEnumFlags( efVisible )
	else
		self:ClearEnumFlags( efVisible )
	end
end

local cached_forced_lods = {}

function CObject:CacheForcedLODState()
	cached_forced_lods[self] = self:GetForcedLOD() or self:GetForcedLODMin()
end

function CObject:RestoreForcedLODState()
	if type(cached_forced_lods[self]) == "number" then
		self:SetForcedLOD(cached_forced_lods[self])
	elseif cached_forced_lods[self] then
		self:SetForcedLODMin(true)
	else
		self:SetForcedLOD(const.InvalidLODIndex)
	end

	cached_forced_lods[self] = nil
end

function CObject:GetLODsTextTable()
	local lods = {}

	lods[1] = "Automatic"

	for i = 1, Max(self:GetLODsCount(), 1) do
		lods[i + 1] = string.format("LOD %s", i - 1)
	end

	lods[#lods + 1] = "Minimum"

	return lods
end

function CObject:GetForcedLODState()
	local lodState = cached_forced_lods[self]
	
	if lodState == nil then
		lodState = self:GetForcedLOD() or self:GetForcedLODMin()
	end

	if type(lodState) == "number" then
		return string.format("LOD %s", lodState)
	elseif lodState then
		return "Minimum"
	else
		return "Automatic"
	end
end

function CObject:SetForcedLODState(value)
	local cache_forced_lod = nil
	if value == "Minimum" then
		self:SetForcedLODMin(true)
		cache_forced_lod = true
	elseif value == "Automatic" then
		self:SetForcedLOD(const.InvalidLODIndex)
		cache_forced_lod = false
	else
		local lodsTable = self:GetLODsTextTable()
		local targetIndex = nil

		for index, tableValue in ipairs(lodsTable) do
			if value == tableValue then
				targetIndex = index
				break
			end
		end

		if targetIndex then
			local lod = Max(targetIndex - 2, 0)
			cache_forced_lod = lod
			self:SetForcedLOD(lod)
		end
	end
	if cached_forced_lods[self] ~= nil then
		cached_forced_lods[self] = cache_forced_lod
	end
end

function CObject:GetWarped()
	return self:GetGameFlags(gofWarped) ~= 0
end

function CObject:SetWarped(value)
	if value then 
		self:SetGameFlags(gofWarped)
	else
		self:ClearGameFlags(gofWarped)
	end
end

--- Returns whether the object is in the process of being destructed
--@cstyle bool IsBeingDestructed(object obj)
--@param obj object
function IsBeingDestructed(obj)
	return DeletedCObjects[obj] or obj:IsBeingDestructed()
end

function IsValidAndNotBeingDestructed(obj)
	return IsValid(obj) and not IsBeingDestructed(obj)
end

function CObject:SetRealtimeAnim(bRealtime)
	if bRealtime then
		self:SetHierarchyGameFlags(const.gofRealTimeAnim)
	else
		self:ClearHierarchyGameFlags(const.gofRealTimeAnim)
	end
end

function CObject:GetRealtimeAnim()
	return self:GetGameFlags(const.gofRealTimeAnim) ~= 0
end

-- Support for groups
MapVar("Groups", {})
local find = table.find
local remove_entry = table.remove_entry

function CObject:AddToGroup(group_name)
	local map_groups = ResolveMap(self).Groups
	local group = map_groups[group_name]
	if not group then
		group = {}
		map_groups[group_name] = group
	end
	if not find(group, self) then
		group[#group + 1] = self
		self.Groups = self.Groups or {}
		self.Groups[#self.Groups + 1] = group_name
	end
end

function CObject:IsInGroup(group_name)
	return find(self.Groups, group_name)
end

function CObject:RemoveFromGroup(group_name)
	remove_entry(ResolveMap(self).Groups[group_name], self)
	remove_entry(self.Groups, group_name)
end

function CObject:RemoveFromAllGroups()
	local groups = self.Groups
	if groups then
		local map_groups = ResolveMap(self).Groups
		for i, group_name in ipairs(groups) do
			remove_entry(map_groups[group_name], self)
		end
		self.Groups = nil
	end
end

--[[@@@
Called when a cobject having a Lua reference is being destroyed. The method isn't overriden by child classes, but instead all implementations are called starting from the topmost parent.
@function void CObject:RemoveLuaReference()
--]]
RecursiveCallMethods.RemoveLuaReference = "procall_parents_last"
CObject.RemoveLuaReference = CObject.RemoveFromAllGroups

function CObject:SetGroups(groups)
	for _, group in ripairs(self.Groups) do
		if not find(groups or empty_table, group) then
			self:RemoveFromGroup(group)
		end
	end
	for _, group in ipairs(groups) do
		if not find(self.Groups or empty_table, group) then
			self:AddToGroup(group)
		end
	end
end

function CObject:GetRandomSpotAsync(type)
	return self:GetRandomSpot(type)
end

function CObject:GetRandomSpotPosAsync(type)
	return self:GetRandomSpotPos(type)
end

-- returns false, "local" or "remote"
function CObject:NetState()
	return false
end

function CObject:GetWalkable()
	return self:GetEnumFlags(const.efWalkable) ~= 0
end

function CObject:SetWalkable(walkable)
	if walkable then
		self:SetEnumFlags(const.efWalkable)
	else
		self:ClearEnumFlags(const.efWalkable)
	end
end

function CObject:GetCollision()
	return self:GetEnumFlags(const.efCollision) ~= 0
end

function CObject:SetCollision(value)
	if value then
		self:SetEnumFlags(const.efCollision)
	else
		self:ClearEnumFlags(const.efCollision)
	end
end

function CObject:GetApplyToGrids()
	return self:GetEnumFlags(const.efApplyToGrids) ~= 0
end

function CObject:SetApplyToGrids(value)
	if not not value == self:GetApplyToGrids() then
		return
	end
	if value then
		self:SetEnumFlags(const.efApplyToGrids)
	else
		self:ClearEnumFlags(const.efApplyToGrids)
	end
	self:InvalidateSurfaces()
end

function CObject:GetIgnoreHeightSurfaces()
	return self:GetGameFlags(const.gofIgnoreHeightSurfaces) ~= 0
end

function CObject:SetIgnoreHeightSurfaces(value)
	if not not value == self:GetIgnoreHeightSurfaces() then
		return
	end
	if value then
		self:SetGameFlags(const.gofIgnoreHeightSurfaces)
	else
		self:ClearGameFlags(const.gofIgnoreHeightSurfaces)
	end
	self:InvalidateSurfaces()
end

function CObject:IsValidEntity()
	return IsValidEntity(self:GetEntity())
end

function CObject:GetSunShadow()
	return self:GetEnumFlags(const.efSunShadow) ~= 0
end

function CObject:SetSunShadow(sunshadow)
	if sunshadow then
		self:SetEnumFlags(const.efSunShadow)
	else
		self:ClearEnumFlags(const.efSunShadow)
	end
end

function CObject:GetCastShadow()
	return self:GetEnumFlags(const.efShadow) ~= 0
end

function CObject:SetCastShadow(shadow)
	if shadow then
		self:SetEnumFlags(const.efShadow)
	else
		self:ClearEnumFlags(const.efShadow)
	end
end

function CObject:GetLODsCount()
	local entity = self:GetEntity()
	return entity ~= "" and GetStateLODCount(entity, self:GetState()) or 1
end

function CObject:GetDefaultPropertyValue(prop, prop_meta)
	if prop == "ApplyToGrids" then
		return GetClassEnumFlags(self.class, const.efApplyToGrids) ~= 0
	elseif prop == "Collision" then
		return GetClassEnumFlags(self.class, const.efCollision) ~= 0
	elseif prop == "Walkable" then
		return GetClassEnumFlags(self.class, const.efWalkable) ~= 0
	elseif prop == "DetailClass" then
		local class_detail_class = self:GetDetailClassFromClass()
		if class_detail_class == "From Entity" then
			class_detail_class = self:GetDetailClassFromEntity()
		end
		
		return class_detail_class
	end

	return PropertyObject.GetDefaultPropertyValue(self, prop, prop_meta)
end

-- returns the first valid state for the unit or the last one if none is valid
function CObject:ChooseValidState(state, next_state, ...)
	if next_state == nil then return state end
	if state and self:HasState(state) and not self:IsErrorState(state) then
		return state
	end
	return self:ChooseValidState(next_state, ...)
end

-- State property (implemented as text for saving compatibility)
function CObject:GetStatesTextTable(category)
	local entity = IsValid(self) and self:GetEntity()
	if not IsValidEntity(entity) then return {} end
	local states = category and GetStatesFromCategory(entity, category) or self:GetStates()
	local i = 1
	while i <= #states do
		local state = states[i]
		if string.starts_with(state, "_") then --> ignore states beginning with '_'
			table.remove(states, i)
		else
			if self:IsErrorState(GetStateIdx(state)) then
				states[i] = state.." *"
			end
			i = i + 1
		end
	end
	table.sort(states)
	return states
end

function CObject:SetStateText(value, ...)
	if value:sub(-1, -1) == "*" then
		value = value:sub(1, -3)
	end
	if not self:HasState(value) then
		StoreErrorSource(self, "Missing object state " .. self:GetEntity() .. "." .. value)
	else
		self:SetState(value, ...)
	end
end

function CObject:GetStateText()
	return GetStateName(self)
end

function CObject:SetHighlighted(highlight)
	if highlight then
		self:SetHierarchyGameFlags(const.gofEditorHighlight)
	else
		self:ClearHierarchyGameFlags(const.gofEditorHighlight)
	end
end

-- Functions for manipulating text attaches

-- Attaches a text at the given spot
-- @param text string Text to be attached
-- @param spot int Id of the spot
function CObject:AttachText( text, spot )
	local obj = ProcText:new(nil, self)
	obj:SetText(text)
	if spot == nil then
		spot = self:GetSpotBeginIndex("Origin")
	end
	self:Attach(obj, spot)
	return obj
end

-- Attaches a text at the given spot, which is updated trough a function each 900ms + random ( 200ms )
-- @param f function A function that returns the updated text
-- @param spot int Id of the spot
function CObject:AttachUpdatingText( f, spot )
	local obj = ProcText:new(nil, self)
	CreateRealTimeThread( function ()
		while IsValid(obj) do
			local text, sleep = f(obj)
			obj:SetText(text or "")
			Sleep((sleep or 900) + AsyncRand(200))
		end
	end)
	if spot == nil then
		spot = self:GetSpotBeginIndex("Origin")
	end
	self:Attach(obj, spot)
	return obj
end

function EditorCanPlace(class_name)
	local class = g_Classes[class_name]
	return class and class:EditorCanPlace()
end
function CObject:EditorCanPlace()
	return IsValidEntity(self:GetEntity())
end

CObject.GetObjectBySpot = empty_func

--- Shows the spots of the object using code renderables.
function CObject:ShowSpots(spot_type, annotation, show_spot_idx, disabled_spots)
	if not self:HasEntity() then return end
	local start_id, end_id = self:GetAllSpots(self:GetState())
	local scale = Max(1, DivRound(10000, self:GetScale()))
	local pos_to_text = {}
	for i = start_id, end_id do
		local spot_name = GetSpotNameByType(self:GetSpotsType(i))
		if not spot_type or string.find(spot_name, spot_type) then
			local spot_annotation = self:GetSpotAnnotation(i)
			if not annotation or string.find(spot_annotation, annotation) then
				local spot_name, spot_color = GetSpotNameColor(self, i)
				local disabled = (disabled_spots and disabled_spots[spot_name]) or (not spot_color)
				if not disabled then
					local text_str = spot_name
					if show_spot_idx then
						text_str = i .. '.' .. text_str
					end
					if spot_annotation then
						text_str = text_str .. ";" .. spot_annotation
					end
					local text_obj = ProcText:new({editor_ignore = true, Text = text_str}, self)
					text_obj:SetTextColor(spot_color)
					self:Attach(text_obj, i)
					
					local offset = 0
					for i=1,5 do
						local pt = point_pack(text_obj:GetVisualPos(), guim/20)
						if not pos_to_text[pt] then
							pos_to_text[pt] = text_str
							break
						end
						offset = offset + guim/10
						text_obj:SetAttachOffset(0, 0, offset)
					end
					
					local orientation_obj = CreateOrientationProcMesh(self)
					orientation_obj.editor_ignore = true
					orientation_obj:SetScale(scale)
					self:Attach(orientation_obj, i)
				end
			end
		end
	end
end

--- Hides the spots of the objects.
function CObject:HideSpots()
	if not self:HasEntity() then return end
	self:DestroyAttaches("ProcRenderable")
end


ObjectSurfaceColors = {
	ApplyToGrids = red,
	Build = purple,
	ClearRoad = white,
	Collision = green,
	Flat = const.clrGray,
	Height = cyan,
	HexShape = yellow,
	Road = black,
	Selection = blue,
	Terrain = RGBA(255, 0, 0, 128),
	TerrainHole = magenta,
	Walk = const.clrPink,
	Service = const.clrOrange,
}

if FirstLoad then
	ObjToShownSurfaces = setmetatable({}, weak_keys_meta)
	TurnedOffObjSurfaces = {}
end

--- Shows the surfaces of the object using code renderables.
function CObject:ShowSurfaces()
	local entity = self:GetEntity()
	if not IsValidEntity(entity) then return end
	local entry = ObjToShownSurfaces[self]
	for stype, flag in pairs(EntitySurfaces) do
		if self:HasAnySurfaces(flag)
			and not (stype == "All" or stype == "AllPass" or stype == "AllPassAndWalk")
			and not TurnedOffObjSurfaces[stype]
			and (not entry or not entry[stype]) then
			local color1 = ObjectSurfaceColors[stype] or RandColor(xxhash(stype))
			local color2 = InterpolateRGB(color1, black, 1, 2)
			local mesh = CreateObjSurfaceMesh(self, flag, color1, color2)
			mesh:SetOpacity(75)
			entry = table.create_set(entry, stype, mesh)
		end
	end
	ObjToShownSurfaces[self] = entry or {}
	OpenDialog("ObjSurfacesLegend")
end

--- Hides the surfaces of the object.
function CObject:HideSurfaces()
	for stype, mesh in pairs(ObjToShownSurfaces[self]) do
		DoneObject(mesh)
	end
	ObjToShownSurfaces[self] = nil
	if not next(ObjToShownSurfaces) then
		CloseDialog("ObjSurfacesLegend")
	end
end

----- Ged

function CObject:GedTreeViewFormat()
	if IsValid(self) then
		local label = self:GetProperty("EditorLabel") or self.class
		local value = self:GetProperty("Name") or self:GetProperty("ParticlesName") or ""
		if value == "" then
			value = self:GetEntity() or ""
		end
		local tname = IsT(value) and _InternalTranslate(value) or value
		if #tname > 0 and tname ~= label then
			label = label .. " - <color 128 128 128>" .. tname .. "</color>"
		end
		return label
	end
end

function CObject:GedTreeChildren()
	local ret = IsValid(self) and self:GetAttaches() or empty_table
	return table.ifilter(ret, function(k, v) return not rawget(v, "editor_ignore") end)
end

function CObject:UpdateMapMaxRadius()
	local radius = self:GetRadius()
	local surf = self:GetMaxSurfacesRadius2D()
	local max_radius, max_surf = GetMapMaxObjRadius(self)
	SetMapMaxObjRadius(self, Max(max_radius, radius), Max(max_surf, surf))
end

-------------------------------------------------------
---------------------- Testing ------------------------
-------------------------------------------------------

if FirstLoad then
	g_DevTestState = {
		thread = false,
		obj = false,
		start_pos = false,
		start_axis = false,
		start_angle = false,
	}
end

function CObject:BtnTestState(main, prop_id, ged, no_compensate)
	self:TestState(nil, no_compensate)
end

function CObject:BtnTestOnce(main, prop_id, ged, no_compensate)
	self:TestState(1, no_compensate)
end

function CObject:BtnTestLoop(main, prop_id, ged, no_compensate)
	self:TestState(10000000000, no_compensate)
end

function CObject.TestState(self, rep, ignore_compensation, force)
	if not IsEditorActive() and not force then
		print("Available in editor only")
	end


	if g_DevTestState.thread then
		DeleteThread(g_DevTestState.thread)
	end
	if g_DevTestState.obj ~= self then
		g_DevTestState.start_pos = self:GetVisualPos()
		g_DevTestState.start_angle = self:GetVisualAngle()
		g_DevTestState.start_axis = self:GetVisualAxis()
		g_DevTestState.obj = self
	end
	g_DevTestState.thread = CreateRealTimeThread(function(self, rep, ignore_compensation)
		local start_pos = g_DevTestState.start_pos
		local start_angle = g_DevTestState.start_angle
		local start_axis = g_DevTestState.start_axis
		self:SetAnim(1, self:GetState(), 0, 0)
		local duration = self:GetAnimDuration()
		if duration == 0 then return end
		local state = self:GetState()
		local step_axis, step_angle
		if not ignore_compensation then
			step_axis, step_angle = self:GetStepAxisAngle()
		end

		local rep = rep or 5
		for i = 1, rep do
			if not IsValid(self) or not IsEditorActive() or self:GetState() ~= state then
				break
			end
			self:SetAnim(1, state, const.eDontLoop, 0)

			self:SetPos(start_pos)
			self:SetAxisAngle(start_axis, start_angle)

			if ignore_compensation then
				Sleep(duration)
			else
				local parts = 2
				for i = 1, parts do
					local start_time = MulDivRound(i - 1, duration, parts)
					local end_time = MulDivRound(i, duration, parts)
					local part_duration = end_time - start_time

					local part_step_vector = self:GetStepVector(state, start_angle, start_time, part_duration)
					self:SetPos(self:GetPos() + part_step_vector, part_duration)

					local part_rot_angle = MulDivRound(i, step_angle, parts) - MulDivRound(i - 1, step_angle, parts) 
					self:Rotate(step_axis, part_rot_angle, part_duration)
					Sleep(part_duration)
					if not IsValid(self) or not IsEditorActive() or self:GetState() ~= state then
						break
					end
				end
			end

			Sleep(400)
			if not IsValid(self) or not IsEditorActive() or self:GetState() ~= state then
				break
			end
			self:SetPos(start_pos)
			self:SetAxisAngle(start_axis, start_angle)
			Sleep(400)
		end

		g_DevTestState.obj = false
	end, self, rep, ignore_compensation)
end

function CObject:SetColorFromTextStyle(id)
	assert(TextStyles[id])
	self.textstyle_id = id
	local color = TextStyles[id].TextColor
	local _, _, _, opacity = GetRGBA(color)
	self:SetColorModifier(color)
	self:SetOpacity(opacity)
end

function CObject:SetContourRecursive(visible, id, objs)
	if not IsValid(self) or IsBeingDestructed(self) or id == 0 then
		return
	end
	if objs then objs[#objs + 1] = self end
	self:SetContourOuterID(visible, id)
	self:ForEachAttach(function(attach, visible, id, objs)
		attach:SetContourRecursive(visible, id, objs)
	end, visible, id, objs)
end

function CallRecursive(self, func, ...)
	if not IsValid(self) or IsBeingDestructed(self) then
		return
	end

	if type(func) == "function" then
		func(self, ...)
	elseif type(func) == "string" then
		table.fget(self, func, "(", ...)
	else
		return "Invalid parameter. Expected function or method name"
	end
	
	self:ForEachAttach(CallRecursive, func, ...)
end

function CObject:SetUnderConstructionRecursive(data)
	if not IsValid(self) or IsBeingDestructed(self) then
		return
	end
	self:SetUnderConstruction(data)
	self:ForEachAttach(function(attach, data)
		attach:SetUnderConstructionRecursive(data)
	end, data)
end

function CObject:SetContourOuterOccludeRecursive(set)
	if not IsValid(self) or IsBeingDestructed(self) then
		return
	end
	self:SetContourOuterOcclude(set)
	self:ForEachAttach(function(attach, set)
		attach:SetContourOuterOccludeRecursive(set)
	end, set)
end

function CObject:GetObjectAttachesBBox(ignore_classes)
	local bbox = self:GetObjectBBox()
	self:ForEachAttach(function(attach)
		if not ignore_classes or not IsKindOfClasses(attach, ignore_classes) then
			bbox = AddRects(bbox, attach:GetObjectBBox())
		end
	end)
	
	return bbox
end

function CObject:GetError()
	if not IsValid(self) then return end

	local parent = self:GetParent()
	-- CheckCollisionObjectsAreEssentials
	if const.CollidersPerObject > 0 then
		if not parent and self:GetEnumFlags(const.efCollision) ~= 0 then
			if collision.GetFirstCollisionMask(self) then
				local detail_class = self:GetDetailClass()
				if detail_class == "From Entity" then
					detail_class = self:GetDetailClassFromEntity()
				end
				if detail_class ~= "Essential" then
					return "Object with colliders is not declared 'Essential'"
				end
			end
		end
	end

	-- Validate collection index
	if not parent then -- obj is not attached
		local col = self:GetCollectionIndex()
		if col > 0 and not ResolveMap(self).Collections[col] then
			self:SetCollectionIndex(0)
			return string.format("Missing collection object for index %s", col)
		end
	end
end

RecursiveCallMethods.OnHoverStart = true
CObject.OnHoverStart = empty_func
RecursiveCallMethods.OnHoverUpdate = true
CObject.OnHoverUpdate = empty_func
RecursiveCallMethods.OnHoverEnd = true
CObject.OnHoverEnd = empty_func
	
function CObject:IsPermanent()
	return self:GetGameFlags(const.gofPermanent) ~= 0
end

----

-- Additional functions for working with groups

--- Returns a table, containing all objects from the specified group.
-- @param name string - The name of the group to get all objects from.
function GetGroup(map, name, class)
	local list = {}
	local group = map and map.Groups[name]
	if not group then
		return list
	end

	local IsKindOf = IsKindOf
	local IsValid = IsValid
	for i = 1,#group do
		local obj = group[i]
		if IsValid(obj) and (not class or IsKindOf(obj, class)) then list[#list + 1] = obj end
	end
	return list
end

function GetGroupNames(map, ...)
	return table.keys2(map and map.Groups, true, ...)
end

--- Spawns the template objects from the specified group, adding the spawned ones to all groups the templates were in.
-- @param name string The name of the group to be spawned.
-- @param pos point Position to center the group on while spawning
-- @param filter is the same function that is passed to MapGet/MapCount queries
-- @return table An object list, containing the spawned units.
function SpawnGroup(map, name, pos, filter_func)
	local list = {}
	local templates = map:MapFilter(GetGroup(map, name, true), "map", "Template", filter_func)
	if #templates > 0 then
		-- Calculate offset to move group (if any)
		local center = AveragePoint(templates)
		if pos then
			center, pos = pos, (pos - center):SetInvalidZ()
		end
		for _, obj in ipairs(templates) do
			local spawned = obj:Spawn()
			if spawned then
				if pos then
					spawned:SetPos(obj:GetPos() + pos)
				end
				list[#list + 1] = spawned
			end
		end
	end
	return list
end


--- Spawns the template objects from the specified group, adding the spawned ones to all groups the templates were in; disperses the times of spawning in the given time interval.
-- @param name string The name of the group to be spawned.
-- @param pos point Position to center the group on while spawning
-- @param filter is the same structure that is passed to MapGet/MapCount queries
-- @param time number The length of the interval in which all units are randomly spawned.
-- @return table An object list, containing the spawned units.
function SpawnGroupOverTime(map, name, pos, filter, time)
	local list = {}
	local templates = map:MapFilter(GetGroup(map, name, true), "map", "Template", filter_func)
	-- Find appropriate times for spawning
	local times, sum = {}, 0
	for i = 1, #templates do
		if templates[i]:ShouldSpawn() then
			local rand = AsyncRand(1000)
			times[i] = rand
			sum = sum + rand
		else
			times[i] = false
		end
	end

	-- Spawn the units using the already known time intervals
	for i,obj in ipairs(templates) do
		if times[i] then
			local spawned_obj = obj:Spawn()
			if spawned_obj then
				list[#list + 1] = spawned_obj:SetPos(pos)
				Sleep(times[i]*time/sum)
			end
		end
	end
	return list
end

__enumflags = false
__classflags = false
__componentflags = false
__gameflags = false

function OnMsg.ClassesPostprocess()
	-- Clear surfaces flags for objects without surfaces or valid entities
	local asWalk = EntitySurfaces.Walk
	local efWalkable = const.efWalkable
	-- Collision flag is also used to enable/disable terrain surface application
	local asCollision = EntitySurfaces.Collision
	local efCollision = const.efCollision
	local cfAutoCollision = const.cfAutoCollision
	local asApplyToGrids = EntitySurfaces.ApplyToGrids
	local efApplyToGrids = const.efApplyToGrids
	local cmPassability = const.cmPassability
	local cmDefaultObject = const.cmDefaultObject

	__enumflags = FlagValuesTable("MapObject", "ef", function(name, flags)
		local class = g_Classes[name]
		local entity = class:GetEntity()
		if not class.variable_entity and IsValidEntity(entity) then
			if not HasAnySurfaces(entity, asWalk) then
				flags = FlagClear(flags, efWalkable)
			end
			if not HasAnySurfaces(entity, asCollision) and
			   not HasMeshWithCollisionMask(entity, cmDefaultObject) and
			   (__classflags[name] & cfAutoCollision) == 0
			then
				flags = FlagClear(flags, efCollision)

			end
			if not HasAnySurfaces(entity, asApplyToGrids) and not HasMeshWithCollisionMask(entity, cmPassability) then
				flags = FlagClear(flags, efApplyToGrids)
			end
			return flags
		end
	end)

	local cofComponentCollider = const.cofComponentCollider
	local useColliders = const.CollidersPerObject > 0

	__componentflags = FlagValuesTable("MapObject", "cof", function(name, flags)
		local class = g_Classes[name]
		local entity = class:GetEntity()
		if not class.variable_entity and IsValidEntity(entity) then
			if useColliders and (HasColliders(entity) or (__classflags[name] & cfAutoCollision) ~= 0) then
				flags = flags | cofComponentCollider
			end
			return flags
		end
	end)

	__gameflags = FlagValuesTable("MapObject", "gof")
	__classflags = FlagValuesTable("MapObject", "cf")
end

function OnMsg.ClassesBuilt()
	-- mirror MapObject class info in the C++ engine for faster access
	ClearStaticClasses()
	ReloadStaticClass("MapObject", g_Classes.MapObject)
	ClassDescendants("MapObject", ReloadStaticClass)
	-- clear flag tables
	__enumflags = nil
	__classflags = nil
	__componentflags = nil
	__gameflags = nil
end

function OnMsg.Autorun() -- hook the handler below after everything else
function OnMsg.DoneMapObjects(map, isCurrentMap)
	map:SuspendPassEdits("DoneMapObjects")
	local map_slot = map.slot
	assert(map_slot)
	-- clear references to cobjects in all lua objects
	local __cobjectToCObject = __cobjectToCObject
	local GetMapSlot = CObject.GetMapSlot
	local IsValid = IsValid
	for cobject, obj in pairs(__cobjectToCObject) do
		if IsValid(obj) then
			if GetMapSlot(obj) == map_slot then
				if obj.__ancestors.Object then --Object
					obj:delete("do not destroy the corresponding object in C")
				else -- CObject
					DeletedCObjects[obj] = true
					obj:RemoveLuaReference()
					obj[true] = false
					__cobjectToCObject[cobject] = nil
				end
			end
		else
			if obj then
				obj[true] = false
			end
			__cobjectToCObject[cobject] = nil
		end
	end
	if Platform.asserts then
		for cobject, obj in pairs(__cobjectToCObject) do
			assert(IsValid(obj) and GetMapSlot(obj) ~= map_slot, "New objects were created or deleted during Done(true)")
		end
	end
end
end

DefineClass.StripCObjectProperties = {
	__parents = { "CObject" },
	properties = {},
}

function OnMsg.ClassesGenerate()
	for _, classdef in ipairs{CObject, MapObject, ColorizableObject, FXObject} do
		for _, prop in ipairs(classdef.properties) do
			table.insert(StripCObjectProperties.properties, { id = prop.id } )
		end
	end
end

function CObject:AsyncCheatSpots()
	ToggleSpotVisibility{self}
end

function CObject:CheatDelete()
	DoneObject(self)
end

function CObject:AsyncCheatClassHierarchy()
	DbgShowClassHierarchy(self.class)
end

function CObject:__MarkEntities(entities)
	if not IsValid(self) then return end
	
	entities[self:GetEntity()] = true
	for j = 1, self:GetNumAttaches() do
		local attach = self:GetAttach(j)
		attach:__MarkEntities(entities)
	end
end

function CObject:MarkAttachEntities(entities)
	entities = entities or {}
	
	self:__MarkEntities(entities)
	
	return entities
end

function CObject:AsyncCheatScreenshot()
	IsolatedObjectScreenshot(self)
end

-- Dev functionality
CObjectAllowedMembers = {}
CObjectAllowedDeleteMethods = {}

----

DefineClass.NoRecursiveVisualsObject = {
	__parents = { "CObject" },
	
	SetContourRecursive = empty_func,
	SetOpacityReasonRecursve = empty_func,
	SetColorModifierReasonRecursive = empty_func,
	SetUnderConstructionRecursive = empty_func,
}

----

-- Combo helpers

RecursiveCallMethods.EditorResolveEntity = "or"
function ResolveObjEntity(obj)
	local child
	while obj do
		if type(obj) == "string" then
			return obj
		end
		if obj.GetEntity then
			local entity = obj:GetEntity() or ""
			if entity ~= "" then
				return entity
			end
		end
		local resolve_entity = obj.EditorResolveEntity or empty_func
		local getter = obj.GetProperty or function(self, member) return self[member] end
		local entity = resolve_entity(obj) or getter(obj, "entity") or getter(obj, "Entity")
		if entity then
			return entity
		end
		if child and obj.GetProperties then
			for _, prop in ipairs(obj:GetProperties()) do
				if prop.entity and child == obj:GetProperty(prop.id) then
					local entity = prop_eval(prop.entity, obj, prop)
					if entity then
						return entity
					end
				end
			end
		end
		child = obj
		obj = ParentTableCache[obj]
	end
end

local function AddDefaultValue(items, prop_meta, default)
	if (default == "validate_fn" or default == nil) and prop_meta then
		default = prop_meta.item_default ~= nil and prop_meta.item_default or prop_meta.default
	end
	if default ~= nil then
		table.remove_value(items, default)
		table.insert(items, 1, default)
	end
end

function GetEntityStateItems(obj, prop_meta, default)
	local entity = ResolveObjEntity(obj)
	local states = IsValidEntity(entity) and GetStates(entity) or {}
	table.sort(states)
	AddDefaultValue(states, prop_meta, default)
	return states
end

function GetEntityStateItemsCombo(default)
	return function(obj, prop_meta)
		return GetEntityStateItems(obj, prop_meta, default)
	end
end

function GetEntitySpotItems(obj, prop_meta, default)
	local entity = ResolveObjEntity(obj)
	local spots = {}
	if IsValidEntity(entity) then
		local spot_begin, spot_end = GetAllSpots(entity, IsValid(obj) and obj:GetState() or "idle")
		for spot = spot_begin, spot_end do
			spots[GetSpotName(entity, spot)] = true
		end
		spots = table.keys(spots, true)
	end
	AddDefaultValue(spots, prop_meta, default)
	return spots
end

function GetEntitySpotItemsCombo(default)
	return function(obj, prop_meta)
		return GetEntitySpotItems(obj, prop_meta, default)
	end
end

----