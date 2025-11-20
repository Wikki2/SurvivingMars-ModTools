DefineClass.FungalFarmBase = {
	__parents = { "ResourceProducer", "ElectricityConsumer", "LifeSupportConsumer" ,"Workplace"},
	
	resource_produced1 = "Food",
	stockpile_spots1 = {"Resourcepile"},
}

function FungalFarmBase.OnCalcProduction_Food(producer, amount_to_produce)
	return MulDivRound(producer.parent.performance, amount_to_produce, 100)
end

function FungalFarmBase.Produce_Food(producer, amount_produced)
	amount_produced = SingleResourceProducer.Produce(producer, amount_produced)
	if producer.resource_produced == "Food" then
		local farm = producer.parent
		Msg("FoodProduced", farm, amount_produced)
	end
	return amount_produced
end

function FungalFarmBase:GameInit()
	self:TransformToEnvironment(GetEnvironment(self))
end

local underground_fungal_farm_production = 14 * const.ResourceScale
local function GetProductionIn(environment)
	return environment == "Surface" and BuildingTemplates.FungalFarm.production_per_day1 or underground_fungal_farm_production
end

function FungalFarmBase:TransformToEnvironment(environment)
	local production = GetProductionIn(environment)
	self:SetBase("production_per_day1", production)
end

function FungalFarmBase:GetBuildMenuProductionText(production_props)
	local amount = GetProductionIn(CurrentMap.mapdata.Environment)
	return T(3967, "Base production: ") .. FormatResource(empty_table, amount, "Food")
end