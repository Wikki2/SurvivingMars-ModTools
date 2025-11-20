DefineClass("MicroGHabitatAutoResolve")

DefineClass.MicroGHabitatBase = {
	__parents = { "LivingBase", "LifeSupportConsumer", "WaypointsObj", "Community", "MicroGHabitatAutoResolve" },
	properties = {
		{ category = "Habitat", template = true, modifiable = true, id = "food_health_change", name = Untranslated("Health change on comfort food consumption"), default = 0, scale = "Stat", editor = "number" },
		{ category = "Habitat", template = true, modifiable = true, id = "food_sanity_change", name = Untranslated("Sanity change on comfort food consumption"), default = 0, scale = "Stat", editor = "number" },
		{ category = "Habitat", template = true, modifiable = true, id = "food_comfort_change", name = Untranslated("Comfort change on comfort food consumption"), default = 0, scale = "Stat", editor = "number" },
	},
	living_attaches = false,
	flags = { efWalkable = true },

	birth_policy = BirthPolicy.Forbidden,
}

function MicroGHabitatBase:OnDestroyed()
	for i = #self.colonists, 1, -1 do
		local colonist = self.colonists[i]
		if IsValid(colonist) then
			colonist:SetDome(false)
		end
	end
	self.colonists = {}
	Residence.OnDestroyed(self)
end

function MicroGHabitatBase:RefreshFreeLivingSpaces()
	self.free_spaces = GatherFreeLivingSpaces({self})
	self.overpopulated = self:GetFreeSpace() <= 0
end

function MicroGHabitatBase:CanVisit()
	if not Community.CanVisit(self) then
		return false
	end

	if not self.free_spaces then
		self:RefreshFreeLivingSpaces()
	end

	return self.free_spaces.inclusive > 0
end

function MicroGHabitatBase:AddResident(unit)
	Residence.AddResident(self, unit)
	self:RefreshFreeLivingSpaces()
end

function MicroGHabitatBase:RemoveResident(unit)
	Residence.RemoveResident(self, unit)
	self:RefreshFreeLivingSpaces()
end

function MicroGHabitatBase:ReserveResidence(unit)
	Residence.ReserveResidence(self, unit)
	self:RefreshFreeLivingSpaces()
end

function MicroGHabitatBase:CancelResidenceReservation(unit)
	Residence.CancelResidenceReservation(self, unit)
	self:RefreshFreeLivingSpaces()
end

function MicroGHabitatBase:OnColonistSpawned(colonist)
	self:RandPlaceColonist(colonist)
end

function MicroGHabitatBase:AddToLabel(label, obj)
	if not LabelContainer.AddToLabel(self, label, obj) then
		return
	end
	if label == "Colonist" then
		self:ReserveResidence(obj)
	end
	return true
end

function MicroGHabitatBase:RemoveFromLabel(label, obj)
	if not LabelContainer.RemoveFromLabel(self, label, obj) then
		return
	end
	if label == "Colonist" then
		self:CancelResidenceReservation(obj)
	end
	return true
end

function MicroGHabitatBase:GetService(need, colonist, starving)
	local serviced = false

	if need == "needFood" then
		local amount_to_eat = colonist:GetEatPerVisit()
		if self:DoesHaveConsumption() and self.consumption_stored_resources >= amount_to_eat then
			self.consumption_stored_resources = self.consumption_stored_resources - amount_to_eat
			assert(self.consumption_stored_resources >= 0 and self.consumption_stored_resources <= self.consumption_max_storage)
			self.consumption_resource_request:AddAmount(amount_to_eat)
			self:UpdateVisualStockpile()
			self:UpdateRequestConnectivity()

			local reason = "comfort food"
			colonist:ChangeHealth(self.food_health_change, reason)
			colonist:ChangeSanity(self.food_sanity_change, reason)
			colonist:ChangeComfort(self.food_comfort_change, reason)
		end
		serviced = colonist:Eat(amount_to_eat) > 0
	end

	return false, serviced
end

function MicroGHabitatBase:CanService(colonist)
	return colonist.residence == self and not colonist.traits.Tourist
end

function MicroGHabitatBase:Service(unit, duration, daily_interest)
	assert(self:CanService(unit))
	LivingBase.Service(self, unit, duration, daily_interest)
end

function MicroGHabitatBase:ChooseResidence(colonist)
	local residence = false
	if self.destroyed then return residence end
	
	local current_residence = colonist.residence
	if current_residence and current_residence == colonist.dome and current_residence:IsSuitable(colonist) then
		residence = current_residence
	end
	return (self:IsSuitable(colonist) and self:GetFreeSpace() > 0) and self or residence
end

function MicroGHabitatBase:CanConsume()
	return true
end

function MicroGHabitatAutoResolve:IsSuitable(colonist)
	return not colonist.traits.Tourist and self:GetScoreFor(colonist.traits) > 0
end

function MicroGHabitatBase:GetUIConsumptionTexts(short)
	local has_food = self:DoesHaveConsumption() and self.consumption_stored_resources > 0
	local sufficient_food = has_food and self.consumption_stored_resources >= g_Consts.eat_food_per_visit

	local res = Building.GetUIConsumptionTexts(self, short)
	if not has_food then
		res.resource = T(13063, "No Comfort <resource(consumption_resource_type)>")
	elseif sufficient_food then
		res.resource = T(13064, "Comfort <resource(consumption_resource_type)><right><resource(consumption_stored_resources,consumption_max_storage,consumption_resource_type)>")
	else
		res.resource = T(13065, "Insufficient comfort <resource(consumption_resource_type)><right><resource(consumption_stored_resources,consumption_max_storage,consumption_resource_type)>")
	end

	return res
end

DefineClass.MicroGHabitatInterior = {
	__parents = {"WaypointsObj", "ComponentAttach"}
}

function SavegameFixups.MicroGHabitatConsumption()
	AllMapsForEach("map", "MicroGHabitatBase", function(habitat)
		habitat.consumption_stored_resources = 0
		habitat.consumption_resource_type = g_Classes.MicroGHabitat.consumption_resource_type
		habitat.consumption_max_storage = g_Classes.MicroGHabitat.consumption_max_storage
		habitat.consumption_amount = g_Classes.MicroGHabitat.consumption_amount
		habitat.consumption_type = g_Classes.MicroGHabitat.consumption_type
		habitat.consumption_resource_stockpile_spot_name = g_Classes.MicroGHabitat.consumption_resource_stockpile_spot_name
	end)
end