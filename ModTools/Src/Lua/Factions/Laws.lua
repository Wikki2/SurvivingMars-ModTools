--[[

Laws are temporary colony states defined in the LawDef preset.
Some of them are "active"; only they affect the colony. They are in the ActiveLaws GameVar, both as [lawdef.id] = instance, and in the array part for enumerating with ipairs.
The value tables in ActiveLaws are instances created from the preset via CreateInstance, because they need to sometimes hold additional values.

Laws can be activated and deactivated, all their effects must be reversible

The law effect is applied in one of several ways:

- the law itself holds a number of LawEffect objects; LawEffect is a base class. Their OnStart methods are called when the law is activated, and OnStop is called when the law is deactivated.
- the simplest and most preferred LawEffect is LawEffectModifyLabel, as it's easy to reason about and edit by designers. If something can be implemented as a LawEffectModifyLabel, it should be. Try to use the labels with the fewest possible objects (e.g. don't target colonists if you can target domes). Consts can also be targeted by modifiers.
- the next possibility is making a custom LawEffect child class for something that will be used several times, e.g. we have LawEffectDisableBuildMenuEntry and LawEffectTurnOffBuildings. If necessary, implement a new one.
- if the LawEffect can be expressed by code that is run on start/stop, use LawEffectCode and write manually code in its function properties OnStart/OnStop
- finally, you can hook anywhere in the game code and check for ActiveLaws["some law id"]; this is the least preferred option but is the most powerful.

Law presets can have Params, and any numbers used in LawEffects should ideally be configured as Params for the corresponding LawDefs, so they can be edited more easily and referenced in texts.

To make LawEffectModifyLabel more usable for weird collections of objects that don't fit exactly an existing label, the FilteredLabel concept is introduced. This is a dynamic label which consists of objects which are:
- from an existing label
- a custom filter function returns true for them
They are maintained by calling UpdateFilteredLabel on a label container (here, UIColony.city_labels) at appropriate times - ideally on some message that changes either the existing label, or the filter function; if not possible, they can be updated periodically. (Laws typically can work "approximately".)

--]]
DefineClass.PresetParamStat = {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "number", default = 0, scale = "Stat", },
	},
	EditorView = Untranslated("Param <Name> = <FormatScale(Value,'Stat')>"),
	EditorName = "New Param (Stat)",
}

DefineClass.PresetParamStringList = {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "string_list", default = false },
	},
	EditorView = Untranslated("Param <Name> = <u(list(Value))>"),
	EditorName = "New Param (string list)",
}

DefineClass.PresetParamProgressModifier= {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "curve4", scale = 1, control_points = 11, 
			min_x = 0, max_x=100, min = 100, columns = 10, max=200, scale_x = 1, orderedX = true, default = curve_points{
			point(0, 100, 100),
			point(10, 100, 100),
			point(20, 100, 100),
			point(30, 100, 100),
			point(40, 100, 100),
			point(50, 100, 100),
			point(60, 100, 100),
			point(70, 100, 100),
			point(80, 100, 100),
			point(90, 100, 100),
			point(100, 100, 100),
		}, },
	},
	EditorName = "New Param (progres percents)",
}

function PresetParamProgressModifier:GetEditorView() 
	local texts = {}
	for i, val in ipairs(self.Value) do
		texts[#texts + 1] = Untranslated(val:x().."-"..val:z().."%")
	end
	return Untranslated("Param <Name> = {").. table.concat(texts,", ").."}"
end

function RecalcEducationPolicyLabels()
	local labels = UIColony.city_labels.labels
	local university_domes, university_connected_domes
	for _, bld in ipairs(labels.MartianUniversity) do
		local dome = bld.parent_dome
		if dome then
			university_domes = university_domes or {}
			university_domes[dome] = dome:GetShapePoints()
			for _, cd in pairs(dome.connected_domes) do
				university_connected_domes = university_connected_domes or {}
				university_connected_domes[cd] = true
			end
		end
	end
	
	-- production buildings in the connected domes of university domes
	UIColony.city_labels:UpdateFilteredLabel("FactoryBuilding", "UniversityConnectedProductionBuildings", function(building)
		local dome = building.parent_dome
		return dome and (university_domes[dome] or university_connected_domes[dome])
	end)
	
	-- outside production buildings with workers living in the connected domes of university domes
	UIColony.city_labels:UpdateFilteredLabel("FactoryBuilding", "UniversityConnectedViaEmployeesProductionBuildings", function(building)
		if building.dome then return end
		for _, shift in ipairs(self.workers) do
			for _, worker in ipairs(shift) do
				local dome = worker.dome
				if dome and (university_domes[dome] or university_connected_domes[dome]) then
					return true
				end
			end
		end
	end)
end

function OnMsg.GatherAllLabels(labels)
	labels.UniversityConnectedProductionBuildings = true
	labels.UniversityConnectedViaEmployeesProductionBuildings = true
	labels.Dome_Preparationist = true
	labels.Workplace_OneShift = true
	labels.Workplace_OneShift_Except_SingleActiveShift = true
	labels.Workplace_TwoShifts = true
	labels.Workplace_ThreeShifts = true
	labels.ResearchBuildings_NearSensorTower = true
	labels.NaturalistHabitat_NearMarsReservation = true
	labels.ColonistHighComfort = false
end

GameTimeRepeat("UpdateEducationPolicyLabels", 5000, function()
	if CurrentMap and CurrentMap.mapdata.GameLogic and UIColony then
		RecalcEducationPolicyLabels()
	end
end)

local function RecalcFilteredLabelInRange(colony, label, filtered_label, bld_class, hex_range)
	local buildings = colony.city_labels.labels[bld_class]
	UIColony.city_labels:UpdateFilteredLabel(label, filtered_label, function(label_bld)
		local map_slot = label_bld:GetMapSlot()
		for _, bld in ipairs(buildings) do
			if map_slot == bld:GetMapSlot() and HexAxialDistance(bld, label_bld) <= hex_range then
				return true
			end
		end
	end)
end

function RecalcSensorTowerResearchBuildings(colony)
	local hex_range = LawDefs.Policy_SensorTowers_ResearchStation:GetParameterValue("hex_range")
	RecalcFilteredLabelInRange(colony, "ResearchBuildings", "ResearchBuildings_NearSensorTower", "SensorTower", hex_range)
end

function RecalcNaturalistHabitatsNearMarsReservations(colony)
	local hex_range = const.Buildings.MarsReservationNaturalistHabitatRange
	RecalcFilteredLabelInRange(colony, "NaturalistHabitat", "NaturalistHabitat_NearMarsReservation", "MarsReservation", hex_range)
	Msg("OnRecalcNaturalistHabitats")
end

local function BuildingChanged(building)
	if building:IsKindOf("SensorTowerBase") then
		DelayedCall(building:GetMap(), 300, RecalcSensorTowerResearchBuildings, building.city.colony)
	elseif building:IsKindOfClasses("MarsReservation", "NaturalistHabitat") then
		DelayedCall(building:GetMap(), 300, RecalcNaturalistHabitatsNearMarsReservations, building.city.colony)
	end
end

function RecalcAdditionalWorkplaceLabels()
	UIColony.city_labels:UpdateFilteredLabel("Workplace", "Workplace_OneShift", function(workplace) return workplace:GetNumOpenShifts() == 1 end)
	UIColony.city_labels:UpdateFilteredLabel("Workplace", "Workplace_OneShift_Except_SingleActiveShift", function(workplace) return workplace:GetNumOpenShifts() == 1 and workplace.active_shift ~= 1 end)
	UIColony.city_labels:UpdateFilteredLabel("Workplace", "Workplace_TwoShifts", function(workplace) return workplace:GetNumOpenShifts() == 2 end)
	UIColony.city_labels:UpdateFilteredLabel("Workplace", "Workplace_ThreeShifts", function(workplace) return workplace:GetNumOpenShifts() == 3 end)
end

GameTimeRepeat("UpdateAdditionalWorkplaceLabels", 5000, function()
	if CurrentMap and CurrentMap.mapdata.GameLogic and UIColony then
		RecalcAdditionalWorkplaceLabels()
	end
end)

OnMsg.ConstructionComplete = BuildingChanged
OnMsg.OnSetWorking = BuildingChanged

function RecalcHighComfortColonist()
	UIColony.city_labels:UpdateFilteredLabel("Colonist", "ColonistHighComfort", function(c) return c.stat_comfort >= g_Consts.HighStatLevel end)
end

function PolicyUpdateGlobalCheckVersion(bld)
	if bld.template_class=="MediaCenter" then
		g_MediaCenterWorkingCheckVersion = g_MediaCenterWorkingCheckVersion + 1	
		if g_MediaCenterWorkingCheckVersion > 100000000 then
			g_MediaCenterWorkingCheckVersion = 0
		end
	end
end

OnMsg.AddToCityLabels = PolicyUpdateGlobalCheckVersion
OnMsg.RemoveFromCityLabels = PolicyUpdateGlobalCheckVersion
OnMsg.OnSetWorking = PolicyUpdateGlobalCheckVersion

function OnMsg.BugReportStart(print_func)
	print_func("Active Laws: ", table.concat(table.keys2(ActiveLaws), ", "))
end

function SavegameFixups.RemovedNeutralLaws()
	local to_remove = {}
	for k, v in pairs(ActiveLaws) do
		if type(k) == "string" then
			if k:ends_with("_Neutral") then
				to_remove[v] = true
			end
		end
	end
	local new_active_laws = {}
	for k, v in ipairs(ActiveLaws) do
		if not to_remove[v] then
			new_active_laws[v.id] = v
			new_active_laws[#new_active_laws+1] = v
		end
	end
	ActiveLaws = new_active_laws
end

function OnMsg.LoadGame()
	local new_active_laws, policies_seen = {}, {}
	for key, law in ipairs(ActiveLaws) do
		local policy = law.policy
		if not policies_seen[policy] then
			new_active_laws[#new_active_laws+1] = law
			new_active_laws[law.id] = law
			policies_seen[policy] = true
		end
	end
	ActiveLaws = new_active_laws
end

function SanityCheckActiveLaws()
	local policies_seen = {}
	for key, law in pairs(ActiveLaws) do
		if type(key) == "number" then
			assert(ActiveLaws[law.id])
			assert(not policies_seen[law.policy])
			policies_seen[law.policy] = true
		elseif type(key) == "string" then
			assert(LawDefs[key])
			assert(table.find_value(ActiveLaws, "id", LawDefs[key].id))
		end
	end
end

function LawChangeTechBoostPerField(colony, law, action)
	local field = law:GetParameterValue("field")
	field = field[1]
	local field_boost = law:GetParameterValue("field_boost")
	local sign = action == "add" and 1 or -1

	local ministries = UIColony.city_labels.labels.MinistryResearch
	local ministry = ministries and ministries[1]
	if ministry and not ministry.destroyed then
		field_boost = MulDivRound(field_boost, Lerp(100, 150, ministry.performance, 100), 100)
	end

	colony.TechBoostPerField[field] = (colony.TechBoostPerField[field] or 0) + sign * field_boost	
end

if Platform.asserts then
	OnMsg.LawActivated = SanityCheckActiveLaws
	OnMsg.LawDeactivated = SanityCheckActiveLaws
end

function ReapplyLawEffects()
	for _, law in ipairs(ActiveLaws) do
		law:ReapplyEffects(UIColony)
	end
end

function RevokeLawsDueToUpkeep()
	local deactivate
	
	local budget = UIColony.funds.funding
	local upkeep_laws
	local total_upkeep = 0
	
	for law_id, law in ipairs(ActiveLaws) do
		local upkeep = law:GetUpkeepFunding()
		if upkeep > 0 then
			upkeep_laws = upkeep_laws or {}
			upkeep_laws[#upkeep_laws + 1] = { law = law, upkeep = upkeep }
			total_upkeep = total_upkeep + upkeep
		end
	end
	if next(upkeep_laws) and total_upkeep > budget then
		table.sortby_field_descending(upkeep_laws, "upkeep")
		for _, l in ipairs(upkeep_laws) do
			if total_upkeep > budget then
				deactivate = deactivate or {}
				deactivate[l.law.id] = l.law
				total_upkeep = total_upkeep - l.upkeep
			end
		end
	end
	
	-- GetEstimatedRP calculates the total RP budget, including the laws upkeep - add it back to get to the initial budget
	local budget = UIColony:GetEstimatedRP() + UIColony:GetEstimatedRP_LawsUpkeep()
	local upkeep_laws
	local total_upkeep = 0
	
	for law_id, law in ipairs(ActiveLaws) do
		local upkeep = law:GetUpkeepRP()
		if upkeep > 0 then
			upkeep_laws = upkeep_laws or {}
			upkeep_laws[#upkeep_laws + 1] = { law = law, upkeep = upkeep }
			total_upkeep = total_upkeep + upkeep
		end
	end
	if next(upkeep_laws) and total_upkeep > budget then
		table.sortby_field_descending(upkeep_laws, "upkeep")
		for _, l in ipairs(upkeep_laws) do
			if total_upkeep > budget then
				deactivate = deactivate or {}
				deactivate[l.law.id] = l.law
				total_upkeep = total_upkeep - l.upkeep
			end
		end
	end
	
	if next(deactivate) then
		local laws_deactivated = {}
		for _, law in pairs(deactivate) do
			law:Deactivate()
			laws_deactivated[#laws_deactivated+1] = law.display_name
		end
		ShowPopupNotification("UpkeepCancelledLaws", { laws_list = TList(laws_deactivated, ", ") })
	end
end

OnMsg.NewDay = RevokeLawsDueToUpkeep

function SavegameFixups.NeedSatisfactionLaws()
	local law = 
		ActiveLaws.Policy_NeedsSatisfaction_Drinking or
		ActiveLaws.Policy_NeedsSatisfaction_Gambling or
		ActiveLaws.Policy_NeedsSatisfaction_Gaming or
		ActiveLaws.Policy_NeedsSatisfaction_Luxury or
		ActiveLaws.Policy_NeedsSatisfaction_Shopping
	if law then
		ActiveLaws[law.id] = nil
		table.remove_entry(ActiveLaws, "id", law.id)
	end
end

function SavegameFixups.PolicyRenegadesCrackdown()
	if ActiveLaws.Policy_Renegades_down then
		ActiveLaws.Policy_Renegades_down = nil
		table.remove_entry(ActiveLaws, "id", "Policy_Renegades_down")
		LawDefs.Policy_Renegades_Crackdown:Activate()
	end
end

DefineClass.Effect_Law = {
	__parents = { "ModEffect" },
	properties = {
		{ id = "Law", editor = "preset_id", default = false, preset_class = "LawDef", },
	},

	EditorName = "Enact Law",
	Description = Untranslated("Enact <Law>"),
}

function Effect_Law:OnDataLoaded(tech)
end

function Effect_Law:OnApplyEffect()
	if self.Law and LawDefs[self.Law] then
		LawDefs[self.Law]:Activate()
	end
end

if Platform.asserts then

function AssertNoPolitics()
	assert(not IsGameRuleActive("NoPolitics") or GameTime() < 1000)
end

OnMsg.LawActivated = AssertNoPolitics
OnMsg.LawDeactivated = AssertNoPolitics
OnMsg.FactionBecomesActive = AssertNoPolitics
OnMsg.FactionBecomesInactive = AssertNoPolitics
OnMsg.LegislatureBeginSession = AssertNoPolitics
OnMsg.LegislatureEndSession = AssertNoPolitics

else

AssertNoPolitics = empty_func

end

