--[[
	Objectives

There are 5 objectives as follows: Defined in IndependenceProgress presets
* Finish the colony Founder stage successfully 
* Have 50 colonists
* Build an Assembly
* Pass the "Path to Independence" law
* Complete all Sponsor goals
* Pay a lump sum to the sponsor
--]]
GameVar("g_Independence", false)
GameVar("g_SponsorBuildingsLocks", {})

local independence_techs = 
	{"Independence_Adaptivity", 
	 "Independence_RocketCapacity", 
	 "Independence_Research", 
	 "Independence_MartianbornPerformance", 
	 "Independence_TerraformingProjects"
}
function GetIndependenceTechs()
	local no_terraforming  = IsGameRuleActive("NoTerraforming")
	if no_terraforming then
		table.remove_value(independence_techs, "Independence_TerraformingProjects")
	end
	return independence_techs
end

function CounteResearchedIndependenceTechs()
	local count = 0
	local techs = GetIndependenceTechs()
	for _, tech in ipairs(techs) do
		if UIColony:IsTechResearched(tech) then
			count = count + 1
		end
	end
	return count
end

function CheckColonyGoal()
	local goal = g_FactionsHolder.assembly_choice_goal
	if goal then
		return goal.condition:eval()
	end
end

function TFormat.ColonyGoalObjective()
	local goal = g_FactionsHolder.assembly_choice_goal
	if goal then
		return goal.obective or goal.display_name or Untranslated("")
	end
	return Untranslated("")
end

function LockSponsorBuildings(reason)
	reason = reason or false
	g_SponsorBuildingsLocks[reason] = true
end

function UnlockSponsorBuildings(reason)
	if not reason then
		g_SponsorBuildingsLocks = false
		return
	end
	g_SponsorBuildingsLocks[reason] = nil
	if not next(g_SponsorBuildingsLocks) then
		g_SponsorBuildingsLocks = false
	end
end

function SavegameFixups.IndependenceProgressPresetsCompleted()
	UIColony.independence_progress_presets_completed = UIColony.independence_progress_presets_completed or {}
	for i=1,UIColony.independence_progress do
		UIColony.independence_progress_presets_completed[Presets.IndependenceProgressDef.Default[i].id] = true
	end
end

function UpdateIndependenceProgress()
	if g_Independence or IsGameRuleActive("NoPolitics") then
		return true
	end	
	local count = table.count(IndependenceProgress)
	for i = UIColony.independence_progress + 1, count,1 do
		local state = Presets.IndependenceProgressDef.Default[i]
		if state:CheckCompleted() then
			UIColony.independence_progress = i
			local current, next_state = GetIndependenceProgressPreset()
			if current then
				current:OnEnd()
				UIColony.independence_progress_presets_completed[current.id] = true
			end
			if next_state then
				next_state:OnStart()
			end
			if not IsHUDNotificationShown("IndependenceProgress")then
				 AddHUDNotification("IndependenceProgress")
			end
			ObjModified("IndependenceProgress")
		else
			break
		end	
	end
	
	if UIColony.independence_progress == count	then
		g_Independence = true
		
		-- change goals with independence goals
		ChangeIndependenceGoals()
		
		-- add new technologies
		UnlockIndependenceTechs()
		
		ObjModified("IndependenceProgress")
		Msg("MartianIndependence")
	end
 end	
 
function ChangeIndependenceGoals()
	for i = 1, g_Consts.SponsorGoalsCount do
		local th = SponsorGoalProgress[i].thread
		if th then
			DeleteThread(th)
			SponsorGoalProgress[i].thread =  nil
		end
	end
	local sponsor = Presets.MissionSponsorPreset.Default["Independent"]
	SetupMissionGoals(sponsor)
end

function UnlockIndependenceTechs()
	local techs = GetIndependenceTechs()
	for _, tech in ipairs( techs)do
		UIColony:SetTechDiscovered(tech)
	end
end

-- after payment
function ForceIndependenceState(i)
	local i = i or UIColony.independence_progress + 1
	UIColony.independence_progress = i
	local finished, current = GetIndependenceProgressPreset()
	if finished then
		finished:OnEnd()
		UIColony.independence_progress_presets_completed[current.id] = true
	end
	if current then
		current:OnStart()
	end
	ObjModified("IndependenceProgress")		
	UpdateIndependenceProgress()
end

function PrePaymentEfffects()
	local colonies = g_CurrentMissionParams.idRivalColonies
	if #colonies>0 then
		UIColony.independence_rival = SpawnRivalAI()	
	end
	g_SpecialProjectsDisabled["IndependenceFee"] = nil
	TrytoSpawnSpecialProject(Presets.POI.Default["IndependenceFee"])
	--Start onscreen notification
	UpdateIndependenceFeeNotification()
end

function UpdateIndependenceFeeNotification()
	--Start onscreen notification
	if g_Independence then 
		RemoveOnScreenNotification("SponsorIndependenceFee")
		RemoveAllSpotsForSpecialProject("IndependenceFee")
		return 
	end
	
	local sponsor = GetMissionSponsor()
	local to_pay = sponsor.independence_fee * 1000000000 - g_Consts.IndependenceFeeReduceModifer	
	AddOnScreenNotification("SponsorIndependenceFee",
		function(cur_obj, params, res) 
			if res==1 then 
				UIColony.funds:ChangeFunding(-to_pay,"IndependenceFee")
				RemoveOnScreenNotification("SponsorIndependenceFee")
				RemoveAllSpotsForSpecialProject("IndependenceFee")
				ForceIndependenceState()
				CancelFeeExpedition()
			end 
		end,{independence_fee = to_pay,disabled = function()return {[1] = UIColony.funds:GetFunding()< to_pay} end}) 
end

function SavegameFixups.IndependenceRemovePaymentPOI()
	if g_Independence then 
		RemoveOnScreenNotification("SponsorIndependenceFee")
		RemoveAllSpotsForSpecialProject("IndependenceFee")
	end
end

function CancelFeeExpedition()
	local spot = table.find_value(MarsScreenLandingSpots, "id", "IndependenceFee")
	if spot and spot.rocket then
		 ClearExpeditionRocketSpot(spot.rocket,spot)	
		 DoneObject(spot)
	end
end

function OnMsg.GetAdditionalBuildingLocks(template, locks)
	if not g_Independence then return end	
	-- if Ideological freedom completed then can construct sponsor buildings
	if next(g_SponsorBuildingsLocks) then
		--Can no longer build sponsor buildings
		local sponsor = GetMissionSponsor()
		for i = 1, 3 do
			local sponsor_name = template["sponsor_name"..i]
			local sponsor_status = template["sponsor_status"..i]
			if sponsor_name == sponsor.id and sponsor_status == "required"  then
				locks.independence = true
			end
		end
	end
end
--------------------------

OnMsg.ColonyApprovalPassed = UpdateIndependenceProgress
OnMsg.LawActivated = UpdateIndependenceProgress
OnMsg.LawDeactivated = UpdateIndependenceProgress
OnMsg.GoalComplete = UpdateIndependenceProgress

function CheckAssemblyConstruction(bld)
	if not g_Independence and bld:IsKindOf("MartianAssembly") then
		UpdateIndependenceProgress()
	end
end	
function OnMsg.ConstructionComplete(bld) CheckAssemblyConstruction(bld) end
function OnMsg.AddToCityLabels(bld) CheckAssemblyConstruction(bld) end

function GetIndependenceProgress()
	local list = Presets.IndependenceProgressDef.Default
	local preset = list[UIColony.independence_progress + 1]
	return preset and preset.id
end

function GetIndependencePolicy()
	return PolicyDefs.Independence
end

function GetIndependenceProgressPreset()
	local list = Presets.IndependenceProgressDef.Default
	return list[UIColony.independence_progress], list[UIColony.independence_progress +1]
end

function GetIndependenceStateProgress()
	if g_Independence then
		return false
	end
	local completed, current = GetIndependenceProgressPreset()
	return current and current:GetProgress() or 0
end

function SavegameFixups.IndepdendenceConsts()
	if not g_Consts.ResupplyCargoRocketCost then
		g_Consts.ResupplyCargoRocketCost = const.Cost.ResupplyCargoRocketCost
		g_Consts.base_ResupplyCargoRocketCost = const.Cost.ResupplyCargoRocketCost
	end
	if not g_Consts.ResupplyPassengerRocketCost then
		g_Consts.ResupplyPassengerRocketCost = const.Cost.ResupplyPassengerRocketCost
		g_Consts.base_ResupplyPassengerRocketCost = const.Cost.ResupplyPassengerRocketCost
	end
	if not g_Consts.IndependenceFeeReduceModifer then
		g_Consts.IndependenceFeeReduceModifer = const.Gameplay.IndependenceFeeReduceModifer
		g_Consts.base_IndependenceFeeReduceModifer = const.Gameplay.IndependenceFeeReduceModifer
	end
	if rawget(_G,"g_IndependenceProgress") then
		UIColony.independence_progress = g_IndependenceProgress
	end
end
