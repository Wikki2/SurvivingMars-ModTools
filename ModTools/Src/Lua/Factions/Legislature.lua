GameVar("ActiveLaws", {})
GameVar("OneTimeLawsActivated", {})
GameVar("EnactedInactiveLaws", {})

-- initial policies don't un-prepare each other
-- however, laws can repeal each other, so gather and enact them in order: 
--    default in policy, coming from sponsor's faction, coming from founding faction
-- the ones coming later will override (repeal) the incompatible ones coming earlier
function GetInitialPoliciesAndLaws()
	local initial_policies, initial_laws = {}, {}
	
	ForEachPreset("PolicyDef", function(policy)
		if policy.PrepareOnGameStart then
			initial_policies[policy.id] = true
		end
	end)
	
	ForEachPreset("LawDef", function(law, group) 
		if law.policy ~= "" and law.policy_default then
			initial_policies[law.policy] = true
			table.insert(initial_laws, law.id)
		end
	end)

	local sponsor_faction = GetMissionSponsor().faction and FactionDefs[GetMissionSponsor().faction]
	if sponsor_faction then
		for _, policy in ipairs(sponsor_faction.initial_policies) do
			initial_policies[policy] = true
		end
		for _, law in ipairs(sponsor_faction.initial_laws) do
			if not LawDefs[law].Obsolete then
				initial_policies[LawDefs[law].policy] = true
				table.insert(initial_laws, law)
			end
		end
	end
	
	local founding_faction = FactionDefs[g_CurrentMissionParams.idFoundingFaction]
	if founding_faction then
		for _, policy in ipairs(founding_faction.initial_policies) do
			initial_policies[policy] = true
		end
		for _, law in ipairs(founding_faction.initial_laws) do
			if not LawDefs[law].Obsolete then
				initial_policies[LawDefs[law].policy] = true
				table.insert(initial_laws, law)
			end
		end
	end
	
	if IsGameRuleActive("IronColonists") then
		local law_def = LawDefs.Policy_SkipFounderStage
		initial_policies[law_def.policy] = true
		table.insert(initial_laws, law_def.id)
	end

	return initial_policies, initial_laws
end

function ActivateDefaultPolicies()
	local initial_policies, initial_laws = GetInitialPoliciesAndLaws()
	
	for policy in pairs(initial_policies) do
		g_Legislature:PreparePolicy(policy)
	end
	
	for _, law in ipairs(initial_laws) do
		if not ActiveLaws[law] then
			LawDefs[law]:Activate()
		end
	end
end

function SavegameFixups.AddAutoPreparedPolicies()
	ForEachPreset("PolicyDef", function(policy)
		if policy.PrepareOnGameStart and not g_Legislature:IsPolicyPrepared(policy.id) then
			g_Legislature:PreparePolicy(policy.id)
		end
	end)
end

function SavegameFixups.ReactivateDefaultPolicies()
	local policies_with_default_laws = ForEachPreset("LawDef", function(law_def, group, result)
		if law_def.policy_default then
			result[law_def.policy] = law_def
		end
	end, {})
	for _, law in ipairs(ActiveLaws) do
		policies_with_default_laws[law.policy] = nil
	end
	for policy, default_law in pairs(policies_with_default_laws) do
		g_Legislature:PreparePolicy(policy)
		default_law:Activate()
	end
	ForEachPreset("PolicyDef", function(policy)
		if policy.PrepareOnGameStart and not g_Legislature:IsPolicyPrepared(policy.id) then
			g_Legislature:PreparePolicy(policy.id)
		end
	end)
end

GameVar("g_Legislature", false)

DefineClass.Legislature = {
	__parents = { "InitDone" },
	
	policies_prepared = false,
	in_session = false,
	session_action = false, -- { "none", "prepare", "enact", }
	session_action_param = false, -- policy_id for "prepare", law_id for "enact"
	selected_action_param = false,
	selected_action_policy = false,
	selected_action_target = false,
	instant_law_preparation_used = false, -- used for EfficientAssembly law
	offered_agenda = false,
	factions_with_offered_agenda = false,
	current_session = 0,
	agenda_completed = false,
	prev_policy_laws_state	= false, 
	cur_policy_laws_state	= false, 
	
	legislature_size = 20,
	legislature_members = false,
	legislature_largest_faction = false,
	
	selected_faction_quests = false, -- the temp selected quests that will become active when the vote is executed or be cleared if selected policy changes
	active_faction_quests = false, -- the quests stay here for a given period before they become completed (during that time they can be completed with a "success" state)
	completed_faction_quests = false, -- the quests stay here for a give priod before being removed (during that time they will apply positive or negative effect on a faction)
	active_faction_task = false, -- can generate one active faction task on session close
	completed_faction_tasks = false, -- can have multiple completed faction tasks that provide approval bonus
	hardened_support_factions = false, -- faction that voted for a law but the law didn't pass
	
	progress_begin_time = 0,
	progress_end_time = 0,
	
	session_thread = false,
}

function Legislature:Init()
	g_Legislature = self
	self.policies_prepared = {}
	self.selected_faction_quests = {}
	self.active_faction_quests = {}
	self.completed_faction_quests = {}
	self.completed_faction_tasks = {}
	self.factions_with_offered_agenda = {}
	self.hardened_support_factions = {}
end

function SavegameFixups.HardenedSupport()
	g_Legislature.hardened_support_factions = {}
end

function SavegameFixups.FactionsAgenda()
	g_Legislature.factions_with_offered_agenda = {}
end

function OnMsg.CityStart()
	g_Legislature:SessionCycle()
end

function SavegameFixups.LegislatureAdjustSize20()
	g_Legislature.legislature_size = GetMartianAssemblyBuilding() and 100 or 20
	g_Legislature:ElectMembers()
end

function SavegameFixups.LegislatureThread()
	local building = GetMartianAssemblyBuilding()
	if building then
		building.Idle = Halt
		DeleteThread(building.command_thread)
	end
	g_Legislature:SessionCycle()
end

GameVar("g_QuickSessionsCheat", false)
function SessionCycleLoop(start_with_open_session)
	if g_Tutorial or IsGameRuleActive("NoPolitics") then return end
	while true do
		if not start_with_open_session then
			local between_session_duration = g_Consts.LegislatureBetweenSessions
			between_session_duration = g_QuickSessionsCheat and MulDivRound(between_session_duration, 10, 100) or between_session_duration
			g_Legislature:BetweenSessions(between_session_duration)
			Sleep(between_session_duration)
		end
		local in_session_duration = g_Consts.LegislatureSessionDuration
		in_session_duration = g_QuickSessionsCheat and MulDivRound(in_session_duration, 10, 100) or in_session_duration
		g_Legislature:BeginSession(in_session_duration)
		Sleep(in_session_duration)
		g_Legislature:EndSession()
		start_with_open_session = false
	end
end

function Legislature:SessionCycle(start_with_open_session)
	DeleteThread(self.session_thread)
	self.session_thread = CreateGameTimeThread(SessionCycleLoop, start_with_open_session)
end

GameVar("g_FirstLegislatureSessionPopup", false)

function Legislature:GetMembersText()
	local council_members = {}
	local factions = table.keys(self.legislature_members)
	table.sort(factions, function(a, b) return self.legislature_members[a] > self.legislature_members[b] end)
	for _, faction in ipairs(factions) do
		table.insert(council_members, T{114026559043, "<icon><name> - <em><u(seats)></em> seats", 
		name = FactionDefs[faction].display_name, 
		seats = tostring(self.legislature_members[faction]),
		icon = Untranslated("<image " ..FactionDefs[faction].icon .. " 450>")
		})
	end
	return TList(council_members, "<newline>")
end

function OpenFirstLegislatureSessionPopup()
	if not g_Legislature or not g_Legislature:IsSponsorFactions() then return end
	g_FirstLegislatureSessionPopup = true
	
	CreateRealTimeThread(function()
		local res = WaitPopupNotification("EarthCouncilIntro", { council_members = g_Legislature:GetMembersText() }, false, terminal.desktop)
		if res == 1 then
			OpenElections()
			return
		end
	end)
end

function Legislature:BeginSession(duration)
	dbg(faction_log("Legislature session begins"))
	self.in_session = true
	self.current_session = self.current_session + 1
	self.session_action = "none"
	
	self.progress_begin_time = GameTime()
	self.progress_end_time = self.progress_begin_time + duration
	local assembly = GetMartianAssemblyBuilding()
	if assembly then
		assembly:ToggleSessionSign(true)
	end
	
	if not g_FirstLegislatureSessionPopup then
		OpenFirstLegislatureSessionPopup()
	end
	
	Msg("LegislatureBeginSession")
end

function Legislature:BetweenSessions(duration)
	self.progress_begin_time = GameTime()
	self.progress_end_time = self.progress_begin_time + duration
end

function GetMartianAssemblyBuilding()
	return table.get(UIColony, "city_labels", "labels", "MartianAssembly", 1)
end

function Legislature:GetProgressPerc()
	return MulDivRound(GameTime() - self.progress_begin_time, 100, self.progress_end_time - self.progress_begin_time)
end

function Legislature:GetSessionStateRemainingTime(for_law, raw)
	local st = GameTime()
	local et
	
	if for_law and not self.in_session then
		et = GameTime() + g_Consts.LegislatureSessionDuration
	else
		et = self.progress_end_time
	end
	
	return GetFormattedExpirationString(st, et, raw, "min_one_hour")
end

function Legislature:GetAvailabilityState()
	local enabled = self.in_session
	local disabled_text = not enabled and T{867525679878, "Session closed - voting and preparing laws available in <em><amount></em>", amount = self:GetSessionStateRemainingTime()}
	if not disabled_text then
		enabled = not self.offered_agenda or self.offered_agenda.action ~= "enact" or self.selected_action_param == self.offered_agenda.law_id
		disabled_text = not enabled and T(425718436826, "Doesn't align with the offered agenda")
	end
	return enabled, disabled_text
end

function Legislature:ChooseSessionAction(faction_id)
	local max_value, max_law = -99999999, nil
	ForEachPreset("LawDef", function(law, group)
		if ActiveLaws[law.id] then return end -- don't consider already enacted laws
		for _, like in ipairs(law.FactionLikes) do
			if like.Faction == faction_id then
				local value = like:Eval()
				if value > max_value then
					max_value, max_law = value, law
				end
			end
		end
	end)
	if max_law then
		local policy = max_law.policy
		if not self:IsPolicyPrepared(policy) then
			return "prepare", policy
		else
			return "enact", max_law.id
		end
	end
	return "none"
end

function GetFactionLawApproval(faction_id, law)
	local like = table.find_value(law.FactionLikes, "Faction", faction_id)
	return like and like.Value or 0
end

function Legislature:CanMembersVote()
	return not ActiveLaws.Policy_AssemblyType_Consulting
end

function Legislature:CountVotes(law_id, seed)
	local law = LawDefs[law_id]
	local min_approval = g_Consts.LegislatureMinApprovalMaybe
	local max_approval = g_Consts.LegislatureMaxApprovalMaybe
	local max_ratio = g_Consts.LegislatureMaxRatioMaybe
	local results = {}
	for faction_id, count in pairs(self.legislature_members) do
		local rand, seed = BraidRandom(xxhash(law_id, faction_id, seed))
		local approval = GetFactionLawApproval(faction_id, law)
		if approval > 0 then
			-- if a faction gains approval from the law, it votes SUPPORT on the law
			results[faction_id] = { support = count, reasons = { "law_like" } }
		elseif approval < 0 then
			-- if a faction losses approval from the law, it votes AGAINST on the law unless they have approval higher than 1.5 in which case they will ABSTAIN
			if g_FactionsHolder.factions_approval[faction_id].approval > g_Consts.LegislatureAbstainApprovalThreshold then
				results[faction_id] = { abstain = count, reasons = { "law_dislike_high_approval" } }
			else
				results[faction_id] = { against = count, strong = true, reasons = { "law_dislike" } }
			end
		else
			local faction = FactionDefs[faction_id]
			local vote = {}
			local reasons = {}
			-- half of the neutrals vote in proportion to the faction approval
			local approval = g_FactionsHolder.factions_approval[faction_id].approval
			local voting_count = count / 2
			if voting_count > 2 then
				local chance = MulDivRound(1000, 3000 + Clamp(approval, -3000, 3000), 6000)
				for i=1,voting_count do
					rand, seed = BraidRandom(seed)
					if rand % 1000 > chance then
						vote.against = (vote.against or 0) + 1
					end
				end
				vote.support = voting_count - (vote.against or 0)
			else
				voting_count = 0
			end
			
			count = count - voting_count -- the remainder become maybes
			-- factions that are neutral to the law are presented as MAYBE to the player
			-- The MAYBEs will vote SUPPORT if it gives approval for a liked faction (and no disapproval for another liked faction)
			local liked_approval, liked_disapproval
			for _, other_faction_id in ipairs(faction.liked_factions) do
				local approval = GetFactionLawApproval(other_faction_id, law)
				if approval > 0 then
					liked_approval = true
				elseif approval < 0 then
					liked_disapproval = true
				end
			end
			if liked_approval and not liked_disapproval then
				vote.support = (vote.support or 0) + count
				table.insert(reasons, (vote.against or 0) > 0 and "law_like_friendly_faction_leaning" or "law_like_friendly_faction_for")
			else
				-- The MAYBEs will vote AGAINST if it gives approval for a hated faction (and no disapproval for another liked faction)
				local hated_approval, hated_disapproval
				for _, other_faction_id in ipairs(faction.hated_factions) do
					local approval = GetFactionLawApproval(other_faction_id, law)
					if approval > 0 then
						hated_approval = true
					elseif approval < 0 then
						hated_disapproval = true
					end
				end
				if hated_approval and not hated_disapproval then
					vote.against = (vote.against or 0) + count
					table.insert(reasons, (vote.support or 0) > 0 and "law_like_hated_faction_leaning" or "law_like_hated_faction_against")
				else
					local approval = g_FactionsHolder.factions_approval[faction_id].approval
					if approval > 500 then
						-- The MAYBEs will then (after the last two steps) vote partially with 0 - 50% of the faction voting SUPPORT 
						--   if they have positive approval based on their faction's approval (from 0.5 - 3 linearly). 
						--   The rest of the faction will vote ABSTAIN
						local ratio = MulDivRound( Clamp( approval, min_approval, max_approval ) - min_approval, max_ratio, (max_approval - min_approval) )
						local count1 = Max(MulDivRound(ratio, count, 100),1)
						vote.maybe_support = count1
						vote.maybe_abstain = count - count1
						table.insert(reasons, (vote.against or 0) > 0 and "high_approval_leaning" or "high_approval_for")
					elseif approval < -500 then
						-- The MAYBEs will then (after the last two steps) vote partially with 0 - 50% of the faction voting AGAINST 
						--   if they have negative approval based on their faction's approval (from -0.5 to -3 linearly). 
						--   The rest of the faction will vote ABSTAIN
						local ratio = max_ratio - MulDivRound( Clamp( approval, -max_approval, -min_approval ) + max_approval, max_ratio, (max_approval - min_approval) )
						local count1 = Max(MulDivRound(ratio, count, 100),1)
						vote.maybe_against = count1
						vote.maybe_abstain = count - count1
						table.insert(reasons, (vote.support or 0) > 0 and "low_approval_leaning" or "low_approval_against")
					else
						vote.abstain = count
						table.insert(reasons, "divided")
					end
				end
			end
			vote.reasons = reasons
			results[faction_id] = vote
		end
	end
	
	-- apply faction quests
	for _, quest in ipairs(self.selected_faction_quests) do
		local vote = results[quest.faction_id]
		local against_to_for = MulDivRound(vote.against or 0, 25, 100)
		local against_to_abstain = (vote.against or 0) - against_to_for
		vote.support = (vote.support or 0) + (vote.abstain or 0) + (vote.maybe_support or 0) + (vote.maybe_abstain or 0) + (vote.maybe_against or 0) + against_to_for
		vote.maybe_support = nil
		vote.maybe_abstain = nil
		vote.maybe_against = nil
		vote.abstain = against_to_abstain
		vote.against = nil
		vote.reasons = {"negotiations"}
	end
	
	return results
end

function Legislature:CountVotesTotal(law_id, votes_per_faction, maybe_to_abstain)
	votes_per_faction = votes_per_faction or self:CountVotes(law_id)
	local votes = { support = 0, abstain = 0, against = 0 }
	if maybe_to_abstain then
		for faction_id, faction_votes in pairs(votes_per_faction) do
			if g_FactionsHolder.active_factions[faction_id] then
				votes.support = votes.support + (faction_votes.support or 0)
				votes.abstain = votes.abstain + (faction_votes.abstain or 0) + (faction_votes.maybe_support or 0) + (faction_votes.maybe_abstain or 0) + (faction_votes.maybe_against or 0)
				votes.against = votes.against + (faction_votes.against or 0)
			end
		end
	else
		for faction_id, faction_votes in pairs(votes_per_faction) do
			if g_FactionsHolder.active_factions[faction_id] then
				votes.support = votes.support + (faction_votes.support or 0) + (faction_votes.maybe_support or 0)
				votes.abstain = votes.abstain + (faction_votes.abstain or 0) + (faction_votes.maybe_abstain or 0)
				votes.against = votes.against + (faction_votes.against or 0) + (faction_votes.maybe_against or 0)
			end
		end
	end
	local total = votes.support + votes.abstain + votes.against
	votes.support_perc = total > 0 and MulDivRound(votes.support, 100, total) or 0
	votes.abstain_perc = total > 0 and MulDivRound(votes.abstain, 100, total) or 0
	votes.against_perc = total > 0 and (100 - votes.support_perc - votes.abstain_perc) or 0

	return votes
end

function Legislature:EnactLaw(law_id, support_for_factions)
	local votes = { support = 0, against = 0, abstain = 0 }
	local results = self:CountVotes(law_id)
	self:ActivateFactionQuests()
	if self:CanMembersVote() then
		for faction_id, result in pairs(results) do
			if g_FactionsHolder.active_factions[faction_id] then
				votes.support = votes.support + (result.support or 0) + (result.maybe_support or 0)
				votes.against = votes.against + (result.against or 0) + (result.maybe_against or 0)
				votes.abstain = votes.abstain + (result.abstain or 0) + (result.maybe_abstain or 0)
			end
		end
		votes.total = votes.support + votes.against + votes.abstain
		dbg(faction_log("Voting for law", law_id, votes))
		if votes.support > votes.against then
			LawDefs[law_id]:Activate(self.selected_action_target)
		elseif support_for_factions then
			for faction_id, result in pairs(results) do
				if g_FactionsHolder.active_factions[faction_id] then
					if (result.support or 0) + (result.maybe_support or 0) > (result.against or 0) + (result.maybe_against or 0) then
						self:AddHardenedSupportForFaction(faction_id)
					end
				end
			end 
		end
	else
		if not ActiveLaws.Dictatorship then
			for faction_id, result in pairs(results) do
				if result.strong then
					dbg(faction_log("Legislature can't vote", faction_id, "would vote against and gains tension instead"))
					g_FactionsHolder.factions_tension[faction_id] = (g_FactionsHolder.factions_tension[faction_id] or 0) + g_Consts.LegislatureCantVotePenalty
				end
			end
		end
		LawDefs[law_id]:Activate(self.selected_action_target)
	end
end

function Legislature:RevokeLaw(law_id)
	if not ActiveLaws[law_id] then return end
	
	dbg(faction_log("Revoking law", law_id))
	LawDefs[law_id]:Deactivate(self.selected_action_target)
end

function Legislature:EndSession(support_for_factions, silent)
	dbg(faction_log("Legislature session ended"))
	self.in_session = false
	
	if self.session_action == "none" and ActiveLaws.Policy_AssemblyType_Governing then
		self.session_action, self.session_action_param = self:ChooseSessionAction(self.legislature_largest_faction)
		dbg(faction_log("Largest faction chooses", self.legislature_largest_faction, self.session_action, self.session_action_param))
	end
	
	if self.session_action == "prepare" then
		self:PreparePolicy(self.session_action_param)
		dbg(faction_log("Prepared policy", self.session_action_param))
	elseif self.session_action == "enact" then
		self:EnactLaw(self.session_action_param, support_for_factions)
	elseif self.session_action == "revoke" then
		self:RevokeLaw(self.session_action_param)
	end
	local offered_agenda = self.offered_agenda
	if offered_agenda then
		if offered_agenda.action == "prepare" and self.session_action_param == offered_agenda.policy_id or
			(offered_agenda.action == "enact" and self.session_action_param == offered_agenda.law_id and LawDefs[offered_agenda.law_id]:IsActive())
		then	
			table.insert(self.factions_with_offered_agenda, { added_in_session = self.current_session, faction_id = offered_agenda.faction_id, text = T{572550392106, "Offered agenda - <option>", option = offered_agenda.policy_text } })
		end
		self.offered_agenda = false
	end
	
	self.session_action = "none"
	self.session_action_param = false
	self.selected_action_param = false
	self.selected_action_policy = false
	self.selected_action_target = false
	self.instant_law_preparation_used = false
	self.agenda_completed = false
	self.selected_faction_quests = {}
	
	local assembly = GetMartianAssemblyBuilding()
	if assembly then
		assembly:ToggleSessionSign(false)
	end
	Msg("LegislatureCloseSession", silent)
end

function Dhondt(total_seats, votes)
	local divisors = {}
	for faction_id in pairs(votes) do
		divisors[faction_id] = 1
	end
	local seats_remaining = total_seats
	local seats = {}
	while seats_remaining > 0 do
		local max, max_faction_id = 0
		for faction_id, count in pairs(votes) do
			local d = count * 100000 / divisors[faction_id]
			if d > max then
				max, max_faction_id = d, faction_id
			end
		end
		if not max_faction_id then
			return seats
		end
		divisors[max_faction_id] = divisors[max_faction_id] + 1
		seats[max_faction_id] = (seats[max_faction_id] or 0) + 1
		seats_remaining = seats_remaining - 1
	end
	return seats
end

function Legislature:IsSponsorFactions()
	return not GetMartianAssemblyBuilding()
end

function Legislature:ElectMembers()
	if IsGameRuleActive("NoPolitics") then return end
	
	if not self:IsSponsorFactions() then
		local result = {}
		local _, votes = g_FactionsHolder:GetColonyFactionsSupport("active only")
		Msg("ElectLegislature", self.legislature_size, votes, result)
		self.legislature_members = result.seats
		local max_faction, max = nil, 0
		for faction_id, count in pairs(self.legislature_members) do
			if count > max then
				max_faction, max = faction_id, count
			end
		end
		self.legislature_largest_faction = max_faction
	else
		local sponsors = table.keys2(RivalAIs)
		sponsors[#sponsors+1] = GetMissionSponsor().id
		local sponsor_ids = table.keys2(MissionSponsors)
		local seed = xxhash(Game.id)
		while #sponsors < 4 do
			local id, _
			id, _, seed = table.rand(sponsor_ids, seed)
			if not table.find(sponsors, id) and MissionSponsors[id].faction then
				sponsors[#sponsors+1] = id
			end
		end
		local votes = {}
		for _, sponsor in ipairs(sponsors) do
			if MissionSponsors[sponsor].faction then
				votes[MissionSponsors[sponsor].faction] = (sponsor == GetMissionSponsor().id) and 4 or 2
			end
		end
		local founding_faction = g_CurrentMissionParams.idFoundingFaction
		assert(founding_faction and founding_faction ~= "random")
		self.legislature_largest_faction = founding_faction
		votes[self.legislature_largest_faction] = (votes[self.legislature_largest_faction] or 0) + 10
		self.legislature_members = Dhondt(self.legislature_size, votes)
		self.active_factions = {}
		for faction_id in pairs(self.legislature_members) do
			self.active_factions[faction_id] = true
		end
	end	
	
	-- clear faction opportunities and promises for factions with no members
	if self.legislature_members then
		local active_faction_task = self.active_faction_task
		local seats = active_faction_task and self.legislature_members[active_faction_task.faction_id] or 0
		if active_faction_task and seats == 0 then
			self.active_faction_task = false
			RemoveOnScreenNotification(active_faction_task:GetNotificationId())
		end
		
		for idx, faction_quest in ripairs(self.active_faction_quests) do
			local seats = self.legislature_members[faction_quest.faction_id] or 0
			if seats == 0 then
				table.remove(self.active_faction_quests, idx)
				DiscardDataNotif(g_FactionPromiseNotif, { reason_id = faction_quest:GetNotificationId() })
			end
		end
	end
	
	Msg("LegislatureElectMembers")
	dbg(faction_log("Overall support: ", ValueToLuaCode(select(2, g_FactionsHolder:GetColonyFactionsSupport("active only")), " ")))
	dbg(faction_log("Legislature members: ", ValueToLuaCode(g_Legislature.legislature_members, " ")))
end

function Legislature:SetSessionAction(action, param)
	assert(self.in_session)
	if not self.in_session then return end
	if action == "prepare" then
		if not PolicyDefs[param] then
			assert("invalid policy to prepare")
			return 
		end
		if self:IsPolicyPrepared(param) then
			assert("policy already prepared")
			return
		end
		if ActiveLaws.EfficientAssembly and not self.instant_law_preparation_used then
			if self.offered_agenda then
				table.insert(self.factions_with_offered_agenda, { 
					added_in_session = self.current_session, 
					faction_id = self.offered_agenda.faction_id, 
					text = T{572550392106, "Offered agenda - <option>", option = self.offered_agenda.policy_text} 
				})
			end
			self:PreparePolicy(param)
			dbg(faction_log("Prepared policy", param))
			self.session_action = "none"
			self.session_action_param = false
			self.instant_law_preparation_used = true
			self.offered_agenda = false
			self.agenda_completed = true
			return
		else
			self.session_action = action
			self.session_action_param = param
			self:EndSession()
			self:SessionCycle()
			CloseDialog("PoliticsDlg")
		end
		RemoveOnScreenNotification("PoliticsOpenSession")
		RemoveHUDNotification("SessionOpen")
	elseif action == "enact" then
		if not LawDefs[param] then
			assert("invalid law to enact")
			return
		end
		local policy = LawDefs[param].policy
		if not self:IsPolicyPrepared(param) then
			assert("policy not prepared, can't enact law")
			return
		end
		if ActiveLaws[param] then
			assert("law already enacted")
			return
		end
		self.session_action = action
		self.session_action_param = param
	end
	dbg(faction_log("SessionAction", action, param))
end

function SavegameFixups.Legislature()
	Legislature.Init(UIColony)
end

function SavegameFixups.FixNegotiations()
	if g_Legislature then
		g_Legislature.selected_faction_quests = {}
		g_Legislature.active_faction_quests = {}
		g_Legislature.completed_faction_quests = {}
	end
end

DefineClass.AssemblyBase = {
	__parents = { "SpireBase" },
}

function AssemblyBase:GameInit()
	dbg(faction_log("Assembly built"))
	g_Legislature.legislature_size = 100
	CurrentMap:CreateRealTimeThread(function() g_FactionsHolder:AssemblyChoicePopup() end)
	if g_Legislature.in_session then
		g_Legislature:EndSession(nil, "silent")
	end
	g_Legislature:SessionCycle("start_with_open_session")
end

function AssemblyBase:ClearSession()
	if g_Legislature.in_session then
		g_Legislature:EndSession()
		g_Legislature:SessionCycle()
	end
end

function AssemblyBase:ToggleSessionSign(toggle)
	local signs = self:GetAttaches("MarsAssembly_Sign")
	for _, sign in ipairs(signs) do
		sign:SetVisible(toggle)
	end
end

ConstructionStatus.Permanent = { type = "warning", priority = 100, text = T(401577462572, "Cannot salvage this building once constructed."), short = T(900951895993, "Permanent building")}

function AssemblyBase:GatherConstructionStatuses(statuses)
	statuses[#statuses+1] = ConstructionStatus.Permanent
end

function OnMsg.GatherUIBuildingPrerequisites(building, reasons)
	if building.class ~= "MartianAssembly" then return end
	if g_PopulationHighWatermark < 30 then
		return  table.insert(reasons, T(709609376516, "Requires 30 colonists"))
	end
	if not g_FactionsHolder or not g_FactionsHolder.active_factions or table.count(g_FactionsHolder.active_factions) < 2 then
		return table.insert(reasons, T(439957175104, "Requires at least two active factions"))
	end
end

function Legislature:IsLawTargetAvailable(id)
	local preset = LawDefs[id] or PolicyDefs[id]
	if not preset then return false end
	
	local target_type = preset.TargetType
	if not target_type or target_type == "" then return false end
	
	return true, target_type
end


----- Faction quests

DefineConstInt("Factions", "FactionQuestActiveDuration", 10, "sols")
DefineConstInt("Factions", "FactionQuestCompleteDuration", 10, "sols")
DefineConstInt("Factions", "FactionQuestSuccessApproval", 0.1, "Stat")
DefineConstInt("Factions", "FactionQuestFailApproval", -1.5, "Stat")

DefineClass.FactionQuest = { -- or 'Faction Promise' in-game
	__parents = { "InitDone", },
	faction_id = false,
	like_id = false,
	expiration_time = false,
	success = false,
}

function FactionQuest:Init()
	self.expiration_time = GameTime() + const.Factions.FactionQuestActiveDuration
end

function FactionQuest:GetExplanation(no_faction_name)
	local show_faction_name = not no_faction_name
	local faction_def = FactionDefs[self.faction_id]
	local icon = Untranslated("<image " .. faction_def.icon .. " 800 >")

	if self.like_id then
		assert(false, "These should be obsolute.")
		local like_def = table.find_value(faction_def.likes, "Id", self.like_id)
		assert(like_def)
		return (show_faction_name and (icon .. Untranslated(" ")) or "") .. T{like_def.NegotiationExplanation, Context:new{like_def, target = self.target}}
	elseif self.task_id then
		local task_def = table.find_value(faction_def.tasks, "Id", self.task_id)
		assert(task_def)
		return (show_faction_name and (icon .. Untranslated(" ")) or "") .. T{task_def:GetExplanation(), Context:new{task_def, target = self.target}}
	end
end

function FactionQuest:GetNotificationId()
	return "FactionQuest" .. self.faction_id .. (self.like_id or self.task_id)
end

GameVar("g_FactionPromiseNotif", {})

local function FactionPromisesParamFunc(displayed_in_notif)
	local list_items = displayed_in_notif

	for _, item in ipairs(list_items) do
		if item.expiration then
			item.countdown = GetFormattedExpirationString(GameTime(), item.expiration)
		end
	end
	return { count = #list_items, rollover_title = #list_items > 1 and T(840797228178, "Faction Promises") or T(143482398220, "Faction Promise"), items = list_items or empty_table }
end

GlobalGameTimeThread("FactionPromiseNotif", function()
	HandleNewObjsNotif(g_FactionPromiseNotif, "FactionPromise", false, FactionPromisesParamFunc, false)
end)

function FactionQuest:Activate()
	assert(g_Legislature)
	table.insert(g_Legislature.active_faction_quests, self)
	local data = { expiration = GameTime() + const.Factions.FactionQuestActiveDuration, obj = self.target, reason_id = self:GetNotificationId(), reason = self:GetExplanation() }
	RequestDataNotif(g_FactionPromiseNotif, "FactionPromise", data, false, true)
end

function FactionQuest:Complete(idx)
	assert(g_Legislature)
	local idx = table.findfirst(g_Legislature.active_faction_quests, function(_, item) return item == self end)
	table.remove(g_Legislature.active_faction_quests, idx)
	table.insert(g_Legislature.completed_faction_quests, self)
	self:EvalSuccess()
	self.expiration_time = GameTime() + const.Factions.FactionQuestCompleteDuration
	DiscardDataNotif(g_FactionPromiseNotif, { reason_id = self:GetNotificationId() })
	if self.success then
		PlayVoicedText(T(484102048919, --[[voice:aide]] "Faction promise kept"))
	else
		PlayVoicedText(T(601655654776, --[[voice:aide]] "Faction promise broken"))
	end
end

function FactionQuest:EvalSuccess()
	local success
	local faction = FactionDefs[self.faction_id]
	local obj
	if self.like_id then
		obj = table.find_value(faction.likes, "Id", self.like_id)
	elseif self.task_id then
		obj = table.find_value(faction.tasks, "Id", self.task_id)
	end
	
	success = IsKindOf(obj, "FactionTaskCondition") and obj:EvalQuestSuccess(self)

	self.success = success
	return success
end

function FactionQuest:Eval()
	return self.success and const.Factions.FactionQuestSuccessApproval or const.Factions.FactionQuestFailApproval
end

function FactionQuest:CreateLikeExplanation()
	return self.success and T(441862820826, "Upheld a faction promise") or T(174992238330, "Did not uphold a faction promise")
end

function FactionQuest:RemoveEffect(idx)
	assert(g_Legislature)
	table.remove(g_Legislature.completed_faction_quests, idx)
end

function Legislature:ActivateFactionQuests()
	for _, quest in ipairs(self.selected_faction_quests) do
		quest:Activate()
	end
	self.selected_faction_quests = {}
end

function Legislature:GetTotalFactionQuests(faction_id)
	local faction_quest = {}
	for _, quest in ipairs(self.active_faction_quests) do
		if quest.faction_id == faction_id then
			table.insert(faction_quest, quest)
		end
	end
	for _, quest in ipairs(self.completed_faction_quests) do
		if quest.faction_id == faction_id then
			table.insert(faction_quest, quest)
		end
	end
	return faction_quest
end

function Legislature:GetSuggestedFactionQuests(law_id)
	if not law_id then return end
	
	local function can_shift_votes(faction_vote)
		return (faction_vote.maybe_support or 0) > 0 or
			(faction_vote.maybe_abstain or 0) > 0 or
			(faction_vote.maybe_against or 0) > 0 or
			(faction_vote.abstain or 0) > 0 or
			(faction_vote.against or 0) > 0
	end

	local votes_per_faction = self:CountVotes(law_id)
	local negotiable_quests = {}
	for faction_id in pairs(g_FactionsHolder.active_factions) do
		local faction_def = FactionDefs[faction_id]
		local faction_vote = votes_per_faction[faction_id] or {}
		local can_shift = can_shift_votes(faction_vote)
		if can_shift then
			local faction_quests = self:GetTotalFactionQuests(faction_id)
			for _, task_def in ipairs(faction_def.tasks) do
				if #faction_quests < 2 and #self.selected_faction_quests < 3 and not table.find(self.selected_faction_quests, "task_id", task_def.Id) and not table.find(self.active_faction_quests, "task_id", task_def.Id) then
					local quest = task_def:GenerateQuest(faction_id)
					if quest then
						negotiable_quests[#negotiable_quests+1] = quest
					end
				end
			end
		end
	end
	
	local suggestions = {}
	for i = 1, 3 do
		local quest, idx = table.rand(negotiable_quests, self.progress_begin_time)
		table.insert(suggestions, quest)
		table.remove(negotiable_quests, idx)
	end
	
	return suggestions
end

function OnMsg.NewHour()
	if not g_Legislature then return end
	
	for idx, quest in ripairs(g_Legislature.active_faction_quests) do
		if quest:EvalSuccess() or quest.expiration_time <= GameTime() then
			quest:Complete(idx)
		end
	end
	
	for idx, quest in ripairs(g_Legislature.completed_faction_quests) do
		if quest.expiration_time <= GameTime() then
			quest:RemoveEffect(idx)
		end
	end
end

function OnMsg.LegislatureBeginSession()
	AddHUDNotification("SessionOpen")
	AddOnScreenNotification("PoliticsOpenSession", function() OpenElections(nil, "laws") end, { expiration = g_Legislature.progress_end_time - GameTime() })
	if GetMartianAssemblyBuilding() then
		PlayVoicedText(T(798844974010, --[[voice:aide]] "Assembly session open"))
	else
		PlayVoicedText(T(772603092668, --[[voice:aide]] "Council session open"))
	end
end

function OnMsg.LegislatureCloseSession()
	RemoveHUDNotification("SessionOpen")
	RemoveOnScreenNotification("PoliticsOpenSession")
end

GameVar("g_AllPoliciesVisibleCheat", false)

function Legislature:RecalcPoliciesState()
	local function find_next_prepared_policy(policy)
		local category = policy.PolicyCategory
		for policy_id in pairs(g_Legislature.policies_prepared) do
			local policy_def = PolicyDefs[policy_id]
			local same_category = policy_def and policy_def.PolicyCategory == category
			if same_category and policy.SortKey <= policy_def.SortKey and (not g_Independence or not policy_def.PreIndependence) then
				return true
			end
		end
		return false
	end

	local function is_first_unhidden_policy(policies)
		for _, policy in ipairs(policies) do
			if policy.state ~= "hidden" then
				return false
			end
		end
		return true
	end
	
	local function has_visible_laws(policy_laws)
		for _, law_def in ipairs(policy_laws) do
			if not law_def.Prerequisite or law_def.Prerequisite() then
				return true
			end
		end
		return false
	end
	
	local function get_non_hidden_policies(policies)
		local non_hidden_policies = 0
		for _, policy_data in ipairs(policies) do
			if policy_data.state ~= "hidden" then
				non_hidden_policies = non_hidden_policies + 1
			end
		end
		return non_hidden_policies
	end
	
	local function are_prev_prepared(policies)
		for _, policy_data in ipairs(policies) do
			local preset = policy_data.preset
			local state = policy_data.state
			if state == "locked" or (state == "visible" and not self:IsPolicyPrepared(preset.id)) then
				return false
			end
		end
		return true
	end

	local policies_unlocked = {}
	local starting_amount = 3
	local martian_assembly_amount = GetMartianAssemblyBuilding() and 7 or 0
	local total_unlocked = starting_amount + martian_assembly_amount
	local category_defs = {}
	ForEachPreset("PolicyCategoryDef", function(preset, _, items)
		if preset.Visible and
			(preset.id ~= "Governance" or not not GetMartianAssemblyBuilding()) and
			(preset.id ~= "FounderStage" or (not FounderStageCompleted.__eval() or ActiveLaws.Policy_SkipFounderStage))
		then
			items[#items + 1] = preset
			policies_unlocked[preset.id] = total_unlocked
		end
	end, category_defs)
	
	local categories = {}
	self.prev_policy_laws_state = self.prev_policy_laws_state or {}
	for _, category_preset in ipairs(category_defs) do
		local category_id = category_preset.id
		local idx = #categories + 1
		
		ForEachPreset("PolicyDef", function(policy_preset) 
			local id = policy_preset.id
			local policy_laws = GetPolicyLaws(id)
			if category_id == policy_preset.PolicyCategory and #policy_laws > 0 then
				local state
				local hidden_after_independence = g_Independence and policy_preset.PreIndependence
				local visible_laws = has_visible_laws(policy_laws)
				local non_hidden_policies = get_non_hidden_policies(categories[idx])
				
				if not visible_laws or hidden_after_independence then
					state = "hidden"
				elseif non_hidden_policies < policies_unlocked[category_id] then
					local category_policies = categories[idx] or {}
					local prev_prepared = are_prev_prepared(categories[idx])
					if g_AllPoliciesVisibleCheat or (prev_prepared or is_first_unhidden_policy(category_policies)) then
						state = "visible"
					elseif self:IsPolicyPrepared(id) then
						state = "visible"
					else
						state = "locked"
					end
				elseif self:IsPolicyPrepared(id) then
					state = "visible"
				else
					state = find_next_prepared_policy(policy_preset) and "locked" or "hidden"
				end
				local new_unlocked = false
				local prev_state = self.prev_policy_laws_state and self.prev_policy_laws_state[id]
				if prev_state ~="visible" and state=="visible" and not self:IsPolicyPrepared(id) then
					new_unlocked = true
					table.set(self,"cur_policy_laws_state",id, true)
				end
				table.set(self,"prev_policy_laws_state",policy_preset.id,state)
				categories[idx] = table.create_add(categories[idx], { preset = policy_preset, state = state , new_unlocked = self.cur_policy_laws_state and self.cur_policy_laws_state[id]})
			end
		end)
		
		if next(categories[idx]) then
			categories[idx].category_id = category_id
		end
	end
	
	return categories
end

function OnMsg.MartianIndependence()
	-- deactivate pre independence active laws
	for _, law_instance in ripairs(ActiveLaws) do
		local policy = PolicyDefs[law_instance.policy]
		if policy and policy.PreIndependence then
			law_instance:Deactivate()
		end
	end
	
	-- clear preparation of pre independenc law/policy
	local legislature = g_Legislature
	local is_preparing_pre_independence = PolicyDefs[legislature.session_action_param]
	is_preparing_pre_independence = is_preparing_pre_independence and is_preparing_pre_independence.PreIndependence
	if legislature and legislature.session_action == "prepare" and is_preparing_pre_independence then
		legislature.session_action = "none"
		legislature.session_action_param = false
	end
end





----- Faction task

DefineConstInt("Factions", "FactionTaskActiveDuration", 5, "sols")
DefineConstInt("Factions", "FactionTaskCompleteDuration", 15, "sols")
DefineConstInt("Factions", "FactionTaskSuccessApproval", 0.6, "Stat")
DefineConstInt("Factions", "FactionTaskCooldown", 6, "sols")

GameVar("g_OnCooldownTasks", {})

function Legislature:GenerateFactionOpportunity()
	if GameTime() == 0 then return end
	local legislature = g_Legislature
	if not legislature or legislature.active_faction_task then return end

	local unhappy_factions_groups = {}
	for faction_id in pairs(legislature.legislature_members) do
		local approval_data = legislature.factions_approval[faction_id]
		local approval = approval_data and DivAsFloats(approval_data.approval, const.Scale.Stat) or 0
		if approval < 0 then
			unhappy_factions_groups[1] = table.create_add(unhappy_factions_groups[1], faction_id)
		elseif approval < 0.5 then
			unhappy_factions_groups[2] = table.create_add(unhappy_factions_groups[2], faction_id)
		elseif approval < 1 then
			unhappy_factions_groups[3] = table.create_add(unhappy_factions_groups[3], faction_id)
		end
	end
	
	local unhappy_factions_quests = {}
	for i = 1, 3 do
		local factions_approval_group = unhappy_factions_groups[i]
		for _, faction_id in ipairs(factions_approval_group) do
			local faction_def = FactionDefs[faction_id]

			for _, task_def in ipairs(faction_def.tasks) do
				if not table.find(legislature.active_faction_quests, "task_id", task_def.Id) and task_def:IsOffCooldown() then
					local quest = task_def:GenerateQuest(faction_id)
					if quest then
						local task = FactionTask:new(quest)
						unhappy_factions_quests[faction_id] = table.create_add(unhappy_factions_quests[faction_id], task)
					end
				end
			end
		end
		
		if next(unhappy_factions_quests) then
			local picked_faction = table.rand(table.values(unhappy_factions_quests))
			if picked_faction then
				local picked_task = table.rand(picked_faction)
				if picked_task then
					picked_task:Activate()
					break
				end
			end
		end
	end
end

function OnMsg.LegislatureCloseSession(silent)
	if not g_Legislature or silent then return end
	g_Legislature:GenerateFactionOpportunity()
end

DefineClass.FactionTask = { -- or 'Faction Opportunity' in-game
	__parents = { "FactionQuest", },
}

function FactionTask:Init()
	self.expiration_time = GameTime() + const.Factions.FactionTaskActiveDuration
end

function FactionTask:Activate()
	assert(g_Legislature)
	assert(not g_Legislature.active_faction_task, "Only one faction task can be active at a time.")
	g_Legislature.active_faction_task = self
	local id = self.task_id
	assert(id)
	g_OnCooldownTasks[id] = GameTime() + const.Factions.FactionTaskCooldown
	AddCustomOnScreenNotification(self:GetNotificationId(), T(431247896679, "Faction Opportunity"), self:GetExplanation(), nil, function(cur_obj, params, res)
			if res == 2 then
				g_Legislature.active_faction_task = false
				RemoveOnScreenNotification(self:GetNotificationId())
			else
				ViewCycledObj(self.target)
			end
		end, { 
		faction_name = FactionDefs[self.faction_id].short_name,
		explanation = self:GetExplanation("no_faction_name"), 
		popup_preset = "FactionTask", 
		game_time = true, 
		display_countdown = true, 
		dismissable = false, 
		expiration = const.Factions.FactionTaskActiveDuration,
	}, false)
	CreateRealTimeThread(function()
		local ok = WaitMsg("VoteOutcomeClosed", 2 * 60 * 1000)
		if ok then
			Sleep(1000)
			PlayVoicedText(T(611198153779, --[[voice:aide]] "New Faction opportunity"))
		end
	end)
end

function FactionTask:Complete()
	assert(g_Legislature)
	local idx = table.findfirst(g_Legislature.active_faction_quests, function(_, item) return item == self end)
	g_Legislature.active_faction_task = false
	self:EvalSuccess()
	if self.success then
		if not g_Legislature.completed_faction_tasks then 
			g_Legislature.completed_faction_tasks = {}
		end
		table.insert(g_Legislature.completed_faction_tasks, self)
		self.expiration_time = GameTime() + const.Factions.FactionTaskCompleteDuration
		Msg("FactionTaskCompleted", self)
	end
	RemoveOnScreenNotification(self:GetNotificationId())
end

function FactionTask:Eval()
	return self.success and const.Factions.FactionTaskSuccessApproval
end

function FactionTask:CreateLikeExplanation()
	return self.success and T(173578801937, "Faction Opportunity taken")
end

function FactionTask:RemoveEffect(idx)
	assert(g_Legislature)
	table.remove(g_Legislature.completed_faction_tasks, idx)
end

function Legislature:CheckActiveFactionTaskSuccess()
	local task = self.active_faction_task
	if not task then return end
	
	if task:EvalSuccess() or task.expiration_time <= GameTime() then
		task:Complete()
	end
	
	for idx, task in ripairs(self.completed_faction_tasks) do
		if task.expiration_time <= GameTime() then
			task:RemoveEffect(idx)
		end
	end
end

function CheckActiveFactionTasksSuccessFunc()
	if g_Legislature then
		g_Legislature:CheckActiveFactionTaskSuccess()
	end
end

OnMsg.NewHour = CheckActiveFactionTasksSuccessFunc

-- offer agenda logic

function Legislature:GetPolicyApprovalRate(faction_id, policy_id)
	-- approval rate calculated based on faction's support for this policy
	local laws = GetPolicyLaws(policy_id, "check_prerequisite")
	local is_active
	local best_law_data
	for _, law in ipairs(laws) do
		local law_id = law.id
		if not ActiveLaws[law_id] then
			local vote = self:CountVotes(law_id)
			vote = vote[faction_id]
			local law_approval_rate = MulDivRound(vote.support or 0, 100, self.legislature_members[faction_id])
			if not best_law_data or best_law_data.approval_rate < law_approval_rate then
				best_law_data = { approval_rate = law_approval_rate, law = law }
			end
		else
			is_active = true
		end
	end
	
	if not best_law_data then return end
	
	local policy_text, action
	local policy_name = PolicyDefs[policy_id].display_name
	local law_name = best_law_data.law.display_name
	if is_active then
		policy_text = T{775010042467, "Change the <policy_name> policy to <law_name>", policy_name = policy_name, law_name = law_name }
		action = "enact"
	elseif self:IsPolicyPrepared(policy_id) then
		policy_text = T{905848001451, "Enact <law_name> as <policy_name> policy", policy_name = policy_name, law_name = law_name }
		action = "enact"
	else
		policy_text = T{878580745130, "Prepare the <policy_name> policy", policy_name = policy_name }
		action = "prepare"
	end
	
	best_law_data.policy_text = policy_text
	best_law_data.action = action
	
	return best_law_data
end

function Legislature:GetFactionAgendaAction(faction_id)
	local available_policies = {}
	local policy_categories = self:RecalcPoliciesState()
	for _, category_data in ipairs(policy_categories) do
		local category_id = category_data.category_id
		for _, policy_data in ipairs(category_data) do
			local state = policy_data.state
			local preset = policy_data.preset
			if policy_data.state == "visible" then
				local best_law_data = self:GetPolicyApprovalRate(faction_id, preset.id)
				if best_law_data then
					table.insert_sortedby_field(available_policies, { 
						policy_id = preset.id, 
						law_id = best_law_data.law.id,
						approval_rate = best_law_data.approval_rate, 
						policy_text = best_law_data.policy_text, 
						action = best_law_data.action 
					}, "approval_rate")
				end
			end
		end
	end
	
	local highest_approval_rate = available_policies[#available_policies]
	highest_approval_rate = highest_approval_rate and highest_approval_rate.approval_rate
	while highest_approval_rate do
		local policy = available_policies[1]
		if policy and policy.approval_rate < highest_approval_rate then
			table.remove(available_policies, 1)
		else
			highest_approval_rate = false
		end
	end
	
	local picked_policy_data = table.rand(available_policies, self.progress_begin_time)
	return picked_policy_data
end

function Legislature:OfferAgenda()
	local factions_offers = {}
	for faction_id, seats in sorted_pairs(self.legislature_members) do
		local picked_policy_data = self:GetFactionAgendaAction(faction_id)
		if picked_policy_data then
			table.insert_sortedby_field(factions_offers, { 
				law_id = picked_policy_data.law_id, 
				policy_id = picked_policy_data.policy_id, 
				faction_id = faction_id, 
				offer_data = picked_policy_data,
				policy_text = picked_policy_data.policy_text, 
				approval_rate = picked_policy_data.approval_rate, 
				action = picked_policy_data.action,
				description = picked_policy_data.action == "enact" and T{LawDefs[picked_policy_data.law_id].description, LawDefs[picked_policy_data.law_id]} or T{PolicyDefs[picked_policy_data.policy_id].description, PolicyDefs[picked_policy_data.policy_id]}
			}, "approval_rate")
		end
	end
	
	
	if #factions_offers <= 3 then
		return factions_offers
	end
	
	local grouped_by_approval_rate = {}
	for _, faction_data in ripairs(factions_offers) do
		if not table.find(grouped_by_approval_rate[#grouped_by_approval_rate], "faction_id", faction_data.faction_id) then
			local approval_rate = faction_data.approval_rate
			local idx = #grouped_by_approval_rate + 1
			grouped_by_approval_rate[idx] = table.create_add(grouped_by_approval_rate[idx], faction_data)
			for _, fd in ipairs(factions_offers) do
				if fd ~= faction_data and fd.approval_rate == approval_rate then
					table.insert(grouped_by_approval_rate[idx], fd)
				elseif fd.approval_rate > approval_rate then
					break
				end
			end
		end
	end
	
	local agenda_offers = {}
	while #agenda_offers < 3 do
		for _, offers in ipairs(grouped_by_approval_rate) do
			local picked, idx = table.rand(offers, self.progress_begin_time)
			table.remove(offers, idx)
			table.insert(agenda_offers, picked)
		end
	end
	return agenda_offers
end

function Legislature:PickAgendaOffer(offer)
	self.offered_agenda = offer
	local action = offer.action
	local dlg = GetDialog("PoliticsDlg")
	self.session_action = "none"
	self.session_action_param = false
	if dlg then
		dlg:SetMode("laws")
	end
end

function Legislature:PreparePolicy(policy)
	self.policies_prepared[policy] = true
	Msg("PolicyPrepared", policy)
end

function Legislature:IsPolicyPrepared(policy)
	return self.policies_prepared[policy]
end

DefineConstInt("Factions", "AcceptedAgendaOfferApproval", 0.3, "Stat")
DefineConstInt("Factions", "AcceptedAgendaOfferApprovalDuration", 5, 1) -- in sessions

function OnMsg.LegislatureCloseSession()
	if not g_Legislature then return end
	
	for idx, offered_agenda_data in ripairs(g_Legislature.factions_with_offered_agenda) do
		if g_Legislature.current_session - offered_agenda_data.added_in_session >= const.Factions.AcceptedAgendaOfferApprovalDuration then
			table.remove(g_Legislature.factions_with_offered_agenda, idx)
		end
	end
end

function OnMsg.ColonyApprovalPassed()
	RemoveOnScreenNotification("FounderStageDuration")
	if not g_Legislature then return end
	if not ActiveLaws.Policy_SkipFounderStage then
		EnactedInactiveLaws.Policy_SkipFounderStage = true
		local law_def = LawDefs.Policy_SkipFounderStage
		g_Legislature:PreparePolicy(law_def.policy)
	end
end




----- Hardened Support for factions


DefineConstInt("Factions", "HardenedSupportApproval", 0.1, "Stat")
DefineConstInt("Factions", "HardenedSupportDuration", 10, "sols")
function Legislature:AddHardenedSupportForFaction(faction_id)
	local time = GameTime()
	self.hardened_support_factions[faction_id] = { end_time = time + const.Factions.HardenedSupportDuration, explanation = T(551649117753, "Voting on a liked law even though the vote failed") }
end

function OnMsg.NewHour()
	if not g_Legislature then return end
	
	for faction_id, hardened_support_data in pairs(g_Legislature.hardened_support_factions) do
		if hardened_support_data.end_time <= GameTime() then
			g_Legislature.hardened_support_factions[faction_id] = nil
		end
	end
end

function GetPolicyStatus(policy_id)
	for _, states in pairs(g_Legislature and g_Legislature:RecalcPoliciesState()) do
		for _, policy in ipairs(states) do
			if policy.preset.id == policy_id and policy.state == "visible" then
				for _, law in ipairs(GetPolicyLaws(policy_id)) do
					if ActiveLaws[law.id] then
						return "enacted (any law)"
					end
				end
				if g_Legislature:IsPolicyPrepared(policy_id) then 
					return "prepared but not enacted"
				end
				return "visible but not prepared"
			end
		end
	end
	return "not visible"
end

if Libs.DevToolsPublic then

function CheatPrepareAllPolicies()
	if not CheatsEnabled() then return end
	if not g_Legislature then return end
	local categories = g_Legislature:RecalcPoliciesState()
	for _, category in ipairs(categories) do
		for _, policy_data in ipairs(category) do
			if policy_data.state ~= "hidden" then
				local policy = policy_data.preset
				g_Legislature:PreparePolicy(policy.id)
			end
		end
	end
end

function CheatEnactAllLaws()
	if not CheatsEnabled() then return end
	CheatPrepareAllPolicies()
	
	local categories = g_Legislature:RecalcPoliciesState()
	for _, category in ipairs(categories) do
		for _, policy_data in ipairs(category) do
			if policy_data.state ~= "hidden" then
				local policy = policy_data.preset
				local laws = GetPolicyLaws(policy.id, "check_prerequisite")
				local _, first_law = next(laws)
				if first_law then
					first_law:Activate()
				end
			end
		end
	end
end

end

if FirstLoad then
	FactionVoteReasons = {
		["law_like"] = T(533960277683, "Voted <em>FOR</em> because they like the law"),
		["law_dislike_high_approval"] = T(842113099604, "<em>ABSTAINED</em> because of high approval even though they hate the law"),
		["law_dislike"] = T(882051343290, "Voted <em>AGAINST</em> because they dislike the law"),
		["law_like_friendly_faction_leaning"] = T(757426060863, "Leaning <em>FOR</em> because the law is liked by a faction they like"),
		["law_like_friendly_faction_for"] = T(684322353736, "Voted <em>FOR</em> because the law is liked by a faction they like"),
		["law_like_hated_faction_leaning"] = T(127881669124, "Leaning <em>AGAINST</em> because the law is liked by a faction they hate"),
		["law_like_hated_faction_against"] = T(297541864801, "Voted <em>AGAINST</em> because the law is liked by a faction they hate"),
		["high_approval_leaning"] = T(507873395443, "Leaning <em>FOR</em> because of high approval"),
		["high_approval_for"] = T(592559542535, "Voted <em>FOR</em> because of high approval"),
		["low_approval_leaning"] = T(785612211179, "Leaning <em>AGAINST</em> because of low approval"),
		["low_approval_against"] = T(594300293282, "Voted <em>AGAINST</em> because of low approval"),
		["negotiations"] = T(186680160671, "<em>Negotiations</em> affected their vote"),
		["negotiations_for"] = T(837982696808, "Voted <em>FOR</em> due to <em>Negotiations</em>"),
		["negotiations_abstain"] = T(435829263368, "<em>ABSTAIN</em> due to <em>Negotiations</em>"),
		["divided"] = T(919009471610, "Divided opinions on the law"),
	}
end