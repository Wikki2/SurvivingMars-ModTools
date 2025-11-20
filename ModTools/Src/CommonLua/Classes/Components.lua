local function not_attached(obj)
	return not obj:GetParent()
end

--[[@@@
@class ComponentAttach
Objects inheriting this class can attach other objects or be attached to other objects
--]]

DefineClass.ComponentAttach = {
	__parents = { "CObject" },
	flags = { cofComponentAttach = true },
	properties = {
		{ category = "Child", id = "AttachOffset",   name = "Attached Offset",  editor = "point",  default = point30, no_edit = not_attached, dont_save = true },
		{ category = "Child", id = "AttachAxis",     name = "Attached Axis",    editor = "point",  default = axis_z,  no_edit = not_attached, dont_save = true },
		{ category = "Child", id = "AttachAngle",    name = "Attached Angle",   editor = "number", default = 0,       no_edit = not_attached, dont_save = true, min = -180*60, max = 180*60, slider = true, scale = "deg" },
		{ category = "Child", id = "AttachSpotName", name = "Attached At",      editor = "text",   default = "",      no_edit = not_attached, dont_save = true, read_only = true },
		{ category = "Child", id = "Parent",         name = "Attached To",      editor = "object", default = false,   no_edit = not_attached, dont_save = true, read_only = true },
		{ category = "Child", id = "TopmostParent",  name = "Topmost Parent",   editor = "object", default = false,   no_edit = not_attached, dont_save = true, read_only = true },
		{ category = "Child", id = "AngleLocal",     name = "Local Angle",      editor = "number", default = 0,       no_edit = not_attached, dont_save = true, min = -180*60, max = 180*60, slider = true, scale = "deg" },
		{ category = "Child", id = "AxisLocal",      name = "Local Axis",       editor = "point",  default = axis_z,  no_edit = not_attached, dont_save = true },
	},
}

ComponentAttach.SetAngleLocal = CObject.SetAngle
ComponentAttach.SetAxisLocal = CObject.SetAxis

----

local collider_flags, collider_kinds, collider_masks
local function InitColliderData()
	if collider_flags then return end
	collider_flags, collider_kinds, collider_masks = {}, {}, {}
	for name, value in pairs(const) do
		if type(value) == "number" then
			if string.starts_with(name, "cm") then
				if IsPowerOf2(value) then
					collider_flags[LastSetBit(value)] = name
				end
				collider_masks[name] = value
			elseif string.starts_with(name, "ck") then
				collider_kinds[#collider_kinds + 1] = { value = value, name = name }
			end
		end
	end
	table.sortby_field(collider_kinds, "name")
end

function GetColliderFlags()
	InitColliderData()
	return collider_flags
end
function GetColliderKinds()
	InitColliderData()
	return collider_kinds
end
function GetColliderMasks()
	InitColliderData()
	return collider_masks
end

local function NoCollider(self) return self:GetComponentFlags(const.cofComponentCollider) == 0 end

AppendClass.CObject = {
	properties = {
		{ category = "Collider", id = "AllowedMask",    name = "Allowed Colliders", editor = "flags",  items = GetColliderFlags, default = const.cmAllAllowed, ignore_nameless = true, no_edit = NoCollider, dont_save = NoCollider },
		{ category = "Collider", id = "CollidersCount", name = "Colliders Count",   editor = "number", default = 0, dont_save = true, read_only = true, no_edit = NoCollider },
	},
	GetAllowedMask = collision.GetAllowedMask,
	SetAllowedMask = collision.SetAllowedMask,
}
	
DefineClass.ComponentCollider = {
	__parents = { "CObject" },
	flags = { cofComponentCollider = true },
	properties = {
		{ category = "Collider", id = "AllowedMask",    name = "Allowed Colliders", editor = "flags", items = GetColliderFlags, default = const.cmAllAllowed, ignore_nameless = true },
		{ category = "Collider", id = "CollidersCount", name = "Colliders Count",   editor = "number", items = GetColliderFlags, default = 0, dont_save = true, read_only = true },
		{ category = "Collider", id = "HasOpenMeshes",  name = "Hash Open Meshes",  editor = "bool", default = false, dont_save = true, read_only = true },
	},
	ChangeAllowedMask = collision.ChangeAllowedMask,
	GetCollidersCount = collision.GetCollidersCount,
	GetCollisionBBox = collision.GetCollisionBBox,
	GetCollisionMask = collision.GetCollisionMask,
	GetEntityCollisionBBox = collision.GetEntityCollisionBBox,
	GetEntityCollisionMask = collision.GetEntityCollisionMask,
	Collide = collision.CollideObj,
	GetHasOpenMeshes = collision.HasOpenMeshes,
}

if const.CollidersPerObject > 0 then -- CollidersPerObject isn't a hard limit, just the expected count. Zero however means that the collider system isn't used.
	for i=1,12 do
		local function no_edit(self)
			return self:GetCollidersCount() < i
		end
		local function show(self)
			local entity = self:GetEntity() or ""
			local show = entity ~= "" and (hr.ShowColliders ~= -1 or hr.ShowCollidersEntity ~= entity or hr.ShowCollidersIdx ~= (i - 1))
			if show then
				hr.ShowColliders = -1
				hr.ShowCollidersEntity = entity
				hr.ShowCollidersIdx = i - 1
			else
				hr.ShowColliders = 0
				hr.ShowCollidersEntity = ""
				hr.ShowCollidersIdx = -1
			end
		end
		table.iappend(ComponentCollider.properties, {
			{ category = "Collider", id = "ColliderMask" .. i, name = "Collider Mask " .. i, editor = "flags",  items = GetColliderFlags, default = const.cmDefaultObject, dont_save = true, read_only = true, no_edit = no_edit, ignore_nameless = true },
			{ category = "Collider", id = "ColliderKind" .. i, name = "Collider Kind " .. i, editor = "choice", items = GetColliderKinds, default = const.ckInvalid, dont_save = true, read_only = true, no_edit = no_edit, buttons = {{ name = "Show", func = show}} },
		})
		ComponentCollider["GetColliderMask" .. i] = function(self)
			return collision.GetCollisionMask(self, i - 1)
		end
		ComponentCollider["GetColliderKind" .. i] = function(self)
			return collision.GetColliderKind(self, i - 1)
		end
	end
end

function ComponentCollider:AsyncCheatCollision()
	local entity = self:GetEntity() or ""
	local mask = self:GetAllowedMask()
	local show = entity ~= "" and (hr.ShowColliders ~= mask or hr.ShowCollidersEntity ~= entity)
	if show then
		hr.ShowColliders = self:GetAllowedMask()
		hr.ShowCollidersEntity = entity
	else
		hr.ShowColliders = 0
		hr.ShowCollidersEntity = ""
	end
	hr.ShowCollidersIdx = -1
end

----

DefineClass.StripComponentAttachProperties = {
	__parents = { "ComponentAttach" },
	properties = {
		{ id = "AttachOffset",   },
		{ id = "AttachAxis",     },
		{ id = "AttachAngle",    },
		{ id = "AttachSpotName", },
		{ id = "Parent",         },
	},
}

function ComponentAttach:GetAttachSpotName()
	local parent = self:GetParent()
	return parent and parent:GetSpotName(self:GetAttachSpot())
end

DefineClass.ComponentCustomData = {
	__parents = { "CObject" },
	flags = { cofComponentCustomData = true },
	-- when inheriting ComponentCustomData from multiple parents you have to:
	-- 1. review if its use is not conflicting
	-- 2. add member CustomDataType = "<class-name>" to suppress the class system error
	
	GetCustomData = _GetCustomData,
	SetCustomData = _SetCustomData,
	GetCustomString = _GetCustomString,
	SetCustomString = _SetCustomString,
}

DefineClass.ComponentProcRendering = {
	__parents = { "CObject" },
	flags = { cofComponentProcRendering = true },
}

if Platform.developer then
function OnMsg.ClassesPreprocess(classdefs)
	for name, class in pairs(classdefs) do
		if table.find(class.__parents, "ComponentCustomData") then
			if not class.CustomDataType then
				class.CustomDataType = name
			end
		end
	end
end
end

function SpecialOrientationItems()
	local SpecialOrientationNames = { "soTerrain", "soTerrainLarge", "soFacing", "soFacingY", "soFacingVertical", "soVelocity", "soZOffset", "soTerrainPitch", "soTerrainPitchLarge" }
	table.sort(SpecialOrientationNames)
	local items = {}
	for i, name in ipairs(SpecialOrientationNames) do
		items[i] = { text = name, value = const[name] }
	end
	table.insert(items, 1, { text = "", value = const.soNone })
	return items
end

DefineClass.ComponentExtraTransform = {
	__parents = { "CObject" },
	flags = { cofComponentExtraTransform = true },
	properties = {
		{ id = "SpecialOrientation", name = "Special Orientation", editor = "choice", default = const.soNone, items = SpecialOrientationItems },
	},
}

DefineClass.ComponentInterpolation = {
	__parents = { "CObject" },
	flags = { cofComponentInterpolation = true },
}

DefineClass.ComponentCurvature = {
	__parents = { "CObject" },
	flags = { cofComponentCurvature = true },
}

DefineClass.ComponentAnim = {
	__parents = { "CObject" },
	flags = { cofComponentAnim = true },
	properties = {
		{ category = "Anim Component", id = "InheritedEntitiesList", name = "Inherited Entities", editor = "string_list", default = false, read_only = true, dont_save = true, arbitrary_value = true},
	},
}

local function anims_combo(self)
	local anims = GetStates(self)
	table.sort(anims)
	table.insert(anims, 1, "")
	return anims
end

for i=1,const.MaxAnimChannels do
	local props = {
		{ id = "AnimText",         name = "Anim",              editor = "choice", default = "", items = anims_combo, buttons = {{"Reset", "ResetAnim"}} },
		{ id = "AnimSpeed",        name = "Anim Speed",        editor = "number", default = const.AnimSpeedScale, min = 0, max = const.MaxAnimSpeed, exponent = 2, slider = true },
		{ id = "AnimWeight",       name = "Anim Weight",       editor = "number", default = const.AnimWeightScale, min = 0, max = const.MaxAnimWeight, exponent = 2, slider = true },
		{ id = "AnimMaskName",     name = "Anim Mask",         editor = "choice", default = "", items = function(self) return ToCombo(self:GetAnimMasks(), "") end },
		{ id = "AnimMaskInverse",  name = "Anim Mask Inverse", editor = "bool",   default = false, read_only = true, },
		{ id = "AnimDurationChnl", name = "Anim Duration",     editor = "number", default = 0, read_only = true },
		{ id = "AnimStepChnl",     name = "Anim Step",         editor = "number", default = 0, read_only = true },
		{ id = "AnimLooping",      name = "Anim Looping",      editor = "bool",   default = false, read_only = true, },
		{ id = "AnimStatic",       name = "Anim Static",       editor = "bool",   default = false, read_only = true, },
	}
	for _, prop in ipairs(props) do
		local setter, getter = "Set" .. prop.id, "Get" .. prop.id
		prop.id = prop.id .. i
		prop.category = "Anim Component"
		prop.name = "[" .. i .. "] " .. prop.name
		prop.dont_save = true
		table.insert(ComponentAnim.properties, prop)
		if not prop.read_only then
			ComponentAnim[setter .. i] = function(self, value)
				self[setter](self, i, value)
			end
		end
		ComponentAnim[getter .. i] = function(self)
			return self[getter](self, i)
		end
	end
end

function ComponentAnim:ResetAnim(_, prop_id)
	self:SetProperty(prop_id, self:GetProperty(prop_id))
end

local InvalidStateName = const.InvalidStateName
function ComponentAnim:GetAnimText(i)
	local anim = self:GetAnim(i) or -1
	local name = anim ~= -1 and GetStateName(anim) or InvalidStateName
	return name ~= InvalidStateName and name or ""
end
function ComponentAnim:SetAnimText(i, anim)
	anim = anim or ""
	if anim ~= "" then
		self:SetAnim(i, anim, 0, -1, self:GetAnimSpeed(i), self:GetAnimWeight(i))
	elseif i == 1 then
		self:SetState(0)
	else
		self:ClearAnim(i)
	end
end
function ComponentAnim:GetAnimLooping(i)
	return self:IsAnimLooping(i)
end
function ComponentAnim:GetAnimStatic(i)
	return self:IsStaticAnim(self:GetAnim(i))
end
function ComponentAnim:GetInheritedEntitiesList()
	return table.keys(GetInheritedEntities(self), true)
end
function ComponentAnim:GetAnimDurationChnl(i)
	return self:GetAnimDuration(self:GetAnim(i))
end
function ComponentAnim:GetAnimStepChnl(i)
	return self:GetStepLength(self:GetAnim(i))
end

function ComponentAnim:SetAnimMaskName(channel, name)
	self:SetAnimMask(channel, name or "", self:GetAnimMaskInverse(channel))
end

function ComponentAnim:GetAnimMaskName(channel)
	return self:GetAnimMask(channel) or ""
end

function ComponentAnim:GetAnimMaskInverse(channel)
	return (self:GetAnimFlags(channel) & const.eInverseAnimMask) ~= 0
end

function ComponentAnim:SetAnimMaskInverse(channel, inverse)
	self:SetAnimMask(channel, self:GetAnimMask(channel), inverse)
end

----

DefineClass.ComponentSound = {
	__parents = { "CObject" },
	flags = { cofComponentSound = true },
	properties = {
		{ category = "Sound", id = "SoundBank",     name = "Bank",     editor = "preset_id",  default = "", preset_class = "SoundPreset", dont_save = true },
		{ category = "Sound", id = "SoundType",     name = "Type",     editor = "preset_id",  default = "", preset_class = "SoundTypePreset", dont_save = true, read_only = true },
		{ category = "Sound", id = "Sound",         name = "Sample",   editor = "text",       default = "", dont_save = true, read_only = true },
		{ category = "Sound", id = "SoundDuration", name = "Duration", editor = "number",     default = -1, dont_save = true, read_only = true },
		{ category = "Sound", id = "SoundHandle",   name = "Handle",   editor = "number",     default = -1, dont_save = true, read_only = true },
	},
}

function ComponentSound:GetSoundBank()
	local sname, sbank, stype, shandle, sduration, stime = self:GetSound()
	return sbank or ""
end
function ComponentSound:GetSoundType()
	local sname, sbank, stype, shandle, sduration, stime = self:GetSound()
	return stype or ""
end
function ComponentSound:GetSoundHandle()
	local sname, sbank, stype, shandle, sduration, stime = self:GetSound()
	return shandle or -1
end
function ComponentSound:GetSoundDuration()
	local sname, sbank, stype, shandle, sduration, stime = self:GetSound()
	return sduration or -1
end