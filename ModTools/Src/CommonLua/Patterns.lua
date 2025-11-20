if FirstLoad then
	g_MeshLodCache = {}
	g_MeshMaterialCache = {}
end

const.WorldSpaceDirX = point(0,-1000,0) 
const.WorldSpaceDirY = point(0,0, -1000)

-- data that is project specific
function GetColorPatternPresetGlobalMap()
	return CommonColorPatterns
end

local nPatternColorsCount = 3
function GetPatternColorsCount()
	return nPatternColorsCount
end
----

-- material taqs
function GetPatternTargetMaterials(target)
	local targets = target and {PatternTargets[target]} or PatternTargets or empty_table
	local materials = {}
	local found_materials = {}
	for id, item in pairs(targets) do
		for _, preset in ipairs(GetPresetsWithTag("EntitySpec", id)) do
			local preset_id = preset.id
			local tags = table.keys(preset.tags, true)
			local tagstxt = table.concat(tags, ", ")
			if tagstxt ~= "" then
				tagstxt = " ( "..tagstxt.." )"
			end
			if not found_materials[preset_id] then
				table.insert(materials,{text = preset_id..tagstxt, value = preset_id, tags = tags})
				found_materials[preset_id] = tags
			end
		end
	end
	return materials, found_materials
end

function GetColorPatternPresets(target)
	local presets = {}
	local gmap = GetColorPatternPresetGlobalMap()
	for id, preset in pairs(gmap) do
		local pattern = preset.pattern
		-- parse the string to find patterntarget 
		local pattern_targets = GetPatternTargetTags(pattern)
		if not pattern or not target or table.find(pattern_targets, target) then
			presets[#presets + 1] = preset
		end
	end
	return presets
end

function GetRandomMaterialPreset(target)
	local base_unit_presets = GetColorPatternPresets(target)
	if next(base_unit_presets) then
		local base_color_pattern = table.interaction_rand(base_unit_presets, (target or "").."_unitPattern")
		return base_color_pattern.id
	end
	return false
end

function GetPatternTargetMaterialsCombo(target)
	return GetPatternTargetMaterials(target)
end

function GetPatternTargetTags(pattern, materials)
	local materials = materials or GetPatternTargetMaterials()
	local tags = table.find_value(materials, "value", pattern)
	tags = tags and tags.tags or empty_table
	return tags
end
---
local function AreMeshesMaterialsCompatible(mesh1, mesh2)
	local nm1 = mesh1.material:GetMap(2):HasObject()
	local nm2 = mesh2.material:GetMap(2):HasObject()
	return nm1 == nm2
end

local function GetPetternAndTarget(materials_entity_data)
	local gmap = GetColorPatternPresetGlobalMap()
	local entity_preset = gmap[materials_entity_data.pattern]
	local materials_entity = entity_preset and entity_preset.pattern
	local target = materials_entity_data.target
	return materials_entity, target
end

local function CombineMeshAndMaterials(mesh_entity, obj_patterns, state)
	state = state or 0	
	local t_hash_values = {mesh_entity}
	local new_meshLods = TypeInfo.CreateValue("RCPtr<MeshLodsData>", true)
	
	local mesh_meshLods = GetStateMeshLodsData(mesh_entity, state)
	if not mesh_meshLods then return end
	mesh_meshLods = mesh_meshLods:get()
	
	local new_lods = {}
	for lod_i, lod in ipairs(mesh_meshLods.lods) do
		local new_loads_i = { maxDistance = lod.maxDistance, meshes = lod.meshes }
		for _, materials_entity_data in ipairs(obj_patterns) do
			local materials_entity, target = GetPetternAndTarget(materials_entity_data)
			t_hash_values[#t_hash_values+1] = target
			t_hash_values[#t_hash_values+1] = materials_entity
			
			local material_meshLods = materials_entity and GetStateMeshLodsData(materials_entity, state):get() or mesh_meshLods
		
			local suffix = target and target~="" and "_"..target or ""
			local material_last_load = 1
			for mesh_i, entity_mesh in ipairs(lod.meshes) do
				material_last_load = material_meshLods.lods[lod_i] and lod_i --or material_last_load
				local pattern_mesh = material_last_load and material_meshLods.lods[material_last_load].meshes[1] or entity_mesh
				local other_material = ResourceManager.GetResourceIDAsString(entity_mesh.material:GetID())
				other_material = other_material:gsub(".mtljson", "")
				if AreMeshesMaterialsCompatible(pattern_mesh, entity_mesh) 
					and (not target or target==1 or other_material:sub(-#suffix) == suffix)
				then
					local pattern  = pattern_mesh.material
					local meshLodData = table.get(g_MeshMaterialCache, target or 1, mesh_entity, materials_entity or 1)
					if not meshLodData or type(meshLodData) == "string" then
						meshLodData = { mesh = entity_mesh.mesh, material = pattern_mesh.material }
						if not t_hash_values[#t_hash_values] then
							 t_hash_values[#t_hash_values] = materials_entity or other_material
						end
						table.set(g_MeshMaterialCache, mesh_entity, target or 1, materials_entity or other_material, meshLodData)
					end
					new_loads_i.meshes[mesh_i] = meshLodData
				end
				new_lods[lod_i] = new_loads_i
			end	
		end
	end	
	if not new_lods or not new_lods[1] or not next(new_lods[1].meshes) then
		new_meshLods = "invalid pattern"
	else	
		new_meshLods:set("lods", new_lods)	
	end
	local hash_value = xxhash(table.unpack(t_hash_values))
	if Platform.debug then
		local debug = table.concat(t_hash_values, "|")
		g_MeshLodCache[hash_value] = {new_meshLods, debug}
	else
		g_MeshLodCache[hash_value] = new_meshLods
	end
	
	return new_meshLods
end

local function SaveThePatternsInPreset (obj, pattern_preset_id, target)
	if not pattern_preset_id then 
		return 
	end
	local obj_patterns
	-- save the pattern in preset
	if rawget(obj,"patterns")==nil then
		-- other targets
		obj_patterns = {{pattern = pattern_preset_id, target =  target or 1}}
		if target then
			local variant = obj.variant
			variant = variant and Variants[variant]
			local patterns = variant and variant.patterns or empty_table
			for _, pattern_data in ipairs(patterns) do
				if pattern_data.target~=target then
					obj_patterns[#obj_patterns +1] = { pattern = pattern_data.pattern, target = pattern_data.target}
				end
			end
		end
	else
		if next(obj.patterns) then
			local idx = table.find(obj.patterns, "target", target) 
			if idx then
				obj.patterns[idx].pattern  = pattern_preset_id
			else	
				local data = ObjectPattern:new{pattern = pattern_preset_id,target = target or 1}
				obj.patterns[#obj.patterns +1] = data
			end	
		else	
			local data = ObjectPattern:new{pattern = pattern_preset_id,target = target or 1}
			obj.patterns[#obj.patterns +1] = data
		end	
		obj_patterns = obj.patterns
	end		
	return obj_patterns
end

local function SetCustomPattern(obj, pattern_preset, target, worldSpaceDirX, worldSpaceDirY)
	if not obj or not pattern_preset then return end
	
	--assert(obj:GetState() == 0, string.format("SetCustomPattern supports only idle state(0)(entity %s: %s class) is in %s state)", obj:GetEntity(),obj.class,  GetStateName(obj:GetState()))) -- support only idle state
	local pattern_preset_id = pattern_preset.id
	local pattern = pattern_preset:GetPattern()
	local pattern_scale = pattern_preset:GetScale()
	assert(IsValidEntity(pattern))
	
	local entity = obj:GetEntity() 
	entity = entity~="" and entity or obj.entity_base_name

	if obj:GetState() ~= 0 then 
		printf("once","SetCustomPattern supports only idle state(0)(entity %s: %s class) is in %s state)", entity, obj.class,  GetStateName(obj:GetState())) -- support only idle state
		--return
	end
		
	local t_hash_values = {entity}
	
	if obj.force_no_world_uv then
		worldSpaceDirX = false
	end
	
	local obj_patterns
	-- save the pattern in preset
	obj_patterns = SaveThePatternsInPreset (obj, pattern_preset_id, target)
	
	for _, patterns in ipairs(obj_patterns) do
		t_hash_values[#t_hash_values + 1] = patterns.target
		t_hash_values[#t_hash_values + 1] = patterns.pattern
	end
	
	local hash_value = xxhash(table.unpack(t_hash_values))
	local meshLodData = g_MeshLodCache[hash_value] 
	local debug
	if meshLodData and Platform.debug then
		debug       = meshLodData[2]
		meshLodData = meshLodData[1]
	end
	if not meshLodData then
		meshLodData = CombineMeshAndMaterials(entity, obj_patterns)
	end
	assert(entity == "InvisibleBuilding" or meshLodData)
	if meshLodData and type(meshLodData) ~= "string" then
		SetRenderingMeshLods(obj, meshLodData)
	end
	-- add pattern scale
	
	if obj:GetEntity() == "Column00_Arch" then
		--print(not not worldSpaceDirX)
		--print(worldSpaceDirX or const.WorldSpaceDirX, worldSpaceDirY or const.WorldSpaceDirY, pattern_scale)
	end

	if not worldSpaceDirX then
		SetUVModification(obj, point30, pattern_scale)
	else
		SetWorldSpaceUV({obj}, worldSpaceDirX or const.WorldSpaceDirX, worldSpaceDirY or const.WorldSpaceDirY, pattern_scale)
	end
end

function ApplyColorAndPattern(obj, preset_id, target, WorldSpaceDirX, WorldSpaceDirY, colors_only)
	if not obj then return end
	if not preset_id then
		obj:ApplyDefaultColorPalette()
		return
	end
	local gmap = GetColorPatternPresetGlobalMap()
	local material_preset = gmap and gmap[preset_id]
	
	assert(material_preset,string.format("%s pattern is missing, default pattern will be used instead",preset_id ) )
	if not material_preset then return end
	local clr_count = GetPatternColorsCount()
	local pattern = material_preset:GetPattern()
	if obj.GetColorAndPatternTargets then
		local color_and_pattern_targets = obj:GetColorAndPatternTargets()
		if next(color_and_pattern_targets) then
			for subobj in pairs(color_and_pattern_targets) do
				for i=1,clr_count do
					local color, roughness, metallic = material_preset:GetColorRM(i)
					if color then
						subobj:SetColorizationMaterial(i, color, roughness, metallic)
					end
				end
				if not colors_only and pattern then
					SetCustomPattern(subobj, material_preset, target, WorldSpaceDirX, WorldSpaceDirY)
				else
					SaveThePatternsInPreset(subobj, material_preset.id, target)
				end
			end	
			SaveThePatternsInPreset(obj, material_preset.id, target)
			return
		end
	end
	for i=1,clr_count do
		local color, roughness, metallic = material_preset:GetColorRM(i)
		if color then
			obj:SetColorizationMaterial(i, color, roughness or 0, metallic or 0)
		end
	end
	if colors_only or not pattern then
		SaveThePatternsInPreset(obj, material_preset.id, target)
	else
		SetCustomPattern(obj, material_preset, target, WorldSpaceDirX, WorldSpaceDirY)
	end
end

-----------------------------Pattern/colors/Material class------------------
DefineClass.ObjectPattern = {
	__parents = { "PropertyObject", },
	properties = {
		{ id = "target", name = "Pattern Target", 
			editor = "preset_id", default = false, preset_class = "PatternTarget", },
		{ id = "pattern", name = "Pattern", 
			editor = "preset_id", default = false, preset_class = "CommonColorPattern", },
		{ id = "EditorName", 
			editor = "text", default = T(740540961656, --[[ClassDef Emporium ObjectPattern default]] "<target>: <pattern>"), dont_save = true, read_only = true, no_edit = true, translate = true, },
	},
}

function ObjectPattern:GetEditorView()
	return Untranslated("<target>: <pattern>")
end

function ObjectPattern:IsColorOnly()
	return false
end

function ObjectPattern:GetError()
	if not self.target then
		return "Specify the target for the pattern"
	end
end

DefineClass.ObjectWithColorPatternMaterial = {
	__parents = {"PropertyObject"},
	properties = {
		{id = "patterns", name = "Patterns", editor = "nested_list", base_class = "ObjectPattern", default = false },
		{id = "WorldSpaceDirX", name = "WorldSpaceDirX", editor = "point", default = false },
		{id = "WorldSpaceDirY", name = "WorldSpaceDirY", editor = "point", default = false},
	},
} 
function ObjectWithColorPatternMaterial:IsColorOnlyMaterial(preset_id, target)
	return false
end

function ObjectWithColorPatternMaterial:Setpatterns(new_patterns)
	self:SetProperty("ColorizationPalette","")
	local patterns = new_patterns or {}
	if not IsKindOf(patterns[1], "ObjectPattern") then
		for i = 1, #patterns do
			patterns[i] = ObjectPattern:new{pattern = patterns[i].pattern, target = patterns[i].target}
		end
	end

	self.patterns = patterns
	for _, pattern in ipairs(self.patterns) do
		self:ApplyColorAndPattern(pattern.pattern, pattern.target)
	end
end

function ObjectWithColorPatternMaterial:GetDefaultPatternId(target)
	local pattern = table.find_value(patterns, "target", target)
	return pattern and pattern.pattern
end

function ObjectWithColorPatternMaterial:GetWorldSpaceDir(dir)
	return string.lower(dir) == "x" and self.WorldSpaceDirX or self.WorldSpaceDirY
end

function ObjectWithColorPatternMaterial:ApplyColorAndPattern(preset_id, target)
	local gmap = GetColorPatternPresetGlobalMap()
	local preset_id = preset_id or false
	local material_preset = gmap and gmap[preset_id]
	if not material_preset then	
		preset_id = self:GetDefaultPatternId(target)
	end
	local colors_only = self:IsColorOnlyMaterial(preset_id, target)
	return ApplyColorAndPattern(self, preset_id, target, self:GetWorldSpaceDir("X"), self:GetWorldSpaceDir("Y"), colors_only)
end
