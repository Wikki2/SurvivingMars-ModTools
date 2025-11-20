DefineClass.BaseRoverBuilding = {
	__parents = { "Building" },
	
	rover_class = false,
	unlock_tech = false,
	hide = true,
	check_supply = false,
	shape_entity = false,
}

function BaseRoverBuilding:GameInit()
	if self.rover_class then
		CreateGameTimeThread(function()
			local rover = PlaceObjectIn(self.rover_class, self)
			local spot = self:GetSpotBeginIndex("Rover")
			local pos, angle = self:GetSpotLoc(spot)
			rover:SetPos(pos)
			rover:SetAngle(angle)
			rover:TransformToEnvironment(GetEnvironment(self))
			DoneObject(self)
		end)
	end
end

DefineClass.RCRoverBuildingBase = { __parents = { "BaseRoverBuilding" }, rover_class = "RCRover" }
DefineClass.RCTransportBuildingBase = { __parents = { "BaseRoverBuilding" }, rover_class = "RCTransport" }
DefineClass.RCExplorerBuildingBase = { __parents = { "BaseRoverBuilding" }, rover_class = "ExplorerRover" }
DefineClass.RCSafariBuildingBase = { __parents = { "BaseRoverBuilding" }, rover_class = "RCSafari" }
DefineClass.SupplyRocketBuildingBase = { __parents = { "RocketBuildingBase" }, construction_rocket_class = false }

function OnMsg.BuildTechRequirements()
	ClassDescendants("BaseRoverBuilding", function(classname, class)
		if class.unlock_tech then
			local requirements = BuildingTechRequirements[classname] or {}
			BuildingTechRequirements[classname] = requirements
			requirements[#requirements + 1] = { tech = class.unlock_tech, hide = class.hide, check_supply = class.check_supply }
		end
	end)
end
