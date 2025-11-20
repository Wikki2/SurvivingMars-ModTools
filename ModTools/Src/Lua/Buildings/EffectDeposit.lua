DefineClass.EffectDepositMarker = {
	__parents = { "DepositMarker" },
	properties = {
		{ category = "Deposit", name = T(11450, "Deposit Type"), id = "deposit_type", editor = "combo", items = ClassDescendantsCombo("EffectDeposit"), default = "" },
	},
	
	new_pos_if_obstruct = false,
}

function EffectDepositMarker:SpawnDeposit()
	if not g_Classes[self.deposit_type] then
		StoreErrorSource("silent", self, "Trying to place non-existing effect deposit:", self.deposit_type)
		return
	end
	
	local dep = PlaceObjectIn(self.deposit_type, self)
	dep:SetCollectionIndex(self:GetCollectionIndex())
	return dep
end

--This is not an explorable or minable deposit.
--Instead it gives a certain effect to surrounding buildings.
--`EffectDeposit:AffectBuilding()` will be automatically called once for each building that is in range.
DefineClass.EffectDeposit = {
	__parents = { "SubsurfaceDeposit" },
	
	building_class = "Building",
	fx_actor_class = "SubsurfaceAnomaly",
	city_label = "EffectDeposit",
	ip_template = "ipEffectDeposit",
	list_as_sector_expected = false,
	sector_expected_name = "",
	
	ConstructionStatusName = false,
	ResourceName = "",
	show_pin_toggle = false,
}

function GetBuildingAffectRange(building)
	if IsKindOfClasses(building, "Community", "LowGLabBase") then
		return building:GetSelectionRadiusScale()
	end
	
	return 0
end

local function GameInit_ForEachFn(building, deposit)
	if deposit:CanAffectBuilding(building) then
		local hex_dist = HexAxialDistance(deposit, building)
		local range = GetBuildingAffectRange(building)
		if hex_dist <= range then
			deposit:AffectBuilding(building)
		end
	end
end

function EffectDeposit.GetConstructionStatusText(building, all_deposits)
end

function EffectDeposit:GameInit()
	self:MapForEach("map", self.building_class, GameInit_ForEachFn, self)
end

function EffectDeposit:CanAffectBuilding(building)
	return IsKindOf(building, self.building_class)
end

function EffectDeposit:AffectBuilding(building)
end

local function ConstructionComplete_ForEachFn(deposit, building)
	if deposit:CanAffectBuilding(building) then
		deposit:AffectBuilding(building)
	end
end

function OnMsg.ConstructionComplete(building, dome)
	local range = GetBuildingAffectRange(building)
	building:MapForEach(building, "hex", range, "EffectDeposit", ConstructionComplete_ForEachFn, building)
end

function EffectDeposit:GetInfopanelDetails()
	return ""
end

DefineClass.PrefabFeatureCharPreset_Effect = {
	__parents = { "PrefabFeatureCharPreset" },

	properties = {
		{ category = "Effect", id = "EffectType", name = "Effect Type", editor = "combo", items = ClassDescendantsCombo("EffectDeposit"), default = "" },
	}
}

function PrefabFeatureCharPreset_Effect:GetEditorView()
	return (self.EffectType ~= "") and self.EffectType or "Effect Deposit"
end

function PlaceEffectDeposit(effect_type, params, map)
	local classdef = g_Classes[effect_type]
	if IsKindOf(classdef, "EffectDeposit") then
		return classdef:new(params, map)
	end
end

----

DefineClass.BeautyEffectDeposit = {
	__parents = { "EffectDeposit", "SafariSight" },
	
	building_class = "Community",
	modifier = false,
--	comfort_increase = 10 * const.Scale.Stat, move to a modifieable const BeautyDepositComfortChange
	
	ConstructionStatusName = "BeautyDepositNearby",
	resource = "Beauty",
	display_name = T(11458, "Vista"),
	IPDescription = T(11459, "Improves the Comfort of all residences when in the radius of a Dome."),
	display_icon = "UI/IconsRemaster/Buildings/res_beauty_markers",
	entity = "SignBeautyDeposit",
	
	sight_category = "Environmental Sceneries",
	sight_satisfaction = 3,
	city_label = { "EffectDeposit", "BeautyEffectDeposit", "Vista", },
}

function BeautyEffectDeposit:GetInfopanelDetails()
	return T{11460, "Comfort boost<right><resource(comfort_increase)>", comfort_increase = g_Consts.BeautyDepositComfortChange,self}
end

function BeautyEffectDeposit:Init()
	self.encyclopedia_id = "Colonist"
	self.modifier = Modifier:new{
		prop = "dome_comfort",
		amount = g_Consts.BeautyDepositComfortChange,
		percent = 0,
		id = "Beauty Effect Deposit",
	}
end

function  BeautyEffectDeposit_GetComfortChange(building)
	return building.open_air and g_Consts.BeautyDepositOpenComfortChange or g_Consts.BeautyDepositComfortChange
end

function BeautyEffectDeposit:AffectBuilding(building)
	local comfort_change =  BeautyEffectDeposit_GetComfortChange(building)
	building:UpdateModifier("add", self.modifier, comfort_change, self.modifier.percent)
	building.city:AddToLabel("DomeNearBeautyDeposit", building)
end

function BeautyEffectDeposit.GetConstructionStatusText(building, all_deposits)
	local sum = #all_deposits * BeautyEffectDeposit_GetComfortChange(building) / const.Scale.Stat
--	for i,deposit in ipairs(all_deposits) do
--		sum = sum + deposit.comfort_increase / const.Scale.Stat
--	end
	return T{12263, "Vista - Comfort of residences in the Dome will be increased by <sum>", sum = sum}
end

function UpdateDomeNearBeautyDepositLabelModifier()
	UIColony:ForEachLabelObject("DomeNearBeautyDeposit", function(dome) 
		dome:SetModifier("dome_comfort", "Beauty Effect Deposit",BeautyEffectDeposit_GetComfortChange(dome), 0 )
	end)
end

function OnMsg.ConstValueChanged(prop, old_value, new_value)
	if prop == "BeautyDepositComfortChange" or prop == "BeautyDepositOpenComfortChange" then
		UpdateDomeNearBeautyDepositLabelModifier()
	end
end

function OnMsg.OpenAirBuildingsChanged()
	UpdateDomeNearBeautyDepositLabelModifier()
end
----

DefineClass.ResearchEffectDeposit = {
	__parents = { "EffectDeposit", "Modifiable" },
	
	modifier = false,
	properties = {
		{ id = "research_increase", default = 10, modifiable = true, editor = "number", },
	},
	research_increase_options = { 10, 15, 20 },
	city_label = { "EffectDeposit", "ResearchEffectDeposit" },
	
	ConstructionStatusName = "ResearchDepositNearby",
	list_as_sector_expected = true,
	sector_expected_name = T(311, "Research"),
	resource = "Research",
	display_name = T(11461, "Research Site"),
	IPDescription = T(11462, "Boosts research production when in radius of a Dome or outside research facility."),
	display_icon = "UI/IconsRemaster/Buildings/research",
	entity = "SignResearchDeposit",
}

function ResearchEffectDeposit:GetInfopanelDetails()
	return T{11463, "Research boost<right><percent(research_increase)>", self}
end

function ResearchEffectDeposit:Init()
	self.research_increase = table.rand(self.research_increase_options)
	self.modifier = Modifier:new{
		prop = "ResearchPointsPerDay",
		amount = 0,
		percent = self.research_increase,
		id = "Research Effect Deposit",
	}
end

function ResearchEffectDeposit:CanAffectBuilding(building)
	return (IsKindOf(building, "ResearchBuilding") and not building.dome_required) or IsKindOf(building, "Dome")
end

function ResearchEffectDeposit:AffectBuilding(building)
	if IsKindOf(building, "ResearchBuilding") and not building.dome_required then
		building:UpdateModifier("add", self.modifier, self.modifier.amount, self.modifier.percent)
	elseif IsKindOf(building, "Dome") then
		building:SetLabelModifier("ResearchBuildings", self, self.modifier, false)
	end
end

function ResearchEffectDeposit.GetConstructionStatusText(building, all_deposits)
	local sum = 0
	for i,deposit in ipairs(all_deposits) do
		sum = sum + deposit.research_increase
	end
	return T{12264, "Research Site - all Research in the Dome will be increased by <percent(sum)>.", sum = sum}
end

function SavegameFixups.ResearchEffectDepositLabel()
	AllMapsForEach("map", "ResearchEffectDeposit", function(o)
		o:AddToCitiesLabel()
	end)
end

function OnMsg.GatherAllLabels(labels)
	labels.ResearchEffectDeposit = true
	labels.BeautyEffectDeposit = true
	labels.MoraleEffectDeposit = true
	labels.Vista = true
end

----

DefineClass.MoraleEffectDeposit = {
	__parents = { "EffectDeposit" },
	
	modifier = false,
	morale_increase = 10 * const.Scale.Stat,
	
	ConstructionStatusName = "MoraleDepositNearby",
	resource = "Morale",
	display_name = T(11458, "Vista"),
	IPDescription = T(13600, "Improves the Morale of all residences when in the radius of a Dome."),
	display_icon = "UI/IconsRemaster/Buildings/res_beauty_markers.png",
	entity = "SignBeautyDeposit",
	city_label = { "EffectDeposit", "MoraleEffectDeposit", "Vista", },
}

function MoraleEffectDeposit:GetInfopanelDetails()
	return T{13601, "Morale boost<right><resource(morale_increase)>", self}
end

function MoraleEffectDeposit:Init()
	self.encyclopedia_id = "Colonist"
	self.modifier = Modifier:new{
		prop = "dome_morale",
		amount = self.morale_increase,
		percent = 0,
		id = "Morale Effect Deposit",
		display_text = self.display_name,
	}
end

function MoraleEffectDeposit:SetMoraleIncrease(increase)
	self.morale_increase = increase
	self.modifier.amount = self.morale_increase
end

function MoraleEffectDeposit:AddMoraleIncrease(increase)
	self.morale_increase = self.morale_increase + increase
	self.modifier.amount = self.morale_increase
end

function MoraleEffectDeposit:CanAffectBuilding(building)
	return IsKindOfClasses(building, "Community")
end

function MoraleEffectDeposit:AffectBuilding(building)
	building:UpdateModifier("add", self.modifier, self.modifier.amount, self.modifier.percent)
end

function MoraleEffectDeposit.GetConstructionStatusText(building, all_deposits)
	local sum = 0
	for i,deposit in ipairs(all_deposits) do
		sum = sum + deposit.morale_increase / const.Scale.Stat
	end
	return T{13603, "Vista - Morale of residences in the Dome will be increased by <sum>", sum = sum}
end
