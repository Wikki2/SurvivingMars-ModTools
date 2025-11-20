MapVar("PlacedOutsiderObjects", {})
MapVar("PlacedCloudsPresetId", false)
MapVar("PlacedMountainsPresetId", false)

DefineClass.OutsiderObject = {
	__parents = { "Shapeshifter" },
	flags = { gofAlwaysRenderable = true },
	
	-- parameters of a outside object instance
	angle = 0,  -- radial coordinates
	radius = 0, -- radial coordinates
	height = 0, -- Z position
	scale = 0,  -- scale
	angular_speed = 0, -- angle to rotate per second
	squarification = 0, -- at 0, the objects are positioned in a circle, at 100 - a square
	
	object_type = false,
}

function OutsiderObject:Done(done_map)
	if done_map then return end
	local map = self:GetMap()
	table.remove_entry(map.PlacedOutsiderObjects, self)
end

-- recalculates and sets the object position and facing, deriving them from the parameters set (see above)
function OutsiderObject:UpdatePosition(time)
	local map_center = point(terrain.GetMapCenter(self)):SetZ(0)
	
	local radius = self.radius
	local sin, cos = sincos(self.angle)
	local pos = map_center + point(MulDivRound(radius, cos, 4096), MulDivRound(radius, sin, 4096), self.height)
	local face_pt = map_center:SetTerrainZ(self)
	if self.squarification ~= 0 then
		local extended_map_box = GetMapBox(self, map_center:Len2D() - radius)
		local pos_on_box = IntersectRayWithBox2D(pos, map_center, extended_map_box)
		assert(pos_on_box)
		local z = pos:z()
		pos = pos_on_box and pos:Lerp(pos_on_box, self.squarification, 100):SetZ(z) or pos:SetZ(z)
		face_pt = face_pt:Lerp(ClampToPlayArea(self, pos), self.squarification, 100):SetZ(z)
	end
	
	self:SetPos(pos, time)
	self:SetScale(self.scale)
	self:Face(face_pt, time, true)
end

local function FindFreeAngleSlot(slots_table, obj_bbox, radius, even_distribution, seed)
	-- find the free slots the object can fit into and then choose randomly among them
	local angle_needed = atan(obj_bbox:sizey() / 2, radius - obj_bbox:sizex() / 2) * 2
	local eligible_free_slots = table.ifilter(slots_table, function(idx, slot) return angle_needed <= (slot.end_angle - slot.begin_angle) end)
	-- find a random slot(the weight being the slot's angle range)
	local selected_slot, slot_idx
	selected_slot, slot_idx, seed = table.weighted_rand(eligible_free_slots, function(slot) return slot.end_angle - slot.begin_angle end, seed)
	if not selected_slot then
		return false, seed
	end
	
	local rand_angle
	
	if even_distribution then
		-- place objects next to each other starting from the initial angle
		rand_angle = selected_slot.begin_angle + angle_needed / 2
	elseif selected_slot.begin_angle == 0 and selected_slot.end_angle == 360 * 60 then
		-- the first object must be at a true random position!
		rand_angle, seed = BraidRandom(seed, selected_slot.begin_angle, selected_slot.end_angle)
	else
		-- find a random angle in the random slot(shrink the slot with half the object's angle width on both sides to ensure it fits)
		rand_angle, seed = BraidRandom(seed, selected_slot.begin_angle + angle_needed / 2, selected_slot.end_angle - angle_needed / 2)
	end
	-- divide the selected slot
	slot_idx = table.remove_value(slots_table, selected_slot)
	assert(slot_idx)
	if not slot_idx then
		return false, seed
	end

	if (rand_angle - angle_needed / 2) < selected_slot.begin_angle or (rand_angle + angle_needed / 2) > selected_slot.end_angle then
		-- make sure all angles are in the range {0, 360}
		table.insert(slots_table, slot_idx, {begin_angle = (rand_angle + angle_needed / 2) % (360*60), end_angle = (rand_angle - angle_needed / 2) % (360*60)})
	elseif even_distribution then
		table.insert(slots_table, slot_idx, {begin_angle = selected_slot.begin_angle + angle_needed, end_angle = selected_slot.end_angle})
	else
		table.insert(slots_table, slot_idx, {begin_angle = rand_angle + angle_needed / 2, end_angle = selected_slot.end_angle})
		table.insert(slots_table, slot_idx, {begin_angle = selected_slot.begin_angle, end_angle = rand_angle - angle_needed / 2})
	end
	
	return rand_angle, seed
end

local function RecreateOutsiderObjectsPreset(map, preset_id, seed)
	local preset = OutsiderObjects[preset_id]
	if not preset then return end
	
	for i, obj in ripairs(map.PlacedOutsiderObjects) do
		if obj.object_type == preset.class then
			DoneObject(obj)
		end
	end

	seed = seed or AsyncRand()
	local original_seed = seed
	local min_height = map.mapdata.SeaLevel or map.mapdata.HeightMapMin
	local map_radius = point(terrain.GetMapCenter(map)):Len2D()
	for _, group in ipairs(preset.outsider_object_groups) do
		local outsider_objects_table = empty_table
		local no_overlap = group.no_overlap
		local even_distribution = group.even_distribution
		local angle_segment = MulDivRound(360, 60, even_distribution and group.max_object_count or 1)
		local linear_speed = group.speed_range and InteractionRandRange(group.speed_range.from, group.speed_range.to, "Clouds") * guim
		
		-- setup free angle slots table, initially the whole radius is free
		local free_slots = no_overlap and { {begin_angle = 0, end_angle = 360 * 60} }
		local placed_group_objs = {}
		
		for i = 1, group.max_object_count do
			-- pick the entity from a shuffled table, and replenish if empty, to ensure maximum diversity
			if #outsider_objects_table == 0 then
				outsider_objects_table = table.copy(group.object_entities)
				outsider_objects_table = table.ifilter(outsider_objects_table, function(i, entity) return IsValidEntity(entity) end)
				if #outsider_objects_table == 0 then break end
				table.shuffle(outsider_objects_table, seed)
			end
			
			local entity = table.remove(outsider_objects_table)
			local rand
			
			-- random radius
			rand, seed = BraidRandom(seed, group.distance_range.from, group.distance_range.to)
			local rand_radius = map_radius + rand
			
			-- random height
			rand, seed = BraidRandom(seed, group.height_range.from, group.height_range.to)
			local rand_height = min_height + rand
			
			-- random scale
			rand, seed = BraidRandom(seed, group.scale_range.from, group.scale_range.to)
			local rand_scale = rand
			
			-- random angle
			local rand_angle
			if no_overlap then
				-- find free angle slot that can fit the object in the given radius
				local entity_bbox = ScaleBox(GetEntityBBox(entity), rand_scale * 10, rand_scale * 10, rand_scale * 10)
				rand_angle, seed = FindFreeAngleSlot(free_slots, entity_bbox, rand_radius, even_distribution, seed)
			else
				rand, seed = BraidRandom(seed, angle_segment)
				rand_angle = (even_distribution and angle_segment * (i - 1) or 0) + rand
			end
			
			if not rand_angle then
				goto continue
			end
			
			local outsider_object = PlaceObject("OutsiderObject", {
				angle = rand_angle,
				radius = rand_radius,
				height = rand_height,
				scale = rand_scale,
				object_type = preset.class,
				squarification = group.squarification,
			}, map)
			outsider_object:ChangeEntity(entity)
			outsider_object:ApplyDefaultColorPalette()
			outsider_object:UpdatePosition()
			
			local can_add, seed = group:CanAddObject(map, outsider_object, seed)
			if not can_add then
				DoneObject(outsider_object)
			else
				table.insert(map.PlacedOutsiderObjects, outsider_object)
				group:OnObjectAdded(outsider_object, linear_speed)
				table.insert(placed_group_objs, outsider_object)
			end
			
			::continue::
		end
		
		if no_overlap and even_distribution and #placed_group_objs > 0 and #free_slots > 0 then
			-- take the free leftover slot and distribute its angular space in-between the full slots
			assert(#free_slots == 1)
			local free_slot = free_slots[#free_slots]
			local free_angular_space = Max(0, free_slot.end_angle - free_slot.begin_angle)
			local angular_interval = free_angular_space / #placed_group_objs
			for i, obj in ipairs(placed_group_objs) do
				obj.angle = obj.angle + (i - 1) * angular_interval
				obj:UpdatePosition()
			end
		end	
		
	end
	
	return original_seed, preset_id
end

----- Global functions

function RecreateOutsiderObjects(map)
	DoneObjects(map.PlacedOutsiderObjects, "clear")
	local mapdata = map.mapdata
	if mapdata.IsPrefabMap then return end
	
	RecreateClouds(map, map.PlacedCloudsPresetId, mapdata.clouds_generation_seed)
	RecreateMountains(map, map.PlacedMountainsPresetId, mapdata.mountains_generation_seed)
end

function RecreateClouds(map, preset_id, seed)
	preset_id = preset_id or map.PlacedCloudsPresetId
	seed, preset_id = RecreateOutsiderObjectsPreset(map, preset_id, seed)
	map.PlacedCloudsPresetId = preset_id
	
	return seed
end

function RecreateMountains(map, preset_id, seed)
	preset_id = preset_id or map.PlacedMountainsPresetId
	seed, preset_id = RecreateOutsiderObjectsPreset(map, preset_id, seed)
	map.PlacedMountainsPresetId = preset_id
	
	return seed
end

function UpdateClouds(dt, map)
	dt = dt or 1000
	for _, obj in ipairs(map.PlacedOutsiderObjects) do
		if obj.object_type == "CloudPreset" and obj.angular_speed ~= 0 then
			obj.angle = obj.angle + obj.angular_speed * dt / 1000
			obj:UpdatePosition(dt)
		end
	end
end

MapGameTimeRepeat("Clouds", 1000, UpdateClouds, HasGameLogic)
MapRealTimeRepeat("CloudsRT", 1000, UpdateClouds, function(...) return not HasGameLogic(...) end)

function GatherAvailableMountainPresets(map, mapdata)
	map = map or CurrentMap
	mapdata = mapdata or map and map.mapdata
	
	local mountain_presets = PresetArray("OutsiderObjectPreset", function(preset)
		return IsKindOf(preset, "MountainPreset") and mapdata.tags[preset.mapTag]
	end)
	return mountain_presets
end

function OnMsg.PostNewMapLoaded(map, mapdata)
	if mapdata.IsPrefabMap then return end
	
	if  map.CurrentLightmodel and map.CurrentLightmodel[1] then
		RecreateClouds(map, map.CurrentLightmodel[1].clouds_preset, mapdata.clouds_generation_seed)
	end
	
	local mountain_presets = GatherAvailableMountainPresets(map, mapdata)
	if #mountain_presets > 0 then
		if #mountain_presets > 1 then
			print("More than one Mountain preset matches the current game states, picking the first.")
		end
		RecreateMountains(map, mountain_presets[1].id, mapdata.mountains_generation_seed)
	end
end

function OnMsg.PresetSave(class)
	if class == "OutsiderObjectPreset" then
		for _, map in ipairs(LoadedMaps) do
			RecreateOutsiderObjects(map)
		end
	end
end