DefineClass.MarsScreenRival = {
	__parents = {"MarsScreenPointOfInterest"},
	spot_type = "rival",
	logo_id = false,
	add_hr_info_onplace = true,
}

local old_ReloadMissionParams = ReloadMissionParams
function ReloadMissionParams(override)
	old_ReloadMissionParams(override)
	if not override and not DataLoaded then
		return -- wait for data loaded event.
	end
	ReloadRivalColonySponsors()
end

function ReloadRivalColonySponsors()
	local ais = Presets.DumbAIDef and Presets.DumbAIDef.MissionSponsors
	if ais then
		MissionParams.idRivalColonies.items = {}
		ForEachPresetInGroup("DumbAIDef", "MissionSponsors", function(preset, group, items) items[#items + 1] = preset end, MissionParams.idRivalColonies.items)
	end
end

MissionParams.idRivalColonies = {
	display_name = T(11034, "Rival Colonies"),
	display_name_caps = T(11035, "RIVAL COLONIES"),
	descr = T(11190, "Choose up to three rival colonies to compete against. They will compete for Milestones and Planetary Anomalies and give you the opportunity to trade resources with them."),
	gamepad_hint = T(11191, "<ButtonA> Choose Rival Colonies"),
	SortKey = 40000,
	empty_on_start = true,
}

local function RivalColoniesCombo()
	local id = "idRivalColonies"
	local items = {}
	for k,v in ipairs(MissionParams[id].items) do
		if v.filter == nil or v.filter == true or (type(v.filter) == "function" and v:filter()) then
			items[#items + 1] = {
				value = v.id,
				text = T{11438, "<new_in(new_in)>", new_in = v.new_in} .. v.display_name,
				rollover = GetEntryRollover(v),
				item_type = id,
			}
		end
	end
	return items
end

function GetUIRivalSlots()
	local items = {}
	local value = MissionParams.idRivalColonies
	for i = 1, 3 do
		local id = g_CurrentMissionParams.idRivalColonies[i]
		local rival_name = DumbAIDefMap[id].display_name
		items[#items + 1] = {
			id = "slot" .. i,
			slot_id = i,
			name = T{11532, "Rival <num>", num = i},
			title = T(11533, "RIVAL COLONY"),
			descr = T(11534, "Choose a rival colony to compete against. They will compete for Milestones and Planetary Anomalies and give you the opportunity to trade resources with them."),
			gamepad_hint = value.gamepad_hint,
			editor = "choice",
			items = function()
				return RivalColoniesCombo()
			end,
		}
	end
	return items
end

function GetRivalColoniesNames()
	local text = {}
	local colonies = g_CurrentMissionParams.idRivalColonies
	for i, colony_id in ipairs(colonies) do
		text[#text + 1] = T{702134051585, "Rival <num>: <name>", num = i, name = DumbAIDefMap[colony_id].display_name}
	end
	return table.concat(text, "\n")
end

GameVar("RivalAIs", false)
GameVar("RivalAISabotageTime", {})
GameVar("DistressCallCooldownEnd", false)

local function PickUnusedAISponsor()
	local filtered = {}
	ForEachPresetInGroup("DumbAIDef", "MissionSponsors", function(preset, group)
		local used = false
		if preset.id == "random" or preset.id == "none" or preset.id == g_CurrentMissionParams.idMissionSponsor then
			used = true
		end
		if not used then
			for id, _ in pairs(RivalAIs) do
				if id == preset.id then
					used = true
					break
				end
			end
		end
		if not used then
			local colonies = g_CurrentMissionParams.idRivalColonies or empty_table
			for _, id in ipairs(colonies) do
				if id == preset.id then
					used = true
				end	
			end	
		end	
		if not used then
			filtered[#filtered + 1] = preset
		end
	end)
	return table.rand(filtered)
end

local function GetUnusedLogos()
	local logos = {}
	ForEachPreset("MissionLogoPreset", function(preset, group, logos)
		local used = false
		if preset.id == g_CurrentMissionParams.idMissionLogo then
			used = true
		end
		if not used then
			for name, _ in pairs(RivalAIs) do
				if MarsScreenLandingSpots[name].logo_id == preset.id then
					used = true
					break
				end
			end
		end
		if not used then
			logos[#logos + 1] = preset.id
		end
	end, logos)
	return logos
end

DistressCallResources = {	"Metals", "Concrete", "Food", "Polymers", "Electronics", "MachineParts",}
local DistressCallResources = DistressCallResources
RivalDistressResourcesDropDownItems = {}
for i, name in ipairs(DistressCallResources) do
	RivalDistressResourcesDropDownItems[i] = { value = name, text = GetResourceInfo(name).display_name }
end

HelpOfferBasic = 
{
	{ai_res = "metals",   game_res = "Metals",      min =200,  help = 100000 }, 
	{ai_res = "concrete", game_res = "Concrete",    min = 200, help = 100000 }, 
	{ai_res = "food",     game_res = "Food",        min = 500, help = 50000},
}
local HelpOfferBasic = HelpOfferBasic
HelpOfferAdvanced = 
{
	{ai_res = "polymers",     game_res = "Polymers" ,   min = 500, help = 50000 }, 
	{ai_res = "machineparts", game_res = "MachineParts",min = 500, help = 25000 }, 
	{ai_res = "electronics",  game_res = "Electronics", min = 500, help = 25000},
}
local HelpOfferAdvanced = HelpOfferAdvanced

function DumbAIPlayer:GetCoupleOfTechsToExchange()
	self.tech_exchange_couples = false
	local researched = self.researched_techs
	if not researched then return false end
	
	-- get different tech couples
	local to_player = {}
	for _, tech_id in ipairs(researched) do
		if not UIColony:IsTechResearched(tech_id) then
			to_player[#to_player + 1] = {tech = tech_id, cost = UIColony.tech_status[tech_id].cost}
		end
	end

	table.sortby(to_player,"cost")
	
	local to_ai = {}
	for  tech_id, status in pairs(UIColony.tech_status) do
		if status.researched and not table.find(researched, tech_id) then
			to_ai[#to_ai + 1] = {tech = tech_id, cost = status.cost}
		end
	end
	table.sortby(to_ai,"cost")
	self.tech_exchange_couples = {tech_to_player = to_player[#to_player], tech_to_ai = to_ai[#to_ai],to_player,to_ai }
	-- return most expensive couple
	return to_player[#to_player], to_ai[#to_ai]
end

function DumbAIPlayer:Gettech_player()
	local tech1 = self.tech_exchange_couples and self.tech_exchange_couples.tech_to_ai or ""
	return tech1 and TechDef[tech1.tech].display_name or ""
end

function DumbAIPlayer:Gettech_ai()
	local tech2 = self.tech_exchange_couples and self.tech_exchange_couples.tech_to_player or ""
	return tech2 and TechDef[tech2.tech].display_name or ""
end

function DumbAIPlayer:GetResourcesHelpOffer(resource_type)
	local items = {}
	local resources = resource_type=="basic" and HelpOfferBasic or HelpOfferAdvanced
	for i, res in ipairs(resources) do
		local count = self.resources[res.ai_res]
		items[#items + 1] = {
			choice_text = T{883661504598, "<resource(res)>", res = res.game_res},
			extra_text = T{11535, "send rocket carrying <resource>",resource = FormatResourceValueMaxResource(empty_table, res.help,res.game_res)},
			enabled = count<= res.min,
			offer = res,			
		}
	end
	return items	
end

-- distress call
function DumbAIPlayer:DistressCallForResource(cargo)	
	local res = self.resources
	local ai_res = string.lower(self.distress_resource)
	
	local min, max = g_Consts.DistressCallMinResourceAmount, g_Consts.DistressCallMaxResourceAmount
	if res[ai_res] - g_Consts.DistressCallResourceThreshold <= 0 then
		return false, {}
	end
	local amount = Clamp(AsyncRand(max - min) + min + 1, 0, res[ai_res] - g_Consts.DistressCallResourceThreshold)
	local cargo  = cargo or {}
	cargo[#cargo +1] = {class = self.distress_resource, amount = amount}
	res[ai_res] = res[ai_res] - amount
	if #cargo > 0 then
		local rocket = PlaceBuildingIn("ForeignAidRocket", MainMap, {sponsor_id = self.sponsor, logo_id = MarsScreenLandingSpots[self.sponsor].logo_id})
		cargo.rocket_name = _InternalTranslate(T(11194, "Foreign Aid Rocket"))
		rocket:SetCommand("FlyToMars", cargo)
	end
	return true, cargo
end

function DumbAIPlayer:GetNegotiationsContactTitle()
	return T{11536, "Diplomacy - <DisplayName>", self}	
end

function DumbAIPlayer:GetNegotiationsCovertOpsTitle()
	return T{11537, "Covert Ops - <DisplayName>", self}	
end

local risk_failure = T(11709, ", risk of failure")
local risk_dangerous = T(11656, ", very dangerous")

function DumbAIPlayer:GetRiskTextDrones()
	local standing = self.resources.standing
	return IsRivalStanding(standing, "hostile") and risk_failure or ""
end

function DumbAIPlayer:GetRiskTextTechs()
	local standing = self.resources.standing
	return IsRivalStanding(standing, "bad") and risk_failure or IsRivalStanding(standing, "hostile")  and risk_dangerous or ""
end

function DumbAIPlayer:GetRiskTextColonists()
	local standing = self.resources.standing
	return (IsRivalStanding(standing, "bad") or IsRivalStanding(standing, "hostile")) and risk_dangerous or ""
end

function DumbAIPlayer:GetRiskTextSabotage()
	local standing = self.resources.standing
	return (IsRivalStanding(standing, "bad") or IsRivalStanding(standing, "hostile")) and risk_dangerous or T(11655, ", higher risk")
end


function SpawnRivalAI(preset, logos)
	preset = preset or PickUnusedAISponsor()
	if preset then
		logos = logos or GetUnusedLogos()
		local logo = GetDefaultMissionSponsorLogo(preset.id)
		local idx = logo and table.find(logos, logo)
		if not idx then
			logo, idx = table.find_value(logos, "MarsExpress")
		end
		BuildMenuPrerequisiteOverrides["TradePad"] = nil
		local obj = DumbAIPlayer:new{
			think_interval = const.HourDuration,
			production_interval = const.DayDuration,
			trade_routes = {},
			sponsor = preset.id,
			display_name = preset.display_name,
			compete_items = {},
			last_completed_milestone = false,
			constructed_wonders = {},
			researched_techs = {},
			
			tech_exchange_couples = false, -- calculated techs that can be exchanged with the player, the ones that player has and the ones that ai has
			help_offer = false, -- data for ofered help from the player
			distress_resource = false, -- data for needed reource
			trade_route_expiration = SessionRandom:Random(30, 50),
		}

		obj:AddAIDef(preset)
		obj:AddAIDef(Presets.DumbAIDef.Default.default)
		obj:CreateAIThinkThread()
		RivalAIs[preset.id] = obj
		local lat, long = GenerateMarsScreenPoI("rival")
		MarsScreenRival:new{
			id = preset.id,
			latitude = lat,
			longitude = long,
			display_name = T{11038, "Colony of <sponsor>", sponsor = preset.display_name},
			logo_id = logo,
		}
		table.remove(logos, idx)
		return obj
	end
end

function DeleteRivalAI(rival)
	for _, item in ipairs(rival.compete_items) do
		RemoveOnScreenNotification(item.notification_id)
	end
	while #rival.trade_routes >0 do
		CloseTradeRoute(rival)
	end
	DoneObject(MarsScreenLandingSpots[rival.sponsor])
	RivalAIs[rival.sponsor] = nil
	DoneObject(rival)
end

function OnMsg.OurColonyPlaced()
	local colonies = g_CurrentMissionParams.idRivalColonies
	if #colonies == 0 then return end
	--initialize rivals
	RivalAIs = {}
	local logos = GetUnusedLogos()
	for _, id in ipairs(colonies) do
		if id ~= "none" then
			local preset = (id == "random") and PickUnusedAISponsor() or Presets.DumbAIDef.MissionSponsors[id]
			if preset then
				SpawnRivalAI(preset, logos)
			end
		end
	end
	Msg("RivalsSpawned")
end

RivalStandings = {
	{name = T(11070, "Hostile"),   id = "hostile",  min = function()return -10000 end,                            max = function()return g_Consts.RivalStandingHostile end},
	{name = T(11071, "Bad"),       id = "bad",      min = function()return g_Consts.RivalStandingHostile+1 end, max = function()return g_Consts.RivalStandingBad end},
	{name = T(11072, "Neutral"),   id = "neutral",  min = function()return g_Consts.RivalStandingBad+1 end,     max = function()return g_Consts.RivalStandingNeutral end},
	{name = T(11073, "Good"),      id = "good",     min = function()return g_Consts.RivalStandingNeutral+1 end, max = function()return g_Consts.RivalStandingGood end},
	{name = T(11074, "Excellent"), id = "excellent", min = function()return g_Consts.RivalStandingGood+1 end,    max = function() return 10000 end },
}

function RivalStandingCombo()
	return RivalStandings
end

for idx, data in ipairs(RivalStandings) do
	RivalStandings[data.id] = data
end

function IsRivalStanding(standing, id)
	local data = RivalStandings[id]
	return standing >= data.min() and standing <= data.max()
end

function GetStandingText(standing)
	for i=1,#RivalStandings do
		local data = RivalStandings[i]
		if standing >= data.min() and standing <= data.max() then
			return data.name, data
		end	
	end	
end

function DistressCallAllowed()
	return RivalAIs and next(RivalAIs) and true or false
end

function DistressCallEnabled()
	return not DistressCallCooldownEnd or DistressCallCooldownEnd <= GameTime()
end

RivalResToCargoName = {
	metals = "Metals",
	concrete = "Concrete",
	food = "Food",
	polymers = "Polymers",
	electronics = "Electronics",
	machineparts = "MachineParts",
}
local RivalResToCargoName = RivalResToCargoName

local function choose_res(rival_res, storage, res)
	if rival_res[res] > g_Consts.RivalAIMinResourceAmount and storage:GetAvailable(RivalResToCargoName[res]) / const.ResourceScale < g_Consts.DistressCallResourceThreshold then
		return true
	end
end

RivalBasicResources = {"metals", "concrete", "food"}
local RivalBasicResources = RivalBasicResources
RivalAdvancedResources = {"polymers", "electronics", "machineparts"}
local RivalAdvancedResources = RivalAdvancedResources

local function RivalTrySendResources(id, rival, resource)
	local cargo = {}
	local sent_help = false
	local res = rival.resources
	local storage = GetCityResourceOverview(MainCity)
	local chosen = {}
	if resource == "basic" then
		for _, r in ipairs(RivalBasicResources) do
			if choose_res(res, storage, r) then
				chosen[#chosen + 1] = r
			end
		end
	elseif resource == "advanced" then
		for _, r in ipairs(RivalAdvancedResources) do
			if choose_res(res, storage, r) then
				chosen[#chosen + 1] = r
			end
		end
	end
	
	if resource == "basic" or resource == "advanced" then
		local min, max = g_Consts.DistressCallMinResourceAmount, g_Consts.DistressCallMaxResourceAmount
		if #chosen <= 0 then
			min, max = min / 2, max / 2
			local t = table.copy(resource == "basic" and RivalBasicResources or RivalAdvancedResources)
			local count = AsyncRand(2) + 1
			for i = 1, count do
				local idx = AsyncRand(#t) + 1
				chosen[#chosen + 1] = t[idx]
				table.remove(t, idx)
			end
		end
		for i, r in ipairs(chosen) do
			if res[r] - g_Consts.DistressCallResourceThreshold > 0 then
				local amount = Clamp(AsyncRand(max - min) + min + 1, 0, res[r] - g_Consts.DistressCallResourceThreshold)
				cargo[#cargo + 1] = { class = RivalResToCargoName[r], amount = amount}
				res[r] = res[r] - amount
				sent_help = true
			end
		end
	elseif resource == "funding" then
		local amount = 0
		if res.funding > g_Consts.DistressCallFundingThreshold then
			amount = AsyncRand(g_Consts.DistressCallMaxFundingAmount - g_Consts.DistressCallMinFundingAmount) + g_Consts.DistressCallMinFundingAmount + 1
		else
			amount = AsyncRand(Min(res.funding / 2, g_Consts.DistressCallMinFundingAmount / 2)) + 1
		end
		if amount > 0 then
			UIColony.funds:ChangeFunding(amount * const.Scale.mil, "Rival")
			res.funding = res.funding - amount
			return true, {{ funding = true, amount = amount }}
		end
	end
	if #cargo > 0 then
		local rocket = PlaceBuildingIn("ForeignAidRocket", MainMap, {sponsor_id = id, logo_id = MarsScreenLandingSpots[id].logo_id})
		cargo.rocket_name = _InternalTranslate(T(11194, "Foreign Aid Rocket"))
		rocket:SetCommand("FlyToMars", cargo)
		Sleep(1) -- give time for the rocket to initialize and register
	end
	return sent_help, cargo
end

local function WaitIssueDistressCall(resource)
	local res_data = {}
	local resources_sent = {}
	local sponsors_helped = {}
	for k, v in pairs(RivalAIs) do
		local help = false
		local res = v.resources
		local standing = res.standing
		if standing > g_Consts.RivalStandingGood then
			help = true
		elseif standing > g_Consts.RivalStandingNeutral then
			help = AsyncRand(100) >= g_Consts.RivalNeutralStandingHelpChance
		elseif standing > 0 then
			help = AsyncRand(100) < g_Consts.RivalPositiveStandingHelpChance
		end
		local reduction = g_Consts.RivalStandingNoHelpReduction
		if help then
			reduction = g_Consts.RivalStandingHelpReduction
			local sent, resources = RivalTrySendResources(k, v, resource)
			if sent then
				local sponsor = GetMissionSponsor(k)
				sponsors_helped[#sponsors_helped + 1] = sponsor.display_name
				local logo = GetDefaultMissionSponsorLogo(sponsor.id)
				logo = Presets.MissionLogoPreset.Default[logo]
				logo = logo and logo.image
				for _, r in ipairs(resources) do
					if r.funding then
						resources_sent.Funding = (resources_sent.Funding or 0) + r.amount
						local amount = r.amount --* const.Scale.mil
						res_data[#res_data + 1] = {obj_icon = logo,obj_icon_columns = 1, reason = Untranslated(amount), reason_icon =  GetResourceTextIcon("Funding")}
					else
						resources_sent[r.class] = (resources_sent[r.class] or 0) + r.amount
						local amount = r.amount --* const.ResourceScale
						res_data[#res_data + 1] = {obj_icon = logo, obj_icon_columns = 1, reason = Untranslated(amount), reason_icon =  GetResourceTextIcon(r.class)}
					end
				end
			end
		end
		res.standing = standing - reduction
	end
	if #sponsors_helped > 0 then
		AddOnScreenNotification("DistressCallReactions", nil, {rollover_title = T(840477138385, "Distress Call Reactions"),items = res_data })
	else
		AddOnScreenNotification("DistressCallReactions", nil, { rollover_title = T(840477138385, "Distress Call Reactions"),rollover_text = T(155319733788, "None of the other Colonies responded to our distress call") })
	end
end

DistressResources = {"basic", "advanced", "funding"}
local DistressResources = DistressResources

function DistressCallPopup(host)
	host:CreateThread("distress", function()
		local params = {
			title = T(11195, "Broadcast a distress call"),
			text = T{11196, "Do you want to send a distress call?<newline><newline>This will reduce your standing with all Rival Colonies on Mars, as they decide whether or not to help. You won't be able to send a new distress call for the next <number> Sols", number = const.DistressCallCooldown}, 
			choice1 = T(11089, "Request basic resources"),
			choice2 = T(11090, "Request advanced resources"),
			choice3 = T(11091, "Request Funding"),
			choice4 = T(3687, "Cancel"),
			image = "UI/Messages/outsource.tga",
			start_minimized = false,
			dont_pause = true,
		}
		local res = WaitPopupNotification(false, params, false, terminal.desktop)
		if res <= 3 then
			CreateGameTimeThread(WaitIssueDistressCall, DistressResources[res])
			DistressCallCooldownEnd = GameTime() + const.DistressCallCooldown * const.DayDuration
			host:UpdateActionViews(host.idActionBar)
		end
	end)
end

local old_GetRocketExpeditionStatus = GetRocketExpeditionStatus
function GetRocketExpeditionStatus(rocket)
	if IsKindOf(rocket, "RocketExpeditionBase") and rocket.expedition and rocket.expedition.route_id then
		return T(11197, "On a trade route")
	end
	return old_GetRocketExpeditionStatus(rocket)
end

local old_SendRocketToMarsPoint = SendRocketToMarsPoint
function SendRocketToMarsPoint(obj, spot, dialog, param, additional_params)
	if spot.spot_type == "rival" then
		local param = param or GetDialogModeParam(dialog)
		local rocket = PlaceBuildingIn("RocketExpedition", MainMap)
		if IsKindOf(param, "MarsTradeRoute") then
			if additional_params then	
				rocket.auto_export = additional_params.auto_export
				rocket.TradeAmount = additional_params.trade_amount
			end
			rocket:SetCommand("BeginTradeRoute", obj, param.id)
		elseif IsKindOf(param, "MannedExpeditionTask") then
			rocket:SetCommand("BeginMannedExpeditionTask", obj, param.id)
		elseif param	and param.help_rocket then
			rocket:SetCommand("BeginHelpRoute", obj, param)
		end
		dialog:Close()
		CreateRealTimeThread(function()
			WaitMsg("PlanetCameraSet")
			ViewAndSelectObject(IsValid(obj) and obj or rocket)
		end)
	else
		old_SendRocketToMarsPoint(obj, spot, dialog)
	end
end

function AIConstructWonder(ai_player)
	local filtered = {}
	ForEachPresetInGroup("BuildingTemplate", "Wonders", function(preset, group, ai_player, filtered)
		if not ai_player.constructed_wonders[preset.id] then
			filtered[#filtered + 1] = preset.id
		end
	end, ai_player, filtered)
	local chosen = table.rand(filtered)
	if chosen then
		ai_player.constructed_wonders[chosen] = true
		AILogRecentAction(ai_player, T{11256, "Constructed <wonder>", wonder = BuildingTemplates[chosen].display_name})
	end
end

function AILogRecentAction(ai_player, text)
	ai_player:LogAction({log_entry = text})
end

function AIContestAnomalyNotificationId(ai_player, anomaly)
	return string.format("ContestedPlanetaryAnomaly-%s-%d-%d", ai_player.sponsor, anomaly.longitude, anomaly.latitude)
end
function AIContestMilestoneNotificationId(ai_player, milestone)
	return string.format("ContestedMilestone-%s-%s", ai_player.sponsor, milestone)
end

GameVar("g_RumorsNotif", {})
local function RumorsParamFunc(displayed_in_notif)
	local list_items = displayed_in_notif

	for _, item in ipairs(list_items) do
		if item.display_countdown then
			item.countdown = function() local now = Min(GameTime(), item.end_time) return GetFormattedExpirationString(now, item.end_time) end
		end
	end
	return { count = #list_items, rollover_title = T(945005059820, "Rumors"), items = list_items or empty_table }
end

function AIContestMilestone(ai_player, milestone_id, timeout_min, timeout_max)
	if MilestoneEnactors[milestone_id] then
		return
	end
	if MilestoneCompleted[milestone_id] then
		return -- completed by player
	end	
	local timeout = SessionRandom:Random(timeout_min, timeout_max) * const.HourDuration
	local notification_id
	if timeout > 0 then
		notification_id = AIContestMilestoneNotificationId(ai_player, milestone_id)
		local preset = Presets.Milestone.Default[milestone_id]
		local callback =  function()
				local spot = MarsScreenLandingSpots[ai_player.sponsor]
				MarsScreenMapParams.latitude = spot.latitude
				MarsScreenMapParams.longitude = spot.longitude
				OpenPlanetaryView()
			end
		local data = {
				rival_name = ai_player.display_name,
				override_id = notification_id,
				start_time = GameTime(),
				end_time = GameTime() + timeout,
				expiration =  timeout,
				milestone = preset and preset.display_name or "",
				reason_id = milestone_id,
				reason = T(11199, "The Colony of <rival_name> is going to complete the following Milestone soon: <em><milestone></em>.<newline>We still have some time to get there first.<newline>"),
				callback = callback,	
				display_countdown = true,
			}
	 	RequestStaticDataNotif(g_RumorsNotif, "Rumors", "ContestedMilestone", RumorsParamFunc, data)
	
	--	AddOnScreenNotification("ContestedMilestone", callback, data)
	end
	
	table.insert(ai_player.compete_items, {
		type = "milestone",
		milestone_id = milestone_id,
		complete_time = GameTime() + timeout,
		notification_id = notification_id,
	})	
end

function AIContestAnomaly(ai_player, timeout_min, timeout_max)
	local anomalies = {}
	
	for _, item in ipairs(MarsScreenLandingSpots) do
		if IsKindOf(item, "PlanetaryAnomaly") and not item.scanned_by then
			anomalies[#anomalies+1] = item
		end	
	end
	
	local anomaly = table.rand(anomalies)
	if not anomaly then
		return
	end
	
	local timeout = SessionRandom:Random(timeout_min, timeout_max) * const.HourDuration
	local notification_id
	if timeout > 0 then
		notification_id = AIContestAnomalyNotificationId(ai_player, anomaly)
		local callback = function()
				MarsScreenMapParams.latitude = anomaly.latitude
				MarsScreenMapParams.longitude = anomaly.longitude
				OpenPlanetaryView()
			end
		local data = 	{
				rival_name = ai_player.display_name,
				start_time = GameTime(),
				end_time = GameTime() + timeout,
				expiration = timeout,
				override_id = notification_id,
				reason_id = anomaly,
				reason = T(11201, "A Rival Colony is preparing an expedition to this Anomaly. We can send an expedition of our own before the timer expires to reach it first."),
				callback = callback,	
				display_countdown = true,
			}
		RequestStaticDataNotif(g_RumorsNotif, "Rumors", "ContestedPlanetaryAnomaly", RumorsParamFunc, data)
	--	AddOnScreenNotification("ContestedPlanetaryAnomaly", callback, data)
	end
	
	table.insert(ai_player.compete_items, {
		type = "anomaly",
		anomaly = anomaly,
		complete_time = GameTime() + timeout,
		notification_id = notification_id,
	})
	Msg("RivalStartsAnomaly", ai_player)
end

function ClearContestNotifications(item_type, id)
	for _, rival in pairs(RivalAIs) do
		for _, item in ipairs(rival.compete_items) do
			if item_type == item.type then
				if item.type == "milestone" and item.milestone_id == id and item.notification_id then
					DiscardStaticDataNotif(g_RumorsNotif,"Rumors","ContestedMilestone", RumorsParamFunc,{reason_id = item.milestone_id})
					--RemoveOnScreenNotification(item.notification_id)
				elseif item.type == "anomaly" and item.anomaly == id and item.notification_id then
					DiscardStaticDataNotif(g_RumorsNotif,"Rumors","ContestedPlanetaryAnomaly", RumorsParamFunc,{reason_id = item.anomaly})
					--RemoveOnScreenNotification(item.notification_id)
				end
			end
		end
	end
end

function OnMsg.MilestoneCompleted(milestone_id)
	local enactor = MilestoneEnactors[milestone_id]
	MilestoneEnactors[milestone_id] = enactor or MainCity
	ClearContestNotifications("milestone", milestone_id)
	if enactor and enactor ~= MainCity then
		enactor.last_completed_milestone = milestone_id
		MilestoneCompleted[milestone_id] = false --disable this milestone for the player
		Msg("RivalMilestone", enactor)
		local preset = Presets.Milestone.Default[milestone_id]
		AddHUDNotification("LostMilestone", 
			{
				rival_name = enactor.display_name,
				milestone = preset and preset.display_name or "",
				rollover_title = T(11202, "Milestone Completed by Rival"),
				rollover_text = T(11203, "The Colony of <rival_name> has completed the following milestone first: <em><milestone></em>"),
			}
		)
	end
end

function UpdateCompetitionItems()
	for id, rival in sorted_pairs(RivalAIs) do
		for i = #rival.compete_items, 1, -1 do
			local item = rival.compete_items[i]
			if item.complete_time <= GameTime() then
				table.remove(rival.compete_items, i)
				if item.notification_id then
					RemoveOnScreenNotification(item.notification_id)
				end			
				if item.type == "milestone" then
					if not MilestoneEnactors[item.milestone_id] then
						MilestoneEnactors[item.milestone_id] = rival
						Msg("MilestoneCompleted", item.milestone_id) --clear contest notifications
					end
				elseif item.type == "anomaly" then
					if not item.anomaly.scanned_by then
						local milestone_id = "ScanAnomaly"
						if not MilestoneEnactors[milestone_id] then
							MilestoneEnactors[milestone_id] = rival
							Msg("MilestoneCompleted", milestone_id) --clear milestone contest notifications
						end
						for _, rocket in ipairs(MainCity.labels.RocketExpedition) do
							if rocket.expedition and rocket.expedition.anomaly == item.anomaly then
								rocket:ExpeditionCancel()
							end
						end
						item.anomaly.scanned_by = rival 
						DoneObject(item.anomaly)
					
						ClearContestNotifications("anomaly", item.anomaly) --clear anomaly contest notifications
						AddOnScreenNotification("LostPlanetaryAnomaly", nil, {
							rival_name = rival.display_name,
						})
					end
				else
					assert(false, "unexpected competition item type: " .. tostring(item.type))
				end
			end
		end
	end
end

MapGameTimeRepeat("ColonyCompetition", 10000, UpdateCompetitionItems)

DefineStoryBitTrigger("RivalMilestone", "RivalMilestone")
DefineStoryBitTrigger("RivalStartsAnomaly", "RivalStartsAnomaly")