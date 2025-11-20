DefineClass.Colony = {
	__parents = { "InitDone", "UpgradeUnlocks", "Discoveries", "MiniMysteries", "Mysteries", "Challenges", "Research", "Asteroids", "FactionsHolder", "ContinuousEffectsOwner", "Legislature" },

	day = 1, -- start the game at sol 1
	hour = 6, -- start the game at 6am so the solar panels are immediatelly working
	minute = 0,
	
	city_labels = false,
	funds = false,
	planetary_anomalies = false,
	construction_cost = false,
	compound_effects = false,
	deposit_depth_exploitation_research_bonus = 0,
	
	map_seed = false,
	underground_map_unlocked = false,
	underground_welcome_shown = false,
		
	independence_poi_spawned = 0,
	independence_progress = 0,
	independence_progress_presets_completed = false,
	independence_rival = false,
	blackmarket_trade_routes = false,
}

function Colony:Init()
	self.city_labels = LabelContainer:new()
	self.independence_progress_presets_completed = {}
end

function Colony:CityStart()
	local gen = GetRandomMapGenerator()
	if gen then
		self.map_seed = gen.Seed
		gen.init_mysteries = self
	else
		self.map_seed = AsyncRand()
	end	

	self.funds = Funding:new()
	self.planetary_anomalies = PlanetaryAnomalies:new()
	self.construction_cost = ConstructionCost:new()
	self.compound_effects = {}
	
	-- call early mod effects init
	for _, effects in ipairs(ModGlobalEffects) do
		effects:EffectsInit(self)
	end

	local sponsor = GetMissionSponsor()
	sponsor:EffectsInit(self)
	GetCommanderProfile():EffectsInit(self)
	local rules = GetActiveGameRules()
	for _, rule_id in ipairs(rules) do
		local rule = GameRuleDefs[rule_id]
		assert(rule)
		if rule then
			rule:EffectsInit(self)
		end
	end
	g_CurrentMissionParams.idFoundingFaction = not IsGameRuleActive("NoPolitics") and g_CurrentMissionParams.idFoundingFaction or false
	self:SelectMystery() -- should be before research - research items depend on the current mystery
	self:InitResearch()
	UIColony:LoadMapStoredTechs()

	self.city_labels:AddToLabel("Consts", g_Consts)

	local init_funding = GetSponsorModifiedFunding(sponsor.funding, empty_table)
	self.funds:ChangeFunding(init_funding*1000000 - g_CargoCost, "Sponsor")

	--lock mystery resource depot from the build menu
	LockBuilding("StorageMysteryResource")
	LockBuilding("MechanizedDepotMysteryResource")
	LockBuilding("TradePad")

	CreateGameTimeThread(function(self)
		self:GameInitResearch()
		self.tech_will_be_granted = {}
		GetCommanderProfile():EffectsGatherTech(self.tech_will_be_granted)
		if not gen then
			self:InitMysteries()
		end
		self.tech_will_be_granted = false

		self:CheckAvailableTech()
		ActivateDefaultPolicies()
		Msg("LawsInit")
		g_Legislature:ElectMembers()
	end, self)
end

GameVar("UIColony", {})

function OnMsg.NewGame()
	Colony:new(UIColony)
end

function OnMsg.CityStart()
	if #ResupplyItemDefinitions == 0 then
		ResupplyItemsInit()
	end

	UIColony:CityStart()
end
function OnMsg.SaveMap()
	if UIColony then
		UIColony:SaveMapStoredTechs()
	end
end

function Colony:DailyUpdate(day)
	self.planetary_anomalies:UpdatePlanetaryAnomalies(day)

	self.funds:UpdateFunding()
end

function Colony:HourlyUpdate(hour)
	self:HourlyResearch(hour)
	Asteroids.HourlyUpdate(self, hour)
end

function OnMsg.NewMinute(hour, minute)
	if UIColony then
		UIColony.minute = minute
		MainCity.minute = minute
	end
end

function OnMsg.NewHour(hour)
	if UIColony then
		UIColony.hour = hour
		MainCity.hour = hour
		UIColony:HourlyUpdate(hour)
	end
end

function OnMsg.NewDay(day)
	if UIColony then
		UIColony.day = day
		MainCity.day = day
		UIColony:DailyUpdate(day)
	end
end

function TimeToDayHour(time)
	time = time / const.HourDuration + Colony.hour -- time is in sol hours now
	return Colony.day + time / const.HoursPerDay, time
end

function GetTimeOfDay()
	if UIColony then
		return UIColony.hour, UIColony.minute
	end
	return 0, 0
end

function Colony:CreateSessionRand(...)
	return CreateRand(false, g_SessionSeed, ...)
end

function Colony:CreateMapRand(...)
	return CreateRand(true, self.map_seed, ...)
end

function Colony:CreateResearchRand(...)
	if IsGameRuleActive("ChaosTheory") then
		return AsyncRand
	elseif IsGameRuleActive("TechVariety") then
		return self:CreateSessionRand(...)
	else
		return self:CreateMapRand(...)
	end
end

function Colony:GrantTechFromProperties(source)
	for i=1, 5 do
		local tech_name = source["tech"..i]
		if tech_name and tech_name ~= "" then
			self:SetTechResearched(tech_name)
		end
	end
end

function Colony:ChangeGlobalConsts()
	-- directly modify global consts (from sponsor
	local sponsor = GetMissionSponsor()
	for _, mod_const in ipairs(directlyModifiableConsts) do
		local mod_id = mod_const.local_id
		local global_const = mod_const.global_id
		if sponsor:HasMember(mod_id) then
			SetGlobalConst(global_const, sponsor[mod_id])
		end
	end
	
	-- modify global consts with labels (from commander)
	local commander = GetCommanderProfile()
	for _, mod_const in ipairs(modifiableConsts) do
		local mod_id = mod_const.local_id
		local global_const = mod_const.global_id
		local lower_bound = g_Consts[global_const] < g_Consts["base_"..global_const] and - g_Consts[global_const] or - g_Consts["base_"..global_const]
		local mod_amount = commander[mod_id] > lower_bound and commander[mod_id] or lower_bound
		if commander:HasMember(mod_id) then
			if not HasModifiablePropScale(global_const) then
				assert(false, print_format("Trying to modify a non-modifiable property", "Consts", "-", global_const))
				return
			end
			local tech_mod = {Label = "Const", Amount = mod_amount, Prop = global_const}
			self.city_labels:SetLabelModifier("Consts", tech_mod, Modifier:new{
				prop = global_const,
				amount = mod_amount,
				percent = 0,
				id = commander:HasMember("GetIdentifier") and commander:GetIdentifier() or commander.id,
			})
		end
	end
end

function SetGlobalConst(global_const, amount)
	if not HasModifiablePropScale(global_const) then
		assert(false, print_format("Trying to modify a non-modifiable property", "Consts", "-", global_const))
		return
	end
	g_Consts[global_const] = amount
end

function Colony:ApplyModificationsFromProperties()
	local sponsor = GetMissionSponsor()
	self:GrantTechFromProperties(sponsor)
	
	local commander = GetCommanderProfile()
	self:GrantTechFromProperties(commander)
end

GameVar("g_FundingReceived", {})

local function FundingParamFunc(displayed_in_notif)
	local list_items = displayed_in_notif
	return {count = #displayed_in_notif, rollover_title = T(916662434306, "Funding Received"), items = displayed_in_notif or empty_table}
end

GlobalGameTimeThread("FundingReceivedNotif", function()
	HandleNewObjsNotif(g_FundingReceived, "FundingReceived", true, FundingParamFunc, false)
end)

function Colony:SponsorFundingTick(period)
	if ActiveLaws.Independence then return end
	local amount = g_Consts.SponsorFundingPerInterval * 1000000
	local sponsor = GetMissionSponsor()
	amount = amount + (sponsor and sponsor.additional_periodic_funding and sponsor.additional_periodic_funding(sponsor, period) or 0)
	if amount > 0 then
		amount = self.funds:ChangeFunding( amount, "Sponsor" )
		RequestDataNotif(g_FundingReceived,"PeriodicFunding", {reason = T{719376713005, "<sponsor> funding: <funding(number)> ",sponsor = sponsor.display_name or "", number = amount} , reason_icon = Resources.Funding.display_icon_1 }, false, "allow duplicate")
	--	AddOnScreenNotification( "PeriodicFunding", nil, { sponsor = sponsor.display_name or "", number = amount } )
	end
end

function Colony:InitMissionBonuses()
	local sponsor = GetMissionSponsor()
	--Initial cargo capacity (funding is set in City:Init)
	g_Consts:SetBase("CargoCapacity", sponsor.cargo)
	self:ChangeGlobalConsts()
	
	MainMap:CreateGameTimeThread( function()
		while not ActiveLaws.Independence do
			local period = Max(const.HourDuration, g_Consts.SponsorFundingInterval or const.DayDuration)
			Sleep(period)
			self:SponsorFundingTick(period)
		end
	end )
end

GameVar("SponsorGoalProgress", {}) -- goal_id, target, progress, state, GetTargetText, GetProgressText

function AreAllSponsorGoalsCompleted()
	for _, goal_res in ipairs(SponsorGoalProgress) do
		local state = goal_res.state
		if not state or state == "fail" then
			return false
		end
	end
	return true
end

function CountCompletedSponsorGoals()
	local count = 0
	for _, goal_res in ipairs(SponsorGoalProgress) do
		local state = goal_res.state
		if state and state ~= "fail" then
			count = count  + 1
		end
	end
	return count
end

function HasFailedSponsorGoal()
	for _, goal_res in ipairs(SponsorGoalProgress) do
		local state = goal_res.state
		if state == "fail" then
			return true
		end
	end
	return false
end

local function MissionGoalUpdate(sponsor, goal, i)
	local progress = SponsorGoalProgress[i]
	local param1 = sponsor:GetProperty(string.format("goal_%d_param_1", i))
	local param2 = sponsor:GetProperty(string.format("goal_%d_param_2", i))
	local param3 = sponsor:GetProperty(string.format("goal_%d_param_3", i))
	local res = goal:Completed(progress, param1, param2, param3, i)

	progress.state = res and GameTime() or "fail"
	if res then
		progress.progress = progress.target
		param1 = ConvertParam(param1)
		param2 = ConvertParam(param2, type(param1)=="number" and param1>0)
		param3 = ConvertParam(param3, type(param2)=="number" and param2>0)
		local context = {param1 = param1, param2 = param2, param3 = param3}
		local reward = sponsor:GetProperty("reward_effect_"..i)
		reward:Execute(MainMap)
		if reward.AddRewardNotification then
			reward:AddRewardNotification()
		end
		AddHUDNotification("GoalCompleted", {reward_description = T{reward.Description, reward}, context = context, rollover_title = T(4773, "<em>Goal:</em> "), rollover_text = goal.description})
		Msg("GoalComplete", goal)
		if AreAllSponsorGoalsCompleted() then
			Msg("MissionEvaluationDone")
		end
		return 
	end
end

function SetupMissionGoals(sponsor)
	local sponsor = sponsor or GetMissionSponsor()
	for i = 1, g_Consts.SponsorGoalsCount do
		local id = sponsor:GetProperty("sponsor_goal_"..i)
		if id then
			SponsorGoalProgress[i] = {goal_id = id, state = false, GetTargetText = function(self) return self.target or "" end, GetProgressText = function(self) return self.progress or "" end}
			local goal = Presets.SponsorGoals.Default[id]
			if goal then
				SponsorGoalProgress[i].thread = CreateGameTimeThread(MissionGoalUpdate, sponsor, goal, i)
			end
		end
	end
end

GameVar("g_InitialRocketCargo", false)
GameVar("g_InitialCargoCost", 0)
GameVar("g_InitialCargoWeight", 0)

function Colony:GameStart(city)
	if g_RocketCargo then
		g_InitialRocketCargo = table.copy(g_RocketCargo, "deep")
		g_InitialCargoCost = g_CargoCost
		g_InitialCargoWeight = g_CargoWeight
		city:AddResupplyItems(g_RocketCargo)
		ResetCargo()
	else
		ApplyResupplyPreset(city, "Start_medium")
	end

	local sponsor = GetMissionSponsor()

	CreateGameTimeThread(function(city, colony)
		if not g_Tutorial or g_Tutorial.EnableRockets then
			city:CreateSupplyShips()
			local cargo = city.queued_resupply
			city.queued_resupply = {}
			Sleep(1) -- wait for rocket GameInits
			assert(city.labels.SupplyRocket and #city.labels.SupplyRocket > 0)
			cargo.rocket_name = g_CurrentMapParams.rocket_name
			MarkNameAsUsed("Rocket",g_CurrentMapParams.rocket_name_base) 
			city:OrderLanding(cargo, 0, true)
		else
			-- cleanup saved rockets
			local rockets = city.labels.SupplyRocket or empty_table
			
			for i = #rockets, 1, -1 do
				if rockets[i]:GetPos() == InvalidPos() then
					DoneObject(rockets[i])
				end
			end
		end

		sponsor:game_apply(city)
		GetCommanderProfile():game_apply(city)

		-- apply mod effects
		for _, effects in ipairs(ModGlobalEffects) do
			effects:EffectsApply(colony)
		end
		GetMissionSponsor():EffectsApply(colony)
		GetCommanderProfile():EffectsApply(colony)
		local rules = GetActiveGameRules()
		for _, rule_id in ipairs(rules) do
			local rule = GameRuleDefs[rule_id]
			if rule then
				rule:EffectsApply(colony)
			end
		end
		InitApplicantPool()
		colony:ApplyModificationsFromProperties()
	end, city, self)
	
	--mission related
	self:InitMissionBonuses()
	
	if not g_Tutorial and CurrentMap.name ~= "Mod" then
		SetupMissionGoals()
		self:StartChallenge()
	end
end

function OnMsg.CityStart(city)
	UIColony:GameStart(city)
end

function Colony:ForEachLabelObject(label, func, ...)
	self.city_labels:ForEachLabelObject(label, func, ...)
end

function Colony:GetCityLabels(label)
	return self.city_labels.labels[label] or empty_table
end

function Colony:CountDomeLabel(label)
	local count = 0
	for _, dome in ipairs(self.city_labels.labels.Dome) do
		count = count + #dome.labels[label]
	end
	return count
end

function Colony:GetActiveColonyMaps()
	local colonies = {}
	if MainMap then
		colonies[#colonies + 1] = MainMap
	end
	if UndergroundMap and self.underground_map_unlocked then
		colonies[#colonies + 1] = UndergroundMap
	end
	for _,asteroid in pairs(self.asteroids) do
		if asteroid.available then
			colonies[#colonies + 1] = asteroid:GetMap()
		end
	end
	return colonies
end

function Colony:UnlockUnderground()
	self.underground_map_unlocked = UndergroundMap ~= false
end

function Colony:IncrementDepositDepthExploitationLevel(amount)
	self.deposit_depth_exploitation_research_bonus = self.deposit_depth_exploitation_research_bonus + amount
end

function Colony:GetMaxSubsurfaceExploitationLayer()
	return 1 + self.deposit_depth_exploitation_research_bonus
end

function Colony:CountBuildings(label)
	local total = 0
	for _, city in ipairs(Cities) do
		total = total + city:CountBuildings(label)
	end
	return total
end

function Colony:GetWorkshopWorkersPercent()
	local colonists = self:GetCityLabels("Colonist") or empty_table
	local workshops = self:GetCityLabels("Workshop") or empty_table
	if #colonists==0 or #workshops==0 then 
		return 0 
	end
	local workers= 0
	for _, workshop in ipairs(workshops) do
		if workshop.working then
			for i=1, workshop.max_shifts do
				workers = workers + #workshop.workers[i]				
			end
		end
	end
	if workers==0 then 
		return 0 
	end
	local col_count = 0
	for _, colonist in ipairs(colonists) do
		if colonist:CanWork() then
			col_count = col_count + 1
		end
	end
	if col_count==0 then 
		return 0 
	end
	return MulDivRound(workers, 100, col_count)
end

function OnMsg.TechResearched(tech_id, research, first_time)
	if not first_time then
		return
	end
	local sponsor = GetMissionSponsor()
	if not research:IsTechDiscoverable(tech_id) then
		UIColony.funds:ChangeFunding( sponsor.funding_per_breakthrough*1000000, "Sponsor" )
		local now = GameTime()
		for i=1,sponsor.applicants_per_breakthrough do
			GenerateApplicant(now, MainCity)
		end
	else
		UIColony.funds:ChangeFunding( sponsor.funding_per_tech*1000000, "Sponsor"  )
	end
end

-------------- speed buttons
local last_speed = 1
function Colony:SetGameSpeed(factor)
	local current_factor = GetTimeFactor() / const.DefaultTimeFactor
	if factor and factor < current_factor  then
		PlayFX(factor == 0 and "GamePause" or "GameSpeedDown", "start")
	elseif not factor or (factor and factor > current_factor) then
		if current_factor == 0 then
			PlayFX("GamePause", "end")
		else
			PlayFX("GameSpeedUp", "start")
		end
	end
	factor = factor or last_speed
	if factor ~= current_factor then
		if factor == 0 then
			Msg("MarsPause")
		elseif current_factor == 0 and factor > current_factor then
			Msg("MarsResume")
		end
	end
	if factor > 0 then last_speed = factor end
	MainCity:Gossip("GameSpeed", factor)
	SetTimeFactor(const.DefaultTimeFactor * factor, true)
	if factor ~= current_factor then
		Msg("MarsChangeGameSpeed", factor, current_factor)
	end
	HUDUpdateTimeButtons()
	
	HintDisable("HintGameSpeed")
end

function Colony:GetMapDisplayName(map)
	local map_data = map.mapdata
	map_data = map_data or MapData[map.name]
	if map_data then
		if map_data.Environment == "Surface" then
			return T(1233, "Mars")
		elseif map_data.Environment == "Underground" then
			return T(13605, "Underground")
		elseif map_data.Environment == "Asteroid" then
			local idx = table.find(self.asteroids, "map", map) or table.find(self.asteroids, map) -- when the map is MapDescriptor
			if idx then
				return self.asteroids[idx].title
			end
		end
	end
	return T(77, "Unknown")
end

function GetEnvironmentDisplayName(map)
	local mapdata = map.mapdata
	if mapdata.Environment == "Surface" then
		return T(13858, "Surface")
	elseif mapdata.Environment == "Underground" then
		return T(13605, "Underground")
	elseif mapdata.Environment == "Asteroid" then
		return T(13859, "Asteroid")
	end
	return T(77, "Unknown")
end

function GetMapDisplayName(map)
	return UIColony:GetMapDisplayName(map)
end

function HomeColonySpot()
	local spot = table.find_value(MarsScreenLandingSpots, "id", "OurColony")
	spot.map = MainMap
	return spot
end

function OnMsg.ConstructionComplete(bld)
	if IsKindOf(bld, "ElevatorBase") and bld:GetMap() == MainMap then
		UIColony:UnlockUnderground()
	end
end

GameVar("g_GlobalSupportUnlockedSponsors", {})

function GenerateGlobalSupportSponsorsList()
	local sponsors = {}
	local sponsor = GetMissionSponsor()
	for _, preset in pairs(Presets.MissionSponsorPreset.Default) do
		local preset_id = preset.id
		if preset_id and preset_id ~= sponsor.id and not table.has_value(sponsors, preset_id) then
			if preset_id ~= "None" and preset_id ~= "random" and preset_id ~= "TerraInitiative" then
				table.insert(sponsors, preset.id)
			end
		end
	end
	
	UIColony:ChangeTechRepeatable("GlobalSupport", true)
	
	return sponsors
end