if Platform.ged then
	function ReloadFbxFile(file, change) end -- stub

	return -- EXIT IF Platform.ged
end

local find_lower = string.find_lower

local function VecToPoint(vec, base)
	if vec:has_nan() then
		return point30
	end
	return point(math.floor(vec:x() * base), math.floor(vec:y() * base), math.floor(vec:z() * base))
end

local function PointToVec(point, base)
	base = base / 1.0
	return vec3f(point:x() / base, point:y() / base, point:z() / base)
end

local function GetNodeTransform(s, nodeId, refId, time, animId)
	local nodeMat = s:GetNodeTransform(nodeId)
	local refMat = refId and s:GetNodeTransform(refId) or mat4f(1.0)

	local nodeMat = SceneDesc.GetConvertedLocalTransform(s, nodeMat * refMat:inverse())

	local nodeScale, nodeRotQuat, nodeTrans, skew, perspective = nodeMat:glm_rv_decompose()
	
	local transform = {
		Pos = VecToPoint(nodeTrans, 1000),
		Axis = VecToPoint(nodeRotQuat:axis():normalize(), 4096),
		Angle = math.floor(nodeRotQuat:angle() / const.pi_over_180 * 60),
		Scale = VecToPoint(nodeScale, 100),
		Mat = nodeMat,
	}
	return transform
end

local function GetRelativeTransform(nodeMat)
	local nodeScale, nodeRot, nodeTrans = nodeMat:decompose()
	nodeMat = mat4f()
	nodeMat:set_transform(vec3f(1,1,1), nodeRot, nodeTrans)
	return nodeMat:inverse()
end

if FirstLoad then
	SIE_fPrecisionError = 0.0000000001
end

DefineClass.SIE_PropertyLink = {
	__parents = {"PropertyObject"},
}

function SIE_PropertyLink:OnEditorSetProperty(prop_id, old_value, ged)
	local importer = ged:ResolveObj("Importer")
	local prop_meta = self:GetPropertyMetadata(prop_id)
	if not prop_meta or not importer or not importer.LinkedEdit then return end
	local value = self:GetProperty(prop_id)
	local path = {}
	local parent = self
	while true do
		if IsKindOf(parent, "SIE_ImportItem") then
			break
		end
		local child = parent
		parent = ParentTableCache[child]
		if not parent then
			return
		end
		local parent_key
		for key, value in pairs(parent) do
			if value == child then
				parent_key = key
				break
			end
		end
		assert(parent_key)
		if not parent_key then
			return
		end
		path[#path + 1] = parent_key
	end
	local objs = {}
	local filtered
	local mismatch
	ForEachPreset("SIE_ImportItem", function(preset)
		if not importer:FilterObject(preset) then
			filtered = true
			return
		end
		local obj = preset
		for i, key in ripairs(path) do
			obj = obj[key]
			if not obj then break end
		end
		if not obj or obj.class ~= self.class then
			mismatch = true
		elseif obj ~= self then
			objs[#objs + 1] = obj
			objs[obj] = preset
		end
	end)
	if not filtered then
		return
	end
	importer.LinkedEdit = false
	procall(function()
		for _, obj in ipairs(objs) do
			local old_value = obj:GetProperty(prop_id)
			if old_value ~= value then
				local preset = objs[obj]
				preset:TrackDirty()
				obj:SetProperty(prop_id, self:ClonePropertyValue(value, prop_meta))
				obj:OnEditorSetProperty(prop_id, old_value, ged)
				preset:UpdateDirtyStatus()
				ObjModifiedDelayed(obj)
				ObjModifiedDelayed(preset)
			end
		end
	end)
	importer.LinkedEdit = true
	if mismatch then
		ged:ShowMessage("Warning", "Not all linked edits has been found!")
	end
end

function ReloadEntityResources(paths)
	for _,resource in ipairs(paths) do
		ReloadEntityResource(resource, "modified")
	end
end

function SceneGetSpotData(s, attachedToBone, nodeId, refId, importer)
	local nodeToEnt = s:GetCoordinateConvertMatrix()
	
	local nodeToGlobal = s:GetNodeTransform(nodeId)
	local globalToOrigin = GetRelativeTransform(s:GetNodeTransform(refId))

	local nodeToOrigin = nodeToGlobal * globalToOrigin
	if attachedToBone then
		local nodeData = s:GetNodeData(nodeId)
		local boneToGlobal = s:GetNodeTransform(nodeData.parent_id)
		local globalToBone = boneToGlobal:inverse()
		nodeToOrigin = nodeToGlobal * globalToBone
	end

	local nodeToOriginDet = nodeToOrigin:determinant()
	if nodeToOriginDet < SIE_fPrecisionError then
		return "Spot is not representable without mirror. Mirror for spots is not supported."
	end

	local spotNodeToEntity = SceneDesc.GetConvertedLocalTransform(s, nodeToOrigin)
	return false, spotNodeToEntity
end


--------------------- Editor ------------------------------

local AssetPaths = {
	["Common"] = "CommonAssets/Entities/",
	[""] = "svnAssets/Bin/Common/",
}

local function GetAssetsPath(save_in, postfix)
	local path = AssetPaths[save_in] or AssetPaths[""]
	local mod, err = GetModFromSaveIn(save_in)
	if mod then
		path = mod.content_path
	end
	assert(path)
	postfix = postfix or ""
	return string.format("%s%s", path, postfix)
end

local function GetAssetsRuntimePath(save_in, postfix)
	local path = ""
	local mod, err = GetModFromSaveIn(save_in)
	if mod then
		path = mod.content_path
	end
	assert(path)
	postfix = postfix or ""
	return string.format("%s%s", path, postfix)
end

local function ExportEntity(entity, importer, meshes, states)
	local path = entity.strPath
	local dir = SplitPath(path)
	AsyncCreatePath(dir)
	local err, msg = SceneDesc.ExportEntity(entity, meshes, states)
	importer:FileTouched(path)
	return err, msg
end

local function Traverse(selector_node, clb, parent_item)
	local result = false
	local function __Traverse(selector_node, clb, parent_item)
		local cont, item = clb(selector_node, parent_item)
		if item then
			result = result or {}
			table.insert(result, item)
		end
		if cont == "break" then
			return
		end
	
		local children = selector_node.children_nodes or selector_node
		for _, nnode in ipairs(children) do
			__Traverse(nnode, clb, item)
		end
	end
	__Traverse(selector_node, clb, parent_item)
	return result
end

SIE_Traverse = Traverse

local function ZipTraverse(scene_node, selector_node, clb)
	local cont = clb(scene_node, selector_node)

	if cont == "break" or not scene_node then
		return
	end

	for _, nnode in ipairs(selector_node) do
		local children = scene_node.children_nodes or scene_node
		local child_scene_node = table.find_value(children, "name", nnode.name)
		ZipTraverse(child_scene_node, nnode, clb)
	end
end

local function ResolveSelectors(import_item, importer, callback)
	callback = callback or function(selector_node, state, is_leaf) return false, {node_id = scene_node.id} end
	local result = {}
	Traverse(import_item, function(selector_node, parent_intermediate_data)
		if import_item == selector_node then
			return false, false
		end
		if not selector_node.Enabled then
			return "break"
		end
		local err, data = selector_node:IntermediateData(importer, import_item, parent_intermediate_data)
		if err then
			result.failed = result.failed or {}
			table.insert(result.failed, selector_node)
			result.failed[selector_node] = err
			return "break"
		end

		local err, value = false, nil
		if selector_node.UseAsOrigin then
			if not data.scene_node then
				err = "Cannot be used as origin, no scene node associated."
			else
				result.origin = data.scene_node
				result.origin_id = data.scene_node.id
			end
		end

		if not err then
			local is_leaf = #selector_node == 0
			err, value = callback(selector_node, data, parent_intermediate_data, is_leaf)
		end
		if not err then
			if value ~= nil then
				table.insert(result, value)
			end
		else
			result.failed = result.failed or {}
			table.insert(result.failed, selector_node)
			result.failed[selector_node] = err .. (type(value)=="string" and (" " .. value) or "")
		end

		return false, data
	end)
	return result
end

local function ParseNodeNameMetadata(node_name)
	local templates = {
		{ type = "type", regex = "([^:;]+)", optional = false },
		{ type = "index", regex = "%.(%d+)", optional = true },
		{ type = "metadata", regex = "[:;]([^:;]+)", optional = true },
	}

	if string.starts_with(node_name, "-") then
		templates = {
			{ type = "type", regex = "([^:;]+)", optional = false },
			{ type = "index", regex = "%.(%d+)", optional = true },
			{ type = "metadata", regex = "[:;]([^;]+)", optional = true },
		}
	end
	
	local optional_count = table.count(templates, "optional", true)
	for mask = (1 << optional_count) - 1, 0, -1 do
		local optional_index = 0
		local active_templates = {}
		for _, template in ipairs(templates) do
			if not template.optional or mask & (1 << optional_index) ~= 0 then
				active_templates[#active_templates + 1] = template
			end
			if template.optional then
				optional_index = optional_index + 1
			end
		end
		
		local regex = "^"
		for _, template in ipairs(active_templates) do
			regex = regex .. template.regex
		end
		regex = regex .. "$"
		
		local matched_data = { node_name:match(regex) }
		if next(matched_data) then
			assert(#matched_data == #active_templates)
			local result = {}
			for index, template in ipairs(active_templates) do
				result[template.type] = matched_data[index]
			end
			return result
		end
	end
end

local function NodeNamesCompareLessThan(lhs, rhs)
	local lhs_parsed_name = ParseNodeNameMetadata(lhs) or {type = "", index = 0}
	local rhs_parsed_name = ParseNodeNameMetadata(rhs) or {type = "", index = 0}
	
	local lhs_base_name = lhs_parsed_name.type:lower()
	local rhs_base_name = rhs_parsed_name.type:lower()
	if lhs_base_name ~= rhs_base_name then
		return lhs_base_name < rhs_base_name
	end
	
	local lhs_index = tonumber(lhs_parsed_name.index)
	local rhs_index = tonumber(rhs_parsed_name.index)
	if rhs_index ~= lhs_index then
		return rhs_index and (not lhs_index or lhs_index < rhs_index)
	end
	
	-- nil on equal
end

function SIE_GetImportItemsFromGedSelection(ged, obj)
	local objs = false
	if IsKindOf(obj, "GedMultiSelectAdapter") then
		if table.all(obj.__objects, function(_, v) return IsKindOf(v, "SIE_ImportItem") end) then
			objs = table.copy(obj.__objects)
		else
			objs = {}
			for _, selected_objs in ipairs(obj.__objects) do
				table.iappend(objs, selected_objs)
			end
		end
		
	elseif IsKindOf(obj, "SIE_ImportItem") then
		objs = {obj}
	elseif table.all(obj, function(_, v) return IsKindOf(v, "SIE_ImportItem") end) then
		objs = obj
	else
		objs = {}
	end
	return objs
end

local function ImportItemsFromSelection(ged, obj)
	local objs = SIE_GetImportItemsFromGedSelection(ged, obj)
	
	-- remove currently filtered out ImportItems
	local root = SIE_ImportItem:LocateImporter(ged)
	objs = table.ifilter(objs, function(_, item) return root:FilterObject(item) end)

	return objs
end

local function NormalizeScenePath(scene_path)
	local os_path = ConvertToOSPath(scene_path)
	if not os_path then return false end
	return NormalizeGamePath(os_path)
end

DefineClass.SIE_ImportItem = {
	__parents = {"PresetWithModdingSupport", "PresetWithTags", "SIE_PropertyLink"},
	properties = {
		{ id = "Id", editor = false, default = "", }, -- disabled, but still generated to keep any Preset machinery happy.
		{ id = "SaveIn", editor = false, default = "", }, -- disabled, but still generated to keep any Preset machinery happy.
		{ id = "Group", editor = false, default = "", }, -- disabled, but still generated to keep any Preset machinery happy.

		{ category = "Entity", id = "Entity", editor = "preset_id", default = "", preset_class = "EntitySpec", read_only = function(o) return o.OwnedByArtSpec end },
		{ id = "Origin", editor = "choice", default = "", dont_save = true, items = function(o) return o.GetUniqueSelectorItems end, no_validate = true, },
		{ id = "ImportStatus", editor = "text", read_only = true, default = false, no_validate = true },

		{ category = "Scene", id = "ScenePath_OS", editor = "text", no_edit = true, dont_save = true, read_only = true, default = "", },
		{ category = "Scene", id = "ScenePath", editor = "browse", read_only = true, folder = {"svnAssets/", "CommonAssets/"},
			buttons = {
			{
				name = "UseCurrentScene",
				func = "UseCurrentScene",
				is_hidden = function(self)
					local importer = SIE_ImportItem:LocateImporter()
					if not importer then
						return true
					end
					local current_scene = importer:GetCurrentScenePath()
					if not current_scene or current_scene == "" then
						return true
					end
					local import_items = ImportItemsFromSelection(importer, self)
					for _, import_item in ipairs(import_items) do
						if NormalizeScenePath(import_item.ScenePath) ~= current_scene then
							return false
						end
					end
					return true
				end
			},
			{
				name = "Load",
				func = "LoadScene",
				is_hidden = function(self)
					if IsKindOf(self, "SIE_ImportItem") and self.ScenePath == "" then
						return true
					end
					local importer = SIE_ImportItem:LocateImporter()
					if not importer then
						return true
					end
					local import_items = ImportItemsFromSelection(importer, self)
					local import_items_scene = ""	
					for index, import_item in ipairs(import_items) do
						local import_item_scene = NormalizeScenePath(import_item.ScenePath)
						if import_items_scene ~= import_item_scene then
							if index > 1 then return true end
							import_items_scene = import_item_scene
						end
					end
					return import_items_scene == "" or import_items_scene == importer:GetCurrentScenePath()
				end
			},
			{"Locate", "Ged_SIE_LocateFile_Prop"},
		} },
		{ id = "ConvertToAscii", default = false, category = "Debug", editor = "buttons", buttons = { {name = "FBX ConvertToAscii",  func = "FBXConvertToAscii"} } },
		{ id = "EntityPath", category = "Debug", editor = "text", read_only = true, default = "", buttons = {{"Locate", "Ged_SIE_LocateFile_Prop"}}},
		{ id = "IncludeInGameTests", category = "Debug", editor = "bool", default = false, },
	},
	EditorView = T(492905421972, "ImportItem"),
	ContainerClass = "SIE_ImportItemSelector",
	PresetClass = "SIE_ImportItem",
	
	GedEditor = "SceneImportEditor",
	EditorTreeStartsCollapsed = true, -- for better Ged performance with 1000s of presets
	EditorMenubar = "Editors.Art",
	EditorMenubarName = "Importer",
	EditorIcon = "CommonAssets/UI/Menu/object_options.tga",

	ImportOrderPriority = 0,
	OwnedByArtSpec = true,
	ScenePath = "",
	ScenePathRequired = true,
	is_source_data = true,
	ShowInModItems = false,
}

local s_MaterialToImportItems = false

local function BuildMaterialToImportItems()	
	s_MaterialToImportItems = setmetatable({}, weak_keys_meta)
	ForEachPreset(SIE_ImportItem, function(import_item)
		if import_item:IsKindOf("SIE_ImportItem_Mesh") then
			Traverse(import_item[1], function(selector)
				local material = selector:GetMaterialPreset()
				if not material then return end
				if not s_MaterialToImportItems[material] then
					s_MaterialToImportItems[material] = setmetatable({ import_item }, weak_values_meta)
				else
					table.insert_unique(s_MaterialToImportItems[material], import_item)
				end
			end)
		end
	end)
end

function SIE_ImportItem:GetImportItemsUsingMaterial(material)
	if not s_MaterialToImportItems then
		BuildMaterialToImportItems()
	end
	return s_MaterialToImportItems[material] or empty_table
end

function SIE_ImportItem:OnDataUpdated()
	s_MaterialToImportItems = false
end

function SIE_ImportItem:SetScenePath(scene_path)
	self.ScenePath = scene_path
	self.ScenePath_OS = NormalizeGamePath(ConvertToOSPath(self.ScenePath))
end

function SIE_ImportItem:GetScenePath()
	return self.ScenePath
end

function SIE_ImportItem:GetDiagnosticMessage()
	local ok, current_error, prop_id = procall(self.GetError, self)
	if not ok then
		return { string.format("'%s' GetError has crashed.", self.class), "error" }
	elseif current_error then
		if type(current_error) == "table" then
			if current_error[#current_error] ~= "error" then
				table.insert(current_error, "error")
			end
			current_error.prop_id = prop_id
			return current_error
		end
		return { current_error, "error", prop_id = prop_id }
	end
	
	local ok, current_warning, prop_id = procall(self.GetWarning, self)
	if not ok then
		return { string.format("'%s' GetWarning has crashed.", self.class), "error" }
	elseif current_warning then
		if type(current_warning) == "table" then
			if current_warning[#current_warning] ~= "warning" then
				table.insert(current_warning, "warning")
			end
			current_warning.prop_id = prop_id
			return current_warning
		end
		return { current_warning, "warning", prop_id = prop_id }
	end
end

function SIE_ImportItem:GetUniqueSelectorItems()
	local vals = table.values(self:UniqueSelectorsToId())
	table.sort(vals)
	table.insert(vals, 1, "")
	return vals
end

function SIE_ImportItem:CleanupUnusedSelectors(filter, root_selector)
	local function __DFSearch(selector)
		local keep = false
		local idx = 1
		while idx <= #selector do
			local child_sel = selector[idx]
			local keep_child = __DFSearch(child_sel)
			keep = keep or keep_child

			if not keep_child then
				child_sel:delete()
			else
				idx = idx + 1
			end
		end

		if selector ~= self then
			keep = keep or filter(selector)
		end

		return keep
	end
	__DFSearch(root_selector or self)
end

function SIE_ImportItem:TrySetScenePath_OS(scene_path, force)
	if self:GetScenePath() ~= "" and not force then
		return
	end
	local path = self:ConvertScenePathToRelative(scene_path)
	if path and path ~= "" then
		self:SetScenePath(path)
	elseif self.mod then -- If in mod, allow OS Path. But still prefer relative if available.
		self:SetScenePath(scene_path)
	end
end

function SIE_ImportItem:ConvertScenePathToRelative(scene_path)
	local folders = self:GetPropertyMetadata("ScenePath").folder
	for _, folder in ipairs(folders) do
		local basePath = ConvertToOSPath(folder)
		local relativePath = GetRelativePath(scene_path, basePath, folder)
		if relativePath then
			return relativePath
		end
	end
end

function SIE_ImportItem:UseCurrentScene(root, prop_id, ged)
	local importer = self:LocateImporter(ged)
	if not importer then return end
	self:TrySetScenePath_OS(importer:GetCurrentScenePath(), "force")
end

function SIE_ImportItem:FBXConvertToAscii(root, prop_id, ged)
	local scene_path = ConvertToOSPath(self.ScenePath)
	local dir, name, ext = SplitPath(scene_path)
	name = name .. "_ascii"
	local dst_path = dir .. name .. ext
	local err = SceneDesc.ConvertFbx(scene_path, dst_path, true)
	if err then
		print(err)
		return
	end
	ged:LocateFile(dst_path)
end

function SIE_ImportItem:LoadScene(root, prop_id, ged)
	local importer = self:LocateImporter(ged)
	if not importer then return end
	local err = importer:SetCurrentScenePath(self.ScenePath)
	if err then
		ged:ShowMessage("Failed loading scene!", string.format('Path: %s\nError: %s', self.ScenePath, err))
	end
end

function SIE_ImportItem:GetGroup()
	return self.Entity
end

function SIE_ImportItem:GetSaveFolder(save_in)
	save_in = save_in or self:GetSaveIn()
	local mod = GetModFromSaveIn(save_in)
	if mod then
		return mod.content_path .. "/SourceData/"
	end
	if save_in == "Common" then
		return string.format("CommonAssets/Spec/")
	else
		return string.format("svnAssets/Spec/")
	end
end

local function GetSavePath(import_item, save_in, group)
	local folder = import_item:GetSaveFolder(save_in)
	if not folder then
		return
	end
	return string.format("%s%s/%s.lua", folder, import_item.FilePerGroup, group or import_item.group)
end

function SIE_ImportItem:ShouldSave()
	return #self > 0 -- Has something attached
end

function SIE_ImportItem:GetSavePath(...)
	local should_save = self:ShouldSave()
	if not should_save then return end
	return GetSavePath(self, ...)
end

function SIE_ImportItem:SaveAllCollectAndRun(force_save_all, ...)
	local class = self.PresetClass or self.class
	ForEachPresetExtended(class, function(preset, group)
		preset:EditorData().save_path = nil
		local path = GetSavePath(preset)
		if io.exists(path) and (force_save_all or preset:IsDirty()) then
			g_PresetDirtySavePaths[path] = class
		end
	end)
	return Preset.SaveAllCollectAndRun(self, force_save_all, ...)
end

function SIE_ImportItem:GenerateCode(code)
	-- drop redundant/unneeded data
	local should_save = #self > 0 -- Has something attached
	
	if should_save then
		self.id = nil
		self.group = nil
		self.save_in = nil
		Preset.GenerateCode(self, code)

		self.save_in = self:GetSaveIn()
		self.group = self:GetGroup()
		self.id = self:GetId()
	end
end

function SIE_ImportItem:SyncImportItemsWithArtSpecEntity(entity_spec, entity_name, create_missing)
	local dummyAnim = false
	local dummyMesh = false
	local dummySkel = false
	local dummyMask = false
	
	local presets_in_group = Presets.SIE_ImportItem[entity_name] or empty_table
	local referenced_importitems = {}

	local assetspec_to_imitem = {}
	local function addref(assetspec, imitem)
		if not assetspec_to_imitem[assetspec] then
			assetspec_to_imitem[assetspec] = {}
		end
		table.insert(assetspec_to_imitem[assetspec], imitem)
	end

	local masks = entity_spec and entity_spec:GetSpecSubitems("MaskSpec", not "inherit") or false
	for mask_name, mask in pairs(masks) do
		local mesh = entity_spec:GetMeshSpec(mask.mesh)
		if mesh.animated then
			dummyMask = dummyMask or SIE_ImportItem_Mask:new{}
			dummyMask.Entity = entity_name
			dummyMask.Mesh = mask.mesh
			dummyMask.Mask = mask_name
			dummyMask:SetMod(entity_spec.mod)
			dummyMask:UpdateReadOnlyPresetProperties()

			referenced_importitems[dummyMask:GetId()] = true
			local already_existing_anim_imitem = presets_in_group[dummyMask:GetId()]
			if not already_existing_anim_imitem then
				if create_missing then
					dummyMask:Register()
					addref(mask, dummyMask)
					dummyMask = false
				end
			else
				addref(mask, already_existing_anim_imitem)
			end
		end
	end

	local states = entity_spec and entity_spec:GetSpecSubitems("StateSpec", not "inherit") or false
	for state_name, state in pairs(states) do
		local mesh = entity_spec:GetMeshSpec(state.mesh)
		if mesh and mesh.animated and not string.starts_with(state_name, "_mesh") then
			dummyAnim = dummyAnim or SIE_ImportItem_Anim:new{}
			dummyAnim.Entity = entity_name
			dummyAnim.State = state_name
			dummyAnim:SetMod(entity_spec.mod)
			dummyAnim:UpdateReadOnlyPresetProperties()

			referenced_importitems[dummyAnim:GetId()] = true
			local already_existing_anim_imitem = presets_in_group[dummyAnim:GetId()]
			if not already_existing_anim_imitem then
				if create_missing then
					dummyAnim:Register()
					addref(state, dummyAnim)
					dummyAnim = false
				end
			else
				addref(state, already_existing_anim_imitem)
			end
		end
	end

	local meshes = entity_spec and entity_spec:GetSpecSubitems("MeshSpec", not "inherit") or false
	for mesh_name, mesh in pairs(meshes) do
		local skeletonId = false
		for lod = 0, #mesh.lod_limits - 1 do
			dummyMesh = dummyMesh or SIE_ImportItem_Mesh:new{}
			dummyMesh.Entity = entity_name
			dummyMesh.Mesh = mesh_name
			dummyMesh.Lod = lod
			dummyMesh:SetMod(entity_spec.mod)
			dummyMesh:UpdateReadOnlyPresetProperties()

			if lod == 0 then
				skeletonId = dummyMesh:GetSkeletonPresetId()
			end

			referenced_importitems[dummyMesh:GetId()] = true
			local already_existing_mesh_imitem = presets_in_group[dummyMesh:GetId()]
			if not already_existing_mesh_imitem then
				if create_missing then 
					dummyMesh:Register()
					addref(mesh, dummyMesh)
					dummyMesh = false
				end
			else
				addref(mesh, already_existing_mesh_imitem)
			end
		end

		if mesh.animated then
			dummySkel = dummySkel or SIE_ImportItem_Skeleton:new{}
			dummySkel.Entity = entity_name
			dummySkel.Mesh = mesh_name
			dummySkel:SetMod(entity_spec.mod)
			dummySkel:UpdateReadOnlyPresetProperties()

			if skeletonId == dummySkel:GetId() then
				referenced_importitems[dummySkel:GetId()] = true
				local already_existing_skel_imitem = presets_in_group[dummySkel:GetId()]
				if not already_existing_skel_imitem then
					if create_missing then
						dummySkel:Register()
						addref(mesh, dummySkel)
						dummySkel = false
					end
				else
					addref(mesh, already_existing_skel_imitem)
				end
			end
		end
	end

	if create_missing then
		for _, preset in ipairs(table.copy(presets_in_group)) do
			if not referenced_importitems[preset:GetId()] then
				print("Deleted", preset:GetId())
				DeletePreset(preset)
			end
		end
	end

	table.sort(presets_in_group, self.Compare)
	return assetspec_to_imitem
end

if FirstLoad then
	g_ImportItemsLoaded = false
end
function SIE_ImportItem:SyncImportItemsWithArtSpec()
	if not g_ImportItemsLoaded then return end
	if not GedObjects[Presets.SIE_ImportItem] then return end
	local entities = {}
	ForEachPresetGroup("SIE_ImportItem", function(group)
		entities[group] = false
	end)
	ForEachPreset("EntitySpec", function(entity_spec)
		entities[entity_spec.id] = entity_spec
	end)
	for entity_name, entity_spec in pairs(entities) do
		SIE_ImportItem:SyncImportItemsWithArtSpecEntity(entity_spec, entity_name, true)
	end
	ObjModified(Presets.SIE_ImportItem)
end

function SIE_ImportItem:Clone(...)
	local clone = PropertyObject.Clone(self, ...)
	for k, v in ipairs(self) do
		clone[k] = v:Clone()
	end
	return clone
end

function OnMsg.DataLoaded()
	if not g_ImportItemsLoaded and Platform.developer then
		for _, directory in ipairs(io.listfiles("CommonAssets/Spec/", "SIE_ImportItem*", "folders")) do
			LoadPresetFiles(directory)
		end
		for _, directory in ipairs(io.listfiles("svnAssets/Spec/", "SIE_ImportItem*", "folders")) do
			LoadPresetFiles(directory)
		end
		SIE_ImportItem:PostLoadPresets(Presets.SIE_ImportItem)
		g_ImportItemsLoaded = true
	end
end

function SIE_ImportItem:UpdateReadOnlyPresetProperties(rename)
	self.save_in = self:GetSaveIn()
	if rename then
		self:SetGroup(self:GetGroup())
		self:SetId(self:GetId())
	else
		self.group = self:GetGroup()
		self.id = self:GetId()
	end
end

function SIE_ImportItem:Init()
	self:UpdateReadOnlyPresetProperties()
end

function SIE_ImportItem:GetId()
	return string.format("%s", self.Entity)
end

function SIE_ImportItem:GetSaveIn()
	if self.mod then
		return "Mod/" .. self.mod.id
	end
	local entity_spec = EntitySpecPresets[self.Entity]
	if entity_spec then
		return entity_spec:GetSaveIn()
	end
	return ""
end

function SIE_ImportItem:RecoverSelectorParents() -- Some GedOps break parentTables; Until those can be fixed use this to recover of failure
	Traverse(self, function(selector, real_parent)
		if self == selector then return false, selector end
		local parent = GetParentTable(selector)
		if parent ~= real_parent then
			print(string.format("Parent mismatch of ImItem %s, Sel %s>%s. Fixing up...", self.id, real_parent.name, selector.name))
			UpdateParentTable(selector, real_parent)
		end
		return false, selector
	end)
end

function SIE_ImportItem:EditorStyle()
	local importer = self:LocateImporter()
	if importer then
		local errlist = self:CachedImportStatus(importer)
		if errlist then
			return "<style GedWarning>"
		end
		return "<style ImporterItemOK>"
	end
	return ""
end

function OnMsg.ObjModified(obj)
	if IsKindOfClasses(obj, "SIE_ImportItem", "SIE_ImportItemSelector") then
		local importitem = IsKindOf(obj, "SIE_ImportItem") and obj or obj:LocateImportItem()
		if not importitem then
			return
		end
		local importer = importitem:LocateImporter()
		if not importer then
			return
		end
		Traverse(importitem, function(item)
			importer.importstatus_cache[item] = nil
		end)
	end
end

function SIE_ImportItem:UniqueSelectorsToId()
	local node_index = {}
	Traverse(self, function(node, parent_node)
		if not parent_node then return false, node end
		local parent_name = node_index[parent_node] and node_index[parent_node] .. " >" or ""
		local current_name = parent_name .. node.name
		node_index[node] = current_name
		return false, node
	end)
	return node_index
end

function SIE_ImportItem:FindSelector(prop_id)
	local found = false
	Traverse(self, function(selector)
		if self ~= selector and selector:GetProperty(prop_id) then
			found = selector
			return "break"
		end
	end)
	return found
end

function SIE_ImportItem:FindSelectorId(prop_id)
	local selector = self:FindSelector(prop_id)
	return self:UniqueSelectorsToId()[selector] or ""
end

function SIE_ImportItem:MarkSelector(selector_id, prop_id)
	local current = self:FindSelector(prop_id)
	if current then current:SetProperty(prop_id, false) end

	local uniques = self:UniqueSelectorsToId()
	for node, id in pairs(uniques) do
		if selector_id == id then
			node:SetProperty(prop_id, true)
			break
		end
	end
end

function SIE_ImportItem:FindOriginSelector()
	return self:FindSelector("UseAsOrigin")
end

function SIE_ImportItem:GetOrigin()
	return self:FindSelectorId("UseAsOrigin")
end

function SIE_ImportItem:SetOrigin(selector_name)
	self:MarkSelector(selector_name, "UseAsOrigin")
end

function SIE_ImportItem:GetError()
	if not self:CheckArtSpec() then
		return string.format("ArtSpec Entity %s not found", self.Entity)
	end
end

function SIE_ImportItem:GetWarning()
	local importer, ged = self:LocateImporter()
	if not importer then
		return
	end

	local current_scene_path = importer:GetCurrentScenePath()
	if current_scene_path == "" and self.ScenePathRequired then
		if self.ScenePath ~= "" then
			return {"No scene loaded.", "warning", resolveFunc = "LoadScene", resolveFuncText = "Click to load"}
		else
			return {"No scene loaded.", "warning"}
		end
	end
	if self.ScenePath ~= "" and NormalizeScenePath(self.ScenePath) ~= current_scene_path then
		return {"Marked in other scene.", "warning", resolveFunc = "LoadScene", resolveFuncText = "Click to load"}
	end

	if ged:ResolveObj("SelectedPreset") == self or (self.ScenePath_OS ~= "" and self.ScenePath_OS == importer:GetCurrentScenePath()) then
		return self:CheckImportStatus(importer)
	end
end

function SIE_ImportItem:CheckArtSpec()
	return EntitySpecPresets[self.Entity]
end

function SIE_ImportItem:CheckImportStatus(importer)
	if not self:CheckArtSpec() then
		return string.format("ArtSpec Entity %s not found", self.Entity)
	end
	if self.class == "SIE_ImportItem" then
		return "Abstract class"
	end
end

function SIE_ImportItem:CachedImportStatus(importer)
	if not importer then
		return self:CheckImportStatus(importer)
	end
	local err = importer.importstatus_cache[self]
	if err ~= nil then
		return err
	end
	local err = self:CheckImportStatus(importer)
	importer.importstatus_cache[self] = err
	return err
end

function SIE_ImportItem:GetImportStatus()
	return self:CheckImportStatus(self:LocateImporter())
end

function SIE_ImportItem:GetPresetStatusText()
	return self:CheckImportStatus(self:LocateImporter()) or ""
end

function SIE_ImportItem:LocateImporter(ged) -- TODO: Assumes a single editor
	if ged then
		if IsKindOf(ged, "SIE_Root") then
			return ged
		end
		if ged.app_template == "SceneImportEditor" then
			return ged:ResolveObj("Importer"), ged
		end
	end
	for _, conn in pairs(GedConnections) do
		if conn.app_template == "SceneImportEditor" then
			return conn:ResolveObj("Importer"), conn
		end
	end
	return false
end

function SIE_ImportItem:DbgLocateScene()
	local importer = self:LocateImporter()
	return importer.scene
end

function SIE_ReloadModEntitiesByImportItems(import_items_touched)
	-- GoldMaster do not have file changed hooks, but the import items report touched files for SVN, which can be used for manually reloading them.
	-- TODO: Investigate if we shoudn't do this for developer instead of relying on changed files.
	GedSetUiStatus("reloading", "Reloading entities")
	
	for imitem, files in pairs(import_items_touched) do
		if imitem.mod then
			DelayedLoadEntity(imitem.mod, imitem.Entity)
		end
	end
	WaitDelayedLoadEntities()
	Msg("BinAssetsLoaded") -- force entity-related structures reload - not needed for this visualization, but necessary to use this e.g. in a building a bit later

	GedSetUiStatus("reloading")
end

function Ged_SIE_ImportRequestAction(ged, obj)
	local importer = SIE_ImportItem.LocateImporter(ged)

	local objs = ImportItemsFromSelection(ged, obj)
	local errors, logs = importer:ImportFromAnyScenes(objs, ged)
	if not errors or not next(errors) then
		SIE_ImportItem:SavePresets(objs, false, ged)

		if not Libs.DevToolsPrivate or true then
			SIE_ReloadModEntitiesByImportItems(importer.touched_import_items)
		end
	end
	importer:ImportReport(ged, objs, errors, logs)
end

function Ged_SIE_CommitRequestAction(ged, obj)
	local importer = SIE_ImportItem.LocateImporter(ged)
	local objs = ImportItemsFromSelection(ged, obj)
	importer:CommitByList(objs, ged)
end

function SIE_ImportItem:ResolveSelectors(importer, treat_warn_as_error)
	local errlist_tmp = SIE_ErrList:new{}
	local node_list = ResolveSelectors(self, importer, function(sel_node, data)
		errlist_tmp:Clear()
		local errlist = sel_node:CheckImportStatus(importer, self, data.scene_node, false, errlist_tmp)
		if errlist and errlist:FirstErr() then
			return errlist:FirstErr()
		end
		if errlist and errlist:FirstWarn() then
			if treat_warn_as_error then
				return errlist:FirstWarn()
			end
		end
		return false, {
			node_id = data.scene_node and data.scene_node.id or -1,
			node = data.scene_node,
			import_mesh = sel_node.ImportMesh,
			import_track = sel_node.ImportTrack,
			bone = sel_node.Bone
		}
	end)
	return node_list
end

function SIE_ImportItem:TrySelectOrigin(fallback_to_rootnode)
	local origin_selector = self:FindOriginSelector()
	if origin_selector then
		return origin_selector
	end
	local found = false 
	local origin_pattern = "(origin).*"
	Traverse(self, function(selector)
		if string.match(string.lower(selector.name or ""), origin_pattern) then
			selector.UseAsOrigin = true
			found = selector
			return "break"
		end
	end)
	if fallback_to_rootnode and not found and self[1] then
		self[1].UseAsOrigin = true
		found = self[1]
	end
	return found
end

function SIE_ImportItem:RegisterInVirtualTree(register)
	return -- Import items are not visible in mod editor
end


local colliderKindItems = function()
	local collider_kind_type_info = TypeInfo.GetByName("EntityPersist::Collider::Kind")	
	return collider_kind_type_info:GetEnumNames()
end

local MeshHelp = string.format([[
	<image CommonAssets/UI/PresetEditors/SceneImportBlenderHelp.png>
	Double click the scene nodes you want imported from the rightmost panel. Nodes will be automatically assigned roles based on naming convention and their contents:
	 - Ingame Mesh (&material). Auto marked if they contain mesh and material but don't fit in any other category.
	 - Collision (or surface). Auto marked if they contain mesh and are named (case insensitive):
	  - CollisionBox (auto selects AABB or OBB)
	  - Collision%s
	 - Spot. Auto marked if name starts with dash "-".
	 - Origin. Auto marked if named "Origin".

	 You can review and manually modify the roles in the middle panel. Import button is located on the main toolbar.
]], table.concat(colliderKindItems(), "\n\t  - Collision", 2))

DefineClass.SIE_ImportItem_Mesh = {
	__parents = {"SIE_ImportItem"},
	properties = {
		{category = "Entity", id = "Mesh", editor = "choice", default = "", items = function(o) return o:GetPossibleEntityMeshes() end, read_only = function(o) return o.OwnedByArtSpec end},
		{category = "Entity", id = "Lod", editor = "choice", default = 0, items = function(o) return o:GetPossibleLods() end, read_only = function(o) return o.OwnedByArtSpec end },
		{id = "IsAnimated", editor = "bool", default = false, read_only = true, dont_save = true, },
		{id = "LodDistance", editor = "number", default = 0, },

		{id = "OptimizeMesh", editor = "bool", default = true, },

		{id = "SkeletonPresetId", category = "Debug", editor = "preset_id", default = "", read_only = true, preset_class = "SIE_ImportItem_Skeleton", preset_group = function(o) return o:GetSkeletonSourceEntity() end },
		{id = "SkeletonPath", category = "Debug", editor = "text", default = "", read_only = true, buttons = {{"Locate", "Ged_SIE_LocateFile_Prop"}}, },
		--{id = "MeshPath", category = "Debug", editor = "text", default = "", read_only = true, buttons = {{"Locate", "Ged_SIE_LocateFile_Prop"}}, },
	},
	ContainerClass = "SIE_ImportItemSelector",

	FilePerGroup = "SIE_ImportItem",
	ImportOrderPriority = 10,
	
	Documentation = MeshHelp,
}

function SIE_ImportItem_Mesh:GetEditorView()
	return string.format("%sMesh '%s' Lod '%s'<hide>%s", self:EditorStyle(), self.Mesh, self.Lod, self.Entity)
end

function SIE_ImportItem_Mesh:GetId()
	return string.format("Mesh %s_%s.%s", self.Entity, self.Mesh, self.Lod)
end

function SIE_ImportItem_Mesh:GetSkeletonResource()
	local skeletonPath = self:GetSkeletonPath()
	if skeletonPath and skeletonPath ~= "" then
		local skeletonID = ResourceManager.GetResourceID(skeletonPath)
		local skeleton = ResourceManager.GetResource( skeletonID, true )

		if skeleton:HasObject() and getmetatable(skeleton) then
			return skeleton
		end
	end
end

function SIE_ImportItem_Mesh:GetSkeletonSourceEntity()
	local entity_spec = EntitySpecPresets[self.Entity] or false
	if not entity_spec then
		return false
	end

	local spec, es = entity_spec:GetInheritedSpec(function(spec) return spec.class == "MeshSpec" and spec.name == self.Mesh end)
	if spec and spec.animated then
		return es.id, spec.name, es
	end

	return false
end

function SIE_ImportItem_Mesh:GetSkeletonPresetId()
	local ent, mesh = self:GetSkeletonSourceEntity()
	if not ent then return "" end
	local meshFilename = string.format("Skel %s_%s", ent, mesh)
	return meshFilename
end

function SIE_ImportItem_Mesh:GetSkeletonPath()
	local ent, mesh, entity_spec = self:GetSkeletonSourceEntity()
	if not ent then return "" end
	local meshFilename = string.format("%s_%s", ent, mesh)
	return GetAssetsRuntimePath(entity_spec:GetSaveIn(), "Skeletons/" .. meshFilename .. ".hgskel", meshFilename)
end

function SIE_ImportItem_Mesh:GetMeshPath()
	local meshFilename = string.format("%s_%s", self.Entity, self.Mesh)
	if self.Lod >= 1 then
		meshFilename = meshFilename .. "." .. self.Lod 
	end
	return GetAssetsPath(self:GetSaveIn(), "Meshes/".. meshFilename ..".hgrm"), meshFilename
end

function SIE_ImportItem_Mesh:GetIsAnimated()
	local entity_spec = EntitySpecPresets[self.Entity] or false
	if not entity_spec then
		return false
	end

	local meshes = entity_spec:GetSpecSubitems("MeshSpec", not "inherit")
	local meshspec = meshes[self.Mesh]
	if not meshspec then
		return
	end

	return meshspec.animated or false
end


function SIE_ImportItem_Mesh:CheckImportStatus(importer)
	local err = SIE_ImportItem.CheckImportStatus(self, importer)
	if err then
		return err
	end
	
	local skeleton = self:GetSkeletonPath()
	if skeleton and skeleton ~= "" then
		local skeletonPath = ResourceManager.GetResourcePath(skeleton)
		local exists = io.exists(skeletonPath)
		if not exists then
			return "Skeleton does not exist. Import it first."
		end
	end
	
	if not importer then
		return
	end
	
	local node_list = self:ResolveSelectors(importer, not "warnings_as_errors")
	if node_list.failed and #node_list.failed > 0 then
		return string.format("Node %s: %s", node_list.failed[1].name, node_list.failed[node_list.failed[1]])
	end
	if not next(node_list) then
		return "Nothing marked for import."
	end
	if not table.find(node_list, "import_mesh", true) then
		return "No meshes marked for import."
	end
	if not node_list.origin_id then
		return "Origin not found"
	end
end

function GetMeshColorChannelData(meshChannelUsage, usageMask)
	local srcChannels = {}
	
	local presentUsageMask = 0
	for i, usage in ipairs(meshChannelUsage) do
		local usageBit = shift(1, usage-1)
		presentUsageMask = bor(presentUsageMask, usageBit)
		if usage ~= const.vcuNone and band(usageMask, usageBit) ~= 0 then
			srcChannels[#srcChannels+1] = { srcIndex = i-1, usage = usage }
		end
	end
	
	local missingUsageMask = band(usageMask, bnot(presentUsageMask))
	if missingUsageMask ~= 0 then
		local usageNames = TypeInfo.GetByName("EVertexColorUsage"):GetEnumNames()
		local nameStr = ""
		for usage, name in ipairs(usageNames) do
			local usageBit = shift(1, usage - 1)
			if band(missingUsageMask, usageBit) ~= 0 then
				if #nameStr > 0 then
					nameStr = nameStr .. ", "
				end
				nameStr = nameStr .. name
			end
		end
		return nil, "Mesh is missing vertex color channels for usages: " .. nameStr
	end
	
	table.sort(srcChannels, function(a, b)
		return a.usage < b.usage
	end)
	
	return srcChannels
end

function GetMeshTexCoordAttrNames(meshVertexAttrLabels, requiredLabels)
	local meshLabelToAttr = {}
	for attr,label in pairs(meshVertexAttrLabels) do
		meshLabelToAttr[label] = attr
	end
	
	local missingLabels = ""
	local attrNames = {}
	for _,req in ipairs(requiredLabels) do
		local attr = meshLabelToAttr[req]
		if attr then
			attrNames[#attrNames+1]=attr
		else
			if #missingLabels > 0 then
				missingLabels = missingLabels .. ", "
			end
			missingLabels = missingLabels .. req
		end
	end
	
	if #missingLabels > 0 then
		return "Mesh is missing required texture coordinates with labels: " .. missingLabels
	end
	
	return false, requiredLabels
end

local function UpdateMaterialDataVertexColorUsage(mat_data)
	local material_props = mat_data.material_props
	local vcuVal = TypeInfo.CreateValue("EVertexColorUsage")
	local getVcuVal = function(vcu)
		vcuVal:set(vcu)
		return vcuVal:enum_value()
	end
	local getVcuBit = function(vcu)
		return vcu ~= const.vcuNone and shift(1, vcu-1) or 0
	end
	
	local vertColorUsages = {}
	local vertColorRequiredMask = 0
	for i,vcu in ipairs(material_props.VertexColorUsages) do
		vertColorUsages[i] = getVcuVal(vcu)
		vertColorRequiredMask = vertColorRequiredMask | getVcuBit(vertColorUsages[i])
	end

	local vertColorChannelData = GetMeshColorChannelData(vertColorUsages, vertColorRequiredMask)
	assert(vertColorChannelData)

	local getVcuName = function(val)
		vcuVal:set(val)
		return vcuVal()
	end
	material_props.VertexColorUsages = {}
	for i,chan in ipairs(vertColorChannelData) do
		material_props.VertexColorUsages[i] = getVcuName(chan.usage)
	end
 
	mat_data.vert_color_channels = vertColorChannelData
end	

local function GetVertexAttribTexCoordsData(mesh_vertex_attributes)
	local mesh_tex_attr_labels = {}
	local mesh_tex_attr_default
	for _, attribute in ipairs(mesh_vertex_attributes) do
		if SceneDesc.IsTexCoordVertexAttrName(attribute) then
			mesh_tex_attr_default = mesh_tex_attr_default or attribute
			mesh_tex_attr_labels[attribute] = attribute
		end
	end
	return mesh_tex_attr_default, mesh_tex_attr_labels
end	

local function UpdateMaterialDataTexAttrNames(mat_data)
	local mesh_tex_attr_default, mesh_tex_attr_labels = GetVertexAttribTexCoordsData(mat_data.mesh_vertex_attributes)
	local err
	err, mat_data.tc_attr_names = GetMeshTexCoordAttrNames(mesh_tex_attr_labels, mat_data.required_tex_attr_labels)
	return err
end	

local function GetMaterialDataForMesh(mesh_vertex_attributes, material, compressed_map_paths)
	local mesh_tex_attr_default, mesh_tex_attr_labels = GetVertexAttribTexCoordsData(mesh_vertex_attributes)
	local required_tex_attr_labels = {}

	local material_props = {}
	for map_type, map_path in pairs(compressed_map_paths) do
		if map_path and (string.starts_with(map_path, "Mod/") or string.starts_with(map_path, "Textures/")) then
			material_props[map_type] = map_path
		else
			local folder, name, ext = SplitPath(map_path)
			material_props[map_type] = "Textures/" .. name .. ".dds"
		end
	end
	
	local mat_tex_data = material:GetTexturesMapsInfo()
	local maxTexCoordIndex = -1
	for map, data in pairs(mat_tex_data) do
		if type(data.channel) == "number" then
			assert(data.channel == 0) -- default channel
			data.channel = mesh_tex_attr_default
		else
			if mesh_tex_attr_labels[data.channel] then
				if data.channel == mesh_tex_attr_default and data.tc_index > 0 then
					return nil, string.format("Material '%s' should reference map '%s' as 'default' and not by name.", material.id, data.channel)
				end
				data.channel = mesh_tex_attr_labels[data.channel]
			end
		end
		required_tex_attr_labels[data.tc_index + 1] = data.channel
		maxTexCoordIndex = Max(maxTexCoordIndex, data.tc_index)
		local channelProp = map .. "Channel"
		material_props[channelProp] = data.tc_index
		assert(#material_props[map] > 0)
	end
	assert(#required_tex_attr_labels == maxTexCoordIndex+1)
	
	material:ForEachMapType(function(map)
		if material_props[map] == nil then
			material_props[map] = ""
			material_props[map.."Channel"] = -1
		end
	end)
	
	local material_data_type_info = TypeInfo.GetByName("MaterialData")
	material_data_type_info:ForEachMember(function(member_of, member)
		local prop_id = member:GetName()	
		if material_props[prop_id] == nil then
			material_props[prop_id] = material:GetProperty(prop_id)
		end
		return true
	end)

	material_props.Name = material.id

	return {
		material_props = material_props,
		required_tex_attr_labels = required_tex_attr_labels,
		mesh_vertex_attributes = mesh_vertex_attributes,
	}
end	

function GetVertexColorUsageFromProperties(mat_props)
	return table.copy(mat_props.VertexColorUsages)
end

function SetVertexColorUsageToMaterial(mat_props, vcu)
	mat_props.VertexColorUsages = table.copy(vcu)
end

function MergeVertexColorUsages(vcu1, vcu2)
	local len = max(#vcu1, #vcu2)
	local vcu = {}
	for i = 1,len do
		local u1 = vcu1[i] or "vcuNone"
		local u2 = vcu2[i] or "vcuNone"
		if u1 == "vcuNone" then
			vcu[i] = u2
		elseif u2 == "vcuNone" then
			vcu[i] = u1
		else
			-- can't merge
			return
		end
	end
	return vcu
end	

function MergeVertexAttrLists(attr1, attr2)
	-- one list has to be a prefix of the other
	for i = 1, Min(#attr1, #attr2) do
		if attr1[i] ~= attr2[i] then
			-- can't merge
			return
		end
	end
	return #attr1 > #attr2 and attr1 or attr2
end	

function SIE_ImportItem_Mesh:GetNodeImportData(importer, selector, data)
	local scene_node = data.scene_node
	local material = selector:GetMaterialPreset()
	if not material then
		return "Material not found"
	end

	assert(table.count(scene_node.prototypes, "type", "SceneProtoMesh") == 1)
	local mesh_prototype = table.find_value(scene_node.prototypes, "type", "SceneProtoMesh")

	local compressed_map_paths = {}
	material:ForEachMapType(function(map_type)
		local material_map = material:GetProperty(map_type)
		if material_map and material_map ~= "" then
			compressed_map_paths[map_type] = material:GetMapImportPath(self:GetSaveIn(), material_map)
		end
	end)
	
	local mat_data, mat_err = GetMaterialDataForMesh(mesh_prototype.vertex_attributes, material, compressed_map_paths)
	if mat_err then
		return mat_err
	end
	local vcu = GetVertexColorUsageFromProperties(mat_data.material_props)
	
	if not selector.ExportFromMaterial then
		local selectorVcu = GetVertexColorUsageFromProperties(selector)
		vcu = MergeVertexColorUsages(vcu, selectorVcu)
		if not vcu then
			return string.format("Mesh export vertex color usages for selector '%s' are incompatible with material '%s'", selectr.name, mat_data.material_props.Name)		
		end
		
		local reqTexAttrSelector = {}
		for _,tcAttr in ipairs(selector.TexCoordAttributes) do
			reqTexAttrSelector[tcAttr] = true
		end
		mat_data.required_tex_attr_labels = MergeVertexAttrLists(mat_data.required_tex_attr_labels, reqTexAttrSelector)
		if not mat_data.required_tex_attr_labels then
			return string.format("Mesh export texture coordinate vertex attributes for selector '%s' are incompatible with material '%s'", selector.name, mat_data.material_props.Name)		
		end
		
		if selector.TangentSpace then
			if not table.find(mat_data.mesh_vertex_attributes, "normal") then
				return string.format("Mesh '%s' is missing normals but is set to export tangent space", selector.name)
			end
			if selector.TangentSpaceGenerationMapChannel >= 0 then
				if selector.TangentSpaceGenerationMapChannel >= #selector.TexCoordAttributes then
					return string.format("Mesh '%s' has invalid tangent space generation texture map channel", selector.name)
				end
				mat_data.gen_tangent_space_tc_channel = selector.TangentSpaceGenerationMapChannel
			else
				if not table.find(mat_data.mesh_vertex_attributes, "binormal") or 
					not table.find(mat_data.mesh_vertex_attributes, "tangent") then
					return string.format("Mesh '%s' is missing binormals or tangents but is set to export tangent space", selector.name)
				end
			end
			mat_data.output_tangent_space = true
		end
		
		if selector.IsDecal then
			mat_data.decal_gen = {
				textureName = selector.DecalBaseTexture,
				texCoordChannel = selector.DecalBaseTextureChannel,
				alphaTestValue = selector.DecalAlphaTestValue,
				triplanarMapping = selector.DecalTriplanarMapping,
			}
		end
	end
	
	for _,compat_id in ipairs(selector.CompatibleMaterials) do
		local compat_mat = selector:GetMaterialPreset(compat_id)
		local compat_data, compat_err = GetMaterialDataForMesh(mesh_prototype.vertex_attributes, compat_mat, compressed_map_paths)
		if compat_err then
			return string.format("Compatibility material '%s' error: %s", compat_data.material_props.Name, compat_err)
		end

		local compat_vcu = GetVertexColorUsageFromProperties(compat_mat.material_props)
		vcu = MergeVertexColorUsages(vcu, compat_vcu)
		if not vcu then
			return string.format("Compatibility material '%s' has incompatible vertex color usages with requirements of selector '%s'", compat_data.material_props.Name, selector.name)
		end

		mat_data.required_tex_attr_labels = MergeVertexAttrLists(mat_data.required_tex_attr_labels, compat_data.required_tex_attr_labels)
		if not mat_data.required_tex_attr_labels then
			return string.format("Compatibility material '%s' has incompatible texture coordinate vertex attributes with requiremenets of selector '%s'", compat_data.material_props.Name, selector.name)
		end
	end

	SetVertexColorUsageToMaterial(mat_data.material_props, vcu)
	UpdateMaterialDataVertexColorUsage(mat_data)
	local err = UpdateMaterialDataTexAttrNames(mat_data)
	if err then 
		return err
	end

	if not mat_data.output_tangent_space and mat_data.material_props.Normal and #mat_data.material_props.Normal > 0 then
		if not table.find(mat_data.mesh_vertex_attributes, "normal") then
			return string.format("Mesh '%d' is missing normals but has material '%s' with a normal map", mesh_prototype.id, material.id)
		end
		local normalChannel = mat_data.material_props.NormalChannel
		if normalChannel < 0 or normalChannel >= #mat_data.tc_attr_names then
			return string.format("Mesh '%d' is missing required texture coordinate for normal map required by material '%s'", mesh_prototype.id, material.id)
		end
		local normalTcAttrName = mat_data.tc_attr_names[normalChannel + 1]
		assert(normalTcAttrName and #normalTcAttrName)
		if not table.find(mat_data.mesh_vertex_attributes, "binormal") or 
			not table.find(mat_data.mesh_vertex_attributes, "tangent") then
			mat_data.gen_tangent_space_tc_channel = normalChannel
		end
		mat_data.output_tangent_space = true
	end

	if not mat_data.decal_gen and IsDecalMaterial(mat_data.material_props) then
		mat_data.decal_gen = {
			textureName = mat_data.material_props.BaseColor,
			texCoordChannel = mat_data.material_props.BaseColorChannel,
			alphaTestValue = mat_data.material_props.AlphaTestValue,
			triplanarMapping = mat_data.material_props.TriplanarDecal,
		}
	end

	return false, { 
		node_id = scene_node.id, 
		material_name = GetAssetsRuntimePath(material:GetSaveIn(), material:GetMaterialResourcePath()),
		material_save_path = GetAssetsPath(material:GetSaveIn(), material:GetMaterialResourcePath()),
		material_save_in = material:GetSaveIn(),
		material_readonly = material:IsReadOnly(),
		vert_color_channels = mat_data.vert_color_channels, 
		tc_attr_names = mat_data.tc_attr_names, 
		gen_tangent_space_tc_channel = mat_data.gen_tangent_space_tc_channel,
		output_tangent_space = mat_data.output_tangent_space,
		decal_gen = mat_data.decal_gen,
		-- values not needed to be passed down to the engine
		compressed_map_paths = compressed_map_paths,
		material_props = mat_data.material_props,
	}
end

function SIE_ImportItem_Mesh:ResolveMeshesAndMaterials(importer, treat_warn_as_error)
	local node_list = ResolveSelectors(self, importer, function(selector, data)
		if not selector.ImportMesh then
			return false
		end
		local scene_node = data.scene_node
		local errlist = selector:CheckImportStatus(importer, self, scene_node)
		if errlist and errlist:FirstErr() then
			return errlist:FirstErr()
		end
		if errlist and errlist:FirstWarn() then
			if treat_warn_as_error then
				return errlist:FirstWarn()
			else
				importer:LogWarn(errlist:FirstWarn())
			end
		end
		local material = selector:GetMaterialPreset()
		if not material then
			return "Material not found"
		end
		importer:FileTouched(material:GetSavePath())

		-- Collect materials that this inherits from.
		local material_meta = getmetatable(material)
		local material_class = g_Classes[material.class]
		while material_meta ~= material_class do
			assert(material_meta:GetId() == material:GetProperty("__inherit_from"))
			importer:FileTouched(material_meta:GetSavePath())
			material_meta = getmetatable(material_meta)
		end

		local node_err, node_data = self:GetNodeImportData(importer, selector, data)
		if node_err then
			return node_err
		end
		
		local errors = {}
		if SIE_ResourceDestinationAvailable(node_data.material_save_in) then
			parallel_foreach(table.keys(node_data.compressed_map_paths), function(map_type)
				local material_map = material[map_type]
				if material_map == "" or importer.imported_maps[material_map] then
					return
				end
				importer:FileTouched(material_map)
				local err = material:ImportMap(material_map, importer)
				if err then
					-- Always try importing all material maps. Stopping on the first error will result in different errors in consecutive imports.
					table.insert(errors, string.format('Failed to import map "%s" with error "%s"', material_map, err))
					return
				end
				importer.imported_maps[material_map] = true
			end)
		end
		if #errors > 0 then
			-- Sort errors so that reported errors are not different due to parallel maps importing.
			table.sort(errors)
			return table.concat(errors, "\n")
		end
		return false, node_data
	end)
	
	if node_list.failed then
		local err = {}
		for _, selector in ipairs(node_list.failed) do
			local result = node_list.failed[selector]
			table.insert(err, string.format("%s: %s", selector.name, result))
		end
		return table.concat(err, "\n")
	end
	return false, node_list
end

function SIE_ImportItem_Mesh:ResolveSpots(importer)
	local time = 0
	local origin = self:FindOriginSelector()
	local origin_scene_node = origin:LocateSceneNode(importer)
	
	local spots = ResolveSelectors(self, importer, function(selector, data)
		local spot_name = selector.SpotName
		if spot_name ~= "" then
			local err, spot = selector:SpotData(importer, self, origin, data.scene_node)
			if err then
				return err
			end
			
			if selector.name ~= "" then
				local parsed_node_name = ParseNodeNameMetadata(selector.name)
				spot.sort_key = tonumber(parsed_node_name.index) or 0
			else
				spot.sort_key = table.find(selector:GetParentTable(), selector)
			end
			return false, spot
		end
	end)
	if spots.failed then
		local err = {}
		for _, selector in ipairs(spots.failed) do
			local result = spots.failed[selector]
			table.insert(err, string.format("%s: %s", selector.name, result))
		end
		return table.concat(err, "\n")
	end
	
	table.stable_sort(spots, function(lhs, rhs)
		if lhs.name ~= rhs.name then
			return lhs.name < rhs.name
		end
		if lhs.sort_key and rhs.sort_key then
			return lhs.sort_key < rhs.sort_key
		end
		return lhs.sort_key
	end)
	for _, spot in ipairs(spots) do
		spot.sort_key = nil
	end
	
	return false, spots
end

-- TODO: mask long name --> short name will come via Preset editor(which will include project specific renaming)
if FirstLoad then
	g_ColliderMasks = false
end

function GetColliderMasksItems()
	return table.keys(g_ColliderMasks, "sorted")
end

local s_MaskNamesRemap = {
	["cmPassability"] = "PassabilityMask",
	["cmTerrain"] = "TerrainMask",
	["cmVisibility"] = "VisibilityMask",
	["cmObstruction"] = "ObstructionMask",
}

function ColliderMasksRebuild(mask_remap)
	mask_remap = mask_remap or empty_table

	g_ColliderMasks = {}
	for const_name, value in pairs(const) do
		if string.match(const_name, "^cm") then
			local mask_string = CollisionMaskToString(value)
			local mask_letter = (#mask_string == 1) and mask_string
			if mask_letter then
				-- project specific remapping overrides general renaming
				local mask_value = mask_remap[const_name]
				if mask_value == false then
					g_ColliderMasks[const_name] = nil	-- false means hide it
				else
					local mask_name = mask_value or s_MaskNamesRemap[const_name] or string.sub(const_name, 3, -1)
					g_ColliderMasks[mask_name] = mask_letter
				end
			end
		end
	end
end

ColliderMasksRebuild()

function ConvertMaskStringToSet(letters, dictionary)
	local out_set = set()
	local inv_dictionary = table.invert(dictionary)
	local byte_idx = 0
	local err = false
	while byte_idx < #letters do
		local next_byte_idx = utf8.Advance(letters, byte_idx, 1)
		local letter = string.sub(letters, byte_idx, next_byte_idx - 1)

		local key = inv_dictionary[letter]
		if key then
			out_set[key] = true
		else
			err = "Key not found: " .. tostring(letter)
		end
		byte_idx = next_byte_idx
	end
	return err, out_set
end

function ConvertSetToMaskString(in_set, dictionary)
	local mask = ""
	local err 
	for key, letter in sorted_pairs(dictionary) do
		if in_set[key] then
			mask = mask .. letter
		end
	end

	return err, mask
end

----

function SIE_ImportItem_Mesh:ResolveColliders(importer, lod_data)
	local time = 0
	local origin = self:FindOriginSelector()
	local origin_scene_node = origin:LocateSceneNode(importer)
	
	local results = ResolveSelectors(self, importer, function(selector, data)
		local node = data.scene_node
		local collider_kind = selector.ColliderKind
		if collider_kind ~= "None" then
			local proto = table.find_value(node.prototypes, "type", "SceneProtoMesh")
			if proto then
				local _, colliderMaskString = ConvertSetToMaskString(selector.ColliderMask, g_ColliderMasks)
				return SceneDesc.ImportCollision(importer.scene.scene_userdata, node.id, proto.id, -1, origin_scene_node.id, time, -1, collider_kind, colliderMaskString)
			end
		end
	end)
	
	if results.failed then
		local err = {}
		for _, selector in ipairs(results.failed) do
			local result = results.failed[selector]
			table.insert(err, string.format("%s: %s", selector.name, result))
		end
		return table.concat(err, "\n")
	end
	
	return false, results
end

function SIE_ImportItem_Mesh:ResolveSurfaces(importer)
	local time = 0
	local origin = self:FindOriginSelector()
	local origin_scene_node = origin:LocateSceneNode(importer)
	local scene_userdata = importer.scene.scene_userdata
	
	local results = ResolveSelectors(self, importer, function(selector, data)
		local node = data.scene_node 
		local surface_type = selector.SurfaceType
		if surface_type then
			local surfaces = {}
			for _, proto in ipairs(node.prototypes) do
				if proto.type == "SceneProtoMesh" then
					local err, mesh_data = scene_userdata:GetMeshData(node.id, proto.id, -1, origin_scene_node.id, time, -1)
					if err then return err, mesh_data end
					
					if #mesh_data.indices % 3 ~= 0 then
						return "Non triangle list index buffers are not implemented."
					end
					if not mesh_data.pos then
						return "Vertex attribute 'pos' is mandatory for surfaces."
					end
					
					for triangle_base = 1, #mesh_data.indices, 3 do
						local surface = {
							type = const.SurfaceTypes[surface_type],
							points = {
								mesh_data.pos[mesh_data.indices[triangle_base + 0] + 1],
								mesh_data.pos[mesh_data.indices[triangle_base + 1] + 1],
								mesh_data.pos[mesh_data.indices[triangle_base + 2] + 1]
							}
						}
						if selector.TerrainType then
							surface.name = selector.TerrainType
						end
						surfaces[#surfaces + 1] = surface
					end
				end
			end
			return false, surfaces
		end
	end)
	if results.failed then
		return results.failed
	end
	
	local all_surfaces = {}
	for _, surfaces in ipairs(results) do
		table.iappend(all_surfaces, surfaces)
	end
	return false, all_surfaces
end

function SIE_ResourceDestinationAvailable(save_in)
	local mod, err = GetModFromSaveIn(save_in)
	if mod then
		return not mod:IsPacked()
	end
	if err == "not_found" then
		return false
	end

	if save_in == "Common" then
		local is_common_assets_available = ConvertToOSPath("CommonAssets/")
		return io.exists(is_common_assets_available) and Libs.DevToolsPrivate
	end

	-- Else: Base game or DLC
	local is_base_game_avaible = ConvertToOSPath("svnAssets/")
	return io.exists(is_base_game_avaible) and Libs.DevToolsPrivate
end

local function ExportMtlJsonResource(nodeData, importer)
	local matProps = nodeData.material_props
	if nodeData.material_readonly then
		importer:Log("Skipping material '%s' because it is read-only.", matProps.Name)
		return
	end

	if not SIE_ResourceDestinationAvailable(nodeData.material_save_in) then
		importer:Log("Skipping material '%s' because of special save_in.", matProps.Name)
		return
	end

	importer:Log("Exporting material '%s'", matProps.Name)
	local matsObj = TypeInfo.CreateValue("std::vector<MaterialDataPlain>")
	matsObj:resize(1)
	matsObj:set(1, matProps)
	local matFilename = nodeData.material_save_path
	local dir = SplitPath(matFilename)
	AsyncCreatePath(dir)
	local err = TypeInfo.JsonSave(matFilename, matsObj)
	if err then
		importer:Log("Error writing material '%s', Error\nDetails %s", matFilename, err)
		return err
	end
	importer:FileTouched(matFilename)
end

function SIE_ImportItem_Mesh:Import(importer)
	importer:Log("Importing entity '%s' mesh '%s'", self.Entity, self.Mesh)
	
	local entity = importer:LoadAndSyncEntityPersist(self.Entity)
	if not entity then
		importer:Log("Failed to load entity persist. Aborting.")
		return "Failed to load."
	end
	
	local meshFilename = string.format("%s_%s", self.Entity, self.Mesh)
	if self.Lod >= 1 then
		meshFilename = meshFilename .. "." .. self.Lod 
	end
	
	local skelPath = self:GetSkeletonPath()

	local err, node_list = self:ResolveMeshesAndMaterials(importer, not "warnings_as_errors")
	if err then
		importer:Log("Failed to resolve meshes and materials. Aborting.")
		return err
	end
	if #node_list == 0 then
		return "No meshes to import."
	end

	local processed_materials = {}
	for _,nodeData in ipairs(node_list) do
		local matProps = nodeData.material_props
		if not processed_materials[matProps.Name] then
			processed_materials[matProps.Name] = true
			local err = ExportMtlJsonResource(nodeData, importer)
			if err then
				return err
			end
		end
	end
	importer:Log("Export materials: OK!")

	if skelPath and skelPath ~= "" then
		local skinned = false
		for _, node_data in ipairs(node_list) do
			local node = importer.scene.nodeidx_to_node[node_data.node_id]
			skinned = skinned or node:IsSkinned()
		end
		if not skinned then
			importer:LogWarn("[Warning] Meshes not skinned. Exporting as static mesh.")
			skelPath = "" -- produce a static mesh
		end
	end
	importer:Log("Exporting %s node with origin %s", #node_list, node_list.origin_id)
	local dstFolder = GetAssetsPath(self:GetSaveIn())
	AsyncCreatePath(dstFolder .. "/Meshes/")

	local mod = GetModFromSaveIn(self.save_in)
	local resIdPrefx = ""
	if mod then -- Mods we read the same way we save
		resIdPrefx = dstFolder
	end
	local err, msg, lodMeshesData = SceneDesc.ExportMeshes(importer.scene.scene_userdata, node_list, node_list.origin_id, skelPath, 0, -1, dstFolder, meshFilename, self.OptimizeMesh, resIdPrefx)
	if err then
		importer:Log("SceneDesc ExportMeshes failed. Error\nDetails %s", msg)
		return err
	end
	
	ReloadEntityResources(msg)

	importer:FileTouched(msg)
	importer:Log("ExportMeshes: OK!")

	local mesh_descr = table.find_value(entity.meshDescriptions, "id", self.Mesh)
	if not mesh_descr then
		importer:Log("Cannot export to current mesh")
		return "err"
	end
	local lod = table.find_value(mesh_descr.lods, "idx", self.Lod)
	if not lod then
		importer:Log("Lod not found")
		return "err"
	end

	lod.meshes_data = lodMeshesData
	lod.mesh_src = nil
	lod.distance = self.LodDistance

	if self.Lod == 0 then
		local err, spots = self:ResolveSpots(importer)
		if err then
			importer:Log("Failed to resolve entity spots. Aborting.")
			return err
		end
		importer:Log("Found spots %s", #spots)
		
		local err, colliders = self:ResolveColliders(importer, lod)
		if err then
			importer:Log("Failed to resolve colliders. Aborting.")
			return err
		end
		importer:Log("Found colliders %s", #colliders)
		
		local err, surfaces = self:ResolveSurfaces(importer)
		if err then
			importer:Log("Failed to resolve entity surfaces. Aborting.")
			return err
		end
		importer:Log("Found surfaces %s", #surfaces)
	
		mesh_descr.attaches = table.icopy(spots)
		mesh_descr.colliders = table.icopy(colliders)
		mesh_descr.surfaces = table.icopy(surfaces)
	end

	importer:Log("EntityPersist links patched.")

	local err, msg = ExportEntity(entity, importer, {{name = self.Mesh, lod = self.Lod}}, {})
	if err then
		importer:Log("Writing entity failed: %s", msg)
		return err
	end

	importer:Log("Importing Mesh Done!")
end

function SIE_ImportItem_Mesh:GetPossibleEntityMeshes()
	local entity_spec = EntitySpecPresets[self.Entity]
	if not entity_spec then
		return {""}
	end

	local mesh_specs = entity_spec:GetSpecSubitems("MeshSpec", not "inherit")
	local list = {""}
	for mesh_name in sorted_pairs(mesh_specs) do
		table.insert(list, mesh_name)
	end
	return list
end

function SIE_ImportItem_Mesh:GetPossibleLods()
	local entity_spec = EntitySpecPresets[self.Entity]
	if not entity_spec then
		return {""}
	end

	local max_lod = 0
	local mesh_specs = entity_spec:GetSpecSubitems("MeshSpec", not "inherit")
	for _, spec in pairs(mesh_specs) do
		if self.Mesh == "" or spec.name == self.Mesh then
			max_lod = Max(max_lod, #spec.lod_limits)
		end
	end
	local items = {}
	for i = 0, max_lod - 1 do
		table.insert(items, {value = i, text = tostring(i)})
	end
	return items
end



local SkeletonHelp = [[
	<image CommonAssets/UI/PresetEditors/SceneImportBlenderHelp.png>
	Double click the scene nodes you want imported from the rightmost panel. Nodes will be automatically assigned roles based on naming convention and their contents:
	 - Ingame Mesh. Auto marked if it contains mesh. The skeleton will be created based on the bones used to rig the model

	 You can review and manually modify the roles in the middle panel. Import button is located on the main toolbar.
]]


DefineClass.SIE_ImportItem_Skeleton = {
	__parents = {"SIE_ImportItem"},
	properties = {
		{category = "Entity", id = "Mesh", editor = "text", default = "", read_only = function(o) return o.OwnedByArtSpec end},
		{category = "Debug", id = "SkeletonPath", editor = "text", default = "", read_only = true, buttons =  {{"Locate", "Ged_SIE_LocateFile_Prop"}} },
	},
	ContainerClass = "SIE_ImportItemSelector",

	FilePerGroup = "SIE_ImportItem",
	ImportOrderPriority = 0,
	
	Documentation = SkeletonHelp,
}

function SIE_ImportItem_Skeleton:GetEditorView()
	return string.format("%sSkeleton '%s'<hide>%s", self:EditorStyle(), self.Mesh, self.Entity)
end

function SIE_ImportItem_Skeleton:GetSkeletonPath()
	local meshFilename = string.format("%s_%s", self.Entity, self.Mesh)
	local path = GetAssetsPath(self:GetSaveIn(), "Skeletons/".. meshFilename ..".hgskel")
	return path, meshFilename
end

function SIE_ImportItem_Skeleton:GetId()
	return string.format("Skel %s_%s", self.Entity, self.Mesh)
end

function SIE_ImportItem_Skeleton:CheckImportStatus(importer)
	local err = SIE_ImportItem.CheckImportStatus(self, importer)
	if err then return err end
	
	if not importer then
		return
	end
	
	local node_list = self:ResolveSelectors(importer, not "warnings_as_errors")
	if node_list.failed and #node_list.failed > 0 then
		return string.format("Node %s: %s", node_list.failed[1].name, node_list.failed[node_list.failed[1]])
	end
	-- if #node_list == 0 or not table.find(node_list, "import_mesh", true) then
	-- 	return "No meshes marked for import"
	-- end
	if #node_list == 0 or not table.find(node_list, "bone", true) then
		return "No bones selected"
	end
	if not node_list.origin_id then
		return "No origin"
	end

	local bones = {}
	for _, node_info in ipairs(node_list) do
		if node_info.bone then 
			table.insert(bones, node_info.node)
		end
	end
	local root_bone, ref_counts = SIE_Node:CommonParent(bones)
	if not root_bone then
		return "No root bone selector. There should be only 1 top-level bone selector."
	end
	
	local err
	Traverse(root_bone, function(node)
		if ref_counts[node] and not table.find_value(bones, node) then
			err = string.format("Node '%s' is not marked as bone but it has children that are bones.", node.name)
		end
	end)
	if err then
		return err
	end
end

function SIE_ImportItem_Skeleton:Import(importer)
	importer:Log(string.format("Importing skeleton '%s' mesh '%s'", self.Entity, self.Mesh))

	local node_list = self:ResolveSelectors(importer, "warnings_as_errors")
	
	local node_indexes = {}
	local bones_ids = {}
	local influenced_meshes = {}
	for i, nnode in ipairs(node_list) do
		if nnode.import_mesh then
			table.insert(node_indexes, nnode.node_id)
		end
		if nnode.bone then
			table.insert(bones_ids, nnode.node_id)
			for _, meshproto in ipairs(importer.scene.nodeidx_to_node[nnode.node_id].used_as_bone_meshlist) do
				table.insert_unique(influenced_meshes, meshproto)
			end
		end
	end

	importer:Log("Resolved %s mesh nodes", #node_indexes)
	-- Discover any relevant mesh nodes, as they are used to "come up" with inv bind matrices in the skeleton.
	local mesh_discovery_enabled = true
	if mesh_discovery_enabled then
		local old_mesh_nodes_count = #node_indexes
		for _, influenced_mesh in ipairs(influenced_meshes) do
			local contains_all_bones = true
			for _, bone in ipairs(influenced_mesh:GetMeshReferencedBones()) do
				if not table.find(bones_ids, bone.id) then
					contains_all_bones = false
					break
				end
			end

			if contains_all_bones then
				local nodes = influenced_mesh:GetReferencedNodes()
				for _, node in ipairs(nodes) do
					table.insert_unique(node_indexes, node.id)
				end
			end
		end
		importer:Log("Discovered %s additional mesh nodes", #node_indexes - old_mesh_nodes_count)
	end

	importer:Log("Resolved %s bones", #bones_ids)

	local path = self:GetSkeletonPath()
	local dir = SplitPath(path)
	AsyncCreatePath(dir)
	local err, msg = SceneDesc.ExportSkeleton(importer.scene.scene_userdata, bones_ids, node_indexes, node_list.origin_id, 0, -1, path)
	if err then
		importer:Log("ExportSkeleton failed: %s %s", err, tostring(msg))
		return "err"
	end
	ReloadEntityResources(msg)

	importer:FileTouched(msg)

	importer:Log("ExportSkeleton OK!")
end


local MaskHelp = [[
The mask editor does not use .fbx files. Assign MaskWeights to each bone in the selector panel and use the Import button.
MaskWeight supports a 'Propagate' action that copies the weight to all child selectors.
]]

DefineClass.SIE_ImportItem_Mask = {
	__parents = {"SIE_ImportItem"},
	properties = {
		{category = "Entity", id = "Mask", editor = "text", default = "", read_only = function(o) return o.OwnedByArtSpec end},
		{category = "Entity", id = "Mesh", editor = "text", default = "", read_only = function(o) return o.OwnedByArtSpec end},
		{category = "Debug", id = "SkeletonPath", editor = "text", default = "", read_only = true, buttons =  {{"Locate", "Ged_SIE_LocateFile_Prop"}} },
	},
	ContainerClass = "SIE_ImportItemSelector",

	FilePerGroup = "SIE_ImportItem",
	ImportOrderPriority = 1,
	
	Documentation = MaskHelp,
	ScenePathRequired = false,
}


function SIE_ImportItem_Mask:GetEditorView()
	return string.format("%sMask '%s'<hide>%s", self:EditorStyle(), self.Mask, self.Entity)
end

function SIE_ImportItem_Mask:GetId()
	return string.format("Mask %s_%s", self.Entity, self.Mask)
end

function SIE_ImportItem_Mask:GetSkeletonSourceEntity()
	local entity_spec = EntitySpecPresets[self.Entity] or false
	if not entity_spec then
		return false
	end

	local maskName = self.Mask
	local spec, es = entity_spec:GetInheritedSpec(function(spec) return spec.class == "MaskSpec" and spec.name == maskName end)
	if spec then
		return es.id, spec.mesh, es
	end

	return false
end

function SIE_ImportItem_Mask:GetSkeletonPresetId()
	local ent, mesh = self:GetSkeletonSourceEntity()
	if not ent then return "" end
	local meshFilename = string.format("Skel %s_%s", ent, mesh)
	return meshFilename
end

function SIE_ImportItem_Mask:GetSkeletonPath()
	local ent, mesh, entity_spec = self:GetSkeletonSourceEntity()
	if not ent then return "" end
	local meshFilename = string.format("%s_%s", ent, mesh)
	return GetAssetsRuntimePath(entity_spec:GetSaveIn(), "Skeletons/" .. meshFilename .. ".hgskel", meshFilename)
end

function SIE_ImportItem_Mask:GetSkeletonResource()
	local skeletonPath = self:GetSkeletonPath()
	if skeletonPath and skeletonPath ~= "" then
		local skeletonID = ResourceManager.GetResourceID(skeletonPath)
		local skeleton = ResourceManager.GetResource(skeletonID)

		if skeleton:HasObject() and getmetatable(skeleton) then
			return skeleton
		end
	end
end

function SIE_ImportItem_Mask:CheckImportStatus(importer)
	
end

function SIE_ImportItem_Mask:Import(importer)
	importer:Log("Importing entity '%s' mask '%s'", self.Entity, self.Mask)
	
	local entity = importer:LoadAndSyncEntityPersist(self.Entity)
	if not entity then
		importer:Log("Failed to load entity persist. Aborting.")
		return "Failed to load."
	end

	local skeleton = self:GetSkeletonResource()
	if not skeleton then
		importer:Log("Failed to load skeleton. Aborting.")
		return "Failed to load."
	end

	local selectors = {}
	Traverse(self, function(selector)
		selectors[selector.name] = selector
	end)
	
	local weight_list = {}
	local bones = skeleton:AsAnyRef().bones()
	for _, bone in ipairs(bones) do
		local selector = selectors[bone.name]
		if not selector then
			importer:Log("No selector for bone %s", bone.name)
		end 
		table.insert(weight_list, {
			idBone = bone.name,
			weight = (selector and selector.MaskWeight or 1000) / 10 -- Those are persisted in 0-100 range in the EntityFile
		})
	end

	local mask = table.find_value(entity.animMasks, "id", self.Mask)
	if not mask then
		return "Failed to find mask in the entity"
	end
	
	mask.weights = weight_list

	local err, msg = ExportEntity(entity, importer, {}, {})
	if err then
		importer:Log("Writing entity failed: %s", msg)
		return err
	end

	importer:Log("Importing Mask Done!")
end


local function GenerateSkeletonPreview(anchor, gameSkeleton, importer)
	if not gameSkeleton then
		return "no skeleton"
	end
	local bones = gameSkeleton:AsAnyRef().bones()

	local new_selectors = {}
	if #bones == 0 then
		self:CleanupUnusedSelectors(Anim_IsSelectorUsed, anchor)
		return
	end

	local import_item = IsKindOf(anchor, "SIE_ImportItem") and anchor or GetParentTableOfKind(anchor, "SIE_ImportItem")
	local anchor_path = import_item == anchor and {} or anchor:GetPathSegments()
	local anchor_path_len = #anchor_path
	for bone_idx, bone in ipairs(bones) do
		while #anchor_path > anchor_path_len do
			anchor_path[#anchor_path] = nil
		end
		local bone_iter = bone
		while bone_iter do
			table.insert(anchor_path, anchor_path_len + 1, bone_iter.name)
			bone_iter = bones[bone_iter.parent_idx + 1]
		end
		importer:CreateSelectorsByNode(anchor_path, import_item, new_selectors)
	end
end

function SIE_ImportItem_Mask:GenerateSkeletonPreview()
	local importer = self:LocateImporter()
	local skeleton = self:GetSkeletonResource()
	GenerateSkeletonPreview(self, skeleton, importer)
end

function SIE_ImportItem_Mask:OnEditorSelect(selected, ged)
	if selected then
		self:GenerateSkeletonPreview()
	end
end

local AnimHelp = [[
	Double click the scene globals you want imported from the rightmost-bottom panel. List of nodes will be created in the middle panel with the following roles:
	 - Animated node. Anything in the skeleton that also contains animated tracks.
	 - Origin. Auto marked if named "Origin".
	 - Skeleton Anchor. Auto marked based on skeleton already in the game.
	 - SynthRootBone.

	 You can review and manually modify the roles in the middle panel and the animation properties. Import button is located on the main toolbar.
]]

DefineClass.SIE_ImportItem_Anim = {
	__parents = {"SIE_ImportItem"},
	properties = {
		{category = "Entity", id = "State", editor = "choice", default = "", items = function(o) return o:GetPossibleEntityStates() end, read_only = function(o) return o.OwnedByArtSpec end },
		{id = "AnimPrototype", editor = "combo", default = "", buttons = {{"Autofill", "RefetchAllDataFromAnimProto" }}, items = function(o) return o:GetPossibleAnimProtos() end, no_validate = true, },
		{id = "TimeRange", editor = "range", float = true, default = range(-1.0, -1.0), no_validate = true, no_edit = true,
			min = function(o) local proto = o:GetAnimPrototypeObj() return proto and proto.time_start or -100000 end,
			max = function(o) local proto = o:GetAnimPrototypeObj() return proto and proto.time_end or -100000 end, },
		{id = "TimeRangeFrames", editor = "range", default = range(-1, -1), },
		{id = "CompensateTranslation", editor = "choice", default = "", items = {"", "CME", "VDA"} },
		{id = "CompensateRotation", editor = "choice", default = "", items = {"", "CME" } },
		{id = "CompensateZ", editor = "bool", default = true, },
		{id = "SynthRootBone", editor = "choice", default = "", items = function(o) return o.GetUniqueSelectorItems end, no_validate = true, },
		{id = "SkeletonAnchor", editor = "choice", default = "", items = function(o) return o.GetUniqueSelectorItems end, no_validate = true,  },
		{id = "Looping", editor = "bool", default = false, },
		{id = "AnimationQuality", editor = "number", default = 5, slider = true, min = 1, max = 10, },

		{id = "SkeletonPresetId", category = "Debug", editor = "preset_id", default = "", read_only = true, preset_class = "SIE_ImportItem_Skeleton", preset_group = function(o) return o:GetSkeletonSourceEntity() end },
		{id = "MeshPresetId", category = "Debug", editor = "preset_id", default = "", read_only = true, preset_class = "SIE_ImportItem_Mesh", preset_group = function(o) return o:GetMeshSourceEntity() end },
		{id = "SkeletonPath", category = "Debug", editor = "text", default = "", read_only = true, buttons = {{"Locate", "Ged_SIE_LocateFile_Prop"}}, },
		{id = "AnimPath", category = "Debug", editor = "text", default = "", read_only = true, buttons = {{"Locate", "Ged_SIE_LocateFile_Prop"}}, },
		--{id = "MeshPath", category = "Debug", editor = "text", default = "", read_only = true, buttons = {{"Locate", "Ged_SIE_LocateFile_Prop"}}, },
	},
	ContainerClass = "SIE_ImportItemSelector",

	FilePerGroup = "SIE_ImportItem",
	ImportOrderPriority = 20,
	
	Documentation = AnimHelp,
}

local function Anim_IsSelectorUsed(selector)
	return (selector.SkeletonAnchor or selector.UseAsOrigin or selector.SynthRootBone) or not selector.ImportTrack
end

function SIE_ImportItem_Anim:CleanupForSave(injected_props)
	self:CleanupUnusedSelectors(Anim_IsSelectorUsed)
	return SIE_ImportItem.CleanupForSave(self, injected_props)
end

function SIE_ImportItem_Anim:GenerateSkeletonPreview(importer)
	local preview_enabled = false
	if not preview_enabled then
		return
	end
	local anchor = self:FindSelector("SkeletonAnchor")
	if not anchor then
		return
	end
	GenerateSkeletonPreview(GetParentTable(anchor), self:GetSkeletonResource(), importer)
	

	for _, selector in ipairs(new_selectors) do
		selector.ImportTrack = true
	end

	self:CleanupUnusedSelectors(function(sel) return Anim_IsSelectorUsed(sel) or sel.ImportTrack end, anchor)
end

function SIE_ImportItem_Anim:ShouldSave()
	return #self > 0 or self.AnimPrototype ~= ""
end

function SIE_ImportItem_Anim:GetEditorView()
	return string.format("%sAnim '%s' %s<hide>%s", self:EditorStyle(), self.State, self:EditorInfoString(), self.Entity)
end

function SIE_ImportItem_Anim:GetExportTimeRange(importer)
	local proto = self:GetAnimPrototypeObj(importer)
	if not proto then
		return false
	end

	local frameDeltaTime = proto.scene.scene_userdata:GetFrameDeltaTime()

	local time_start = self.TimeRangeFrames.from
	local time_end = self.TimeRangeFrames.to
	if time_start < 0 then
		time_start = proto.time_start
	else
		time_start = time_start * frameDeltaTime
	end

	if time_end < 0 then
		time_end = proto.time_end
	else
		time_end = time_end * frameDeltaTime
	end

	return time_start, time_end
end

function SIE_ImportItem_Anim:TrySelectSkeletonAnchor(importer)
	local proto = self:GetAnimPrototypeObj()
	if not proto then return end

	local skeleton = self:GetSkeletonResource()
	if skeleton then
		local bones = skeleton:AsAnyRef().bones()
		
		local ref_nodes = proto.AnimatedNodes or empty_table
		local root = table.find_value(bones, "parent_idx", -1)
		if root then
			local root_node = table.find_value(ref_nodes, "name", root.name)
			if root_node then
				local new_selectors = {}
				importer:CreateSelectorsByNode(root_node, self, new_selectors)

				local anchor_selector = root_node:LocateSelector(self)
				anchor_selector.SkeletonAnchor = true
				return
			end
		end
	end

	local nodes = proto.AnimatedNodes or empty_table
	local parent_node = SIE_Node:CommonParent(nodes)

	local last_selector = self
	for _, segment in ipairs(parent_node:GetPathInScene()) do
		local selector = table.find_value(last_selector, "name", segment)
		last_selector = selector
		if not last_selector then
			break
		end
	end
	if last_selector then
		last_selector.SkeletonAnchor = true
	end
	return true
end


function SIE_ImportItem_Anim:GetSynthRootBone()
	return self:FindSelectorId("SynthRootBone")
end

function SIE_ImportItem_Anim:SetSynthRootBone(selector_id)
	self:MarkSelector(selector_id, "SynthRootBone")
end

function SIE_ImportItem_Anim:GetSkeletonAnchor()
	return self:FindSelectorId("SkeletonAnchor")
end

function SIE_ImportItem_Anim:SetSkeletonAnchor(selector_id)
	self:MarkSelector(selector_id, "SkeletonAnchor")
end

function SIE_ImportItem_Anim:EditorInfoString()
	if self.AnimPrototype == "" then
		return ""
	end
	local timeRangeString = string.format("(%s-%s)", self.TimeRangeFrames.from, self.TimeRangeFrames.to)
	if self.TimeRangeFrames.from < 0 or self.TimeRangeFrames.to < 0 then
		timeRangeString = ""
	end
	return string.format(" <= %s%s", self.AnimPrototype, timeRangeString)
end

function SIE_ImportItem_Anim:GetId()
	return string.format("Anim %s_%s", self.Entity, self.State)
end

function SIE_ImportItem_Anim:GetPossibleAnimProtos()
	local importer = self:LocateImporter()
	if not importer then
		return {""}
	end

	local list = {}
	for _, proto in ipairs(importer.scene.globals) do
		if proto.type == "SceneProtoAnimation" then 
			table.insert(list, proto.name)
		end
	end
	return list
end

function SIE_ImportItem_Anim:GetMeshName()
	local entity_spec = EntitySpecPresets[self.Entity]
	if not entity_spec then return "" end

	local states = entity_spec:GetSpecSubitems("StateSpec", not "inherit")
	local state = states[self.State]
	if not state then
		return ""
	end

	local mesh_name = state.mesh
	local meshes = entity_spec:GetSpecSubitems("MeshSpec", not "inherit")
	local mesh = meshes[mesh_name]
	if not mesh then
		return ""
	end

	return mesh.name
end

function SIE_ImportItem_Anim:GetSkeletonSourceEntity()
	local entity_spec = EntitySpecPresets[self.Entity] or false
	if not entity_spec then
		return false
	end

	local meshName = self:GetMeshName()
	local spec, es = entity_spec:GetInheritedSpec(function(spec) return spec.class == "MeshSpec" and spec.name == meshName end)
	if spec and spec.animated then
		return es.id, spec.name, es
	end

	return false
end

function SIE_ImportItem_Anim:GetMeshSourceEntity()
	local entity_spec = EntitySpecPresets[self.Entity] or false
	if not entity_spec then
		return false
	end

	local meshName = self:GetMeshName()
	local spec, es = entity_spec:GetInheritedSpec(function(spec) return spec.class == "MeshSpec" and spec.name == meshName end)
	if spec and spec.animated then
		return es.id, spec.name
	end

	return false
end

function SIE_ImportItem_Anim:GetSkeletonPresetId()
	local ent, mesh = self:GetSkeletonSourceEntity()
	if not ent then return "" end
	local meshFilename = string.format("Skel %s_%s", ent, mesh)
	return meshFilename
end

function SIE_ImportItem_Anim:GetMeshPresetId()
	local ent, mesh = self:GetMeshSourceEntity()
	if not ent then return "" end
	local meshFilename = string.format("Mesh %s_%s.0", ent, mesh)
	return meshFilename
end

function SIE_ImportItem_Anim:GetSkeletonPath()
	local ent, mesh, entity_spec = self:GetSkeletonSourceEntity()
	if not ent then return "" end
	local meshFilename = string.format("%s_%s", ent, mesh)
	return GetAssetsRuntimePath(entity_spec:GetSaveIn(), "Skeletons/" .. meshFilename .. ".hgskel", meshFilename)
end

function SIE_ImportItem_Anim:GetSkeletonResource()
	local skeletonPath = self:GetSkeletonPath()
	if skeletonPath and skeletonPath ~= "" then
		local skeletonID = ResourceManager.GetResourceID(skeletonPath)
		local skeleton = ResourceManager.GetResource(skeletonID)

		if skeleton:HasObject() and getmetatable(skeleton) then
			return skeleton
		end
	end
end

function SIE_ImportItem_Anim:OnEditorSelect(selected)
	if selected then
		local importer = self:LocateImporter()
		self:GenerateSkeletonPreview(importer)
	end
end

function SIE_ImportItem_Anim:RefetchAllDataFromAnimProto()
	local importer = self:LocateImporter()
	local proto = self:GetAnimPrototypeObj(importer)
	if not proto then
		return
	end

	self:TrySelectSkeletonAnchor(importer)
	
	local skinned_mesh_nodes = proto:Anim_GetSkinnedMeshNodes()
	local origin_guess_selectors = {}
	for node in pairs(skinned_mesh_nodes) do
		importer:CreateSelectorsByNode(node, self, origin_guess_selectors)
	end
	self:TrySelectOrigin(false)
	self:CleanupUnusedSelectors(function(selector)
		return selector.UseAsOrigin or not origin_guess_selectors[selector]
	end)

	self:GenerateSkeletonPreview(importer)
	local frameTimeDelta = importer.scene.scene_userdata:GetFrameDeltaTime()
	self.TimeRangeFrames = range(math.tointeger(proto.time_start / frameTimeDelta + 0.5) , math.tointeger(proto.time_end / frameTimeDelta + 0.5))

	ObjModified(self)
	ObjModified(Presets.SIE_ImportItem)
end

function SIE_ImportItem_Anim:GetMeshPath()
	local entity_spec = EntitySpecPresets[self.Entity]
	if not entity_spec then return "" end
	local meshName = self:GetMeshName()
	local spec, es = entity_spec:GetInheritedSpec(function(spec) return spec.class == "MeshSpec" and spec.name == meshName end)
	if not spec then
		return false
	end

	local meshFilename = string.format("%s_%s", es.id, meshName)
	local meshPath = GetAssetsPath(self:GetSaveIn(), "Meshes/".. meshFilename ..".hgrm")
	return meshPath, meshFilename
end

function SIE_ImportItem_Anim:GetPossibleEntityStates()
	local entity_spec = EntitySpecPresets[self.Entity]
	if not entity_spec then
		return {""}
	end

	local state_specs = entity_spec:GetSpecSubitems("StateSpec", not "inherit")
	local list = {""}
	for state_name in sorted_pairs(state_specs) do
		table.insert(list, state_name)
	end
	return list
end

function SIE_ImportItem_Anim:GetAnimPrototypeObj(importer)
	importer = importer or self:LocateImporter()
	for _, prototype in ipairs(importer and importer.scene.globals) do
		if prototype.name == self.AnimPrototype and prototype.type == "SceneProtoAnimation" then
			return prototype
		end
	end
end

function SIE_ImportItem_Anim:CheckImportStatus(importer)
	local err = SIE_ImportItem.CheckImportStatus(self, importer)
	if err then return err end
	
	local prototype = self:GetAnimPrototypeObj(importer)
	if not prototype then
		return string.format("Animation '%s' not found in scene", self.AnimPrototype)
	end

	local export_time_start, export_time_end = self:GetExportTimeRange(importer)
	if export_time_start < prototype.time_start then
		return string.format("TimeRange 'from' out of bounds (%s, %s)", prototype.time_start, prototype.time_end)
	end
	
	if export_time_end > prototype.time_end then
		return string.format("TimeRange 'to' out of bounds (%s, %s)", prototype.time_start, prototype.time_end)
	end
	
	local skeletonAnchor = self:FindSelector("SkeletonAnchor")
	if not skeletonAnchor then
		return "Anchor not found"
	else
		local anchorNode = skeletonAnchor:LocateSceneNode(importer)
		if anchorNode then 
			local err, details = importer.scene.scene_userdata:CheckSkeletonCompat(prototype.id, self:GetSkeletonPath(), anchorNode.id)
			if err then
				return string.format("%s%s", err, details)
			end
		end
	end

	local node_list = self:ResolveSelectors(importer, not "warnings_as_errors")
	if node_list.failed and #node_list.failed > 0 then
		return string.format("Node %s: %s", node_list.failed[1].name, node_list.failed[node_list.failed[1]])
	end
	if not node_list.origin_id then
		return "No Origin selected or node not found."
	end
	return false
end

function SIE_ImportItem_Anim:GetAnimPath()
	local animFilename = string.format("%s_%s", self.Entity, self.State)
	return GetAssetsPath(self:GetSaveIn(), "Animations/".. animFilename ..".hgacl"), animFilename
end

function SIE_ImportItem_Anim:Import(importer)
	importer:Log("Importing animation for entity '%s' state '%s'", self.Entity, self.State)

	local node_list = self:ResolveSelectors(importer, "warnings_as_errors")
	local skeletonAnchor = self:FindSelector("SkeletonAnchor")
	if not skeletonAnchor then
		importer:Log("Could not find skeleton anchor")
		return "err"
	end
	local synthRootBone = self:FindSelector("SynthRootBone")
	if not synthRootBone then
		synthRootBone = skeletonAnchor
		if not synthRootBone then
			synthRootBone = node_list.origin[1]
			if not synthRootBone then
				importer:Log("Could not find synthRootBone")
				return "err"
			end
		end
	end
	if synthRootBone then
		importer:Log("Using %s as SRB", synthRootBone.name)
	end
	local entity_spec = EntitySpecPresets[self.Entity] or false
	if not entity_spec then 
		importer:Log("Entity not found in art spec %s", self.Entity)
		return "err"
	end
	local states = entity_spec:GetSpecSubitems("StateSpec", not "inherit")
	local state = states[self.State]
	if not state then
		importer:Log("State not found %s", self.State)
		return "err"
	end

	local mesh_name = state.mesh
	local meshes = entity_spec:GetSpecSubitems("MeshSpec", not "inherit")
	local mesh = meshes[mesh_name]
	if not mesh then
		importer:Log("Mesh name could not be verified in ArtSpec. It is requires so we can locate the skeleton %s", mesh_name)
		return "err"
	end

	local animProto = self:GetAnimPrototypeObj(importer)
	if not animProto then
		importer:Log("Anim prototype not found %s", self.AnimPrototype)
		return "err"
	end

	local skelPath = self:GetSkeletonPath()
	if not skelPath or skelPath == "" then
		importer:Log("Invalid skeleton path")
		return "err"
	end
	local animPath, animFilename = self:GetAnimPath()
	local dir = SplitPath(animPath)
	AsyncCreatePath(dir)

	local time_range_start, time_range_end = self:GetExportTimeRange(importer)
	local err, msg = SceneDesc.ExportAnimation(importer.scene.scene_userdata, animProto.id, node_list.origin_id,
		time_range_start,  time_range_end, 0,
		self.CompensateTranslation, self.CompensateRotation ~= "", synthRootBone:LocateSceneNode(importer).id,
		skelPath, skeletonAnchor:LocateSceneNode(importer).id, self.AnimationQuality, animPath, self.CompensateZ)
	if err then
		importer:Log("Failed to export animation. %s %s", err, msg)
		return err
	end
	
	ReloadEntityResources(msg)

	importer:FileTouched(msg)

	local entity = importer:LoadAndSyncEntityPersist(self.Entity)
	local entstate = table.find_value(entity.states, "name", self.State)
	entstate.anim = GetAssetsRuntimePath(self:GetSaveIn(), "Animations/" .. animFilename .. ".hgacl")
	entstate.looping = self.Looping
	entstate.compensate = self.CompensateTranslation
	
	local err, msg = ExportEntity(entity, importer, {{name = mesh_name, lod = 0}}, {self.State})
	if err then
		importer:Log("Writing entity failed: %s %s", err, tostring(msg))
		return "err"
	end
	importer:FileTouched(msg)

	importer:Log("Animation import: OK!")
end


local roles = {
	{flag = "Mesh", name = "ImportMesh",  enabled = function(v, imitem) return v end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Mesh", "SIE_ImportItem_Skeleton") then
			return "Supported in Mesh import items (to import in the game) or Skeleton import items (to find used bones via the skin)"
		end
	end},
	{flag = "In-game Bone", name = "ImportTrack",  enabled = function(v, imitem) return v end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Anim") then
			return "Supported in Anim import items only."
		end
	end},
	{flag = "Origin", name = "UseAsOrigin", enabled = function(v) return v end, unsupported = function(v, imitem)
		return false
	end},
	{flag = "Static Spot", name = "SpotName", enabled = function(v, selector) return v ~= "" and not selector.SpotBoneAttached end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Mesh") then
			return "Supported in Mesh import items only."
		end
	end},
	{flag = "Animated Spot", name = "SpotName", enabled = function(v, selector) return v ~= "" and selector.SpotBoneAttached end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Mesh") then
			return "Supported in Mesh import items only."
		end
	end},
	{flag = "Collider", name = "ColliderKind", enabled = function(v) return v ~= "None" end,
		unsupported = function(v, imitem)
			if not IsKindOfClasses(imitem, "SIE_ImportItem_Mesh") then
				return "Supported in Mesh import items only."
			end
		end,
		GetFlagString = function(v, selector) return "Collider " .. v end,
	},
	{flag = "Surface", name = "SurfaceType", enabled = function(v) return v end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Mesh") then
			return "Supported in Mesh import items only."
		end
	end},
	{flag = "SA", name = "SkeletonAnchor", enabled = function(v) return v end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Anim") then
			return "Supported in Anim Import Items only."
		end
	end},
	{flag = "SRB", name = "SynthRootBone", enabled = function(v) return v end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Anim") then
			return "Supported in Anim Import Items only."
		end
	end},
	{flag = "Bone", name = "Bone", enabled = function(v) return v end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Skeleton") then
			return "Supported in Skeleton Import Items only."
		end
	end},
	{flag = "Virtual", name = "VirtualNode", enabled = function(v) return v end, unsupported = function(v, imitem)
		if not IsKindOfClasses(imitem, "SIE_ImportItem_Skeleton", "SIE_ImportItem_Anim") then
			return "Supported in Mesh Import Items only."
		end
	end},
}
local function RoleUnSupported(role)
	return function(selector, prop_meta)
		local import_item = selector:LocateImportItem()
		if import_item then
			for _, role_obj in ipairs(roles) do
				if role_obj.name == role then
					local unsupported = role_obj.unsupported(selector, import_item)
					return unsupported
				end
			end
		end
		return false
	end
end
local function ExportOptionsActive(o)
	return o.ExportFromMaterial
end
local function TexAttrNames(o)
	local names = {}
	local scene_node = o:LocateSceneNode()
	if scene_node then
		local mesh = table.find_value(scene_node.prototypes, "type", "SceneProtoMesh")
		if mesh then
			for _, vf_attr in ipairs(mesh.vertex_attributes) do
				if SceneDesc.IsTexCoordVertexAttrName(vf_attr) then
					names[#names+1] = vf_attr
				end
			end
		end
	end
	return names
end
DefineClass.SIE_ImportItemSelector = {
	__parents = {"PropertyObject", "InitDone", "Container", "SIE_PropertyLink"},
	properties = {
		{ category = "Selector", id = "name", editor = "combo", default = "", items = function(o) return o:SuggestPaths()  end },
		{ category = "Transform", id = "Pos", editor = "point", scale = guim, default = point(0, 0, 0), no_edit = function(o) return o:FixedTransformReason() end,},
		{ category = "Transform", id = "Axis", editor = "point", scale = 4096, default = point(0, 0, 4096), no_edit = function(o) return o:FixedTransformReason() end,},
		{ category = "Transform", id = "Angle", editor = "number", scale = 60, default = 0, no_edit = function(o) return o:FixedTransformReason() end,},
		{ category = "Transform", id = "Scale", editor = "number", scale = 1000, default = 1000, no_edit = function(o) return o:FixedTransformReason() end,},

		{ category = "Selector", id = "Enabled", editor = "bool", default = true,},
		{ category = "Selector", id = "ImportStatus", editor = "string_list", default = "", dont_save = true, read_only = true, no_validate = true,  },
		
		{ category = "Mesh", id = "ImportMesh", editor = "bool", default = false, read_only = RoleUnSupported("ImportMesh"), help = RoleUnSupported("ImportMesh"), },
		{ category = "Animation", id = "ImportTrack", editor = "bool", default = false, read_only = RoleUnSupported("ImportTrack"), help = RoleUnSupported("ImportTrack"), },

		{ category = "Mask", id = "MaskWeight", editor = "number", slider = true, scale = 1000, default = 1000, min = 0, max = 1000,
		no_edit = function(self) return not GetParentTableOfKind(self, "SIE_ImportItem_Mask") end, buttons = {{"Propagate", "MaskWeightPropagate" }} },

		{ category = "Origin", id = "UseAsOrigin", editor = "bool", default = false, read_only = RoleUnSupported("UseAsOrigin"), help = RoleUnSupported("UseAsOrigin") },
		{ category = "Spot", id = "SpotName", editor = "text", default = "", read_only = RoleUnSupported("SpotName"), help = RoleUnSupported("SpotName")},
		{ category = "Spot", id = "SpotBoneAttached", editor = "bool", read_only = function(o) return o.SpotName == "" end, default = false, },
		{ category = "Spot", id = "SpotAnnotation", editor = "text", default = "", read_only = function(o) return o.SpotName == "" end, },
		{ category = "Spot", id = "SpotChain", editor = "number", default = 0, read_only = function(o) return o.SpotName == "" end, help = "Setting this via multi selection will auto assign SpotWaypoints", },
		{ category = "Spot", id = "SpotWaypoint", editor = "number", default = 0, read_only = function(o) return o.SpotName == "" end, },
		{ category = "Spot", id = "SpotAnnotationPreview", editor = "text", default = "", read_only = true, },

		{ category = "Collider", id = "ColliderKind", editor = "choice", items = colliderKindItems, default = "None", read_only = RoleUnSupported("ColliderKind"), help = "This property has name based autofill, read mesh ImportItem's help for more info." },
		{ category = "Collider", id = "ColliderMask", editor = "set", items = GetColliderMasksItems, default = set(), read_only = function(o) return o.ColliderKind == "None" end },
		
		{ category = "Surface", id = "SurfaceType", editor = "choice", items = table.keys(const.SurfaceTypes), default = false, read_only = RoleUnSupported("SurfaceType"), help = RoleUnSupported("SurfaceType") },
		{ category = "Surface", id = "TerrainType", editor = "preset_id", default = false, preset_class = "TerrainObj", no_edit = function(self) return self.SurfaceType ~= "terrain" end },
		
		{ category = "Material", id = "Material", editor = "preset_id", default = "", preset_class = "GFXMaterial", no_edit = function(self) return not self.ImportMesh end },
		{ category = "Material", id = "CompatibleMaterials", editor = "preset_id_list", default = {}, preset_class = "GFXMaterial", no_edit = function(self) return not self.ImportMesh end },

		{ category = "Export", id = "ExportFromMaterial", editor = "bool", default = true },
		{ category = "Export", id = "TangentSpace", editor = "bool", default = false, no_edit = ExportOptionsActive },
		{ category = "Export", id = "TangentSpaceGenerationMapChannel", editor = "number", default = -1, no_edit = ExportOptionsActive },
		{ category = "Export", id = "VertexColorUsages", editor = "string_list", items = TypeInfo.GetByName("EVertexColorUsage"):GetEnumNames(), default = false, no_edit = ExportOptionsActive },		
		{ category = "Export", id = "TexCoordAttributes", editor = "string_list", items = TexAttrNames, default = {}, no_edit = ExportOptionsActive },		

		{ category = "Export Decal", id = "IsDecal", editor = "bool", default = false, no_edit = ExportOptionsActive },
		{ category = "Export Decal", id = "DecalBaseTexture", editor = "browse", default = "", image_preview_size = 1, filter = "Image files|*.png;*.jpg;*.tga;*.dds", folder = { "svnAssets/", "CommonAssets/" }, no_edit = ExportOptionsActive, read_only = function(o) return not o.IsDecal end },
		{ category = "Export Decal", id = "DecalBaseTextureChannel", editor = "number", default = 0, no_edit = ExportOptionsActive, read_only = function(o) return not o.IsDecal end },
		{ category = "Export Decal", id = "DecalAlphaTestValue", editor = "number", min = 0, max = 255, default = 0, no_edit = ExportOptionsActive, read_only = function(o) return not o.IsDecal end },	
		{ category = "Export Decal", id = "DecalTriplanarMapping", editor = "bool", default = false, no_edit = ExportOptionsActive, read_only = function(o) return not o.IsDecal end },	
		
		{ category = "Animation", id = "SkeletonAnchor", editor = "bool", default = false, read_only = RoleUnSupported("SkeletonAnchor"), help = RoleUnSupported("SkeletonAnchor"), },
		{ category = "Animation", id = "SynthRootBone", editor = "bool", default = false, read_only = RoleUnSupported("SynthRootBone"), help = RoleUnSupported("SynthRootBone"), },
		
		{ category = "Skeleton", id = "Bone", editor = "bool", default = false, read_only = RoleUnSupported("Bone"), help = RoleUnSupported("Bone"), },
		

		{ category = "Current Scene Node", id = "PrototypesPreview", no_validate = true, editor = "string_list", read_only = true, dont_save = true, default = false, per_item_buttons = {{name = "Select", icon = "CommonAssets/UI/Ged/explorer.tga", func = "SelectPrototype", read_only = false, }} }
	},
	ContainerClass = "SIE_ImportItemSelector",
	deleted = false,
}

function SIE_ImportItemSelector:IntermediateData(importer, import_item, parent_intermediate_data)
	if not importer then
		importer, import_item = self:LocateImporter(importer)
	end
	if not parent_intermediate_data then
		local parent = self:GetParentTable()
		if parent then
			if parent == import_item then
				parent_intermediate_data = {
					scene_node = importer.scene.nodes,
					selector = import_item,
				}
			else
				local err, parent_intermediate_data = parent:IntermediateData(importer, false)
				if err then
					return err
				end
			end
		end
	end

	local parent_scene_node = parent_intermediate_data.scene_node
	local parent_scene_node_children = parent_scene_node.children_nodes or parent_scene_node
	local scene_node = table.find_value(parent_scene_node_children, "name", self.name)

	if self.name ~= "" and not scene_node then
		return "Scene node not found."
	end
	return false, {
		scene_node = scene_node,
		selector = self,
	}
end

function SIE_ImportItemSelector:Clone(...)
	local clone = PropertyObject.Clone(self, ...)
	for k, v in ipairs(self) do
		clone[k] = v:Clone()
	end
	return clone
end

function SIE_ImportItemSelector:GedTreeSelectionPath(children, get_children)
	local selection_path = {}
	for _, segment in ipairs(self:GetPathSegments()) do
		local child_index = table.find(children, "name", segment)
		if child_index then
			table.insert(selection_path, child_index)
			children = get_children(children[child_index])
		else
			return
		end
	end
	return selection_path
end

function SIE_ImportItemSelector:OnDoubleClick()
	local importer, ged = self:LocateImporter()
	local selection_path = self:GedTreeSelectionPath(importer.scene.nodes, function(node) return node.children_nodes end)
	if selection_path then
		ged:SetSelection("SceneDescNodes", selection_path, nil, not "notify")
	end
end

function SIE_ImportItemSelector:FixedTransformReason()
	if self.name ~= "" then
		return "Fetched from SceneNode"
	end
	return false
end

function SIE_ImportItemSelector:GetLocalTransform(importer, scene_node)
	if self.name ~= "" then
		if not scene_node then
			scene_node = self:LocateSceneNode(importer)
		end
		return scene_node:GetLocalTransform().Mat
	end

	local m = mat4f()
	local rot = quatf(self.Angle / 60.0 * const.pi_over_180, PointToVec(self.Axis, 4096))
	m:set_transform(PointToVec(point(self.Scale, self.Scale, self.Scale), 1000), mat3f(rot), PointToVec(self.Pos, guim))
	return m
end

function SIE_ImportItemSelector:GetGlobalTransform(importer, scene_node)
	if self.name ~= "" then
		if not scene_node then
			scene_node = self:LocateSceneNode(importer)
		end
		return scene_node:GetGlobalTransform().Mat
	end

	local localTransform = self:GetLocalTransform(importer, scene_node)
	local parent = self:GetParentTableOfKind("SIE_ImportItemSelector")
	if parent then
		local parentGlobal = parent:GetGlobalTransform(importer, scene_node and scene_node.parent)
		return localTransform * parentGlobal
	else
		return localTransform
	end
end

function SIE_ImportItemSelector:GetParentTableOfKind(class)
	return GetParentTableOfKind(self, class)
end

function SIE_ImportItemSelector:GetParentTable()
	return GetParentTable(self)
end

function SIE_ImportItemSelector:GetSpotTransform(importer, import_item, origin, scene_node)
	local nodeToGlobal = self:GetGlobalTransform(importer, scene_node)
	local globalToOrigin = GetRelativeTransform(origin:GetGlobalTransform(importer))

	local nodeToOrigin = nodeToGlobal * globalToOrigin
	if self.SpotBoneAttached then
		local parentSelector = self:GetParentTable()
		if parentSelector then
			local boneToGlobal = parentSelector:GetGlobalTransform(importer)
			local globalToBone = boneToGlobal:inverse()
			nodeToOrigin = nodeToGlobal * globalToBone
		end
	end

	local nodeToOriginDet = nodeToOrigin:determinant()
	if nodeToOriginDet < SIE_fPrecisionError then
		return "Spot is not representable without mirror. Mirror for spots is not supported."
	end

	local spotNodeToEntity = nodeToOrigin -- SceneDesc.GetConvertedLocalTransform(s, nodeToOrigin)
	return false, spotNodeToEntity
end

function SIE_ImportItemSelector:SpotData(importer, import_item, origin, scene_node)
	local err, spotNodeToEntity = self:GetSpotTransform(importer, import_item, origin, scene_node)
	if err then
		return err
	end

	local origin_scene_node = origin:LocateSceneNode(importer)
	if scene_node then
		local err, oldSpotNodeToEntity = SceneGetSpotData(importer.scene.scene_userdata, self.SpotBoneAttached, scene_node.id, origin_scene_node.id, importer)

		if not err then -- To test if we came up with the same results as the last known working code. Remove after some time
			for i = 1, 4 do
				local currentV = spotNodeToEntity:row(i)
				local oldV = oldSpotNodeToEntity:row(i)
				if not currentV:equal(oldV, 0.01) then
					assert(false, "Spot check failed.")
				end
			end
		end
	end

	local nodeScale, nodeRotQuat, nodeTrans, nodeSkew, perspective = spotNodeToEntity:glm_rv_decompose()
	if nodeSkew:length() > 0.1 then
		importer:LogWarn("Spot with skew detected. Skew is not supported for spots and will be ignored. ID: %s %s", scene_node.id, nodeSkew)
	end
	if abs(nodeScale:y() - nodeScale:z()) > 0.1 or abs(nodeScale:x() - nodeScale:z()) > 0.1 then
		importer:LogWarn("Spot with different scales detected. Only Z scale will be used. ID: %s %s", scene_node.id, nodeScale)
	end
	nodeRotQuat = nodeRotQuat:normalize()

	local spot = {
		name = self.SpotName,
		annotation = self:GetSpotAnnotationPreview(),
		--bone = false,
		spotPos = nodeTrans * 100, -- Meters to CM
		spotRotAxis= nodeRotQuat:axis():normalize(),
		spotRotAngle = nodeRotQuat:angle() / const.pi_over_180,
		spotScale = math.floor(nodeScale:z() * 100.0 + 0.5),
	}

	if self.SpotBoneAttached then
		spot.bone = self:GetParentTable().name
	end

	return false, spot
end


function SIE_ImportItemSelector:SelectPrototype(root, prop_id, ged, param, idx)
	local importer = self:LocateImporter(ged)
	local node = self:LocateSceneNode(importer)
	local prototype = node.prototypes[idx]
	local global_idx = table.find(importer.scene.globals, prototype)
	ged:SetSelection("SceneDescGlobals", global_idx, nil, not "notify")
end

function SIE_ImportItemSelector:GetEditorView()
	local name = self.name
	if name == "" then
		name = self.SpotName
	end
	return string.format("%s%s%s", self:EditorStyle(), name, self:EditorRoles())
end

function SIE_ImportItemSelector:MaskWeightPropagate()
	local weight = self.MaskWeight
	Traverse(self, function(selector)
		selector.MaskWeight = weight
	end)
end 

function SIE_ImportItemSelector:GetSpotAnnotationPreview()
	local annotation = self.SpotAnnotation
	if self.SpotWaypoint ~= 0 or self.SpotChain ~= 0 then
		if annotation ~= "" then
			annotation = annotation .. ","
		end
		annotation = annotation .. string.format("chain=%s,waypoint=%s", self.SpotChain, self.SpotWaypoint)
	end
	return annotation
end

function SIE_ImportItemSelector:GetVirtualNode()
	return self.name == ""
end

function SIE_ImportItemSelector:EditorRoles()
	local active_roles = {}
	for _, role in ipairs(roles) do
		local value = self:GetProperty(role.name)
		if role.enabled(value, self) then
			table.insert(active_roles, role.GetFlagString and role.GetFlagString(value, self) or role.flag)
		end
	end

	if self.MaskWeight ~= 1000 then
		table.insert(active_roles, tostring(self.MaskWeight / 1000.0))
	end

	return string.format("   <color 160 160 160>%s", table.concat(active_roles, ", "))
end

function SIE_ImportItemSelector:GetPrototypesPreview()
	local node = self:LocateSceneNode()
	if not node then return {} end
	return table.map(node.prototypes, function(p) return _InternalTranslate(p.EditorView, p, false) end)
end

function SIE_ImportItemSelector:GetMaterial()
	if not self.ImportMesh then
		return ""
	elseif self.Material ~= "" then
		return self.Material
	else
		return "Default"
	end
end

function SIE_ImportItemSelector:GetMaterialPreset(preset_id)
	return (GFXMaterials or empty_table)[preset_id or self:GetMaterial()]
end

function SIE_ImportItemSelector:ClearPropOfOtherSelectors(prop_id)
	local import_item = self:LocateImportItem()
	local current_value = self:GetProperty(prop_id)
	Traverse(import_item, function(selector)
		if selector == self or selector == import_item then
			return
		end
		if selector:GetProperty(prop_id) then
			selector:SetProperty(prop_id, false)
		end
	end)
	assert(self:GetProperty(prop_id) == current_value)
end

function SIE_ImportItemSelector:OnEditorSetProperty(prop_id, old_value, ged, multi)
	if prop_id == "UseAsOrigin" or prop_id == "SynthRootBone" or prop_id == "SkeletonAnchor" then
		if self:GetProperty(prop_id) then
			self:ClearPropOfOtherSelectors(prop_id)
		end
	elseif prop_id == "SpotChain" then
		if multi then
			local adapter = ged:ResolveObj("SelectedObject")
			assert(IsKindOf(adapter, "GedMultiSelectAdapter"))
			local objs = adapter.__objects
			if self ~= objs[1] then
				return false
			end
			local counter = 1
			for _, obj in ipairs(objs) do
				if IsKindOf(obj, "SIE_ImportItemSelector") then
					obj.SpotWaypoint = counter
					counter = counter + 1
				end
			end
		end
	end
end

function SIE_ImportItemSelector:LocateImporter(ged)
	local import_item = self:LocateImportItem()
	if not import_item then
		return
	end
	local importer, ged = import_item:LocateImporter(ged)
	return importer, ged, import_item
end

function SIE_ImportItemSelector:GetWarning()
	local importer, ged, import_item = self:LocateImporter()
	if not importer then
		return
	end
	if ged:ResolveObj("SelectedPreset") == import_item or importer:GetCurrentScenePath() == import_item.ScenePath then
		local errlist = self:CheckImportStatus(importer)
		if errlist then
			return errlist:ToString()
		end
	end
end

function SIE_ImportItemSelector:GetImportStatus()
	local errlist = self:CheckImportStatus()
	local result = {}
	
	if errlist and #errlist > 0 then
		errlist:Enum(function(type, ctx, msg)
			table.insert(result, string.format("%s: %s", type, msg))
		end)
	else
		table.insert(result, "OK!")
	end
	return result
end

function SIE_ImportItemSelector:SuggestPaths()
	local parentSelector = GetParentTableOfKind(self, "SIE_ImportItemSelector")
	if parentSelector then
		local sceneNode = parentSelector:LocateSceneNode()
		if sceneNode then
			local validNames = {""}
			for _, child in ipairs(sceneNode.children_nodes) do	
				table.insert(validNames, child.name)
			end
			return validNames
		end
	end
	return {""}
end

function SIE_ImportItemSelector:CheckColliderStatus(importer, import_item, scene_node)
	if self.ColliderKind == "None" then
		return
	end
	if not scene_node then
		return "Scene node required."
	end
	if not import_item:IsKindOf("SIE_ImportItem_Mesh") then
		return "ColliderImport: ImportItem is not a mesh"
	end
	if import_item.Lod ~= 0 then
		return "ColliderImport: Parent mesh is not LOD0."
	end
	local has_mesh = table.find_value(scene_node.prototypes, "type", "SceneProtoMesh")
	if not has_mesh then
		return "ColliderImport: Scene node doesn't contain a mesh"
	end
end

function SIE_ImportItemSelector:CheckSpotStatus(importer, import_item, scene_node)
	if self.SpotName == "" then
		return
	end
	if not import_item:IsKindOf("SIE_ImportItem_Mesh") then
		return "SpotImport: ImportItem is not a mesh"
	end
	if import_item.Lod ~= 0 then
		return "SpotImport: Parent mesh is not LOD0."
	end
	if self.SpotBoneAttached then
		local gameSkeleton = import_item:GetSkeletonResource()
		if not gameSkeleton then
			return "SpotImport: Skeleton not found"
		end
		local parent_selector = self:GetParentTable()
		if not parent_selector then
			return "SpotImport: Animated spot requires a parent node."
		end
		local bones = gameSkeleton and gameSkeleton:AsAnyRef().bones() or empty_table
		local found = table.find_value(bones, "name", parent_selector.name)
		if not found then
			return "SpotImport: Parent " .. parent_selector.name .. " is not a bone or does not exist in imported skeleton."
		end
	end
end

function SIE_ImportItemSelector:CheckSurfaceStatus(importer, import_item, scene_node)
	if not self.SurfaceType then
		return
	end
	if not scene_node then
		return "Scene node required."
	end
	if not import_item:IsKindOf("SIE_ImportItem_Mesh") then
		return "SurfaceImport: ImportItem is not a mesh"
	end
	if import_item.Lod ~= 0 then
		return "SurfaceImport: Parent mesh is not LOD0."
	end
end

function SIE_ImportItemSelector:CheckMeshStatus(importer, import_item, scene_node)
	if not self.ImportMesh then
		return
	end

	if not import_item:IsKindOf("SIE_ImportItem_Mesh") and not import_item:IsKindOf("SIE_ImportItem_Skeleton") then
		return "Mesh can be imported in Mesh or Skeleton items only."
	end

	if not scene_node then
		local message = "No associated scene node. Cannot be imported as mesh."
		if importer:IsMarkedInCurrentScenePath(import_item) then
			return message
		else
			return false, message
		end
	end

	local has_mesh = table.find_value(scene_node.prototypes, "type", "SceneProtoMesh")
	local material_list = table.ifilter(scene_node.prototypes, function(_, v) return v.type == "SceneProtoMaterial" end)
	local has_material = material_list[1] or true

	if (not has_mesh or not has_material) then
		return "MeshImport: Scene node doesn't contain a mesh or material"
	end
	if #material_list > 1 then
		if table.all(material_list, function(_, v) return v.id == material_list[1].id end) then
			-- sometimes when artists fix the multi materials, we get this case. The importer seems to handle it properly
			-- so no error.
		else
			return "Contains multi-materials. Not supported yet."
		end
	end

	local mustBeSkinned = false 
	if import_item:IsKindOf("SIE_ImportItem_Skeleton") then
		mustBeSkinned = true
	elseif import_item:IsKindOf("SIE_ImportItem_Mesh") and import_item:GetIsAnimated() and import_item.Lod == 0 then
		mustBeSkinned = true
	end
	if mustBeSkinned and not has_mesh:IsSkinned() then
		return "MeshImport: Not skinned"
	end

	if import_item:IsKindOf("SIE_ImportItem_Skeleton") then
		local bones = has_mesh:GetMeshReferencedBones()
		for _, bone in ipairs(bones) do
			local selector = bone:LocateSelector(import_item)
			if not selector then
				return "MeshImport: Selector Bone '" .. bone.name .. "' was not found."
			end
		end
	end

	if import_item:IsKindOf("SIE_ImportItem_Mesh") then
		for _,proto in ipairs(scene_node.prototypes) do
			if proto.type == "SceneProtoMesh" and proto.num_polygons > SIE_MeshPolygonLimit then
				return false, string.format("Mesh '%s'(ID: %d) has %d polygons, which is more than the allowed limit of %d", proto.name, proto.id, proto.num_polygons, SIE_MeshPolygonLimit)
			end
		end
		if #scene_node.has_degenerate_tcmapping > 0 then
			-- Warning disabled because it flags >80% of the content.
			--return false, string.format("Mesh has triangles with constant texture coordinate mapping(%s) that prevents calculating tangent space (incorrectly stretched texture)", scene_node.has_degenerate_tcmapping[1])
		end
	end
end

function SIE_ImportItemSelector:CheckTrackStatus(importer, import_item, scene_node)
	if not self.ImportTrack then
		return
	end

	if not import_item:IsKindOf("SIE_ImportItem_Anim") then
		return "Tracks can be imported only to Animation Import items"
	end

	local proto = import_item:GetAnimPrototypeObj(importer)
	if not proto then
		local message = "Anim not found in the scene"
		if importer:IsMarkedInCurrentScenePath(import_item) then
			return message
		else
			return false, message
		end
	end
	
	local tracks = proto.AnimatedNodes
	if not tracks or #tracks == 0 then
		return "Anim has no animated nodes"
	end

	local has_track = tracks[scene_node]
	if not has_track then
		return "Scene node doesn't contain an anim track"
	end

	-- check against in-game skeleton; TODO: Is this a good idea?
	local skeletonPath = import_item:GetSkeletonPath()
	if skeletonPath and skeletonPath ~= "" then
		local skeletonID = ResourceManager.GetResourceID(skeletonPath)
		local skeleton = ResourceManager.GetResource(skeletonID)

		local err, warn
		if skeleton:HasObject() and getmetatable(skeleton) then
			local bones = skeleton:AsAnyRef().bones()
			local found = table.find_value(bones, "name", self.name)
			if not found then
				err = "Not a bone or does not exist in imported skeleton."
			end
		end
		
		skeleton:ReleaseRef()
		if err or warn then
			return err, warn
		end
	end
end

function SIE_ImportItemSelector:CheckBoneStatus(importer, import_item, scene_node)
	if not self.Bone then
		return
	end

	if not import_item:IsKindOf("SIE_ImportItem_Skeleton") then
		return "Bones can be imported only to Skeleton Import items"
	end
end

function SIE_ImportItemSelector:CachedImportStatus(importer, import_item, scene_node)
	if not importer then
		return self:CheckImportStatus(importer, import_item, scene_node)
	end
	local err_values = importer.importstatus_cache[self]
	if err_values ~= nil then
		return table.unpack(err_values)
	end
	local err_values = {self:CheckImportStatus(importer, import_item, scene_node)}
	importer.importstatus_cache[self] = err_values
	return table.unpack(err_values)
end

DefineClass.SIE_ErrList = {
	__parents = {"PropertyObject"},
	context = false,
}

function SIE_ErrList:SetContext(ctx)
	self.context = ctx
end

function SIE_ErrList:Error(msg)
	if self == SIE_ErrList then
		return SIE_ErrList:new({}):Error(msg)
	end
	table.insert(self, "error")
	table.insert(self, self.context)
	table.insert(self, msg)
	return self
end

function SIE_ErrList:Warn(msg)
	if self == SIE_ErrList then
		return SIE_ErrList:new({}):Warn(msg)
	end
	table.insert(self, "warning")
	table.insert(self, self.context)
	table.insert(self, msg)
	return self
end

function SIE_ErrList:Enum(func)
	for i = 1, #self, 3 do
		func(self[i], self[i+1], self[i+2])
	end
end

function SIE_ErrList:Clear()
	table.clear(self)
end

function SIE_ErrList:FirstWarn()
	local idx = table.find(self, "warning")
	if idx then return self[idx + 2] end
end

function SIE_ErrList:FirstErr()
	local idx = table.find(self, "error")
	if idx then return self[idx + 2] end
end

function SIE_ErrList:ToString()
	local tbl = {}
	self:Enum(function(errtype, ctx, msg)
		table.insert(tbl, string.format("%s: %s", errtype, msg))
	end)
	return table.concat(tbl, "\n")
end

function SIE_ImportItemSelector:CheckImportStatus(importer, import_item, scene_node, skip_is_enabled_check, errlist)
	if not import_item then
		import_item = self:LocateImportItem()
	end
	if not import_item then
		--assert(false, "Selector could not find its import item. Parent tables are probably broken.")
		local errlist = errlist or SIE_ErrList:new{}
		return errlist:Error("Selector without parent")
	end
	local errlist = errlist or SIE_ErrList:new{}
	if not importer then
		importer = import_item:LocateImporter()
		if not importer then
			return errlist:Error("Importer node not found")
		end
	end
	if not skip_is_enabled_check then
	 	if not self:IsEnabledRecursive() then
			return false, "disabled"
		end
	end
	if not scene_node then
		scene_node = self:LocateSceneNode(importer)
	end

	if import_item.ScenePathRequired then
		if not scene_node and self.name ~= "" then
			if importer:IsMarkedInCurrentScenePath(import_item) then
				return errlist:Error("Scene node not found")
			else
				errlist:Warn("Scene node not found")
			end
		end
	end
	local function Test(func)
		local new_err, new_warn = func(self, importer, import_item, scene_node)
		if new_err then errlist:Error(new_err) end
		if new_warn then errlist:Warn(new_warn) end
	end
	Test(self.CheckColliderStatus)
	Test(self.CheckSpotStatus)
	Test(self.CheckSurfaceStatus)
	Test(self.CheckMeshStatus)
	Test(self.CheckTrackStatus)
	Test(self.CheckBoneStatus)
	if #errlist > 0 then
		return errlist
	end
end

local function IsMeshAABB(importer, origin, node)
	local time = 0
	local origin_scene_node = origin:LocateSceneNode(importer)
	local scene_userdata = importer.scene.scene_userdata
	
	local mesh_prototype = table.find_value(node.prototypes, "type", "SceneProtoMesh")
	local err, mesh_data = scene_userdata:GetMeshData(node.id, mesh_prototype.id, -1, origin_scene_node.id, time, -1)
	if err then return err, mesh_data end
	
	if not mesh_data.pos then
		return "Vertex attribute 'pos' is mandatory for collision geometry."
	end
	
	-- bounding box
	local aabb = box3f()
	for _, vertex in ipairs(mesh_data.pos) do
		aabb:add_point(vertex)
	end
	
	local size = aabb:size()
	local epsilon_relative = Max(size:x(), size:y(), size:z()) / 100000.0
	local epsilon = Max(0.01, epsilon_relative)
	for _, vertex in ipairs(mesh_data.pos) do
		local offset_min = (vertex - aabb:min()):abs()
		local offset_max = (vertex - aabb:max()):abs()
		if (offset_min:x() > epsilon and offset_max:x() > epsilon) or
			(offset_min:y() > epsilon and offset_max:y() > epsilon) or
			(offset_min:z() > epsilon and offset_max:z() > epsilon) then
			return false, false
		end
	end
	return false, true
end

function SIE_ImportItemSelector:delete()
	self.deleted = debug.traceback()
	local parent = self:GetParentTable()
	if parent then
		table.remove_value(parent, self)
	end
	--UpdateParentTable(self, nil)
end

function SIE_ImportItemSelector:AutoAssignRole(node, import_item, importer, auto_discovered)
	local skeleton_res = import_item.GetSkeletonResource and import_item:GetSkeletonResource() or false
	local skeleton_bones = skeleton_res and skeleton_res:AsAnyRef().bones() or false

	local selector = self
	local contains_mesh = table.find(node.prototypes, "type", "SceneProtoMesh")
	if import_item:IsKindOf("SIE_ImportItem_Mesh") then
		if auto_discovered then
			local iter = self:GetParentTable()
			while iter and iter:IsKindOf("SIE_ImportItemSelector") do
				if iter.SpotName ~= "" then
					self:delete()
					return
				end
				iter = iter:GetParentTable()
			end 
		end

		local parsed_node_name = ParseNodeNameMetadata(selector.name)
		if not parsed_node_name then
			if Libs.DevToolsPrivate then
				assert(false, "Failed to parse node metadata")
				parsed_node_name = ParseNodeNameMetadata(selector.name) -- So you can step and debug
			else
				print("Failed to parse node metadata of", selector.name)
			end
			parsed_node_name = {
				type = selector.name,
				metadata = "",
			}
		end
		local node_type = parsed_node_name.type
		if node_type and node_type:starts_with("-") then
			selector.SpotName = node_type:sub(2, #node_type)
			selector.SpotAnnotation = parsed_node_name.metadata

			local parent_node = node.parent
			if parent_node then
				selector.SpotBoneAttached = #parent_node.used_as_bone_meshlist >= 1
				if skeleton_bones then
					local found = table.find_value(skeleton_bones, "name", node.parent.name)
					if found then
						selector.SpotBoneAttached = true
					end
				end
			end
		end

		if contains_mesh and node_type then
			node_type = node_type:lower()
			
			if node_type == "collisionbox" then
				local err, result = IsMeshAABB(importer, import_item:FindOriginSelector(), node)
				if err then return string.format('Testing whether "%s" is AABB failed with error "%s".', node.name, err) end
				selector.ColliderKind = result and "AABB" or "OBB"
			end
			
			for _, colliderKind in ipairs(colliderKindItems()) do
				if node_type == "collision" .. colliderKind:lower() then
					selector.ColliderKind = colliderKind
				end
			end

			if selector.ColliderKind ~= "None" then
				local err, colliderMaskSet = ConvertMaskStringToSet(parsed_node_name.metadata, g_ColliderMasks)
				if err then
					print("Error while converting mask string to set: ", err)
				end
				selector.ColliderMask = colliderMaskSet
			end
			
			if const.SurfaceTypes[node_type] then
				selector.SurfaceType = node_type
			end
			
			if node_type == "terrain" then
				selector.TerrainType = parsed_node_name.metadata
			end
			
			if selector.SpotName == "" and selector.ColliderKind == "None" and not selector.SurfaceType and not selector.UseAsOrigin then
				selector.ImportMesh = true
			end
		end
	elseif IsKindOf(import_item, "SIE_ImportItem_Skeleton") then
		if contains_mesh and not selector.UseAsOrigin then
			selector.ImportMesh = true
		end
	end
end

function SIE_ImportItemSelector:IsEnabledRecursive()
	local iter = self
	while iter do
		if not iter.Enabled then
			return false
		end
		iter = GetParentTableOfKind(iter, "SIE_ImportItemSelector")
	end
	return true
end

function SIE_ImportItemSelector:EditorStyle()
	local style

	local errlist, disabled = self:CachedImportStatus()
	if errlist then
		if errlist:FirstErr() then
			style = "GedError"
		elseif errlist:FirstWarn() then
			style = "GedWarning"
		end
	end

	if self.UseAsOrigin then
		style = "ImporterSelectorOrigin"
	end

	if disabled then
		style = "ImporterSelectorDisabled"
	end

	return style and string.format("<style %s>", style) or ""
end

function SIE_ImportItemSelector:GetPathSegments()
	local path = {}
	local iter = self
	while iter do
		table.insert(path, 1, iter.name)
		iter = GetParentTable(iter)
		if not IsKindOf(iter, "SIE_ImportItemSelector") then
			break
		end
	end
	return path
end

function SIE_ImportItemSelector:LocateImportItem()
	return GetParentTableOfKind(self, "SIE_ImportItem")
end

function SIE_ImportItemSelector:LocateSceneNode(importer)
	local importer, ged, import_item = self:LocateImporter(importer)
	if not importer then
		return false
	end

	local path = self:GetPathSegments()

	local sceneNode = importer.scene.nodes
	for _, segment in ipairs(path) do
		local children = sceneNode.children_nodes or sceneNode
		local nextSceneNode = table.find_value(children, "name", segment)
		if nextSceneNode then
			sceneNode = nextSceneNode
		else
			return false
		end
	end

	return sceneNode
end

DefineClass.SIE_Node = {
	__parents = {"PropertyObject", "InitDone"},
	properties = {
		{id = "id", editor = "number", default = -1, read_only = true, },
		{id = "name", editor = "text", default = "", read_only = true, },
		{id = "prototypes", editor = "nested_list", default = false, read_only = true, no_edit = true, },
		{id = "PrototypesPreview", editor = "string_list", default = false, no_validate = true, read_only = true, per_item_buttons = {{name = "Select", icon = "CommonAssets/UI/Ged/explorer.tga", func = "SelectPrototype", read_only = false, }} },
		{id = "UsedAsBoneBy", editor = "string_list", default = false, no_validate = true, read_only = true, },

		{id = "b", editor = "buttons", default = false, buttons = {
			{"Fill selectors", "ImportAsSelector"},
		}}
	},
	EditorView = T(104379227252, "<status><name> [ID: <id>]"),

	children_nodes = false,
	used_as_bone_meshlist = false,

	status = "",
	scene = false,
	path = false,
}

function SIE_Node:IsSkinned()
	for _, proto in ipairs(self.prototypes) do
		if proto:IsSkinned() then
			return true
		end
	end
	return false
end

function SIE_Node:OnItemDoubleClicked()
	local importer, ged = SIE_ImportItem:LocateImporter()
	local import_items = ImportItemsFromSelection(ged, ged:ResolveObj("SelectedPreset"))
	
	-- That operation  is not meaningful for multi selection
	if #import_items ~= 1 then return end	
	local import_item = import_items[1]

	local selector = self:LocateSelector(import_item)
	if not selector then return end
	
	local selection_path = selector:GedTreeSelectionPath(import_item, return_first)
	if selection_path then
		ged:SetSelection("SelectedPreset", selection_path, nil, not "notify")
	end
end

function SIE_Node:GetUsedAsBoneBy()
	return table.map(self.used_as_bone_meshlist, function(proto)
		return _InternalTranslate(proto.EditorView, proto, false)
	end)
end

function SIE_Node:GetLocalTransform(relative_to)
	if not relative_to then
		relative_to = self.parent
		if not relative_to then
			return self:GetGlobalTransform()
		end
	end
	return GetNodeTransform(self.scene.scene_userdata, self.id, relative_to.id)
end

function SIE_Node:GetGlobalTransform()
	return GetNodeTransform(self.scene.scene_userdata, self.id)
end

function SIE_Node:GetSceneLocalTransform(relative_to)
	if not relative_to then
		relative_to = self.parent
		if not relative_to then
			return self.scene.scene_userdata:GetNodeTransform(self.id)
		end
	end
	return relative_to:GetSceneGlobalTransform():inverse() * self:GetSceneGlobalTransform()
end

function SIE_Node:GetSceneGlobalTransform()
	return self.scene.scene_userdata:GetNodeTransform(self.id)
end

for _, prefix in ipairs({"LocalTransform", "GlobalTransform"}) do
	table.iappend(SIE_Node.properties, {
		{category = prefix, id = prefix .. "Pos", editor = "point", default = point(0, 0, 0), scale = 1000, read_only = true, },
		{category = prefix, id = prefix .. "Angle", editor = "number", default = 0, read_only = true, scale = 60, },
		{category = prefix, id = prefix .. "Axis", editor = "point", default = point(0, 0, 4096), read_only = true, scale = 4096, },
		{category = prefix, id = prefix .. "Scale", editor = "point", default = 1000, read_only = true, scale = 1000, },
	})
	
	SIE_Node["Get" .. prefix .. "Pos"] = function(self) return self["Get" .. prefix](self).Pos end
	SIE_Node["Get" .. prefix .. "Angle"] = function(self) return self["Get" .. prefix](self).Angle end
	SIE_Node["Get" .. prefix .. "Axis"] = function(self) return self["Get" .. prefix](self).Axis end
	SIE_Node["Get" .. prefix .. "Scale"] = function(self) return self["Get" .. prefix](self).Scale end
end

function SIE_Node:SelectPrototype(root, prop_id, socket, param, idx)
	local proto = self.prototypes[idx]
	local global_idx = table.find(self.scene.globals, proto)
	socket:SetSelection("SceneDescGlobals", { global_idx }, nil, not "notify")
end

function SIE_Node:GetPrototypesPreview()
	return table.map(self.prototypes, function(proto)
		return _InternalTranslate(proto.EditorView, proto, false)
	end)
end

function SIE_Node:GetPathInScene()
	local path = {}
	local iter = self
	while iter do
		table.insert(path, 1, iter.name)
		iter = iter.parent
	end
	return path
end

local function __LocateSelector(node, selector) -- uses recursion/the lua stack to save a few allocations
	local parent_node = node.parent
	if parent_node then
		local parent_selector = __LocateSelector(parent_node, selector)
		if parent_selector then 
			return table.find_value(parent_selector, "name", node.name)
		else
			return false
		end
	else
		return table.find_value(selector, "name", node.name)
	end
end
function SIE_Node:LocateSelector(import_item)
	return __LocateSelector(self, import_item)
end

local function SIE_NodesInsertCommonParents(node_list)

	local count = {}
	for _, node in ipairs(node_list) do
		local iter = node
		while iter do
			count[iter] = (count[iter] or 0) + 1
			iter = iter.parent
		end
	end

	local common_parent = node_list[1]
	while common_parent do
		if count[common_parent] == #node_list then
			break
		end
		common_parent = common_parent.parent
	end

	if not common_parent then
		return false
	end

	table.insert_unique(node_list, common_parent)

	for node, refs in pairs(count) do
		if refs < count[common_parent] then
			table.insert_unique(node_list, node)
		end
	end

	return node_list
end

local function CommonParent(item_list, get_parent)
	get_parent = get_parent or function(item) return item.parent end

	local count = {}
	for _, item in ipairs(item_list) do
		local iter = item
		while iter do
			count[iter] = (count[iter] or 0) + 1
			iter = get_parent(iter)
		end
	end

	local common_parent = item_list[1]
	while common_parent do
		if count[common_parent] == #item_list then
			break
		end
		common_parent = get_parent(common_parent)
	end

	if common_parent and count[common_parent] == #item_list then
		return common_parent, count
	end

	return false
end

function SIE_Node:CommonParent(node_list)
	if IsKindOf(node_list, "SIE_Node") then
		node_list = {node_list}
	end
	if self ~= SIE_Node then
		table.insert(node_list, self)
	end
	return CommonParent(node_list, function(node) return node.parent end)
end

function SIE_Node:IsChildOf(parent, recursive)
	local iter = self.parent
	if iter == parent then
		return true
	end
	if not recursive then
		return false
	end
	while iter do
		iter = iter.parent
		if iter == parent then
			return true
		end
	end

	return false
end

function SIE_Node:ImportAsSelector(root, prop_id, ged)
	local preset = ged:ResolveObj("SelectedPreset")
	if not preset or not IsKindOf(preset, "SIE_ImportItem") then
		ged:ShowMessage("Error", "No selected ImportItem")
		return
	end
	local importer = SIE_ImportItem.LocateImporter(ged)

	local nodes = Traverse(self, function(node)
		return false, node
	end)
	
	local discovered_bones = {}
	if preset:IsKindOf("SIE_ImportItem_Skeleton") then
		local mesh = table.find_value(self.prototypes, "type", "SceneProtoMesh")
		if mesh then
			local bones = mesh:GetMeshReferencedBones()
			for _, bone in ipairs(bones) do
				if not discovered_bones[bone] then
					discovered_bones[bone] = true
					table.insert_unique(nodes, bone)
				end
			end
		else
			for _, node in ipairs(nodes) do
				if #node.used_as_bone_meshlist >= 1 then
					discovered_bones[node] = true
				end
			end
		end

		-- fetch already marked bones
		ZipTraverse(importer.scene.nodes, preset, function(node, selector)
			if selector.Bone then
				discovered_bones[node] = true
			end
		end)

		local bones = table.keys(discovered_bones)
		bones = SIE_NodesInsertCommonParents(bones)
		discovered_bones = table.invert(bones)
	end

	local newly_created_selectors = {}
	for _, node in ipairs(nodes) do
		importer:CreateSelectorsByNode(node, preset, newly_created_selectors)
	end
	
	preset:TrySelectOrigin(true)
	for _, selector in ipairs(newly_created_selectors) do
		local node = selector:LocateSceneNode(importer)
		local err = selector:AutoAssignRole(node, preset, importer, node:IsChildOf(self, "recursive"))
		if err then return err end
	end

	if next(discovered_bones) and preset:IsKindOf("SIE_ImportItem_Skeleton") then
		ZipTraverse(importer.scene.nodes, preset, function(node, selector)
			if discovered_bones[node] then
				selector.Bone = true
			end
		end)
	end

	preset:TrySetScenePath_OS(self.scene.ScenePath)
	ObjModified(preset)
	ObjModified(Presets.SIE_ImportItem)
end

if FirstLoad then
	SIE_DegenerateTcMapping_UVEps = 0.00000000001
	SIE_DegenerateTcMapping_PosEps = 0.05
	SIE_MeshPolygonLimit = 500000
end
function SIE_Node:PostLoad()
	local prototypeTypes = {}
	for k, proto in ipairs(self.prototypes) do
		prototypeTypes[proto.type] = (prototypeTypes[proto.type] or 0) + 1
	end

	local style
	if prototypeTypes["SceneProtoMesh"] and prototypeTypes["SceneProtoMaterial"] then
		style = "ImporterStatusMeshAndMaterial"
	elseif prototypeTypes["SceneProtoMesh"] then
		style = "ImporterStatusMesh"
	end

	self.status = style and string.format("<style %s>", style) or ""


	self.has_degenerate_tcmapping = {}
	local mesh = table.find_value(self.prototypes, "type", "SceneProtoMesh")
	if mesh then
		for _, vf_attr in ipairs(mesh.vertex_attributes) do
			if SceneDesc.IsTexCoordVertexAttrName(vf_attr) then
				local err, result = self.scene.scene_userdata:HasTrianglesWithDegenerateTcMapping(self.id, mesh.id, -1, 0, 0, -1,
					vf_attr, SIE_DegenerateTcMapping_UVEps, SIE_DegenerateTcMapping_PosEps)
				if not err and result then
					table.insert(self.has_degenerate_tcmapping, vf_attr)
				end
			end
		end
	end
end

function SIE_Node:GedTreeChildren()
	return self.children_nodes or {}
end

DefineClass.SIE_Prototype = {
	__parents = {"PropertyObject", "InitDone"},
	properties = {
		{id = "id", editor = "number", default = "", read_only = true, },
		{id = "name", editor = "text", default = "", read_only = true, },
		{id = "type", editor = "text", default = "", read_only = true, },

		{id = "time_end", editor = "number", default = 0.0, read_only = true, float = true, },
		{id = "time_start", editor = "number", default = 0.0, read_only = true, float = true, },
		
		{id = "ReferencedNodeNames", editor = "string_list", read_only = true, default = false},

		{id = "MeshVertexAttributes", editor = "string_list", read_only = true, default = false},
		{id = "MeshNumPolygons", editor = "number", read_only = true, default = false},

		{id = "AnimatedNodesCount", editor = "number", read_only = true, default = 0, },
		{id = "AnimatedNodesNames", editor = "string_list", read_only = true, default = false,},
	},
	EditorView = T(802366290487, "<GetTypeDisplayName> <name> [ID: <id>]"),
	scene = false,
	AnimatedNodes = false, -- The bones

	mesh_degenerate_UVs = false,
}

function SIE_Prototype:GetAnimatedNodesCount()
	return self.AnimatedNodes and #self.AnimatedNodes or 0
end

function SIE_Prototype:GetAnimatedNodesNames()
	return table.imap(self.AnimatedNodes or empty_table, function(value) return value.name end)
end

function SIE_Prototype:PostLoad()
	local scene = self.scene
	if self.type == "SceneProtoAnimation" then
		local targets = self.targets
		local nodes = {}
		for key, value in ipairs(targets) do 
			local node = self.scene.nodeidx_to_node[value.node_id]
			if not nodes[node] then
				nodes[node] =  true
				table.insert(nodes, node)
			end
		end
		self.AnimatedNodes = nodes
	end
end

function SIE_Prototype:IsSkinned()
	if self.type ~= "SceneProtoMesh" then return false end
	local bone_ids = self.scene.scene_userdata:GetMeshReferencedBones(self.id)
	return #bone_ids > 0
end

function SIE_Prototype:GetMeshReferencedBones()
	local bone_ids = self.scene.scene_userdata:GetMeshReferencedBones(self.id)
	return table.map(bone_ids, function(bone_id) return self.scene.nodeidx_to_node[bone_id] end)
end

function SIE_Prototype:Anim_GetSkinnedMeshNodes()
	local ref_nodes = self.AnimatedNodes or empty_table

	local skinned_mesh_protos = {}
	for _, bone_scene_node in ipairs(ref_nodes) do
		for _, mesh_proto in ipairs(bone_scene_node.used_as_bone_meshlist) do
			skinned_mesh_protos[mesh_proto] = true
		end
	end
	local skinned_mesh_nodes = {}
	for mesh_proto in pairs(skinned_mesh_protos) do
		local mesh_nodes = mesh_proto:GetReferencedNodes()
		for _, mesh_node in ipairs(mesh_nodes) do
			skinned_mesh_nodes[mesh_node] = true
		end
	end

	return skinned_mesh_nodes
end

local PrototypeTypeProperties = {
	SceneProtoAnimation = {
		DisplayName = "Animation",
		SortKey = -300,
	},
	SceneProtoMaterial = {
		DisplayName = "Material",
		SortKey = -200,
	},
	SceneProtoMesh = {
		DisplayName = "Mesh",
		SortKey = -100,
	},
}
function SIE_Prototype:GetTypeDisplayName()
	local proto_props = PrototypeTypeProperties[self.type]
	return proto_props and proto_props.DisplayName or self.type
end

function SIE_Prototype:GetTypeSortKey()
	local proto_props = PrototypeTypeProperties[self.type]
	return proto_props and proto_props.SortKey or 0
end

function SIE_Prototype:GetReferencedNodes(of_type)
	if self.type == "SceneProtoMesh" then
		local targets = {}
		for idx, node in pairs(self.scene.nodeidx_to_node) do
			if table.find(node.prototypes, self) then
				table.insert(targets, node)
				break
			end
		end
		return targets
	end
end

function SIE_Prototype:GetReferencedNodeNames()
	return table.imap(self:GetReferencedNodes(), function(value) return value.name end)
end

function SIE_Prototype:GetMeshVertexAttributes()
	return self.vertex_attributes or {}
end

function SIE_Prototype:GetMeshNumPolygons()
	return self.num_polygons or 0
end

function SIE_Prototype:ImportAsImportItem(root, prop_id, ged)
	local preset = ged:ResolveObj("SelectedPreset")
	if not preset then
		return "No selected import item"
	end
	local importer = SIE_ImportItem.LocateImporter(ged)

	if self.type == "SceneProtoAnimation" then
		if not preset:IsKindOf("SIE_ImportItem_Anim") then
			return "ImportItem is not an animation"
		end

		preset.AnimPrototype = self.name
		preset:TrySetScenePath_OS(self.scene.ScenePath)
		return preset:RefetchAllDataFromAnimProto()
	elseif self.type == "SceneProtoMesh" then
		if not preset:IsKindOf("SIE_ImportItem_Skeleton") and not preset:IsKindOf("SIE_ImportItem_Mesh") then
			return "ImportItem is not a mesh or skeleton"
		end
		local nodes = Traverse(importer.scene.nodes, function(node)
			if table.find(node.prototypes, self) then
				return false, node
			end
		end)
		for _, node in ipairs(nodes) do
			local err = node:ImportAsSelector(root, prop_id, ged)
			if err then return err end
		end
		preset:TrySetScenePath_OS(self.scene.ScenePath)
	else
		return "Not supported"
	end

	ObjModified(Presets.SIE_ImportItem)
end


DefineClass.SIE_Scene = {
	__parents = {"PropertyObject", "InitDone"},
	properties = {
		{ id = "ScenePath", editor = "text", default = "", },
		{ id = "ExporterName", editor = "text", default = "", },
	},

	scene_userdata = false,
	nodes = false,
	globals = false,
	nodeidx_to_node = false,
	protoidx_to_proto = false,
}

function SIE_Scene:IsBlenderScene()
	return string.match(self:GetExporterName(), "Blender") and true or false
end

function SIE_Scene:GetExporterName()
	if not self.scene_userdata then return "" end
	return self.scene_userdata:GetExporterName()
end

function SIE_Scene:GedTreeChildren()
	return self.nodes
end

function SIE_Scene:Init()
	self.nodes = {}
	self.globals = {}
end

function SIE_Scene:CreateProto(idx)
	if self.protoidx_to_proto[idx] then
		return self.protoidx_to_proto[idx]
	end
	local proto = self.scene_userdata:GetPrototypeData(idx)
	if proto.properties then
		proto.mat_properties = proto.properties
		proto.properties = nil
	end
	proto.scene = self
	local prototype_obj = SIE_Prototype:new(proto)
	self.protoidx_to_proto[idx] = prototype_obj
	return prototype_obj
end

function SIE_Scene:CreateNode(idx, parent)
	local nodedata = self.scene_userdata:GetNodeData(idx)
	local current_node = SIE_Node:new{
		name = nodedata.name,
		id = nodedata.id,
		children_nodes = {},
		prototypes = {},
		used_as_bone_meshlist = {},
		scene = self,
		parent = parent,
	}
	UpdateParentTable(current_node, parent)
	self.nodeidx_to_node = self.nodeidx_to_node or {}
	self.nodeidx_to_node[idx] = current_node

	for _, id in ipairs(nodedata.prototype_ids) do
		table.insert(current_node.prototypes, self:CreateProto(id))
	end
	for _, childnode in ipairs(nodedata.children_ids) do
		table.insert(current_node.children_nodes, self:CreateNode(childnode, current_node))
	end

	table.stable_sort(current_node.children_nodes, function(lhs, rhs)
		return NodeNamesCompareLessThan(lhs.name, rhs.name)
	end)
	return current_node
end

function SIE_Scene:FromPath(scene_path)
	GedSetUiStatus("loading", "Loading scene")
	local scene_userdata = false
	if scene_path and scene_path ~= "" then
		scene_path = NormalizeScenePath(scene_path)
		local err = false
		err, scene_userdata = SceneDesc.Load(scene_path)
		if err then
			GedSetUiStatus("loading")
			return string.format('Failed loading "%s" scene with error "%s"', scene_path, err)
		end
	end
	local scene = SIE_Scene:new()
	scene:RebuildSceneDesc(scene_userdata, scene_path)
	GedSetUiStatus("loading")
	return false, scene
end

function SIE_Scene:RebuildSceneDesc(scene_userdata, scene_path)
	scene_userdata = scene_userdata or false
	if scene_userdata then
		self.scene_userdata = scene_userdata
	end
	if not scene_path then scene_path = "" end
	
	self.protoidx_to_proto = {}
	self.nodeidx_to_node = {}
	table.clear(self.nodes)
	table.clear(self.globals)

	UpdateParentTable(self.globals, false)
	UpdateParentTable(self.nodes, false)

	ObjModified(self)
	ObjModified(self.globals)
	
	if not scene_userdata then
		return
	end

	table.insert(self.nodes, self:CreateNode(0, false))

	for i = 0,self.scene_userdata:GetNumPrototypes()-1 do
		local proto = self:CreateProto(i)
		UpdateParentTable(proto, self.globals)
		table.insert(self.globals, proto)
		
		-- Link nodes with animations, the C api doesn't link them but for editor purposes I think it makes it more consistent
		local ref_nodes = proto:GetReferencedNodes()
		for _, node in ipairs(ref_nodes) do
			if not table.find(node.prototypes, proto) then
				table.insert(node.prototypes, proto)
			end
		end
		
		if proto.type == "SceneProtoMesh" then
			local bones = proto:GetMeshReferencedBones()
			for _, node in ipairs(bones) do
				node.used_as_bone_meshlist = node.used_as_bone_meshlist or {}
				table.insert_unique(node.used_as_bone_meshlist, proto)
			end
		end
	end
	table.stable_sort(self.globals, function(lhs, rhs)
		return lhs:GetTypeSortKey() < rhs:GetTypeSortKey()
	end)
	self.ScenePath = scene_path

	for _, proto in ipairs(self.globals) do
		proto:PostLoad()
	end
	Traverse(self.nodes, function(node)
		if node == self.nodes then return end
		node:PostLoad()
	end)

	ObjModified(self)
	ObjModified(self.globals)
	ObjModified(Presets.SIE_ImportItem)
end

if not Libs.DevToolsPrivate then
	DefineClass.SIE_Root_Private = {
		__parents = {"PropertyObject"},
	}	
end

DefineClass.SIE_Root = {
	__parents = {"PropertyObject", "InitDone", "GedFilter", "SIE_Root_Private" },

	properties = {
		{ id = "Entity", editor = "combo", default = "", items = PresetsCombo("EntitySpec"), buttons = {{"Edit", "EditEntitySpec"}}, no_validate = true, },
		{ id = "EntitySet", editor = "set", no_edit = true, default = set(), dont_save = true, },
	
		{ id = "State", editor = "combo", default = "", items = function(o) return o:GetPossibleFilterValues("state", "") end, no_validate = true, },
		{ id = "Mesh", editor = "combo", default = "", items = function(o) return o:GetPossibleFilterValues("mesh", "") end, no_validate = true, },
		{ id = "Lod", editor = "set", default = set(), items = function(o) return o:GetPossibleFilterValues("lod", 0) end, no_validate = true, },
		
		{ id = "ValidItemsCount", name = "Valid items count", editor = "number", default = 0, read_only = true, no_validate = true, },
		--{ id = "buttons", editor = "buttons", buttons = {{"Show current scene's properties", "BindCurrentScene"}}},

		{ id = "ScenePath", name = "Scene path", editor = "browse", default = "", folder = "svnAssets", buttons = {
			{
				name = "UseCurrentScene",
				func = "UseCurrentScene",
				is_hidden = function(self)
					local current_scene = self:GetCurrentScenePath()
					return not current_scene or current_scene == ""
				end
			},
		} },
		{ id = "HasScenePath", name = "Has scene path", editor = "bool", default = false, },
		{ id = "PartialMatch", name = "Partial match", editor = "bool", default = true, },
		{ id = "Tags", editor = "set", default = false, items = function(self, prop_meta, validate_fn) return SIE_ImportItem:GetTagItems(validate_fn) end, },
		{ id = "LinkedEdit", name = "Linked edit", editor = "bool", default = false, help = "If toggled, any property change would be applied to all matching presets", },
	},

	log_items = false,
	print_func = false,
	imported_maps = false,
	touched_files = false,
	touched_import_items = false,
	importstatus_cache = false,
	Entity = "",
}

function SIE_Root:BindCurrentScene(root, prop_id, ged)
	ged:BindObj("SelectedObject", self.scene)
end

function SIE_Root:UseCurrentScene(root, prop_id, ged)
	local scene_path = self.scene.ScenePath
	local path = SIE_ImportItem:ConvertScenePathToRelative(scene_path)
	if path and path ~= "" then
		self.ScenePath = path
	end
end
function SIE_Root:EditEntitySpec()
	for preset_id in pairs(self.EntitySet) do
		local preset = EntitySpecPresets[preset_id]
		if preset then
			preset:OpenEditor()
			break
		end
	end
end

function SIE_Root:SetEntity(entity)
	entity = entity or ""
	self.Entity = entity
	local parts = string.split(entity, ",")
	if #parts == 1 and parts[1] == "" then parts = empty_table end
	for i = 1, #parts do
		parts[i] = string.trim_spaces(parts[i])
	end
	self.EntitySet = table.invert(parts)
end

function SIE_Root:GetEntity()
	return self.Entity
end

function SIE_Root:BuildFallbackTextures(files)
	local texture_paths = {}
	for _, file_path in ipairs(files) do
		local _, _, ext = SplitPath(file_path)
		if ext == ".dds" then
			texture_paths[#texture_paths+1] = file_path
		end
	end
	if #texture_paths == 0 then
		return nil, {}
	end
	return SceneDesc.BuildFallbackTextures(texture_paths)
end

function SIE_Root:FileTouched(file)
	if not file or file == "" then
		return
	end
	self.touched_files = self.touched_files or {}
	if type(file) == "string" then
		self.touched_files[file] = true
	else
		for _, file_path in ipairs(file) do
			self.touched_files[file_path] = true
		end
	end
end


function SIE_Root:Log(fmt, ...)
	self.log_items = self.log_items or {}
	if not self.print_func then
		self.print_func = CreatePrint({
			"",
			output = function(s) table.insert(self.log_items, s) DebugPrint(string.format("[IMPORT] %s\n", s)) end,
			--trace = "stack",
		})
	end
	self.print_func(string.format(fmt, ...))
end

function SIE_Root:LogWarn(text, ...)
	text = string.format("<color GedWarning>%s</color>", text)
	self:Log(text, ...)
end

local function HasColliderKind(obj, kind)
	if obj["ColliderKind"] == kind then
		return true
	end
	for _, item in ipairs(obj) do
		if HasColliderKind(item, kind) then
			return true
		end
	end
end

local function HasColliderMask(obj, mask)
	local obj_mask = obj["ColliderMask"]
	if next(obj_mask) then
		for mask_name in pairs(mask) do
			if obj_mask[mask_name] then
				return true
			end
		end
	end

	for _, item in ipairs(obj) do
		if HasColliderMask(item, mask) then
			return true
		end
	end
end

local function MatchStr(str, filter, partial)
	if not partial then
		return str == filter
	else
		return find_lower(str, filter)
	end
end

function SIE_Root:FilterObject(object)
	if not IsKindOf(object, "SIE_ImportItem") then
		return true
	end
	local partial = self.PartialMatch
	if partial then
		if next(self.EntitySet) then
			local any_match = false
			for entity in pairs(self.EntitySet) do
				if find_lower(object.Entity, entity) then
					any_match = true
					break
				end
			end
			if not any_match then
				return false
			end
		end
	else
		if next(self.EntitySet) and not self.EntitySet[object.Entity] then
			return false
		end
	end
	if self.State ~= "" and (not object:IsKindOf("SIE_ImportItem_Anim") or not MatchStr(object.State, self.State, partial)) then
		return false
	end
	if self.Mesh ~= "" and (not object:IsKindOf("SIE_ImportItem_Mesh") or not MatchStr(object.Mesh, self.Mesh, partial)) then
		return false
	end
	if next(self.lod) and (not object:IsKindOf("SIE_ImportItem_Mesh") or not self.lod[object.lod]) then
		return false
	end
	if self.ScenePath ~= "" and not find_lower(object.ScenePath, self.ScenePath) then
		return false
	end
	if self.HasScenePath and (not object.ScenePath or object.ScenePath == "") then
		return false
	end
	if next(self.Tags) and not MatchTags(object.tags, self.Tags) then
		return false
	end

	return true
end

function SIE_Root:GetValidItemsCount()
	return #self:ImportAndExportAllPresetList()
end

function SIE_Root:CreateSelectorsByNode(scene_node_or_path, import_item, newly_created_selectors)
	newly_created_selectors = newly_created_selectors or {}
	local last_selector = import_item
	local path_in_scene = scene_node_or_path.GetPathInScene and scene_node_or_path:GetPathInScene() or scene_node_or_path
	for _, segment in ipairs(path_in_scene) do
		local selector = table.find_value(last_selector, "name", segment)
		if not selector then 
			selector = SIE_ImportItemSelector:new({
				name = segment,
			})
			table.insert_sorted(last_selector, selector, function(lhs, rhs)
				return NodeNamesCompareLessThan(lhs.name, rhs.name)
			end)
			
			table.insert(newly_created_selectors, selector)
			newly_created_selectors[selector] = true
			UpdateParentTable(selector, last_selector)
		end
		last_selector = selector
		if not last_selector then
			break
		end
	end
end


function SIE_Root:OnEditorSetProperty(prop_id, old_value, ged)
end

function SIE_Root:GetEntitySpec(entity_name)
	return EntitySpecPresets[entity_name] or false
end


function SIE_Root:GetPossibleFilterValues(field_name, default_value, format_func)
	format_func = format_func or tostring
	local values_found = {}
	ForEachPreset("SIE_ImportItem", function(preset)
		local value = rawget(preset, field_name)
		if value == nil then
			return false
		end
		if not self:FilterObject(preset) then
			return false
		end
		values_found[value] = preset
	end)

	local items = {{value = default_value, text = ""}}
	for value, preset in sorted_pairs(values_found) do
		table.insert(items, {value = value, text = format_func(value, preset)})
	end
	return items
end


function SIE_Root:Init()
	self.scene = SIE_Scene:new({ScenePath = ""})
	self.touched_import_items = {}
	self.importstatus_cache = {}
end

function SIE_Root:LocateGed()
	for _, connection in pairs(GedConnections) do
		if connection:ResolveObj("Importer") == self then
			return connection
		end
	end
end

function SIE_Root:RebindAll(ged)
	ged = ged or self:LocateGed()
	if not ged then return end
	assert(ged:ResolveObj("Importer") == self)
	ged:BindObj("SceneDescNodes", self.scene)
	ged:BindObj("SceneDescGlobals", self.scene.globals)
end


function SIE_Root:ImportAndExportAllPresetList()
	local candidates = {}
	ForEachPreset(SIE_ImportItem, function(preset)
		if not self:FilterObject(preset) then
			return
		end
		if preset:CheckImportStatus(self) then
			return
		end
		table.insert(candidates, preset)
	end)
	table.sort(candidates, function(a, b)
		return a.ImportOrderPriority < b.ImportOrderPriority
	end)
	return candidates
end

function SIE_Root:ImportFromAnyScenes(import_items, ged)
	table.stable_sort(import_items, function(a, b)
		return a.ImportOrderPriority < b.ImportOrderPriority
	end)

	local current_scene_path = self:GetCurrentScenePath()
	local GetScenePath = function(import_item)
		if import_item.ScenePath and import_item.ScenePath ~= "" then
			return import_item.ScenePath
		end
		if current_scene_path and current_scene_path ~= "" then
			return current_scene_path
		end
		if not import_item.ScenePathRequired then
			return ""
		end
		return false
	end
	local paths = {}
	local all_errors = {}
	for _, preset in ipairs(import_items) do
		local path = GetScenePath(preset)
		if not path then
			all_errors[preset] = "Scene path not set"
		else
			paths[path] = true
		end
	end

	local source_scenes = table.keys(paths)
	self:Log("Collected %s import items and %s scenes", #import_items, #source_scenes)

	local scenes = {}
	for idx, scene_path in ipairs(source_scenes) do
		local err, scene
		if scene_path == current_scene_path then
			err, scene = false, self.scene
		else
			err, scene = SIE_Scene:FromPath(scene_path)
		end
		if err then
			scenes[idx] = err
		else
			scenes[idx] = scene
		end
	end
	
	local importer = SIE_Root:new()
	importer.imported_maps = {}
	self.log_items = {}
	for _, import_item in ipairs(import_items) do
		local scene = scenes[table.find(source_scenes, GetScenePath(import_item))]
		if not scene or type(scene) == "string" then
			if not all_errors[import_item] then
				all_errors[import_item] = scene
			end
		else
			importer:SetScene(scene)
			local errors, logs = importer:ImportByList({import_item})
			if errors then
				for preset, err in pairs(errors) do
					all_errors[preset] = err
				end
			end
			self.log_items[import_item] = logs
		end
	end
	importer.imported_maps = false

	for importitem, files in pairs(importer.touched_import_items) do
		self.touched_import_items[importitem] = files
	end

	return next(all_errors) and all_errors or false, self.log_items
end

local function FastImportReport(ged, import_items, errors, logs)
	local lines = {}

	if #import_items == 1 then
		table.iappend(lines, logs)
	end

	errors = errors or empty_table
	for _, item in ipairs(import_items) do
		local err = errors[item]
		local logs = logs[item]
		if err == "err" then
			err = logs[#logs]
		end
		table.insert(lines, string.format("%s: %s", item:GetId(), err and string.format("<color 255 0 0>%s</color>", err) or "<color 0 255 0>OK!</color>"))
	end

	local err = next(errors) and errors[next(errors)] or false
	if err then
		local ok = ged:WaitQuestion("Result: Failed!", table.concat(lines, "\n"), "OK", "Log")
		if ok == "cancel" then
			ShowLog()
		end
	else
		ged:ShowMessage("Result: OK!", table.concat(lines, "\n"))
	end
end

function SIE_Root:ImportReport(ged, import_items, errors, logs)
	errors = errors or empty_table

	if config.SceneImportFastReport then
		return FastImportReport(ged, import_items, errors, logs)
	end
	
	local lines = {}
	local title_prefix = (#import_items > 1) and "* " or ""
	for _, item in ipairs(import_items) do
		local item_title = string.format(" %s%s: %s", title_prefix, item:GetId(), errors[item] and string.format("<color red>ERROR!</color>") or "<color green>OK!</color>")
		table.insert(lines, item_title)
		local indent = "  "
		if errors[item] then
			table.insert(lines, indent .. errors[item])
			indent = indent .. " "
		end
		for _, log_line in ipairs(logs[item]) do
			table.insert(lines, indent .. log_line)
		end
	end

	local err = next(errors) and errors[next(errors)] or false

	local imported_items = {}
	for _, item in ipairs(import_items) do
		table.insert(imported_items, item.Entity)
	end
	Msg("ItemsImported", err, imported_items)

	local result = pstr("", 1024)
	if err then
		result:append("<color red>Result: Failed!</color>\n")
	else
		result:append("<color green>Result: OK!</color>\n")
	end
	result:append_table_concat(lines, "\n")
	
	local importer_log_file = "AppData/importer_result.log"
	local err = AsyncStringToFile(importer_log_file, result)
	if not err then
		if "separate_window" then
			OpenLogViewerOnce(importer_log_file, false)
		else
			ged:Call("rfnApp", "OpenLogViewer", importer_log_file)
		end
	end
end

function SIE_Root:ImportByList(import_items, ged)
	local errors = {}
	self.log_items = false

	SuspendFileSystemChanged("Import")
	GedSetUiStatus("importing", "Importing assets...")
	
	local waiting_thread = CurrentThread()
	local work_thread = CreateRealTimeThread(function()
		for _, import_item in ipairs(import_items) do
			local err = self:ImportAndExport(import_item, false)
			if err then
				errors[import_item] = err
			end
		end
		Wakeup(waiting_thread)
	end)
	while IsValidThread(work_thread) do
		WaitWakeup(100)
	end
	
	GedSetUiStatus("importing")
	ResumeFileSystemChanged("Import")
	return errors, self.log_items
end

function SIE_Root:ImportAndExportAll(root, prop_id, ged)
	local candidates = self:ImportAndExportAllPresetList()
	self.imported_maps = {}
	local errors = self:ImportByList(candidates, ged)
	self.imported_maps = false
	local err = next(errors) and errors[next(errors)]
	if ged then
		self:ImportReport(ged, err)
	end
end

function SIE_ImportItem:GetEntityPath()
	return GetAssetsPath(self:GetSaveIn(), "Entities/" .. self.Entity .. ".entjson")
end

local function EntitySpecPathToEntity(entity_spec)
	return GetAssetsPath(entity_spec:GetSaveIn(), "Entities/" .. entity_spec.id .. ".entjson")
end

local function GetEntityPersistBySpec(entity_spec)
	local entPath = EntitySpecPathToEntity(entity_spec)
	if not io.exists(entPath) then
		return false
	end
	local entity = SceneDesc.LoadEntityPersist(entPath)()
	return entity
end

local function SyncEntitySpecWithEntityPersist(entity_spec, entity, log)
	log("Syncing art spec with entity")
	
	entity.strPath = EntitySpecPathToEntity(entity_spec)

	local meshes = entity.meshDescriptions
	local mesh_specs = entity_spec:GetSpecSubitems("MeshSpec", not "inherit")

	-- remove old meshes
	for _, mesh_name in ipairs(table.map(meshes, "id")) do
		if not mesh_specs[mesh_name] then
			log("Removing mesh '%s' because it can't be found in ArtSpec", mesh_name)
			table.remove(meshes, table.find(meshes, "id", mesh_name))
		end
	end

	for _, spec in pairs(mesh_specs) do
		local mesh = table.find_value(meshes, "id", spec.name)
		if not mesh then
			log("New mesh '%s'", spec.name)
			mesh = {}
			table.insert(meshes, mesh)
		end
		mesh.id = spec.name
		local old_lods = mesh.lods or {}
		mesh.lods = {}
		for idx = 0, #spec.lod_limits - 1 do
			local lod = table.find_value(old_lods, "idx", idx)
			if not lod then
				lod = {}
				log("New lod '%s' mesh '%s'", idx, spec.name)
			end
			table.insert(mesh.lods, lod)
			lod.idx = idx
			lod.mesh = lod.mesh or ""
			lod.distance = lod.distance or 0
			lod.material = lod.material or ""
		end
		if #mesh.lods ~= #old_lods then
			log("Lods added/removed: %i", #mesh.lods - #old_lods)
		end
	end

	local states = entity.states
	local state_specs = entity_spec:GetSpecSubitems("StateSpec", not "inherit")

	-- remove old states
	for _, state_name in ipairs(table.map(states, "name")) do
		if not state_specs[state_name] then
			log("Removing state '%s' because it can't be found in ArtSpec", state_name)
			table.remove(states, table.find(states, "name", state_name))
		end
	end

	--Generate/update new states
	for _, spec in pairs(state_specs) do
		local state = table.find_value(states , "name", spec.name)
		if not state then
			log("New state", spec.name)
			state = {}
			table.insert(states, state)
		end

		state.name = spec.name
		state.mesh_ref = spec.mesh
	end

	-- remove old masks
	local masks = entity.animMasks
	local mask_specs = entity_spec:GetSpecSubitems("MaskSpec", not "inherit")
	for _, mask_name in ipairs(table.map(masks, "id")) do
		if not mask_specs[mask_name] then
			log("Removing mask '%s' because it can't be found in ArtSpec", mask_name)
			table.remove(masks, table.find(masks, "id", mask_name))
		end
	end
	--Generate/update new masks
	for _, spec in pairs(mask_specs) do
		local mask = table.find_value(masks , "id", spec.name)
		if not mask then
			log("New mask", spec.name)
			mask = {}
			table.insert(masks, mask)
		end

		mask.id = spec.name
	end


	
	entity.inherits = {}
	local parent_spec = EntitySpecPresets[entity_spec.inherit_entity]
	if parent_spec then
		local inherited_meshes = parent_spec:GetSpecSubitems("MeshSpec", "inherit")
		for _, mesh in sorted_pairs(inherited_meshes) do
			table.insert(entity.inherits, {
				entity = entity_spec.inherit_entity,
				mesh_ref = mesh.name,
			})
		end
	end
	

	log("Sync done.")
end

function SIE_Root:LoadAndSyncEntityPersist(entity_name)
	local entity_spec = self:GetEntitySpec(entity_name)
	if not entity_spec then
		self:Log("Entity not found in ArtSpec %s", entity_name)
		return 
	end

	local entity = GetEntityPersistBySpec(entity_spec)
	if not entity then
		self:Log("Could not load entity persist by name %s; Creating a new entity", entity_name)
		entity = {
			strPath = EntitySpecPathToEntity(entity_spec),
			meshDescriptions = {},
			states = {},
			animMasks = {},
		}
	end

	SyncEntitySpecWithEntityPersist(entity_spec, entity, function(...) self:Log(...) end)
	return entity
end

function SIE_Root:ImportAndExport(preset, ged)
	self.touched_files = {}

	local err = preset:CheckImportStatus(self)
	if err then
		if ged then
			ged:ShowMessage("Result: Failed!", string.format("Cannot import %s, %s", preset.id, err))
		end
		return err
	end

	if ged then
		self.log_items = false
	end
	self:FileTouched(preset.ScenePath)
	local spec = EntitySpecPresets[preset.Entity] or false
	if spec then
		local file = spec:GetSavePath()
		self:FileTouched(file)
	end
	self:FileTouched(preset:GetSavePath())

	local ok, err = sprocall(function()
		return preset:Import(self)
	end)

	if ged then
		if err then
			self:Log("<color 255 0 0>Failed! %s</color>", err)
		else
			self:Log("<color 0 255 0>OK!</color>")
		end
		ged:ShowMessage("Result: " .. (err or "OK!"), table.concat(self.log_items, "\n"))
	end

	if not err then
		self.touched_import_items[preset] = self.touched_files
	else
		self.touched_import_items[preset] = false
	end
	self.touched_files = false

	return err
end

function SIE_Root:RebuildSceneDesc(scene_userdata, scene_path)
	self.scene:RebuildSceneDesc(scene_userdata, scene_path)
	self.importstatus_cache = {}
end

function SIE_Root:SetScene(scene)
	assert(IsKindOf(scene, "SIE_Scene"))
	self.scene = scene
end

function OnMsg.GedOpened(ged_id)
	local conn = GedConnections[ged_id]
	if not conn then return end
	if conn.app_template == "SceneImportEditor" then
		local import = conn:ResolveObj("Importer") or SIE_Root:new()
		conn:BindObj("Importer", import)
		conn:rfnBindFilterObj("root", "SelectedPreset", import)
		import:RebindAll(conn)
		
		local time = GetPreciseTicks()
		SIE_ImportItem:SyncImportItemsWithArtSpec()
		SIE_ImportItem:SortPresets()
		PopulateParentTableCache(Presets.SIE_ImportItem)
		DebugPrintNL("Generating entities took", GetPreciseTicks() - time, "ms")
	end
end

function SIE_Root:TryReset() -- we don't reset that filter

end

function SIE_Root:SetCurrentScenePath(scene_path)
	GedSetUiStatus("loading", "Loading scene...")
	local scene = false
	if scene_path and scene_path ~= "" then
		scene_path = NormalizeScenePath(scene_path)
		local err = false
		err, scene = SceneDesc.Load(scene_path)
		if err then
			GedSetUiStatus("loading")
			return err
		end
	end
	self:RebuildSceneDesc(scene, scene_path)

	ObjModified(self)
	local ged = self:LocateGed()
	if ged then
		local import_items = ImportItemsFromSelection(ged, ged:ResolveObj("SelectedPreset"))
		for _, import_item in ipairs(import_items) do
			ObjModified(import_item)
		end
	end

	GedSetUiStatus("loading")
end

function SIE_Root:GetCurrentScenePath()
	return self.scene.ScenePath
end

function SIE_Root:IsMarkedInCurrentScenePath(import_item)
	local current_scene = self:GetCurrentScenePath()
	return current_scene ~= "" and NormalizeScenePath(import_item.ScenePath) == current_scene
end

function SIE_Root:GuessAndAutoSetFilter()
	local scene_path = self.scene.ScenePath
	local entities = {}
	local path = SIE_ImportItem:ConvertScenePathToRelative(scene_path)
	if (path and path ~= "") or scene_path ~= "" then
		local candidates = {}
		ForEachPreset("SIE_ImportItem", function(preset)
			if (path ~= "" and preset.ScenePath == path) or (scene_path ~= "" and preset.ScenePath == scene_path) then
				entities[preset.Entity] = true
			end
		end)
	end

	local import_items = self:ImportAndExportAllPresetList()
	for _, item in ipairs(import_items) do
		if not IsKindOf(item, "SIE_ImportItem_Mask") then 
			entities[item.Entity] = true
		end
	end
	self:SetEntity(table.concat(table.keys(entities), ", ")) -- Empty space or we could get a long word that we can't render
	ObjModified(self)
	ObjModified(Presets.SIE_ImportItem)
end

function Ged_SIE_ImportSceneNode(ged, selection)
	local importer = SIE_ImportItem.LocateImporter(ged)
	if not importer then
		return
	end
	local node = ged:ResolveObj("SelectedNode")
	if not node then return end
	local nodes = IsKindOf(node, "GedMultiSelectAdapter") and node.__objects or { node }
	local root, errors = ged:ResolveObj("root")
	CreateRealTimeThread(function()
		for _, node in ipairs(nodes) do
			local err = node:ImportAsSelector(root, "none", ged)
			if err then
				errors = table.create_add(errors, err)
			end
		end
		if errors then
			ged:ShowMessage("Error", table.concat(errors, "\n"))
		end
	end)
end

function Ged_SIE_LocateFile_Prop(root, obj, prop_id, ged)
	ged:LocateFile(obj:GetProperty(prop_id))
end

function Ged_SIE_ImportPrototype(ged, selection)
	local importer = SIE_ImportItem.LocateImporter(ged)
	if not importer then
		return
	end
	CreateRealTimeThread(function()
		local proto = ged:ResolveObj("SelectedGlobal")
		if not proto then return end
		local protos = IsKindOf(proto, "GedMultiSelectAdapter") and proto.__objects or { proto }
		local root, errors = ged:ResolveObj("root")
		for _, proto in ipairs(protos) do
			local err = proto:ImportAsImportItem(root, "none", ged)
			if err then
				errors = table.create_add(errors, err)
			end
		end
		if errors then
			ged:ShowMessage("Error", table.concat(errors, "\n"))
		end
	end)
end

function OpenSceneImportEditor(fbx_path)
	CreateRealTimeThread(function()		
		print("Opening editor")
		local conn = OpenPresetEditor("SIE_ImportItem")

		local importer = conn:ResolveObj("Importer") or SIE_Root:new()
		conn:BindObj("Importer", importer)
		importer:SetCurrentScenePath(fbx_path)
		importer:GuessAndAutoSetFilter()
		
		return false, conn, importer
	end)
end

function GedOpenSceneImportEditor(ged, fbx_path)
	OpenSceneImportEditor(fbx_path)
end

DefineClass.SIE_NodeFilter = {
	__parents = { "GedFilter" },
	properties = {
		{ id = "hide_marked", editor = "bool", default = false },
		{ id = "hide_unmarked", editor = "bool", default = false },
	},
}

function SIE_NodeFilter:FilterObject(object)
	if not IsKindOf(object, "SIE_Node") then
		return true
	end
	if string.match(object.name , "^#.*") then
		return false
	end
	local hide_marked = self:GetProperty("hide_marked")
	local hide_unmarked = self:GetProperty("hide_unmarked")
	if hide_marked or hide_unmarked then
		local importer, ged = SIE_ImportItem:LocateImporter()
		local import_items = ImportItemsFromSelection(ged, ged:ResolveObj("SelectedPreset"))

		local found_selector = false
		for _, import_item in ipairs(import_items) do
			ZipTraverse(importer.scene.nodes, import_item, function(node, selector)
				if node == object then
					found_selector = selector
					return "break"
				end
			end)
		end
		
		if (hide_marked and found_selector) or (hide_unmarked and not found_selector) then
			return false
		end
	end
	return true
end

DefineClass.SIE_ProtoFilter = {
	__parents = {"GedFilter"},
}

function SIE_ProtoFilter:FilterObject(object)
	if not IsKindOf(object, "SIE_Prototype") then
		return true
	end
	if string.match(object.name , "^#.*") then
		return false
	end

	return true
end

if FirstLoad then
	FbxReloadQueue = {}
	FbxReloadThread = false
end
function ReloadFbxFile(file, change)
	local os_path = NormalizeScenePath(file)
	if not table.find(FbxReloadQueue, os_path) then
		table.insert(FbxReloadQueue, os_path)
	end
	if not FbxReloadThread or not IsValidThread(FbxReloadThread) then
		FbxReloadThread = CreateRealTimeThread(function()
			Sleep(50)
			while #FbxReloadQueue >= 1 do
				local to_reload = FbxReloadQueue[1]
				table.remove(FbxReloadQueue, 1)

				local importer, ged = SIE_ImportItem:LocateImporter()
				if importer then
					local same_file = importer:GetCurrentScenePath() == to_reload
					if same_file then
						local result = ged:WaitQuestion("Reload?", "Reload " .. to_reload .. "?", "Yes", "No")
						if result == "ok" then
							print("Reloading", to_reload)
							importer:SetCurrentScenePath(to_reload)
						end
					end
				end

				Sleep(10)
			end
		end)
	end
end

function GedPresetTree_SceneImport(obj, filter, format)
	return GedPresetTree(obj, filter, "<EditorView>", function(group, displayed_in_group)
		local group_name = group[1].group
		local ent = EntitySpecPresets[group_name]
		local save_in = ""
		do
			local first_save_in = ent and ent:GetSaveIn()
			if first_save_in and first_save_in ~= "" then
				save_in = "<color 128 128 128> - " .. first_save_in
			end
		end
		return string.format("%s <color 75 105 198>(%d)%s", group_name, displayed_in_group, save_in)
	end)
end
