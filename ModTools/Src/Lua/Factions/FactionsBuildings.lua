-- base class for buildings which target a single faction

DefineClass.FactionTargetBuilding = {
	__parents = { "Building" },
	factions_target = false,  -- { [faction_id] = true, ... }
}

function FactionTargetBuilding:Init()
	self.factions_target = {}
end

function SavegameFixups.FactionTargetBuildingFactionsTarget()
	AllMapsForEach("map", "FactionTargetBuilding", function(obj)
		obj.factions_target = obj.factions_target or {}
	end)
end

function FactionTargetBuilding:GameInit()
	local faction_id, _ = g_FactionsHolder:GetColonyFactionsSupport("active only")
	if faction_id then
		self:TargetFaction(faction_id, true)
	end
end

function FactionTargetBuilding:AddToCityLabels()
	self.city:AddToLabel("FactionTargetBuilding", self) 
	Building.AddToCityLabels(self)
end

function FactionTargetBuilding:RemoveFromCityLabels()
	self.city:RemoveFromLabel("FactionTargetBuilding", self)
	Building.RemoveFromCityLabels(self)
end

function FactionTargetBuilding:IsFactionTarget(faction_id)
	return self.factions_target and self.factions_target[faction_id]
end

function FactionTargetBuilding:HasFactionTarget()
	for _, val in pairs(self.factions_target) do
		if val then
			return true
		end	
	end
	return false
end

function FactionTargetBuilding:TargetFaction(faction_id, target)
	self.factions_target = self.factions_target or {}
	self.factions_target[faction_id] = target
	self:UpdateWorking()
end

function FactionTargetBuilding:ToggleTargetFaction(faction_id, broadcast)
	local new_val = not (self.factions_target and self.factions_target[faction_id])
	if broadcast then
		for _, bld in ipairs(UIColony.city_labels.labels[self.class]) do
			bld:TargetFaction(faction_id, new_val)
		end		
	else
		self:TargetFaction(faction_id, new_val)
	end	
end

function OnMsg.ActiveFactionsChange(faction_id)
	if not g_FactionsHolder.active_factions[faction_id] then
		UIColony:ForEachLabelObject("FactionTargetBuilding",function( bld)
			if bld.factions_target and bld.factions_target[faction_id]~=nil then
				bld.factions_target[faction_id] = nil
			end
		end)
	end
	if IsKindOf(SelectedObj,"FactionTargetBuilding")then
		ObjModified(SelectedObj)
	end
end

function OnMsg.RecalcFactionSupport(colonist, prev, new)
	if prev~=new and IsKindOf(SelectedObj,"FactionTargetBuilding") and SelectedObj.parent_dome==colonist.dome then
		ObjModified(SelectedObj)
	end
end

DefineClass.MediaCenterBase = {
	__parents = { "GenerateFundingBuildingBase", "FactionTargetBuilding" },
}

function MediaCenterBase:AddToCityLabels()
	GenerateFundingBuildingBase.AddToCityLabels(self)
	FactionTargetBuilding.AddToCityLabels(self)
end

function MediaCenterBase:RemoveFromCityLabels()
	GenerateFundingBuildingBase.RemoveFromCityLabels(self)
	FactionTargetBuilding.RemoveFromCityLabels(self)
end

function MediaCenterBase:BuildingDailyUpdate()
	FactionTargetBuilding.BuildingDailyUpdate(self)
	local dome = self.parent_dome
	dbg(faction_log("*Mediacenter update:"))
	local performance = self.performance
	for faction_id in pairs(g_FactionsHolder.active_factions) do
		if self.factions_target[faction_id] then
			local polarization_def = RadicalizedFactionsPolarizationDefs[faction_id] or FactionDefs[faction_id]:GetDefaultPolarizationDef()
			local star_chances = polarization_def.StarChances
			if ActiveLaws.Policy_EffectiveGoverning then
				star_chances = table.imap(star_chances, function(x) return Min(100, x + 10) end)
			end
			for _, colonist in ipairs(dome.labels.FactionObject) do
				local standing = colonist:GetFactionStanding(faction_id)
				if standing < const.Factions.FactionTargetStanding then
					dbg(faction_log("  adding star for", faction_id))
					colonist:PolarizeWithPerformance(faction_id, star_chances, performance, AsyncRand())
				end
			end
		end
	end
end

DefineClass.SecretPoliceBase = {
	__parents = { "FactionTargetBuilding", "Workplace" },
}

function SecretPoliceBase:BuildingDailyUpdate()
	FactionTargetBuilding.BuildingDailyUpdate(self)
	local dome = self.parent_dome
	local performance = self.performance
	local star_chances = ActiveLaws.Policy_EffectiveGoverning and FactionPolarizationDefs.SecretPolice_Debate_Effective.StarChances or FactionPolarizationDefs.SecretPolice_Debate.StarChances
	local banish = ActiveLaws.Policy_PoliticalOpponents_Banish
	local debate = ActiveLaws.Policy_PoliticalOpponents_Debate or ActiveLaws.Policy_PoliticalOpponents_Outlaw
	for faction_id in pairs(g_FactionsHolder.active_factions) do
		if self.factions_target[faction_id] then
			local count_stolen = 0
			for _, colonist in ipairs(dome.labels.FactionObject) do
				if banish and colonist.faction_supported == faction_id then
					dbg(faction_log("  marking colonist for banishing", faction_id))
					colonist:AddTrait("Banished")
				elseif debate then
					local standing = colonist:GetFactionStanding(faction_id)
					if standing > 0 then
						local chance = AsyncRand(100)
						if chance < MulDivRound(performance, star_chances[standing], 100) then
							colonist:ChangeFactionStanding(faction_id, -1)
							count_stolen = count_stolen + 1
						end
					end
				end
			end
			if count_stolen > 0 then
				dbg(faction_log("  Detention Center stealing stars", faction_id, count_stolen))
			end
		end
	end
end

NotWorkingWarning["NoFactionTarget"] = {sort_key = 610, text = T(211671716586, "No faction selected"), short_text =T(211671716586, "No faction selected") }

function SecretPoliceBase:GetWorkNotPossibleReason()
	if not self:HasFactionTarget() then
		return "NoFactionTarget"
	end
	return FactionTargetBuilding.GetWorkNotPossibleReason(self)
end


DefineClass.EarthEmbassyBase = {
	__parents = { "Workplace" }, 
	
	basic_progress = 0,
	advanced_progress = 0,
}

local function DiplomacyRewardParamsFn(displayed_in_notif)
	return {items = displayed_in_notif or empty_table}
end

GameVar("g_DiplomacyRewardNotif", {})

function GetActiveBasicDiplomacyLaw()
	return
		ActiveLaws.Policy_DiplomacyBasic_Funding or
		ActiveLaws.Policy_DiplomacyBasic_Research or
		ActiveLaws.Policy_DiplomacyBasic_Colonists or
		ActiveLaws.Policy_DiplomacyBasic_Tourists
end

function GetActiveAdvancedDiplomacyLaw()
	return
		ActiveLaws.Policy_DiplomacyAdvanced_Drones or
		ActiveLaws.Policy_DiplomacyAdvanced_Energy or
		ActiveLaws.Policy_DiplomacyAdvanced_Probes or
		ActiveLaws.Policy_DiplomacyAdvanced_Water 
end

function EarthEmbassyBase:BuildingUpdate(delta, day, hour)
	local earth_points = MulDivRound(delta, self.performance, 75) -- earth points are generated with the rate of game time at 75% building performance
	
	local full_bar_basic = PolicyDefs.DiplomacyBasic:GetParameterValue("full_bar_sols") * const.DayDuration
	local full_bar_advanced = PolicyDefs.DiplomacyAdvanced:GetParameterValue("full_bar_sols") * const.DayDuration
	
	self.basic_progress = self.basic_progress + earth_points
	if self.basic_progress > full_bar_basic then
		self.basic_progress = self.basic_progress - full_bar_basic
		if g_Legislature.policies_prepared.DiplomacyBasic then
			local law
			law = ActiveLaws.Policy_DiplomacyBasic_Funding
			if law then
				UIColony.funds:ChangeFunding(law:GetParameterValue("reward_amount")*1000*1000, "Diplomacy")
			else
				law = ActiveLaws.Policy_DiplomacyBasic_Research
				if law then
					local research_points = law:GetParameterValue("reward_amount")
					UIColony:AddResearchPoints(research_points)					
					local data = {points = research_points, resource = "Research", reason =  T{219148717192, "Earth Embassy contribution (Basic Diplomacy law): <resource(points,resource)>",points = research_points, resource = "Research"}, obj_icon_columns = 1,  obj_icon_scale = 700, obj_icon = "UI/Icons/Anomaly_Research"}
					RequestStaticDataNotif(g_GrantRPPNotif, "RPReceived", false, GrantRPParamFunc, data, false, true)
				else
					local now = GameTime()
					law = ActiveLaws.Policy_DiplomacyBasic_Colonists
					if law then
						for i=1, law:GetParameterValue("reward_amount") do
							local colonist = GenerateApplicant(now, MainCity)
							colonist.traits.Tourist = nil
						end
					else
						law = ActiveLaws.Policy_DiplomacyBasic_Tourists
						if law then
							for i = 1, ActiveLaws.Policy_DiplomacyBasic_Tourists:GetParameterValue("reward_amount") do
								local colonist = GenerateApplicant(now, MainCity)
								colonist.traits.Tourist = true
							end
						end
					end
				end
			end
			if law then
				local data = { reason = T{ law:GetParameterValue("reward_text"), reward_amount = law:GetParameterValue("reward_amount")}  }
				RequestStaticDataNotif(g_DiplomacyRewardNotif,"DiplomacyReward", false, DiplomacyRewardParamsFn,data, self:GetMap())
				--AddOnScreenNotification("DiplomacyBasicReward", nil, { reward_text = T{ law:GetParameterValue("reward_text"), reward_amount = law:GetParameterValue("reward_amount")}  } )
			end
		else
			UIColony.funds:ChangeFunding(PolicyDefs.DiplomacyBasic:GetParameterValue("reward_amount")*1000*1000, "Diplomacy")
		end
	end
	
	if g_Legislature.policies_prepared.DiplomacyAdvanced then
		self.advanced_progress = self.advanced_progress + earth_points
		if self.advanced_progress > full_bar_advanced then
			local law = GetActiveAdvancedDiplomacyLaw()
			if law then
				local pod = PlaceBuildingIn(GetPodClass(), MainMap)
				local cargo = { { class = law:GetParameterValue("reward_class"), amount = law:GetParameterValue("reward_amount") } }
				pod:SetCommand("FlyToMars", cargo)
				local data = { reason = T{ law:GetParameterValue("reward_text"), reward_amount = law:GetParameterValue("reward_amount")}  }
				RequestStaticDataNotif(g_DiplomacyRewardNotif,"DiplomacyReward", false, DiplomacyRewardParamsFn,data, self:GetMap())
				--AddOnScreenNotification("DiplomacyAdvancedReward", nil, { reward_text = T{ law:GetParameterValue("reward_text"), reward_amount = law:GetParameterValue("reward_amount") } } )
				self.advanced_progress = self.advanced_progress - full_bar_advanced
			else
				self.advanced_progress = full_bar_advanced -- policy prepared, but no law enacted - keep bar at maximum
			end
		end
	end
end

function EarthEmbassyBase:Getbasic_reward_short()	
	if g_Legislature.policies_prepared.DiplomacyBasic then
		local law =	GetActiveBasicDiplomacyLaw()
		if law then
			return T{law:GetParameterValue("reward_short"), reward_amount = law:GetParameterValue("reward_amount") or ""}
		end
	end
	return T{221825421199, "Funding: <funding(reward_amount,false,true)>", reward_amount = PolicyDefs.DiplomacyBasic:GetParameterValue("reward_amount")}
end

function EarthEmbassyBase:ShowAdvancedInfo()
	return g_Legislature.policies_prepared.DiplomacyAdvanced and GetActiveAdvancedDiplomacyLaw()
end

function EarthEmbassyBase:Getadvanced_reward_short()
	if self:ShowAdvancedInfo() then
		local law = GetActiveAdvancedDiplomacyLaw()
		return T{law:GetParameterValue("reward_short"), reward_amount = law:GetParameterValue("reward_amount") or ""}
	else
		return ""
	end	
end

function EarthEmbassyBase:GetBasicDiplomacyProgress()
	return MulDivRound(self.basic_progress, 100, PolicyDefs.DiplomacyBasic:GetParameterValue("full_bar_sols") * const.DayDuration)
end

function EarthEmbassyBase:GetAdvancedDiplomacyProgress()
	return MulDivRound(self.advanced_progress, 100, PolicyDefs.DiplomacyAdvanced:GetParameterValue("full_bar_sols") * const.DayDuration)
end

function EarthEmbassyBase:Getdiplomacy_action_progress()
	local texts = {}
	if g_Legislature.policies_prepared.DiplomacyBasic then
		local law =	ActiveLaws.Policy_DiplomacyBasic_Research or
						ActiveLaws.Policy_DiplomacyBasic_Colonists or
						ActiveLaws.Policy_DiplomacyBasic_Tourists
		if law then
			texts[#texts+1] = T{law.description, law}
		else
			local law = ActiveLaws.Policy_DiplomacyBasic_Funding
			if law then
				texts[#texts+1] = T{237597665049, "The Earth Embassy provides <funding(reward_amount,false,true)>",  reward_amount = law:GetParameterValue("reward_amount")}
			end
		end
	else
		texts[#texts+1] = T{237597665049, "The Earth Embassy provides <funding(reward_amount,false,true)>",  reward_amount = PolicyDefs.DiplomacyBasic:GetParameterValue("reward_amount")}
	end
	if g_Legislature.policies_prepared.DiplomacyAdvanced then
		local law = GetActiveAdvancedDiplomacyLaw()
		if law then
			texts[#texts+1] = T{law.description, law}
		end
	end	
	return  TList(texts, "\n\n")
end

function OnMsg.GatherUIBuildingPrerequisites(building, reasons)
	if building:IsKindOf("FactionTargetBuilding") and not GetMartianAssemblyBuilding() then
		return table.insert(reasons, T(913496056975, "Requires Martian Assembly"))
	end
end

DefineClass.MinistryBase = {
	__parents = { "Workplace", "ElectricityConsumer", },

	properties = {
		{ template = true, category = "Ministry", id = "ministry_label_1", editor = "combo", name = Untranslated("Ministry Effect Label 1"), default = "", items = function (self, prop_meta, validate_fn) return AllLabelsComboItems() end, },
		{ template = true, category = "Ministry", id = "ministry_label_prop_1", editor = "combo", name = Untranslated("Ministry Effect Label Prop 1"), default = "", items = function (self, prop_meta, validate_fn) return ModifiablePropsCombo() end, },
		{ template = true, category = "Ministry", id = "ministry_label_amount_1", editor = "number", name = Untranslated("Ministry Effect Amount 1"), default = 0, },
		{ template = true, category = "Ministry", id = "ministry_label_percent_1", editor = "number", name = Untranslated("Ministry Effect Percent 1"), default = 0, slider = true, min = -100, max = 1000, },
		{ template = true, category = "Ministry", id = "ministry_label_2", editor = "combo", name = Untranslated("Ministry Effect Label 2"), default = "", items = function (self, prop_meta, validate_fn) return AllLabelsComboItems() end, },
		{ template = true, category = "Ministry", id = "ministry_label_prop_2", editor = "combo", name = Untranslated("Ministry Effect Label Prop 2"), default = "", items = function (self, prop_meta, validate_fn) return ModifiablePropsCombo() end, },
		{ template = true, category = "Ministry", id = "ministry_label_amount_2", editor = "number", name = Untranslated("Ministry Effect Amount 2"), default = 0, },
		{ template = true, category = "Ministry", id = "ministry_label_percent_2", editor = "number", name = Untranslated("Ministry Effect Percent 2"), default = 0, slider = true, min = -100, max = 1000, },
		{ template = true, category = "Ministry", id = "ministry_label_3", editor = "combo", name = Untranslated("Ministry Effect Label 3"), default = "", items = function (self, prop_meta, validate_fn) return AllLabelsComboItems() end, },
		{ template = true, category = "Ministry", id = "ministry_label_prop_3", editor = "combo", name = Untranslated("Ministry Effect Label Prop 3"), default = "", items = function (self, prop_meta, validate_fn) return ModifiablePropsCombo() end, },
		{ template = true, category = "Ministry", id = "ministry_label_amount_3", editor = "number", name = Untranslated("Ministry Effect Amount 3"), default = 0, },
		{ template = true, category = "Ministry", id = "ministry_label_percent_3", editor = "number", name = Untranslated("Ministry Effect Percent 3"), default = 0, slider = true, min = -100, max = 1000, },

		{                 id = "performance",         name = T(835, "Current performance"), default = 0, modifiable = true, editor = "number" , no_edit = true},
	},
}

function MinistryBase:UpdatePerformance()
	local old_performance = self.performance
	Workplace.UpdatePerformance(self)
	local performance = self.performance
	if performance ~= old_performance then
		ReapplyLawEffects()
		self:UnapplyLabelModifiers()
		self:ApplyLabelModifiers()
	end
end

function MinistryBase:ApplyLabelModifier(label, prop, amount, percent, performance)
	amount = Lerp(0, amount, performance, 100)
	percent = Lerp(0, percent, performance, 100)

	local scale = GetModifiablePropScale(prop)
	self.city.colony.city_labels:SetLabelModifier(label, self, Modifier:new{
		prop = prop,
		amount = amount * scale,
		percent = percent,
		id = self,
	})
end

function MinistryBase:ApplyLabelModifiers()
	local performance = self.performance
	
	if self.ministry_label_1 ~= "" then
		self:ApplyLabelModifier(self.ministry_label_1, self.ministry_label_prop_1, self.ministry_label_amount_1, self.ministry_label_percent_1, performance)
	end
	if self.ministry_label_2 ~= "" then
		self:ApplyLabelModifier(self.ministry_label_2, self.ministry_label_prop_2, self.ministry_label_amount_2, self.ministry_label_percent_2, performance)
	end
	if self.ministry_label_3 ~= "" then
		self:ApplyLabelModifier(self.ministry_label_3, self.ministry_label_prop_3, self.ministry_label_amount_3, self.ministry_label_percent_3, performance)
	end
end

function MinistryBase:UnapplyLabelModifiers()
	if self.ministry_label_1 ~= "" then
		self.city.colony.city_labels:SetLabelModifier(self.ministry_label_1, self, nil)
	end
	if self.ministry_label_2 ~= "" then
		self.city.colony.city_labels:SetLabelModifier(self.ministry_label_2, self, nil)
	end
	if self.ministry_label_3 ~= "" then
		self.city.colony.city_labels:SetLabelModifier(self.ministry_label_3, self, nil)
	end
end