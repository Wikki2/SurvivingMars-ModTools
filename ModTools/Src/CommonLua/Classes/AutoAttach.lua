function GetObjStateAttaches(obj, entity)
	entity = entity or (obj:GetEntity() or obj.entity)
	
	local state = obj and GetStateName(obj:GetState()) or "idle"
	local entity_attaches = Attaches[entity]
	return entity_attaches and entity_attaches[state]
end

function GetEntityAutoAttachModes(obj, entity)
	local attaches = GetObjStateAttaches(obj, entity)
	local modes = {""}
	for _, attach in ipairs(attaches) do
		if attach.required_state then
			local mode = string.trim_spaces(attach.required_state)
			table.insert_unique(modes, mode)
		end
	end
	
	return modes
end

--[[@@@
@class AutoAttachCallback
Inherit this if you want a callback when an objects is autoattached to its parent
--]]

DefineClass.AutoAttachCallback = {
	__parents = { "InitDone" },
}

function AutoAttachCallback:OnAttachToParent(parent, spot)
end

--[[@@@
@class AutoAttachObject
Objects from this type are able to attach a preset of objects on their creation based on their spot annotations.
--]]

DefineClass.AutoAttachObject = {
	__parents = { "Object", "ComponentAttach" },
	auto_attach_props_description = false,

	properties = {
		{ id = "AutoAttachMode", editor = "choice", default = "", items = function(obj) return GetEntityAutoAttachModes(obj) or {} end },
		{ id = "AllAttachedLightsToDetailLevel", editor = "choice", default = false, items = {"Essential", "Optional", "Eye Candy"}},
	},
	
	auto_attach_at_init = true,
	auto_attach_mode = false,
	is_forced_lod_min = false,
	
	max_colorization_materials_attaches = 0,
}

local gofAutoAttach = const.gofAutoAttach

function IsAutoAttach(attach)
	return attach:GetGameFlags(gofAutoAttach) ~= 0
end

function AutoAttachObject:DestroyAutoAttaches()
	self:DestroyAttaches(IsAutoAttach)
end

function AutoAttachObject:ClearAttachMembers()
	local attaches = GetObjStateAttaches(self)
	for _, attach in ipairs(attaches) do
		if attach.member then
			self[attach.member] = nil
		end
	end
end

function AutoAttachObject:SetAutoAttachMode(value)
	self.auto_attach_mode = value
	self:DestroyAutoAttaches()
	self:ClearAttachMembers()
	self:AutoAttachObjects()
end

function AutoAttachObject:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "AllAttachedLightsToDetailLevel" or prop_id == "StateText" then
		self:SetAutoAttachMode(self:GetAutoAttachMode())
	end
end

function AutoAttachObject:GetAutoAttachMode(mode)
	local mode_set = GetEntityAutoAttachModes(self)
	if not mode_set then
		return ""
	end
	if table.find(mode_set, mode or self.auto_attach_mode) then
		return self.auto_attach_mode
	end
	return mode_set[1] or ""
end

function AutoAttachObject:GetAttachModeSet()
	return GetEntityAutoAttachModes(self)
end

if FirstLoad then
	s_AutoAttachedLightDetailsBaseObject = false
end

local function GetAttachClassAndPropValues(self, classes)
	if type(classes) == "string" then
		return classes, nil
	end
	assert(type(classes) == "table")
	local data = table.weighted_rand(classes, "Weight", self:Random(1000000000, "AutoAttach"))
	return data and data.attach_class, data and data.inherited_values
end

local function TryPlaceAutoAttach(obj, context, attach, attach_idx, spot_idx, spot_attaches, max_colorization_materials)
	local class, prop_values = GetAttachClassAndPropValues(obj, attach[2])
	if not class or class == "" then return end
	
	local place, detail_class = PlaceCheck(obj, attach, class, context)
	if not place then return end
	
	local o = PlaceAtSpot(obj, spot_idx, class, context)
	if not o then return end

	if attach.mirrored then
		o:SetMirrored(true)
	end
	if attach.offset then
		o:SetAttachOffset(attach.offset)
	end
	if attach.axis and attach.angle and attach.angle ~= 0 then
		o:SetAttachAxis(attach.axis)
		o:SetAttachAngle(attach.angle)
	end
	if attach.scale then
		o:SetScale(attach.scale)
	end
	if obj:GetEnumFlags(const.efSelectable) ~= 0 then 
		o:SetEnumFlags(const.efSelectable)
	end
	
	o:ApplyDefaultColorPalette() -- the properties set below can overwrite the default palette set here
	prop_values = prop_values or attach.inherited_properties
	if prop_values then
		for key, value in sorted_pairs(prop_values) do
			o:SetProperty(key, value)
		end
	end
	if o:IsColorizationDefault() and not o:IsKindOf("BakedTerrainDecal") then -- if the object still doesn't have colors, inherit from the parent
		o:SetGameFlags(const.gofInheritColorization)
		max_colorization_materials = Max(max_colorization_materials, o:GetMaxColorizationMaterials())
	end
	
	if IsKindOf(o, "SubstituteByRandomChildEntity") then
		-- NOTE:	when substituting entity the object is still not attached so it can't be
		--			destroyed in SubstituteByRandomChildEntity and we have to do it manually here
		if o:IsForcedLODMinAttach() and o:GetDetailClass() ~= "Essential" then
			DoneObject(o)
			return
		else
			local top_parent = GetTopmostParent(o)
			ApplyCurrentEnvColorizedToObj(top_parent) -- entity changed, possibly colorization too.
			top_parent:DestroyRenderObj(true)
		end
	else
		o:SetDetailClass(detail_class)
	end
	
	o:SetForcedLODMin(rawget(obj, "is_forced_lod_min") or obj:GetForcedLODMin())
	table.insert(spot_attaches, o)
	
	if IsKindOf(obj, "AutoAttachPresetDemoObject") then
		obj:OnAutoAttachCreated(o, attach, attach_idx, spot_idx)
	end
	
	return max_colorization_materials, prop_values
end

function AutoAttachObjects(obj, context)
	if not s_AutoAttachedLightDetailsBaseObject and obj.AllAttachedLightsToDetailLevel then
		s_AutoAttachedLightDetailsBaseObject = obj
	end
	
	local attaches = GetObjStateAttaches(obj)
	local max_colorization_materials = 0
	for _, attach in ipairs(attaches) do
		local spot_attaches = {}
		local spot_range = attach.spot_range
		if spot_range then
			if type(spot_range) == "number" then
				local istart, iend = obj:GetSpotRange(attach.spot_name)
				for spot_idx = istart, iend do
					local max = TryPlaceAutoAttach(obj, context, attach, spot_idx - istart + 1, spot_idx, spot_attaches, max_colorization_materials)
					max_colorization_materials = Max(max_colorization_materials, max)
				end
			else
				local spots_available = {}
				local attaches_to_place = spot_range.from + obj:Random(spot_range.to - spot_range.from + 1)
				local istart, iend = obj:GetSpotRange(attach.spot_name)
				for i = 1, attaches_to_place do
					if #spots_available == 0 then
						for ispot = istart, iend do
							table.insert(spots_available, ispot)
						end
					end
					local idx = 1 + obj:Random(#spots_available)
					local spot_idx = spots_available[idx]
					table.remove(spots_available, idx)
					local max = TryPlaceAutoAttach(obj, context, attach, i, spot_idx, spot_attaches, max_colorization_materials)
					max_colorization_materials = Max(max_colorization_materials, max)
				end
			end
		else
			local max = TryPlaceAutoAttach(obj, context, attach, 1, attach.spot_idx, spot_attaches, max_colorization_materials)
			max_colorization_materials = Max(max_colorization_materials, max)
		end
		if context ~= "placementcursor" then
			SetObjMembers(obj, attach, spot_attaches)
		end
	end
	if max_colorization_materials > AutoAttachObject.max_colorization_materials_attaches then
		obj.max_colorization_materials_attaches = max_colorization_materials
	end
	
	if s_AutoAttachedLightDetailsBaseObject == obj then
		s_AutoAttachedLightDetailsBaseObject = false
	end
end

function AutoAttachObject:GetMaxColorizationMaterials()
	return Max(self.max_colorization_materials_attaches, CObject.GetMaxColorizationMaterials(self))
end

function AutoAttachObject:CanBeColorized()
	return self.max_colorization_materials_attaches and self.max_colorization_materials_attaches > 1 or CObject.CanBeColorized(self)
end

AutoAttachObject.AutoAttachObjects = AutoAttachObjects

function RemoveObjMembers(obj, attach, list)
	if attach.member then
		local o = obj[attach.member]
		for i = 1, #list do 
			if o == list[i] then
				obj[attach.member] = false
				break
			end
		end
	end
	if attach.memberlist and obj[attach.memberlist] and type(obj[attach.memberlist]) == "table" then
		table.remove_entry(obj[attach.memberlist], list)
	end
end

-- local functions used in the class methods
local AutoAttachObjects, RemoveObjMembers = AutoAttachObjects, RemoveObjMembers

function AutoAttachObject:Init()
	if self.auto_attach_at_init then
		AutoAttachObjects(self, "init")
	end
end

function AutoAttachObject:__fromluacode(props, arr, handle, map_slot)
	handle = HandleSetMapSlot(handle, map_slot)
	local obj = ResolveHandle(handle)
	
	if obj and obj[true] then
		StoreErrorSource(obj, "Duplicate handle", handle)
		assert(false, string.format("Duplicate handle %d: new '%s', prev '%s'", handle, self.class, obj.class))
		obj = nil
	end
	
	local idx = table.find(props, "AllAttachedLightsToDetailLevel")
	local attached_lights_detail = idx and props[idx + 1]
	if attached_lights_detail then
		obj.AllAttachedLightsToDetailLevel = attached_lights_detail
	end

	local idx = table.find(props, "LowerLOD")
	
	if idx ~= nil then
		obj.is_forced_lod_min = props[idx + 1]
	else
		idx = table.find(props, "ForcedLODState")
		obj.is_forced_lod_min = idx and (props[idx + 1] == "Minimum")
	end
	
	obj = self:new(obj, map_slot)
	SetObjPropertyList(obj, props)
	SetArray(obj, arr)
	obj.is_forced_lod_min = nil
	
	return obj
end

AutoAttachObject.ShouldAttach = return_true
AutoResolveMethods.ShouldAttach = "and"

function AutoAttachObject:OnAttachCreated(attach, spot)
end

function AutoAttachObject:MarkAttachEntities(entities)
	if not IsValid(self) then return entities end
	
	entities = entities or {}
	
	self:__MarkEntities(entities)
	
	local cur_mode = self.auto_attach_mode
	local modes = self:GetAttachModeSet()
	for _, mode in ipairs(modes) do
		self:SetAutoAttachMode(mode)
		self:__MarkEntities(entities)
	end
	self:SetAutoAttachMode(cur_mode)
	
	return entities
end

function SetObjMembers(obj, attach, list)
	if attach.member then
		local name = attach.member
		if #list == 0 then
			if not rawget(obj, name) then
				obj[name] = false -- initialize on init
			end
		else
			assert(#list == 1 and not rawget(obj, name), 'Duplicate member "'..name..'" in the auto-attaches of class "'..obj.class..'"')
			obj[name] = list[1]
		end
	end
	if attach.memberlist then
		local name = attach.memberlist
		if not rawget(obj, name) or not type(obj[name]) == "table" or not IsValid(obj[name][1]) then
			obj[name] = {}
		end
		if #list > 0 then
			obj[name][#obj[name] + 1] = list
		end
	end
end

local IsKindOf = IsKindOf
local shapeshifter_class_whitelist = { "Light", "AutoAttachSIModulator", "ParSystem" } -- classes that are alowed to be instantiated even in shapeshifters
local function IsObjectClassAllowedInShapeshifter(class_to_spawn)
	for _, class_name in ipairs(shapeshifter_class_whitelist) do
		if IsKindOf(class_to_spawn, class_name) then
			return true
		end
	end
	return false
end

local gofDetailClassMask = const.gofDetailClassMask

function PlaceCheck(obj, attach, class, context)
	if not g_Classes[class] or not obj:ShouldAttach(attach) then
		return false
	end
	
	-- placement cursor check
	if context == "placementcursor" then
		if not attach.show_at_placement and not attach.placement_only then
			return false
		end
	elseif attach.placement_only then
		return false
	end
	if attach.required_state and IsKindOf(obj, "AutoAttachObject") and attach.required_state ~= obj.auto_attach_mode then
		return false
	end
	
	-- condition check
	local condition = attach.condition
	if condition then
		assert(type(condition) == "function" or type(condition) == "string")
		if type(condition) == "function" then
			if not condition(obj, attach) then
				return false
			end
		else
			if obj:HasMember(condition) and not obj[condition] then
				return false
			end
		end
	end
	
	local detail_class = s_AutoAttachedLightDetailsBaseObject and
		IsKindOf(g_Classes[class], "Light") and
		s_AutoAttachedLightDetailsBaseObject.AllAttachedLightsToDetailLevel		
	detail_class = detail_class or (attach.DetailClass ~= "Default" and attach.DetailClass)
	if not detail_class then
		-- try to extract from the class
		local detail_mask = GetClassGameFlags(class, gofDetailClassMask)
		local detail_from_class = GetDetailClassMaskName(detail_mask)
		detail_class = detail_from_class ~= "Default" and detail_from_class
	end
	local forced_lod_min = rawget(obj, "is_forced_lod_min") or obj:GetForcedLODMin()
	if forced_lod_min and detail_class ~= "Essential" then
		return false
	end
	
	return true, detail_class
end

local surf_flags = const.efCollision | const.efApplyToGrids | const.efWalkable

function PlaceAtSpot(obj, spot_idx, class, context, lua_obj)
	local o
	if g_Classes[class] then
		if context == "placementcursor" then
			if g_Classes[class]:IsKindOfClasses("TerrainDecal", "BakedTerrainDecal") then
				o = PlaceObject("PlacementCursorAttachmentTerrainDecal", lua_obj, obj, const.cofComponentAttach)
			else
				o = PlaceObject("PlacementCursorAttachment", lua_obj, obj, const.cofComponentAttach)
			end
			o:ChangeClass(class)
			AutoAttachObjects(o, "placementcursor")
		elseif context == "shapeshifter" and not IsObjectClassAllowedInShapeshifter(g_Classes[class]) then
			o = PlaceObject("ShapeshifterAutoAttach", lua_obj, obj, const.cofComponentAttach)
			if IsValidEntity(class) then
				o:ChangeEntity(class)
			end
		else
			o = PlaceObject(class, lua_obj, obj, const.cofComponentAttach)
		end
	else
		print("once", 'AutoAttach: unknown class/particle "' .. class .. '" for [object "' .. obj.class .. '", spot_idx "' .. obj:GetSpotName(spot_idx) .. '"]')
	end
	if not o then
		return
	end
	
	-- propagate the flags that prevent passability from being placed for the placement cursor temp visual
	if obj:GetEnumFlags(surf_flags) == 0 then
		o:ClearEnumFlags(surf_flags)
	end
	
	local err = obj:Attach(o, spot_idx)
	if err then
		print("once", "Error attaching", o.class, "to", obj.class, ":", err)
		return
	end
	o:SetGameFlags(const.gofAutoAttach)
	if not IsKindOf(obj, "Shapeshifter") then
		obj:OnAttachCreated(o, spot_idx)
	end
	if IsKindOf(o, "AutoAttachCallback") then
		o:OnAttachToParent(obj, spot_idx)
	end

	return o
end

if FirstLoad then
	Attaches = {}  -- global table that keeps the inherited auto_attaches
end

function AutoAttachObjectsToPlacementCursor(obj)
	AutoAttachObjects(obj, "placementcursor")
end

function AutoAttachShapeshifterObjects(obj)
	AutoAttachObjects(obj, "shapeshifter")
end

function GetEntityAutoAttachTable(entity, auto_attach)
	auto_attach = auto_attach or false
	
	local states = GetStates(entity)
	for _, state in ipairs(states) do
		local spbeg, spend = GetAllSpots(entity, state)
		for spot = spbeg, spend do
			local str = GetSpotAnnotation(entity, spot)
			if str and #str > 0 then
				local item
				for w in string.gmatch(str,"%s*(.[^,.]+)[,. ]?") do
					local lw = string.lower(w)
					if not item then
						-- auto attach description
						if lw ~= "att" and lw ~= "autoattach" then
							break
						end
						item = {}
						item.spot_idx = spot
					elseif lw == "show at placement" or lw == "show_at_placement" or lw == "show" then -- show at placement
						item.show_at_placement = true
					elseif lw == "placement only" or lw == "placement_only" then -- placement only
						item.placement_only = true
					elseif lw == "mirrored" or lw == "mirror" then
						item.mirrored = true
					elseif not item[2] then
						item[2] = w
						if not g_Classes[w] then
							print("once", "Invalid autoattach", w, "for entity", entity)
						end
					end
				end
				if item then
					auto_attach = auto_attach or {}
					auto_attach[state] = auto_attach[state] or {}
					table.insert(auto_attach[state], item)
				end
			end
		end
	end
	
	return auto_attach
end

local function IsAutoAttachObject(entity)
	local entity_data = EntityData and EntityData[entity] and EntityData[entity].entity
	local classes = entity_data and entity_data.class_parent and entity_data.class_parent or ""
	for class in string.gmatch(classes, "[^%s,]+%s*") do
		if IsKindOf(g_Classes[class], "AutoAttachObject") then
			return true
		end
	end
end

local function TransferMatchingIdleAttachesToAllState(auto_attach, states)
	local idle_attaches = auto_attach["idle"]
	if not idle_attaches then return end
	
	local attach_modes
	for _, attach in ipairs(idle_attaches) do
		if attach.required_state then
			attach_modes = true
			break
		end
	end
	if not attach_modes then return end
	
	for _, state in ipairs(states) do
		auto_attach[state] = auto_attach[state] or {}
		table.iappend(auto_attach[state], idle_attaches)
	end
end

-- build autoattach table
local function RebuildAutoattach(entity_or_entities)
	if not config.LoadAutoAttachData then return end
	
	local entities = (type(entity_or_entities) == "string") and {entity_or_entities} or entity_or_entities
	local ae = entities or table.keys(GetAllEntities())
	table.sort(ae)
	for _, entity in ipairs(ae) do
		local auto_attach = IsAutoAttachObject(entity) and GetEntityAutoAttachTable(entity)
		auto_attach = GetEntityAutoAttachTableFromPresets(entity, auto_attach)
		if auto_attach then
			local states = GetStates(entity)
			table.remove_value(states, "idle")
			if #states > 0 then
				-- transfer auto attaches to all states since AutoAttachEditor can define only in "idle" state
				TransferMatchingIdleAttachesToAllState(auto_attach, states)
			end
			Attaches[entity] = auto_attach
		else
			Attaches[entity] = nil
		end
	end
end

OnMsg.EntitiesLoaded = RebuildAutoattach

function OnMsg.PresetSave(name)
	local class = g_Classes[name]
	if IsKindOf(class, "AutoAttachPreset") then
		RebuildAutoattach()
	end
end

---------------------- AutoAttach editor ----------------------

local function FindArtSpecById(id)
	local spec = EntitySpecPresets[id]
	if not spec then
		local idx = string.find(id, "_[0-9]+$")
		if idx then
			spec = EntitySpecPresets[string.sub(id, 0, idx - 1)]
		end
	end
	return spec
end

local function GenerateMissingEntities()
	local all_entities = GetAllEntities()
	local to_create = {}
	for entity in pairs(all_entities) do
		local spec = FindArtSpecById(entity)
		if spec and not AutoAttachPresets[entity] and string.find(spec.class_parent, "AutoAttachObject", 1, true) then
			table.insert(to_create, entity)
		end
	end
	
	if #to_create > 0 then
		for _, entity in ipairs(to_create) do
			local preset = AutoAttachPreset:new({id = entity})
			preset:Register()
			preset:UpdateSpotData()
			Sleep(1)
		end
		
		AutoAttachPreset:SortPresets()
		ObjModified(Presets.AutoAttachPreset)
	end
end

function GetEntitySpots(entity)
	if not IsValidEntity(entity) then return {} end
	local states = GetStates(entity)
	local idle = table.find(states, "idle")
	if not idle then
		print("WARNING: No idle state for", entity, "cannot fetch spots.")
		return {}
	end
	
	local spots = {}
	local spbeg, spend = GetAllSpots(entity, "idle")
	for spot = spbeg, spend do
		local str = GetSpotName(entity, spot) 
		spots[str] = spots[str] or {}
		table.insert(spots[str], spot)
	end
	return spots
end

function GetEntityAutoAttachTableFromPresets(entity, attach_table)
	local preset = AutoAttachPresets[entity]
	if not preset then return attach_table end
	
	local spots
	for _, spot in ipairs(preset) do
		for _, rule in ipairs(spot) do
			attach_table = rule:FillAutoAttachTable(attach_table, entity, preset)
		end
	end
	return attach_table
end

DefineClass.AutoAttachRuleBase = {
	__parents = { "PropertyObject" },
	properties = {
		{ category = "Rule", id = "hide_individual_spots", name = "Hide individual spots", editor = "bool",
		  default = true, no_edit = function(self) return self.parent and not self.parent.spot_range end, sort_order = 100,
		},
	},
	parent = false,
}

function AutoAttachRuleBase:FillAutoAttachTable(attach_table, entity, preset)
	return attach_table
end

function AutoAttachRuleBase:IsActive()
	return false
end

function AutoAttachRuleBase:OnEditorNew(parent, ged, is_paste)
	self.parent = parent
end

function AutoAttachRuleBase:OnAfterEditorNew()
	self:UpdateParentPresetSpotData(false)
end

function AutoAttachRuleBase:OnEditorDelete()
	self:UpdateParentPresetSpotData(false)
end

function AutoAttachRuleBase:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "hide_individual_spots" then
		self:UpdateParentPresetSpotData()
	end
end

function AutoAttachRuleBase:UpdateParentPresetSpotData(notify)
	local preset = self.parent and self.parent.parent
	if preset then
		preset:UpdateSpotData()
		if notify ~= false then ObjModified(preset) end
	end
end

local function GetSpotsCombo(entity_name)
	local t = {}
	local spots = GetEntitySpots(entity_name)
	for spot_name, indices in sorted_pairs(spots) do
		for i = 1, #indices do
			table.insert(t, spot_name .. " " .. i)
		end
	end
	return t
end


DefineClass.AutoAttachRuleInherit = {
	__parents = { "AutoAttachRuleBase" },
	properties = {
		category = "Rule",
		{ id = "parent_entity", name = "Parent entity", editor = "class", base_class = "AutoAttachObject", default = "", },
		{ id = "spot", name = "Spot", editor = "combo", items = function(obj) return GetSpotsCombo(obj:GetParentEntity()) end, default = "", },
	},
}

function AutoAttachRuleInherit:GetParentEntity()
	return self.parent_entity
end

function AutoAttachRuleInherit:GetSpotAndIdx()
	local spot = self.spot
	local break_idx = string.find(spot, "%d+$")
	if not break_idx then return end
	local spot_name = string.sub(spot, 1, break_idx - 2)
	local spot_idx = tonumber(string.sub(spot, break_idx))
	if spot_name and spot_idx then
		return spot_name, spot_idx
	end
end

function AutoAttachRuleInherit:GetEditorView()
	local str = string.format("Inherit %s from %s", self.spot or "[SPOT]", self:GetParentEntity() or "[ENTITY]")
	if not self:FindInheritedSpot() then
		str = "<color 168 168 168>" .. str .. "</color>"
	end
	return str
end

function AutoAttachRuleInherit:FindInheritedSpot()
	local entity = self:GetParentEntity()
	local parent_preset = AutoAttachPresets[entity]
	if not parent_preset then return end
	local spot_name, spot_idx = self:GetSpotAndIdx()
	if not spot_name or not spot_idx then return end
	local aapost_obj = parent_preset:GetSpot(spot_name, spot_idx)
	if not aapost_obj then return end
	return aapost_obj, entity, parent_preset
end

function AutoAttachRuleInherit:FillAutoAttachTable(attach_table, entity, preset)
	local spot, parent_entity, parent_preset = self:FindInheritedSpot()
	if not spot then return attach_table end

	for _, rule in ipairs(spot) do
		attach_table = rule:FillAutoAttachTable(attach_table, parent_entity, parent_preset, self.parent)
	end
	return attach_table
end

function AutoAttachRuleInherit:IsActive()
	local spot, _, _ = self:FindInheritedSpot()
	return not not spot
end


----- AutoAttachObjectClassAndPropValues (handles editing of attach properties with autoattach_prop = true)

DefineClass.AutoAttachObjectClassAndPropValues = {
	__parents = { "PropertyObject" },
	properties = {
		category = "Rule",
		{ id = "attach_class", name = "Object class", editor = "class", base_class = "CObject", default = "", },
		{ id = "quick_modes", default = false, no_save = true, editor = "buttons", buttons = {
			{name = "ParSystem", func = "QuickSetToParSystem"},
		}},
		{ id = "inherited_values", no_edit = true, editor = "prop_table", default = false, },
	}
}

function AutoAttachObjectClassAndPropValues:QuickSetToParSystem()
	self.attach_class = "ParSystem"
	ObjModified(self)
end

function AutoAttachObjectClassAndPropValues:GetCleanInheritedPropertyValues()
	local inherited_values = self.inherited_values
	if not inherited_values then
		return false
	end
	local inherited_props = self:GetInheritedProps()
	if not inherited_props or #inherited_props == 0 then
		return false
	end
	local clean_value_list = {}
	for _, prop in ipairs(inherited_props) do
		local value = inherited_values[prop.id]
		if value ~= nil then
			clean_value_list[prop.id] = value
		end
	end
	return clean_value_list
end

function AutoAttachObjectClassAndPropValues:GetInheritedProps()
	local properties = {}
	local class_obj = g_Classes[self.attach_class]
	if not class_obj then
		return properties
	end
	
	local orig_properties = PropertyObject.GetProperties(self)
	for _, prop in ipairs(class_obj:GetProperties()) do
		if prop.autoattach_prop then
			assert(not table.find(orig_properties, "id", prop.id),
				string.format("Property %s conflict between AutoAttachRule and %s", prop.id, self.attach_class))
			prop = table.copy(prop)
			prop.dont_save = true
			table.insert(properties, prop)
		end
	end
	return properties
end

function AutoAttachObjectClassAndPropValues:GetProperties()
	local properties = PropertyObject.GetProperties(self)
	if g_Classes[self.attach_class] then
		properties = table.imerge(properties, self:GetInheritedProps())
	end
	return properties
end

function AutoAttachObjectClassAndPropValues:SetProperty(id, value)
	if table.find(self:GetInheritedProps(), "id", id) then
		self.inherited_values = self.inherited_values or {}
		self.inherited_values[id] = value
		return
	end
	PropertyObject.SetProperty(self, id, value)
end

function AutoAttachObjectClassAndPropValues:GetProperty(id)
	if self.inherited_values and self.inherited_values[id] ~= nil then
		return self.inherited_values[id]
	end
	return PropertyObject.GetProperty(self, id)
end

function AutoAttachObjectClassAndPropValues:GetMaxColorizationMaterials()
	if IsKindOf(_G[self.attach_class], "WaterObj") then return 3 end
	return self.attach_class ~= "" and IsValidEntity(self.attach_class) and ColorizationMaterialsCount(self.attach_class) or 0
end

function AutoAttachObjectClassAndPropValues:ColorizationReadOnlyReason()
	return false
end

function AutoAttachObjectClassAndPropValues:ColorizationPropsNoEdit(i)
	return self:GetMaxColorizationMaterials() < i
end


----- AutoAttachRuleObjectsBase

DefineClass.AutoAttachRuleObjectsBase = {
	__parents = { "AutoAttachRuleBase" },
	properties = {
		category = "Rule",
		{ category = "From Art", id = "spot_offset", name = "Spot Offset", editor = "point", default = point(0, 0, 0), read_only = true, dont_save = true},
		{ category = "From Art", id = "spot_axis" , name = "Spot Axis", editor = "point", default = point(0, 0, 0), read_only = true, dont_save = true},
		{ category = "From Art", id = "spot_angle", name = "Spot Angle", editor = "number", default = 0, scale = "deg", read_only = true, dont_save = true},
		{ category = "From Art", id = "spot_scale", name = "Spot Scale", editor = "number", default = 100, scale = "percent", read_only = true, dont_save = true},
		{ id = "offset", name = "Offset", editor = "point", default = point30, },
		{ id = "axis" , name = "Axis", editor = "point", default = point30, },
		{ id = "angle", name = "Angle", editor = "number", default = 0, scale = "deg" },
		{ id = "scale", name = "Scale", editor = "number", default = 100, scale = "percent" },
		{ id = "member", name = "Member", help = "The name of the property of the parent object that should be pointing to the attach object.", editor = "text", default = "", },
		{ id = "required_state", name = "Attach state", help = "Conditional attachment", default = "", editor = "combo", items = function(obj)
			return obj and obj.parent and obj.parent.parent and obj.parent.parent:GuessPossibleAutoattachStates() or {}
		end, },
		{ id = "GameStatesFilter", name = "Game state", editor = "set", default = set(), three_state = true, items = function() return GetGameStateFilter() end },
		{ id = "DetailClass", name = "Detail class override", editor = "dropdownlist",
			items = {"From Entity", "Essential", "Optional", "Eye Candy"}, default = "From Entity",
		},
	},
	parent = false,
}

function AutoAttachRuleObjectsBase:IsActive()
	return self.attach_class ~= ""
end

function AutoAttachRuleObjectsBase:ResolveConditionFunc()
	local gamestates_filters = self.GameStatesFilter
	if not gamestates_filters or not next(gamestates_filters) then 
		return false
	end
	
	return function(obj, attach)
		if gamestates_filters then
			for key, value in pairs(gamestates_filters) do
				if value then
					if not GameState[key] then return false end
				else
					if GameState[key] then return false end
				end
			end
		end
		return true
	end
end

function AutoAttachRuleObjectsBase:FillAutoAttachTable(attach_table, entity, preset, spot, attach_classes, spot_range)
	if self.attach_class == "" and not attach_classes then
		return attach_table
	end
	
	spot = spot or self.parent
	attach_table = attach_table or {}
	
	local attach_table_idle = attach_table["idle"] or {}
	attach_table["idle"] = attach_table_idle

	local default_offset = self:GetDefaultPropertyValue("offset")
	local default_axis = self:GetDefaultPropertyValue("axis")
	local default_angle = self:GetDefaultPropertyValue("angle")
	local default_scale = self:GetDefaultPropertyValue("scale")
	
	local istart, iend = GetSpotRange(spot.parent.id, "idle", spot.name)
	if istart < 0 then
		GameTestsErrorf("once", "Warning: Could not find '%s' spot range for '%s'", spot.name, entity)
	else
		table.insert(attach_table_idle, {
			spot_name = spot.name,
			spot_idx = (not attach_classes) and (istart + spot.idx - 1),
			spot_range = spot_range or spot.spot_range,
			[2] = attach_classes or self.attach_class,
			offset = self.offset ~= default_offset and self.offset,
			axis = self.axis ~= default_axis and self.axis,
			angle = self.angle ~= default_angle and self.angle,
			scale = self.scale ~= default_scale and self.scale,
			member = self.member ~= "" and self.member,
			required_state = self.required_state ~= "" and self.required_state or false,
			condition = self:ResolveConditionFunc() or false, 
			DetailClass = self.DetailClass ~= "Default" and self.DetailClass,
			inherited_properties = self:GetCleanInheritedPropertyValues(),
			auto_attach_spot = spot,
		})
	end
	
	return attach_table
end

function AutoAttachRuleObjectsBase:GetEditorView()
	local str
	if self.attach_class == "ParSystem" then
		str = "Particles <color 198 25 198>" .. (self.inherited_values and self.inherited_values["ParticlesName"] or "?") .. "</color>"
	else
		str = "Attach <color 75 105 198>" .. (self.attach_class or "?") .. "</color>"
	end
	if self.DetailClass ~= AutoAttachRuleObjectsBase.DetailClass then
		str = str .. " (" .. self.DetailClass .. ")"
	end
	if self.required_state ~= "" then
		str = str .. " : <color 20 120 20>" .. self.required_state .. "</color>"
	end
	if self.attach_class == "" then
		str = "<color 168 168 168>" .. str .. "</color>"
	end
	return str
end

function AutoAttachRuleObjectsBase:GetCleanInheritedPropertyValues()
end

function AutoAttachRuleObjectsBase:OnEditorSetProperty(prop_id, old_value, ged)
	local id = self.parent.parent.id
	RebuildAutoattach(id)
	ged:ResolveObj("SelectedPreset"):RecreateDemoObject(ged)
	local class = rawget(_G, id)
	if class and not class:IsKindOf("AutoAttachObject") then
		return false
	end
	CurrentMap:MapForEach("map", id, function(obj)
		obj:SetAutoAttachMode(obj:GetAutoAttachMode())
	end)
end

local function GetAutoAttachPresetDemoObject(preset)
	for ged, demo_obj in pairs(GedAutoAttachDemos) do
		for _, group in ipairs(ged.bound_objects["root"]) do
			if table.find(group, preset) then
				return demo_obj, ged
			end
		end
	end
end

local function GetRuleSpotLoc(rule)
	local auto_attach_spot = rule.parent
	local preset = auto_attach_spot.parent
	local demo_obj = GetAutoAttachPresetDemoObject(preset)
	if demo_obj then
		local entity = preset.id
		local spot_name = auto_attach_spot.name
		local spot_idx = auto_attach_spot.idx
		local spot_start = demo_obj:GetSpotBeginIndex(spot_name)

		return demo_obj:GetSpotLoc(spot_start)
	end
end

function AutoAttachRuleObjectsBase:Getspot_offset()
	return GetRuleSpotLoc(self)
end

function AutoAttachRuleObjectsBase:Getspot_axis()
	local _, _, axis = GetRuleSpotLoc(self)
	
	return axis
end

function AutoAttachRuleObjectsBase:Getspot_angle()
	local _, angle = GetRuleSpotLoc(self)
	
	return angle
end

function AutoAttachRuleObjectsBase:Getspot_scale()
	local _, _, _, scale = GetRuleSpotLoc(self)
	
	return scale
end

----- AutoAttachRule ("default" rule for attaching a specific object to spot/spots)

DefineClass.AutoAttachRule = {
	__parents = { "AutoAttachObjectClassAndPropValues", "AutoAttachRuleObjectsBase" },
}

AutoAttachRule.GetCleanInheritedPropertyValues = AutoAttachObjectClassAndPropValues.GetCleanInheritedPropertyValues


----- AutoAttachRuleRandomize (rule for randomly attaching object into the spots of a given name)

DefineClass.AutoAttachPresetWeight = {
	__parents = { "AutoAttachObjectClassAndPropValues" },
	properties = {
		{ category = "Rule", id = "Weight", name = "Weight", editor = "number", default = 10, },
	},
	
	EditorView = Untranslated("<attach_class>: <Weight>")
}

DefineClass.AutoAttachRuleRandomize = {
	__parents = { "AutoAttachRuleObjectsBase" },
	
	properties = {
		{ id = "Percentage", category = "Randomize", name = "Percentage", editor = "bool", default = true,
			help = "If true, choose a random percentage of the spots; otherwise directly choose a random number of spots."
		},
		{ id = "RandomRange", category = "Randomize", name = "Random range", editor = "range", slider = true,
			default = function(rule)
				if rule.Percentage then
					return range(25, 75)
				end
				local count = rule:GetSpotsCount()
				return range(count / 4, 3 * count / 4)
			end,
			min = 1,
			max = function(rule)
				return rule.Percentage and 100 or rule:GetSpotsCount()
			end,
		},
		{ id = "EntityTag", category = "Randomize", name = "Entity tag", editor = "choice", default = false,
			help = "Add all the entities with this tag as randomized attaches with equal weights that total 1000.",
			items = PresetTagsCombo("EntitySpec"),
		},
		{ id = "EntityWeightedList", category = "Randomize", name = "Entity list", editor = "nested_list", default = false,
			help = "Allows adding specific entities/classes to attach with custom weights, and their autoattach properties (e.g. color palette) can be customized.",
			base_class = "AutoAttachPresetWeight",
		},
	},
}

function AutoAttachRuleRandomize:GetEditorView()
	local str = AutoAttachRuleObjectsBase.GetEditorView(self)
	if self.EntityTag then
		str = str .. " [Entity Tag: " .. self.EntityTag .. "]"
	end
	if #self.EntityWeightedList > 0 then
		str = str .. " [Entities: " .. (self.EntityWeightedList[1].attach_class or "") .. (#self.EntityWeightedList > 1 and ", ...]" or "]")
	end
	return str
end

function AutoAttachRuleRandomize:IsActive()
	if (#self.EntityWeightedList > 0) or (self.EntityTag and #PresetsWithTagCombo("EntitySpec", self.EntityTag)() > 0) then
		return true
	end
	return AutoAttachRuleObjectsBase.IsActive(self)
end

function AutoAttachRuleRandomize:GetSpotsCount()
	local entity = self.parent.parent.id
	local spot = self.parent.name	
	local first, last = GetSpotRange(entity, "idle", spot)
	return last - first + 1
end

function AutoAttachRuleRandomize:ToAbsoluteRange(stored_as_percentage)
	stored_as_percentage = stored_as_percentage or self.Percentage
	if stored_as_percentage then
		local max = self:GetSpotsCount()
		local rnd_range = self.RandomRange
		return range(Max(max * rnd_range.from / 100, 1), Max(max * rnd_range.to / 100, 1))
	end
	return self.RandomRange
end

function AutoAttachRuleRandomize:OnEditorSetProperty(prop_id, ...)
	if prop_id == "Percentage" then
		if self.Percentage then
			local max = self:GetSpotsCount()
			if max == 1 then
				local prop_meta = table.find_value(self.properties, "id", "RandomRange")
				self.RandomRange = prop_meta.default(self)
			else
				self.RandomRange.from = (self.RandomRange.from == max) and 100 or Max(100 * self.RandomRange.from / max, 1)
				self.RandomRange.to = (self.RandomRange.to == max) and 100 or Max(100 * self.RandomRange.to / max, 1)
			end
		else
			self.RandomRange = self:ToAbsoluteRange("store as percentage")
		end
	end
end

function AutoAttachRuleRandomize:GenerateAttachesWeightedTable()
	local ret, class_to_entry = {}, {}

	-- include all entities with the specified EntityTag, with a total weight of 1000 first
	local entity_specs = GetPresetsWithTag("EntitySpec", self.EntityTag)
	local total_weight, total_count = 0, #entity_specs
	for idx, entity_spec in ipairs(entity_specs) do
		local class = entity_spec.id
		local last_total_weight = total_weight
		total_weight = MulDivRound(1000, idx, total_count)
		table.insert(ret, { attach_class = class, Weight = total_weight - last_total_weight })
		class_to_entry[class] = ret[#ret]
	end
	
	-- add/override specific classes with entries in EntityWeightedList
	for _, item in ipairs(self.EntityWeightedList) do
		local entry = class_to_entry[item.attach_class]
		if entry then
			entry.Weight = item.Weight
			entry.inherited_values = item.inherited_values
		else
			table.insert(ret, item)
		end
	end
	return ret
end

function AutoAttachRuleRandomize:FillAutoAttachTable(attach_table, entity, preset, spot)
	return AutoAttachRuleObjectsBase.FillAutoAttachTable(self, attach_table, entity, preset, spot,
		self:GenerateAttachesWeightedTable(), self:ToAbsoluteRange())
end


----- AutoAttachSpot

DefineClass.AutoAttachSpot = {
	__parents = { "PropertyObject", "Container" },
	
	properties = {
		{ id = "name", name = "Spot name", editor = "text", default = "", read_only = true },
		{ id = "idx", name = "Number", editor = "number", default = -1, read_only = true, },
		{ id = "original_index", name = "Original index", editor = "number", default = -1, read_only = true, },
		{ id = "spot_range", name = "Spot range", editor = "number", default = false, read_only = true, },
	},
	
	annotated_autoattach = false,
	parent = false,
	ContainerClass = "AutoAttachRuleBase",
}

function AutoAttachSpot:IsValidSubItem(item_or_class)
	local class = type(item_or_class) == "string" and _G[item_or_class] or item_or_class
	local randomize_rule = IsKindOf(class, "AutoAttachRuleRandomize")
	if randomize_rule then
		return self.spot_range
	end
	return true
end

function AutoAttachSpot:GetEditorView()
	if self.spot_range then
		return Untranslated("<underline><name> (all spots)")
	else
		return Untranslated("<name> <idx><opt(u(attach_class), ' - <color 32 192 32>')> <AnnotatedAutoattachMsg>")
	end
end

function AutoAttachSpot:HasSomethingAttached()
	if #self == 0 then return false end
	for _, rule in ipairs(self) do
		if rule:IsActive() then
			return true
		end
	end
	return false
end

function AutoAttachSpot:AnnotatedAutoattachMsg()
	if not self.annotated_autoattach then return "" end
	return "<color 158 22 22>" .. self.annotated_autoattach
end

function CommonlyUsedAttachItems()
	local ret = {}
	ForEachPreset("AutoAttachPreset", function(preset)
		for _, rule in ipairs(preset) do
			for _, subrule in ipairs(rule) do
				local class = rawget(subrule, "attach_class")
				if class and class ~= "" then
					ret[class] = (ret[class] or 0) + 1
				end
			end
		end
	end)
	for class, count in pairs(ret) do
		if count == 1 then
			ret[class] = nil
		end
	end
	return table.keys2(ret, "sorted")
end

DefineClass.AutoAttachPresetFilter = {
	__parents = { "GedFilter" },
	properties = {
		{ id = "NonEmpty", name = "Only show non-empty entries", default = false, editor = "bool" },
		{ id = "HasAttach", name = "Has attach of class", default = false, editor = "combo", items = CommonlyUsedAttachItems },
		{ id = "_", editor = "buttons", default = false, buttons = { { name = "Add new AutoAttach entity", func = "AddEntity" } } },
	},
}

function AutoAttachPresetFilter:FilterObject(obj)
	if self.NonEmpty and obj:IsEmpty() then
		return false
	end
	
	local class = self.HasAttach
	if class then
		for _, rule in ipairs(obj) do
			for _, subrule in ipairs(rule) do
				if subrule:IsKindOf("AutoAttachRule") and subrule.attach_class == class then
					return true
				end
			end
		end
		return false
	end
	
	return true
end

function AutoAttachPresetFilter:AddEntity(root, prop_id, ged)
	local entities = {}
	ForEachPreset("EntitySpec", function(preset)
		if not string.find(preset.class_parent, "AutoAttachObject", 1, true) and not preset.id:starts_with("#") then
			entities[#entities + 1] = preset.id
		end
	end)

	local entity = ged:WaitListChoice(entities, "Choose entity to add:")
	if not entity then
		return
	end

	local spec = EntitySpecPresets[entity]
	if spec.class_parent == "" then
		spec.class_parent = "AutoAttachObject"
	else
		spec.class_parent = spec.class_parent .. ",AutoAttachObject"
	end

	GedSetUiStatus("add_autoattach_entity", "Saving ArtSpec...")
	EntitySpec:SaveAll()
	self.NonEmpty = false
	self.HasAttach = false
	GenerateMissingEntities()
	ged:SetSelection("root", { 1, table.find(Presets.AutoAttachPreset.Default, "id", entity) })
	GedSetUiStatus("add_autoattach_entity")

	ged:ShowMessage(Untranslated("Attention!"), Untranslated("You need to commit both the assets and the project folder!"))
end

DefineClass.AutoAttachPreset = {
	__parents = { "Preset" },
	
	properties = {
		{ id = "Id", read_only = true, },
		{ id = "SaveIn", read_only = true, },
		{ id = "help", editor = "buttons", buttons = {{name = "Go to ArtSpec", func = "GotoArtSpec"}}, default = false,},
	},
	
	GlobalMap = "AutoAttachPresets",
	ContainerClass = "AutoAttachSpot",
	GedEditor = "GedAutoAttachEditor",
	EditorMenubar = "Editors.Art",
	EditorMenubarName = "AutoAttach Editor",
	EditorIcon = "CommonAssets/UI/Icons/attach attachment paperclip.png",
	FilterClass = "AutoAttachPresetFilter",
	
	EditorCustomActions = {
		{
			Name = "Hide unused spots",
			Toolbar = "middle_panel_bottom",
			FuncName = "ToggleUnusedSpots",
			Rollover = 'Hides all spots that are not used in any auto-attach rule for any object.',
		},
	},
	
	EnableReloading = false,
}

function AutoAttachPreset:GuessPossibleAutoattachStates()
	return GetEntityAutoAttachModes(nil, self.id)
end

function AutoAttachPreset:EditorContext()
	local context = Preset.EditorContext(self)
	context.Classes = {}
	context.ContainerTree = true
	return context
end

function AutoAttachPreset:EditorItemsMenu()
	return {}
end

function AutoAttachPreset:GotoArtSpec(root)
	local editor = OpenPresetEditor("EntitySpec")
	local spec = self:GetEntitySpec()
	local root = editor:ResolveObj("root")
	local group_idx = table.find(root, root[spec.group])
	local idx = table.find(root[spec.group], spec)
	editor:SetSelection("root", {group_idx, idx})
end

function AutoAttachPreset:PostLoad()
	for idx, item in ipairs(self) do
		item.parent = self
		for _, subitem in ipairs(item) do
			subitem.parent = item
		end
	end
end

function AutoAttachPreset:GenerateCode(code)
	self:UpdateSpotData() -- to read save_in
	
	-- drop redundant/unneeded data
	local has_something_attached = false
	for i = #self, 1, -1 do
		local spot = self[i]
		if not spot:HasSomethingAttached() then
			table.remove(self, i)
		else
			spot.original_index = nil
			spot.annotated_autoattach = nil
			has_something_attached = true
			if not spot[#spot]:IsActive() then
				table.remove(spot, #spot)
			end
		end
	end
	if has_something_attached then
		Preset.GenerateCode(self, code)
	end

	self:UpdateSpotData() -- to write original_index and annotated_autoattach back to the structure
end

function AutoAttachPreset:GetSpot(name, idx)
	for i, value in ipairs(self) do
		if value.name == name and ((idx and value.idx == idx) or (not idx and value.spot_range)) then
			return value
		end
	end
end

function AutoAttachPreset:IsEmpty()
	for _, auto_attach_spot in ipairs(self) do
		if auto_attach_spot:HasSomethingAttached() then
			return false
		end
	end
	return true
end

function AutoAttachPreset:FindUnusedSpotNames() -- static
	local all_spots = {}
	for entity in pairs(GetAllEntities()) do
		local spbeg, spend = GetAllSpots(entity, "idle")
		for spot = spbeg, spend do
			all_spots[GetSpotName(entity, spot)] = true
		end
	end
	ForEachPreset("AutoAttachPreset", function(preset)
		for _, auto_attach_spot in ipairs(preset) do
			if auto_attach_spot:HasSomethingAttached() then
				all_spots[auto_attach_spot.name] = nil
			end
		end
	end)
	return all_spots
end

if FirstLoad then
	AutoAttachEditorSpotBlacklist = {}
end

function AutoAttachUpdateUnusedSpots()
	AutoAttachEditorSpotBlacklist = LocalStorage.AutoAttachHideUnusedSpots and AutoAttachPreset:FindUnusedSpotNames() or {}
end

OnMsg.DataLoaded = AutoAttachUpdateUnusedSpots

function AutoAttachPreset:ToggleUnusedSpots(ged)
	LocalStorage.AutoAttachHideUnusedSpots = not LocalStorage.AutoAttachHideUnusedSpots
	SaveLocalStorageDelayed()
	AutoAttachUpdateUnusedSpots()
	
	local selected = ged:ResolveObj("SelectedPreset")
	if selected then
		selected:UpdateSpotData()
		selected:MarkClean()
		ObjModified(selected)
	end
end

function AutoAttachPreset:UpdateSpotData()
	local spec = self:GetEntitySpec()
	if not spec then
		return
	end
	self.save_in = spec:GetSaveIn()
	
	local last_spot_name
	local should_hide
	local function should_delete_individual_spot_rule(name, attach_rule)
		if last_spot_name ~= name then
			should_hide = false
			local all_spots = self:GetSpot(name)
			for _, item in ipairs(all_spots) do
				should_hide = should_hide or item.hide_individual_spots
			end
			last_spot_name = name
		end
		if should_hide and not (attach_rule and attach_rule:HasSomethingAttached()) then
			return true
		end
	end
	
	-- drop additional spots
	local spots = GetEntitySpots(self.id)
	for i = #self, 1, -1 do
		local entry = self[i]
		if AutoAttachEditorSpotBlacklist[entry.name] or
		   entry.idx > (spots[entry.name] and #spots[entry.name] or -1) or
		   (entry.spot_range and not spots[entry.name]) or
		   (not entry.spot_range and should_delete_individual_spot_rule(entry.name, self[i]))
		then
			table.remove(self, i)
		end
	end
	
	for spot_name, indices in pairs(spots) do
		if not AutoAttachEditorSpotBlacklist[spot_name] then
			local all_spots = self:GetSpot(spot_name)
			if not all_spots then
				all_spots = AutoAttachSpot:new({
					name = spot_name,
					spot_range = #indices,
					parent = self,
				})
				table.insert(self, all_spots)
			end
			for idx = 1, #indices do
				local spot = self:GetSpot(spot_name, idx)
				local annotation = GetSpotAnnotation(self.id, indices[idx])
				if spot then
					spot.parent = self
					spot.original_index = indices[idx]
					spot.annotated_autoattach = annotation
				elseif annotation or not should_delete_individual_spot_rule(spot_name) then
					spot = AutoAttachSpot:new({
						name = spot_name,
						idx = idx,
						original_index = indices[idx],
						annotated_autoattach = annotation,
						parent = self,
					})
					table.insert(self, spot)
				end
			end
		end
	end
	
	table.sort(self, function(a, b)
		if a.name < b.name then return true end
		if a.name > b.name then return false end
		if a.idx < b.idx then return true end
		return false
	end)
	
	if next(ParentTableCache) then
		PopulateParentTableCache(self)
	end
end

if FirstLoad then
	GedAutoAttachEditorLockedObject = {}
	GedAutoAttachDemos = {}
end

local function GetAutoAttachDemoObject(auto_attach)
	for ged, demo_obj in pairs(GedAutoAttachDemos) do
		if table.find(demo_obj.auto_attaches, auto_attach) then
			return demo_obj, ged
		end
	end
end

DefineClass.ShapeshifterAutoAttach = {
	__parents = {"Shapeshifter", "EditorCallbackObject"},

	attach_rule = false,
	attach_rule_idx = false,
	attach_spot_idx = false,
	attach_parent = false,
}

function ShapeshifterAutoAttach:GetPresetSpot()
	local auto_attach_spot = self.attach_rule.auto_attach_spot
	if auto_attach_spot then
		local demo_obj = GetAutoAttachDemoObject(self)
		if demo_obj then
			local preset = self.attach_rule.auto_attach_spot.parent
			local spot_idx = table.find(preset, auto_attach_spot)
			local preset_spot = preset[spot_idx]
			if preset_spot.spot_range then
				return preset_spot, {spot_idx, 1}
			else
				return preset_spot, {spot_idx, self.attach_rule_idx}
			end
		end
	end
end

local function GetLocalAxisAngle(origin, axis, angle, world_pos, world_axis, world_angle)
	local offset = world_pos - origin
	local quat_local_inv = -quaternion(axis, angle)
	local quat_world = quaternion(world_axis, world_angle)

	-- Rotate the offset position into the local coordinate system
	local local_pos = quat_local_inv * offset
	-- Rotate the world axis into the local coordinate system
	local local_axis = quat_local_inv * world_axis
	-- Compute the relative rotation quaternion
	local quat_rel = quat_local_inv * quat_world
	-- Extract the local axis and angle from the relative quaternion
	local local_axis, local_angle = quat_rel:Norm():GetAxisAngle()

	return local_pos, local_axis, local_angle
end

function ShapeshifterAutoAttach:GetLocalOffsetAxisAngle()
	local _, ged = GetAutoAttachDemoObject(self)
	if not ged then return end

	local preset_spot, rule_path = self:GetPresetSpot()
	local rule = preset_spot[rule_path[2]]
	local pos, axis, angle = self:GetPos(), self:GetAxis(), self:GetAngle()
	local spot_pos, spot_angle, spot_axis = self.attach_parent:GetSpotLoc(self.attach_spot_idx)
	
	return rule, GetLocalAxisAngle(spot_pos, spot_axis, spot_angle, pos, axis, angle)
end

function ShapeshifterAutoAttach:__DbgDrawSpot(offset)
	self:CreateRealTimeThread(function()
		local spot_pos, spot_angle, spot_axis = self.attach_parent:GetSpotLoc(self.attach_spot_idx)
		local q_spot = quaternion(spot_axis, spot_angle)
		local pos_attach = spot_pos + q_spot * offset
		DbgClear()
		DbgAddVector(spot_pos, pos_attach - spot_pos)
		Sleep(5000)
		DbgClear()
	end)
end

function ShapeshifterAutoAttach:EditorCallbackMove()
	local _, ged = GetAutoAttachDemoObject(self)
	if ged then
		local rule, offset, axis, angle = self:GetLocalOffsetAxisAngle()
		rule.offset = offset
		RebuildAutoattach(self.attach_parent:GetEntity())
		ObjModified(rule)
		self:__DbgDrawSpot(offset)
	end
end

function ShapeshifterAutoAttach:EditorCallbackRotate()
	local _, ged = GetAutoAttachDemoObject(self)
	if ged then
		local rule, offset, axis, angle = self:GetLocalOffsetAxisAngle()
		rule.axis = axis
		rule.angle = angle
		RebuildAutoattach(self.attach_parent:GetEntity())
		ObjModified(rule)
		self:__DbgDrawSpot(offset)
	end
end

function OnMsg.EditorSelectionChanged(objects)
	local ged = FindGedApp("GedAutoAttachEditor")
	if not ged then return end

	for _, obj in ipairs(objects) do
		if IsKindOf(obj, "ShapeshifterAutoAttach") then
			local preset_spot, rule_path = obj:GetPresetSpot()
			if preset_spot then
				ged:SetSelection("SelectedPreset", rule_path)
				return
			end
		end
	end
end

local function GetAutoAttachRuleObjects(ged, rule)
	if not IsKindOf(rule, "AutoAttachRuleBase") then return end

	local demo_obj = GedAutoAttachDemos[ged]
	if not demo_obj then return end

	local attaches
	for _, attach in ipairs(demo_obj.auto_attaches) do
		if table.find(attach.attach_rule.auto_attach_spot, rule) then
			attaches = attaches or {}
			table.insert(attaches, attach)
		end
	end

	return attaches
end

function OnMsg.GedOnEditorSelect(obj, selected, ged, panel_context)
	if ged.app_template == "GedAutoAttachEditor" and IsEditorActive() then
		editor.ChangeSelWithUndoRedo(selected and GetAutoAttachRuleObjects(ged, obj), "don't notify")
	end
end

function OnMsg.GedOnEditorReselect(obj, ged, panel_context)
	if ged.app_template == "GedAutoAttachEditor" and IsEditorActive() then
		editor.ChangeSelWithUndoRedo(GetAutoAttachRuleObjects(ged, obj), "don't notify")
	end
end

DefineClass.AutoAttachPresetDemoObject = {
	__parents = {"Shapeshifter", "AutoAttachObject", "TemperatureVisualizationInvariant"},

	detached_auto_attaches = false,
	auto_attaches = false,
}

AutoAttachPresetDemoObject.ShouldAttach = return_true

function AutoAttachPresetDemoObject:Done(done_map)
	if done_map then return end
	self:DestroyDetachedAutoAttaches()
end

function AutoAttachPresetDemoObject:ChangeEntity(entity)
	self:DestroyDetachedAutoAttaches()
	self:DestroyAutoAttaches()
	self:ClearAttachMembers()
	Shapeshifter.ChangeEntity(self, entity)
	self:DestroyAutoAttaches()
	self:ClearAttachMembers()
	AutoAttachShapeshifterObjects(self)
	if self.detached_auto_attaches then
		self:DetachAutoAttaches()
	end
end

function AutoAttachPresetDemoObject:CreateLightHelpers()
	self:ForEachAttach(function(attach)
		if IsKindOf(attach, "Light") then
			PropertyHelpers_Init(attach)
		end
	end)
end

function AutoAttachPresetDemoObject:AutoAttachObjects()
	AutoAttachShapeshifterObjects(self)
	self:CreateLightHelpers()
end

function AutoAttachPresetDemoObject:DetachAutoAttaches()
	local attaches = self:GetAttaches()
	for _, attach in ipairs(attaches) do
		if IsAutoAttach(attach) then
			attach:Detach()
			self.auto_attaches = self.auto_attaches or {}
			table.insert(self.auto_attaches, attach)
		end
	end
end

function AutoAttachPresetDemoObject:AttachAutoAttaches()
	self:ChangeEntity(self:GetEntity())
end

function AutoAttachPresetDemoObject:DestroyDetachedAutoAttaches()
	for _, attach in ipairs(self.auto_attaches) do
		DoneObject(attach)
	end
	self.auto_attaches = false
end

function AutoAttachPresetDemoObject:OnAutoAttachCreated(attach, rule, rule_idx, spot_idx)
	attach.attach_rule = rule
	attach.attach_rule_idx = rule_idx
	attach.attach_parent = self
	attach.attach_spot_idx = spot_idx
end

function AutoAttachPreset:ViewDemoObject(ged)
	local demo_obj = GedAutoAttachDemos[ged]
	if demo_obj and IsValid(demo_obj) then
		ViewObject(demo_obj)
	end
end

function AutoAttachPreset:GetDetachedAutoAttaches(ged)
	local demo_obj = GedAutoAttachDemos[ged]
	
	return demo_obj and IsValid(demo_obj) and demo_obj.detached_auto_attaches
end

function AutoAttachPreset:RecreateDemoObject(ged)
	if not CurrentMap then
		return
	end
	if ged and ged.context.lock_preset then
		local obj = GedAutoAttachEditorLockedObject[ged]
		obj:DestroyAutoAttaches()
		obj:ClearAttachMembers()
		AutoAttachObjects(GedAutoAttachEditorLockedObject[ged], "init")
		return
	end

	local demo_obj = GedAutoAttachDemos[ged]
	if not demo_obj or not IsValid(demo_obj) then
		demo_obj = PlaceObject("AutoAttachPresetDemoObject", nil, CurrentMap)
		local look_at = GetTerrainGamepadCursor()
		look_at = look_at:SetZ(terrain.GetSurfaceHeight(CurrentMap, look_at))
		demo_obj:SetPos(look_at)
	end
	GedAutoAttachDemos[ged] = demo_obj
	demo_obj:ChangeEntity(self.id)
end

function AutoAttachPreset:SetDetachedAutoAttaches(ged, detached_auto_attaches)
	local demo_obj = GedAutoAttachDemos[ged]
	if demo_obj and IsValid(demo_obj) then
		demo_obj.detached_auto_attaches = detached_auto_attaches
		if detached_auto_attaches then
			editor.ChangeSelWithUndoRedo()
			demo_obj:DetachAutoAttaches()
		else
			demo_obj:AttachAutoAttaches()
		end
	end
end

function OnMsg.GedClosing(ged_id)
	local demo_obj = GedAutoAttachDemos[GedConnections[ged_id]]
	DoneObject(demo_obj)
	GedAutoAttachDemos[GedConnections[ged_id]] = nil
end

function AutoAttachPreset:OnEditorSelect(selected, ged)
	if selected then
		self:UpdateSpotData()
		self:RecreateDemoObject(ged)
	end
end

function AutoAttachPreset:GetError()
	if not self:GetEntitySpec() then
		return "Could not find the ArtSpec."
	end
end

function AutoAttachPreset:GetEntitySpec()
	return FindArtSpecById(self.id)
end

function OnMsg.GedOpened(ged_id)
	local ged = GedConnections[ged_id]
	if ged and ged:ResolveObj("root") == Presets.AutoAttachPreset then
		CreateRealTimeThread(GenerateMissingEntities)
	end
end

function OpenAutoattachEditor(objlist, lock_entity)
	if not IsRealTimeThread() then
		CreateRealTimeThread(OpenAutoattachEditor, entity)
		return
	end
	lock_entity = not not lock_entity
	local target_entity
	if objlist and objlist[1] and IsValid(objlist[1]) then
		target_entity = objlist[1]
	end
	
	if not target_entity and lock_entity then
		print("No entity selected.")
		return
	end
	
	if target_entity then
		GenerateMissingEntities() -- make sure all entities are generated. Otherwise the selection may fail
	end
	
	local ged = OpenPresetEditor("AutoAttachPreset", { lock_preset = lock_entity })
	if target_entity then
		ged:SetSelection("root", PresetGetPath(AutoAttachPresets[target_entity:GetEntity()]))
		GedAutoAttachEditorLockedObject[ged] = target_entity
	end
end

DefineClass.AutoAttachSIModulator = {
	__parents = {"CObject", "PropertyObject"},
	properties = {
		{ id = "SIModulation", editor = "number", default = 100, min = 0, max = 255, slider = true, autoattach_prop = true },
	}
}

function AutoAttachSIModulator:SetSIModulation(value)
	local parent = self:GetParent()
	if not parent.SIModulationManual then
		parent:SetSIModulation(value)
	end
end