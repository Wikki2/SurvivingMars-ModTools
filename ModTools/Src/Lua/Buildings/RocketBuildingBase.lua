DefineClass.RocketBuildingBase = { __parents = { "BaseRoverBuilding", "RocketLandingSite" }, rover_class = false }

function GetMachineType(class)
	if class == "LanderRocket" then
		return "LanderRocket"
	end
	return "Rocket"
end

function RocketBuildingBase:GameInit()
	CreateGameTimeThread(function()
		g_UITotalRockets = g_UITotalRockets + 1
		local rocket_class = self:GetConstructionRocketEntity()
		local map = self:GetMap()
		local rocket = PlaceBuildingIn(rocket_class, map, {name = GenerateMachineName(GetMachineType(rocket_class))})
		rocket:SetPos(self:GetSpotPos(self:GetSpotBeginIndex("Rocket")))
		rocket:SetAngle(self:GetAngle())
		rocket:SetCommand("Unload")
		rocket.landing_site = PlaceBuildingIn("RocketLandingSite", map)
		local pos = self:GetPos()
		rocket.landing_site:SetPos(pos)
		rocket.landing_site:SetAngle(self:GetAngle())
		DeleteRocketConstruction(pos, map)
		DoneObject(self)
	end)
end

function DeleteRocketConstruction(pos, map)
	local q, r = WorldToHex(pos)
	local object_hex_grid = map.object_hex_grid
	local blds = object_hex_grid:GetObjects(q, r, nil, nil, function(o)
		return IsKindOfClasses(o, "LandingPadBase", "TradePadBase")
	end)
	for _, bld in ipairs(blds) do
		bld.rocket_construction = nil
	end
end

function RocketBuildingBase:GetConstructionRocketEntity()
	if self.construction_rocket_class then
		return self.construction_rocket_class
	end
	return GetMissionSponsor().rocket_class or "SupplyRocket"
end

function OnMsg.ConstructionSiteRemoved(construction_site)
	if construction_site and IsKindOf(construction_site.building_class_proto, "RocketBuildingBase") then
		local pos = construction_site:GetPos()
		DeleteRocketConstruction(pos, construction_site:GetMap())
	end
end