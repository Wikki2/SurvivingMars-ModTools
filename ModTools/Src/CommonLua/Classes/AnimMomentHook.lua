DefineClass.AnimChangeHook =
{
	__parents = { "CObject" },
}

function AnimChangeHook:AnimationChanged(channel, prev_anim)
end

function AnimChangeHook:SetState(...)
	local prev_anim = GetStateName(self)
	CObject.SetState(self, ...)
	self:AnimationChanged(1, prev_anim)
end

function AnimChangeHook:SetAnim(channel, ...)
	local prev_anim = GetStateName(channel == 1 and self or self:GetAnim(channel))
	CObject.SetAnim(self, channel, ...)
	self:AnimationChanged(channel, prev_anim)
end

-- for objects that inherit Movable too
local pfStep = pf.Step
function AnimChangeHook:Step(...)
	local prev_anim = GetStateName(self)
	local status, new_path = pfStep(self, ...)
	if prev_anim ~= GetStateName(self) then
		self:AnimationChanged(1, prev_anim)
	end
	return status, new_path
end


-- AnimMomentHook
DefineClass.AnimMomentHook =
{
	__parents = { "Object", "AnimChangeHook" },
	anim_moments_hook = false,				-- list of moments that have a callback registered in the class
	anim_moments_hook_all = false,			-- track all the animation moments or only these we have a callback for
	anim_moments_hook_start_end = false,
	anim_moments_hook_threads = false,
}

function AnimMomentHook:GameInit()
	self:StartAnimMomentHook()
end

function AnimMomentHook:Done()
	self:StopAnimMomentHook()
end

function AnimMomentHook:IsStartedAnimMomentHook()
	return self.anim_moments_hook_threads and true or false
end

function AnimMomentHook:WaitAnimMoment(moment)
	repeat
		local t = self:TimeToMoment(1, moment)
		local index = 1
		while t == 0 do
			index = index + 1
			t = self:TimeToMoment(1, moment, index)
		end
	until not WaitWakeup(t) -- if someone wakes us up we need to measure again
end

function AnimMomentHook:OnAnimMoment(moment, anim)
	CObject.OnAnimMoment(self, moment, anim)
	local method = self.anim_moments_hook and self.anim_moments_hook[moment]
	if method then
		return self[method](self, anim)
	end
end

function WaitTrackMoments(obj, callback, ...)
	callback = callback or obj.OnAnimMoment
	while true do
		local time_to_end = obj:TimeToAnimEnd()
		if time_to_end == 0 then
			WaitWakeup()
		else
			local anim = GetStateName(obj)
			callback(obj, "start", anim, ...)
			local moment, time = obj:TimeToNextMoment(1, 1)
			while true do
				if time == 0 then
					local index = 1
					repeat
						callback(obj, moment, anim, ...)
						index = index + 1
						moment, time = obj:TimeToNextMoment(1, index)
					until time ~= 0
				end
				if time and time >= time_to_end then
					time = nil
				end
				if WaitWakeup(time or time_to_end) then
					if GetStateName(obj) ~= anim or obj:GetAnimPhase(1) == 0 then
						break
					end
					moment, time = obj:TimeToNextMoment(1, 1)
					time_to_end = obj:TimeToAnimEnd()
				elseif time then
					time = 0
					time_to_end = obj:TimeToAnimEnd()
				else
					break
				end
			end
			callback(obj, "end", anim, ...)
		end
	end
end

local gofRealTimeAnim = const.gofRealTimeAnim

function AnimMomentHook:StartAnimMomentHook()
	if not IsValidEntity(self:GetEntity()) or self.anim_moments_hook_threads then
		return
	end
	if not self.anim_moments_hook_all and not self.anim_moments_hook and not self.anim_moments_hook_start_end then
		return
	end
	local map = Maps[self]
	local create_thread = self:GetGameFlags(gofRealTimeAnim) ~= 0 and map["CreateRealTimeThread"] or map["CreateGameTimeThread"]
	self.anim_moments_hook_threads = {}
	if self.anim_moments_hook_all then
		local thread = create_thread(map, WaitTrackMoments, self)
		ThreadsSetThreadSource(thread, "AnimMoment")
		self.anim_moments_hook_threads[1] = thread
	else
		for i, moment in ipairs(self.anim_moments_hook) do
			local thread = create_thread(map, function(self, moment, method)
				while true do
					self:WaitAnimMoment(moment)
					assert(IsValid(self))
					self[method](self)
				end
			end, self, moment, self.anim_moments_hook[moment])
			ThreadsSetThreadSource(thread, "AnimMoment")
			self.anim_moments_hook_threads[i] = thread
		end
		if self.anim_moments_hook_start_end then
			local thread = create_thread(map, function(self)
				while true do
					local anim = GetStateName(self)
					self:OnAnimMoment("start", anim)
					while WaitWakeup(self:TimeToAnimEnd()) do
						if GetStateName(self) ~= anim or self:GetAnimPhase(1) == 0 then
							break
						end
					end
					self:OnAnimMoment("end", anim)
				end
			end, self)
			ThreadsSetThreadSource(thread, "AnimMoment")
			table.insert(self.anim_moments_hook_threads, thread)
		end
	end
end

function AnimMomentHook:StopAnimMomentHook()
	for _, thread in ipairs(self.anim_moments_hook_threads) do
		DeleteThread(thread)
	end
	self.anim_moments_hook_threads = nil
end

function AnimMomentHook:AnimMomentHookUpdate()
	for _, thread in ipairs(self.anim_moments_hook_threads) do
		Wakeup(thread)
	end
end

function AnimMomentHook:AnimationChanged(channel, prev_anim)
	if channel ~= 1 then return end
	self:AnimMomentHookUpdate()
end

function OnMsg.ClassesPostprocess()
	local str_to_moment_list = {} -- optimized to have one copy of each unique moment list
	ClassDescendants("AnimMomentHook", function(class_name, class, str_to_moment_list)
		local methods_list
		local starts_with = string.starts_with
		local min_len = #"OnMoment"
		for name in pairs(class) do
			if starts_with(name, "OnMoment") and #name > min_len then
				if not methods_list then methods_list = {} end
				methods_list[#methods_list + 1] = name
			end
		end
		for name in pairs(getmetatable(class)) do
			if starts_with(name, "OnMoment") and #name > min_len then
				if not methods_list then methods_list = {} end
				methods_list[#methods_list + 1] = name
			end
		end
		if methods_list then
			table.sort(methods_list)
			local str = table.concat(methods_list, " ")
			local anim_moments_hook = str_to_moment_list[str]
			if not anim_moments_hook then
				anim_moments_hook = {}
				for i, method in ipairs(methods_list) do
					local moment = remove_prefix(method, "OnMoment")
					anim_moments_hook[i] = moment
					anim_moments_hook[moment] = method
				end
				str_to_moment_list[str] = anim_moments_hook
			end
			rawset(class, "anim_moments_hook", anim_moments_hook)
		end
	end, str_to_moment_list)
end

---
DefineClass.StepObjectBase =
{
	__parents = { "AnimMomentHook" },
}

function StepObjectBase:StopAnimMomentHook()
	AnimMomentHook.StopAnimMomentHook(self)
end

if not Platform.ged then
	function OnMsg.ClassesGenerate()
		AppendClass.EntitySpecProperties = {
			properties = {
				{ id = "FXTargetOverride", name = "FX target override", category = "Misc", default = false,
					editor = "combo", items = function(fx) return ActionFXClassCombo(fx) end, entitydata = true,
				},
				{ id = "FXTargetSecondary", name = "FX target secondary", category = "Misc", default = false,
					editor = "combo", items = function(fx) return ActionFXClassCombo(fx) end, entitydata = true,
				},
			},
		}
	end
end

function GetObjMaterialFXTarget(obj)
	local entity_data = obj and EntityData[obj:GetEntity()]
	entity_data = entity_data and entity_data.entity
	if entity_data and entity_data.FXTargetOverride then
		return entity_data.FXTargetOverride, entity_data.FXTargetSecondary
	end

	local mat_type = obj and obj:GetMaterialType()
	local material_preset = mat_type and (Presets.ObjMaterial.Default or empty_table)[mat_type]
	local fx_target = (material_preset and material_preset.FXTarget ~= "") and material_preset.FXTarget or mat_type
	
	return fx_target, entity_data and entity_data.FXTargetSecondary
end

local surface_fx_types = {}
local enum_decal_water_radius = const.AnimMomentHookEnumDecalWaterRadius

function GetObjMaterial(map, pos, obj, surfaceType, fx_target_secondary)
	local surfacePos = pos
	if not surfaceType and obj then
		surfaceType, fx_target_secondary = GetObjMaterialFXTarget(obj)
	end

	local propagate_above
	if pos and not surfaceType then
		propagate_above = true
		if terrain.IsWater(map, pos) then
			local water_z = terrain.GetWaterHeight(map, pos)
			local dz = (pos:z() or terrain.GetHeight(map, pos)) - water_z
			if dz >= const.FXWaterMinOffsetZ and dz <= const.FXWaterMaxOffsetZ then
				if const.FXShallowWaterOffsetZ > 0 and dz > -const.FXShallowWaterOffsetZ then
					surfaceType = "ShallowWater"
				else
					surfaceType = "Water"
				end
				surfacePos = pos:SetZ(water_z)
			end
		end
		if not surfaceType and enum_decal_water_radius then
			local decal = map:MapFindNearest(pos, pos, enum_decal_water_radius, "TerrainDecal", function (obj, pos)
				if pos:InBox2D(obj) then
					local dz = (pos:z() or terrain.GetHeight(map, pos)) - select(3, obj:GetVisualPosXYZ())
					if dz <= const.FXDecalMaxOffsetZ and dz >= const.FXDecalMinOffsetZ then
						return true
					end
				end
			end, pos)
			if decal then
				surfaceType = decal:GetMaterialType()
				if surfaceType then
					surfacePos = pos:SetZ(select(3, decal:GetVisualPosXYZ()))
				end
			end
		end
		if not surfaceType then
			-- get the surface type
			local walkable_slab = const.SlabSizeX and WalkableSlabByPoint(map, pos) or GetWalkableObject(map, pos)
			if walkable_slab then
				surfaceType = walkable_slab:GetMaterialType()
				if surfaceType then
					surfacePos = pos:SetZ(select(3, walkable_slab:GetVisualPosXYZ()))
				end
			else
				local terrain_preset = TerrainTextures[terrain.GetTerrainType(map, pos)]
				surfaceType = terrain_preset and terrain_preset.type
				if surfaceType then
					surfacePos = pos:SetTerrainZ(map)
				end
			end
		end
	end
	
	local fx_type
	if surfaceType then
		fx_type = surface_fx_types[surfaceType]
		if not fx_type then			-- cache it for later use
			fx_type = "Surface:" .. surfaceType
			surface_fx_types[surfaceType] = fx_type
		end
	end
	local fx_type_secondary
	if fx_target_secondary then
		fx_type_secondary = surface_fx_types[fx_target_secondary]
		if not fx_type_secondary then			-- cache it for later use
			fx_type_secondary = "Surface:" .. fx_target_secondary
			surface_fx_types[fx_target_secondary] = fx_type_secondary
		end
	end

	return fx_type, surfacePos, propagate_above, fx_type_secondary
end

function PlayMaterialFX(actor, event, moment)
	local surface_type, surface_pos = GetObjMaterial(actor, nil, actor)
	PlayFX(event, moment or "start", actor, surface_type, surface_pos)
end

local enum_bush_radius = const.AnimMomentHookTraverseVegetationRadius

function StepObjectBase:PlayStepSurfaceFX(foot, spot_name)
	local spot = self:GetRandomSpot(spot_name)
	local pos = self:GetSpotLocPos(spot)
	local surface_fx_type, surface_pos, propagate_above = GetObjMaterial(self, pos)

	if surface_fx_type then
		local angle, axis = self:GetSpotVisualRotation(spot)
		local dir = RotateAxis(axis_x, axis, angle)
		local actionFX = self:GetStepActionFX()
		PlayFX(actionFX, foot, self, surface_fx_type, surface_pos, dir)
	end

	if propagate_above and enum_bush_radius then
		local bushes = self:MapGet(pos, enum_bush_radius, "TraverseVegetation", function(obj, pos) return pos:InBox(obj) end, pos)
		if bushes and bushes[1] then
			local veg_event = PlaceObject("VegetationTraverseEvent", nil, self, nil, pos)
			veg_event:SetActors(self, bushes)
		end
	end
end

function StepObjectBase:GetStepActionFX()
	return "Step"
end

DefineClass.StepObject = {
	__parents = { "StepObjectBase" },
}

function StepObject:OnMomentFootLeft()
	self:PlayStepSurfaceFX("FootLeft", "Leftfoot")
end

function StepObject:OnMomentFootRight()
	self:PlayStepSurfaceFX("FootRight", "Rightfoot")
end

function OnMsg.GatherFXActions(list)
	list[#list+1] = "Step"
end

function OnMsg.GatherFXTargets(list)
	local added = {}
	ForEachPreset("TerrainObj", function(terrain_preset)
		local type = terrain_preset.type
		if type ~= "" and not added[type] then
			list[#list+1] = "Surface:" .. type
			added[type] = true
		end
	end)
	local material_types = PresetsCombo("ObjMaterial")()
	for i = 2, #material_types do
		local type = material_types[i]
		if not added[type] then
			list[#list+1] = "Surface:" .. type
			added[type] = true
		end
	end
end

DefineClass.AutoAttachAnimMomentHookObject = {
	__parents = {"AutoAttachObject", "AnimMomentHook"},
}

function AutoAttachAnimMomentHookObject:SetState(...)
	AutoAttachObject.SetState(self, ...)
	AnimMomentHook.SetState(self, ...)
end
