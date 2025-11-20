local FactionStandingMin = 0
local FactionStandingMax = 5

-- Factions-related aspect of Colonist

DefineClass.FactionObject = {
	__parents = { "InitDone" },
	
	faction_standings = false, -- { [faction_id] = value }
	faction_supported = false,
}

function FactionObject:Init()
	self.faction_standings = self.faction_standings or {}
end

-- this must work with a table 'colonist' which is not yet a FactionObject, as we need to choose factions for applicants in the applicant pool, not yet Colonists
function InitFactionStandings(colonist, seed)
	local faction_standings, faction_standings_count = {}, 0
	
	local seed, _ = seed or AsyncRand()
	if colonist.traits.Martianborn then
		for _, law in ipairs(ActiveLaws) do
			local chance = law.faction_star_chance
			if chance > 0 and seed % 100 < chance then
				_, seed = BraidRandom(seed)
				local faction
				faction, _, seed = table.weighted_rand(law.faction_star, "weight", seed)
				faction_standings[faction.value] = 1
			end
			_, seed = BraidRandom(seed)
		end
	elseif g_FactionsHolder.assembly_choice_faction_weights and Colonist.CanVote(colonist) then
		local faction_stars = g_FactionsHolder.assembly_choice_faction_weights
		local choice_def = AssemblyChoiceDefs[g_FactionsHolder.assembly_choice]
		local initial_factions_count = choice_def.max_factions
		local max_initial_stars = Min(choice_def.initial_stars, #faction_stars * 5)
		local stars_given = 0
		for attempts = 0, 1000 do
			local faction, idx, can_use
			faction, idx, seed = table.weighted_rand(faction_stars, "weight", seed)
			local faction_id = faction.faction_id
			local standing = faction_standings[faction_id]
			if standing then
				if standing < FactionStandingMax then
					faction_standings[faction_id] = standing + 1
					stars_given = stars_given + 1
					if stars_given == max_initial_stars then break end
				end
			elseif faction_standings_count < initial_factions_count then
				faction_standings[faction_id] = 1
				faction_standings_count = faction_standings_count + 1
				stars_given = stars_given + 1
				if stars_given == max_initial_stars then break end
			end
			attempts = attempts + 1
			assert(attempts < 990, "Faction standing allocation failed - check data in assembly choice defs")
		end

		local _, mars_liberty = next(colonist.city.labels.MonumentOfMarsLiberty)
		if mars_liberty then
			mars_liberty:BecomeFactionSupporter(colonist, faction_standings)
		end
	end
	
	colonist.faction_standings = faction_standings
	colonist.faction_supported = nil
	FactionObject.RecalcFactionSupport(colonist, seed)
	return colonist
end

function FactionObject:GetFactionStanding(faction_id)
	assert(not self.traits.Tourist)
	return self.faction_standings and self.faction_standings[faction_id] or 0
end

function FactionObject:ChangeFactionStanding(faction_id, value, clamp_min, clamp_max)
	assert(FactionDefs[faction_id])
	assert(not self.traits.Tourist)
	assert(not FactionDefs[faction_id].is_sponsor or FactionDefs[faction_id].is_martian)
	if value > 0 and ActiveLaws.Policy_PoliticalOpponents_Outlaw and self.dome then
		local secret_police = table.get(self, "dome", "labels", "SecretPoliceBase", 1)
		if secret_police and not secret_police.destroyed then
			return
		end
	end
	if faction_id == g_FactionDisaster_Dissolution_FactionDissolved then
		return
	end
	if self.faction_standings then
		local standing = self.faction_standings[faction_id] or 0
		local new_standing = Clamp(standing + value, clamp_min or FactionStandingMin, clamp_max or FactionStandingMax)
		if new_standing ~= standing then
			self.faction_standings[faction_id] = new_standing
			self:RecalcFactionSupport()
		end
	end
end

function FactionObject:ClearFactionStanding(faction_id)
	if self.faction_standings then
		self.faction_standings[faction_id] = nil
		self:RecalcFactionSupport()
	end
end

function FactionObject:RecalcFactionSupport(seed)
	local max_id, max_standing = false, FactionStandingMin - 1
	local seed, _ = seed or 0
	
	local base_threshold = const.Factions.SympathizerThreshold 
	for faction_id in pairs(self.faction_standings) do
		local sympathizer_threshold = base_threshold + (g_FactionsHolder.active_factions[faction_id] and 0 or 1) 
		local standing = FactionObject.GetFactionStanding(self, faction_id)
		for _, trait in ipairs(RequiredTraitsPerFaction[faction_id]) do
			if self.traits[trait] then
				standing = 0
				break
			end
		end
		if standing >= sympathizer_threshold then
			if	standing > max_standing then
				max_id, max_standing = faction_id, standing
			elseif standing == max_standing then
				if faction_id == self.faction_supported then
					max_id = faction_id
				elseif seed & 1 == 0 then
					max_id = faction_id
				end
			end
		end
		_, seed = BraidRandom(seed)
	end
	local prev = self.faction_supported
	self.faction_supported = max_id or false
	Msg("RecalcFactionSupport", self, prev, self.faction_supported)
end

function FactionObject:GetUIFactionsRollover()
	local lines = {}
	if self:CanVote() then
		local active_factions = g_FactionsHolder.active_factions
		for faction_id, standing in sorted_pairs(self.faction_standings) do
			local standing = self:GetFactionStanding(faction_id)
			if standing > 0 then
				lines[#lines+1] = T{166642474537, "<left><display_name><inactive><tab 300><u(standing)>", 
					display_name = FactionDefs[faction_id].display_name,
					inactive = active_factions[faction_id] and "" or T(267988794851, " (inactive)"),
					standing = string.rep("<image UI/Common/star_gold.tga>", standing),
				}
			end
		end
	end
	return TList(lines, "\n")
end

function FactionObject:GetUIFactionsSupported()
	return T{369119876255, "Supports <supported>", supported = self.faction_supported and FactionDefs[self.faction_supported].display_name or T(221845019757, "no one")}
end

function SavegameFixups.FactionObjectLabel()
	for _, colonist in ipairs(UIColony.city_labels.labels.Colonist) do
		if colonist:CanVote() then
			colonist.city:AddToLabel("FactionObject", colonist)
			if colonist.dome then
				colonist.dome:AddToLabel("FactionObject", colonist)
			end
		else
			colonist.faction_supported = nil
			colonist.faction_standings = nil
		end
	end
end

-- Factions-related aspect of Colony

DefineClass.FactionsHolder = {
	__parents = { "InitDone", "LogClass" },
	
	active_factions = false,
	factions_approval = false,
	factions_tension = false,
	global_tension = false,
	factions_disaster = false,
	factions_tension_warnings = false,
	
	last_active_factions_update = 0,
	LogFilePath = "Factions.log",
	
	assembly_choice = false,
	assembly_choice_faction_weights = false,
	assembly_choice_goal = false,
}

GameVar("g_FactionsHolder", false)

function FactionsHolder:Init()
	g_FactionsHolder = self
	self.active_factions = {}
	self.factions_approval = {}
	self.factions_tension = {}
	self.factions_disaster = {}
	self.factions_tension_warnings = {}
end

local function max_count_id(count)
	local max_id, max_n = false, 0
	for id, n in pairs(count) do
		if max_n < n then
			max_id, max_n = id, n
		end
	end
	return max_id
end

function FactionsHolder:GetColonyFactionsSupport(active_only)
	local count = {}
	for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
		local faction_id = colonist.faction_supported
		if faction_id and (not active_only or self.active_factions[faction_id]) then
			count[faction_id] = (count[faction_id] or 0) + 1
		end
	end
	return max_count_id(count), count
end

-- returns array { faction_id = ..., count = ... }, sorted descending by count
function FactionsHolder:GetFactionsSorted(active_only)
	local _, support_count = g_FactionsHolder:GetColonyFactionsSupport("active_only")
	local sorted = {}
	local active_factions = g_FactionsHolder.active_factions
	for faction_id, count in pairs(support_count) do
		sorted[#sorted+1] = { faction_id = faction_id, count = count }
	end
	table.sortby_field_descending(sorted, "count")
	return sorted
end

function Community:GetCommunityFactionsSupport(connected, active_factions_only)
	local count = {}
	for _, colonist in ipairs(self.labels.FactionObject) do
		local supported = colonist.faction_supported
		if supported and (not active_factions_only or g_FactionsHolder.active_factions[supported]) then
			count[supported] = (count[supported] or 0) + 1
		end
	end
	if connected then
		for _, dome in ipairs(self:GetConnectedDomes()) do
			for _, colonist in ipairs(self.labels.FactionObject) do
				local supported = colonist.faction_supported
				if supported and (not active_factions_only or g_FactionsHolder.active_factions[supported]) then
					count[supported] = (count[supported] or 0) + 1
				end
			end
		end
	end
	return max_count_id(count), count
end

function OnMsg.ColonistBecameAdult(colonist)
	assert(colonist:IsKindOf("FactionObject"))
	if colonist.traits.Tourist then return end
	local dome = colonist.dome
	if colonist.traits.Martianborn then
		if IsKindOf(dome, "Dome") then		-- can be NaturalHabitat/MicroGHabitat
			local most_supported, all_supported = dome:GetCommunityFactionsSupport("include connected")
			if most_supported then
				FactionObject.ChangeFactionStanding(colonist, most_supported, 1)
			end
		end
	end
	colonist.city:AddToLabel("FactionObject", colonist)
	if dome and IsKindOf(dome, "Dome") then
		colonist.dome:AddToLabel("FactionObject", colonist)
	end
end

function InitMissingFactionStandings()
	g_FactionsHolder = g_FactionsHolder or UIColony
	g_FactionsHolder.active_factions = g_FactionsHolder.active_factions or {}
	g_FactionsHolder.factions_approval = g_FactionsHolder.factions_approval or {}
	for _, colonist in ipairs(UIColony.city_labels.labels.Colonist) do
		if colonist.traits.Tourist then
			colonist.faction_standings = nil
			colonist.faction_supported = nil
			colonist.faction_standings_perm = nil
		else
			if colonist.faction_standings_perm then
				colonist.faction_standings = colonist.faction_standings_perm
				colonist.faction_standings_perm = nil
			end
			if not colonist.faction_standings then
				InitFactionStandings(colonist)
			end
		end
	end
	g_FactionsHolder:RecalcActiveFactions()
end

OnMsg.LoadGame = InitMissingFactionStandings

function OnMsg.GameStateChanged(changed)
	if changed.Tutorial then
		return InitMissingFactionStandings()
	end
end

-- UI stuff

function FactionsHolder:GetUIFactionsSupport()
	local _, count = self:GetColonyFactionsSupport()

	local lines = {}
	local voters_count = g_FactionsHolder:GetVotersCount()
	for faction_id, count in pairs(count) do
		lines[#lines+1] = { T{212891837075, "<left><display_name><below><tab 300><right><count>", 
			display_name = Untranslated(faction_id),-- and FactionDefs[faction_id].display_name or T(6761, "None"), 
			below = (not self.active_factions[faction_id]) and T(532579358228, " (inactive)") or "",
			count = count }, 
		count }
	end
	table.sortby_field_descending(lines, 2)
	return TList(table.map(lines, 1), "\n")
end

function FactionsHolder:GetUIFactionsTension()
	return TList(ForEachPreset("FactionDef", function(faction, group, lines)
		if g_FactionsHolder.active_factions[faction.id] then
			local tension = g_FactionsHolder.factions_tension[faction.id] or 0
			if tension > 0 then
				lines[#lines+1] = T{374039502048, "<left><display_name><tab 300><right><tension>", display_name = Untranslated(faction.id), tension = tension}
			end
		end
	end, { T{240654591612, "<underline><left><display_name><tab 300><right><tension></underline>", display_name = Untranslated("Global Tension"), tension = g_FactionsHolder.global_tension} }), "\n")
end

function FactionsHolder:GetUIFactionsAvgStandings()
	local avg = {}
	local count = {}
	for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
		ForEachPreset("FactionDef", function(faction, group, count, avg)
			if faction.is_sponsor then return end
			local faction_id = faction.id
			local standing = colonist:GetFactionStanding(faction_id)
			if standing ~= 0 then
				count[faction_id] = (count[faction_id] or 0) + 1
				avg[faction_id] = (avg[faction_id] or 0) + standing * 1.0
			end
		end, count, avg)
	end
	for faction_id, standing in pairs(avg) do
		avg[faction_id] = standing / count[faction_id]
	end
	
	local lines = {}
	local voters_count = g_FactionsHolder:GetVotersCount()
	for faction_id, count in pairs(avg) do
		lines[#lines+1] = { T{473009433660, "<left><display_name><inactive><tab 300><right><dotTwo(count)>", 
			display_name = Untranslated(faction_id),-- and FactionDefs[faction_id].display_name or T(6761, "None"), 
--			display_name = faction_id and FactionDefs[faction_id].display_name or T(6761, "None"), 
			inactive = (not faction_id or self.active_factions[faction_id]) and "" or T(267988794851, " (inactive)"),
			count = count }, 
		count }
	end
	table.sortby_field_descending(lines, 2)
	lines = table.map(lines, 1)
	
	lines[#lines+1] = T{372991122592, "\n<underline><left>Per-faction stars:</underline>\n" }
	local per_faction = {}
	for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
		ForEachPreset("FactionDef", function(faction, group, per_faction)
			if faction.is_sponsor then return end
			local faction_id = faction.id
			local standing = colonist:GetFactionStanding(faction_id)
			if standing > 0 then
				per_faction[faction_id] = per_faction[faction_id] or {}
				per_faction[faction_id][standing] = (per_faction[faction_id][standing] or 0) + 1
			end
		end, per_faction)
	end
	for faction_id, counts in sorted_pairs(per_faction) do
		lines[#lines+1] = T{719659368382, "<left><u(faction_id)><tab 208><c1><tab 236><c2><tab 262><c3><tab 298><c4><tab 324><c5>", faction_id = faction_id, 
			c1 = counts[1] or " - ", c2 = counts[2] or " - ", c3 = counts[3] or " - ", c4 = counts[4] or " - ", c5 = counts[5] or " - " }
	end

	lines[#lines+1] = T{452874185404, "\n<underline><left>Faction Tension:<right><global></underline>\n", global = self.global_tension or 0 }
	for faction_id, tension in sorted_pairs(self.factions_tension) do
		if self.active_factions[faction_id] then
			lines[#lines+1] = T{161499686508, "<left><u(faction_id)><right><tension>", faction_id = faction_id, tension = tension }
		end
	end
	
	return TList(lines, "\n")
end

function Community:HasFactionSupportMessage()
	for _, colonist in ipairs(self.labels.FactionObject) do
		if colonist.faction_supported then
			return true
		end
	end
end

function Community:GetFactionSupportMessage()
	local _, count = self:GetCommunityFactionsSupport()
	local lines = {}
	for faction_id, count in pairs(count) do
		lines[#lines+1] = { T{479759664079, "<left><display_name><right><count>", 
			display_name = faction_id and FactionDefs[faction_id].display_name or T(6761, "None"), 
			count = count }, 
		count }
	end
	table.sortby_field_descending(lines, 2)
	return TList(table.map(lines, 1), "\n")
end

function TFormat.dotTwo(context_obj, value)
	if value == math.floor(value) then
		return value
	end
	
	return Untranslated(string.format("%.2f", value))
end

function TFormat.StatDotTwo(context_obj, value)
	value = value * 1.0 / const.Scale.Stat
	if value == math.floor(value) then
		return value
	end
	
	return Untranslated(string.format("%.2f", value))
end

function FactionsHolder:GetVotersCount()
	return #UIColony.city_labels.labels.FactionObject
end

-- Utility functions

function FactionsHolder:RecalcActiveFactions()
	if g_Legislature:IsSponsorFactions() then
		self.active_factions = {}
		for faction_id in pairs(self.legislature_members) do
			self.active_factions[faction_id] = true
		end
		return
	end

	local faction_supporters = {}
	for faction_id in pairs(self.active_factions) do
		faction_supporters[faction_id] = 0
	end
	for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
		local faction_id = colonist.faction_supported
		if faction_id then
			faction_supporters[faction_id] = (faction_supporters[faction_id] or 0) + 1
		end
	end
	
	local factions_sorted = {}
	for faction_id, count in pairs(faction_supporters) do
		factions_sorted[#factions_sorted+1] = { faction_id = faction_id, count = count }
	end
	table.sortby_field(factions_sorted, "count")
	
	local voters_count = self:GetVotersCount()
	local become_active = const.Factions.BecomeActiveThreshold
	local become_active_percent = const.Factions.BecomeActiveThresholdPercent
	local become_inactive = const.Factions.BecomeInactiveThreshold
	local become_inactive_percent = const.Factions.BecomeInactiveThresholdPercent
	local factions_count_min = const.Factions.MinActive
	local factions_count_max = const.Factions.MaxActive

	local changed_this_time

	while true do
		local any_changes
		-- try to remove one
		if table.count(self.active_factions) > factions_count_min then
			for i, fs in ipairs(factions_sorted) do
				local faction_id, count = fs.faction_id, fs.count
				if self.active_factions[faction_id] and
					(not changed_this_time or not changed_this_time[faction_id]) and
					count * 100 <= Max(become_inactive * 100, become_inactive_percent * voters_count)
				then
					self.active_factions[faction_id] = nil
					changed_this_time = changed_this_time or {}
					changed_this_time[faction_id] = true
					Msg("FactionBecomesInactive", faction_id)
					dbg(faction_log(faction_id, "becomes inactive"))
					any_changes = faction_id
					break
				end
			end
		end
		
		-- try to add one
		if table.count(self.active_factions) < factions_count_max then
			for i, fs in ripairs(factions_sorted) do
				local faction_id, count = fs.faction_id, fs.count
				if not self.active_factions[faction_id] and
					(not changed_this_time or not changed_this_time[faction_id]) and
					count * 100 >= Max(become_active * 100, become_active_percent * voters_count)
				then
					self.active_factions[faction_id] = true
					changed_this_time = changed_this_time or {}
					changed_this_time[faction_id] = true
					Msg("FactionBecomesActive", faction_id)
					dbg(faction_log(faction_id, "becomes active"))
					any_changes = faction_id
					self.last_active_factions_update = GameTime()
					break
				end
			end
		end
		
		if any_changes then
			Msg("ActiveFactionsChange", any_changes)
		else
			break
		end
	end
	ObjModified(self)
end

GameVar("g_FactionBecomesActiveNotif", {})
GameVar("g_FactionLikesNotif", {})
GameVar("g_FactionDislikesNotif", {})
function OnMsg.FactionBecomesActive(faction_id)
	local preset = FactionDefs[faction_id]
	local data = {reason = T(725690484410, "<faction_icon> A new faction has been created - <faction_name>. Here is an excerpt from their manifesto:<newline><newline><faction_description><newline><newline>"), 
					faction_icon = Untranslated("<image " ..preset.icon .. " 600>"),					
					faction_name = preset.display_name, 
					faction_description = IsUIStyleUsingGamepad() and preset.description_gamepad or preset.description}
	RequestStaticDataNotif(g_FactionBecomesActiveNotif, "FactionBecomesActive", false,GenerateDefaultNotifiParamFunc(T(565450878451, "Factions")), data)
end

local function AddFactionLikeDislikeNotification(faction_id,faction_like_id, bLike)
	local preset = FactionDefs[faction_id]
	if not preset then return  end
	local like_def = table.find_value(preset.likes, "Id", faction_like_id)
	if not like_def then return  end
	
	if not like_def.NotificationRollover then return end
	
	local reason, notif_id, rollover_title, container
	if bLike then
		reason        = T(673840405889, "<faction_like_text>")
		notif_id      = "FactionLikes"
		rollover_title= T(918320680468, "Faction Likes")
		container     = g_FactionLikesNotif
	else
		reason        = T(323333644784, "<faction_like_text>")
		notif_id      = "FactionDislikes"
		rollover_title= T(807604576749, "Faction Dislikes")
		container     = g_FactionDislikesNotif
	end
	
	local data = {reason = reason,
					 faction_name = preset.display_name, 
					 faction_like_text = like_def.NotificationRollover,
					 obj_icon = preset.icon, obj_icon_scale = 800,obj_icon_columns = 1,
					 reason_id = faction_id..(faction_like_id or "")..(bLike and "like" or "dislike")
					 }
	RequestStaticDataNotif(container, notif_id, false, GenerateDefaultNotifiParamFunc(rollover_title), data, false, false)
end

function FactionsHolder:UIFactionApproval()
	local list = ForEachPreset("FactionDef", function(faction, group, list, factions_approval)
		local faction_approval = factions_approval[faction.id]
		if faction_approval and faction_approval.polarization ~= 0 then
			list[#list+1] = T{322374262122, "<left><underline><name><tab 300><right><approval>/<polarization>/<tension></underline><left>", 
				name = faction.display_name, 
				approval = faction_approval.approval, 
				polarization = faction_approval.polarization,
				tension = g_FactionsHolder.factions_tension[faction.id] or 0 }
			list[#list+1] = faction_approval.debug_explanations
		end
	end, {}, g_FactionsHolder.factions_approval)
	return TList(list, "\n")
end

function FactionsHolder:RecalcFactionsApproval()
	local most_supported, faction_members = g_FactionsHolder:GetColonyFactionsSupport()
	ForEachPreset("FactionDef", function(faction, group, factions_approval)
		local approval, polarization, likes_data, debug_explanations = faction:EvalApproval(most_supported)
		local faction_id = faction.id
		local seats = g_Legislature and g_Legislature.legislature_members and g_Legislature.legislature_members[faction_id] or 0
		if seats > 0 then
			local old_likes_data = factions_approval[faction_id] and factions_approval[faction_id].likes_data
			for _, like_data in ipairs(likes_data) do
				local like_id = like_data.id
				local old_like_data = table.find_value(old_likes_data, "id", like_id)
				if old_like_data then
					if old_like_data.value > 0 and like_data.value > old_like_data.value then
						AddFactionLikeDislikeNotification(faction_id, like_id, "like")
					elseif old_like_data.value < 0 and like_data.value < old_like_data.value then
						AddFactionLikeDislikeNotification(faction_id, like_id, not "like")
					end
				end
			end
		end
		factions_approval[faction_id] = { approval = approval, polarization = polarization, likes_data = likes_data, debug_explanations = debug_explanations }
	end, g_FactionsHolder.factions_approval)
	Msg("OnRecalcFactionsApproval", self)
end

function FactionsHolder:FactionsUpdate()
	if IsGameRuleActive("NoPolitics") then return end
	self:RecalcFactionsApproval()
	self:ApplyPolarization()
	self:ApplyStealing()
	self:RecalcActiveFactions()
	self:EvalTension()
	self:ApplyTension()
	self:RecalcFactionsDisasters()
	self:UpdateFactionsDisasters()
	g_Legislature:ElectMembers()
end

function DbgFactionsTick()
	local old_faction_log = faction_log
	faction_log = print
	g_FactionsHolder:FactionsUpdate()
	for _, building in ipairs(UIColony.city_labels.labels.FactionTargetBuilding) do
		building:BuildingDailyUpdate()
	end
	faction_log = old_faction_log
	ObjModified(g_FactionsHolder)
end

function OnMsg.NewHour(hour)
	if hour == 0 then
		dbg(faction_log("Starting faction update for Sol", UIColony.day))
		g_FactionsHolder:FactionsUpdate()
	elseif not IsGameRuleActive("NoPolitics") then
		g_FactionsHolder:RecalcFactionsApproval()
	end
end

function SavegameFixups.FactionsApprovalRename()
	g_FactionsHolder:RecalcFactionsApproval()
end

function FactionObject:Polarize(faction_id, star_chances, seed)
	local standing = self:GetFactionStanding(faction_id)
	local chance = star_chances[standing+1]
	if chance and BraidRandom(seed, 100) < chance then
		self:ChangeFactionStanding(faction_id, 1)
		return 1
	else
		return 0
	end
end

function FactionObject:PolarizeWithPerformance(faction_id, star_chances, performance, seed)
	local standing = self:GetFactionStanding(faction_id)
	local chance = star_chances[standing+1]
	if chance and BraidRandom(seed, 100) < MulDivRound(performance, chance, 100) then
		self:ChangeFactionStanding(faction_id, 1)
		return 1
	else
		return 0
	end
end

function FactionsHolder:ApplyPolarization()
	local seed, _ = AsyncRand(), 0
	dbg(faction_log("*ApplyPolarization:"))
	ForEachPreset("FactionDef", function(faction)
		if faction.is_sponsor and not faction.is_martian then return end
		local faction_id = faction.id
		local colonists_affected = {} -- each colonist will be polarized at most once per faction per iteration

		for i, cond_polarization in ipairs(faction.Polarizations) do
			local polarization_def = FactionPolarizationDefs[cond_polarization.Polarization]
			local condition = cond_polarization.Condition
			if not condition then
				polarization_def = RadicalizedFactionsPolarizationDefs[faction_id] or polarization_def
			end
			local affected_percent = polarization_def.MinAffectPercent
			if affected_percent ~= polarization_def.MaxAffectPercent then
				local faction_polarization = g_FactionsHolder.factions_approval[faction_id].polarization
				local min_threshold = polarization_def.MinAffectThreshold
				local max_threshold = polarization_def.MaxAffectThreshold
				faction_polarization = Clamp(faction_polarization, min_threshold, max_threshold)
				affected_percent = Lerp(
					polarization_def.MinAffectPercent, polarization_def.MaxAffectPercent, 
					faction_polarization - min_threshold, max_threshold - min_threshold)
			end
			
			local colonists -- colonists matching this particular condition
			if condition then
				for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
					if condition.eval(colonist) then
						colonists[#colonists+1] = colonist
					end
				end
			else
				colonists = UIColony.city_labels.labels.FactionObject
			end
			
			local num_affected = MulDivRound(affected_percent, #colonists, 100)
			local polarized = 0
			if num_affected > 0 then
				_, seed = BraidRandom(seed)
				local star_chances = polarization_def.StarChances
				if star_chances then
					for _, colonist in random_ipairs(colonists, seed) do
						if not colonists_affected[colonist] then
							colonists_affected[colonist] = true
							polarized = polarized + colonist:Polarize(faction_id, star_chances, seed + num_affected)
							num_affected = num_affected - 1
							if num_affected == 0 then break end
						end
					end
				end
				dbg(faction_log("  ", faction_id, "polarized", polarized, "/", MulDivRound(affected_percent, #colonists, 100)))
			end
		end
	end)
	ObjModified(self)
end

function FactionsHolder:ApplyStealing()
	if table.count(self.active_factions) < const.Factions.MaxActive then
		dbg(faction_log("Stealing skipped - not enough factions:", table.count(self.active_factions), "needed", const.Factions.MaxActive))
		return
	end
	if g_Legislature:IsSponsorFactions() then return end
	dbg(faction_log("*Stealing"))
	
	local most_supported, faction_supporters_count = g_FactionsHolder:GetColonyFactionsSupport()
	
	local seed, random = AsyncRand()
	local by_polarization = ForEachPreset("FactionDef", function(faction, group, by_polarization)
		by_polarization[#by_polarization+1] = { faction, g_FactionsHolder.factions_approval[faction.id].polarization }
	end, {})
	table.sortby_field_descending(by_polarization, 2)
	local stealing_def = FactionPolarizationDefs.Stealing
	for i in ipairs(by_polarization) do
		local faction = by_polarization[i][1]
		local faction_id = faction.id
		local polarization_def = faction:GetDefaultPolarizationDef()
		if self.active_factions[faction_id] and polarization_def and by_polarization[i][2] > polarization_def.MinAffectThreshold then
			-- choose victim
			for j in ripairs(by_polarization) do
				local loser = by_polarization[j]
				local loser_id = loser[1].id
				if 
					j > i and 
					(faction_supporters_count[loser_id] or 0) > (faction_supporters_count[faction_id] or 0) and
					self.active_factions[loser_id] and 
					loser[2] < by_polarization[i][2] 
				then
					-- found victim, steal
					local victim_count = 0
					for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
						if colonist.faction_supported == loser_id then
							victim_count = victim_count + 1
						end
					end
					local polarization_diff = by_polarization[i][2] - loser[2]
					local min_threshold = stealing_def.MinAffectThreshold
					local max_threshold = stealing_def.MaxAffectThreshold
					local affected_percent = Lerp(stealing_def.MinAffectPercent, stealing_def.MaxAffectPercent, polarization_diff - min_threshold, max_threshold - min_threshold)
					local num_affected = MulDivRound(affected_percent, victim_count, 100)
					local stolen = 0
					if num_affected > 0 then
						for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
							if colonist.faction_supported == loser_id then
								local standing = colonist:GetFactionStanding(loser_id)
								assert(standing > 0)
								if standing > 0 then
									random, seed = BraidRandom(seed, 100)
									if random < stealing_def.StarChances[standing] then
										stolen = stolen + 1
										colonist:ChangeFactionStanding(loser_id, -1)
										num_affected = num_affected - 1
										if num_affected == 0 then break end
									end
								end
							end
						end
					end
					if stolen > 0 then
						dbg(faction_log("  Stealing stars:", stolen, loser_id, "->", faction_id))
						local star_chances = polarization_def.StarChances or empty_table
						for _, colonist in random_ipairs(UIColony.city_labels.labels.FactionObject, seed) do
							if colonist.faction_supported ~= loser_id then
								colonist:Polarize(faction_id, star_chances, seed + stolen)
								stolen = stolen - 1
								if stolen == 0 then break end
							end
						end
					end
					break
				end
			end
		end
	end
end

function SavegameFixups.FactionsTension()
	g_FactionsHolder.factions_tension = {}
	g_FactionsHolder:ApplyTension()
end

function SavegameFixups.GlobalTension()
	g_FactionsHolder.global_tension = 0
	g_FactionsHolder:ApplyTension()
end

function FactionsHolder:EvalTension()
	if not ActiveLaws.Dictatorship then
		ForEachPreset("FactionDef", function(faction)
			faction:EvalTension()
		end)
	end
end

function SavegameFixups.TensionFromNonActiveFactions()
	for faction_id, tension in pairs(g_FactionsHolder.factions_tension) do
		if not g_FactionsHolder.active_factions[faction_id] then
			g_FactionsHolder.factions_tension[faction_id] = 0
		end
	end
end

function FactionsHolder:ApplyTension()
	if ActiveLaws.Dictatorship then return end
	
	local _, faction_support = self:GetColonyFactionsSupport()
	local total_count = 0
	for faction_id, count in pairs(faction_support) do
		if self.active_factions[faction_id] then
			total_count = total_count + count
		end
	end
	
	-- calculate global tension
	local global_tension = 0
	for faction_id, tension in pairs(self.factions_tension) do
		if self.active_factions[faction_id] then
			global_tension = global_tension + (faction_support[faction_id] or 0) * tension
			if IsKindOf(self.factions_disaster[faction_id], "FactionDisaster_GlobalTension") then
				global_tension = global_tension + FactionDisaster_GlobalTension.Value
			end
		end
	end
	
	local prev_global_tension = self.global_tension
	self.global_tension = total_count > 0 and MulDivRound(global_tension, g_Consts.GlobalTensionMultiplier, total_count * 100) or 0
	if DivAsFloats(prev_global_tension or 0, const.Scale.Stat) < 0.75 and DivAsFloats(self.global_tension or 0, const.Scale.Stat) >= 0.75 then
		PlayVoicedText(T(889796591446, --[[voice:aide]] "Political crisis imminent"))
	end

	-- global tension effect: political crisis
	if self.global_tension > g_Consts.GlobalTensionCrisisThreshold then
		local law_tension = {}
		local active_factions = self.active_factions
		for i, law in ipairs(ActiveLaws) do
			local policy = PolicyDefs[law.policy]
			if law.can_be_repealed and policy.can_be_repealed and not law.policy_default and not EnactedInactiveLaws[law.id] then
				local t = { law = law, tension = 0 }
				for _, like in ipairs(law.FactionLikes) do
					if self.active_factions[like.Faction] then
						t.tension = t.tension + like:Eval()
					end
				end
				law_tension[#law_tension+1] = t
			end
		end
	-- add political independence like/dislike?
	
		table.sortby_field(law_tension, "tension")
		Msg("FactionPoliticalCrisis")
		for i = 1,Min(3, #law_tension) do
			if law_tension[i].tension < 0 then
				dbg(faction_log("Crisis! annulling law ", law_tension[i].law.id))
				law_tension[i].law:Deactivate()
			end
		end
		ForEachPreset("FactionDef", function(faction, group, holder)
			holder.factions_tension[faction.id] = 0
		end, self)
		self.global_tension = 0
	end
end

function FactionsHolder:RecalcFactionsDisasters()
	self.factions_disaster = self.factions_disaster or {}
	dbg(faction_log("*Recalc Disasters"))
	
	local supporters = {}
	for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
		local faction_id = colonist.faction_supported
		if faction_id then
			supporters[faction_id] = supporters[faction_id] or {}
			supporters[faction_id][colonist] = true
		end
	end
	
	for faction_id, tension in pairs(self.factions_tension) do
		if self.active_factions[faction_id] then
			local faction = FactionDefs[faction_id]
			local disaster = self.factions_disaster[faction_id]
			
			if disaster then
				if tension < faction.DisasterThreshold or disaster:ShouldStop(faction_id, supporters) then
					Msg("FactionDisasterStop", faction_id, disaster)
					dbg(faction_log(" ", faction_id, "disaster stop"))
					self.factions_disaster[faction_id] = nil
				end
			else
				if tension > faction.DisasterThreshold then
					local class = g_Classes[faction.DisasterType]
					if class.CanStart(nil, faction_id, supporters) then
						local disaster = class:new{ faction_id = faction_id }
						self.factions_disaster[faction_id] = disaster
						dbg(faction_log(" ", faction_id, "disaster start"))
						ShowPopupNotification("FactionDisaster", { faction_name = faction.display_name, disaster_effect = disaster:GetDescription() })
						self.factions_tension_warnings[faction_id] = nil
						Msg("FactionDisasterStart", faction_id, disaster)
					end
				elseif tension > faction.DisasterThreshold * 3 / 4 then
					if not self.factions_tension_warnings[faction_id] then
						dbg(faction_log(" ", faction_id, "disaster warning"))
						local tlist
						for _, like_data in ipairs(g_FactionsHolder:GetFactionLikeData(faction_id)) do
							tlist = tlist or {}
							tlist[#tlist+1] = like_data.how_to or nil
						end
						if next(tlist) then
							ShowPopupNotification("FactionDisasterWarning", { faction_name = faction.display_name, faction_likes_howto_list = TList(tlist, "\n") })
						else
							ShowPopupNotification("FactionDisasterWarningNoHowTo", { faction_name = faction.display_name })
						end
						self.factions_tension_warnings[faction_id] = true
					end
				elseif tension < faction.DisasterThreshold / 2 then
					self.factions_tension_warnings[faction_id] = nil
				end
			end
		end
	end
end

function FactionsHolder:UpdateFactionsDisasters()
	dbg(faction_log("*Recalc Disasters"))
	for _, disaster in pairs(self.factions_disaster) do
		disaster:DailyUpdate()
	end
end

FactionApprovalLevels = {
	happy = { text = T(851267211058, "HAPPY"), },
	content = { text = T(104414944459, "CONTENT"), },
	not_content = { text = T(434143401185, "NOT CONTENT"), },
	unhappy = { text = T(477591154068, "UNHAPPY"), },
	breaking_point = { text = T(710789274014, "AT BREAKING POINT"), color = RGB(220, 123, 123), },
}

function FactionsHolder:GetFactionApprovalLevel(faction_id)
	local approval_data = self.factions_approval[faction_id]
	local approval = approval_data and approval_data.approval or 0
	
	if approval >= 500 then
		return "happy"
	elseif approval >= 0 and approval < 500 then
		return "content"
	elseif approval >= -500 and approval < 0 then
		return "not_content"
	else
		local tension = self.factions_tension[faction_id] or 0
		if approval < -500 and tension <= 500 then
			return "unhappy"
		elseif approval < -500 and tension > 500 then
			return "breaking_point"
		end
	end
	
	assert(not "unknown faction approval level")
end

function FactionsHolder:GetFactionApprovalText(faction_id)
	local level = FactionApprovalLevels[self:GetFactionApprovalLevel(faction_id)]
	return level.text, level.color
end

if FirstLoad then
	GlobalTensionTextCrisisTip = T(367113878244, "<em>During a political crisis, the most controversial laws will be revoked.</em>")
	GlobalTensionText = {
		["none"] = {
			["id"] = "none",
			["name"] = T(707061654610, "No political tension"),
			["short_description"] = T(731293862827, "The factions are content. There is no risk of a political crisis."),
			["description"] = Untranslated("<newline><newline>") .. GlobalTensionTextCrisisTip,
		},
		["mild"] = {
			["id"] = "mild",
			["name"] = T(584035521134, "Some political tension"),
			["short_description"] = T(165414710940, "There is a political tension in the factions that can escalate. There is no risk of a political crisis yet"),
			["description"] = T(925463312035, "Improve your standing with the factions to lower the tension.<newline><newline>") .. GlobalTensionTextCrisisTip,
		},
		["tense"] = {
			["id"] = "tense",
			["name"] = T(497828443910, "Tense political situation."),
			["short_description"] = T(259051509320, "The faction tension is increasing and a political crisis may occur in the future."),
			["description"] = T(925463312035, "Improve your standing with the factions to lower the tension.<newline><newline>") .. GlobalTensionTextCrisisTip,
		},
		["breaking_point"] = { 
			["id"] = "breaking_point",
			["name"] = T(710789274014, "AT BREAKING POINT"),
			["short_description"] = T(821492362329, "<color 220 123 123>High risk of political crisis.</color>"),
			["description"] = T(261479232597, "The faction tension is very high and a political crisis is imminent. Improve your standing with the factions to lower the tension.<newline><newline>") .. GlobalTensionTextCrisisTip,
		},
	}
	
	FactionListPopup = false
end

function FactionsHolder:GetGlobalTensionText()
	local global_tension = DivAsFloats(self.global_tension or 0, const.Scale.Stat)
	
	local texts
	if global_tension < 0.25 then
		texts = GlobalTensionText.none
	elseif global_tension < 0.5 then
		texts = GlobalTensionText.mild
	elseif global_tension < 0.75 then
		texts = GlobalTensionText.tense
	else
		texts = GlobalTensionText.breaking_point
	end
	
	return texts
end

function TFormat.faction_like_value(context, value, scale)
	local icon = ""
	if value > 0 then
		icon = "UI/CommonRemaster/f_positive.png"
	elseif value < 0 then
		icon = "UI/CommonRemaster/f_negative.png"
	end
	local res = ""
	for i = 1, Clamp(abs(value / (0.3 * const.Scale.Stat)), 1, 5) do
		res = res .. "<image " .. icon .. " " .. (scale or "") .. ">"
	end
	return Untranslated(res)
end

function FactionsHolder:GetFactionLikeData(faction_id)
	local factions_approval = self.factions_approval
	local like_data = factions_approval and factions_approval[faction_id] and factions_approval[faction_id].likes_data
	if not like_data then return end
	
	like_data = table.copy(like_data)
	table.sort(like_data, function(a, b)
		if a.how_to and not b.how_to then return true end
		if not a.how_to and b.how_to then return false end
		return a.value > b.value 
	end)
	local idx = table.findfirst(like_data, function(idx, entry) return not entry.how_to end)
	if idx and idx > 1 then
		table.insert(like_data, idx, { separator = true })
	end
	idx = table.findfirst(like_data, function(idx, entry)
		local prev_entry = like_data[idx - 1]
		return entry.value and entry.value < 0 and prev_entry and not prev_entry.separator and prev_entry.value and prev_entry.value > 0
	end)
	if idx and idx > 1 then
		table.insert(like_data, idx, { separator = true })
	end
	return table.copy(like_data)
end

function FactionsHolder:ApplyAssemblyChoice(choice_id, seed)
	seed = seed or AsyncRand()
	self.assembly_choice = choice_id
	self.assembly_choice_faction_weights = self:GetAssemblyChoiceFactionWeights(choice_id, g_CurrentMissionParams.idFoundingFaction, seed)
	self.assembly_choice_goal = table.rand(AssemblyChoiceDefs[choice_id].goals, BraidRandom(seed))
	
	self.active_factions = table.invert(table.map(self.assembly_choice_faction_weights, "faction_id"))
	for _, colonist in ipairs(UIColony.city_labels.labels.Colonist) do
		InitFactionStandings(colonist)
	end
	self.active_factions = {}
	self:RecalcActiveFactions()
	g_Legislature:ElectMembers()
	
	for _, law_id in ipairs(AssemblyChoiceDefs[choice_id].initial_laws) do
		local law = LawDefs[law_id]
		g_Legislature:PreparePolicy(law.policy)
		law:Activate()
	end
end

function FactionsHolder:AssemblyChoicePopup(seed)
	seed = seed or AsyncRand()
	local choices = ForEachPreset("AssemblyChoiceDef", function(preset, group, choices)
		local goals = {}
		for _, goal in ipairs(preset.goals) do
			if not goal.prerequisite or goal.prerequisite:eval() then
				goals[#goals+1] = goal
			end
		end
		if next(goals) then
			choices[#choices+1] = preset.id
		else
			print("AssemblyChoices: Unable to pick goal for choice - all prerequisites failed", preset.id)
		end
	end, {})
	assert(next(choices))
	
	table.shuffle(choices, seed)

	local defs = AssemblyChoiceDefs
	local choice = WaitPopupNotification("AssemblyChoice", {
		choice1 = defs[choices[1]].display_name,
		choice2 = choices[2] and defs[choices[2]].display_name or nil,
		choice3 = choices[3] and defs[choices[3]].display_name or nil,
		choice4 = choices[4] and defs[choices[4]].display_name or nil,
	})
	
	local choice_id = choices[choice]
	self:ApplyAssemblyChoice(choice_id, seed)
	
	local texts = {}
	for _, law in ipairs(defs[choice_id].initial_laws) do
		law = type(law) == "string" and LawDefs[law] or law
		local policy = PolicyDefs[law.policy]
		if IsSingleLawPolicy(policy) then
			table.insert(texts, T{139784041740, "<icon> <law_name>", 	law_name = law.display_name,
			icon = Untranslated("<imagescale 300><imagecrop " .. string.gsub(policy.icon, "_1%.png$", "_3.png") .. " 40 72 120 110>")
			})
		else
			table.insert(texts, T{658897993196, "<icon> <policy_name> - <law_name> ", law_name = law.display_name, 
				policy_name = policy.display_name,
				icon = Untranslated("<imagescale 300><imagecrop " .. string.gsub(policy.icon, "_1%.png$", "_3.png") .. " 40 72 120 110>")
			})
		end
	end
	
	WaitPopupNotification("AssemblyFinalRecap", {
		starting_laws = TList(texts, "<newline>"),
		assembly_members = g_Legislature:GetMembersText()
	})
end
	
DefineConstInt("Factions", "ColonyGoalFactionFirstPickWeight", 80)
DefineConstInt("Factions", "ColonyGoalFactionSecondPickWeight", 40)
DefineConstInt("Factions", "ColonyGoalFactionFoundingFactionWeight", 60)
DefineConstInt("Factions", "ColonyGoalFactionAssemblyOfPlanetsWeight", 60)

function FactionsHolder:GetAssemblyChoiceFactionWeights(assembly_choice_id, founding_faction_id, seed)
	local faction_weights = {}
	local def = AssemblyChoiceDefs[assembly_choice_id]
	
	local first = table.copy(def.first_picks)
	table.shuffle_first(first, def.first_picks_count, seed)
	local picked_first = {}
	for i=1,def.first_picks_count do
		faction_weights[#faction_weights+1] = { faction_id = first[i], weight = const.Factions.ColonyGoalFactionFirstPickWeight }
		picked_first[first[i]] = true
	end
	
	local second = table.copy(def.second_picks)
	table.shuffle(second, seed)
	local taken = 0
	for i=1,#second do
		local faction_id = second[i]
		if not picked_first[faction_id] then
			if faction_id ~= "none" then
				faction_weights[#faction_weights+1] = { faction_id = faction_id, weight = const.Factions.ColonyGoalFactionSecondPickWeight }
			end
			taken = taken + 1
			if taken == def.second_picks_count then break end
		end
	end
	
	founding_faction_id = founding_faction_id or g_CurrentMissionParams.idFoundingFaction
	local founding_faction_idx = table.find(faction_weights, "faction_id", founding_faction_id)
	if founding_faction_idx then
		faction_weights[founding_faction_idx].weight = Max(faction_weights[founding_faction_idx].weight, const.Factions.ColonyGoalFactionFoundingFactionWeight)
	else
		if #faction_weights >= 4 then
			--table.shuffle(faction_weights, seed)
			table.sortby_field_descending(faction_weights, "weight")
			faction_weights[#faction_weights] = nil
		end
		faction_weights[#faction_weights+1] = { faction_id = founding_faction_id, weight = const.Factions.ColonyGoalFactionFoundingFactionWeight }
	end
	
	if IsDlcAvailable("thomas") then
		local aop_faction_id = "AssemblyOfPlanets"
		if founding_faction_id ~= aop_faction_id then
			local ai_sponsors = table.keys2(RivalAIs)
			table.insert_unique(ai_sponsors, g_CurrentMissionParams.idMissionSponsor)
			local ai_factions = table.map(ai_sponsors, function(sponsor) return MissionSponsors[sponsor] and MissionSponsors[sponsor].faction end)
			if table.find(ai_factions, aop_faction_id) then
				-- same procedure as with founding faction - add or replace; but don't replace the founding faction itself
				local aop_idx = table.find(faction_weights, "faction_id", aop_faction_id)
				if aop_idx then
					faction_weights[aop_idx].weight = Max(faction_weights[aop_idx].weight, const.Factions.ColonyGoalFactionAssemblyOfPlanetsWeight)
				else
					if #faction_weights >= 4 then
						table.sortby_field_descending(faction_weights, "weight")
						local kill_index = #faction_weights
						if faction_weights[kill_index].faction_id == founding_faction_id then
							assert(#faction_weights > 1)
							kill_index = kill_index - 1
						end
						if kill_index > 1 then
							table.remove(faction_weights, kill_index)
						end
					end
					faction_weights[#faction_weights+1] = { faction_id = aop_faction_id, weight = const.Factions.ColonyGoalFactionAssemblyOfPlanetsWeight }
				end
			end
		end
	end
	
	dbg(faction_log("*AssemblyChoice:", assembly_choice_id))
	for _, fw in ipairs(faction_weights) do
		dbg(faction_log(fw.faction_id, fw.weight))
	end
	
	return faction_weights
end

function TFormat.SolsAmount(ctx, amount, caps)
	if amount == 1 then
		return caps and T(766626832009, "1 SOL") or T(4111, "1 Sol")
	end
	
	return caps and T{286999932814, "<u(amount)> Sols", amount = amount} or T{532079537688, "<u(amount)> Sols", amount = amount}
end

if FirstLoad then
	FactionLogFactionTags = {}
end

function OnMsg.DataLoaded()
	FactionLogFactionTags = ForEachPreset("FactionDef", function(faction, group, ret)
		ret[faction.id] = "[" .. _InternalTranslate(faction.short_name) .. "]"
	end, {})
end

function faction_log(...)
	local p = pstr("", 1024)
	local params = {...}
	for i=1,#params-1 do
		local param = params[i]
		p:append(FactionLogFactionTags[param] or param, " ")
	end
	local param = params[#params]
	p:append(FactionLogFactionTags[param] or param)
	
	if g_FactionsHolder then
		g_FactionsHolder:Log("%s", p)
--		print(p)
	else
		print(p)
	end
end

function OnMsg.ColonistAddTrait(colonist, trait_id)
	if trait_id == "Renegade" and ActiveLaws.Dictatorship then
		local renegades = CountColonistsWithTrait(trait_id)
		local total_colonists = #UIColony:GetCityLabels("Colonist")
		if MulDivRound(renegades, 100, total_colonists) > 10 then
			g_Legislature:RevokeLaw("Dictatorship")
		end
	end
end

-- needed when starting a game via e.g. Alt-1
function OnMsg.CityStart()	
	if g_CurrentMissionParams.idFoundingFaction == "random" then
		g_CurrentMissionParams.idFoundingFaction = "IMM"
	end
end

function SavegameFixups.VotingTourists()
	for _, tourist in ipairs(table.ifilter(UIColony.city_labels.labels.FactionObject, function(_, colonist) return colonist.traits.Tourist end)) do
		tourist.city:RemoveFromLabel("FactionObject", tourist)
		if tourist.dome then
			tourist.dome:RemoveFromLabel("FactionObject", tourist)
		end
	end
end

function SavegameFixups.VotingTourists2()
	for _, tourist in ipairs(table.ifilter(UIColony.city_labels.labels.Colonist, function(_, colonist) return colonist.traits.Tourist end)) do
		tourist.faction_standings = nil
		tourist.faction_supported = nil
	end
end

GameVar("g_EmptyLabelContainer", function() return LabelContainer:new{} end)

CommonScriptValues[#CommonScriptValues+1] = { text = "Colony Labels", category = "Variables", value = "UIColony.city_labels", ReturnTypes = "LabelContainer" }
CommonScriptValues[#CommonScriptValues+1] = { text = "Surface Labels", category = "Variables", value = "(MainMap and MainMap.City or g_EmptyLabelContainer)", ReturnTypes = "LabelContainer" }
CommonScriptValues[#CommonScriptValues+1] = { text = "Underground Labels", category = "Variables", value = "(UndergroundMap and UndergroundMap.City or g_EmptyLabelContainer)", ReturnTypes = "LabelContainer" }

function SavegameFixups.ArrivingVotingTourists()
	for _, rocket in ipairs(MainMap:MapGet("detached", "RocketBase")) do
		for _, item in ipairs(rocket.cargo) do
			if item.class == "Passengers" then
				for _, passenger in ipairs(item.applicants_data) do
					if passenger.traits.Tourist then
						passenger.faction_standings = nil
						passenger.faction_supported = nil
					end
				end
			end
		end
	end
end

function SavegameFixups.FactionsTensionWarnings()
	g_FactionsHolder.factions_tension_warnings = {}
end

function FactionsHolder:RecalcAllFactionSupport(seed)
	seed = seed or AsyncRand()
	for _, colonist in ipairs(UIColony.city_labels.labels.FactionObject) do
		colonist:RecalcFactionSupport(seed)
	end
end

function SavegameFixups.RecalcFactionBonusForActiveFactions()
	g_FactionsHolder:RecalcAllFactionSupport()
end
