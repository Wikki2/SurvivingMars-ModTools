if Platform.ged then
	return 
end
DefineClass.GFXMaterial = {
	__parents = { "InheritPreset", "PresetWithModdingSupport" },
	properties = {},
	
	SingleFile = false,
	
	EditorCustomActions = {
		{
			FuncName = "CheckoutSources",
			Icon = "CommonAssets/UI/Ged/log-mousetarget.png",
			Menubar = "Actions",
			Name = "Checkout Sources",
			Rollover = "Checkout all files used for importing this material.",
			Toolbar = "main",
		},
	},
	
	GlobalMap = "GFXMaterials",
	EditorMenubarName = "GFX Material Editor",
	EditorMenubar = "Editors.Art",
	EditorIcon = "CommonAssets/UI/Icons/arrange layers paper sheet stack.png",
	CrossRefPresets = {
		"SIE_ImportItem",
	},

	EditorSubmenu = "Assets",
	EditorName = "GFXMaterial",
	is_source_data = true,
}

DefineClass.MaterialMapPreprocessor = {
	__parents = { "PropertyObject" },
	properties = {},
}

DefineClass.MaterialMapChannelRemap = {
	__parents = { "MaterialMapPreprocessor" },
	properties = {
		{id = "Channel", editor = "combo", default = "R", items = {"R", "G", "B", "A"}},
		{id = "Value", editor = "combo", default = "+R", items = {"+R", "-R", "+G", "-G", "+B", "-B", "+A", "-A"}},
	},
}

function MaterialMapChannelRemap:GetEditorView()
	return string.format("%s <= %s", self.Channel, self.Value)
end

function MaterialMapChannelRemap:AppendCommands(cmds)
	assert(#self.Channel == 1)
	assert(#self.Value == 2)
	local srcChan = self.Value:sub(2, 2)
	local srcSign = self.Value:sub(1, 1)
	if srcChan ~= self.Channel then
		cmds[#cmds+1] = {"copy_src", self.Channel, srcChan}
	end
	if srcSign == "-" then
		cmds[#cmds+1] = {"invert", self.Channel}
	end
end	

function AreMapPreprocessorsEqual(pre1, pre2)
	if type(pre1) ~= type(pre2) then
		return false
	end
	if type(pre1) ~= "table" then
		return pre1 == pre2
	end
	if #pre1 ~= #pre2 then
		return false
	end
	for i = 1,#pre1 do
		-- compare hashes of persistable properties
		local hash1 = pre1[i]:CalculatePersistHash()
		local hash2 = pre2[i]:CalculatePersistHash()
		if hash1 ~= hash2 then
			return false
		end
	end
	return true
end

local MatMapToMatProps = {
	BaseColor = { "DiffuseColor", "BaseColor" },
	Normal = { "NormalMap", "Bump" },
	AO = { "AmbientMap" },
	SI = { "SelfIllumMap" },
}

local MatMapToSuffixes = {
	BaseColor = { "BC" },
	RM = { "RM" },
	Normal = { "NM", "NORM" },
	AO = { "AO" },
	SI = { "SI" },
	Colorization = { "CM" },
	Special = { "CM2", "HM" },
	Displacement = { "DM" },
}

local TexCoordMapOrder = {
	"BaseColor",
	"Normal",
	"RM",
	"AO",
	"SI",
	"Colorization",
	"Special",
	"Displacement",
}

local function AutoMaterialMapFromSuffix(material, prop_id, prototype, importer)
	local match_suffix = function(name, suffix)
		return name:match(string.format("[%%._]%s$", suffix))
	end
	
	for parent_mat_map, parent_suffixes in sorted_pairs(MatMapToSuffixes) do
		local parent_mat_path = material:GetProperty(parent_mat_map)
		if parent_mat_path and io.exists(parent_mat_path) then
			local dir, name, ext = SplitPath(parent_mat_path)
			local name_upper = name:upper()
			
			local parent_suffix
			for _, suffix in ipairs(parent_suffixes) do
				if match_suffix(name_upper, suffix) then
					parent_suffix = suffix
					break
				end
			end
			
			if parent_suffix then
				local err, files = AsyncListFiles(dir, string.format("*%s*", name:sub(1, -#parent_suffix - 1)))
				local auto_file_index = table.findfirst(files, function(_, file)
					local _, name, _ = SplitPath(file)
					name = name:upper()
					for _, suffix in ipairs(MatMapToSuffixes[prop_id]) do
						if match_suffix(name, suffix) then
							return true
						end
					end
				end)
				if auto_file_index then
					return files[auto_file_index]
				end
			end
		end
	end
	local prop_meta = material:GetPropertyMetadata(prop_id)
	return material:GetDefaultPropertyValue(prop_id, prop_meta)
end

SIE_AutoMaterialProperties = {}

for mat_map, _ in pairs(MatMapToMatProps) do
	SIE_AutoMaterialProperties[mat_map] = function(material, prop_id, prototype, importer)
		if prototype then
			local mat_props = MatMapToMatProps[prop_id]
			for _, mat_prop in ipairs(mat_props) do
				local map_path = prototype.mat_properties[mat_prop .. "#MapFile"] or ""
				if map_path ~= "" then
					local scene_dir = GetPathDir(importer.scene.ScenePath)
					map_path = ConvertToOSPath(scene_dir .. map_path)
					local prop_meta = material:GetPropertyMetadata(prop_id)
					for _, folder in ipairs(prop_meta.folder) do
						local relative_path = GetRelativePath(map_path, ConvertToOSPath(folder), folder)
						if relative_path then
							map_path = relative_path
						end
					end
					return map_path
				end
			end
		end
		return AutoMaterialMapFromSuffix(material, prop_id, prototype, importer)
	end
	SIE_AutoMaterialProperties[mat_map .. "Channel"] = function(material, prop_id, prototype, importer)
		if prototype then
			local mat_props = MatMapToMatProps[mat_map]
			for _, mat_prop in ipairs(mat_props) do
				local uv_set = prototype.mat_properties[mat_prop .. "#UVSet"] or ""
				if uv_set ~= "" then
					return uv_set
				end
			end
		end
		local prop_meta = material:GetPropertyMetadata(prop_id)
		return material:GetDefaultPropertyValue(prop_id, prop_meta)
	end
end

for mat_map, _ in pairs(MatMapToSuffixes) do
	if not SIE_AutoMaterialProperties[mat_map] then
		SIE_AutoMaterialProperties[mat_map] = AutoMaterialMapFromSuffix
	end
end

function GFXMaterial:ForEachMapType(functor, ...)
	local map_type_type_info = TypeInfo.GetByName("EMaterialMapType")
	local map_types = map_type_type_info:GetEnumNames()
	
	for _, map_type in ipairs(map_types) do
		map_type = map_type:sub(#"map" + 1)
		if self:GetPropertyMetadata(map_type) ~= nil then
			if functor(map_type, ...) == "break" then
				return
			end
		end
	end
end

function GFXMaterial:CheckoutSources(ged)
	local material_maps = {}
	self:ForEachMapType(function(map_type)
		local material_map = self:GetProperty(map_type)
		if material_map ~= "" then
			table.insert(material_maps, material_map)
		end
	end)
	
	SIE_CheckoutSources(ged, material_maps)
end

if FirstLoad then
	s_TexturesInfo = false
	s_CheckIsInSVNThread = false
end

local function ClearTexturesInfo()
	if IsValidThread(s_CheckIsInSVNThread) then
		DeleteThread(s_CheckIsInSVNThread)
	end
	s_CheckIsInSVNThread = false
	s_TexturesInfo = false
end

local function BuildTexturesInfo()
	s_TexturesInfo = {}
	ForEachPreset(GFXMaterial, function(material)
		material:ForEachMapType(function(map_type)
			local material_map = material:GetProperty(map_type)
			if material_map ~= "" then
				local os_path, err = ConvertToOSPath(material_map)
				if err then os_path = material_map end
				s_TexturesInfo[os_path] = s_TexturesInfo[os_path] or { materials = setmetatable({}, weak_values_meta), presence = "Unknown" }
				table.insert_unique(s_TexturesInfo[os_path].materials, material)
			end
		end)
	end)
	
	assert(not s_CheckIsInSVNThread)
	s_CheckIsInSVNThread = CreateRealTimeThread(function(paths)
		local repo_urls = {}
		parallel_foreach({"svnAssets/", "CommonAssets/"}, function(path)
			local err, info = GetSvnInfo(path)
			if err then return end

			local cmd = string.format('svn list "%s" --depth=infinity', info.branch)
			local err, exit_code, stdout, stderr = AsyncExec(cmd, ".", true, true)
			if err and not stderr or not stdout then return end

			local os_path = ConvertToOSPath(path)
			local files = {}
			for line in stdout:gmatch("(.-)[\n\r]+") do
				files[line] = true
			end
			repo_urls[os_path] = files
		end)
	
		local not_checked_out = function(filepath)
			for repo_path, repo_files in pairs(repo_urls) do
				if filepath:starts_with(repo_path) then
					return repo_files[filepath:sub(#repo_path + 1):gsub("\\", "/")]
				end
			end
		end
		
		for _, filepath in ipairs(paths) do
			local presence = "Missing"
			if io.exists(filepath) then
				presence = "On disk"
			elseif not_checked_out(filepath) then
				presence = "Not checked out"
			end
			
			local texture_info = s_TexturesInfo and s_TexturesInfo[filepath]
			if texture_info then
				texture_info.presence = presence
			else
				return "stopped"
			end
		end
	end, table.keys(s_TexturesInfo))
	
	local filename_to_materials = {}
	for path, info in pairs(s_TexturesInfo) do
		local _, filename = SplitPath(path)
		filename = filename:lower()
		if filename_to_materials[filename] then
			filename_to_materials[filename] = setmetatable(
				table.union(filename_to_materials[filename], info.materials),
				weak_values_meta
			)
		else
			filename_to_materials[filename] = info.materials
		end
	end
	table.append(s_TexturesInfo, filename_to_materials)
end

function GFXMaterial:SetProperty(prop_id, old_value)
	PropertyObject.SetProperty(self, prop_id, old_value)
	local prop_meta = self:GetPropertyMetadata(prop_id)
	if prop_meta.editor == "browse" then
		ClearTexturesInfo()
	end
end

function GFXMaterial:GetError()
	if not s_TexturesInfo then
		BuildTexturesInfo()
	end
	
	local errors
	local ReportPropError = function(err, prop_id)
		if not err then return end
		if not errors then
			errors = {}
		end
		if type(err) == "table" then
			for k, v in pairs(err) do
				if errors[k] then
					table.iappend(errors[k], v)
				else
					errors[k] = v
				end
			end
		elseif prop_id then
			if not errors[prop_id] then
				errors[prop_id] = { err }
			else
				table.insert(errors[prop_id], err)
			end
		end
	end
	self:ForEachMapType(function(test_map_type)		
		local test_map_path = self:GetProperty(test_map_type)
		if test_map_path == "" then return end
		
		local texture_info = GFXMaterial:GetTextureInfo(test_map_path)
		if texture_info and texture_info.presence == "Missing" then
			ReportPropError(string.format("%s's texture is missing.", test_map_type), test_map_type)
			return
		end
		
		local prop_errors = {}
		local err = GFXMaterial:CollectMapProperties(test_map_path, nil, prop_errors)
		for k, v in pairs(prop_errors) do
			for _, prop_err in ipairs(v) do
				ReportPropError(prop_err, test_map_type)
			end
		end
		ReportPropError(err, test_map_type)

		local _, test_filename = SplitPath(test_map_path)
		test_filename = test_filename:lower()
		for _, material in ipairs(s_TexturesInfo[test_filename]) do
			material:ForEachMapType(function(map_type)
				local map_path = material:GetProperty(map_type)
				if map_path == "" or map_path == test_map_path then
					return
				end
				local _, filename = SplitPath(map_path)
				filename = filename:lower()
				if test_filename == filename then
					ReportPropError(string.format("%s's texture name is not unique, check %s's %s.", test_map_type, material:GetId(), map_type), test_map_type)
				end
			end)
		end
	end)
	
	if next(errors) then
		for prop_id, prop_errors in pairs(errors) do
			errors[prop_id] = table.concat(prop_errors, "\n")
		end
		errors[1] = "There are properties with errors!"
		return errors
	end
end

function GFXMaterial:FillAutoProperty(root, prop_id, ged)
	local importer_selection
	
	local importer, importer_ged = SIE_ImportItem:LocateImporter()
	if importer then
		importer_selection = importer_ged:ResolveObj("SelectedObject")	
		if IsKindOf(importer_selection, "SIE_ImportItemSelector") then
			importer_selection = importer_selection:LocateSceneNode(importer)
		end
		
		if IsKindOf(importer_selection, "SIE_Node") then
			importer_selection = table.find_value(importer_selection.prototypes, "type", "SceneProtoMaterial")
		end
	end
	
	self:SetProperty(prop_id, SIE_AutoMaterialProperties[prop_id](
		self, prop_id, IsKindOf(importer_selection, "SIE_Prototype") and importer_selection, importer)
	)
end

function GFXMaterial:GetMaterialResourcePath()
	return "Materials/" .. self:GetProperty("id") .. ".mtljson"
end

function GFXMaterial:GetMapDestinationPath(mapName)
	local res = ResourceManager.GetResource(ResourceManager.GetResourceID(self:GetMaterialResourcePath()))
	local dstName
	if res and res:HasObject() then
		local matRef = res:AsAnyRef()
		dstName = matRef:get(mapName):GetPath()
	end
	return dstName
end

function GFXMaterial:ForceImportMap(root, prop_id, ged)
	local suffix = "Preprocessors"
	assert(prop_id:sub(-#suffix) == suffix)
	local mapName = prop_id:sub(1, -#suffix-1)
	local texName = self:GetProperty(mapName)
	if not texName or #texName == 0 then
		return
	end
	local dstName = self:GetMapDestinationPath(mapName)
	local importer, importer_ged = SIE_ImportItem:LocateImporter(ged)
	CreateRealTimeThread(function()
		GedSetUiStatus("force_import_map", "Importing " .. texName .. (dstName and (" to " .. dstName) or ""))
		self:ImportMap(texName, importer, dstName)
		GedSetUiStatus("force_import_map")
	end)
end

function GFXMaterial:GetSaveFolder(save_in)
	save_in = save_in or self:GetSaveIn()
	local mod = GetModFromSaveIn(save_in)
	if mod then
		return mod.content_path .. "SourceData/"
	end
	if save_in == "Common" then
		return "CommonAssets/Spec/"
	else
		return "svnAssets/Spec/"
	end
end

function GFXMaterial:IsReadOnly()
	if self == GFXMaterials.Default then
		return true
	end
	return PresetWithModdingSupport.IsReadOnly(self)
end

function GFXMaterial:HasAnimatedUVs()
	return self:GetProperty("AnimationFramesX") > 1 and self:GetProperty("AnimationFramesY") > 1 and self:GetProperty("AnimationTime") > 0
end

if Platform.developer then
	function OnMsg.DataPreprocess()
		if not next(Presets.GFXMaterial) then
			LoadPresetFiles("CommonAssets/Spec/GFXMaterial")
			LoadPresetFiles("svnAssets/Spec/GFXMaterial")
			GFXMaterial:PostLoadPresets(Presets.GFXMaterial)
		end
	end
end

function IsDecalSpecial(matSpecial)
	return matSpecial == "specialDecal" or matSpecial == "specialBakedDecal" or matSpecial == "specialSkinnedDecal"
end

function IsDecalMaterial(material_props)
	local matSpecial = material_props.SpecialType
	return IsDecalSpecial(matSpecial)
end

local function IsDecalPropHidden(material)
	return not IsDecalMaterial(material)
end

function OnMsg.ClassesGenerate(classdefs)
	local material_data_type_info = TypeInfo.GetByName("MaterialData")
	local material_properties = {}
	
	local locate_button = { name = "Locate", func = "Ged_SIE_LocateFile_Prop", icon = "CommonAssets/UI/Ged/explorer.tga" }
	local auto_button = { name = "Auto", func = "FillAutoProperty" }
	local import_map_button = { name = "Import", func = "ForceImportMap" }

	material_data_type_info:ForEachMember(function(member_of, member)
		local member_type_info = member:GetTypeInfo()
		local type_name = member_type_info:GetName()
		
		local material_property = {
			id = member:GetName(),
			category = member:GetMetadata("category") or "Properties",
			default = member:GetDefaultValue(),
			help = member:GetMetadata("help"),
			sort_order = member:GetMetadata("sort_order"),
		}

		if material_property.category == "Decal" then
			if material_property.id ~= "DecalGroup" then
				material_property.no_edit = IsDecalPropHidden
			end
		end

		if SIE_AutoMaterialProperties[material_property.id] then
			material_property.buttons = { auto_button }
		end

		if type_name == "int8" and material_property.id:ends_with("Channel") then
			material_property.editor = "combo"
			material_property.default = "default"
			material_property.items = function(material, prop_meta)
				local items = { material:GetDefaultPropertyValue(prop_meta.id, prop_meta) }
				local importer = SIE_ImportItem:LocateImporter()
				if not importer then
					return items
				end
				for _, prototype in ipairs(importer.scene.globals) do
					if prototype.type ~= "SceneProtoMesh" then
						goto continue
					end
					for _, attribute in ipairs(prototype.vertex_attributes) do
						if SceneDesc.IsTexCoordVertexAttrName(attribute) then
							table.insert_unique(items, attribute)
						end
					end
					::continue::
				end
				return items
			end
		elseif member_type_info:IsArray() then
			elem_type = member_type_info:GetArrayElementType()
			if elem_type:IsEnum() then
				material_property.editor = "string_list"
				material_property.default = false
				material_property.items = elem_type:GetEnumNames()
			else
				return true
			end
		elseif member_type_info:IsEnum() then
			material_property.editor = "choice"
			material_property.items = member_type_info:GetEnumNames()
			material_property.default = material_property.default or material_property.items[1]
		elseif type_name == "float" then
			material_property.editor = "number"
			material_property.float = true
			material_property.default = material_property.default or 0.0
			material_property.min = member:GetMetadata("min")
			material_property.max = member:GetMetadata("max")
			material_property.step = member:GetMetadata("step") or 0.01
			material_property.slider = member:GetMetadata("slider")
		elseif type_name == "bool" then
			material_property.editor = "bool"
			material_property.default = material_property.default or false
		elseif member_type_info:IsIntegral() then
			material_property.editor = "number"
			material_property.default = material_property.default or 0
			material_property.min = member:GetMetadata("min")
			material_property.max = member:GetMetadata("max")
			material_property.scale = member:GetMetadata("scale")
			material_property.slider = member:GetMetadata("slider")
		elseif type_name == "TResRef<TTexture>" then
			material_property.editor = "browse"
			material_property.image_preview_size = 1
			material_property.default = material_property.default or ""
			if material_property.default.GetPath then
				material_property.default = material_property.default:GetPath()
			end
			material_property.filter = "Image files|*.png;*.jpg;*.tga;*.dds"
			material_property.folder = { "svnAssets/", "CommonAssets/" }
			
			material_property.buttons = material_property.buttons or {}
			table.insert(material_property.buttons, 1, locate_button)

			local map_preprocessors_property = {
				id = material_property.id .. "Preprocessors",
				category = material_property.category,
				default = false,
				editor = "nested_list",
				base_class = "MaterialMapPreprocessor",
				help = "Pixel operations to be applied on the map texture on import",
				sort_order = material_property.sort_order + 2,
				buttons = { import_map_button }
			}
			material_properties[#material_properties + 1] = map_preprocessors_property	
		else
			return true
		end
		material_properties[#material_properties + 1] = material_property	
		return true
	end)

	local disable_two_sided_normals_prop = table.find_value(material_properties, "id", "DisableTwoSidedNormals")
	disable_two_sided_normals_prop.no_edit = function(material)
		return not material.TwoSidedShading
	end

	local custom_uv_mod_prop = table.find_value(material_properties, "id", "CustomUVModification")
	custom_uv_mod_prop.read_only = function(material)
		return material:HasAnimatedUVs()
	end
	
	local decal_forced_properties = {
		ReceiveShadow = true,
		CastShadow = false,
		CastContactShadow = false,
		DepthWrite = false,
		ViewDependentOpacity = false,
		TwoSidedShading = false,
		SSS = false,
		BlendMaterials = false,
		Translucency = false,
		Distortion = false,
		Terrain = false,
		TerrainDistortedBlendNormals = false,
		Deposition = false,
		ShadowBias = "biasDisable",
		TerrainDistortedMode = "TerrainDistortedModeDisabled",
		VertexNoise = "noiseNone",
		VertexColorUsages = {},
	}
		
	for id, value in pairs(decal_forced_properties) do
		local prop_meta = table.find_value(material_properties, "id", id)
		prop_meta.no_edit = IsDecalMaterial
		
		local getter_name = "Get" .. id
		local old_getter = classdefs.GFXMaterial[getter_name]
		classdefs.GFXMaterial[getter_name] = function(self)
			if IsDecalMaterial(self) then
				return value
			elseif old_getter then
				return old_getter(self)
			else
				return self[id]
			end
		end
	end
	
	table.insert(material_properties, {
		category = "Decal",
		id = "DisabledDecalPropsHelp",
		editor = "help", default = "",
		help = "Decal properties are disabled because material's SpecialType is not specialDecal.",
		no_edit = IsDecalMaterial,
	})

	table.iappend(classdefs.GFXMaterial.properties, material_properties)
end

function GFXMaterial:GetDisableTwoSidedNormals()
	return self.TwoSidedShading and self.DisableTwoSidedNormals
end

function GFXMaterial:GetCustomUVModification()
	return self:HasAnimatedUVs() or self.CustomUVModification
end

local function CreateFilePath(file_path)
	local dir = SplitPath(file_path)
	dir = string.gsub(dir, "[/\\]+", "/")
	local err = AsyncCreatePath(dir)
	assert(not err)
end

local function CompressTexture(src_path, dst_path, cmd_params)
	local src_path, err = ConvertToOSPath(src_path)
	if err then
		return string.format('Error converting path "%s" to OS path: %s', src_path, err)
	end
	local dst_path, err = ConvertToOSPath(dst_path)
	if err then
		return string.format('Error converting path "%s" to OS path: %s', src_path, err)
	end

	CreateFilePath(dst_path)

	cmd_params = string.format('%s %s "%s" "%s"', ConvertToOSPath(g_HgnvCompressPath), cmd_params, src_path, dst_path)
	local err, exit_code, stdout, stderr = AsyncExec(cmd_params, ".", true, true)

	if err then
		return string.format('Could not properly start "%s": %s', g_HgnvCompressPath, err)
	end
	
	if exit_code ~= 0 then
		return string.format('Non-zero exit code %d: %s', exit_code, stderr or "No error info!")
	end

	if stderr and stderr ~= "" then
		return string.format('Texture compression error processing "%s": %s', src_path, stderr)
	end
	
	return err
end

local function GetTmpFilename(base_path, file_ext, unique)
	local base_dir, base_name, base_ext = SplitPath(base_path)
	file_ext = file_ext or base_ext
	local num = unique and os.time() or ""
	while true do
		local tmp_file = "TmpData/" .. base_name .. tostring(num) .. file_ext
		if not unique or not io.exists(tmp_file) then
			return tmp_file
		end
		num = num + 1
	end
end

local function BuildTextureFallback(src_path, dst_dir)
	local _, src_name, src_ext = SplitPath(src_path) 
	local dst_path = string.format("%s/Textures/%s%s", dst_dir, src_name, src_ext)
	
	local src_os_path, err = ConvertToOSPath(src_path)
	if err then
		return string.format('Error converting path "%s" to OS path: %s', src_path, err)
	end
	local dst_os_path, err = ConvertToOSPath(dst_path)
	if err then
		return string.format('Error converting path "%s" to OS path: %s', src_path, err)
	end
	CreateFilePath(dst_os_path)
	
	local cmd_params = string.format('%s "%s" "%s" --truncate %d', ConvertToOSPath(g_HgimgcvtPath), src_os_path, dst_os_path, const.FallbackSize)
	local err, exit_code, stdout, stderr = AsyncExec(cmd_params, ".", true, true)
	
	if err then
		return string.format('Could not properly start "%s": %s', g_HgimgcvtPath, err)
	end
	
	if exit_code ~= 0 then
		return string.format('Non-zero exit code %d: %s', exit_code, stderr or "No error info!")
	end

	if stderr and stderr ~= "" then
		return string.format('Fallback building error processing "%s": %s', src_path, stderr)
	end
	
	return err, dst_path
end

local function GetTexturesPath(save_in)
	if save_in == "Common" then
		return "CommonAssets/Entities/Textures/"
	end
	local mod = GetModFromSaveIn(save_in)
	if mod then
		return mod.content_path .. "Textures/"
	end
	return "svnAssets/Bin/win32/Textures/"
end

local function GetFallbacksPath(save_in)
	if save_in == "Common" then
		return "CommonAssets/Entities/Fallbacks/"
	end
	local mod = GetModFromSaveIn(save_in)
	if mod then
		return mod.content_path .. "Fallbacks/"
	end
	return "svnAssets/Bin/win32/Fallbacks/"
end

function GFXMaterial:GetMapImportPath(save_in, map_path)
	if map_path == "" then return end
	local file_dir, file_name, file_ext = SplitPath(map_path)	
	local dst_folder = GetTexturesPath(save_in)
	return dst_folder .. file_name .. ".dds"
end

function GFXMaterial:CollectMapProperties(map_path, map_image, errors)
	local materials = self:GetMaterialsUsingTexture(map_path)
	if not next(materials) then
		return "Map is not used in any materials."
	end

	local props = {
		ColorizationColors = 0,
		AlphaTestValue = 255,
		UsedWithBlending = false,
		is_solid_color = false,
		save_in = {},
	}

	if map_image then
		props.is_solid_color = IsSolidColor(map_image)
	end
	
	local ReportPropError = function(prop_id, err)
		if not errors then
			errors = {}
		end
		if not errors[prop_id] then
			errors[prop_id] = {}
		end
		assert(not table.find(errors[prop_id], err))
		table.insert_unique(errors[prop_id], err)
	end
	local function GetMaterialIdsString(texfilename_to_materials)
		local material_ids = {}
		for _tex_filename, materials in pairs(texfilename_to_materials) do
			for _, material in ipairs(materials) do
				material_ids[#material_ids + 1] = material:GetId()
			end
		end
		return table.concat(material_ids, ", ")
	end
	for _, material in ipairs(materials) do		
		local set_const_prop = function(prop_name, value)
			if value == nil then
				value = material[prop_name]
			end
			if props[prop_name] == nil then
				props[prop_name] = value
			elseif props[prop_name] ~= value then
				ReportPropError(prop_name, string.format('"%s" is used with %s value of both %s and %s.', map_path, prop_name, props[prop_name], value))
			end
		end
		
		props.ColorizationColors = Max(props.ColorizationColors, material.Colors)
		props.AlphaTestValue = Min(props.AlphaTestValue, material.AlphaTestValue)
		props.UsedWithBlending = props.UsedWithBlending or material.BlendType ~= "blendNone"
		set_const_prop("Terrain")
		set_const_prop("SixWayLit", material.SpecialType == "specialCloud")
		
		material:ForEachMapType(function(map_type)
			local curr_map_path = material:GetProperty(map_type)
			if not curr_map_path or curr_map_path == "" then
				return
			end
			
			if map_type == "BaseColor" or map_type == "Normal" or map_type == "Special" then
				if props[map_type] == nil then
					props[map_type] = {}
				end
				if props[map_type][curr_map_path] == nil then
					props[map_type][curr_map_path] = { material }
				else
					table.insert(props[map_type][curr_map_path], material)
				end
			end
		
			if curr_map_path ~= map_path then
				return
			end
	
			if props.map_type == nil then
				props.map_type = map_type
			elseif props.map_type ~= map_type then
				ReportPropError(props.map_type, string.format('"%s" is used as both %s and %s.', map_path, props.map_type, map_type))
			end

			local preproc = material:GetProperty(map_type.."Preprocessors")
			if props.preprocessors == nil then
				props.preprocessors = preproc
			elseif not AreMapPreprocessorsEqual(props.preprocessors, preproc) then
				ReportPropError(props.map_type, string.format('"%s" not always exported with the same material map preprocessors.', map_path))
			end
		end)
		
		if props.map_type == "Special" then
			if not props.SecondaryColors then
				props.SecondaryColors = material.SecondaryColors
			elseif (props.SecondaryColors == 0) ~= (material.SecondaryColors == 0) then
				ReportPropError(props.map_type, string.format('%s map "%s" is not always used as secondary colorization. Check %s', props.map_type, map_path, GetMaterialIdsString(props.Special)))
			else
				props.SecondaryColors = Max(props.SecondaryColors, material.SecondaryColors)
			end
		elseif props.map_type == "RM" then
			set_const_prop("RoughnessDistanceAdjust")
		end
			
		table.insert_unique(props.save_in, material:GetSaveIn())
		set_const_prop("SpecAA",
			map_image and not props.is_solid_color and props.map_type == "RM" and not props.Terrain)
		set_const_prop("DisableColorExpand",
			not map_image or props.is_solid_color or
			props.Terrain or not (props.UsedWithBlending or props.AlphaTestValue > 0) or
			material[props.map_type .. "Channel"] ~= material.BaseColorChannel)
	end
	
	if not props.BaseColor then
		props.DisableColorExpand = true
	elseif table.count(props.BaseColor) > 1 and not props.DisableColorExpand then
		local material_ids = {}
		for _, bc_materials in pairs(props.BaseColor) do
			for _, bc_material in ipairs(bc_materials) do
				material_ids[#material_ids + 1] = bc_material:GetId()
			end
		end
		ReportPropError(props.map_type, string.format(
			'"%s" is used in materials with different BaseColor maps { %s }.',
			map_path, table.concat(material_ids, ", ")))
	elseif not props.DisableColorExpand then
		props.BaseColor = next(props.BaseColor)
	else
		props.BaseColor = nil
	end

	if not props.Normal then
		props.SpecAA = false
	elseif table.count(props.Normal) > 1 and props.SpecAA then
		local material_ids = {}
		for _, bc_materials in pairs(props.Normal) do
			for _, bc_material in ipairs(bc_materials) do
				material_ids[#material_ids + 1] = bc_material:GetId()
			end
		end
		ReportPropError(props.map_type, string.format(
			'"%s" is used in materials with different Normal maps { %s }.',
			map_path, table.concat(material_ids, ", ")))
	elseif props.SpecAA then
		props.Normal = next(props.Normal)
	else
		props.Normal = nil
	end
	
	return next(errors) and "There are properties with errors!", props
end

function GFXMaterial:ImportMap(map_path, importer, dst_path_override)
	local tmp_files = {}
	local map_to_image = {}
	
	local cleanup = function(error_format, ...)
		for _, file in ipairs(tmp_files) do
			AsyncFileDelete(file)
		end
		for _, image in pairs(map_to_image) do
			image:ReleaseRef()
		end
		return error_format and string.format(error_format, ...)
	end

	local get_image = function(map_path)
		if map_to_image[map_path] then
			return false, map_to_image[map_path]
		end
		local err, image = AsyncLoadImageData(map_path)
		if err then
			return string.format('Failed to load image "%s" with error "%s"', map_path, err)
		end
		map_to_image[map_path] = image
		return false, image
	end

	local err, image = get_image(map_path)
	if err then return cleanup(err) end

	local prop_errors = {}
	local err, map_props = GFXMaterial:CollectMapProperties(map_path, image, prop_errors)
	if err then 
		local propsErrStr = ""
		for propId, propErr in pairs(prop_errors) do
			propsErrStr = propsErrStr .. string.format("%s: %s", propId, table.concat(propErr, "\n"))
		end
		return cleanup('Error resolving material properties for "%s": %s\n    %s', map_path, err, propsErrStr) 
	end
	
	local map_type = map_props.map_type
	local image_changed = false
	
	if map_props.preprocessors then
		local cmds = {}
		for _,pre in ipairs(map_props.preprocessors) do
			pre:AppendCommands(cmds)
		end
		if #cmds > 0 then
			AsyncProcessPixels(image, cmds)
			image_changed = true
		end
	end

	if map_type == "Colorization" then
		AsyncClearColorizationChannels(image, map_props.ColorizationColors)
		image_changed = true
	elseif map_type == "Special" and map_props.SecondaryColors > 0 then
		AsyncClearColorizationChannels(image, map_props.SecondaryColors)
		image_changed = true
	end

	local src_path = map_path
	for i = 1, #src_path do
		local char = src_path:sub(i, i)
		local byte = char:byte()
		if byte < 0 or byte > 127 then
			return cleanup("Invalid character '%s' at offset %s in filename \"%s\"", src_path, i, char)
		end
	end

	if map_type == "Normal" and GetDataFormatNumChannels(image:GetFormat()) < 3 then
		return cleanup("Normals map doesn't have enough channels, image format is %s", GetDataFormatName(image:GetFormat()))
	end

	if map_type == "Colorization" and map_props.ColorizationColors <= 0 then
		return cleanup("Colorization map is present with 0 colors in the material")
	end

	if not map_props.DisableColorExpand then
		local err, base_color_map = get_image(map_props.BaseColor)
		if err then return cleanup(err) end
	
		if GetDataFormatBpp(base_color_map:GetFormat()) == 32 then
			local err = CheckExpandColors(image, base_color_map)
			if err then
				return cleanup("Expand colors failed with error %s for map %s (%s)", err, map_type, src_path)
			end
			
			ExpandColors(image, base_color_map, map_props.AlphaTestValue / 255.0, true)
			image_changed = true
		end
	end
	
	local blk = GetDataFormatBlockSize(const.fmt_unorm_bc1)
	if not string.starts_with(self.id, "Terrain") and map_props.is_solid_color and image:GetWidth() > blk and image:GetHeight() > blk then
		local blk_image = ImageAllocate(blk, blk, image:GetFormat())
		AsyncCopyImage(
			blk, blk,
			blk_image, 0, 0, 0,
			image, 0, 0, 0
		)
		image = blk_image
		image_changed = true
	end

	local compress_params = "-silent -nocuda -dds10 -mipfilter kaiser"
	local compression_format = ""
	if map_type == "SI" or map_type == "AO" then
		compression_format = "-bc4 -Rg 1.0"
	elseif map_type == "Special" then
		local has_alpha = AsyncHasNonDefaultAlpha(image, 0xFF)
		if has_alpha then
			compression_format = "-bc3 -Rg 1.0"
		else
			compression_format = "-bc1 -Rg 1.0"
		end
	elseif map_type == "Normal" then
		if not map_props.SixWayLit then
			compression_format = "-bc5 -Rg 1.0"
		else
			compression_format = "-bc1 -Rg 1.0"
		end
	elseif map_type == "RM" then
		compression_format = "-bc1 -Rg 1.0"
		if map_props.SpecAA then
			local normal_path, err = ConvertToOSPath(map_props.Normal)
			if err then
				return cleanup('Error converting path "%s" to OS path: %s', map_props.Normal, err)
			end
			compress_params = string.format('%s -specAA "%s"', compress_params, normal_path)
		end
		if map_props.RoughnessDistanceAdjust > 0.0 and not map_props.Terrain then
			compress_params = string.format("%s -RoughnessDistanceAdjust %g", compress_params, map_props.RoughnessDistanceAdjust)
		end
	elseif map_type == "BaseColor" then
		local has_alpha = AsyncHasNonDefaultAlpha(image, 0xFF)
		local needs_alpha = map_props.UsedWithBlending or map_props.AlphaTestValue > 0 or map_props.Terrain
		local export_with_alpha = needs_alpha and has_alpha
		if not export_with_alpha then
			compression_format = "-bc1 -Rg 2.2 -srgb"
		elseif map_props.AlphaTestValue > 0 and not map_props.UsedWithBlending then
			compression_format = string.format("-bc3 -Rg 2.2 -srgb -FixMips4ATest %d", map_props.AlphaTestValue)
		else
			compression_format = "-bc3 -Rg 2.2 -srgb"
		end
	elseif map_type == "Colorization" then
		if map_props.ColorizationColors == 4 then
			compression_format = "-bc3 -Rg 1.0"
		else
			compression_format = "-bc1 -Rg 1.0"
		end
	else
		assert(false, "Unsupported map type!")
	end
	compress_params = compress_params .. " " .. compression_format

	if image_changed then
		local tmp_image_file = GetTmpFilename(src_path, ".tga")
		tmp_files[#tmp_files + 1] = tmp_image_file
		local err = AsyncWriteImage(tmp_image_file, image)
		if err then
			return cleanup('Error %s while saving "%s"', err, tmp_image_file)
		end
		src_path = tmp_image_file
	end

	for _, save_in in ipairs(map_props.save_in) do
		local map_dst_path = GFXMaterial:GetMapImportPath(save_in, dst_path_override or map_path)
		local err = CompressTexture(src_path, map_dst_path, compress_params)
		if err then return cleanup(err) end
		
		local err, fallback_path = BuildTextureFallback(map_dst_path, GetFallbacksPath( save_in ) )
		if err then return cleanup(err) end
		
		if importer then
			importer:FileTouched(map_dst_path)
			importer:FileTouched(fallback_path)
		end
	end
	
	return cleanup()
end

function GFXMaterial:GetTextureInfo(filepath)
	if not s_TexturesInfo then
		BuildTexturesInfo()
	end
	
	filepath = ConvertToOSPath(filepath)
	return s_TexturesInfo[filepath]
end

function GFXMaterial:GetMaterialsUsingTexture(filepath)
	local texture_info = GFXMaterial:GetTextureInfo(filepath)
	return texture_info and texture_info.materials or empty_table
end

function GFXMaterial:GetTexturesMapsInfo()
	local texCoordIndices = {}
	local assignedChannels = {}
	for _, mapName in ipairs(TexCoordMapOrder) do
		local map = self:GetProperty(mapName)
		if map ~= "" then
			local channel_prop_id = mapName .. "Channel"
			local channel = self:GetProperty(channel_prop_id)
			local prop_meta = self:GetPropertyMetadata(channel_prop_id)
			if channel == GFXMaterial:GetDefaultPropertyValue(channel_prop_id, prop_meta) then
				channel = 0
			end
			if not assignedChannels[channel] then
				assignedChannels[channel] = true
			end
			texCoordIndices[mapName] = { texture = map, channel = channel }
		end
	end
	local numAssigned = 0
	if assignedChannels[0] then
		assignedChannels[0] = 0
		numAssigned = numAssigned + 1
	end
	for _, mapName in ipairs(TexCoordMapOrder) do
		local data = texCoordIndices[mapName]
		if data then
			if type(assignedChannels[data.channel]) ~= "number" then
				assignedChannels[data.channel] = numAssigned
				numAssigned = numAssigned + 1
			end
			data.tc_index = assignedChannels[data.channel]
		end
	end
	return texCoordIndices
end

function GFXMaterial:OnDataUpdated()
	ClearTexturesInfo()
end

function OnMsg.DataLoaded() -- We do not ship any Materials in GM, but import items reference the "Default" material by default.
	if not GFXMaterials.Default then
		local default = GFXMaterial:new{
			BaseColor = "CommonAssets/System/default_bc.tga",
			Normal = "CommonAssets/System/default_nm.tga",
			RM = "CommonAssets/System/default_rm.tga",
			group = "Default",
			id = "Default",
			save_in = "Common",
		}
		default:Register()
	end
end