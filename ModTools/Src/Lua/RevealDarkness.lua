function UpdateRevealDarkness(map, force_reveal)
	if not map then return end
	local mapdata = map.mapdata
	local reveal_darkness = mapdata.Environment == "Underground" and not force_reveal
	if Platform.editor and IsEditorActive() then
		reveal_darkness = false
	end
	
	if reveal_darkness then
		hr.EnableDarknessReveal = 90
	else
		hr.EnableDarknessReveal = 0
	end
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	UpdateRevealDarkness(map)
end

function OnMsg.LoadGame()
	UpdateRevealDarkness(CurrentMap)
end

function OnMsg.GameEnterEditor()
	UpdateRevealDarkness(CurrentMap)
end

function OnMsg.GameExitEditor()
	UpdateRevealDarkness(CurrentMap)
end

-------------------------------------------------------------
MapVar("RevealDarknessObjects", {})

if FirstLoad then 
	g_DarknessRevealThread = false
end

if not g_DarknessRevealThread then
	g_DarknessRevealThread = CreateRealTimeThread(function()
		while true do
			if CurrentMap and CurrentMap.mapdata.Environment ==  "Underground" then
				for _, obj in ipairs(CurrentMap.RevealDarknessObjects) do
					obj:UpdateRevealObject()
				end
			end
			Sleep(33)
		end
	end)
end

function CreateDarknessSpatialData(map, sphere)
	local data = {}
	
	local mapBox = SpatialDataGetBox(map, "DarknessReveal")
	if sphere:intersects(mapBox) then
		data = { ref = SpatialDataAdd(map, "DarknessReveal", sphere, TypeInfo.AnyRef()), map = map, mapBox = mapBox }
		setmetatable(data, { __persist = function() return {}  end } )
	end
	
	return data
end
  
DefineClass.RevealDarkness = {
	__parents = { "Object" },
	spatial_data = {},
}

function RevealDarkness:GameInit()
	table.insert(self:GetMap().RevealDarknessObjects, self)
	self:UpdateRevealObject()
end

function RevealDarkness:Done(done_map)
	if done_map then return end
	table.remove_entry(self:GetMap().RevealDarknessObjects, self)
	if self.spatial_data.ref then
		SpatialDataRemove(self.spatial_data.map, "DarknessReveal", self.spatial_data.ref)
		self.spatial_data = {}
	end
end

DefineClass.BuildingRevealDarkness = {
	__parents = { "RevealDarkness" },
	properties = {
		{ template = true, category = "Reveal", name = Untranslated("Reveal Range"), id = "reveal_range", editor = "number", default = 145 },
	}
}

function BuildingRevealDarkness:CanReveal()
	if GetEnvironment(self) ~= "Underground" then 
		return false
	end
	return self.count_as_building and not IsKindOf(self, "ConstructionSite") and not IsObjInDome(self)
end

function BuildingRevealDarkness:UpdateRevealObject()
	local map = self:GetMap()
	local pos = self:GetVisualPos()
	if self:CanReveal() and not self.spatial_data.ref and pos:IsValid() then
		local building_range = HexShapeRadius(self:GetShapePoints()) * const.HexSize * 0.01
		local reveal_range = building_range + self.reveal_range
		
		local sphere = sphere3f(vec3f(pos), reveal_range)
		self.spatial_data = CreateDarknessSpatialData(map, sphere)
	end
end

DefineClass.UnitRevealDarkness = {
	__parents = { "RevealDarkness" },
	properties = {
		{ template = true, category = "Reveal", name = Untranslated("Reveal Range"), id = "reveal_range", editor = "number", default = 75 },
	}
}

function UnitRevealDarkness:CanReveal()
	return GetEnvironment(self) == "Underground"
end

function UnitRevealDarkness:UpdateRevealObject()
	local map = self:GetMap()
	local pos = self:GetVisualPos()
	if self:CanReveal() and pos:IsValid() then
		local sphere = sphere3f(vec3f(pos), self.reveal_range)
		if self.spatial_data.ref then
			if map == self.spatial_data.map and sphere:intersects(self.spatial_data.mapBox) then
				self.spatial_data.ref.volume:call("SetSphere", sphere)
				SpatialDataUpdate(map, "DarknessReveal", self.spatial_data.ref)
			else			
				SpatialDataRemove(self.spatial_data.map, "DarknessReveal", self.spatial_data.ref)
				self.spatial_data = CreateDarknessSpatialData(map, sphere)
			end
		else
			self.spatial_data = CreateDarknessSpatialData(map, sphere)
		end
	elseif self.spatial_data.ref then
		SpatialDataRemove(self.spatial_data.map, "DarknessReveal", self.spatial_data.ref)
		self.spatial_data = {}
	end
end

function UnitRevealDarkness:OnTransferToMapDone(old_map)
	table.remove_entry(old_map.RevealDarknessObjects, self)
	table.insert(self:GetMap().RevealDarknessObjects, self)
	self:UpdateRevealObject()
end