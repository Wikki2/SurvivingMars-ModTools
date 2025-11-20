DefineClass.SpawnsOnCityInit = {
	__parents = { "Object" },

	properties = {
		{ template = true, category = "Anomaly", name = T(3775, "Sequence List"), id = "sequence_list", default = "", editor = "dropdownlist", items = function() return table.imap(Scenarios, "id") end, },
		{ template = true, category = "Anomaly", name = T(5, "Sequence"), id = "sequence", editor = "dropdownlist", items = function(self) return self.sequence_list == "" and {} or table.map(Scenarios[self.sequence_list], "name") end, default = "", help = "Sequence to start when the anomaly is scanned" },
	},

	spawn_class = false,
}

function SpawnsOnCityInit:Spawn()
	assert(self.spawn_class, "Marker class not set!")
	local marker = PlaceObjectIn(self.spawn_class, self)
	marker.spawner = self
	marker:SetPos(self:GetPos())
	local x, y, obstructed, moved_to_unobstructed = FindUnobstructedDepositPos(marker)
	if not obstructed and moved_to_unobstructed then
		marker:SetPos(x, y, const.InvalidZ)
	end
	
	local city = GetCity(marker)
	local sector = GetMapSectorXY(city, x, y)
	if sector then
		local status = sector.blocked_status or sector.status
		if status == "unexplored" then
			sector:RegisterDeposit(marker)
		else
			RevealDeposits({marker})
		end
	end

	self:OnSpawn(marker, x, y)
end

function SpawnsOnCityInit:OnSpawn(marker, x, y)
end

DefineClass.SpawnsAnomalyOnCityInit = {
	__parents = { "SpawnsOnCityInit" },	
	properties = {
		{ template = true, category = "Anomaly", name = T(1000037, "Name"), id = "anomaly_name", editor = "text", default = "", translate = true},
		{ template = true, category = "Anomaly", name = T(1000017, "Description"), id = "anomaly_description", editor = "text", default = "", translate = true},
		
		{ template = true, category = "Anomaly", name = T(3774, "Generate Breakthrough Tech"), id = "is_breakthrough", editor = "bool", default = false},
		{ template = true, category = "Anomaly", name = T(13604, "Revealed"), id = "anomaly_revealed", editor = "bool", default = false},
		{ template = true, category = "Anomaly", name = T(8696, "Expiration Time"), id = "expiration_time", editor = "number", default = 0, scale = const.HourDuration, help = "If > 0 the anomaly will expire and disappear in this many hours." },
		{ template = true, category = "Anomaly", name = T(3940, "Rare"), id = "anomaly_rare", editor = "bool", default = false, help = "Whether we should spawn a rare anomaly" },
	},

	spawn_class = "SubsurfaceSpecialAnomalyMarker",
}

function SpawnsAnomalyOnCityInit:OnSpawn(marker, x, y)
	marker.display_name = self.anomaly_name ~= "" and self.anomaly_name or nil
	marker.description = self.anomaly_description ~= "" and self.anomaly_description or nil
	marker.sequence = self.sequence
	marker.sequence_list = self.sequence_list ~= "" and self.sequence_list or nil
	marker.expiration_time = self.expiration_time
	marker.tech_action = self.is_breakthrough and "breakthrough"
	marker.revealed = self.anomaly_revealed
	marker.rare = self.anomaly_rare
end

DefineClass.SpawnsTunnelOnCityInit = {
	__parents = { "SpawnsOnCityInit" },	
}

DefineClass.SpawnsUndergroundTunnelOnCityInit = {
	__parents = { "SpawnsTunnelOnCityInit" },	

	spawn_class = "UndergroundTunnelMarker",
}

DefineClass.SpawnsSurfaceTunnelOnCityInit = {
	__parents = { "SpawnsTunnelOnCityInit" },	

	spawn_class = "SurfaceTunnelMarker",
}


function OnMsg.CityInitialized(city)
	city:MapForEach("map", "SpawnsOnCityInit", function(spawner)
		spawner:Spawn()
	end)
end
