--- MapDescriptor is a reference to a specific instance of a map that can be loaded or generated. 
-- It is different from other instances of the same map.
-- It is used to refer to map instances without needing to load/generate actual maps.

DefineClass.MapDescriptor = {
	__parents = { "InitDone" },
	map_name = false,
	map_variation = false,
	mapdata = false,
	map = false,
	load_funcs = false,
	done_funcs = false,
}

function MapDescriptor:Done()
	for _, f in ipairs(self.done_funcs) do
		f(self)
	end
end

function MapDescriptor:GenerateMapSlot()
	for map_slot = 2, config.MapSlots do -- leave the first slot for special use
		if not Maps[map_slot] then
			return map_slot
		end
	end
end

function MapDescriptor:Load(map_slot)
	if self.map then return end
	map_slot = map_slot or self:GenerateMapSlot()
	if not map_slot or Maps[map_slot] then
		assert(not Maps[map_slot]) -- do not try to load a map over an existing map
		return "No slot"
	end
	assert(CanYield())
	self.map = "loading"
	local err = ChangeMapInSlot(map_slot, self.map_name, {
		mapdata = self.mapdata,
		variation = self.map_variation,
		descriptor = self,
	})
	if err then return err end
	local map = Maps[map_slot]
	self.map = map
	self[true] = map_slot
	
	for _, f in ipairs(self.load_funcs) do
		f(map)
	end
end

function MapDescriptor:ChangeToMap(loading_screen)
	if self:IsLoaded() and CurrentMap == self:GetMap() then return end
	if loading_screen ~= false then
		OpenMapLoadingScreen("ChangeToMap")
	end
	local err = self:Load()
	if not err then
		assert(self:IsLoaded())
		ChangeCurrentMapSlot(self:GetMap().slot, loading_screen)
	end
	if loading_screen ~= false then
		CloseMapLoadingScreen("ChangeToMap")
	end
	return err
end

function MapDescriptor:UnloadMap()
	local map = self.map
	if map then
		ChangeMapInSlot(map.slot, "")
	end
end

function OnMsg.ChangeMap(map_slot, map_name, map_instance)
	local map = Maps[map_slot]
	local descriptor = map and map.descriptor
	if descriptor then
		assert(descriptor.map == map and descriptor[true] == map_slot)		
		for _, f in ipairs(descriptor.done_funcs) do
			f(map)
		end
		descriptor.done_funcs = nil
		descriptor.map = nil
		descriptor[true] = nil
	end
end

function MapDescriptor:IsLoaded()
	return self.map
end

function MapDescriptor:GetMap()
	return self.map
end

function MapDescriptor:IsCurrentMap()
	return self.map and self.map == CurrentMap
end

function MapDescriptor:AddLoadFunc(f)
	self.load_funcs = self.load_funcs or {}
	self.load_funcs[#self.load_funcs + 1] = f
end

function MapDescriptor:RemoveLoadFunc(f)
	table.remove_value(self.load_funcs, f)
end

function MapDescriptor:AddDoneFunc(f)
	self.done_funcs = self.done_funcs or {}
	self.done_funcs[#self.done_funcs + 1] = f
end

function MapDescriptor:RemoveDoneFunc(f)
	table.remove_value(self.done_funcs, f)
end