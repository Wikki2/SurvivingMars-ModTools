DefineClass.ResourcePile = {
	__parents = { "TaskRequester", "Shapeshifter", "InfopanelObj" },
	flags = { efRemoveUnderConstruction = true, gofPermanent = true, gofTemporalConstructionBlock = true },
	properties = {
		{ id = "resource", editor = "text", default = "WasteRock", no_edit = true },
	},
	entity = "Resource",
	amount = 0,
	transport_request = false,
	display_name = T(692, "Resources"),
	description = T(693, "A pile of processed resources, available for your Drones."),
	ip_template = "ipResourcePile",
	
	parent_dome = false,
}

function ResourcePile:GameInit()
	self:SetResource(self.resource)
end

function ResourcePile:DoesHaveSupplyRequestForResource(resource)
	return self.resource == resource and self.transport_request
end

function ResourcePile:CreateResourceRequests()
	self.transport_request = self:AddSupplyRequest(self.resource, self.amount, const.rfSpecialDemandPairing)
end

function ResourcePile:SetResource(resource)
	SetPileResource(self, resource)
end

function ResourcePile:DroneLoadResource(drone, request, resource, amount)
	if self:GetStoredAmount() <= 0 then
		DoneObject(self)
	end
end

function ResourcePile:RoverWork(rover, request, resource, amount)
	if self:GetStoredAmount() <= 0 then
		DoneObject(self)
	end
end

function ResourcePile:GetDisplayName()
	if self.resource == "WasteRock" then
		return T(694, "Waste Rock Pile")
	else
		local res = self.resource
		local icon = "<imagecolumn " .. Resources[res].display_icon .. " 2 1>"

		return T{306340646903, "<res_icon><resource(res)>", res = res, res_icon = icon}
	end
end

function ResourcePile:GetDescription()
	if self.resource == "WasteRock" then
		return T(3673, "A pile of Waste Rock")
	else 
		return self.description
	end
end

function ResourcePile:GetIPIcon()
	if self.resource == "WasteRock" then
		return "UI/IconsRemaster/Buildings/dumping_site.png"
	end
	return string.format("UI/IconsRemaster/Buildings/box_%s.png", string.lower(self.resource))
end

function ResourcePile:GetStoredAmount()
	local request = self.transport_request
	if request then
		return request:GetActualAmount()
	else
		return self.amount
	end
end

function ResourcePile:GetTargetAmount()
	local request = self.transport_request
	if request then
		return request:GetTargetAmount()
	else
		return self.amount
	end
end

function ResourcePile:GetShapePoints()
	return GetEntityOutlineShape(nil)
end

function ResourcePile:AddAmount(amount)
	local request = self.transport_request
	if request then
		request:AddAmount(amount)
	else
		self.amount = self.amount + amount
	end
end

local function ResourceFilter(pile, resource)
	return pile.resource == resource
end

function PlaceResourcePile(pos, resource, amount, map)
	local pile = map:MapFindNearest(pos, pos, const.HexSize, "ResourcePile", ResourceFilter, resource)
	if pile then
		pile:AddAmount(amount)
	else
		local dome_at_pt = GetDomeAtPoint(map.object_hex_grid, pos)
		pile = PlaceObjectIn("ResourcePile", map, {resource = resource, amount = amount, parent_dome = dome_at_pt})
		pile:SetPos(pos)
	end
	
	return pile
end
