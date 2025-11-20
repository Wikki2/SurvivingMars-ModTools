DefineClass.UndergroundPassageBase = {
	__parents = {
		"Building",
		"SpawnsUndergroundTunnelOnCityInit",
		"Deposition", 
		"Object", 
		"ExplorableObject"
	},
	flags = { efSelectable = false },
	revealed = true,
	maintenance_resource_type = "no_maintenance",
	other = false,
	elevator = false,
	use_shape_selection = false,
	elevator_construction = false,
	disasters_strike_immunity = true,

	display_icon = "UI/IconsRemaster/Buildings/surface_passage.tga",
	-- !!!
	CustomDataType = "UndergroundPassage"
}

function UndergroundPassageBase:GameInit()
	self:AddDust(self, 25, 25, 20, 60)
end

function UndergroundPassageBase:CanSnapTo()
	return not self.elevator_construction and not self.elevator
end

function UndergroundPassageBase:SnappedObjectPlaced(building)
	if IsKindOf(building, "ConstructionSite") then
		self.elevator_construction = building
		self.other.elevator_construction = building.linked_obj
	end
end

function UndergroundPassageBase:AddDust(obj, fade_start, fade_end, alpha_start, alpha_end)
	if not IsValid(obj) then return end

	local pts, dt, dtpts = TerrainDeposit_CountTiles(self:GetFlattenShape(), self)
	obj:SetDepositionType(DepositionTypes[dt])
	obj:SetDepositionAxis(point(5, 5, 126))
	obj:SetDepositionFadeCurve(2)
	obj:SetDepositionFadeStart(fade_start)
	obj:SetDepositionFadeEnd(fade_end)
	obj:SetDepositionAlphaStart(alpha_start)
	obj:SetDepositionAlphaEnd(alpha_end)
end

DefineClass.SurfaceUndergroundTunnelSign = {
	__parents = {"ExplorableObject"},

	entity = "SignUnderground",

	tunnel_marker = false,
}

function SurfaceUndergroundTunnelSign:SelectionPropagate()
	return self.tunnel_marker
end

DefineClass.SurfaceUndergroundTunnelMarker = {
	__parents = {"DepositMarker"},

	sequence_list = "BuildingAnomalies",
}

function SurfaceUndergroundTunnelMarker:SpawnDeposit()
	FixSequenceList(self)

	-- TODO:	start the sequence only ONCE - on the first tunnel scanned
	--			UndergroundPassage/SurfacePassage building templates has these sequence too!
	assert(self.sequence ~= "")
	local sequence_index = GetSequenceListIndex(self.sequence, self.sequence_list)
	local list = Scenarios[self.sequence_list]
	
	local player, created = CreateSequenceListPlayer(list, self:GetMap())
	local state = player:StartSequence(self.sequence)
	if not state then
		printf("UndegroundTunnelMarker sequence start failed - probably missing sequence %s in list %s?", self.sequence, self.sequence_list)
		assert(state)
		return
	end
	local registers = player.seq_states[self.sequence].registers
	registers.map = player.map
	registers.anomaly_pos = self:GetPos()

	local tunnel_sign = PlaceObjectIn("SurfaceUndergroundTunnelSign", self)
	tunnel_sign.tunnel_marker = self

	return tunnel_sign
end

function SurfaceUndergroundTunnelMarker:SelectionPropagate()
	return self.spawner
end

DefineClass.UndergroundTunnelMarker = {
	__parents = {"SurfaceUndergroundTunnelMarker"},

	sequence = "SurfaceUndergroundPassage",
}

DefineClass.SurfaceTunnelMarker = {
	__parents = {"SurfaceUndergroundTunnelMarker"},

	sequence = "UndergroundArrivalPassage",
}

