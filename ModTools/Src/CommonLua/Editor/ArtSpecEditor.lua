FadeCategories = {
	["Auto 25%"] = { min = 25, max = 0 },
	["Auto 33%"] = { min = 33, max = 0 },
	["Auto 50%"] = { min = 50, max = 0 },
	["Auto 75%"] = { min = 75, max = 0 },
	["Auto"] = { min = 100, max = 0 },
	["Auto 150%"] = { min = 150, max = 0 },
	["Auto 200%"] = { min = 200, max = 0 },
	["Auto 300%"] = { min = 300, max = 0 },
	["Auto 400%"] = { min = 400, max = 0 },
	["Auto 500%"] = { min = 500, max = 0 },
	["Auto 600%"] = { min = 600, max = 0 },
	["Max"] = { min = 1000000, max = 1000000, },
	["Never"] = { min = -1, max = -1, },
}

local NoCameraCollision = config.NoCameraCollision

if FirstLoad then
	EntityValidCharacters = "[%w#_+]"
end
local function GetEntitySpecComboItems(except)
	local items = {""}
	ForEachPreset(EntitySpec, function(spec)
		if not except or spec.id ~= except then
			items[#items + 1] = spec.id
		end
	end)
	return items
end

DefineClass.AssetSpec = {
	__parents = { "InitDone" },
	properties = {
		{ id = "name", name = "Name", editor = "text", default = "NONE" },
	},
	
	save_in = "",
	TypeColor = false,
	EditorView = Untranslated('<ChooseColor><class></color> "<name>"'),
}

function AssetSpec:ForEachImportItem(callback, ...)
	local entity_spec = GetParentTableOfKindNoCheck(self, "EntitySpec")
	entity_spec:ForEachImportItem(function(imitem, assetspec)
		if self == assetspec then
			callback(imitem, assetspec)
		end
	end)
end

function AssetSpec:ChooseColor()
	return self.TypeColor and string.format("<color %s %s %s>", GetRGB(self.TypeColor)) or ""
end

function AssetSpec:FindUniqueName(old_name)
	local entity_spec = GetParentTableOfKindNoCheck(self, "EntitySpec")
	local specs = entity_spec:GetSpecSubitems(self.class, not "inherit", self) -- exclude self
	local name, j = old_name, 0
	while specs[name] do
		j = j + 1
		name = old_name .. tostring(j)
	end
	return name
end

function AssetSpec:OnAfterEditorNew(parent, ged, is_paste)
	self.name = self:FindUniqueName(self.name)
end

function AssetSpec:OnEditorSetProperty(prop_id, old_value, ged)
	local entity_spec = GetParentTableOfKindNoCheck(self, "EntitySpec")
	if prop_id == "name" then
		-- don't allow a duplicated name among the subobjects
		self.name = self:FindUniqueName(self.name)
		if self:IsKindOf("MeshSpec") then
			-- update references to the old name
			for _, spec in pairs(entity_spec:GetSpecSubitems("StateSpec", not "inherit")) do
				if spec.mesh == old_value then
					spec.mesh = self.name
				end
			end
		end
	end
	entity_spec:SortSubItems()
	ObjModified(entity_spec)
end

function AssetSpec:GetError()
	if self.name == "" or self.name == "NONE" then
		return "Please specify asset name."
	end
	if not self.name:match("^[_#a-zA-Z0-9]*$") then
		return "The asset name has invalid characters."
	end
end

function AssetSpec:SetSaveIn(save_in)
	self.save_in = save_in ~= "" and save_in or nil
end

function AssetSpec:GetSaveIn()
	return self.save_in
end

DefineClass.MaskSpec = {
	__parents = { "AssetSpec" },
	
	properties = {
		{ id = "entity", editor = "text", no_edit = true, dont_save = true, default = "" },
		{ id = "mesh", name = "Mesh", editor = "choice", 
			items = function(self)
				local entity_spec = GetParentTableOfKind(self, "EntitySpec")
				local meshes = entity_spec and entity_spec:GetSpecSubitems("MeshSpec", "inherit")
				meshes = table.filter(meshes, "animated", true)
				return table.keys2(meshes, "sorted", "NONE")
			end, 
			default = "NONE"
		},
	},

	TypeColor = RGB(175, 175, 0),
}

function MaskSpec:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "name" then
		local new_value = self.name
		self.name = old_value
		self:ForEachImportItem(function(imitem, assetspec)
			imitem.Mask = new_value
			imitem:UpdateReadOnlyPresetProperties(true)
			imitem:MarkDirty()
		end)
		self.name = new_value
	end
end

function MaskSpec:Less(other) -- compare to another MaskSpec
	if self.entity == other.entity then
		return self.name < other.name
	end
	return self.entity < other.entity
end

function GetMeshSpecLodLimits()
	return ArtSpecConfig.LODLimits or {
		{ text = "unlimited", value = -1 },
		{ text = "default", value = 0 },
	}
end

DefineClass.MeshSpec =  {
	__parents = { "AssetSpec" },
	
	properties = {
		{ id = "lod_limits", name = "LOD Limits", editor = "number_list", items = GetMeshSpecLodLimits, default = { 0 }, item_default = 0, help = "Vertex limit for LOD mesh" },
		{ id = "animated" , name = "Animated" , editor = "bool",default = false },
		{ id = "entity", editor = "text", no_edit = true, dont_save = true, default = "" },
		{ id = "material" , name = "Material Variations", editor="text", default = "", help = "Specify material variations separated by commas. No spaces allowed in the variation's name!"},
		{ id = "spots", name = "Required spots", editor = "text", default = "" },
		{ id = "surfaces", name = "Required surfaces", editor = "text", default = "" },
		{ toNumber = true, id = "maxTexturesSize", name = "Max textures size" , editor = "choice", default = "2048",
			items = { "2048", "1024", "512" }, 
		},
	},
	
	TypeColor = RGB(143, 0, 0),
}

function MeshSpec:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "name" then
		local new_value = self.name
		self.name = old_value
		self:ForEachImportItem(function(imitem)
			imitem.Mesh = new_value
			imitem:UpdateReadOnlyPresetProperties(true)
			imitem:MarkDirty()
		end)
		self.name = new_value
	end
end


function MeshSpec:GetMaterialsArray()
	local str_materials = string.gsub(self.material, " ", "")
	return string.tokenize(str_materials, ",")
end

function MeshSpec:Less(other) -- compare to another MeshSpec
	if self.entity == other.entity then
		if self.name == other.name then
			if #self.lod_limits == #other.lod_limits then
				return self.material < other.material
			end
			return #self.lod_limits < #other.lod_limits
		end
		return self.name < other.name
	end
	return self.entity < other.entity
end

function MeshSpec:GetError()
	local errors = { AssetSpec.GetError(self) }
	local entity_spec = GetParentTableOfKindNoCheck(self, "EntitySpec")
	if entity_spec and entity_spec.group == "Prototypes" then
		for i, lod_limit in ipairs(self.lod_limits) do
			if lod_limit == 0 then
				errors[#errors+1] = string.format("LOD limit %d: Prototype MeshSpecs can't have 'default' LOD limit", i)
			end
		end
		if next(errors) then
			return table.concat(errors, "\n")
		end
	end
end

if FirstLoad then
	ArtSpecConfig = rawget(_G, 'ArtSpecConfig') or {}
end

DefineClass.StateSpec = {
	__parents = { "AssetSpec" },
	
	properties = {
		{ id = "category", name = "Category", editor = "choice", items = function() return ArtSpecConfig.ReturnAnimationCategories or {"All"} end, default = "All" },
		{ id = "SaveIn", name = "Save in", editor = "choice", default = "", items = function(obj) return obj:GetPresetSaveLocations() end, },
		{ id = "entity", editor = "text", default = "", no_edit = true, dont_save = true },
		{ id = "mesh", name = "Mesh", editor = "choice", 
			items = function(self)
				local entity_spec = GetParentTableOfKind(self, "EntitySpec")
				local meshes = entity_spec and entity_spec:GetSpecSubitems("MeshSpec", "inherit")
				return table.keys2(meshes, "sorted", "NONE")
			end, 
			default = "NONE"
		},
		{ id = "animated", name = "Animated", editor = "bool", default = false ,read_only = true, dont_save = true,},
		{ id = "looping", name = "Looping", editor = "bool", default = false, read_only = true, help = "Obsolete" },
		{ id = "moments", name = "Required moments", editor="text", default = ""},
	},
	
	TypeColor = RGB(0, 143, 0),
}

function StateSpec:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "name" then
		local new_value = self.name
		self.name = old_value
		self:ForEachImportItem(function(imitem)
			imitem.State = new_value
			imitem:UpdateReadOnlyPresetProperties(true)
			imitem:MarkDirty()
		end)
		self.name = new_value
	end
end


function StateSpec:Getanimated()
	local entity_spec = GetParentTableOfKind(self, "EntitySpec")
	local mesh = entity_spec and entity_spec:GetMeshSpec(self.mesh)
	return mesh and mesh.animated
end

function StateSpec:Less(other) -- compare to another StateSpec
	if self.entity == other.entity then
		return self.name < other.name
	end
	return self.entity < other.entity
end

function StateSpec:GetError()
	if self.mesh == "" or self.mesh == "NONE" then
		return "Please specify mesh name."
	end
end

function StateSpec:GetPresetSaveLocations()
	return GetDefaultSaveLocations()
end

----- EntitySpec

local editor_artset_no_edit =      function(obj) return obj.editor_exclude end
local editor_category_no_edit =    function(obj) return obj.editor_exclude end
local editor_subcategory_no_edit = function(obj) return obj.editor_exclude or obj.editor_category == "" end

local statuses = {
	{ id = "Brief",                help = "The entity is named, and now concept and technical specs for it need to be prepared." },
	{ id = "Ready for production", help = "The brief is done, and work on the entity can start." },
	{ id = "In production",        help = "The entity is currently being produced in-house or via outsourcing, or has been delivered but not yet exported to the game." },
	{ id = "For approval",         help = "The entity is produced and exported to the game." },
	{ id = "Ready",                help = "The entity has been approved and can be used by level designers and programmers." },
}

local _FadeCategoryComboItems = false

function FadeCategoryComboItems() 
	if not _FadeCategoryComboItems then
		local items = {}
		for k,v in pairs(FadeCategories) do
			table.insert(items, { value = k, text = k, sort_key = v.min } )
		end
		table.sortby_field(items, "sort_key")
		_FadeCategoryComboItems = items
	end
	return _FadeCategoryComboItems
end

function GetArtSpecEditor()
	for id, ged in pairs(GedConnections) do
		if ged.app_template == EntitySpec.GedEditor then
			return ged
		end
	end
end

local function ValidateClasses(self, class_parent)
	local classdefs = g_Classes
	local err
	local classes = {}
	for class in string.gmatch(class_parent, '([^,; ]+)') do
		if not classdefs[class] then
			err = "No such class: " .. class
		else
			classes[#classes + 1] = class
		end
	end	
	if not err then
		return
	end
	return err, table.concat(classes, ",")
end

local function GetFadeCategoryHelp()
	return string.format([[How the entity should fade away when far from the camera.
Auto categories are percentage from hr.AutoFadeDistance = %d multiplied by entity bounding box diagonal length
(always more than hr.MinAutoFadeDistance = %d). Project's distance fading configuration can be setup in the "%s.%s" editor.<newline>
<image CommonAssets/UI/PresetEditors/AutoFadeDistance.png>]],
hr.AutoFadeDistance, hr.MinAutoFadeDistance, PersistedRenderVars.EditorMenubar, PersistedRenderVars.EditorMenubarName)
end

local entity_classes
local function EntityClassesCombo(obj)
	if not entity_classes then
		entity_classes = {[""] = true}
		ForEachPreset("EntitySpec", function(preset)
			entity_classes[preset.class_parent or ""] = true
		end)
		for name,data in pairs(EntityData) do -- the modders don't have the EntitySpec presets
			entity_classes[data.entity and data.entity.class_parent or ""] = true
		end
		ClassDescendants("EntityClass", function(name, def)	
			if def.__generated_by_class ~= "EntityClass" then
				entity_classes[name] = true
			end
		end)
		entity_classes = table.keys(entity_classes, true)
	end
	return entity_classes
end

DefineClass.BasicEntitySpecProperties = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "class_parent", name = "Class Parents", editor = "combo", default = "", items = EntityClassesCombo, validate = ValidateClasses, category = "Misc", help = "Classes which this entity class should inherit (comma separated).", entitydata = true }, 
		{ id = "fade_category", name = "Fade category" , editor = "choice", items = FadeCategoryComboItems, default = "Auto", category = "Misc", help = GetFadeCategoryHelp, entitydata = true,  },
		{ id = "ResolvedFadeCategory", name = "Class Fade Category", default = "", editor = "text", no_edit = function(self) return self:GetResolvedFadeCategory() == self.fade_category end, read_only = true, dont_save = true },
		{ id = "DetailClass", name = "Detail class", editor = "dropdownlist", category = "Misc", items = {"Essential", "Optional", "Eye Candy"}, default = "Essential", entitydata = true, },
	},
}

function BasicEntitySpecProperties:GetResolvedFadeCategory()
	local def, name = ResolveFadeCategory(self.id)
	return name or self.fade_category
end

function BasicEntitySpecProperties:ExportEntityDataForSelf()
	local entity = {}
	for _, prop_meta in ipairs(self:GetProperties()) do
		local prop_id = prop_meta.id
		if prop_meta.entitydata and not self:IsPropertyDefault(prop_id) then
			if type(prop_meta.entitydata) == "function" then
				entity[prop_id] = prop_meta.entitydata(prop_meta, self)
			else
				entity[prop_id] = self[prop_id]
			end
		end
	end
	return next(entity) and { entity = entity } or {}
end

DefineClass.EntitySpecProperties = {
	__parents = { "BasicEntitySpecProperties" },
	properties = {
		{ id = "can_be_inherited", name = "Can be inherited", editor = "bool", default = false, category = "Entity Specification"},
		{ id = "inherit_entity", name = "Inherit entity", editor = "preset_id", default = "", preset_class = "EntitySpec", category = "Entity Specification",
		  help = "Entity to inherit meshes/animations from; only entities with 'Can be inherited' checked are listed.",
		  preset_filter = function(preset, self) return preset.can_be_inherited end,
		},

		{ id = "material_type", name = "Material type", category = "Misc", editor = "preset_id", default = "", preset_class = "ObjMaterial", help = "Physical material of this entity.", entitydata = true, },
		{ id = "on_collision_with_camera", name = "On collision with camera" , editor = "choice", items = { "", "no action", "become transparent", "repulse camera" }, default = "", category = "Misc", help = "Behavior of this entity when colliding with the camera.", entitydata = true, no_edit = NoCameraCollision },
		{ id = "wind_axis", name = "Wind trunk stiffness" , editor = "number", default = 800, category = "Misc", scale = 1000, min = 100, max = 10000, slider = true, help = "Wind requires vertex noise in the entity material and the gofWarped flag in the object class.", entitydata = true,  },
		{ id = "wind_radial", name = "Wind branch stiffness" , editor = "number", default = 1000, category = "Misc", scale = 1000, min = 500, max = 10000, slider = true, help = "Wind requires vertex noise in the entity material and the gofWarped flag in the object class.", entitydata = true,  },
		{ id = "wind_modifier_strength", name = "Wind modifier strength" , editor = "number", default = 1000, category = "Misc", scale = 1000, min = 100, max = 10000, slider = true, help = "Wind requires vertex noise in the entity material and the gofWarped flag in the object class.", entitydata = true, },
		{ id = "wind_modifier_mask", name = "Wind modifier mask" , editor = "choice", default = 0, category = "Misc", items = const.WindModifierMaskComboItems, help = "Wind requires vertex noise in the entity material and the gofWarped flag in the object class.", entitydata = true, },
		{ id = "winds", editor = "buttons", default = false, category = "Misc", buttons = {
			{ name = "Stop wind", func = function() terrain.SetWindStrength(CurrentMap, point20, 0) end },
			{ name = "N", func = function() terrain.SetWindStrength(axis_x, 2048) end },
			{ name = "N (strong)", func = function() terrain.SetWindStrength(CurrentMap, axis_x, 4096) end },
			{ name = "E", func = function() terrain.SetWindStrength(axis_y, 2048) end },
			{ name = "E (strong)", func = function() terrain.SetWindStrength(CurrentMap, axis_y, 4096) end },
			{ name = "S", func = function() terrain.SetWindStrength(-axis_x, 2048) end },
			{ name = "S (strong)", func = function() terrain.SetWindStrength(CurrentMap, -axis_x, 4096) end },
			{ name = "W", func = function() terrain.SetWindStrength(-axis_y, 2048) end },
			{ name = "W (strong)", func = function() terrain.SetWindStrength(CurrentMap, -axis_y, 4096) end }, },
		},
		
		{ category = "Misc", id = "anim_components", name = "Anim components",
			editor = "nested_list", default = false, base_class = "AnimComponentWeight", inclusive = true, auto_expand = true, },
	},
}

function EntitySpecProperties:ExportEntityDataForSelf()
	local data = BasicEntitySpecProperties.ExportEntityDataForSelf(self)
	
	if self.anim_components and next(self.anim_components) then
		data.anim_components = table.map(self.anim_components, function(ac)
			local err, t = LuaCodeToTuple(TableToLuaCode(ac))
			assert(not err)
			return t
		end)
	end
	
	return data
end

function RebuildArtSpecConfig()
	if not rawget(_G, "ArtSpecConfig") then return end
	
	local ArtSets = table.invert(ArtSpecConfig.ArtSets)
	local Categories = table.invert(ArtSpecConfig.Categories)
	local SubCategories = {}
	for _, Category in ipairs(ArtSpecConfig.Categories) do
		SubCategories[Category] = table.invert(ArtSpecConfig[Category.."Categories"])
	end
	
	for id, preset in pairs(EntitySpecPresets) do
		if not preset.editor_exclude then
			if preset.editor_artset then
				ArtSets[preset.editor_artset] = true
			end
			if preset.editor_category then
				Categories[preset.editor_category] = true
			end
			table.set(SubCategories, preset.editor_category, preset.editor_subcategory, true)
		end
	end
	ArtSets.Common = nil
	ArtSpecConfig.ArtSets = table.keys(ArtSets, true)
	table.insert(ArtSpecConfig.ArtSets, 1, "Common")
	
	Categories.Common = nil
	ArtSpecConfig.Categories = table.keys(Categories, true)
	table.insert(ArtSpecConfig.Categories, 1, "Common")
	
	for Category, Categories in pairs(SubCategories) do
		Categories.Common = nil
		ArtSpecConfig[Category.."Categories"] = table.keys(Categories, true)
		table.insert(ArtSpecConfig[Category.."Categories"], 1, "Common")
	end
end

function OnMsg.DataChanged(classes)
	if classes and not classes.EntitySpec then
		return
	end
	RebuildArtSpecConfig()
end

local function ColorsNoEdit(self)
	return self.InheritColors or self:GetAvailableColors() == 0
end
	
DefineClass.EntitySpec = {
	__parents = { "PresetWithModdingSupport", "EntitySpecProperties", "PresetWithTags" },

	properties = {
		{ id = "asset_prototype", no_edit = not Libs.DevToolsPrivate, name = "Prototype", editor = "preset_id", default = "", preset_class = "EntitySpec", preset_group = "Prototypes", category = "Entity Specification" }, 
		{ id = "produced_by", no_edit = not Libs.DevToolsPrivate, name = "Produced By" , editor = "combo", default = "HaemimontGames", items = function() return ArtSpecConfig.EntityProducers end, category = "Entity Specification" },
		{ id = "status", no_edit = not Libs.DevToolsPrivate, name = "Production status", editor = "choice", default = statuses[1].id, items = statuses, category = "Entity Specification" },
		{ id = "placeholder", no_edit = not Libs.DevToolsPrivate, name = "Allow placeholder use", editor = "bool", default = false, category = "Entity Specification" },
		{ id = "estimate", no_edit = not Libs.DevToolsPrivate, name = "Estimate (days)", editor = "number", default = 1, category = "Entity Specification" },
		{ id = "LastChange", no_edit = not Libs.DevToolsPrivate, name = "Last change", editor = "text", default = "", translate = false, read_only = true, category = "Entity Specification" },
		-- { id = "inherit_mesh", name = "Inherit mesh", editor = "text", default = "mesh", category = "Entity Specification" },
		
		{ category = "Colorization", id = "AvailableColors", name = "Available Colors", editor = "number", default = 0, dont_save = true, read_only = true },
		{ category = "Colorization", id = "InheritColors", name = "Inherit Colors", editor = "preset_id", preset_class = "EntitySpec", default = false },
		{ category = "Colorization", id = "default_colors", name = "Default Colors", editor = "nested_obj", class = "NamelessColorPalette", default = false, no_edit = ColorsNoEdit, dont_save = ColorsNoEdit },
		{ category = "Colorization", id = "color_palettes", name = "Color Palettes", editor = "nested_list", class = "NamedColorPalette", default = false, no_edit = ColorsNoEdit, dont_save = ColorsNoEdit },
		
		-- Tags
		{ id = "editor_exclude", name = "Exclude from Map Editor", editor = "bool", default = false, category = "Map Editor" },
		{ id = "editor_artset", name = "Art set", editor = "combo", no_edit = editor_category_no_edit,
		  items = function() return ArtSpecConfig.ArtSets end, default = "Common", category = "Map Editor",
		},
		{ id = "editor_category", name = "Category", editor = "combo", no_edit = editor_category_no_edit,
		  items = function() return ArtSpecConfig.Categories end,  default = "Common", category = "Map Editor",
		},
		{ id = "editor_subcategory", name = "Subcategory", editor = "combo", horizontal = true, default = "Common", category = "Map Editor",
		  items = function(obj) return ArtSpecConfig[obj.editor_category.."Categories"] or empty_table end, no_edit = editor_subcategory_no_edit,
		},
		
		-- Misc
		{ id = "HasBillboard", name = "Billboard" , editor = "bool", default = false, category = "Misc", read_only = true, buttons = {{ name = "Rebake", func = "ActionRebake" }} },
		
		{ id = "name", name = "Name", editor = false, default = "NONE", read_only = true, dont_save = true, },
		{ id = "exportableToSVN", name = "Exportable to SVN", editor = "bool", default = true, category = "Entity Specification" },
		
		{ id = "Tools", editor = "buttons", default = false, category = "Entity Specification", buttons = {
			{ name = "List Files",   func = "ListEntityFilesButton"   },
			{ name = "List Files (ToDelete)",   func = "ListEntityFilesToDeleteButton"   },
			{ name = "Delete Files", func = "DeleteEntityFilesButton" }, },
		},
	},
	
	last_change_time = false,
	
	ContainerClass = "AssetSpec",
	GlobalMap = "EntitySpecPresets",
	GedEditor = "GedArtSpecEditor",
	EditorMenubarName = "Art Spec",
	EditorShortcut = "Ctrl-Alt-A",
	EditorMenubar = "Editors.Art",
	EditorCommentColor = "<color 128 128 0>",
	EditorIcon = "CommonAssets/UI/Icons/colour creativity palette.png",
	EditorRequireBinAssets = true,
	FilterClass = "EntitySpecFilter",
	PresetIdRegex = "^" .. EntityValidCharacters .. "*$",

	EditorName = "Art Spec",
	EditorSubmenu = "Assets",

	HasCompanionFile = true,
	is_source_data = true,
}

function OnMsg.GatherModItemDockedActions(obj, actions)
	if IsKindOf(obj, "AssetSpec") then
		local preset_class = g_Classes["SIE_ImportItem"]
		local class = preset_class.PresetClass or preset_class.class
		actions["PresetEditor"] = {
			name = "Open in " .. (preset_class.EditorMenubarName ~= "" and preset_class.EditorMenubarName or (class .. " editor")),
			rolloverText = "Open the importer for this asset.",
			op = "GedOpOpenImporter"
		}
	elseif IsKindOf(obj, "EntitySpec") then
		local preset_class = g_Classes["SIE_ImportItem"]
		local class = preset_class.PresetClass or preset_class.class
		actions["TestModItem"] = {
			name = "Test Entity",
			rolloverText = "Test",
			op = "GedOpTestModItem"
		}
	end
end

function EntitySpec:GetAvailableColors()
	return IsValidEntity(self.id) and ColorizationMaterialsCount(self.id) or 0
end

function EntitySpec:TestModItem(ged)
	if self.id == "" then return end
	
	self.mod:UpdateCode()
	DelayedLoadEntity(self.mod, self.id)
	WaitDelayedLoadEntities()
	Msg("BinAssetsLoaded") -- force entity-related structures reload - not needed for this visualization, but necessary to use this e.g. in a building a bit later
	ReloadLua()
	
	if not CurrentMap then
		ModLog("Entity testing only possible when a map is loaded")
		return
	end
	
	local obj = PlaceObject("Shapeshifter", nil, CurrentMap)
	obj:ChangeEntity(self.id)
	obj:SetPos(GetTerrainCursorXY(UIL.GetScreenSize()/2))
	if IsEditorActive() then
		EditorViewMapObject(obj, nil, true)
	else
		ViewObject(obj)
	end
end

function EntitySpec:GetEntity()
	return self.id
end

function EntitySpec:ExportEntityDataForSelf()
	local data = EntitySpecProperties.ExportEntityDataForSelf(self)
	
	if not self.editor_exclude then
		data.editor_artset = self.editor_artset ~= "" and self.editor_artset or nil
		data.editor_category = self.editor_category ~= "" and self.editor_category or nil
		data.editor_subcategory = self.editor_subcategory ~= "" and self.editor_subcategory or nil
	end
	
	local color_source = self.InheritColors and EntitySpecPresets[self.InheritColors] or self
	local palette = color_source.default_colors
	if next(palette) then
		data.default_colors = {
			palette:GetEditableColorizationMaterial1(),
			palette:GetEditableColorizationMaterial2(),
			palette:GetEditableColorizationMaterial3(),
		}
	end
	local color_palettes
	for _, palette in ipairs(color_source.color_palettes) do
		local palette_name = palette.ColorizationPalette or ""
		if palette_name ~= "" then
			local colors = {
				palette:GetEditableColorizationMaterial1(),
				palette:GetEditableColorizationMaterial2(),
				palette:GetEditableColorizationMaterial3(),
			}
			color_palettes = table.create_set(color_palettes, palette_name, colors)
		end
	end
	data.color_palettes = color_palettes
	
	if self.tags and next(self.tags) then
		data.tags = self.tags
	end
	if self.mod then 
		data.editor_artset = "Mods"
	end
	
	return data
end

function EntitySpec:GetHasBillboard()
	return table.find(hr.BillboardEntities, self.id)
end

function EntitySpec:ActionRebake()
	if table.find(hr.BillboardEntities, self.id) then
		BakeEntityBillboard(self.id)
	end
end

function EntitySpec:GetEditorViewPresetPrefix()
	return IsValidEntity(self.id) and "<color 0 128 0>" or self.exportableToSVN and "" or "<color 128 0 0>"
end

function EntitySpec:GetSaveFolder(save_in)
	if self.mod then
		return self.mod.content_path .. "SourceData/"
	end
	save_in = save_in or self:GetSaveIn()
	if save_in == "Common" then
		return string.format("CommonAssets/Spec/")
	else
		return string.format("svnAssets/Spec/")
	end
end

function OnMsg.ClassesBuilt()
	if not next(Presets.EntitySpec) and Platform.developer then
		for idx, file in ipairs(io.listfiles("CommonAssets/Spec", "ArtSpec*.lua")) do
			LoadPresets(file)
		end
		for idx, file in ipairs(io.listfiles("svnAssets/Spec", "ArtSpec*.lua")) do
			LoadPresets(file)
		end
	end
end

function EntitySpec:GenerateUniquePresetId(name)
	local id = name or self.id
	if not EntitySpecPresets[id] then
		return id
	end
	
	local new_id
	local n = 0
	local id1, n1 = id:match("(.*)_(%d+)$")
	if id1 and n1 then
		id, n = id1, tonumber(n1)
	end
	repeat
		n = n + 1
		new_id = string.format("%s_%02d", id, n)
	until not EntitySpecPresets[new_id]
	return new_id
end

function EntitySpec:GetSavePath(save_in, group)
	save_in = save_in or self.save_in or ""

	local folder = self:GetSaveFolder(save_in)
	if not folder then return end
	if save_in == "" then save_in = "base" end
	if string.starts_with(save_in, "Mod/") then
		save_in = "mod"
	end
	return string.format("%sArtSpec-%s.lua", folder, save_in)
end

function EntitySpec:GetLastChange()
	return self.last_change_time and os.date("%Y-%m-%d %a", self.last_change_time) or ""
end

function EntitySpec:GetCreationTime() -- the time is was marked as Ready in the art spec
	return self.status == "Ready" and self.last_change_time
end

function EntitySpec:GetModificationTime() -- the latest modification time as per the file system
	self:EditorData().entity_files = self:EditorData().entity_files or GetEntityFiles(self.id)
	local max = 0
	for _, file_name in ipairs(self:EditorData().entity_files) do
		max = Max(max, GetAssetFileModificationTime(file_name))
	end
	return max
end

function EntitySpec:ForEachImportItem(callback, ...)
	local assetspec_to_imitem = SIE_ImportItem:SyncImportItemsWithArtSpecEntity(self, self.id, false)
	for assetspec, items in pairs(assetspec_to_imitem) do
		for _, imitem in ipairs(items) do
			callback(imitem, assetspec)
		end
	end
end

function EntitySpec:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "status" then
		self.last_change_time = os.time(os.date("!*t"))
	elseif prop_id == "editor_exclude" then
		self.editor_artset = nil
		self.editor_category = nil
		self.editor_subcategory = nil
	elseif prop_id == "editor_category" then
		self.editor_subcategory = nil
	elseif prop_id == "wind_axis" or prop_id == "wind_radial" or prop_id == "wind_modifier_strength" or prop_id == "wind_modifier_mask" then
		local axis, radial, strength, mask = GetEntityWindParams(self.id)
		SetEntityWindParams(self.id, -1, self.wind_axis or axis, self.wind_radial or radial, self.wind_modifier_strength or strength, self.wind_modifier_mask or mask)
		DelayedCall(nil, 300, RecreateRenderObjects)
	elseif prop_id == "debris_list" then
		local list_item = Presets.DebrisList.Default[self.debris_list]
		if list_item then
			local classes_weights = list_item.debris_list
			self.debris_classes = {}
			for _, entry in ipairs(classes_weights) do
				local class_weight = DebrisWeight:new{DebrisClass = entry.DebrisClass, Weight = entry.Weight}
				table.insert(self.debris_classes, class_weight)
			end
		else
			self.debris_classes = false
		end
		GedObjectModified(self.debris_classes)
		GedObjectModified(self)
	elseif prop_id == "debris_classes" then
		if not self.debris_classes or #self.debris_classes == 0 then
			self.debris_list = ""
			self.debris_classes = false
		end
	elseif prop_id == "Id" then
		local new_value = self.id
		self.id = old_value
		self:ForEachImportItem(function(imitem)
			imitem.Entity = new_value
			imitem:UpdateReadOnlyPresetProperties(true)
			imitem:MarkDirty()
		end)
		self.id = new_value
		ObjModified(Presets.SIE_ImportItem)
	elseif prop_id == "InheritColors" or prop_id == "default_colors" or prop_id == "color_palettes" then
		EntityData[self.id] = self:ExportEntityDataForSelf()
		DelayedCall(CurrentMap, 50, ApplyLatestColorPalettes)
	elseif prop_id == "class_parent" then
		entity_classes = false
	end
	self:EditorData().entity_files = nil
end

function EntitySpec:SortSubItems()
	table.sort(self, function(a, b) if a.class == b.class then return a:Less(b) else return a.class < b.class end end)
end

function EntitySpec:PostLoad()
	if IsValidEntity(self.id) then
		SetEntityWindParams(self.id, -1, self.wind_axis, self.wind_radial, self.wind_modifier_strength, self.wind_modifier_mask)
	end
	local palette = self.default_colors
	if palette and not IsKindOf(palette, "NamelessColorPalette") then
		self.default_colors = NamelessColorPalette:new(palette)
	end
	self:SortSubItems()
end

function EntitySpec:GetError()
	local has_mesh, has_state
	for _, asset_spec in ipairs(self) do
		has_mesh = has_mesh or asset_spec.class == "MeshSpec"
		has_state = has_state or asset_spec.class == "StateSpec"
	end
	if not has_mesh then
		return "Entity should have a MeshSpec"
	elseif not has_state then
		return "Entity should have a StateSpec"
	end
	
	if self.editor_artset == "" and not editor_artset_no_edit(self) then
		return "Please specify art set."
	elseif self.editor_category == "" and not editor_category_no_edit(self) then
		return "Please specify entity category."
	elseif self.editor_subcategory == "" and not table.find(ArtSpecConfig[self.editor_category .. "Categories"], self.editor_subcategory) and not editor_subcategory_no_edit(self) then
		return "Please specify entity subcategory."
	end
	
	if self.editor_category == "Decal" then
		local inherits_decal
		for class_name in self.class_parent:gmatch("([^,]+),*%s*") do
			if IsKindOf(g_Classes[class_name], "Decal") then
				inherits_decal = true
				break
			end
		end

		if not inherits_decal then
			return "This entity is in the Decal category, but does not inherit the Decal class."
		end
	end
	
	local errors = {}
	
	for _, spec in ipairs(self) do
		errors[#errors + 1] = spec:GetError()
	end
	
	if self.group == "Prototypes" then
		if self.exportableToSVN then
			errors[#errors+1] = "Prototype EntitySpecs must not be exportable to Subversion"
		end
		if self.save_in ~= "future" then
			errors[#errors+1] = "Prototype EntitySpecs must be saved in future DLC"
		end
	end

	if next(errors) then
		return table.concat(errors, "\n")
	end
end

function EntitySpec:Getname()
	return self.id
end

function EntitySpec:GetMeshSpec(meshName)
	for _, spec in ipairs(self) do
		if spec:IsKindOf("MeshSpec") and spec.name == meshName then
			return spec
		end
	end
	return false
end

function EntitySpec:OnEditorSelect(selected, ged)
	OnArtSpecSelectObject(self, selected)
end

function EntitySpec:GetSpecSubitems(spec_type, inherit, exclude)
	-- go up the entity spec hierarchy to get inherited states and meshes
	local t, es = {}, self
	while es do
		for _, spec in ipairs(es) do
			if spec.class == spec_type and (not exclude or spec ~= exclude) then
				t[spec.name] = t[spec.name] or spec
			end
		end
		if not inherit then break end
		es = EntitySpecPresets[es.inherit_entity]
	end
	return t
end

function EntitySpec:GetInheritedSpec(clb)
	local es = self
	local last_found_spec = false
	local last_found_es = false
	while es do
		for _, spec in ipairs(es) do
			if clb(spec) then
				last_found_spec = spec
				last_found_es = es
			end
		end
		es = EntitySpecPresets[es.inherit_entity]
	end
	return last_found_spec, last_found_es
end

function EntitySpec:ExportEntityProducers()
	local map = { }
	ForEachPreset("EntitySpec", function(preset, group, filters)
		if preset.save_in == "Common" then return end
		if preset.mod then return end
		map[preset.id] = preset.produced_by
	end)
	local content = ValueToLuaCode(map, nil, pstr("return ", 256*1024))
	local path = "svnAssets/Spec/EntityProducers.lua"
	AsyncStringToFile(path, content)
	SVNAddFile(path)
	return true
end

function EntitySpec:GenerateCompanionFileCode(code, key)
	local entity_data = self:ExportEntityDataForSelf()
	if next(entity_data) then
		code:append("EntityData[\"", self.id, "\"] = ")
		code:appendt(entity_data)
		code:append("\n")
	end
end

function EntitySpec:GetCompanionFileSavePath(path)
	local location = string.match(path, "ArtSpec%-([^%.]+)")
	if location == "base" then
		path = "Lua/_EntityData.generated.lua"
	elseif location == "Common" then
		path = "CommonLua/_EntityData.generated.lua"
	elseif location == "mod" then
		local mod = IsModPath(path)
		assert(mod)
		if mod then
			path = "Mod/" .. mod .. "/Code/_EntityData.generated.lua"
		end
	elseif location then
		path =  string.format("svnProject/Dlc/%s/Code/_EntityData.generated.lua", location)
	else
		assert(false, "Failed to choose _EntityData location")
	end
	return path
end


function EntitySpec:GetSaveFileHeader(key, save_in)
	local generated = Preset.GetSaveFileHeader(self, key)
	if save_in == "Common" then
		generated:append("EntityData = {}\nif Platform.ged then return end\n")
	else
		generated:append("if Platform.ged then return end\n")
	end
	return generated
end

function EntitySpec:ExportEntityData()
	local entities_by_dlc = {
		["Common"] = pstr("EntityData = {}\nif Platform.ged then return end\n"),
		[""] = pstr("if Platform.ged then return end\n")
	}
	
	ForEachPreset(EntitySpec, function(es)
		local entity_data = es:ExportEntityDataForSelf()
		if next(entity_data) and not es.mod then
			local save_in = es.save_in or ""
			entities_by_dlc[save_in] = entities_by_dlc[save_in] or pstr("")
			local dlc_pstr = entities_by_dlc[save_in]
			dlc_pstr:append("EntityData[\"", es.id, "\"] = ")
			dlc_pstr:appendt(entity_data)
			dlc_pstr:append("\n")
		end
	end)
	
	for dlc, data in pairs(entities_by_dlc) do
		local path
		if dlc == "Common" then
			path = "CommonLua/_EntityData.generated.lua"
		elseif dlc ~= "" then
			path = string.format("svnProject/Dlc/%s/Code/_EntityData.generated.lua", dlc)
		else
			path = "Lua/_EntityData.generated.lua"
		end
		if #data > 0 then
			local err = SaveSVNFile(path, data)
			if err then return not err end
		else
			SVNDeleteFile(path)
		end
	end
	return true
end

function EntitySpec:SaveAll(...)
	self:SortPresets()
	
	local SaveFailed = function()
		print("Export failed")
	end
	
	if not self:ExportEntityProducers() then SaveFailed() return end
	
	-- force saving ArtSpec-base.lua every time
	local base_file_path = "svnAssets/Spec/ArtSpec-base.lua"
	local prev_dirty_status = g_PresetDirtySavePaths[base_file_path]
	g_PresetDirtySavePaths[base_file_path] = "EntitySpec"
	
	Preset.SaveAll(self, ...)

	SIE_ImportItem:SaveAll()
	
	g_PresetDirtySavePaths[base_file_path] = prev_dirty_status
end

function EntitySpec:OnEditorNew(parent, ged, is_paste, old_id)
	if not is_paste then
		self[1] = MeshSpec:new{ name = "mesh" }
		self[2] = StateSpec:new{ name = "idle", mesh = "mesh" }
	end
	
	self.last_change_time = os.time(os.date("!*t"))
	
	if is_paste and old_id then
		local new_id = self.id
		self.id = old_id
		self:ForEachImportItem(function(imitem)
			local copy = PropertyObject.Clone(imitem) -- does not clone selectors, but keeps the properties
			copy.Entity = new_id
			copy:UpdateReadOnlyPresetProperties(true)
			copy:MarkDirty()
		end)
		self.id = new_id
	end
end

function EntitySpec:OnEditorDelete(parent, ged)
	self:DeleteEntityFiles()
end

function EntitySpec:EditorContext()
	local context = Preset.EditorContext(self)
	table.remove_value(context.classes, "AssetSpec")
	return context
end

function EntitySpec:GetAnimRevision(entity, anim)
	local anim_name = GetEntityAnimName(entity, anim) or ""
	if anim_name == "" then return 0 end
	return GetAssetFileRevision("Animations/" .. anim_name)
end

function EntitySpec:GetEntityFiles(entity_id, exclude_referenced_by_other_entities)
	entity_id = entity_id or self.id
	local entFiles = GetEntityFiles(entity_id)
	
	local filteredEntFiles = {}
	if exclude_referenced_by_other_entities then
		local file_to_entities = EntitySpec:GetEntityFilesToEntityMap(entity_id)
		for _, file in ipairs(entFiles) do
			local entities = file_to_entities[file]
			assert(#entities >= 1)
			if #entities == 1 and entities[1] == entity_id then
				table.insert(filteredEntFiles, file)
			end
		end
	else
		filteredEntFiles = entFiles
	end


	local existing, non_existing = {}, {}
	for _, ef in ipairs(filteredEntFiles) do
		table.insert(io.exists(ef) and existing or non_existing, ef)
	end
	return existing, non_existing, entFiles, filteredEntFiles
end

function GetEntityFolders()
	return {"Entities/"}
end

local function VisitDependentRes(path, visited)
	visited = visited or {}
	if visited[path] then
		return
	end
	visited[path] = true

	local res = ResourceManager.LoadToolResource(ResourceManager.GetResourceID(path))
	if not res:HasObject() then
		return "Failed to load resource ".. path
	end
	
	local resIDs = res:GetDependentIDs()
	for _, resID in ipairs(resIDs) do
		local resName = ResourceManager.GetResourceIDAsString(resID)
		VisitDependentRes(resName, visited)
	end

	res:ReleaseRef()
end

local function ToolEntityFiles(path, visited)
	local ent = SceneDesc.LoadEntityPersist(path)
	if not ent then
		return "Failed to load entity persist"
	end
	ent = ent()
	
	visited = visited or {}

	local entity_resources = {}
	for _, meshDesc in ipairs(ent.meshDescriptions) do
		for _, lod in ipairs(meshDesc.lods) do
			for _, meshMat in ipairs(lod.meshes_data) do
				entity_resources[meshMat.mesh] = true
				entity_resources[meshMat.material] = true
			end
		end
	end
	
	for _, state in ipairs(ent.states) do
		if state.anim ~= "" then
			entity_resources[state.anim] = true
		end
	end
	
	local err = false
	for path in pairs(entity_resources) do
		local new_err = VisitDependentRes(path, visited)
		if not err and new_err then
			err = new_err
		end
	end
	return err, entity_resources -- contains direct refs only. All are in visited
end

function GetEntityFilesPrecise(entity_id, force_use_tools_resources, visited)
	local loaded = AreBinAssetsLoaded()
	if loaded and IsValidEntity(entity_id) and not force_use_tools_resources then
		local files = GetEntityFiles(entity_id) -- Uses runtime resources
		for _, file in ipairs(files) do
			visited[file] = true
		end
		return false
	else
		local folders = GetEntityFolders()
		for _, folder in ipairs(folders) do
			local path = folder .. "/" .. entity_id .. ".entjson"
			if io.exists(path) then
				return ToolEntityFiles(path, visited)
			end
		end
		return "entity not found"
	end
end

function EntitySpec:GetEntityFilesToEntityMap(incl_id)
	local files = {}
	local function process_entity_id(entity_id)
		local ef_list = GetEntityFiles(entity_id)
		for _, file in ipairs(ef_list) do
			local entlist = files[file]
			if not entlist then
				entlist = {}
				files[file] = entlist
			end
			table.insert_unique(entlist, entity_id)
		end
	end
	ForEachPreset("EntitySpec", function(entity)
		process_entity_id(entity.id)
	end)
	if incl_id then
		process_entity_id(incl_id)
	end
	return files
end

function EntitySpec:ListEntityFiles(ged, exclude_shared)
	local entity = self.id
	local status = not IsValidEntity(entity) and "-> Invalid!" or ""

	local existing, non_existing = self:GetEntityFiles(entity, exclude_shared)
	existing = table.map(existing, ConvertToOSPath)
	non_existing = table.map(non_existing, ConvertToOSPath)
	
	local output = {}
	table.sort(existing)
	table.iappend(output, existing)
	if #non_existing > 0 then
		output[#output + 1] = "\nMissing, but referenced and/or mandatory files:"
		table.sort(non_existing)
		table.iappend(output, non_existing)
	end
	output[#output + 1] = string.format("\nTotal files: %d present and %d non-existent", #existing, #non_existing)
	ged:ShowMessage(string.format("Files for entity: '%s' %s", entity, status), table.concat(output, "\n"))
end

function EntitySpec:ListEntityFilesToDeleteButton(root, prop_id, ged)
	self:ListEntityFiles(ged, "exclude_shared")
end

function EntitySpec:ListEntityFilesButton(root, prop_id, ged)
	self:ListEntityFiles(ged, not "exclude_shared")
end

function EntitySpec:DeleteEntityFilesButton(root, prop_id, ged)
	local result = ged:WaitQuestion("Confirm Deletion", "Delete all exported files for this entity?", "Yes", "No")
	if result ~= "ok" then
		return
	end
	CreateRealTimeThread(EntitySpec.DeleteEntityFiles, self)
end

function EntitySpec:DeleteEntityFiles(id)
	id = id or self.id
	print(string.format("Deleting '%s' entity files...", id))

	local existing, nonexisting, inclfiles, exclfiles = self:GetEntityFiles(id, "exclude_shared")
	print(string.format("Entity '%s references %s files. Only %s of them are referenced only by this entity and will be deleted.",
		id, #inclfiles, #exclfiles))
	SuspendFileSystemChanged("DeleteEntityFiles")
	SVNDeleteFile(existing)
	ResumeFileSystemChanged("DeleteEntityFiles")
	print("Done")
end

function GedOpCleanupObsoleteAssets(ged, target, type)
	CreateRealTimeThread(EntitySpec.CleanupObsoleteAssets, EntitySpec, ged)
end

if FirstLoad then
	CheckEntityUsageThread = false
end

function CheckEntityUsage(ged, obj, selection)
	DeleteThread(CheckEntityUsageThread)
	CheckEntityUsageThread = CreateRealTimeThread(function()
		local selected_specs = obj.__objects or {obj}
		local entities = {}
		for i, preset in ipairs(selected_specs) do
			entities[i] = preset.id
		end
		if #entities == 0 then
			return
		end
		local all_files = {}
		local function AddSourceFiles(path)
			local err, files = AsyncListFiles(path, "*.lua", "recursive")
			if not err then
				table.iappend(all_files, files)
			end
		end
		AddSourceFiles("CommonLua")
		AddSourceFiles("Lua")
		AddSourceFiles("Data")
		AddSourceFiles("Dlc")
		AddSourceFiles("Maps")
		AddSourceFiles("Tools")
		AddSourceFiles("svnAssets/Spec")
		AddSourceFiles("CommonAssets/Spec")
		if #entities == 1 then
			print("Search for entity", entities[1], "in", #all_files, "files...")
		elseif #entities < 4 then
			print("Search for entities", table.concat(entities, ", "), "in", #all_files, "files...")
		else
			print("Search", #entities, "entities in", #all_files, "files...")
		end
		Sleep(1)
		local string_to_files = SearchStringsInFiles(entities, all_files)
		local filename = "AppData/EntityUsage.txt"
		local err = AsyncStringToFile(filename, TableToLuaCode(string_to_files))
		if err then
			print("Failed to save report:", err)
			return
		end
		print("Report saved to:", ConvertToOSPath(filename))
		OpenTextFileWithEditorOfChoice(filename)
	end)
end

function CollectAllReferencedAssets()
	local existing_assets = {}
	local non_ref_entities = {}
	-- collecting all used assets 
	for entity_name in pairs(GetAllEntities()) do
		local entity_specs = GetEntitySpec(entity_name, "expect_missing") 
		if entity_specs then
			local existing = EntitySpec:GetEntityFiles(entity_name)
			for _, asset in ipairs(existing) do 
				local folder = asset:match("(Materials)/") or asset:match("(Animations)/") or asset:match("(Meshes)/") or asset:match("(Textures.*)/")
				if folder then 
					existing_assets[folder] = existing_assets[folder] or {}
					local asset_name = asset:match(folder.."/(.*)")
					local ref_folder = existing_assets[folder]
					ref_folder[asset_name] = "exists"
				end
			end
		else
			non_ref_entities[#non_ref_entities + 1] = entity_name
		end
	end

	return existing_assets, non_ref_entities
end

function EntitySpec:CleanupObsoleteAssets(ged)
	local result = ged:WaitQuestion("Confirm Deletion", "Cleanup all unreferenced art assets from entitites?", "Yes", "No")
	if result ~= "ok" then return end
	
	SuspendFileSystemChanged("CleanupObsoleteAssets")
	PauseInfiniteLoopDetection("CleanupObsoleteAssets")
	
	local existing_assets, non_ref_entities = CollectAllReferencedAssets()

	-- delete all non existent entities
	for _, name in ipairs(non_ref_entities) do
		EntitySpec:DeleteEntityFiles(name)
	end
	-- checking folders and deleting non used assets
	local assets = {
		"Materials", 
		"Animations",
		"Meshes", 
		"Textures",
	}
	
	local to_delete = {}
	for _, asset_type in ipairs(assets) do 
		local assets_list = {}
		local entity_assets = existing_assets[asset_type]
		if asset_type == "Textures" then
			local texture_ids = {}
			for asset,_ in pairs(entity_assets) do
				local id = asset:match("(.*).dds")
				texture_ids[id] = "exists"
			end
			table.iappend(assets_list, io.listfiles("svnAssets/Bin/win32/Textures", "*.dds", "non recursive"))
			table.iappend(assets_list, io.listfiles("svnAssets/Bin/win32/Fallbacks/Textures", "*.dds", "non recursive"))
			
			for _, asset in ipairs(assets_list) do 
				local asset_id = asset:match("Textures.*/(%d*)")
				if not texture_ids[asset_id] then 
					table.insert(to_delete, asset)
				end		
			end		
		else
			assets_list = io.listfiles("svnAssets/Bin/Common/" ..asset_type)
			for _, asset in ipairs(assets_list) do 
				local asset_name = asset:match(asset_type..".*/(.*)$")
				if not entity_assets[asset_name] then 
					table.insert(to_delete, asset)
				end		
			end		
		end
	end
	
	SVNDeleteFile(to_delete)
	
	print(string.format("Deleted entities: %d, deleted resources: %d", #non_ref_entities, #to_delete))
	
	ResumeInfiniteLoopDetection("CleanupObsoleteAssets")
	ResumeFileSystemChanged("CleanupObsoleteAssets")
end

function GedOpDeleteEntitySpecs(ged, presets, selection)
	local res = ged:WaitQuestion("Confirm Deletion", "Delete the selected entity specs and all exported files?", "Yes", "No")
	if res ~= "ok" then return end
	return GedOpPresetDelete(ged, presets, selection)
end

function GetEntitySpec(entity, expect_missing)
	if not IsValidEntity(entity) then
		assert(expect_missing, string.format("No such entity '%s'!", entity))
		return false
	end
	local spec = EntitySpecPresets[entity]
	assert(spec or expect_missing, string.format("Entity '%s' not found in ArtSpec!", entity))
	return spec
end

function GetStatesFromCategory(entity, category, walked_entities)
	if not category or category == "All" then
		return GetStates(entity)
	end
	walked_entities = walked_entities or {}
	if not walked_entities[entity] then
		walked_entities[entity] = true
	else
		return {}
	end
	if not table.find(ArtSpecConfig.ReturnAnimationCategories, category) then
		assert(false, string.format("No such animation category - '%s'!", category))
		return GetStates(entity)
	end
	local entity_spec = EntitySpecPresets[entity] or GetEntitySpec(entity)
	if not entity_spec then return {} end
	local states = {}
	if entity_spec.inherit_entity ~= "" then
		local inherited_states = GetStatesFromCategory(entity_spec.inherit_entity, category, walked_entities)
		for i = 1, #inherited_states do
			if not table.find(states, inherited_states[i]) then
				states[#states + 1] = inherited_states[i]
			end
		end
	end
	for i = 1, #entity_spec do
		local spec = entity_spec[i]
		if spec.class == "StateSpec" and spec.category == category then
			if not table.find(states, spec.name) then
				states[#states + 1] = spec.name
			end
		end
	end
	return states
end

function GetStatesFromCategoryCombo(entity, category, ignore_underscore, ignore_error_states)
	local IsErrorState, GetStateIdx = IsErrorState, GetStateIdx
	local states = {}
	for _, state in ipairs(GetStatesFromCategory(entity, category)) do
		local is_error_state = IsErrorState(entity, GetStateIdx(state))
		if (not ignore_underscore or not state:starts_with("_")) 
			and (not ignore_error_states or not is_error_state)
		then
			if is_error_state then
				states[#states + 1] = state .. " *"
			else
				states[#states + 1] = state
			end
		end
	end
	table.sort(states)
	return states
end

----- Filtering

DefineClass.EntitySpecFilter = {
	__parents = { "GedFilter" },
	
	properties = {
		{ id = "Class", editor = "combo", default = "", items = PresetsPropCombo("EntitySpec", "class_parent", "") },
		{ id = "NotOfClass", editor = "combo", default = "", items = PresetsPropCombo("EntitySpec", "class_parent", "") },
		{ id = "Category", editor = "choice", default = "", items = function() return table.iappend({""}, ArtSpecConfig.Categories) end },
		{ id = "produced_by", name = "Produced by", editor = "combo", default = "", items = function() return table.iappend({""}, ArtSpecConfig.EntityProducers) end, },
		{ id = "status", name = "Production status", editor = "choice", default = "", items = function() return table.iappend({{id = ""}}, statuses) end },
		{ id = "MaterialType", editor = "preset_id", default = "", preset_class = "ObjMaterial" },
		{ id = "OnCollisionWithCamera", editor = "choice", items = { "", "no action", "become transparent", "repulse camera" }, default = "", no_edit = NoCameraCollision },
		{ id = "fade_category", name = "Fade Category" , editor = "choice", items = FadeCategoryComboItems, default = "", },
		{ id = "HasBillboard", name = "Billboard" , editor = "choice", default = "", items = { "", "yes", "no" } },
		{ id = "HasCollision", name = "Collision" , editor = "choice", default = "any", items = { "any", "has collision", "has no collision" } },
		{ id = "ExportableToSVN", name = "Exportable to SVN", editor = "choice", default = "true", items = { "", "true", "false" } },
		{ id = "Exported", name = "Is exported", editor = "choice", default = "", items = { "", "yes", "no" } },
		{ id = "FilterStateSpecDlc", name = "DLC", editor = "choice", default = false, items = DlcCombo{text = "Any", value = false} },
		{ id = "Colorizable", name = "Colorizable", editor = "choice", default = "", items = { "", true, false } },
	},
	
	billboard_entities = false,
}

function EntitySpecFilter:Init()
	self.billboard_entities = table.invert(hr.BillboardEntities)
end

function EntitySpecFilter:FilterObject(o)
	if not IsKindOf(o, "EntitySpec") then
		return true
	end
	if self.Class ~= "" and not string.find_lower(o.class_parent, self.Class) then
		return false
	end
	if self.NotOfClass ~= "" and string.find_lower(o.class_parent, self.NotOfClass) then
		return false
	end
	if self.Category ~= "" and o.editor_category ~= self.Category then
		return false
	end
	if self.produced_by ~= "" and o.produced_by ~= self.produced_by then
		return false
	end
	if self.status ~= "" and o.status ~= self.status then
		return false
	end
	if self.MaterialType ~= "" and o.material_type ~= self.MaterialType then
		return false
	end
	if not NoCameraCollision and self.OnCollisionWithCamera ~= "" and o.on_collision_with_camera ~= self.OnCollisionWithCamera then
		return false
	end
	if self.fade_category ~= "" and o.fade_category ~= self.fade_category then
		return false
	end
	if self.ExportableToSVN ~= "" and o.exportableToSVN ~= (self.ExportableToSVN == "true") then
		return false
	end
	local entity = o.id
	local entities = GetAllEntitiesCached()
	local exported = entities[entity]
	if self.Exported == "yes" and not exported or self.Exported == "no" and exported then
		return false
	end
	if self.HasBillboard == "yes" and not self.billboard_entities[entity] or self.HasBillboard == "no" and self.billboard_entities[entity] then
		return false
	end
	if self.HasCollision ~= "any" then
		local has_collision = (exported and HasColliders(entity)) and "has collision" or "has no collision"
		if self.HasCollision ~= has_collision then
			return false
		end
	end
	if self.Colorizable ~= "" then
		local colorizable = o:GetAvailableColors() > 0
		if self.Colorizable ~= colorizable then
			return false
		end
	end
	if self.FilterStateSpecDlc ~= false and 
		((o.class == "EntitySpec" and o.save_in ~= self.FilterStateSpecDlc) or
		(o.class == "StateSpec" and o.save_in ~= self.FilterStateSpecDlc)) then
		return false
	end
	return true
end

function EntitySpecFilter:TryReset(ged, op, to_view)
	return false
end


----- Preview entities from the selected entity specs

if FirstLoad then
	ArtSpecEditorPreviewObjects = {}
end

function OnMsg.GedPropertyEdited(ged_id, obj, prop_id, old_value)
	local gedApp = GedConnections[ged_id]
	if gedApp and gedApp.app_template == EntitySpec.GedEditor then
		if prop_id:find("Editable", 1, true) then -- quick way to see whether a colorization property is edited
			for _, o in ipairs(ArtSpecEditorPreviewObjects) do
				if IsValid(o) then
					o:SetColorsFromTable(obj)
				end
			end
		end
	end	
end

function EntitySpec:OnDataUpdated()
	if rawget(_G,  "SIE_ImportItem") then
		SIE_ImportItem:SyncImportItemsWithArtSpec()
	end
end

function OnArtSpecSelectObject(entity_spec, selected)
	if not CurrentMap then return end

	-- delete old objects
	local objs = ArtSpecEditorPreviewObjects
	DoneObjects(objs, true)
	
	if not selected or IsTerrainEntityId(entity_spec.id) then return end
	
	if selo() and selo():GetEntity() == entity_spec.id then
		local ptEye, ptLookAt = GetCamera()
		ViewObject(selo(), ptEye:Dist(ptLookAt))
		return
	end

	-- create new objects, assign points starting at (0, 0)
	local all_names = { entity_spec.id }
	local _, _, base_name = entity_spec.id:find("(.*)_%d%d$")
	if base_name then
		local i = 1
		local name = string.format("%s_%02d", base_name, i)
		local names = {}
		while EntitySpecPresets[name] do
			names[#names + 1] = name
			i = i + 1
			name = string.format("%s_%02d", base_name, i)
		end
		if names[1] then
			all_names = names
		end
	end
	
	local positions
	local first_bbox, last_bbox
	local direction = Rotate(camera.GetDirection(), 90 * 60):SetZ(0)
	for _, name in ipairs(all_names) do
		if IsValidEntity(name) then
			local obj = Shapeshifter:new(nil, CurrentMap)
			obj:SetHeat(255)
			obj:ChangeEntity(name)
			obj:ClearEnumFlags(const.efApplyToGrids)
			obj:ApplyColorizationPaletteByName()
			AutoAttachObjects(obj)
			obj:SetWarped(true)
			
			local bbox = obj:GetEntityBBox("idle")
			if positions then
				positions[#positions + 1] = positions[#positions] + SetLen(direction, last_bbox:sizey() / 2 + bbox:sizey() / 2 + 1 * guim)
			else
				first_bbox = bbox
				positions = { point(0, 0) }
			end
			last_bbox = bbox
			objs[#objs + 1] = obj
			
			local text = ProcText:new({Text = name}, CurrentMap)
			objs[#objs + 1] = text
		end
	end
	if #objs == 0 then
		return
	end
	
	-- set positions centered at the center of the screen
	local angle = CalcOrientation(direction) + 90 * 60
	local central_point = GetTerrainGamepadCursor():SetInvalidZ() - positions[#positions] / 2
	local bottom_point, top_point = GetTerrainGamepadCursor(), GetTerrainGamepadCursor()
	for i = 1, #objs / 2 do
		local obj = objs[i * 2 - 1]
		local bbox = obj:GetEntityBBox("idle")
		local pos = positions[i] + central_point
		local objPos = pos:SetTerrainZ(obj) - point(0, 0, bbox:minz() + guic / 10)
		obj:SetPos(objPos)
		obj:SetAngle(angle)
		objs[i * 2]:SetPos(pos:SetTerrainZ(obj))
		if objPos:z() - bbox:sizez() < top_point:z() then
			top_point = objPos - point(0, 0, bbox:sizez())
		end
	end	
	
	-- set camera "look at" position to the central point
	local ptEye, ptLookAt = GetCamera()
	local ptMoveVector = GetTerrainGamepadCursor() - ptLookAt
	ptEye, ptLookAt = ptEye + ptMoveVector, ptLookAt + ptMoveVector
	SetCamera(ptEye, ptLookAt)
	
	-- measure objects total screen width against screen size, and adjust camera to fit all of them
	CreateRealTimeThread(function()
		WaitNextFrame(3)
		if IsValid(objs[1]) and IsValid(objs[#objs - 1]) then
			local _, first_pos  = GameToScreen(objs[1]        :GetPos() - SetLen(direction, first_bbox:sizey() / 2))
			local _, last_pos   = GameToScreen(objs[#objs - 1]:GetPos() + SetLen(direction,  last_bbox:sizey() / 2))
			local _, bottom_pos = GameToScreen(bottom_point)
			local _, top_pos    = GameToScreen(top_point)
			local objectsWidth  = last_pos:x() - first_pos:x()
			local objectsHeight = top_pos:y() - bottom_pos:y()
			local w = MulDivRound(UIL.GetScreenSize():x(), 70, 100)
			local h = MulDivRound(UIL.GetScreenSize():y(), 25, 100)
			if objectsWidth > w or objectsHeight > h then
				local backDirection = ptEye - ptLookAt
				local len = Max(backDirection:Len() * objectsWidth / w, backDirection:Len() * objectsHeight / h)
				SetCamera(ptLookAt + SetLen(backDirection, len), ptLookAt)
			end
		end
	end)
end

function GetEntityStateWithMesh(entity, meshRef)
	for _,stateIdx in ipairs(EnumValidStates(entity)) do
		if GetStateMeshRef(entity, stateIdx) == meshRef then
			return stateIdx
		end
	end
	return nil
end

-- returns table of errors, or nil if none
function EntitySpec:ValidateMeshes()
	local errors = {}
	local function report_error(...)
		errors[#errors+1] = string.format(...)
	end
	
	local prototype_spec = self.asset_prototype and Presets.EntitySpec.Prototypes[self.asset_prototype]
	
	local mesh_specs = {}
	
	for _, sub_spec in ipairs(prototype_spec) do
		if sub_spec:IsKindOf("MeshSpec") then
			mesh_specs[sub_spec.name] = { prototype_spec = sub_spec }
		end
	end

	for _, sub_spec in ipairs(self) do
		if sub_spec:IsKindOf("MeshSpec") then
			mesh_specs[sub_spec.name] = mesh_specs[sub_spec.name] or {}
			mesh_specs[sub_spec.name].own_spec = sub_spec
		end
	end
	
	for mesh_name, mesh_spec in sorted_pairs(mesh_specs) do
		local max_lods = Max(#table.get(mesh_spec, "own_spec", "lod_limits"), #table.get(mesh_spec, "prototype_spec", "lod_limits"), 1)
		local meshState = GetEntityStateWithMesh(self.id, mesh_name)
		if not meshState then
			report_error("Entity '%s' has no states with mesh '%s'", self.id, mesh_name)
		else
			for lod = 1, max_lods do
				local meshData = GetStateLODMeshData(self.id, meshState, lod - 1)
				if #meshData == 0 then
					report_error("Mesh '%s' missing LOD %d", mesh_name, lod-1)
				else
					local lodVerts = 0
					for _,md in ipairs(meshData) do
						local meshId = ResourceManager.GetResourceID(md.mesh)
						local meshProps = GetRenderMeshProperties(meshId)
						if not meshProps then
							report_error("Mesh '%s' is missing mesh data entry with mesh id '%s'", mesh_name, md.mesh)
						else
							lodVerts = lodVerts + meshProps.NumVertices
						end
					end
			
					local lod_limit = table.get(mesh_spec, "own_spec", "lod_limits", lod)
					if not lod_limit or lod_limit == 0 then
						lod_limit = table.get(mesh_spec, "prototype_spec", "lod_limits", lod) or -1
					end
					if lod_limit > 0 and lodVerts > lod_limit then
						report_error("Mesh '%s' LOD %d exceeds vertex limit (%d > %d)", mesh_name, lod-1, lodVerts, lod_limit)
					end
				end
			end
		end
	end

	if next(errors) then
		return table.concat(errors, "\n")
	end
end

function MarkIncompleteEntities()
	for entity in pairs(GetAllEntities()) do
		local entity_spec = Presets.EntitySpec.Default[entity]
		if entity_spec then
			SetEntityReady(entity, entity_spec.status == "Ready")
		end
	end
end

----

local EntityFolders = {
	Common = {
		fb = "CommonAssets/Entities/",
		fmtl = "CommonAssets/Entities/Materials/",
		fanim = "CommonAssets/Entities/Animations/",
		fmesh = "CommonAssets/Entities/Meshes/",
		ftex_win32 = "CommonAssets/Entities/Textures/",
		ftex_flb_win32 = "CommonAssets/Fallbacks/Textures/",
		fent = "CommonAssets/Entities/Entities/",
	},
	Game = {
		fb = "svnAssets/Bin/",
		fmtl = "Materials/",
		fanim = "Animations/",
		fmesh = "Meshes/",
		ftex_win32 = "Textures/",
		ftex_flb_win32 = "Fallbacks/Textures/",
		fent = "Entities/",
	},
	Mod = {
		fmtl = "Materials/",
		fanim = "Animations/",
		fmesh = "Meshes/",
		ftex_win32 = "Textures/",
		ftex_flb_win32 = "Fallbacks/Textures/",
		fent = "Entities/",
	},
}

local string_find, string_sub = string.find, string.sub
local function GetEntityFilesFromFolders( location, entity_name, include_filter, exclude_filter, base_folder )
	local folders = EntityFolders[location]
	if base_folder then
		base_folder = SlashTerminate(base_folder)
		local copy = {}
		for name, folder in pairs(folders) do
			copy[name] = base_folder .. folder
		end
		folders = copy
	end
	local fb = folders.fb
	local fmtl = folders.fmtl
	local fanim = folders.fanim
	local fmesh = folders.fmesh
	local ftex_win32 = folders.ftex_win32
	local fent = folders.fent
	local ftex_flb_win32 = folders.ftex_flb_win32

	local is_common = location == "Common"
	
	assert(not fb or io.exists(fb), "Could not resolve assets folder path!")
	
	local entity_file, ext = fent .. entity_name, ".entjson"
	if not io.exists( entity_file .. ext ) then
		return { }
	end
	
	local files, files_keyed = {}, {}

	local add_file
	if include_filter or exclude_filter then
		add_file = function( file, ext )
			local file_ext = file .. ext
			if files_keyed[file_ext] then return end
			local pass = true
			if include_filter then
				pass = string_find( include_filter, ext )
			elseif exclude_filter then
				pass = not string_find( exclude_filter, ext )
			end
			if pass then
				files[#files+1] = file_ext
				files_keyed[file_ext] = true
			end
		end
	else
		add_file = function( file, ext )
			local file_ext = file .. ext
			if files_keyed[file_ext] then return end
			files[#files+1] = file_ext
			files_keyed[file_ext] = true
		end
	end

	add_file( entity_file, ext )

	local function process_entity_dependencies(ent_name)
		local ent_res = GetEntityResources(ent_name)
		for file, _ in pairs(ent_res) do
			local dir, name, ext = SplitPath(file)
			local mainFmt = ResourceManager.GetResourceMainFormat(ext:sub(2))
			local filePath = ResourceManager.GetResourcePath(file, mainFmt)
			if not io.exists(filePath) then
				filePath = ResourceManager.GetResourcePath(file)
			end
			local pathDir, pathName, pathExt = SplitPath(filePath)
			
			if ext ~= ".hgskel" or not string_find(name, "@Embedded") then
				add_file(pathDir .. pathName, pathExt)
				if ext == ".dds" and not is_common then
					add_file( ftex_flb_win32 .. name, ".dds" )
				end
			end
		end
	end
	
	process_entity_dependencies(entity_name)
	
	return next(files) and files
end

function GetEntityFiles( entity_name, include_filter, exclude_filter )
	local preset = GetEntitySpec(entity_name, "expect_missing")
	if preset then
		local save_in = preset.save_in
		local location, base_folder
		if save_in == "Common" or string.starts_with(save_in, "Libs/") then
			location = "Common"
		elseif string.starts_with(save_in, "Mod/") then
			location = "Mod"
			base_folder = save_in
		else
			location = "Game"
		end
		return GetEntityFilesFromFolders( location, entity_name, include_filter, exclude_filter, base_folder )
	else
		local result = GetEntityFilesFromFolders( "Game", entity_name, include_filter, exclude_filter )
		if result then return result end
		
		local result = GetEntityFilesFromFolders( "Common", entity_name, include_filter, exclude_filter )
		if result then return result end
		
		for _, mod in ipairs(ModsLoaded) do
			if not mod.packed then
				local result = GetEntityFilesFromFolders( "Mod", entity_name, include_filter, exclude_filter, mod.content_path )
				if result then return result end
			end
		end
	end
	
	return {}
end