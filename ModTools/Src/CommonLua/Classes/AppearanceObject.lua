DefineClass.AppearanceObjectPart = {
	__parents = { "CObject", "ComponentAnim", "ComponentAttach", "ComponentCustomData" },
	flags = { gofSyncState = true, cofComponentColorizationMaterial = true },
}

function GetDefaultAppearanceBody(body)
	if type(body) == "string" then
		return body
	elseif type(body) == "table" and next(body) then
		return body[1].value -- entry is { value = entity, weight = number }
	end
end

function ValidAnimationsCombo(character)
	local all_anims = character:GetStatesTextTable()
	
	local valid_anims = {}
	for _, anim in ipairs(all_anims) do
		if anim:sub(-1, -1) ~= "*" then
			table.insert(valid_anims, anim)
		end
	end
	
	return valid_anims
end

function OnMsg.EnumPlaceableObjects(callback) -- add to Place Objects tool
	ForEachPreset("AppearancePreset", function(preset)
		callback(preset.id, preset.id, "Common", "Units")
	end)
end

DefineClass.AppearanceObject = {
	__parents = { "Shapeshifter", "StripComponentAttachProperties", "ComponentAnim"},
	flags = { gofSyncStateParent = true, cofComponentColorizationMaterial = true },

	properties =
	{
		{ category = "Animation", id = "Appearance", name = "Appearance", editor = "preset_id", preset_class = "AppearancePreset", default = "" },
		{ category = "Animation", id = "anim", name = "Animation", editor = "dropdownlist", items = ValidAnimationsCombo, default = "idle" },
		{ category = "Animation Blending", id = "animWeight", name = "Animation Weight", editor = "number", slider = true, min = 0, max = const.AnimWeightScale, default = const.AnimWeightScale, help = string.format("%d means only Animation is played, 0 means only Animation 2 is played, %d means both animations are blended equally", const.AnimWeightScale, const.AnimWeightScale / 2) },
		{ category = "Animation Blending", id = "animBlendTime", name = "Animation Blend Time", editor = "number", min = 0, default = 0 },
		{ category = "Animation Blending", id = "anim2", name = "Animation 2", editor = "dropdownlist", items = function(character) local list = character:GetStatesTextTable() table.insert(list, 1, "") return list end, default = "" },
		{ category = "Animation Blending", id = "anim2BlendTime", name = "Animation 2 Blend Time", editor = "number", min = 0, default = 0 },
		CopyPropertyMeta(CObject, "StateText", { dont_save = true }), -- don't save StateText in the map, as the anim property serves the same purpose
	},

	fallback_body = config.DefaultAppearanceBody,
	parts = false,

	animFlags  = 0,
	animCrossfade = 0,
	anim2Flags = 0,
	anim2Crossfade = 0,

	attached_parts = { "Head", "Pants", "Shirt", "Armor", "Hat", "Hat2", "Hair", "Chest", "Hip" },
	animated_parts = { "Head", "Pants", "Shirt", "Armor" },
	appearance_parts = {},
	sync_state_parts = {},
	appearance_applied = false,

	anim_speed = 1000,
	state_from_map = false,
}

function OnMsg.SaveMap()
	CurrentMap:MapForEach("map", "AppearanceObject", function(obj) 
		obj:Setanim(obj:GetStateText())
	end)
end

function AppearanceObject:SetStateText(value)
	if self.appearance_applied then
		Shapeshifter.SetStateText(self, value)
		return
	end
	self.state_from_map = value
end

function AppearanceObject:ColorizationReadOnlyReason()
	return "AppearanceObjects are managed in the Appearance Editor."
end

function AppearanceObject:PostLoad()
	self:ApplyAppearance()
	if self.state_from_map then
		self:SetState(self.state_from_map)
		self.state_from_map = nil
	end
end

function AppearanceObject:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Appearance" then
		self:ApplyAppearance()
	end
end

function AppearanceObject:Setanim(anim)
	self.anim = anim
	self:SetAnimHighLevel()
end

function AppearanceObject:Setanim2(anim)
	self.anim2 = anim
	self:SetAnimHighLevel()
end

function AppearanceObject:SetanimFlags(anim_flags)
	self.animFlags = anim_flags
end

function AppearanceObject:SetanimCrossfade(crossfade)
	self.animCrossfade = crossfade
end

function AppearanceObject:Setanim2Flags(anim_flags)
	self.anim2Flags = anim_flags
end

function AppearanceObject:Setanim2Crossfade(crossfade)
	self.anim2Crossfade = crossfade
end

function AppearanceObject:SetanimWeight(weight)
	self.animWeight = weight
	self:SetAnimHighLevel()
end

function AppearanceObject:SetAnimChannel(channel, anim, anim_flags, crossfade, weight, blend_time)
	if not self:HasState(anim) then
		if self:GetEntity() ~= "" then
			StoreErrorSource(self, "Missing object state " .. self:GetEntity() .. "." .. anim)
		end
		return
	end
	Shapeshifter.SetAnim(self, channel, anim, anim_flags, crossfade)
	Shapeshifter.SetAnimWeight(self, channel, const.AnimWeightScale)
	Shapeshifter.SetAnimWeight(self, channel, weight, blend_time)
	self:SetAnimSpeed(channel, self.anim_speed)
	local parts = self.parts
	if parts then
		for _, part_name in ipairs(self.animated_parts) do
			local part = parts[part_name]
			if part then
				part:SetAnim(channel, anim, anim_flags, crossfade)
				part:SetAnimWeight(channel, const.AnimWeightScale)
				part:SetAnimWeight(channel, weight, blend_time)
				part:SetAnimSpeed(channel, self.anim_speed)
			end
		end
	end
	return GetAnimDuration(self:GetEntity(), self:GetAnim(channel))
end

function AppearanceObject:SetAnimLowLevel()
	self:ApplyAppearance()
	local time = self:SetAnimChannel(1, self.anim, self.animFlags, self.animCrossfade, self.animWeight, self.animBlendTime)
	if self.anim2 ~= "" then
		local time2, duration2 = self:SetAnimChannel(2, self.anim2, self.anim2Flags, self.anim2Crossfade, const.AnimWeightScale - self.animWeight, self.anim2BlendTime)
		time = Max(time, time2)
	end
	return time
end

function AppearanceObject:SetAnimHighLevel()
	self:SetAnimLowLevel()
end

function AppearanceObject:SetEntity()
end

-- overload this in project
config.DefaultAppearanceBody = "ErrorAnimatedMesh"

local color_prop_names = {}

function AppearanceObject:ColorizePart(part_name, colorization_parent, seed)
	color_prop_names[part_name] = color_prop_names[part_name] or string.format("%sColor", part_name) -- cache property names to avoid string.format every time
	local appearance = AppearancePresets[self.Appearance]
	local colorization = appearance[color_prop_names[part_name]]
	if colorization then
		local part = self.parts[part_name]
		part:SetColorization(colorization, not "ignore_his_max", colorization_parent, seed)
		if part_name == "Hair" then
			part:SetHairCustomParams{ appearance.HairParam1, appearance.HairParam2, appearance.HairParam3, appearance.HairParam4, }
		end
	end
end

function AppearanceObject:ApplyPartSpotAttachments(part_name)
	local appearance = AppearancePresets[self.Appearance]
	local part = self.parts[part_name]
	local spot_prop = part_name .. "Spot"
	local prop_spot = appearance:HasMember(spot_prop) and appearance[spot_prop]
	local spot_name = prop_spot or "Origin"
	self:Attach(part, self:GetSpotBeginIndex(spot_name))
end

local function pick_random_table(weighted_table, seed)
	local entry = #weighted_table == 1 and weighted_table[1] or table.weighted_rand(weighted_table, "weight", seed or InteractionRand(nil, "AppearanceObject_ApplyAppearance"))
	return entry and entry.value
end

function AppearanceObject:ApplyAppearance(appearance, force, dont_restart_anim)
	appearance = appearance or self.Appearance
	
	if not appearance then return end
	if not force and self.appearance_applied == appearance then return end
	
	self.appearance_applied = appearance
	if type(appearance) == "string" then
		self.Appearance = appearance
		appearance = AppearancePresets[appearance]
	else
		self.Appearance = appearance.id
	end
	if not appearance then
		local prop_meta = AppearanceObject:GetPropertyMetadata("Appearance")
		appearance = AppearancePresets[prop_meta.default]
		if not appearance then
			StoreErrorSource(self, "Default Appearance can't be invalid!")
		end
		appearance = AppearancePresets[self.Appearance]
		if not appearance then
			StoreErrorSource(self, string.format("Invalid appearance '%s'", self.Appearance))
			return 
		end
	end
	for _, part in pairs(self.parts) do
		DoneObject(part)
	end
	
	local colorization_parent = appearance
	local colorization_seed = self.handle or InteractionRand(nil, "AppearanceObject_ApplyAppearance")
	
	local picked_body = type(appearance.Body) == "string" and appearance.Body or pick_random_table(appearance.Body, self.handle) or self.fallback_body or config.DefaultAppearanceBody
	self:ChangeEntity(picked_body)
	if not IsValidEntity(self:GetEntity()) then
		StoreErrorSource(self, string.format("Invalid entity '%s'(%s) for Appearance '%s'", self:GetEntity(), picked_body, appearance.id))
		printf("Invalid entity '%s'(%s) for Appearance '%s'", self:GetEntity(), picked_body, appearance.id)
	end
	if appearance:HasMember("BodyColor") and appearance.BodyColor then
		local colorization = appearance.BodyColor
		self:SetColorization(colorization, "ignore_his_max", colorization_parent, colorization_seed)
	end
	self.parts = {}
	local real_time_animated = self:GetGameFlags(const.gofRealTimeAnim) ~= 0
	for _, part_name in ipairs(self.attached_parts) do
		local part
		if self.appearance_parts[part_name] then
			if #appearance[part_name] > 0 then
				part = PlaceObject("AppearanceObject", nil, self)
				part.Appearance = table.weighted_rand(appearance[part_name], 2, self.handle or InteractionRand(nil, "AppearanceObject_ApplyAppearance"))
				part.Appearance = part.Appearance.value
				part:ApplyAppearance()
			end
		else
			local picked_part = type(appearance[part_name]) == "string" and appearance[part_name] or pick_random_table(appearance[part_name], self.handle)
			if IsValidEntity(picked_part) then
				part = PlaceObject("AppearanceObjectPart", nil, self)
				if real_time_animated then
					part:SetGameFlags(const.gofRealTimeAnim)
				end
				part:ChangeEntity(picked_part)
				if not IsValidEntity(part:GetEntity()) then
					StoreErrorSource(part, string.format("Invalid entity part '%s'(%s) for Appearance '%s'", part:GetEntity(), picked_part, appearance.id))
					printf("Invalid entity part '%s'(%s) for Appearance '%s'", part:GetEntity(), picked_part, appearance.id)
				end
			end
		end
		if part then
			self.parts[part_name] = part
			self:ColorizePart(part_name, colorization_parent, colorization_seed)
			self:ApplyPartSpotAttachments(part_name)
			local sync_state = self.sync_state_parts[part_name]
			if sync_state ~= nil then
				if sync_state then
					part:SetGameFlags(const.gofSyncState)
				else
					part:ClearGameFlags(const.gofSyncState)
				end
			end
		end
	end
	if not dont_restart_anim then
		self:Setanim(self.anim)
	end
end

function AppearanceObject:PlayAnim(anim)
	self:Setanim(anim)
	local vec = self:GetStepVector()
	local time = self:GetAnimDuration()
	if vec:Len() > 0 then
		self:SetPos(self:GetPos() + vec, time)
	end
	Sleep(time)
end

function AppearanceObject:SetPhaseHighLevel(phase)
	self:SetAnimPhase(1, phase)
	local parts = self.parts
	if parts then
		for _, part_name in ipairs(self.attached_parts) do
			local part = parts[part_name]
			if part then
				part:SetAnimPhase(1, phase)
			end
		end
	end
end

function AppearanceObject:SetAnimPose(anim, phase)
	self:Setanim(anim)
	self.anim_speed = 0
	self:SetPhaseHighLevel(phase)
end

