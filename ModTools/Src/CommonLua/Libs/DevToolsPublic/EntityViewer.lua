-- TODO Move file - HGL must not do this file.
if Platform.cmdline then return end

DefineClass.EV_DummyTextItem =
{
	__parents = { "PropertyObject" },
	properties = {},
	itemtext = "None",
	parent = false,
}

DefineClass.EV_Spot =
{
	__parents = { "PropertyObject" },
	properties = {
		{ id = "bone", editor = "text" },
		{ id = "name", editor = "text" },
	},
	bone = "", 
	name = "",
	itemtext = "",
	parent_state = false,
}

function EV_Spot:OnEditorSelect(selected, ged)
	local root = ged:ResolveObj("root")
	if selected then
		root.obj:Attach( root.spotObj, root.obj:GetSpotBeginIndex( EntitySpots[self.name] ))
		root.spotText:SetText(self.name)
		root.obj:Attach( root.spotText, root.obj:GetSpotBeginIndex( EntitySpots[self.name] ))
		root.spotText:SetEnumFlags(const.efVisible)
		root.spotObj:SetEnumFlags(const.efVisible)
	else
		root.spotText:Detach()
		root.spotObj:Detach()
		root.spotText:ClearEnumFlags(const.efVisible)
		root.spotObj:ClearEnumFlags(const.efVisible)
	end
end

DefineClass.EV_Surfaces =
{
	__parents = { "PropertyObject" },
	properties = {
		{ id = "surfacetype", editor = "text" },
	},
	surfacetype = "",
	es_index = -1,
	itemtext = "",
	parent_state = false,
}

function EV_Surfaces:OnEditorSelect(selected, ged)
	if selected then
		hr.ShowSurfaces = 1
		hr.ShowSurfacesType = self.surfacetype
	else
		hr.ShowSurfaces = 0
	end
end

----

DefineClass.EV_Collider =
{
	__parents = { "PropertyObject" },
	properties = {
		{ id = "collider_mask", name = "Collider Mask", editor = "flags",  items = GetColliderFlags, ignore_nameless = true },
		{ id = "collider_kind", name = "Collider Kind", editor = "choice", items = GetColliderKinds },
	},
	collider_mask = const.cmDefaultObject,
	collider_kind = const.ckInvalid,
	collider_entity = "",
	collider_idx = -1,
	itemtext = "",
	parent_state = false,
}

function EV_Collider:OnEditorSelect(selected, ged)
	if selected then
		hr.ShowColliders = -1
		hr.ShowCollidersEntity = self.collider_entity
		hr.ShowCollidersIdx = self.collider_idx
	else
		hr.ShowColliders = 0
		hr.ShowCollidersEntity = ""
		hr.ShowCollidersIdx = -1
	end
end

DefineClass.EV_Moment =
{
	__parents = { "PropertyObject" },
	properties = {
		{ id = "type", editor = "text", default = ""},
		{ id = "time", editor = "number", default = 0},
	},
	itemtext = "", 
	parent_state = false, 
	
	Getitemtext = function(self)
		return self.time .. " | " .. self.type
	end
}

function EV_Moment:OnEditorSelect(selected, ged)
	local root = ged:ResolveObj("root")
	root.obj:SetAnimSpeed(1,0)
	root.obj:SetAnimPhase(1, self.time)
end


local function FileNameFromPath(path)
	path = string.gsub( path, "\\","/")
	path = string.gsub(path, "([^/]+)/", "")
	if path == "" then
		return false
	else
		return path
	end
end

function EV_LocateFile(parent_editor, obj, property)
	local filepath = obj[property]
	if filepath then
		LocateFile(filepath)
	end
end

function EV_OpenFile(parent_editor, obj, property, ged)
	ged:OpenFile(obj[property])
end


local maps_buttons = {
	{name = "View", func = "OpenTextureViewer"},
	{name = "Alpha", func = "OpenTextureViewerAlpha"},
	{name = "Locate", func = "EV_LocateFile"},
	{name = "InGame", func = "OpenTextureViewerIngame"},
}

local if_not_set = function(obj, prop_id)
	return not obj[prop_id.id] or obj[prop_id.id] == ""
end

DefineClass.EV_Material =
{
	__parents = { "PropertyObject" },
	properties = {
		{ name = "Filename", id = "filename", editor = "text", default = "", buttons = {{name = "Open", func = "EV_OpenFile"}, { name = "Locate", func = "EV_LocateFile"}} },
		{ name = "Dust map", id = "Dust", editor = "text", default = "", no_edit = if_not_set, buttons = maps_buttons },
	},
	parent = false,
	itemtext = "",
	index = false,

	Create = function(self, name, index, sub_material, parent)
		self.parent = parent
		self.filename = "Materials/".. name
		self.index = index
		if not sub_material then
			self.itemtext = FileNameFromPath(name)
		else
			self.itemtext = "SubMaterial "..tostring(sub_material)
		end
	end
}

function EV_Material.new(class, obj)
	obj = obj or {}
	for i,prop_meta in ipairs(class.properties) do
		local value = obj[prop_meta.id]
		if not value then
			goto continue
		end
		if prop_meta.type_info:GetName():find("TResRef") then
			obj[prop_meta.id] = ResourceManager.GetResourcePath(value:GetID())
		end
		::continue::
	end
	return setmetatable(obj, class)
end

function OnMsg.ClassesGenerate(classdefs)
	local material_properties = GetPropertiesForTypeInfo(TypeInfo.GetByName("Material"))
	for _,prop in ipairs(material_properties) do
		prop.read_only = true
	end
	table.iappend(classdefs.EV_Material.properties, material_properties)
end

DefineClass.EV_State =
{
	__parents = { "PropertyObject" },
	properties = {
		-- Misc
		{ id = "name", editor = "text", default = "" },
		{ id = "duration", editor = "number", default = 0, read_only = true},
		{ id = "errorstate", editor = "bool", default = false, no_edit = true },
		
		-- Files
		{ id = "anim_file", name = "Anim File", editor = "text", default = "", category = "Files", buttons = {{name = "Open", func = "EV_OpenFile"}, {name = "Locate", func = "EV_LocateFile"}}},
		{ id = "ent_file", name = "Ent File", editor = "text", default = "", category = "Files", buttons = {{name = "Open", func = "EV_OpenFile"}, {name = "Locate", func = "EV_LocateFile"}}},
	},	
	entity = "",
	obj = false,
	itemtext = "",
	parent = false,
	parent_mesh = false,

	MarkErrorState = function (self) return self.errorstate and " *" or "" end,
}

function EV_State:Create(entity, obj, state, parent_item, parent_mesh)
	assert(HasState(entity, state))
	self.entity = entity
	self.parent = parent_item
	self.parent_mesh = parent_mesh
	self.name = state
	self.obj = obj
	local modifier = GetStateSpeedModifier(self.entity, GetStateIdx(self.name))
	self.duration = MulDivRound(GetAnimDuration(entity, EntityStates[state]), modifier, 1000)

	self.ent_file = GetEntityFile(entity)

	local anim_file = GetStateAnimFile(entity,  EntityStates[state])
	if anim_file ~= "" then
		self.anim_file = "Animations/"..anim_file
	else
		self.anim_file = "no anim (static mesh)"
	end
	
	self.errorstate = obj:IsErrorState(GetStateIdx(state))
	self.itemtext = self.name .. self:MarkErrorState()
	self.SMTime = 0
	self.SMSound = false
	
	local spots_root_item = EV_DummyTextItem:new{itemtext = "Spots", parent = false}
	self[#self+1] = spots_root_item
	local spbeg, spend = GetAllSpots(entity, state)
	for i = spbeg, spend do
		local sp = EV_Spot:new()
		sp.name = GetSpotName(entity, i)
		sp.bone = ""
		sp.itemtext = sp.name .. " | " .. " \""..sp.bone.."\""
		sp.parent_state = self
		table.insert(spots_root_item, sp)
	end

	local surfaces_root_item = EV_DummyTextItem:new{itemtext = "Surfaces", parent = false}
	self[#self+1] = surfaces_root_item
	for stype in pairs(EntitySurfaces) do
		if HasAnySurfaces(entity,EntitySurfaces[stype]) and not (stype == "All" or stype == "AllPass" or stype == "AllPassAndWalk") then
			local surfaces = EV_Surfaces:new()
			surfaces.surfacetype = stype
			surfaces.itemtext = stype
			surfaces.parent = surfaces_root_item
			table.insert(surfaces_root_item, surfaces)
		end
	end
	
	local colliders_root_item = EV_DummyTextItem:new{itemtext = "Colliders", parent = false}
	self[#self+1] = colliders_root_item
	local collider_cnt = collision.GetCollidersCount(entity)
	local ctype_to_name = {}
	for _, entry in ipairs(GetColliderKinds()) do
		ctype_to_name[entry.value] = entry.name
	end
	for i = 1,collider_cnt do
		local ctype = collision.GetColliderKind(entity, "idle", i - 1)
		local cmask = collision.GetCollisionMask(entity, "idle", i - 1)
		local collider = EV_Collider:new()
		collider.collider_kind = ctype
		collider.collider_mask = cmask
		collider.collider_entity = entity
		collider.collider_idx = i - 1
		collider.itemtext = ctype_to_name[ctype] or "unknown"
		collider.parent = colliders_root_item
		table.insert(colliders_root_item, collider)
	end

	local moments_root_item = EV_DummyTextItem:new{itemtext = "Moments", parent = false}
	self[#self+1] = moments_root_item
	local state_moments = GetStateMoments(entity,state)
	table.sortby_field(state_moments, "time")
	for i=1, #state_moments do
		local moment = EV_Moment:new()
		moment.type = state_moments[i]["type"]
		moment.time = state_moments[i]["time"]
		moment.ev_state = self
		moment.parent_state = self
		table.insert(moments_root_item, moment)
	end
end
	
function EV_State:PlayAnim(root, prop_id, ged)
	if not self.errorstate then
		root:PlayAnim(ged:ResolveObj("SelectedMesh"))
	end
end
	
function EV_State:OnEditorSelect(selected, ged)
	self.obj:SetRealtimeAnim(true)
	self.obj:SetState(self.name)
	self.anim_speed = self.obj:GetAnimSpeed(1)
	self.obj:TestState(1)
	ged:ResolveObj("root"):PlayAnim(nil, nil, ged)
	self.obj:SetForcedLOD(self.parent_mesh.lod)
end

function GetEntityMeshRefs(entity)
	local meshRefs = {}
	for _, stateName in ipairs(GetStates(entity)) do
		local stateIdx = EntityStates[stateName]
		local meshRef = GetStateMeshRef(entity, stateIdx)
		meshRefs[meshRef] = stateIdx
	end
	return meshRefs
end

function GetParentField(obj, field)
	while obj do
		local v = obj[field]
		if v then
			return v
		end
		obj = obj.parent
	end
	return nil
end

local ToPoint = function(vec, base)
	if vec:has_nan() then
		return point30
	end
	return point(math.floor(vec:x() * base), math.floor(vec:y() * base), math.floor(vec:z() * base))
end

DefineClass.EV_RenderMesh = {
	__parents = { "PropertyObject", "InitDone" },
	properties = {
		{ id = "Filename", editor = "text", read_only = true, default = "", category = "General" },
		{ id = "NumVertices", editor = "number", read_only = true, default = "", category = "General" },
		{ id = "NumIndices", editor = "number", read_only = true, default = "", category = "General" },
		{ id = "VertexSize", editor = "number", read_only = true, default = "", category = "General" },
		{ id = "DataSize", editor = "number", read_only = true, default = "", category = "General" },
		{ id = "Skeleton", editor = "text", read_only = true, default = "", category = "Skinning" },
		{ id = "MaxBonesPerVertex", editor = "number", read_only = true, default = "", category = "Skinning" },
		{ id = "MaxSkinDistance", editor = "number", float = true, read_only = true, default = "", category = "Skinning" },
		{ id = "Box", editor = "box", read_only = true, default =  false, category = "Bounding Box" },
		{ id = "BSCenter", name = "Center", editor = "point", read_only = true, default = point(-1, -1), category = "Bounding Sphere" },
		{ id = "BSRadius", name = "Radius", editor = "number", read_only = true, default = 0, category = "Bounding Sphere" },
	},
	itemtext = "None",
	parent = false,
}

function EV_RenderMesh:Init()
	local meshId = ResourceManager.GetResourceID(self.itemtext)
	local meshProps = GetRenderMeshProperties(meshId)
	
	for p, v in pairs(meshProps) do
		if table.find(self.properties, "id", p) then
			self[p] = v
		end
	end

	self.Filename = ResourceManager.GetResourcePath(meshId)

	self.Skeleton = meshProps.Skeleton and ResourceManager.GetResourcePath(meshProps.Skeleton) or ""
	self.Box = box(ToPoint(meshProps.Box:min(), guim), ToPoint(meshProps.Box:max(), guim))
	
	self.BSCenter = ToPoint(meshProps.Sphere:center(), guim)
	self.BSRadius = math.floor(meshProps.Sphere:radius() * guim)
end


DefineClass.EV_MeshRef = {
	__parents = { "PropertyObject", "InitDone" },
	properties = {},
	itemtext = "None",
	parent = false,
	stateIdx = false,
	lod = 0,
	
	name = function(self)
		return string.format("(%s) %s", self.lod, self.itemtext)
	end
}

function EV_MeshRef:Init()
	local entity = self:GetEntity()
	local obj = GetParentField(self, "obj")
	
	local states_root_item = { itemtext = "States", parent = self }

	for i=1, #ArtSpecConfig.ReturnAnimationCategories do
		local cat = ArtSpecConfig.ReturnAnimationCategories[i]
		local cat_states = GetStatesFromCategory(entity, cat)
		local cat_item
		for j=1, #cat_states do
			local cat_state = cat_states[j]
			local cat_state_idx = EntityStates[cat_state]
			if GetStateMeshRef(entity, cat_state_idx) == self.itemtext then
				local state_item = EV_State:new({	GedTreeCollapsedByDefault = true })
				state_item:Create(entity, obj, cat_state, cat_item, self)

				states_root_item[#states_root_item + 1] = state_item
			end
		end
	end
	
	table.sort(self, function(a, b) return CmpLower(a.itemtext, b.itemtext) end)
	table.insert(self, 1, states_root_item)
	
	local lodItem = EV_DummyTextItem:new{itemtext = "Lod " .. tostring(self.lod), parent = self }
	
	local meshesData = GetStateLODMeshData(entity, self.stateIdx, self.lod)
	for mi, md in ipairs(meshesData) do
		local meshMatItem = EV_DummyTextItem:new{itemtext = "Mesh Data "..tostring(mi-1), parent = lodItem }
		
		table.insert(meshMatItem, EV_RenderMesh:new{itemtext = md.mesh, parent = meshMatItem })
	
		local matID = ResourceManager.GetResourceID(md.material)
		local matRes = ResourceManager.GetResource(matID)
		local matRef = matRes:AsAnyRef()
		local mat = matRef() or {}
		local emat = EV_Material:new(mat)
		emat:Create(md.material, 0, false,  meshMatItem)
		table.insert(meshMatItem, emat)
		
		table.insert(lodItem, meshMatItem)
	end
	
	table.insert(self, lodItem)
end

function EV_MeshRef:GetEntity()
	return GetParentField(self, "entity")
end

function EV_MeshRef:OnEditorSelect(selected, ged)
	local root = ged:ResolveObj("root")
	if IsValid(root.obj) then
		if selected then
			root.obj:SetForcedLOD(self.lod)
		else
			root.obj:SetForcedLOD(const.InvalidLODIndex)
		end
	end
end


DefineClass.EntityViewerRoot = {
	__parents = {"InitDone" },
	
	spotObj = false,
	spotText = false,
	obj = false,
	entity = false,
	spotAttach = false,

	anim_speed = 1,
}

function EntityViewerRoot:Init(obj)
	self.spotObj = CreateOrientationProcMesh(obj)
	self.spotText = ProcText:new(nil, obj)
	self.obj = obj
	self.entity = obj:GetEntity()
	
	CreateRealTimeThread(function (obj)
		WaitNextFrame(2) -- wait camera switch to obtain proper cursor pos
		if not obj:IsValidPos() then
			local sizex, sizey = terrain.GetMapSize(obj)
			local posx, posy = GetTerrainCursor():xy()
			local border = 100 * guim
			posx = Clamp(posx, border, sizex - border)
			posy = Clamp(posy, border, sizey - border)
			obj:SetPos(point(posx, posy, GetWalkableZ(obj, posx, posy) + guim/10))
		end
		editor.ClearSel()
		editor.AddToSel({obj})
		local obj_center = obj:GetVisualPos() + point (0,0, obj:GetHeight()/2)
		cameraMax.SetCamera(obj_center - (camera.GetDirection()* obj:GetRadius()*2/1000), obj_center)
	end, obj)

	local mesh_refs = GetEntityMeshRefs(self.entity)
	for mr, si in pairs(mesh_refs) do
		local numLods = GetStateLODCount(self.entity, si)
		for l = 0,numLods-1 do
			local emr = EV_MeshRef:new({ itemtext = mr, stateIdx = si, parent = self, lod = l })
			table.insert(self, emr)
		end
	end
end

function EntityViewerRoot:Done()
	if IsValid(self.obj) then
		self.obj:SetForcedLOD(const.InvalidLODIndex)
	end
end

function EntityViewerRoot:PlayAnim(mesh)
	if self.anim_speed then
		if IsValid(self.obj) then
			if self.obj:TimeToAnimEnd() == 1 or self.obj:GetAnimSpeed() == 0 then
				self.obj:SetAnimSpeed(1, self.anim_speed)
				self.obj:SetState(self.obj:GetState(), 0, 0)
				self.obj:SetForcedLOD(mesh and mesh.lod or const.InvalidLODIndex)
			end
		end
	end
end
	
function EntityViewerRoot:AttachDetachAtSpot(ged)
	if self.spotAttach then
		self.spotAttach:Detach()
		DoneObject(self.spotAttach)
		self.spotAttach = false
		return
	end

	local state, spot
	local selected_object = ged:ResolveObj("SelectedObject")
	if selected_object:IsKindOf("EV_Spot") then
		spot = selected_object
		state = spot.parent_state
	else
		print("Please select a spot.")
		return
	end

	local classes = ClassDescendantsList("CObject")
	local class = ged:WaitUserInput("Choose object to attach", "", classes)
	if not class then
		return
	end

	self.spotAttach = PlaceObject(class, nil, self.obj)
	self.obj:Attach( self.spotAttach, self.obj:GetSpotBeginIndex(spot.name))
	self.attach_class = class
end

function CreateEntityViewer(obj)
	local root = EntityViewerRoot:new({}, obj)
	local ged = OpenGedApp("GedEntityViewer", root)
	return ged
end

local function DeleteRecursive(obj)
	for _,sub in ipairs(obj) do
		DeleteRecursive(sub)
	end
	if IsKindOf(obj, "InitDone") then
		obj:delete()
	end
end

function OnMsg.GedClosing(ged_id)
	local ged = GedConnections[ged_id]
	if ged.app_template == "GedEntityViewer" then
		local root_obj = ged:ResolveObj("root") 
		DeleteRecursive(root_obj)
	end
end
