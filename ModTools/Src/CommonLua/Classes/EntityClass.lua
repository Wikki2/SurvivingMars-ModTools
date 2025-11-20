if Platform.ged then 
	DefineClass("EntityClass", "CObject")
	return 
end

local table_get = table.get
local string_find = string.find

DefineClass.EntityClass = {
	flags = { efCameraRepulse = true, efSelectable = false },
	__hierarchy_cache = true,
	__parents = { "CObject" },
}

function OnMsg.ClassesGenerate(classdefs)
	local all_entities = GetAllEntities()
	local EntityData = EntityData
	local UseCameraCollision = not config.NoCameraCollision

	for name in pairs(EntityData) do
		all_entities[name] = true
	end
	
	for name, class in pairs(classdefs) do
		local entity = class.entity or name
		local cls_data = entity and (EntityData[entity] or empty_table).entity
		for id, value in pairs(cls_data) do
			if not rawget(class, id) and id ~= "class_parent" then
				class[id] = value
			end
		end
		all_entities[name] = nil -- exclude used entities
		if rawget(class, "prevent_entity_class_creation") then
			all_entities[entity or false] = nil
		end
	end
	all_entities["StatesSpots"] = nil
	all_entities["error"] = nil
	all_entities[""] = nil
	
	local __parent_tables = { }
	
	for name in pairs(all_entities) do
		local entity_data = EntityData[name]
		local cls_data = entity_data and entity_data.entity
		local class = cls_data and table.copy(cls_data) or { }
		local parent = class.class_parent or "EntityClass"
		if parent ~= "NoClass" then
			class.class_parent = nil

			local __parents = __parent_tables[parent]
			if not __parents then
				if parent ~= "EntityClass" and parent:find(",") then
					__parents = string.split(parent, "[^%w]+")
					table.remove_value(__parents, "")
				else
					__parents = { parent }
				end
				__parent_tables[parent] = __parents
			end
			class.__parents = __parents
			
			if UseCameraCollision then
				local entity_occ = cls_data and cls_data.on_collision_with_camera or "no action"
				local occ_flags = OCCtoFlags[entity_occ]
				if occ_flags then
					if class.flags then
						for k, v in pairs(occ_flags) do
							class.flags[k] = v
						end
					else
						class.flags = occ_flags
					end
				end
			end
			
			class.entity = false
			class.__generated_by_class = "EntityClass"
			classdefs[name] = class
		end
	end
	
	Msg("BeforeClearEntityData") -- game specific hook to give the game the chance to do something with the entities
	MsgClear("BeforeClearEntityData")
	
	if not FirstLoad then
		CreateRealTimeThread(ReloadFadeCategories, true)
	end
end

if Platform.asserts then

function OnMsg.ClassesPostprocess()
	for name, classdef in pairs(g_Classes) do
		assert(classdef.__generated_by_class ~= "EntityClass" or IsKindOf(classdef, "CObject"))
	end
end

end

function ResolveFadeCategory(entity, entity_data)
	entity_data = entity_data or EntityData[entity]
	local category = table_get(entity_data, "entity", "fade_category") or "Auto"
	local class_category = category == "Auto" and table_get(g_Classes, entity, "fade_category")
	if class_category and class_category ~= category then
		--print(entity, category, "-->", class_category)
		category = class_category
	end
	return FadeCategories[category], category
end
	
function ReloadFadeCategories(apply_to_objects)
	if const.UseDistanceFading and rawget(_G, "EntityData") then
		for name, entity_data in pairs(EntityData) do
			local fade = ResolveFadeCategory(name, entity_data)
			SetEntityFadeDistances(name, fade and fade.min or 0, fade and fade.max or 0)
		end
		if apply_to_objects and __cobjectToCObject and CurrentMap then
			CurrentMap:MapForEach("map", CObject.GenerateFadeDistances)
		end
	end
end

function OnMsg.EntitiesLoaded()
	ReloadFadeCategories(true)
end

function HasEntityClassParent(entity, class)
	local class_parent = table_get(EntityData, entity, "entity", "class_parent") or ""
	if class_parent == "" then
		return
	end
	if class_parent == class then
		return true
	end
	return string_find(class_parent, class)
end

AnimatedTextureObjectTypes = {
	{ value = pbo.Normal, text = "Normal" },
	{ value = pbo.PingPong, text = "Ping-Pong" },
}
DefineClass.AnimatedTextureObject = 
{
	__parents = { "ComponentCustomData", "Object" },

	properties = { 
		{ category = "Animated Texture", id = "anim_type", name = "Pick frame by", editor = "choice", items = function() return AnimatedTextureObjectTypes end, template = true },
		{ category = "Animated Texture", id = "anim_speed", name = "Speed Multiplier", editor = "number", max = 4095, min = 0, template = true },
		{ category = "Animated Texture", id = "sequence_time_remap", name = "Sequence time", editor = "curve4", max = 63, scale = 63, max_x = 15, scale_x = 15, template = true },
	},

	anim_type = pbo.Normal,
	anim_speed = 1000,
	sequence_time_remap = MakeLine(0, 63, 15),
}

function AnimatedTextureObject:Setanim_type(value)
	self:SetFrameAnimationPlaybackOrder(value)
end

function AnimatedTextureObject:Getanim_type()
	return self:GetFrameAnimationPlaybackOrder()
end

function AnimatedTextureObject:Setanim_speed(value)
	self:SetFrameAnimationSpeed(value)
end

function AnimatedTextureObject:Getanim_speed()
	return self:GetFrameAnimationSpeed()
end

function AnimatedTextureObject:Setsequence_time_remap(curve)
	local value = (curve[1]:y()) |
		(curve[2]:y() << 6) |
		(curve[3]:y() << 12) |
		(curve[4]:y() << 18) |
		(curve[2]:x() << 24) |
		(curve[3]:x() << 28)
	self:SetFrameAnimationPackedCurve(value)
end

function AnimatedTextureObject:Getsequence_time_remap()
	local value = self:GetFrameAnimationPackedCurve() 
	local curve = {
		point(0, value & 0x3F),
		point((value >> 24) & 0xF, (value >> 6) & 0x3F),
		point((value >> 28) & 0xF, (value >> 12) & 0x3F),
		point(15,                  (value >> 18) & 0x3F),
	}
	for i = 1, 4 do
		curve[i] = point(curve[i]:x(), curve[i]:y(), curve[i]:y())
	end
	return curve
end

function AnimatedTextureObject:Init()
	self:InitTextureAnimation()
	self:Setanim_type(self.anim_type)
	self:Setanim_speed(self.anim_speed)
	self:Setsequence_time_remap(self.sequence_time_remap)
end

DefineClass.CustomUVModificationObject = 
{
	__parents = { "ComponentCustomData", "Object" },
	flags = { gofUVModification = true },

	properties = { 
		{ category = "UV Modification", id = "DefaultUVScale", name = "Default Scale", editor = "number", min = 100, max = 10000, step = 100, default = 1000, slider = true },
		{ id = "CurrentUVScale", editor = "number", default = 1000, no_edit = true },
	},
}

function CustomUVModificationObject:GameInit()
	self:SetUVScale(self.DefaultUVScale)
end

function CustomUVModificationObject:SetDefaultUVScale(val)
	val = val or 1000
	
	local oldDefault = self.DefaultUVScale
	self.DefaultUVScale = val
	
	local currentScale = self.CurrentUVScale
	if currentScale == oldDefault then
		self:SetUVScale(val)
	end
end

function CustomUVModificationObject:SetUVScale(value)
	SetUVModification(self, point30, point(value, value))
	self.CurrentUVScale = value
end

----
-- Some common entity classes needed in every project:

DefineClass.Grass = {
	__parents = { "EntityClass" },
	flags = { gofWarped = true, cfGrass = true, efCameraRepulse = false, efSelectable = false, efWalkable = false, efApplyToGrids = false, efCollision = false, gofTerrainColorization = true },
}

function Grass:GetError()
	return "Grass object placed on the map"
end

function EntityStatesCombo(entity, ...)
	entity = entity or ""
	if entity == "" then
		return { ... }
	end
	local anims = GetStates(entity)
	table.sort(anims)
	table.insert(anims, 1, "")
	return anims
end

----

local GetEntitiesFromClassCache = {}
function OnMsg.EntitiesLoaded()
	GetEntitiesFromClassCache = {}
end

function GetEntitiesFromClass(class, first_element, ...)
	local hash = xxhash(class, first_element, ...)
	local items = GetEntitiesFromClassCache[hash]
	if items then return items end
	items = {}
	local HasEntityClassParent = HasEntityClassParent
	for _, name in ipairs(GetAllEntitiesList()) do
		if HasEntityClassParent(name, class) then
			items[#items + 1] = name
		end
	end
	table.sort(items)
	local count = select("#", first_element, ...)
	for i=1,count do
		local entry = select(i, first_element, ...)
		if entry ~= nil then
			if (entry or "") ~= "" then
				table.remove_entry(items, entry)
			end
			table.insert(items, 1, entry)
		end
	end
	GetEntitiesFromClassCache[hash] = items
	return items
end