DefineClass.MarsCovertOp = {
	__parents = {"MannedExpeditionTask"},
	id = false,
	
	num_crew = 0,
	crew_specialization = "security",
	sabotage_productions = {
		"metals_production",
		"concrete_production",
		"food_production",
		"raremetals_production",
		"electronics_production",
		"polymers_production",
		"machineparts_production",
		"fuel_production",		
	},
	fail_chance = 0,
	fail_rocket_chance = 0,
	target_player = false,
	standing_change = 0,
	effect = false,
	stolen_drones = 0,
	damage_buildings = 0,
	damage_production = 0,
	recruit_num = 0,
	recruit_type = false,
}

local function CovertOpSuccessParamFunc(displayed_in_notif)
	return {count = #displayed_in_notif, rollover_title = T(422645838153, "Successful Covert Op"), items = displayed_in_notif or empty_table}
end

local function CovertOpFailedParamFunc(displayed_in_notif)
	return {count = #displayed_in_notif, rollover_title = T(163053999171, "Failed Covert Op"), items = displayed_in_notif or empty_table}
end

GameVar("g_CovertOpSuccessNotif", {})
GameVar("g_CovertOpFailedNotif", {})
function MarsCovertOp:Fail(crew)
	local n = #crew
	while #crew > 0 do
		local unit = table.remove(crew)
		if IsValid(unit) then
			DoneObject(unit)
		end
	end
	local data = {reason =  T(473294234248, "Officers caught by <sponsor_name>: <colonist(number)>"),number = n, sponsor_name = self.target_player.display_name }
	RequestStaticDataNotif(g_CovertOpFailedNotif, "CovertOpFailed", false, CovertOpFailedParamFunc,data,MainMap, true)
	--AddOnScreenNotification("CovertOpFailed", nil, {number = n, sponsor_name = self.target_player.display_name}, nil, MainMap)
end

function MarsCovertOp:Execute(rocket)
	local roll = rocket.city:Random(100)
	if roll < self.fail_rocket_chance then
		local data = {reason =  T{482310085773, "Rocket <name> seized by <rival> ", name =  rocket.name, rival = self.target_player.display_name}}
		RequestStaticDataNotif(g_CovertOpFailedNotif, "CovertOpFailed", false, CovertOpFailedParamFunc,data,city:GetMap(), true)
		--AddOnScreenNotification("CovertOpFailedCritical", nil, {rival = self.target_player.display_name}, nil, rocket.city:GetMap())
		DoneObject(rocket)
		DoneObject(self)
		return
	elseif roll < self.fail_rocket_chance + self.fail_chance then	
		self:Fail(rocket.expedition.crew)
		DoneObject(self)
		return
	end
	local effect = self.effect
	local city = rocket.city
	local map = city:GetMap()

	self.target_player.resources.standing = self.target_player.resources.standing + self.standing_change

	if effect == "drones" then
		rocket.expedition.drones = {}
		local drone_class = GetMissionSponsor().drone_class or "Drone"
		local classdef = drone_class and g_Classes[drone_class] or Drone
		for i = 1, self.stolen_drones do
			local drone = classdef:new({ city = city, init_with_command = "Disappear" }, map)
			rocket.expedition.drones[i] = drone
		end
			local data = {reason =  T(510022823342, "Stolen Drones: <drone(number)>"),number = self.stolen_drones, }
			RequestStaticDataNotif(g_CovertOpSuccessNotif, "CovertOpSuccess", false, CovertOpSuccessParamFunc,data, map, true)
		--AddOnScreenNotification("CovertOpSuccess_Drones", nil, {number = self.stolen_drones}, nil, map)
	elseif effect == "tech" then
		local researched = self.target_player.researched_techs
		if researched then 
			local techs = {}
			for _, tech_id in ipairs(researched) do
				if not UIColony:IsTechResearched(tech_id) then
					table.insert(techs, tech_id)
				end
			end
			local tech = table.rand(techs)
			if tech then
				GrantTech(tech)
				local data = {reason =  T(427543634699, "Stolen Tech: <tech_name>"),tech_name = TechDef[tech].display_name }
				RequestStaticDataNotif(g_CovertOpSuccessNotif, "CovertOpSuccess", false, CovertOpSuccessParamFunc,data, city:GetMap(), true)				
				--AddOnScreenNotification("CovertOpSuccess_Tech", nil, {tech_name = TechDef[tech].display_name}, nil, map)
			else
				local research = Max(1000, self.target_player.resources.research_production * 5)
				rocket.city.colony:AddResearchPoints(research)
				local data = {reason =  T(409996467542, "Technological advancements: <research(number)>"),number = research }
				RequestStaticDataNotif(g_CovertOpSuccessNotif, "CovertOpSuccess", false, CovertOpSuccessParamFunc,data, map, true)				
				--AddOnScreenNotification("CovertOpSuccess_Research", nil, {number = research}, nil, map)
			end
		end		
	elseif effect == "colonists" then
		for i = 1, self.recruit_num do
			local sponsor = self.target_player.sponsor
			local data = GenerateColonistData(city, nil, "refugee", {no_traits = true, no_specialization = true, sponsor = sponsor})
			data.init_with_command = {"Disappear", "keep_in_holder"}
			data.arriving = true
			local unit = Colonist:new(data, map)

			local num_traits = (self.recruit_type == "Rare") and city:Random(1, 2) or city:Random(1, 3)
			if sponsor == "NewArk" then
				num_traits = num_traits -1
				unit:AddTrait("Religious")
			end
			for j = 1, num_traits do
				local trait = GetRandomTrait(unit.traits, {}, {}, "Positive", "base")
				unit:AddTrait(trait)
			end
			
			if self.recruit_type == "Rare" then
				local trait = GetRandomTrait(unit.traits, {}, {}, "Rare", "base")
				local trait_text = TraitPresets[trait].display_name
				unit:AddTrait(trait)
				if city:Random(100) < 25 then
					-- add another one
					trait = GetRandomTrait(unit.traits, {}, {}, "Rare", "base")
					unit:AddTrait(trait)
					trait_text = trait_text .. Untranslated(", ") .. TraitPresets[trait].display_name
				end
				local data = {reason =  T(914933616907, "Recruited rare Colonist: <trait_name>"),trait_name = trait_text, }
				RequestStaticDataNotif(g_CovertOpSuccessNotif, "CovertOpSuccess", "CovertOpSuccess", CovertOpSuccessParamFunc,data, map, true)
			--	AddOnScreenNotification("CovertOpSuccess_RareColonist", nil, {trait_name = trait_text}, nil, map)
			elseif self.recruit_type == "Specialists" then
				local choices = {}
				ForEachPresetInGroup("TraitPreset", "Specialization", function(preset)
					if preset.id ~= "none" then
						local weight = 20
						if preset.id == "security" then
							weight = 6
						elseif preset.id == "medic" then
							weight = 14
						end
						table.insert(choices, { weight, preset.id })
					end
				end)
				local item = table.weighted_rand(choices, function(item) return item[1] end)
				unit:AddTrait(item[2])
				
				local data = {reason =  T(407233763193, "Recruited Colonists: <number> <type>"),number = self.recruit_num, type = T(11531, "Specialists"), }
				RequestStaticDataNotif(g_CovertOpSuccessNotif, "CovertOpSuccess", false, CovertOpSuccessParamFunc,data, map, true)
			--	AddOnScreenNotification("CovertOpSuccess_Colonists", nil, {number = self.recruit_num, type = T(11531, "Specialists")}, nil, map)
			else
				local data = {reason =  T(407233763193, "Recruited Colonists: <number> <type>"),number = self.recruit_num,  type = T(547, "Colonists"), }
				RequestStaticDataNotif(g_CovertOpSuccessNotif, "CovertOpSuccess", false, CovertOpSuccessParamFunc,data, map, true)
				--AddOnScreenNotification("CovertOpSuccess_Colonists", nil, {number = self.recruit_num, type = T(547, "Colonists")}, nil, map)
			end
			
			if MilestoneEnactors.Martianborn and city:Random(100) < 50 then
				unit:AddTrait("Martianborn")
			end
			unit:SetHolder(rocket)
			table.insert(rocket.expedition.crew, unit)
		end
		rocket.expedition.num_crew = #rocket.expedition.crew
		self.target_player.resources.colonists = Max(0, self.target_player.resources.colonists - self.recruit_num)
	elseif effect == "sabotage" then
		RivalAISabotageTime[self.target_player.sponsor] = GameTime()
		local total = self.target_player.resources.buildings or 0
		local sabotaged = MulDivRound(total, self.damage_buildings, 100)
		self.target_player.resources.buildings = total - sabotaged
		for _, res in ipairs(self.sabotage_productions) do
			total = self.target_player.resources[res] or 0
			self.target_player.resources[res] = total - MulDivRound(total, self.damage_production, 100)
		end
		local data = {reason =  T(389191899393, "Sabotaged buildings: <number>"),number = sabotaged }
		RequestStaticDataNotif(g_CovertOpSuccessNotif, "CovertOpSuccess", false, CovertOpSuccessParamFunc,data, city:GetMap(), true)				
		--AddOnScreenNotification("CovertOpSuccess_Sabotage", nil, {number = sabotaged}, nil, city:GetMap())
	end
	DoneObject(self)
end

function IsRivalRecentlySabotaged(rival)
	if type(rival) == "table" then
		rival = rival.sponsor
	end
	local t = RivalAISabotageTime[rival]
	return t and (GameTime() - t < 10*const.DayDuration)
end