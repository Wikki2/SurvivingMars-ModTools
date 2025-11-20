local stat_scale = const.Scale.Stat
local max_stat = const.Scale.Stat * 100
local cutoff_time =  3
local wait_dome_turned_off = const.ColonistMaxWaitInDomeTurnedOff
local IsValid = IsValid
local IsKindOf = IsKindOf


DefineClass.Colonist =
{
	__parents = { "Unit", "CityObject", "PinnableObject", "Shapeshifter", "InfopanelObj", "InteractionController", "CycleMember", "FactionObject", "ComponentCustomData", },
	SelectionClass = "Colonist",
	display_name_pl = T(12089, "Colonists"),
	entity = "Male",
	move_speed = 1000, --around 4 meters per sec
	properties = {
		-- for display in the editor's Hedgehog Selection Editor
		{ id = "name",        default = "", editor = "text" }, 
		{ id = "progenitor_name",        default = "", editor = "text", no_edit = true }, 
		{ id = "serial",  default = 0, editor = "number", no_edit = true }, 
		{ id = "performance", default = 100, name = T(4283, "Worker performance"), modifiable = true, editor = "number" , no_edit = true},
		{ id = "death_age",   default = 60,  name = T(4284, "Age of death"), modifiable = true, editor = "number" , no_edit = true},

		{ id = "base_morale",            default = 0,   name = T(4285, "Base Morale boost"), modifiable = true, editor = "number" , no_edit = true, scale = "Stat"},
		{ id = "birth_comfort_modifier", default = 0, scale = "Stat", name = T(4286, "Birth Comfort modifier"), modifiable = true, editor = "number" , no_edit = true},
		{ id = "preferred_workplace_performance_bonus", default = 0, name = T(4287, "Preferred Worker performance bonus"), modifiable = true, editor = "number" , no_edit = true},
		{ id = "DailyHealthRecover", name = T(4288, "Colonist daily Health recovery"), editor = "number", default = 5000, modifiable = true, scale = "Stat" },
		{ id = "DailySanityRecover", name = T(4289, "Colonist daily Sanity recovery"), editor = "number", default = 5000, modifiable = true, scale = "Stat" },
	},
	max_name_len = 27,
	dome = false,
	city = false,
	display_name = T(4290, "Colonist"),-- class's display name uinit name is in 'name'
	pfclass = 3,
	radius = 30*guic,
	collision_radius = 30*guic,
	follow_camera_vertical_offset = 21 * guim,

	sols    = false,
	gender  = false,    -- gender_id
	entity_gender  = false,-- biological gender
	race = false,
	specialist = false,
	birthplace = false,
	age = false,
	age_trait = false,

	traits = false,
	status_effects = false,
	status_effect_sign = false,
	status_effect_sign_visible = true,
	playground_visit = false,
	training_points = false,

	dying = false,
	dying_reason = false,
	dreaming = false,
	leaving = false,
	last_workplace = false,
	last_residence = false,
	force_suicide = false, 

	infopanel_icon = "UI/Infopanel/colonist.tga",
	ip_specialization_icon = false,
	
	-- pin section
	pin_rollover = T(7780, "<PinDescription>"),
	pin_progress_value = "",
	pin_progress_max = "",
	pin_on_start = false,
	pin_icon = false,
	pin_specialization_icon = false,

	workplace = false,
	workplace_shift = false,
	residence = false,
	reserved_residence = false,
	assigned_to_service = false,
	arriving = false,
	outside_start = false,-- outside dome or rover start time
	inner_entity = false,
	food_seeking  = false,

	avoid_workplace = false, -- last workplace , avoid when choose new workplace and reset when new workplace is set
	avoid_workplace_start = false,
	fulfill_workshift_boost = false,-- workshop boost is get if the last time when the unit was in work the workplace is working

	work_spot_task = "Workdrone",
	direction_arrow_scale = 50,

	transport_task = false,
	emigration_dome = false,
	
	user_forced_dome = false,
	user_forced_residence = false,
	user_forced_workplace = false, 
	start_player_controllable = false,
	interaction_mode = false,
	
	stat_health = max_stat/2,
	stat_sanity = max_stat/2,
	stat_comfort = max_stat/2,
	stat_morale = 0, -- value is not clamped between 0 and stat_scale
	stat_satisfaction = 0,
	log_health = false,
	log_sanity = false,
	log_comfort = false,
	log_satisfaction = false,
	last_meal = 0,
	last_rest = 0,
	intercept_params = false,
	
	refugee_life_remaining = false,

	daily_interest = "",
	daily_interest_fail = 0, -- 0 - not tried, 1 - not found, 2 - closed, 3 - full, 4 - CanService failed
	encyclopedia_id = "Colonist",
	ip_template = "ipColonist",
	
	SetDust = empty_func,
	dome_enter_fails = 0,
	failed_domes = false,
	
	use_passages = true,
	next_heavy_update = 0,
	
	assigned_to_service_with_amount = false,
	expedition_rocket = false,
	
	---- picard
	transport_ticket = false,
	leave_early_for_work = false,
	station_to_avoid = false,
	work_route = false,
	
	earthsick_cooldown = false,
	let_them_work_counter = 0,
}

GameVar("g_TotalColonistComfort", 0)

ColonistStatList = { "Health", "Sanity", "Comfort", "Morale", "Satisfaction" }
ColonistStat = 
{
	Health = {value = "Health", text = T(4291, "Health"), log = "log_health",
		description = T(4292, "Represents physical injury, illness and exhaustion. Lowered by working on a heavy workload, having no functional home, shock when deprived from vital resources or when the Colonist is injured. Colonists can be healed in Medical Buildings in a powered Dome, but only if they are provided with Food, Water and Oxygen. Colonists can't work at low health unless they’re Fit."), 
		icon = "UI/IconsRemaster/Sections/health.tga"},
	Sanity = {value = "Sanity", text = T(4293, "Sanity"), log = "log_sanity",
		description = T(4294, "Represents mental condition. Lowered by working on a heavy workload, in outside buildings and during dark hours, witnessing the death of a Colonist living in the same Residence or various Martian disasters. Recovered when resting at home and by visiting certain Service Buildings."), 
		icon = "UI/IconsRemaster/Sections/stress.tga"},
	Comfort = {value = "Comfort", text = T(4295, "Comfort"), log = "log_comfort",
		description = T(4296, "Residences and visited buildings improve Comfort up to their Service Comfort value, but Colonists will try to visit only buildings that correspond to their interests. Colonists are more inclined to have children at higher Comfort. Earthborn Colonists whose Comfort is depleted will quit their job and leave the Colony at first opportunity."), 
		icon = "UI/IconsRemaster/Sections/comfort.tga"},
	Morale = {value = "Morale", text = T(4297, "Morale"),
		description = T(4298, "Represents overall happiness, optimism and loyalty. All other stats affect Morale. Influences the Colonist’s job performance. Colonists with low Morale may become Renegades."),  
		icon = "UI/IconsRemaster/Sections/morale.tga"},
	Satisfaction = {value = "Satisfaction", text = T(12760, "Satisfaction"), log = "log_satisfaction",
		description = T(12761, "Represents customer satisfaction and how much the Tourist enjoys their holiday, which determines the rewards when they go home. High Health, Sanity, Comfort and Morale improve Satisfaction. Certain residential and visited buildings also improve Satisfaction."),
		icon = "UI/IconsRemaster/Sections/satisfaction.tga"},
}

function StatCombo()
	return function()
		return {
			ColonistStat.Health,
			ColonistStat.Sanity,
			ColonistStat.Comfort,
			ColonistStat.Morale,
			ColonistStat.Satisfaction,
		}
	end
end

for name, data in sorted_pairs(const.ColonistAgeGroups) do
	table.insert(Colonist.properties,{category = "Trait", id = "MinAge_"..name, name = T{4299, "Min age <display_name>", data}, default = data.min, editor = "number", help = T{4300, "Min age for <name>", data}, modifiable = true })
end

function Colonist:Init()
	self.city = self.city or self.dome and self.dome.city or UICity
	self.sols = 0
	self.log_health = {}
	self.log_sanity = {}
	self.log_comfort = {}
	self.log_satisfaction = {}
	self.status_effects = {}
	self:SetBase("base_morale", 50*stat_scale + g_Consts.MoraleInitRange/2 - self:Random(g_Consts.MoraleInitRange))
	self:ChangeSanity(50*stat_scale)
	self:ChangeHealth(50*stat_scale)

	self.workplace_shift = 1

	self.fx_actor_class = self.gender == "Male" and "ColonistMale" or "ColonistFemale"

	self:AddTrait(self.specialist, "init")
	self:SetState("idle")
	self:SetMoveSpeed(self.move_speed)
	self:SetMoveAnim("moveWalk")
	self:SetWaitAnim("idle")
end

function Colonist:GameInit()
	-- set traits
	self:ApplyTraits(self.traits, "init")
	-- set dome
	local d = self.dome
	self.dome = false --force the setter
	self:SetDome(d)
	self:UpdateOutside()
	
	-- after apply age changes from traits (e.g Clone)
	self:SetBase("death_age", self.MinAge_Senior + 5 + self:Random(10) + self:Random(5) + self:Random(5))
	g_TotalColonistComfort = g_TotalColonistComfort + self:GetComfort()
	if not self.arriving then
		self:OnArrival()
	end	
	
	self:AddToLabels()
	
	if HintsEnabled then
		local num_colonists = #self.city.labels.Colonist
		if num_colonists >= 10 then
			HintTrigger("HintSuggestResearchLab")
		end
		if num_colonists >= 15 then
			HintTrigger("HintSuggestHydroponicFarm")
		end
	end

	-- pick new interest for the day
	self.daily_interest = PickInterest(self) or ""
	self.daily_interest_fail = 0	
end

function Colonist:Done(done_map)
	g_TotalColonistComfort = g_TotalColonistComfort - self:GetComfort()
	if done_map then return end
	self:RemoveFromLabels()
	self:SetDome(false)

	if self.traits then
		for trait_id,_ in pairs(self.traits) do
			local trait = TraitPresets[trait_id]
			if trait then trait:UnApply(self) end
		end
	end

	self.city:RemoveFromLabel("DeadColonist", self)
	self:ClearTransportRequest()
end

function Colonist:Random(...)
	return CityObject.Random(self, ...)
end

function Colonist:RemoveFromLabels(ignore_dome)
	local city = self.city
	city:RemoveFromLabel(self.gender == "OtherGender" and "ColonistOther" or self.gender == "Male" and "ColonistMale" or "ColonistFemale",self)
	city:RemoveFromLabel("Colonist", self)
	city:RemoveFromLabel("FactionObject", self)
	city:RemoveFromLabel(self.specialist, self)
	city:RemoveFromLabel("Homeless", self)
	city:RemoveFromLabel("Unemployed", self)
	city:RemoveFromLabel("Employed", self)
	
	self:Affect("StatusEffect_Homeless", false)
	self:Affect("StatusEffect_Unemployed", false)
	
	local dome = self.dome
	if not ignore_dome and IsValid(dome) then
		dome:RemoveFromLabel("Colonist", self)
		dome:RemoveFromLabel("FactionObject", self)
		dome:RemoveFromLabel("Homeless", self)
		dome:RemoveFromLabel("Unemployed", self)
		dome:RemoveFromLabel("Employed", self)
		for trait_id, _ in pairs(self.traits) do
			dome:RemoveFromLabel(trait_id, self)
		end
	end
end

function Colonist:AddToLabels()
	self.city:AddToLabel("Colonist", self)
	if self:CanVote() then
		self.city:AddToLabel("FactionObject", self)
	end
	self.city:AddToLabel(self.gender == "OtherGender" and "ColonistOther" or self.gender == "Male" and "ColonistMale" or "ColonistFemale", self)
	self.city:AddToLabel(self.specialist, self)
	self:UpdateHomelessLabels()
	self:UpdateEmploymentLabels()
end

function Colonist:OnTransferToMap(new_map, new_pos)
	local dome = self.dome
	if dome and dome:GetMapSlot() ~= new_map.slot then
		self:SetDome(false)
	end
	self:UnassignFromService()
	self:RemoveFromLabels(true)	-- don't leave it in old city, e.g. Homeless
end

function Colonist:SetDome(dome)
	if dome and dome:GetMapSlot() ~= self:GetMapSlot() then
		local found
		for _, elevator in ipairs(self.city.labels.Elevator) do
			if elevator.working and elevator.other and elevator.other:GetMapSlot() == dome:GetMapSlot() then
				found = true
				break
			end
		end
		if not found then -- do not allow changing domes to unreachable maps
			dome = false
		end
	end
	
	dome = dome or false
	local prev_dome = self.dome
	self.dome = dome
	if prev_dome == dome then return end
	local can_vote = self:CanVote()
	if IsValid(prev_dome) then
		prev_dome:RemoveFromLabel("Colonist", self)
		prev_dome:RemoveFromLabel("Homeless", self)
		prev_dome:RemoveFromLabel("Unemployed", self)
		prev_dome:RemoveFromLabel("Employed", self)
		prev_dome:RemoveFromLabel("DeadColonist", self)
		if can_vote then
			prev_dome:RemoveFromLabel("FactionObject", self)
		end
		for trait_id, _ in pairs(self.traits) do
			prev_dome:RemoveFromLabel(trait_id, self)
			local trait = TraitPresets[trait_id]
			if trait and trait.modify_target == "dome colonists" then
				trait:RemoveDomeColonistsModifier(self, trait.modify_trait)
			end
		end
		self:SetWorkplace(false)
		self:SetResidence(false)
		Msg("ColonistLeavesDome", self,prev_dome)
	end

	if IsValid(dome) then
		dome:AddToLabel("Colonist", self)
		for trait_id, _ in pairs(self.traits) do
			dome:AddToLabel(trait_id, self)
			local trait = TraitPresets[trait_id]
			if trait and trait.modify_target == "dome colonists" then
				trait:AddDomeColonistsModifier(self, trait.modify_trait)
			end
		end
		self:UpdateWorkplace()
		self:UpdateResidence()
		self:UpdateEmploymentLabels()
		self:UpdateHomelessLabels()
		if can_vote then
			dome:AddToLabel("FactionObject", self)
		end
		Msg("ColonistJoinsDome", self, dome)
	end
	
	self:UpdateMorale()
end

function Colonist:ApplyTraits(traits, init)
	if traits then
		for trait_id , _ in pairs(traits) do
			self:AddTrait(trait_id, init)
		end
	end
end

function Colonist:AddTrait(trait_id, init)
	if not IsTraitAvailable(trait_id) then
		return -- try to add locked trait
	end
	g_HiddenTraits[trait_id] = nil
	local has_trait = self.traits[trait_id]
	self.traits[trait_id]= true
	if IsValid(self.dome) then
		self.dome:AddToLabel(trait_id,self)
	end
	if trait_id=="Martianborn" then
		self.city:AddToLabel(trait_id,self) 
	end
	local trait = TraitPresets[trait_id]
	-- apply new traits and that from generation table on unit init
	if trait and (not has_trait or init) then 
		trait:Apply(self, init) 
		Notify(self, "UpdateMorale")
		
		if self.traits.Tourist and not init then
			if trait.group == "Positive" then
				self:ChangeSatisfaction(g_Consts.SatisfactionGainPerk, "gain perk")
			elseif trait.group == "Negative" then
				self:ChangeSatisfaction(-g_Consts.SatisfactionGainFlaw, "gain flaw")
			end
		end
	end	
	Msg("ColonistAddTrait", self, trait_id, init)
end

function Colonist:RemoveTrait(trait_id)	
	if not trait_id then return end
	assert(not not self.traits[trait_id], "Trait is already removed:" .. trait_id)
	self.traits[trait_id] = nil
	if IsValid(self.dome) then
		self.dome:RemoveFromLabel(trait_id, self)
	end
	if trait_id=="Martianborn" then
		self.city:RemoveFromLabel(trait_id,self) 
	end
	local trait = TraitPresets[trait_id]
	if trait then 
		trait:UnApply(self) 
		Notify(self, "UpdateMorale")
		
		if self.traits.Tourist then
			if trait.group == "Negative" then
				self:ChangeSatisfaction(g_Consts.SatisfactionLoseFlaw, "lose flaw")
			end
		end
	end
	Msg("ColonistRemoveTrait", self, trait_id)
end

function Colonist:RemoveIncompatibleTraitsWith(new_trait)
	local traits = self.traits
	local to_remove = false
	for trait_id,_ in pairs(traits) do
		local trait = TraitPresets[trait_id]
		if trait and trait.incompatible[new_trait] then
			to_remove = to_remove or {}
			to_remove[#to_remove + 1] = trait_id
		end
	end	
	for _, trait_id in pairs(to_remove) do
		self:RemoveTrait(trait_id)
	end
end

function Colonist:RemoveAllTraits(additional_autotraits_to_remove)
	local traits = self.traits
	local to_remove = false
	for trait_id,_ in pairs(traits) do
		local trait = TraitPresets[trait_id]
		if trait and (trait.auto or additional_autotraits_to_remove and additional_autotraits_to_remove[trait_id])then
			to_remove = to_remove or {}
			to_remove[#to_remove + 1] = trait_id
		end
	end	
	for _, trait_id in pairs(to_remove) do
		self:RemoveTrait(trait_id)
	end
end

function OnMsg.GatherAllLabels(labels)
	labels.ColonistMale = true
	labels.ColonistFemale = true
	labels.ColonistOther = true
	labels.none = true
	labels.scientist = true
	labels.engineer = true
	labels.security = true
	labels.geologist = true
	labels.medic = true
	labels.botanist = true
end

-- value is per hour, format per update_time that is < 1 hour
local function FormatValueWithUpdateTime(value, updatetime)
	return value * updatetime / const.HourDuration
end

if FirstLoad then
	TraitsWithDailyUpdates = {}
end

function OnMsg.DataLoaded()
	TraitsWithDailyUpdates = {}
	ForEachPreset(TraitPreset, function(trait, group_list)
		if trait.daily_update_func then
			TraitsWithDailyUpdates[1+#TraitsWithDailyUpdates] = trait.id
		end
	end)
end

function Colonist:DailyUpdate()
	self.sols = self.sols + 1
	self.age  = (self.age or 0) + 1

	local traits = self.traits
	if traits.Clone then
		self.age = self.age + 1
	end
	
	local let_them_work_ticked
	
	if traits.Senior and self.workplace then
		local law = ActiveLaws.Policy_Seniors_PutThemToWork
		if law then
			local limit = law:GetParameterValue("death_age_change")
			if self.let_them_work_counter < limit then
				self.let_them_work_counter = self.let_them_work_counter + 1
				self.death_age = self.death_age - 1
				let_them_work_ticked = true
			end
		end
	end

	if not traits.Android then
		local death_age = self.death_age
		if self.age >= death_age then
			self:SetCommand("Die", self.let_them_work_counter > 0 and "put them to work" or "Old age")
			return
		end
	end
	
	if self.leaving then
		return
	end

	local di_traits = TraitPresets
	for _, trait_id in ipairs(TraitsWithDailyUpdates) do
		if traits[trait_id] then
			local trait = di_traits[trait_id]
			trait.daily_update_func(self, trait)
		end
	end

	local time = UIColony.day - cutoff_time
	self:LogStatClear(self.log_health, time)
	self:LogStatClear(self.log_sanity, time)
	self:LogStatClear(self.log_comfort, time)
	self:LogStatClear(self.log_satisfaction, time)
	
	-- penalty if tourist is overstaying his visit
	if self.traits.Tourist and self.sols == g_Consts.TouristSolsOnMarsMax then
		self:ChangeSatisfaction(-g_Consts.SatisfactionOverstay, "overstay")
		RequestNewObjsNotif(g_OverstayingTourists, self, self:GetMap(), true)
		if HintsEnabled then
			HintTrigger("HintOverstayingTourists")
		end
	end
	
	-- penalty for residing underground
	if ObjectIsInEnvironment(self, "Underground") and not self.traits.Android then
		local reason = g_Consts.LackOfLight > 0 and "lack of light" or "at home underground"
		self:ChangeSanity(-g_Consts.LackOfLight, reason)
	end
	
	-- penalty if yesterday's interest was not visited
	local interest = self.daily_interest
	local fail = self.daily_interest_fail
	if interest ~= "" and fail > 0 then
		local penalty = g_Consts.VisitFailPenalty
		if ServiceFailure.Full == fail then
			 penalty = g_Consts.VisitFullFailPenalty
		end
		self:ChangeComfort(-penalty, GetInterestFailMessage(interest, fail))
		
		if interest == "needMedical" and self.traits.Hypochondriac then
			local trait = TraitPresets.Hypochondriac
			self:ChangeSanity(-trait.param*const.Scale.Stat, trait.id)
		end
	end
	
	-- laws
	local culture_law
	for _, law in ipairs(ActiveLaws) do
		if law.policy == "Culture" then
			culture_law = law
			break
		end
	end
	if culture_law then
		local factions = culture_law:GetParameterValue("factions")
		if factions and self.faction_supported and table.find_value(factions, self.faction_supported) then
			local comfort_boost = culture_law:GetParameterValue("comfort_boost")
			self:ChangeComfort(comfort_boost, "culture fit")
			local result = self:Polarize(self.faction_supported, FactionPolarizationDefs.Culture.StarChances, self:Random())
			if result > 0 then
				dbg(faction_log("Culture polarization", self.faction_supported, self.faction_standings[self.faction_supported]))
			end
		end
	end
		
	-- pick new interest for the day
	self.daily_interest = PickInterest(self)
	self.daily_interest_fail = 0
	
	local law = ActiveLaws.Policy_SocialNet_Benefits
	if law then
		if self.stat_morale <= law:GetParameterValue("morale_threshold") then
			self:ChangeComfort(law:GetParameterValue("comfort_boost"), "socialnet benefits law")
		end
	end	
	if self.refugee_life_remaining then
		self.refugee_life_remaining = self.refugee_life_remaining - 1
		if self.refugee_life_remaining <= 0 then
			self:RemoveTrait("Refugee")
			if not ActiveLaws.Policy_Renegades_Crackdown and self:Random(100) < TraitPresets.Refugee.param then
				self:AddTrait("Renegade")
			end
			self.refugee_life_remaining = nil
		end
	end
	
	local law = ActiveLaws.Policy_Comfort_Research
	if law and self.stat_comfort > g_Consts.HighStatLevel then
		UIColony:AddResearchPoints(law:GetParameterValue("research_points"))
	end
end

function Colonist:CheatMakeRenegade()
	self:AddTrait("Renegade")
end

function Colonist:GetPerformanceReasons()
	local texts = {}
	-- from morale, modify baze value
	local low = g_Consts.LowStatLevel
	local high = g_Consts.HighStatLevel
	local morale = self.stat_morale
	local color = function (val) return val>0 and TLookupTag("<green>") or  TLookupTag("<red>") end
	local close_color = function (val) return val>0 and TLookupTag("</green>") or  TLookupTag("</red>") end
	local sign = function (val) return val>0 and Untranslated("+") or "" end
	local amount = 100*Clamp(morale, 0, max_stat)/max_stat - 50
	local sn = sign(amount)
	
	texts[#texts + 1] =  T{6936, "<clr><reason><close_clr>",close_clr = close_color(amount),clr = color(amount), reason = T{ColonistPerformanceReasons["Morale"], amount = sn..Untranslated(amount) }}
	if self.traits.Enthusiast and morale >= high then
		amount = TraitPresets.Enthusiast.param
		sn = sign(amount)
		texts[#texts+1] = T{6936, "<clr><reason><close_clr>",close_clr = close_color(amount),clr = color(amount), reason = T{ColonistPerformanceReasons["Enthusiast"], amount = sn..Untranslated(amount)}}
	elseif self.traits.Melancholic and morale <  low then
		amount = - TraitPresets.Melancholic.param
		sn = sign(amount)
		texts[#texts+1] =  T{6936, "<clr><reason><close_clr>",close_clr = close_color(amount), clr = color(amount), reason = T{ColonistPerformanceReasons["Melancholic"],  amount =  sn..Untranslated(amount)}}
	end
	if 	           morale >= high
		and self.stat_health >= high
		and self.stat_sanity >= high
		and self.stat_comfort>= high
		and g_VocationOrientedSociety
	then
		amount = TechDef["Vocation-Oriented Society"].param1
		sn = sign(amount)
		texts[#texts+1] = T{6936, "<clr><reason><close_clr>",close_clr = close_color(amount), clr = color(amount), reason = T{ColonistPerformanceReasons["VocationOrientedSociety"],amount = sn..Untranslated(amount)}}
	end

	--	traits
	local trait_defs = TraitPresets
	for trait_id in pairs(self.traits)do
		local trait_def = trait_defs[trait_id]
		if 	 trait_def 
			and trait_def.modify_target=="self"
			and trait_def.modify_property=="performance" 
		then
			amount = trait_def.modify_amount
			sn = sign(amount)
			texts[#texts+1] = T{6936, "<clr><reason><close_clr>",close_clr = close_color(amount), clr = color(amount), reason = T{ColonistPerformanceReasons[trait_id],amount = sn..Untranslated(amount)}}
		end
	end
	
	-- property modifiers
	table.iappend(texts, self:GetPropertyModifierTexts("performance"))
	return table.concat(texts, '\n')
end

function Colonist:GetTraitsWarnings()
	-- Idiot trait warning	
	if self.traits.Idiot then
		return  "<newline><newline>"..T(8039, "Trait: Idiot (can cause a malfunction)")
	end
	return ""
end

function Colonist:GetUIWarning()
	local status_effect = GetTopPriorityStatusEffect(self)
	local warning = status_effect and GetColonistStatusEffectWarning(status_effect)
	if warning then
		return T{warning, self}
	end	
	local detrimental_traits = GetDetrimentalTraits()
	for _, trait in ipairs(detrimental_traits) do
		if self.traits[trait] then
			return T{ColonistTraitsWarnings[trait], self}
		end
	end
end

function Colonist:ClearDetrimentalStatusEffects()
	self:Affect("StatusEffect_Starving", false)
	self:Affect("StatusEffect_Suffocating", false)
	self:Affect("StatusEffect_Suffocating_Outside", false)
	self:Affect("StatusEffect_Dehydrated", false)
	self:Affect("StatusEffect_Dehydrated_Outside", false)
end

function GetDetrimentalStatusColonists(city, return_first)
	local objs = {}
	local detrimental_status_effects = GetDetrimentalStatusEffects()
	local detrimental_traits = GetDetrimentalTraits()
	local array = city.labels.Colonist or empty_table
	for _, colonist in ipairs(array) do
		local added
		for i, effect in ipairs(detrimental_status_effects) do
			if colonist.status_effects[effect] then
				if return_first then return colonist end
				objs[#objs + 1] = colonist
				added = true
				break
			end
		end	
		if not added then
			for i, trait in ipairs(detrimental_traits) do
				if colonist.traits[trait] then
					if return_first then return colonist end
					objs[#objs + 1] = colonist
					break
				end
			end	
		end	
	end
	if return_first then return false end
	return objs
end	
-------------------------------------------------------------
function Colonist:ExitBuilding(building, target, entrance_type, spot_name)
	if self.command == "Die" or not IsValid(self) then return end
	return Unit.ExitBuilding(self, building, target, entrance_type, spot_name)
end

function Colonist:FindExit(rocket)
	if rocket:GetMap() ~= self:GetMap() then
		local exit = self:MapFindNearest(self, "map", "ElevatorBase", "LanderRocketBase")
		if exit then
			return exit
		end
	end
	return rocket
end

function Colonist:LeavingMars(rocket)
	local function CleanupLeavingColonist(colonist)
		SelectionRemove(colonist) --deselect this colonist (mantis:0130871)
		DiscardNewObjsNotif(g_OverstayingTourists, colonist, colonist:GetMap())
		--@@@msg ColonistLeavingMars, colonist, rocket - fired when any colonist is leaving Mars
		RebuildInfopanel(colonist)
	end
	
	self.leaving = true
	self:SetDome(false)
	self:ClearDetrimentalStatusEffects()
	self:ClearTransportRequest()
	table.insert(rocket.departures, self)
	
	self:PushDestructor(function(self)
		assert(self.command == "Die" or self.command == "ExitImpassable", "unexpected command (" .. self.command .. ") breaking colonist boarding sequence")
		self.leaving = false
		table.remove_entry(rocket.departures, self)
	end)
	
	local exit = self:FindExit(rocket)
	local reached_exit = self:GotoBuildingSpot(exit, "Dronein")	
	if not reached_exit -- the colonist cannot reach the rocket, don't try to pass through objects, mountains or walk above ground...
		or not IsValid(rocket) or not rocket:IsBoardingAllowed() then -- rocket already left
		self:PopDestructor()
		self.leaving = false
		table.remove_entry(rocket.departures, self)
		
		if self.traits.Tourist then
			table.insert(rocket.boarded, self)
			DiscardNewObjsNotif(g_OverstayingTourists, self, self:GetMap())
		end
		Msg("ColonistLeavingMars", self, rocket)
		DoneObject(self)
		return
	end
	
	self:PopDestructor()
	self:PushDestructor(function(self)
		-- if the rocket is still waiting for something, hop on
		table.remove_entry(rocket.departures, self)
		table.insert(rocket.boarding, self)
		
		exit:LeadIn(self, exit.waypoint_chains.rocket_entrance[1])		

		-- remove from boarding list
		table.remove_entry(rocket.boarding, self)
		table.insert(rocket.boarded, self)

		CleanupLeavingColonist(self)
	end)
	self:PopAndCallDestructor()
end

GameVar("g_RecentlyDeadCitizens", {})
GameVar("g_InfectedDeadCitizens", {})
MapVar("DeadCitizensNotif", {})
GameVar("UnnaturalDeaths", 0)
GlobalGameTimeThread("InfectedDeadColonistNotif", function()
	HandleNewObjsNotif(g_InfectedDeadCitizens, "Mystery8DeathInfection")
end)

function Colonist:Erase()
	self:PushDestructor(function(self)
		self:ClearTransportRequest()
		self.dying = true
		self:RemoveFromLabels()
		self:SetWorkplace(false)
		self:SetResidence(false)
		self:AssignToService(false) -- unassign from building when interupted
		self:ExitHolderImmediately()
		self:SetDome(false)
		table.clear(self.status_effects)
		UpdateAttachedSign(self)
		RebuildInfopanel(self)
		if IsValid(self) then
			DoneObject(self)
		end
	end)
	self:PopAndCallDestructor()
end

function Colonist:DieByDisaster(reason)
	if self:Random(100) <= g_Consts.DeathByDisaster then
		return self:SetCommand("Die", reason)
	end
end

function Colonist:Die(reason)
	reason = DeathReasons[reason] and reason or "low health"
 -- for not interupting 'die' command from other commands
	--@@@msg ColonistDie, colonist, reason - fired when any colonist dies
	Msg("ColonistDie", self, reason)
	self:PushDestructor(function(self)
		local city = self.city
		local dome = self.dome
		
		self:ClearTransportRequest()
		self.dying = true
		self.dying_reason = reason
		self.stat_health = 0
		self:OnDie(reason)
		self.last_workplace = self.workplace
		self.last_residence = self.residence
		self:SetWorkplace(false)
		self:SetResidence(false)
		self:AssignToService(false) -- unassign from building when interupted
		self:ExitHolderImmediately()
		table.clear(self.status_effects)
		UpdateAttachedSign(self)
		RebuildInfopanel(self)
		self:SetPos(self:GetVisualPos())
		self:SetState("layDying")
		self:ProjectPhoenixEffect()
		local is_infected = self.traits.Infected
		local map = self:GetMap()
		if not NaturalDeathReasons[reason] then
			UnnaturalDeaths = (UnnaturalDeaths or 0) + 1
			local applicants = #g_ApplicantPool
			local i=1
			while i<=2 and applicants>0 do
				table.remove(g_ApplicantPool, Random(1,applicants))
				applicants = applicants -1
				i = i + 1
			end
			
			local fn =  GenerateColonistsListNotificationsParamFunc(T(596561491033, "Deaths in the Colony"))
			RequestStaticDataNotif(g_RecentlyDeadCitizens,"DeadCitizens",false,fn, self, map, true)		
			if is_infected then
				RequestNewObjsNotif(g_InfectedDeadCitizens, self, map, true)				
	--			if IsOnScreenNotificationShown("DeadCitizens") then
	--				AddOnScreenNotification("DeadCitizens", nil, {count = #map.g_RecentlyDeadCitizens}, map.g_RecentlyDeadCitizens, map)
	--			end
			else
			--	AddOnScreenNotification("DeadCitizens", nil, {count = #map.g_RecentlyDeadCitizens}, map.g_RecentlyDeadCitizens, map)
			end
			if map.DeadCitizensNotif then
				DeleteThread(map.DeadCitizensNotif)
			end
			map.DeadCitizensNotif = CreateGameTimeThread(function(map)
				Sleep(60000)
				if g_RecentlyDeadCitizens and g_RecentlyDeadCitizens[map] then
					g_RecentlyDeadCitizens[map] = false
				end	
				RemoveOnScreenNotification("DeadCitizens", map)
			end, map)
		end

		local pt = map:GetPassablePointNearby(self) or self:GetNavigationPos()
		Sleep(Random(const.HourDuration, const.DayDuration))
		if is_infected then
			DiscardNewObjsNotif(g_InfectedDeadCitizens, self, map)
		end
		if self.city.colony:IsTechResearched("SoylentGreen") then
			PlaceResourcePile(pt, "Food", 1*const.ResourceScale, map)
		end
		if IsValid(self) then
			DoneObject(self)
		end
	end)
	self:PopAndCallDestructor()
end

function Colonist:OnDie(reason)
	self:RemoveFromLabels()
	self.city:AddToLabel("DeadColonist", self)
	if IsValid(self.dome) then
		self.dome:AddToLabel("DeadColonist", self)
	end
	if not NaturalDeathReasons[reason] then
		for _, colonist in ipairs(IsValid(self.residence) and self.residence.colonists or empty_table) do
			if colonist ~= self then
				colonist:ChangeSanity(-g_Consts.SeeDeadSanity, "dead colonist")
			end
		end
	end
	--@@@msg ColonistDied,colonist, reason- fired when a colonist has died.
	Msg("ColonistDied", self, reason)
	
	if not self.city.dead_notification_shown and not NaturalDeathReasons[reason] then
		self.city.cur_sol_died = self.city.cur_sol_died + 1
		if self.city.cur_sol_died + self.city.last_sol_died >= 5 then
			ShowPopupNotification("Evaluation_Colonist_Deaths", {ApplicantsLostOnColonistDeath = 2})
			self.city.dead_notification_shown = true
		end
	end
end

function Colonist:ProjectPhoenixEffect()
	local traits = self.traits
	if self.city.colony:IsTechResearched("ProjectPhoenix") and not traits.Android and self:Random(100) < TechDef.ProjectPhoenix.param1 then
		local dome = self.dome or IsUnitInDome(self) or self.city:LabelRand("Dome")
		if not dome then
			return
		end
		local heir = GenerateColonistData(self.city, "Youth", "martianborn", {gender = self.gender, entity_gender = self.entity_gender, no_traits = "no_traits",no_specialization = true}, dome)
		for trait_id, _ in pairs(traits) do
			local trait = TraitPresets[trait_id]
			local category = trait and trait.group or false
			if category and category~="Age Group" and category~="Gender" and category~="Specialization" then
				heir.traits[trait_id] = true
			end
		end
		heir.dome = dome
		heir.progenitor_name = self.progenitor_name
		if heir.progenitor_name == "" then
			heir.progenitor_name = self.name
		end
		heir.serial = self.serial + 1
		heir.name = T{4301, "<name> <roman(serial)>", name = heir.progenitor_name, serial = heir.serial}
		local colonist = Colonist:new(heir, self:GetMap())
		colonist:AddTrait(self.specialist)
		dome:RandPlaceColonist(colonist)
		--@@@msg ColonistBorn,colonist, event- fired when a colonist has been born/cloned/reborn/spawned/...
		Msg("ColonistBorn", colonist, "reborn")
	end
end

function Colonist:OnEnterDomeFail(dome)
	self.dome_enter_fails = self.dome_enter_fails + 1
	if dome then
		local failed = self.failed_domes or setmetatable({}, weak_keys_meta)
		failed[dome] = GameTime()
		self.failed_domes = failed
	end
end

function Colonist:Abandoned(force_same_map)
	self:ExitBuilding()
	
	assert(self:IsValidPos())
	
	local current_dome = IsUnitInDome(self)
	if not self:IsValidPos() then
		local dome = self.dome or current_dome or self.city:LabelRand("Dome")
		if dome then
			dome:RandPlaceColonist(self)
			return
		end
	elseif IsValid(current_dome) then
		self:SetDome(current_dome)
		return
	end
	
	self:ClearTransportRequest()
	local dome = self.dome
	if not dome then
		local domes, safety_dome = GetDomesInWalkableDistance(self.city, self:GetVisualPos(), self.failed_domes, force_same_map)
		dome = ChooseDome(self.traits, domes, safety_dome)
		if not dome then
			local oldest_fail_time = max_int
			for failed_dome, fail_time in pairs(self.failed_domes) do
				if fail_time < oldest_fail_time then
					oldest_fail_time = fail_time
					dome = failed_dome
				end
			end
		end
	end
	if dome then
		self:SetDome(dome)
		if self:EnterBuilding(dome) then
			local sanity_change = 30 * stat_scale - self.stat_sanity
			if sanity_change > 0 then --only if we aint actually reducing sanity
				self:ChangeSanity(sanity_change, "survived outside") --add the rest in player visible way
			end
			return
		end
	end
	local fail_count = Max(1, self.dome_enter_fails)
	-- the colonist have an assigned dome but he have failed to reached several times, therefore we have to try to change it
	self:SetDome(false)
	self:CancelResidenceReservation()
	local max_wonder_dist = Min(100*guim, fail_count * 20 * guim)
	self:GoToRandomPos(max_wonder_dist, 5*guim)
	self:SetState("idle")
	local sleep_until = GameTime() + Min(60000, fail_count * (5000 + AsyncRand(5000)))
	local dome_version = g_DomeVersion
	while dome_version == g_DomeVersion and GameTime() < sleep_until do
		WaitMsg("BuildingPlaced", 1000)
	end
end

function Colonist:Roam(duration)
	local tEnd = GameTime() + duration
	if self.dome and self.dome == self.residence then
		if IsValid(self.residence) and self.holder ~= self.residence then
			self:EnterBuilding(self.residence)
		end

		self:SetState("idle")
		Sleep(1000)
	else
		self:ExitBuilding()
		while tEnd - GameTime() > 0 do
			if self.dome then
				self:GoToRandomPosInDome(self.dome, "roam")
			end
			self:PlayState("idle", -1000)
		end
	end
end

GameVar("g_PsychoticBreakCitizens", {})
GlobalGameTimeThread("PsychoticBreakCitizensNotif", function()
	local fn =  GenerateColonistsListNotificationsParamFunc(T(951350094813, "Stressed out Colonists"))
	HandleNewObjsNotif(g_PsychoticBreakCitizens, "ColonistPsychoticBreak", nil, fn)
end)

function Colonist:Affect(status_effect, bApply, now, force)
	if bApply and not self:IsAffectedByStatusEffects() then return end
	local status_effects = self.status_effects
	local class = rawget(_G,status_effect)
	if not class then return end
	if bApply then
		if status_effects[status_effect] then
			return
		end
		now = now or GameTime()
		status_effects[status_effect] = now
		class:Start(self, now, force)
	else
		if not status_effects[status_effect] then
			return
		end
		status_effects[status_effect] = nil
		class:Stop(self)
	end
	UpdateAttachedSign(self)
	RebuildInfopanel(self)
	Msg("ColonistStatusEffect", self, status_effect, bApply, now)
end

function Colonist:IsAffectedByStatusEffects()
	return self.command ~= "LeavingMars"
end

GameVar("g_ColonistSuicideNotif", {})
GlobalGameTimeThread("PsychoticBreakCitizensNotif", function()
	local fn =  GenerateColonistsListNotificationsParamFunc(T(951350094813, "Stressed out Colonists"))
	HandleNewObjsNotif(g_PsychoticBreakCitizens, "ColonistPsychoticBreak", nil, fn)
end)

function Colonist:Suicide()
	-- add notification	
	local fn =  GenerateColonistsListNotificationsParamFunc(T(454346913394, "Suicide"))
	RequestStaticDataNotif(g_ColonistSuicideNotif,"ColonistSuicide",false,fn, self, self:GetMap())
	--AddOnScreenNotification("ColonistSuicide", nil, {name = self:GetDisplayName()}, {self}, self:GetMap())
	self:SetCommand("Die", "suicide")
end

function Colonist:SafeMode()
	self:GoToRandomPosInDome(self.dome)
	
	local def = TechDef.SafeMode
	self:SetAnim(1, "sleepStart")
	Sleep(self:TimeToAnimEnd())
	self:SetAnim(1, "sleepIdle")
	Sleep(def.param1 * const.HourDuration)
	self:SetAnim(1, "sleepEnd")
	Sleep(self:TimeToAnimEnd())
	
	self:ChangeSanity(def.param2 * stat_scale, "insane")
end

GameVar("g_ConfusedColonistsNotif", {})
function Colonist:Arrive()
	local rocket = self.arriving
	assert(rocket)
	if not rocket then
		return
	end
	local dome = self.emigration_dome or self.dome
	self.emigration_dome = nil
	self:PushDestructor(self.OnArrival)
	if not IsKindOf(rocket, "SupplyRocketBase") then
		-- backward compatibility
		if rocket.parent_dome then
			self:SetOutside(false)
		end
		rocket:OnEnterUnit(self)
	else
		if HintsEnabled then
			HintTrigger("HintDecorations")
			HintTrigger("HintComfortStatAndServices")
		end
		
		--@@@msg ColonistArrived,colonist- fired when a colonist has arrived on Mars with a rocket.
		Msg("ColonistArrived", self)
		
		self:SetOutside(true)
		-- disembark
		local spot = rocket:GetSpotBeginIndex("Colonistout")
		local pos = rocket:GetSpotLoc(spot)
		rocket:Attach(self, spot)
		self:SetDisembarkAnim(rocket)
		self:PushDestructor(function(self)
			Sleep(self:TimeToAnimEnd())
			self:Detach()
			self:SetPos(pos)
			self:SetState("idle")
			table.remove_value(rocket.disembarking, self)
		end)
		self:PopAndCallDestructor() -- Disembark uninterruptible

		if not dome then
			rocket.disembarking_confused = true
			local fn =  GenerateColonistsListNotificationsParamFunc(T(886675327151, "Confused Colonists"))
			RequestStaticDataNotif(g_ConfusedColonistsNotif,"ConfusedColonists", false, fn, self, self:GetMap())  	
		else
			self:SetDome(dome)
			self:EnterBuilding(dome)
		end
	end
	self:PopAndCallDestructor() -- OnArrival
end

function Colonist:OnArrival()
	assert(self.holder or self:IsValidPos())
	self.arriving = nil
	self:UpdateHomelessLabels()	
	self:UpdateEmploymentLabels()
	if self.residence then
		self:ChangeComfort(self.residence.service_comfort - self.stat_comfort)
	end
	self.last_meal = GameTime()
end
----------------------- Work, Workplace, Work -----------------------

GameVar("g_NocturnalAdaptation", false)

function Colonist:ChangeWorkplacePerformance()
	local workplace = self.workplace

	local preferred_work_dome = workplace and self.dome
	local working_home_dome = preferred_work_dome and
		(workplace.parent_dome and workplace.parent_dome == preferred_work_dome
			or preferred_work_dome:IsInLabel("Workplace", workplace))

	if workplace and workplace.parent_dome and preferred_work_dome and not working_home_dome then
		self:SetModifier("performance", "home_dome", -g_Consts.NonHomeDomePerformancePenalty, 0, T(8757, "<red>Not working in home dome <amount></red>"))
	else
		self:SetModifier("performance", "home_dome", 0, 0)
	end
	
	if workplace and workplace.specialist ~= "none" then
		local match = workplace.specialist == self.specialist
		local amount = match and 
				self.preferred_workplace_performance_bonus 
				or -g_Consts.NonSpecialistPerformancePenalty
		local text = match and
				T(6927, "<green>Correct workplace specialization +<amount></green>")
				or T(6928, "<red>Wrong workplace specialization <amount></red>")
		self:SetModifier("performance", "specialist_match", amount, 0, text)

		local sponsor = GetMissionSponsor()
		local bonus = sponsor.specialist_bonus_performance
		local bonus_name = sponsor.specialist_bonus_performance_name
		if bonus and match then
			text = T(10538, "<green>") .. bonus_name .. T{10539, " +<amount></color>", amount = bonus}
			self:SetModifier("performance", "specialist_match_sponsor_bonus", bonus, 0, text)
		end
	else
		self:SetModifier("performance", "specialist_match", 0, 0)
	end

	if g_NocturnalAdaptation then
		local preset = TechDef.NocturnalAdaptation
		if workplace and self.workplace_shift == preset.param1 then
			self:SetModifier("performance", "NocturnalAdaptation", preset.param2, preset.param3, T(4304, "<green>Nocturnal Adaptation <amount></color>"))
		else
			self:SetModifier("performance", "NocturnalAdaptation", 0, 0)
		end
	end
end

function Colonist:UpdateEmploymentLabels()
	if self.workplace or not self:CanWork() then
		if self.dome then 
			self.dome:RemoveFromLabel("Unemployed", self) 
			self.dome:AddToLabel("Employed", self)
		end
		self.city:RemoveFromLabel("Unemployed", self)
		self.city:AddToLabel("Employed", self)
		self:Affect("StatusEffect_Unemployed", false)
	else
		if self.dome then 
			self.dome:AddToLabel("Unemployed", self) 
			self.dome:RemoveFromLabel("Employed", self)
		end
		self.city:AddToLabel("Unemployed", self)			
		self.city:RemoveFromLabel("Employed", self)
		self:Affect("StatusEffect_Unemployed", "start")
	end
end

function SavegameFixups.EmployedLabel()
	AllMapsForEach("map", "Colonist", Colonist.UpdateEmploymentLabels)
end

function Colonist:SetWorkplace(building, shift)
	assert(not building or ValidateBuilding(building) and building.ui_working)
	
	building = not self:IsDying() and ValidateBuilding(building)
	local old_workplace = self.workplace
	if not building and not old_workplace then
		return
	end
	if building == old_workplace and shift == self.workplace_shift then
		return
	end
	
	local refresh = not building and old_workplace or not old_workplace and building
	if old_workplace and IsValid(old_workplace) then
		--remove overtime from daily routine
		old_workplace:RemoveWorker(self)
	end
	
	self.workplace = building
	local old_shift = self.workplace_shift
	self.workplace_shift = shift or 1
	
	if building then
		assert(shift)
		assert(building:IsSuitable(self))
		building:AddWorker(self, shift)
		self.avoid_workplace = false -- last workplace , avoid when choose new workplace and reset when new workplace is set
		self.avoid_workplace_start = false
	end

	--@@@msg ColonistChangeWorkplace,colonist, new_workplace, old_workplace - fired when any colonist changes its workplace and the new and old are different
	Msg("ColonistChangeWorkplace",self, building, old_workplace, self.workplace_shift, old_shift)
	 
	self:UpdateEmploymentLabels()
	if refresh then
		RebuildInfopanel(self)
	end

	---- performance changes
	self:ChangeWorkplacePerformance()

	-- set command
	if not building and self:IsInWorkCommand() then
		self:InterruptCommand()
	end
	
	-- handle train
	if not building then
		return
	end
	local starting_dome = self.dome or IsUnitInDome(self)
	local destination = building
	local destination_dome = building.parent_dome
	local has_local_access = destination and starting_dome and IsBuildingInDomeRange(destination, starting_dome, starting_dome:GetOutsideWorkplacesDist())
			or destination_dome and IsUnitInDomeRange(self, destination_dome, destination_dome:GetOutsideWorkplacesDist())
	if not has_local_access and starting_dome and (destination or destination_dome) then
		for d in pairs(starting_dome:GetConnectedDomes()) do
			has_local_access = destination and IsBuildingInDomeRange(destination, d, d:GetOutsideWorkplacesDist())
					or destination_dome and (destination_dome == d or IsBuildingInDomeRange(destination_dome, d, d:GetOutsideWorkplacesDist()))
			if has_local_access then
				break
			end
		end
	end
	if not has_local_access then
		self.leave_early_for_work = 3
	else
		self.leave_early_for_work = false
	end
end

--set to true when the tech "ForeverYoung" is researched
GameVar("g_SeniorsCanWork", false)
GameVar("g_SeniorsFertile", false)
GameVar("g_SeniorsCanWorkReasons", {})

local max_priority = const.MaxBuildingPriority

function Colonist:UpdateWorkplace()
	--	look for dome before choosing workplace
	local my_dome = self.dome
	if not IsValid(my_dome) then
		self:SetWorkplace(false)
		return
	end

	-- check first forced workplace
	local to_kick
	local workplace, shift = self:CheckForcedWorkplace()
	if workplace then
		local service_dome = workplace:CheckServicedDome(my_dome)
		if not workplace:IsSuitable(self) 
			or not workplace.ui_working
			or workplace == self.workplace and shift == self.workplace_shift
			or (service_dome ~= my_dome and not AreDomesConnected(service_dome, my_dome) )
		then
			-- the forced workplace is the current workplace or the colonist cannot yet work there
			return
		end
		shift, to_kick = workplace:FindFreeSlotForced(shift)
		if not shift then
			return
		end
		self.user_forced_workplace[2] = shift
	else
		local current_workplace = self.workplace
		if current_workplace then
			if not ValidateBuilding(current_workplace) or not current_workplace:IsSuitable(self) then
				self:SetWorkplace(false)
			elseif current_workplace.force_lock_workplace then
				return
			end
		end

		if self:CanTrain() then
			workplace, shift = my_dome:ChooseTraining(self)
		end

		if self:CanWork() and (not workplace or workplace.priority < max_priority) then
			local work_bld, work_shift, work_to_kick = my_dome:ChooseWorkplace(self)			
			if work_bld and (not workplace or work_bld.priority > workplace.priority) then
				-- workplace is prefered over training only if having higher priority
				workplace, shift, to_kick = work_bld, work_shift, work_to_kick
			end
		end
	end
	
	if not workplace and not self.workplace	or workplace == self.workplace and shift == self.workplace_shift then
		return
	end

	--Print("workplace",workplace and workplace.class, workplace and workplace.specialist)
	if to_kick then 
		to_kick:SetWorkplace(false)
	end

	self:SetWorkplace(workplace, shift)
	--Print(self.name, self.specialist, "set workplace")
	if to_kick then 
		--Print(self.name, self.specialist,"kicks", to_kick.name, to_kick.specialist, to_kick.prefer_workplace)
		to_kick:UpdateWorkplace()
	end
end

function Colonist:GetFired()
	if not self.workplace then
		return
	end
	self.avoid_workplace = self.workplace
	self.avoid_workplace_start = UIColony.day
	self:SetWorkplace(false)
	self:ChangeWorkplacePerformance()
end

----------------------- Service Buildings, Leisure, Visits -----------------------

function Colonist:TryToEmigrateToDome(current_dome, dest_dome, transport_mode, transport_mode_dist)
	local transport_task = self.transport_task
	if not dest_dome then
		if transport_task then
			self:ClearTransportRequest()
		end
		return
	end
	
	if transport_mode == "walk" then
		local passage_path
		local passage_path_domes = 0
		local dome_walk_dist = const.ColonistMaxDomeWalkDist
		local dome_passage_dist = const.ColonistMinDistToIgnorePassage
		local min_dist = GetAtmosphereBreathable(self:GetMap()) and dome_passage_dist or dome_walk_dist
		if transport_mode_dist > min_dist then
			-- try to lead the colonist through the dome passages if the domes are in the same network
			passage_path = GetDomesPassagePath(current_dome, dest_dome)
			passage_path_domes = passage_path and (#passage_path - 2) or 0
		end

		if not passage_path or (transport_mode_dist < dome_passage_dist and passage_path_domes < const.ColonistMaxPassagePassthroughDomes)
				or not IsLRTransportAvailable(self.city) then
			self:ClearTransportRequest()
			dest_dome:ReserveResidence(self)
			self:SetCommand("TransportByFoot", dest_dome, passage_path)
			return
		end
	end
	
	if transport_task then
		if dest_dome ~= transport_task.dest_dome then
			dest_dome:ReserveResidence(self)
			transport_task.dest_dome = dest_dome
		end
		return
	end
	
	local src_dome = current_dome or self.dome or FindNearestObject(self.city.labels.Community, self)
	--check shuttle availability,
	--if shuttles are available register for transport, shuttle will Setcommand when it picks up the task
	if IsTransportAvailableBetween(src_dome, dest_dome) and CreateColonistTransportTask(self, src_dome, dest_dome) then
		dest_dome:ReserveResidence(self)
		self.transport_task.state = "almost_ready_for_pickup" --so a shuttle can immidiately pick this task up
	end
end

function Colonist:MigrateByTrain(destination, ...)
	--once they exit the train
	return Colonist.SetCommand(self,"TransportByFoot", destination, ...)
end

function Colonist:TryToEmigrate(current_dome)
	current_dome = current_dome or IsUnitInDome(self)
	--- try to recal the dome
	local transport_task = self.transport_task
	local dest_dome, transport_mode, transport_mode_dist = self:FindEmigrationDome(current_dome)
	if not dest_dome then
		if transport_task then
			self:ClearTransportRequest()
		end
		return
	end
	if transport_mode == "train" and dest_dome then
		return self:TryToEmigrateByTrain(current_dome, dest_dome, transport_mode_dist)
	else
		return self:TryToEmigrateToDome(current_dome, dest_dome, transport_mode, transport_mode_dist)
	end
end

function Colonist:CancelResidenceReservation()
	if IsValid(self.reserved_residence) then
		self.reserved_residence:CancelResidenceReservation(self)
	end
	self.reserved_residence = false
end

function Colonist:ClearTransportRequest() --always clears, cancel imm clears only if routine hasn't started yet
	self:CancelResidenceReservation()
	local transport_task = self.transport_task
	if transport_task then
		if transport_task.shuttle then
			transport_task.shuttle:SetCommand("Idle")
			transport_task.shuttle = false
		end
		transport_task:Cleanup()
	end
end

function Colonist:TryVisit(need, ...)
	self:AssignToService(false) -- unassign from building when interupted
	local dome = self.dome or IsUnitInDome(self)
	assert(dome)
	if not dome then
		return
	end
	
	if g_AutoSatisfiedNeeds[need] then
		return ServiceFailure.None
	end
	
	local building, fail = dome:GetService(need, self, ...)
	if not building and need == "interestSafari" then
		-- Safaris are outside the dome so they get special treatment
		-- Find all RC Safaris with a route and pick one we haven't visited yet.
		local safari_vehicles = self:MapGet("map", "RCSafari") or empty_table
		table.sort(safari_vehicles, function(a, b) return HexAxialDistance(self, a) < HexAxialDistance(self, b) end)
		for _,vehicle in ipairs(safari_vehicles) do
			if self:IsCloser2D(vehicle:GetPos(), 99*guim) and vehicle:CanBeUsedBy(self) then
				building = vehicle
				fail = false
				break
			end
		end
	end
	
	if building then
		self:AssignToService(building)
		self:SetCommand("VisitService", building, need)
	end

	if fail ~= ServiceFailure.None then
		table.set(dome.need_service_fails, UIColony.day, need, fail, true)
	end
	
	return fail
end

function Colonist:ShouldPanic(current_dome)
	current_dome = current_dome or IsUnitInDome(self)
	if not current_dome then
		return false
	end
	
	local t = GameTime()
	local panic_pos, panic_dist, panic_radius
	
	for _, marker in ipairs(current_dome.panic_markers) do
		if t < marker.expiration_time then
			local dist = self:GetVisualDist2D(marker.pos)
			
			if dist < marker.radius and (not panic_dist or dist < panic_dist) then
				panic_pos, panic_dist, panic_radius = marker.pos, dist, marker.radius
			end			
		end
	end
	
	return panic_pos, panic_radius
end

function Colonist:Panic(panic_pos)
	self:PushDestructor(function(self)
		if IsValid(self) then
			self:SetMoveAnim("moveWalk")
		end
	end)
	
	-- change move anim
	self:SetMoveAnim("moveEvade")
	self:GoToRandomPosInDome()

	if IsValid(self) then
		self:SetMoveAnim("moveWalk")
		self:SetAnim(1, "standPanicIdle")
		Sleep(2000)
	end

	self:PopDestructor()
end

local min_age_names = {}
do
	for _, name in ipairs(const.ColonistAges) do
		min_age_names[name] = "MinAge_" .. name
	end
end

function Colonist:IsShocked()
	for id in pairs(self.status_effects) do
		if StatusEffectsShock[id] then
			return true
		end
	end
end

local ColonistAges = const.ColonistAges

function Colonist:UpdateAgeTrait()
	local traits = self.traits
	if traits.Senior or traits.Android then return end
	local cur_trait = self.age_trait
	local cur_trait_idx = table.find(ColonistAges, self.age_trait)
	local next_age_trait = cur_trait_idx and ColonistAges[cur_trait_idx + 1]
	if next_age_trait and self.age >= self[min_age_names[next_age_trait]] then
		self:RemoveTrait(cur_trait)
		self.age_trait = next_age_trait
		self:AddTrait(next_age_trait)
		if next_age_trait == "Youth" then
			Msg("ColonistBecameYouth", self)
		elseif next_age_trait == "Adult" then
			Msg("ColonistBecameAdult", self)
		end
	end
end

function Colonist:ShouldLeaveForWork()
	if self.workplace then
		local hour = UIColony.hour
		local workshift_start = const.DefaultWorkshifts[self.workplace_shift][1]
		if	hour >= workshift_start - 1 and hour <= workshift_start + 3 or
			self.leave_early_for_work and hour >= workshift_start - self.leave_early_for_work and hour <= workshift_start
		then
			return true
		end
	end
end

function Colonist:Idle(checked)
	assert(not self:IsDying())
	if self:IsDying() then 
		self:SetCommand("Die",self.dying_reason)
		return
	end	
	
	if self.force_suicide then
		self:SetCommand("Suicide")
	end
	
	if not checked and not self.arriving then
		self:SetCommand("Idle", "checked")
	end
	
	if self.arriving then
		self:SetCommand("Arrive")
		return
	end
	if not (self.holder or self:IsValidPos() or self:GetMap():IsPassable(self)) then
		Sleep(2000)
		local dome = IsUnitInDome(self) or self.dome
		if dome then
			dome:RandPlaceColonist(self)
		end
	end

	self:UpdateAgeTrait()

	local traits = self.traits
	local g_Consts = g_Consts
	local const = const
	
	local transport = self.transport_task
	local dest_dome = transport and transport.shuttle and transport.shuttle.dest_dome
	if dest_dome then
		self:SetCommand("Transport", dest_dome)
	end
	
	if traits.Dreamer and g_MysteryDream then
		self:SetCommand("MysteryDream")
	end
	
	local status_effects = self.status_effects
	if self.stat_sanity == 0 then
		if self.city.colony:IsTechResearched("SafeMode") then
			self:SetCommand("SafeMode")
		else
			if not self.traits.Religious and self:Random(100) < g_Consts.LowSanitySuicideChance then 
				self:SetCommand("Suicide")
			elseif not status_effects.StatusEffect_StressedOut and self:Random(100) < g_Consts.LowSanityNegativeTraitChance then
				local compatible = FilterCompatibleTraitsWith(const.SanityBreakdownTraits, self.traits)
				local law = ActiveLaws.Policy_MoralValues				
				if law then
					compatible = table.subtraction(compatible, law:GetParameterValue("traits"))
				end
				if #compatible>0 then
					self:AddTrait(table.rand(compatible))
				end
			end
			self:Affect("StatusEffect_StressedOut", "start")
			self:ChangeSatisfaction(-g_Consts.SatisfactionSanityBreakdown, "breakdown")
			Msg("SanityBreakdown", self)
		end
	end
	
	local current_dome = IsUnitInDome(self)
	local panic_pos, panic_radius = self:ShouldPanic(current_dome)
	if panic_pos then
		self:SetCommand("Panic", panic_pos, panic_radius)
	end	
	
	local shock_status = self:IsShocked()
	local low_health = self.stat_health < g_Consts.LowStatLevel
	local low_sanity = self.stat_sanity < g_Consts.LowStatLevel
	
	if HintsEnabled and (low_health or low_sanity) and not next(status_effects) then
		HintTrigger("HintHealthcare")
	end
	
	if not current_dome then
		if not self.dome or self.dome_enter_fails > 0 then
			self:SetCommand("Abandoned")
		end
	else
		if not self.dome and not self:CheckForcedDome() then
			-- most often the reason is the colonist's command being interrupted while moving
			self:SetDome(current_dome)
		end
	end
	
	if not shock_status and low_sanity then
		self:TryVisit("needMedical")
	end

	if low_health then
		if shock_status then
			self:SetWorkplace(false)
		else
			local fail = self:TryVisit("needMedical")
			if fail then
				self:SetWorkplace(false)
			end
		end
	end
	
	local time = GameTime()
	if time - self.last_meal > g_Consts.TimeBeforeStarving then
		local fail = self:TryVisit("needFood", "starving")
		if fail then
			self:Affect("StatusEffect_Starving", "start")
		end	
	end

	if not low_health and self.stat_health < g_Consts.HighStatLevel and not shock_status then
		self:TryVisit("needMedical")
	end
	
	if time > self.next_heavy_update then
		self.next_heavy_update = time + self.city.colonist_heavy_update_time
		self:UpdateWorkplace()
		self:UpdateResidence()
		self:TryToEmigrate(current_dome)
	else
		if self.user_forced_dome then
			self:TryToEmigrate(current_dome)
		end
		if self.user_forced_workplace then
			self:UpdateWorkplace()
		end
		if self.user_forced_residence or self.reserved_residence then
			self:UpdateResidence()
		end
	end
	
	if self:ShouldLeaveForWork() then
		if not self.workplace:IsSuitable(self) then
			self:SetWorkplace(false)
		elseif traits.Fit or self.stat_health >= g_Consts.LowStatLevel then
			self:SetCommand("Work")
		end
	end
	
	if time - self.last_rest > const.HourDuration * 30 then
		self:SetCommand("Rest")
	end
	
	if self.daily_interest ~= "" and not (self.daily_interest == "needMedical" and shock_status) then
		local fail = self:TryVisit(self.daily_interest)
		self.daily_interest_fail = Max(self.daily_interest_fail, fail or 0)  
	end
	
	if self.last_meal < DayStart then
		self:TryVisit("needFood", not "starving")
	end
	
	if time - self.last_rest > const.HourDuration * 10 and IsDarkHour(UIColony.hour) then
		self:SetCommand("Rest")
	end

	self:Roam(const.HourDuration)
end

function Colonist:AssignToService(service, force, ...)
	if not force then
		self:UnassignFromService(...)
	end
	if service and self.assigned_to_service~=service then
		self.assigned_to_service = service
		service:Assign(self)
	end
end

function Colonist:UnassignFromService(...)
	if self.assigned_to_service then
		self.assigned_to_service:Unassign(self, ...)
		self.assigned_to_service = false
	end
end	

function Colonist:VisitService(service, need)
	if not IsValid(service) then --bld can die before cmd boots up.
		self:AssignToService()
		self:SetState("idle")
		Sleep(1000) --inf loop guard
		return
	end
	self:AssignToService(service, "force")
	self:PushDestructor(self.AssignToService)
	local n = GameTime()
	if self:EnterBuilding(service) and IsValid(service) then
		local interest = need
		if not need then
			interest = self.daily_interest
			if service:IsOneOfInterests(interest) then
				self.daily_interest = ""
			end
		end	
		if self.traits.Gamer and service:IsOneOfInterests("interestGaming") then
			local trait_gamer = TraitPresets.Gamer
			self:ChangeSanity( trait_gamer.param * const.Scale.Stat, trait_gamer.id )
		end
		service:Service(self, false, interest)
	end
	if n == GameTime() then
		self:SetState("idle")
		Sleep(1000) --inf loop guard
	end
	self:PopAndCallDestructor()
end

function Colonist:Rest()
	local holder = self.holder
	if holder and holder ~= self.residence then
		self:ExitBuilding(holder, self.residence)
		assert(self:IsValidPos())
	end
	if IsValid(self.residence) and self.holder ~= self.residence and not self:EnterBuilding(self.residence) then
		self:SetState("idle")
		Sleep(1000) --inf loop guard
		return
	end

	self:PushDestructor(function(self)
		if self.dome and self.dome ~= self.holder then
			self:ExitBuilding()
		end
	end)

	self.last_rest = GameTime()
	
	local residence = self.residence
	local dome = self.dome

	if residence and residence.working then
		local is_rapid_sleep = self.city.colony:IsTechResearched("RapidSleep") 
		local rest_duration = is_rapid_sleep and const.HourDuration or residence.rest_duration
		residence:Service(self, rest_duration)
		
		self:ChangeHealth(self.DailyHealthRecover, "rest")
		local sanity_recover = self.DailySanityRecover + residence.sanity_increase
		self:ChangeSanity(is_rapid_sleep and 2*sanity_recover or sanity_recover, "rest")

		if dome and dome.working then
			local commander_profile = GetCommanderProfile()
			local psyho = commander_profile.id=="psychologist" and commander_profile.param1*stat_scale or 0
			self:ChangeSanity(psyho, "psychologist" )
			dome:OnColonistRested(self)
		end
	else
		if not self.traits.Rugged then
			self:ChangeComfort(-g_Consts.NoHomeComfort,"no home")
			if self.traits.Tourist then
				self:ChangeSatisfaction(-g_Consts.SatisfactionNoHomeComfort,"no home")
			end
		end
		self:Roam(const.HourDuration)
	end
	
	if residence and dome:IsMalfunctioned() then
		self:ChangeSanity(-g_Consts.MalfunctionedDome, "malfunctioned Dome rest")
	end
	
	local wonder = self.city.labels.ProjectMorpheus or empty_table
	if not self.traits.Child and #wonder>0 and wonder[1].working then
		local count = 0
		for id, _ in pairs(self.traits) do
			local trait = TraitPresets[id]
			if trait and trait.show_in_traits_ui then
				count = count + 1
			end	
		end
		if count<5 and self:Random(100)<=g_Consts.ProjectMorphiousPositiveTraitChance then
			-- add positive trait
			wonder[1]:AddTrait(self)
		end
	end

	self:PopAndCallDestructor()
end

function Colonist:IsDying()
	return not IsValid(self) or self.dying
end

function Colonist:IsTouristReadyToGoHome()
	return self.traits.Tourist and self.sols > g_Consts.TouristSolsOnMarsMin
end

function Colonist:IsTouristOverStaying()
	return self.traits.Tourist and self.sols > g_Consts.TouristSolsOnMarsMax
end

-- can change worker command, workplace, residence
-- when te colonist is not dying and not leaving mars
-- LeavingMars command can no tbe interrupted except by Die, so add this check to all other places
function Colonist:CanChangeCommand()
	return IsValid(self) and not self:IsDying() and not self:IsTransported() and not self.leaving and not self.disappeared
end

Colonist.IsDead = Colonist.IsDying

function Colonist:IsWorking()
	return self.command == "WorkCycle"
end

function Colonist:IsInWorkCommand()
	return not self:IsDying() and (self.command == "Work" or self.command == "WorkCycle")
end

function Colonist:CanTrain()
	if self.traits.Tourist then return end	
	return self:CanChangeCommand()
end

local function _IsWorkStatusOk(traits, status_effects)
	return (not traits.Senior or g_SeniorsCanWork)
		and not traits.Child
		and not traits.Tourist
		and not status_effects.StatusEffect_Earthsick
end

-- can be employed; colonists for which this returns false should quit their jobs
function Colonist:CanWork()
	local traits = self.traits
	local status_effects = self.status_effects
	return 	
		self:CanChangeCommand()
		and (not traits.Senior or g_SeniorsCanWork)
		and not traits.Child
		and not traits.Tourist
		and (traits.Fit or not (self.stat_health < g_Consts.LowStatLevel))
		and not status_effects.StatusEffect_Earthsick
		and not status_effects.StatusEffect_StressedOut
		and not status_effects.StatusEffect_UnableToWork
end

function Colonist:IsTemporaryIll()	
	local traits = self.traits
	local status_effects = self.status_effects	
	return 	
		_IsWorkStatusOk(traits, status_effects)
		and (not traits.Fit and (self.stat_health < g_Consts.LowStatLevel))
		and status_effects.StatusEffect_StressedOut		
		and self:CanChangeCommand()
end

function Colonist:Work()
	local bld = self.workplace
	if IsValid(bld) and self:EnterBuilding(bld) and bld == self.workplace then
		self:SetCommand("WorkCycle")
	end
	self:PlayState("idle", -1000)
end

function Colonist:StopMoving()
	-- we need the check when the domes are in open-air state and there aren't entrances
	self:SetOutsideEffects(not self.holder and not IsUnitInDome(self))	
end

local AmbientLifePlayChance = 100

function GetWorkPrg(bld)
	local chance = AmbientLifePlayChance
	if chance <= 0 or chance < 100 and bld:Random(100) >= chance then
		return
	end
	return PrgAmbientLife["Work"..bld.class] or PrgAmbientLife.WorkDefault
end

function GetVisitPrg(bld)
	local chance = AmbientLifePlayChance
	if chance <= 0 or chance < 100 and bld:Random(100) >= chance then
		return
	end
	return PrgAmbientLife["Visit"..bld.class] or PrgAmbientLife.VisitDefault
end

function Colonist:WorkCycle()
	local workplace = self.workplace
	if not IsValid(workplace) then
		return
	end
	workplace:StartWorkCycle(self)
	self:PushDestructor(function(self)
		local workplace = self.workplace
		if IsValid(workplace) then
			if self.traits.Idiot then
				if self:Random(100) < TraitPresets.Idiot.param then
					workplace:SetMalfunction()
				end
			end
			workplace:StopWorkCycle(self)
			if self.dome ~= workplace then
				self:ExitBuilding(self.holder)
			end
		end
	end)
	self:PlayPrg(GetWorkPrg(workplace), g_Consts.WorkingHours * const.HourDuration + self:Random(2*const.MinuteDuration), workplace)
	self:PopAndCallDestructor()
end

function Colonist:InterceptRogueMoveSleep(...)
	Unit.MoveSleep(self, ...)
	
	if not self.intercept_params then
		return
	end
	local drone = self.intercept_params.drone
	local dome = self.intercept_params.dome
	local dist = self.intercept_params.dist
	
	if not IsValid(drone) or drone:IsDead() or (dome and HexAxialDistance(drone, dome) > dist) then
		self:SetCommand("Idle")
	end
	
	if CanShootRogueDrone(self, drone, true) then
		if self:ShootDrone(drone) then
			self:SetCommand("Idle")
		end
	end
end

function Colonist:InterceptRogueDrone(drone, dome, dist, sent_by_station)
	local moving = false
	self:PushDestructor(function(self)
		if sent_by_station and dome and IsValid(drone) and drone.rogue_intercepted then
			drone.rogue_intercepted[dome] = nil
		end
		self.intercept_params = nil
		self:SetMoveAnim("moveWalk")
		self.MoveSleep = nil
	end)
	
	self.intercept_params = { drone = drone, dome = dome, dist = dist }
	self.MoveSleep = self.InterceptRogueMoveSleep
	self:SetMoveAnim("moveRun")
	
	if sent_by_station and dome then
		drone.rogue_intercepted = drone.rogue_intercepted or {}
		drone.rogue_intercepted[dome] = true
	end
	
	self:ExitHolder(drone)
	self:Goto(drone, 2*guim, 0)
	
	self:PopAndCallDestructor()
end

function Colonist:ShootDrone(drone)			
	self:Face(drone)
	self:SetAnim(1, "attackStart")
	Sleep(self:TimeToAnimEnd())
	self:SetAnim(1, "attackIdle")
	PlayFX("Shoot", "start", self, drone)
	Sleep(self:TimeToAnimEnd())
			
	local dead
	if not drone:IsDead() and self:Random(100) <= drone.rogue_shoot_chance then
		drone:SetCommand("Dead", "colonist")
		PlayFX("GetShot", "start", drone)
		dead = true
	end
	
	self:SetAnim(1, "attackEnd")
	Sleep(self:TimeToAnimEnd())
	
	return dead
end

function Colonist:AttackedByDrone(drone)
	self:Face(drone:GetPos())
	-- todo: play anim
	self:SetCommand("Die", "rogue drone")
end

-----------------------Residence, Rest -----------------------
function Colonist:IsHomeless()
	return not self.residence
end

function Colonist:UpdateHomelessLabels()
	local home = self.residence
	if IsValid(home) then
		self.city:RemoveFromLabel("Homeless", self)
		if self.dome then self.dome:RemoveFromLabel("Homeless",self) end
		self:Affect("StatusEffect_Homeless", false)
	elseif not self:IsDying() and not IsValid(self.reserved_residence) then
		self.city:AddToLabel("Homeless", self)
		if self.dome then self.dome:AddToLabel("Homeless", self) end
		self:Affect("StatusEffect_Homeless", "start")
	end	
end

function Colonist:SetResidence(home)
	--assert(not home or home:GetMap() == self:GetMap())
	home = IsValid(home) and home or false
	if self.residence == home then 
		return 
	end
	if self.residence then
		self.residence:RemoveResident(self)
	end
	if IsValid(home) then
		assert(not home.parent_dome or self.dome == home.parent_dome)
		home:AddResident(self)
	end	
	self.residence = home 
	self:UpdateHomelessLabels()
	RebuildInfopanel(self)
end

function Colonist:UpdateResidence()
	if not self:CanChangeCommand() then return end
	local home = self:CheckForcedResidence() or self.reserved_residence
	local invalid_home = not IsValid(home) or (home.parent_dome and home.parent_dome ~= self.dome)
	if invalid_home or not home.ui_working or not home:CanReserveResidence(self) then
		home = self.dome:ChooseResidence(self)
	end
	self:SetResidence(home)
end
---------------------------------------------------

function Colonist:CheckForcedDome()
	if not self.user_forced_dome then return end
	local forced_dome, forced_time = table.unpack(self.user_forced_dome)
	if ValidateBuilding(forced_dome) and GameTime() - forced_time < g_Consts.ForcedByUserLockTimeout then
		return forced_dome
	end
	self.user_forced_dome = nil
end

function Colonist:CheckForcedResidence()
	if not self.user_forced_residence then return end
	local residence, time = table.unpack(self.user_forced_residence)
	if ValidateBuilding(residence) and GameTime() - time < g_Consts.ForcedByUserLockTimeout then
		local dome = self:CheckForcedDome() or self.dome
		if residence.parent_dome == dome then
			return residence
		end
	end
	if residence then
		residence:CancelResidenceReservation(self)
	end
	self.user_forced_residence = nil
end

function Colonist:CheckForcedWorkplace()
	if not self.user_forced_workplace then return end
	local workplace, shift, time = table.unpack(self.user_forced_workplace)
	local remaining_time = g_Consts.ForcedByUserLockTimeout - (GameTime() - time)
	if remaining_time > 0 and ValidateBuilding(workplace) then
		local dome = self:CheckForcedDome() or self.dome
		local service_dome = workplace:CheckServicedDome(dome)
		if AreDomesConnected(service_dome, dome) then
			return workplace, shift, remaining_time
		end
	end
	self.user_forced_workplace = nil
end

---------------------------------------------------

function Colonist:SetOutsideVisuals(outside)
	if outside and GetAtmosphereBreathable(self:GetMap()) then
		outside = false
	end
	if outside and self:GetEntity() ~= self.inner_entity
	or not outside and self:GetEntity() == self.inner_entity then
		return
	end
	local entity = outside and GetOutsideEntity(self.entity_gender, self.race, self.age_trait, self.traits) or self.inner_entity
	self:ChangeEntity(entity)
end

function Colonist:SetOutsideEffects(outside)
	if outside then
		if self.outside_start then
			return
		end
		self.outside_start = GameTime()
	else
		if not self.outside_start then
			return
		end
		self.outside_start = false
		self.dome_enter_fails = nil
		self.failed_domes = nil
		self:Affect("StatusEffect_Suffocating_Outside", false)
		self:Affect("StatusEffect_Dehydrated_Outside", false)
		if self.dome then
			self.dome:CheckConditions(self)
		end
	end
	self:CalcMoveAnim()
end

function Colonist:CalcMoveAnim()
	if self.outside_start and not GetAtmosphereBreathable(self:GetMap()) then
		self:SetMoveAnim("movePlanet")
		return
	end
	local status_effects = self.status_effects
	for _,effect in ipairs(StatusEffectsList) do
		if status_effects[effect] then
			local class = _G[effect]
			if class and class.move_anim then
				self:SetMoveAnim(class.move_anim)
				return
			end
		end
	end
	self:SetMoveAnim("moveWalk")
end

function Colonist:ChooseEntity()
	local is_outside = self:GetEntity() ~= self.inner_entity
	local inner_entity, ip_icon, pin_icon = GetSpecialistEntity(self.specialist, self.entity_gender, self.race, self.age_trait, self.traits)
	self.inner_entity = inner_entity
	self.infopanel_icon = ip_icon
	self.pin_icon = pin_icon
	self.ip_specialization_icon,self.pin_specialization_icon = self:GetSpecializationIcons()

	if is_outside then
		self:ChangeEntity(GetOutsideEntity(self.entity_gender, self.race, self.age_trait, self.traits))
	else
		self:ChangeEntity(inner_entity)
	end
end

function Colonist:SetSpecialization(specialist, init)
	-- if SetSpecizization is called instead of add trait, call add trait to add to all labels
	if not self.traits[specialist] then
		return self:AddTrait(specialist, init)
	end	
	
	self.city:RemoveFromLabel(self.specialist, self)
	if not init then
		self:RemoveTrait(self.specialist)
	end
	self.specialist = specialist or "none"
	self:ChooseEntity()

	self.city:AddToLabel(self.specialist, self)	
	--@@@msg NewSpecialist,colonist - fired when a colonist gains a specialization
	Msg("NewSpecialist", self)
end

-------------------------------------- Transport -----------------------------------------------

function FindTransportationModeToCommunity_BeforeTrains(community, pos, shuttles_available)
	-- dome to dome dist is cached, thus IsInWalkingDist is fast
	local can_walk, walk_distance = IsInWalkingDistDome(community, pos)
	if can_walk then
		return "walk", walk_distance
	elseif shuttles_available then
		return "shuttle", walk_distance -- walk_distance can safely be reused
	end
	return false
end

function FindTransportationModeToCommunity(community, pos, shuttles_available)
	local mode, walk_distance = FindTransportationModeToCommunity_BeforeTrains(community, pos, shuttles_available)
	if mode ~= "walk" then
		local s1, s2 = GetTransportRoute(pos, community)
		if not s1 then
			return mode, walk_distance
		end
		if IsKindOf(pos, "Building") then
			return s1:IsBuildingConnected(pos) and "train" or mode, walk_distance
		else
			return "train", walk_distance
		end
	end
	return mode, walk_distance
end

function Colonist:FindEmigrationCommunities(pos, need_work, eval_threshold, work_threshold, home_threshold, ignore_community)
	local communities = self.city.labels.Community or false
	if not communities then
		return empty_table
	end

	local traits = self.traits
	local eval = eval_threshold
	local work_available, home_available = work_threshold, home_threshold
	local shuttles_available = IsLRTransportAvailable(self.city)

	local best_matches = {}
	local beat_threshold = false

	for _, community in pairs(communities) do
		if community ~= ignore_community and community:CanVisit() and community:CanAcceptNewColonists() then
			local mode, mode_distance = FindTransportationModeToCommunity(community, pos, shuttles_available)
			if mode then
				local new_eval = community:GetScoreFor(traits)
				if new_eval >= Max(eval, 0) then
					local new_home_available = not community.overpopulated and community:HasFreeLivingSpaceFor(traits)
					if not home_available or new_home_available then -- if homeless, try changing community even if doesn't have living space available.
						local new_work_available = need_work and community:HasFreeWorkplacesAround(self)
						local better_home = not home_available and new_home_available
						local better_work = not work_available and new_work_available
						local better_home_work = better_home or (need_work and better_work)
						local better_eval = beat_threshold and new_eval >= eval or new_eval > eval
						if better_eval or better_home_work then
							beat_threshold = true
							if new_eval > eval or better_home_work then
								best_matches = {}
								eval = new_eval
								work_available = new_work_available
								home_available = new_home_available
							end

							best_matches[#best_matches + 1] = { community = community, mode_distance = mode_distance, mode = mode }
						end
					end
				end
			end
		end
	end

	return best_matches
end

function Colonist:PickEmigrationCommunity(candidates)
	if #candidates > 0 then
		-- Randomize matches in order to avoid moving all colonist to the first one that pass their criteria
		-- TODO: Filter based on mode and distance and/or travel time
		local pick = table.rand(candidates)
		return pick.community, pick.mode, pick.mode_distance
	else
		return false
	end	
end

function Colonist:FindEmigrationDome(current_dome)
	--check is forced by user to go to any dome
	local my_dome = self.dome
	local pos = current_dome or IsUnitInDome(self) or self:GetNavigationPos()
	local forced_dome = self:CheckForcedDome()
	if forced_dome then
		if forced_dome == my_dome then
			return
		end
		local mode, mode_dist = FindTransportationModeToCommunity(forced_dome, pos)
		return forced_dome, mode, mode_dist
	end
	local can_work = self:CanWork()
	local need_work = can_work and not IsValid(self.workplace) and not self.user_forced_workplace
	
	--check if match filters to its dome or any other dome
	local traits = self.traits
	local eval = -1
	local work_available, home_available
	if my_dome then
		if not my_dome.accept_colonists then
			-- quarantine, no one enters or leaves
			return
		end
		-- could stay only if the Dome is switched ON
		if my_dome.ui_working or GameTime() - my_dome.ui_working_changed < wait_dome_turned_off then
			eval = my_dome:GetScoreFor(traits)
			home_available = not self:IsHomeless() or my_dome:HasFreeLivingSpaceFor(traits)
			work_available = need_work and my_dome:HasFreeWorkplacesAround(self)
		end
	end

	local best_matches = self:FindEmigrationCommunities(pos, need_work, eval, work_available, home_available, my_dome)	
	return self:PickEmigrationCommunity(best_matches)
end

function Colonist:Goto(pos, ...)
	return Unit.Goto(self, pos, ...)
end

function Colonist:TransportByFoot(dest_dome, passage_path)
	assert(IsInWalkingDist(self, dest_dome))
	self.emigration_dome = dest_dome
	self:PushDestructor(function(self)
		self.emigration_dome = nil
	end)
	
	self:SetDome(dest_dome)
	
	if passage_path then
		--DbgDrawPassagePath(passage_path)
		-- try to lead the colonist through the dome passages if the domes are in the same network
		self:EnterBuilding(passage_path[1])
		for i=2,#passage_path do
			self:EnterBuilding(passage_path[i])
		end
	end

	self:EnterBuilding(dest_dome)
	self:PopAndCallDestructor()
end

function IsTransportAvailableBetween(source_dome, dest_dome)
	if not IsValid(dest_dome) or not IsValid(source_dome) or dest_dome == source_dome then
		--invalid dest
		return false
	end
	return IsLRTransportAvailable(dest_dome.city)
end

function Colonist:IsTransported()
	local task = self.transport_task
	local shuttle = task and task.shuttle
	if IsValid(shuttle) and shuttle.transport_task == task and task.state == "transporting" then
		assert(self:GetParent() == shuttle)
		return true
	end
	if not g_CommandCenterOpen and self.transport_ticket and self.transport_ticket.stage == "Traveling" and not self.dying then
		return true
	end
	assert(self:GetParent() ~= shuttle)
end

function Colonist:IsWaitingTransport(shuttle)
	if not self:CanChangeCommand() then
		return
	end
	local task = self.transport_task
	if not task or task.state ~= "ready_for_pickup" then
		return
	end
	if not task.shuttle and not IsLRTransportAvailable(self.city) then
		return
	end
	return true
end

local working_anims = { "idle" }

function Colonist:WaitTransport()
	local transport_task = self.transport_task
	if transport_task then
		while self:IsTransported() do
			WaitWakeup(999)
		end
		local dest_dome = self.emigration_dome
		local source_dome = self.dome
		local state = transport_task.state
		if IsValid(dest_dome) and (state == "done" or state == "transporting" and IsInWalkingDist(self, dest_dome)) then
			self:SetDome(dest_dome)
		else
			if not IsValid(source_dome) or not IsInWalkingDist(self, source_dome) then
				self:SetDome(false)
			end
			self:CancelResidenceReservation()
		end
		transport_task:Cleanup()
	end
	self.emigration_dome = nil
end

function Colonist:Transport(dest_dome)
	assert(dest_dome)
	self.emigration_dome = dest_dome
	self:PushDestructor(self.WaitTransport)

	local pickup_pos = self:GetMap():GetPassablePointNearby(self.transport_task.source_landing_site[1], self.pfclass)
	if not self:ExitHolder() or not pickup_pos or not self:Goto(pickup_pos) and not self:IsCloser2D(pickup_pos, 10*guim) then
		--failed to reach landing site
		self:PopAndCallDestructor()
		return
	end
	
	--reached landing site.
	self.transport_task.state = "ready_for_pickup"
	
	if self.transport_task.shuttle then
		Wakeup(self.transport_task.shuttle.command_thread) --wake the shuttle if it's already waiting for us.
	end
	
	if not IsValid(self) or not IsLRTransportAvailable(self.city) then --no shuttles to exec request
		self:PopAndCallDestructor()
		return
	end

	--play anims while we wait.
	local count = #working_anims
	local idx = 0
	local max_wait = const.ColonistMaxWaitShuttlePickupTimeMs
	local start_wait_ts = GameTime()
	-- wait to be picked up
	while self:IsWaitingTransport() and GameTime() - start_wait_ts < max_wait do
		self:PlayState(working_anims[idx + 1])
		idx = (idx + 1) % count
	end
	self.transport_task.source_dome = self.dome
	self.transport_task.dest_dome = dest_dome
	self:PopAndCallDestructor()
end

function Colonist:ShowAttachedSigns(shown)
	self.status_effect_sign_visible = shown
	local visible = shown and g_SignsVisible
	self:ForEachAttach("UnitSign", CObject.SetVisible, visible)
end

function Colonist:OnSelected()
	local oldSign = self.status_effect_sign and g_Classes[self.status_effect_sign].sign
	if oldSign and (self:CountAttaches(oldSign) > 0) then
		self:DestroyAttaches(oldSign)
	end
	SelectionArrowAdd(self)
end

function Colonist:OnInteractionModeChanged(old, new)
	if old and not new then
		CloseAllDomes()
	elseif new and not old then
		OpenAllDomes()
	end
	InteractionController.OnInteractionModeChanged(self, old, new)
end

function Colonist:ToggleInteraction()
	if not self:CanChangeCommand() then 
		return 
	end
	if self.interaction_mode ~= "assign_to_bld" then
		self:SetInteractionState("assign_to_bld")
	else
		self:SetInteractionState(false)
	end
end

function Colonist:ToggleInteraction_Update(button)
	button:SetEnabled(self:CanChangeCommand()and not self.traits.Renegade)
	local to_mode = self.interaction_mode ~= "assign_to_bld"
	button:SetIcon(to_mode and "UI/IconsRemaster/IPButtons/assign_residence.tga" or "UI/IconsRemaster/IPButtons/cancel.tga")
	button:SetRolloverImageColor(to_mode and "blue" or "green")
	button:SetRolloverTitle(T(8758, "Assign to Building"))
	button:SetRolloverText(T(8759, "Assign this Colonist to a residence, workplace or training building. The Colonist will not change assignment for the next 5 Sols. If the target building is in another Dome located far away, a shuttle may be needed to reach it."))
	local shortcuts = GetShortcuts("actionAssignToBuilding")
	local hint = ""
	if shortcuts and (shortcuts[1] or shortcuts[2]) then
		hint = T(10924, " / <em><ShortcutName('actionAssignToBuilding', 'keyboard')></em>")
	end
	button:SetRolloverHint(to_mode and T{10925, "<left_click><hint> Select target mode", hint = hint} or T(7510, "<left_click> on target to select it  <right_click> Cancel"))
	button:SetRolloverHintGamepad(to_mode and T(7511, "<ButtonA> Select target mode") or T(7512, "<ButtonA> Cancel"))
end

function Colonist:GetUIBirthplace()
	local nation = table.find_value(Nations, "value", self.birthplace)
	return nation and (nation.flag and "<image "..nation.flag.." 1400>" or nation.text) or ""
end

function Colonist:GetUIDeathReason()
	return DeathReasons[self.dying_reason]
end

function Colonist:GetUIInfo(remove_descr)
	local remove_descr = remove_descr or false
	local t = {
		T(4354, "Colonists are required to operate Dome buildings.<newline>"),
		T{4355, "Sols on Mars<right><sols>", self},
		T{4356, "Sex<right><Gender>", self},
		T{4357, "Birthplace<right><UIBirthplace>", self}
	}
	if remove_descr then
		table.remove(t, 1)
	end
	return table.concat(t, "<newline><left>")
end

function Colonist:GetMoraleAdjustmentDescriptions()
	if ObjectIsInEnvironment(self, "Underground") and g_Consts.LackOfLight_Morale < 0 then
		return { T{14341, "<green>Mole people love the underground! +<morale_boost> (Morale)</green>", morale_boost = -g_Consts.LackOfLight_Morale / const.Scale.Stat} }
	end
end

function Colonist:UIStatUpdate(win, stat)
	local def = ColonistStat[stat]
	win:SetIcon(def.icon)
	if stat == "Morale" then
		local renegade = self.traits.Renegade
		win:SetTitle(renegade and T(4368, "Renegade") or "")
		win.idBar:SetVisible(not renegade)
	end
	if stat == "Satisfaction" then
		win:SetVisible(self.traits.Tourist)
	end
	local v = self:GetProperty(stat)
	win.idBar:SetProgress(v)
	local low = g_Consts.LowStatLevel / const.Scale.Stat
	local high = g_Consts.HighStatLevel / const.Scale.Stat
	local image = "UI/InfopanelRemaster/pb_green.tga"
	if v < low then
		image = "UI/InfopanelRemaster/pb_red.tga"
	elseif v < high then
		image = "UI/InfopanelRemaster/pb_yellow.tga"
	end
	win.idBar.idProgress:SetProgressImage(image)

	win.GetRolloverTitle = function(self)
		local obj = self.context
		if stat == "Morale" and obj.traits.Renegade then
			return T(4368, "Renegade")
		end
		return ColonistStat[stat].text
	end
	
	win.GetRolloverTitleRight = function(self)
		local obj = self.context
		if stat == "Morale" and obj.traits.Renegade then
			return ""
		end
		return Untranslated(obj:GetProperty(stat))
	end
	
	win.GetRolloverText = function(self)
		local obj = self.context
		local def = ColonistStat[stat]
		local texts
		if stat == "Morale"  and obj.traits.Renegade then
			return T(7781, "Citizens with low morale may become Renegades. Their performance is decreased by 50 at all jobs and they can cause crime events when there are not enough Security Stations in the Dome.")
		elseif stat == "Morale" then
			-- mirror logic in UpdateMorale because Morale does not have a log
			local low = g_Consts.LowStatLevel / const.Scale.Stat
			local high = g_Consts.HighStatLevel / const.Scale.Stat
			for _, stat in ipairs(ColonistStatList) do 
				if stat=="Health" and obj:IsDead() then
				elseif stat ~= "Morale" and stat ~= "Satisfaction" then
					local value = obj:GetProperty(stat)
					if value < low or value >= high then
						texts = texts or {def.description, "", T(4370, "Effects:")}
						local sign,clr, close_clr, amount_text, reason_sign
						if value<low then
							sign =  Untranslated("-")
							clr =  TLookupTag("<red>")
							close_clr =  TLookupTag("</red>")
							amount_text = Untranslated("-")..g_Consts.LowStatMoraleEffect/const.Scale.Stat
							reason_sign = "-"
						else
							sign =  Untranslated("+")
							clr =  TLookupTag("<green>")
							close_clr =  TLookupTag("</green>")
							amount_text = Untranslated("+")..(g_Consts.HighStatMoraleEffect/const.Scale.Stat)
							reason_sign = "+"
						end
						texts[#texts + 1] = T{6936, "<clr><reason><close_clr>", close_clr = close_clr, reason = T{ColonistStatReasons[reason_sign .. stat], amount = amount_text}, clr = clr}
					end
				end
			end
			local morale_adjustment_descriptions = obj:GetMoraleAdjustmentDescriptions()
			if #morale_adjustment_descriptions > 0 then
				texts = texts or {def.description, "", T(4370, "Effects:")}
				table.iappend(texts, morale_adjustment_descriptions)
			end
			
			local morale_modifiers = obj.dome and obj.dome:GetMoraleModifiers() or empty_table
			if #morale_modifiers > 0 then
				texts = texts or {def.description, "", T(4370, "Effects:")}
				for _,morale_modifier in pairs(morale_modifiers) do
					local amount = morale_modifier.amount or morale_modifier.percent
					local color, close_color = color_tags(amount)
					local sign = amount>0 and Untranslated("+") or ""

					texts[#texts + 1] = T{6936, "<clr><reason><close_clr>",
						clr = color,close_clr = close_color,
						reason = T{13732, "<text> <amount>", text = morale_modifier.display_text, amount = (amount >=0 and Untranslated("+") or Untranslated("-"))..(amount/const.Scale.Stat)},
					}
				end
			end
			if IsKindOf(obj.workplace, "Workshop") and obj.fulfill_workshift_boost then	
				texts = texts or {def.description, "", T(4370, "Effects:")}
				texts[#texts + 1] = T{8803, "<green>Works in: <WorkplaceDisplayName> <amount></green>",obj, amount = Untranslated("+")..(g_Consts.WorkInWorkshopMoraleBoost/const.Scale.Stat)}
			end
			local trait_defs = TraitPresets
			local effects = obj.modifications and obj.modifications.base_morale or empty_table
			-- combine some effects
			local merged = {created = {}}
			for _, mod in ipairs(effects) do
				if mod.id == "Empath" or mod.id == "Saint" then
					merged[mod.id] = (merged[mod.id] or 0) + mod.amount
				end
			end
			local cap_count = 0 -- show first 20 lines 
			for _,mod in ipairs(effects) do
				local id = mod.id
				local trait_def = trait_defs[id]
				local amount = merged[mod.id] or mod.amount
				local created = merged[mod.id] and merged.created[mod.id]
				
				if cap_count >= 20 and (mod.display_text or trait_def) and (not created) then
					texts[#texts + 1] = Untranslated("...")
					break -- show first 20 lines 
				end	
				
				if not created then
					if mod.display_text then
						texts = texts or {def.description, "", T(4370, "Effects:")}
						texts[#texts + 1] = T{mod.display_text, amount = amount/stat_scale}
						cap_count = cap_count + 1
					end
					if trait_def then
						texts = texts or {def.description, "", T(4370, "Effects:")}
						local infopanel_text = trait_def.infopanel_effect_text
						local trait_text  = (infopanel_text == "") 
							  and T{4372, "Trait: <trait_name> <amount>", trait_name = trait_def.display_name,amount = amount/stat_scale}
								 or T{infopanel_text, amount = amount/stat_scale}										
						if amount > 0 then
							texts[#texts + 1] = T{4373, "<green><trait_text></green>", trait_text = trait_text}
						else
							texts[#texts + 1] = T{4374, "<red><trait_text></red>", trait_text = trait_text}
						end
						cap_count = cap_count + 1
						if merged[mod.id] then
							merged.created[mod.id] = true
						end
					end
					if IsKindOf(mod, "PropertyObject") and mod:HasMember("infopanel_text") or rawget(mod, "infopanel_text") then
						texts = texts or {def.description, "", T(4370, "Effects:")}
						texts[#texts + 1] = mod.infopanel_text
						cap_count = cap_count + 1
						if merged[mod.id] then
							merged.created[mod.id] = true
						end
					end
				end
			end
		else
			local log = obj[def.log] or empty_table
			local time = UIColony.day - 3
			texts = texts or {def.description, ""}	
			if stat == "Comfort" then
				local interests = GetInterests(obj)
				local int_names = {} 
				for i=1, #interests do
					int_names[#int_names+1] = GetInterestDisplayName(interests[i])													
				end
				texts[#texts + 1] = T{4375, "Interests: <em><list></em><newline>", list = TList(int_names)}
			end
			local title = false
			for i = 1, #log, 3 do
				if log[i] > time then
					local logged_time = log[i]
					local sol = log[i]
					local amount, reason = log[i + 1], log[i + 2]
					if reason then
						local is_another_dome = false
						if not IsT(reason) and string.find(reason, g_DiffDomeStrId) then
							reason = string.gsub(reason, g_DiffDomeStrId, "")
							is_another_dome = true
						end
						local reason_sign = type(reason) == "string" and ((amount > 0 and "+" or "-") .. reason) or reason		
						local color, close_clr =color_tags(amount)
						local amount_text = amount>0 and Untranslated("+"..(amount/stat_scale)) or (amount/stat_scale)
						local trait = TraitPresets[reason]
						local building = BuildingTemplates[reason]
						local reason_text = 
							ColonistStatReasons[reason_sign] and T{4380, "Sol <sol>: <clr><reason><close_clr>",close_clr = close_clr, clr = color, reason = T{ColonistStatReasons[reason_sign],amount = amount_text}, sol = sol}	
							or ColonistStatReasons[reason] and T{4380, "Sol <sol>: <clr><reason><close_clr>", close_clr = close_clr, clr = color, reason = T{ColonistStatReasons[reason], amount = amount_text}, sol = sol}	
							or is_another_dome and building and T{8760, "Sol <sol>: <clr>Visited <display_name> in a different dome <amount><close_clr>",close_clr = close_clr, amount = amount_text, clr = color, sol = sol, display_name = building.display_name}
							or not is_another_dome and building and T{4376, "Sol <sol>: <clr>Visited <display_name> <amount><close_clr>", close_clr = close_clr,amount = amount_text, clr = color, sol = sol, display_name = building.display_name}
							or trait and T{4378, "Sol <sol>: <clr>Trait <display_name> <amount><close_clr>", close_clr = close_clr,amount = amount_text, clr = color, sol = sol, display_name = trait.display_name}
							or  T{6937, "Sol <sol>: <clr><u(reason)><amount><close_clr>",close_clr = close_clr, clr = color, reason = reason,amount = amount_text, sol = sol}																							
						if not title then 
							texts[#texts + 1] = T(4382, "Log of recent changes:")
							title = true
						end	
						texts[#texts + 1] = reason_text
					end
				end
			end
		end
		return texts and table.concat(texts, "\n") or def.description
	end
end

function Colonist:GetUIWorkplaceLine()
	if self.workplace or self.last_workplace then
		return T(4362, "Workplace<right><h SelectWorkplace InfopanelSelect><em><WorkplaceDisplayName></em></h>")
	elseif self.traits["Tourist"] then
		return T(12762, "Enjoying their holiday (Tourist)")
	elseif self.traits["Child"] then
		return T(4364, "Outside the workforce (Child)")
	elseif self.traits["Senior"] and not g_SeniorsCanWork then
		return T(4365, "Outside the workforce (Senior)")
	elseif not self:CanWork() then 
		return T(6935, "Not looking for a job")
	else
		return T(4366, "Workplace<right>Unemployed")
	end
end

function Colonist:GetUITraitsLine(separator)
	local texts
	for trait_id in sorted_pairs(self.traits) do
		local trait = TraitPresets[trait_id]
		if trait and trait.show_in_traits_ui then
			texts = texts or {}
			if trait.rare or trait.id == "Tourist" then
				texts[#texts + 1] = T{7550, "<em><trait></em>", trait = trait.display_name}
			else
				texts[#texts + 1] = trait.display_name
			end
		end
	end
	return texts and (separator and table.concat(texts, separator) or TList(texts)) or T(7552, "No traits")
end

function Colonist:GetUITraitsList()
	return self:GetUITraitsLine("<newline>")
end

function Colonist:GetUIInterestsLine()
	local interests = GetInterests(self)
	local texts
	for _, interest in ipairs(interests) do
		texts = texts or {}
		texts[#texts + 1] = GetInterestDisplayName(interest)
	end
	return texts and TList(texts) or T(8935, "No interests")
end

function Colonist:GetUITraitsRollover()
	local texts = {
		T(4383, "Traits are the individual characteristics of the Colonists."),
	}
	for trait_id in sorted_pairs(self.traits) do
		local trait = TraitPresets[trait_id]
		if trait and trait.show_in_traits_ui then
			texts[#texts + 1] = T{4384, "<newline><em><trait></em>: <descr>", trait = trait.display_name, descr = trait.description}
		end
	end
	return table.concat(texts, "<newline>")
end

function Colonist:CanReachBuilding(bld)
	local my_slot = self:GetMapSlot()
	if my_slot ~= bld:GetMapSlot() then
		return false
	end
	local my_dome = self.dome
	my_dome = my_dome and my_dome:GetMapSlot() == my_slot and my_dome -- use self.dome only if on the same map
	--dome takes priority over position
	if GetTransportRoute(IsUnitInDome(self) or my_dome or self, bld) then
		return true
	end
	
	if my_dome ~= bld then
		local his_dome = bld.parent_dome
		local communities = self.city.labels.Community or empty_table
		his_dome = not his_dome and FindNearestObject(communities, bld) or his_dome

		if my_dome ~= his_dome and not IsInWalkingDist(my_dome or self:GetNavigationPos(), his_dome)
			and (not my_dome or not IsTransportAvailableBetween(my_dome, his_dome)) then
			return false
		end
	end
	return true
end

function Colonist:SetForcedDome(dome)
	assert(self.dome ~= dome,"Move to same dome")
	self.user_forced_dome = {dome, GameTime()}
	self:InterruptCommand() -- will "TryToEmigrate" once in "Idle"
end

function Colonist:CanInteractWithObject(obj, mode)
	if obj:HasMember("IsShroudedInRubble") and obj:IsShroudedInRubble() then
		return false, GetNotWorkingWarningText("ShroudedInRubble")
	end
	if mode == "assign_to_bld" or mode == false and not IsFocusInInfopanel() then
		if IsKindOf(obj, "Building") and ValidateBuilding(obj) then	
			local can, hint, go_to = obj:ColonistCanInteract(self)
			if IsKindOfClasses(obj, "TrainingBuilding", "Workplace", "Residence")
				and can and not IsInWalkingDist(obj, self:GetNavigationPos())
				then
				return can, hint.."\n"..T(9628, "<em>No Shuttle Available</em>"), go_to 
			end
			return can, hint, go_to
		end
	end
	return Unit.CanInteractWithObject(self, obj, mode)
end

function Colonist:InteractWithObject(obj, mode)
	local interacted
	if mode == "assign_to_bld" or mode == false and not IsFocusInInfopanel() then
		if IsKindOf(obj, "Building") and ValidateBuilding(obj) and obj:ColonistInteract(self) then
			interacted = true
		end
	end
	if interacted then
		self:SetInteractionState(false)
	end
end

function Colonist:CanBeControlled(mode)
	return mode ~= "move" and self:CanChangeCommand() and (MoveUnitsOnRightClick() or self.interaction_mode == "assign_to_bld")
end
-------------------------------------- UI -----------------------------------------------
function Colonist:GetSelectionArrow() 
	return self.status_effect_sign and 
			g_Classes[self.status_effect_sign].selection_arrow or 
			"SelectionArrow"
end

function Colonist:GetLogicalPos()  -- for hyperlinks
	if self.holder then
		return self.holder:GetPos()
	else
		return self:GetVisualPos()
	end
end

function Colonist:View()  -- for hyperlinks
	ViewObjectMars(self:GetLogicalPos())
end

function Colonist:Select(cycle_func)  -- for hyperlinks
	SelectObjWithCycle(self, cycle_func)
	ViewObjectMars(self:GetLogicalPos())
end

function Colonist:GetDefaultCycleFunc()
	return DomeCycle
end

function Colonist:SelectWorkplace()  -- for hyperlinks
	local bld = self.workplace or self.last_workplace
	if bld then bld:Select() end
end

function Colonist:SelectResidence()  -- for hyperlinks
	local bld = self.residence or self.last_residence
	if bld then bld:Select() end
end

function Colonist:SelectDome()  -- for hyperlinks
	local dome = self.dome
	if dome then dome:Select() end
end

function Colonist:SelectService()  -- for hyperlinks
	if self.assigned_to_service then self.assigned_to_service:Select() end
end

function Colonist:SelectEmigrationDome()  -- for hyperlinks
	if self.emigration_dome then self.emigration_dome:Select() end
end
function Colonist:GetWorkplaceDisplayName()  -- for hyperlinks
	local bld = self.workplace or self.last_workplace
	if bld then return bld:GetDisplayName() end
end

function Colonist:GetDomeDisplayName()  -- for hyperlinks
	local bld = self.dome
	if bld then return bld:GetDisplayName() end
	return T(6761, "None")
end

function Colonist:GetResidenceDisplayName()  -- for hyperlinks
	local bld = self.residence or self.last_residence
	if bld then return bld:GetDisplayName() end
	return T(7553, "Homeless")
end

function Colonist:GetServiceDisplayName()  -- for hyperlinks
	if self.assigned_to_service then return self.assigned_to_service:GetDisplayName() end
end

function Colonist:GetEmigrationDomeDisplayName()  -- for hyperlinks
	if self.emigration_dome then return self.emigration_dome:GetDisplayName() end
end

function Colonist:GetStatusEffects()
	if not self.status_effects or not next(self.status_effects) then 
		return
	end	
	local text = {}
	local effects = self.status_effects
	local sorted = table.keys(effects)
	table.sort(sorted, function(a, b) 
			local priority1 = g_Classes[a] and g_Classes[a].priority or -1
			local priority2 = g_Classes[b] and g_Classes[b].priority or -1
			return priority1>priority2 
		end)
	for i=1, #sorted do text[#text + 1] = g_Classes[sorted[i] ].display_name end
	return TList(text)
end

function Colonist:GetDescription()
	local description = self.traits and self.traits["Tourist"] and T(12763, "An excited Tourist, looking for a holiday experience that is out of this world.")
		or self.traits and self.traits["Child"] and T(4314, "One of the youngest residents of the Colony")
		or GetSpecialization(self.specialist).description
		or T(3849, "A brave citizen of Mars, ready to tame the final frontier.")
	if self.dying then 
		return IsT(self.dying_reason) and T{self.dying_reason,self} 
		or (DeathReasons[self.dying_reason] and T{4315, "The last remains of <em><u(name)></em>. Deceased.", self}) 
		or description
	end	
	return description
end

function Colonist:GetUIStatusLine()
	return T(4316, "Status<right><ui_command>")
end

function Colonist:GetUIIssueLineName()
	local issues = self:GetStatusEffects()
	if not issues then return "" end
	
	return T(103651128422, "<infopanel_red>Issues</infopanel_red>")
end
function Colonist:GetUIIssueLineValue()
	local issues = self:GetStatusEffects()
	if not issues then return "" end
	
	return T{327176298978, "<infopanel_red><issues></infopanel_red>", issues = issues}
end

function Colonist:GetPinDescription()
	local text = self:GetDescription()
	local traits = {}
	for id in pairs(self.traits) do
		local trait = TraitPresets[id]
		if trait and trait.show_in_traits_ui then
			traits[#traits+1] = trait.display_name
		end
	end
	local traits_text = next(traits) and T{7782, "<newline><nbsp><nbsp><em>Traits:</em> <traits_list>", traits_list = TList(traits)} or ""
	return text..traits_text
end

function Colonist:GetRenameInitText()
	return _InternalTranslate(Untranslated(self.name))
end

function Colonist:GetDisplayName()
	return Untranslated(self.name)
end

function Colonist:GetTitle()
	return self:GetDisplayName()
end

function Colonist:GetInfopanelIcon()
	return self.infopanel_icon
end

function Colonist:GetSpecializationIcons()
	local spec
	local traits = self.traits or {}
	if traits.Child or traits.Android then
		return ""
	end
	spec = ColonistClasses[self.specialist or "none"]
	if spec == "" then
		spec = "Colonist"
	end
	return string.format("UI/IconsRemaster/Colonists/IP/IP_%s_%s.tga", spec, self.entity_gender),
			string.format("UI/IconsRemaster/Colonists/Pin/%s_%s.tga",spec, self.entity_gender)
end

function Colonist:GetPinIcon()
	return self.pin_icon
end

function Colonist:GetAge()
	local data = const.ColonistAgeGroups[self.age_trait]
	return data.display_name
end

function Colonist:GetSpecialization()
	return GetSpecialization(self.specialist).display_name
end

function Colonist:GetWorkAssignmentRemaining()
	local workplace, shift, remaining_time = self:CheckForcedWorkplace()
	return remaining_time or 0
end

function Colonist:GetGender()
	return TraitPresets[self.gender] and TraitPresets[self.gender].display_name or T(77, "Unknown")
end

local ColonistCommands = {
	Abandoned = T(4318, "Seeking a Dome"),
	Arrive = T(4319, "Just arrived"),
	Die = T(4320, "Deceased"),
	Embark = T(4321, "On an expedition"),
	Idle = T(6929, "Idle"),
	MysteryDream = T(6930, "Dreaming"),
	Rest = T(4323, "Resting in <h SelectResidence InfopanelSelect><em><ResidenceDisplayName></em></h>"),
	RestHomeless = T(4324, "Resting (homeless)"),
	Roam = T(4325, "Free"),
	VisitService = T(4326, "Visiting <h SelectService InfopanelSelect><em><ServiceDisplayName></em></h>"),
	VisitNoTarget = T(4327, "Free time - no available Service to visit"),
	Unknown = T(4328, "Unknown"),
	Work = T(4329, "Going to work"),
	WorkCycle = T(4330, "Working in <h SelectWorkplace InfopanelSelect><em><WorkplaceDisplayName></em></h>"),
	WorkUnemployed = T(4331, "Free - unemployed"),
	WorkStressed =  T(4332, "This Colonist is too Stressed out to work. Give them some time to recover"),
	Transport =  T(4333, "Moving to a new Dome: <h SelectEmigrationDome InfopanelSelect><em><EmigrationDomeDisplayName></em></h>"),
	TransportByFoot = T(4333, "Moving to a new Dome: <h SelectEmigrationDome InfopanelSelect><em><EmigrationDomeDisplayName></em></h>"),
	LeavingMars = T(4334, "Leaving the Colony"),
	
	GoingTo = T(4335, "Going to <h SelectWorkplace InfopanelSelect><em><WorkplaceDisplayName></em></h>"),
	StudyingIn = T(4336, "Studying in <h SelectWorkplace InfopanelSelect><em><WorkplaceDisplayName></em></h>"),
	TreatedIn = T(4337, "Treated in <h SelectWorkplace InfopanelSelect><em><WorkplaceDisplayName></em></h>"),
	SafeMode = T(4338, "Safe Mode"),

	GoToStation = T(14428, "Taking the Train from <h SelectTravelSrcStation InfopanelSelect><em><TravelSrcStation></em></h>\n<nbsp><nbsp>Destination: <h SelectTravelDestination InfopanelSelect><em><TravelDestination></em></h>\n<nbsp><nbsp>Traveling for <TravelTimeInHours> hours"),
	WaitForTransport = T(14429, "Waiting for train at <h SelectTravelSrcStation InfopanelSelect><em><TravelSrcStation></em></h>\n<nbsp><nbsp>Destination: <h SelectTravelDestination InfopanelSelect><em><TravelDestination></em></h>\n<nbsp><nbsp>Traveling for <TravelTimeInHours> hours"),
	BoardVehicle = T(14430, "Taking the Train to <h SelectTravelDstStation InfopanelSelect><em><TravelDstStation></em></h>\n<nbsp><nbsp>Destination: <h SelectTravelDestination InfopanelSelect><em><TravelDestination></em></h>\n<nbsp><nbsp>Traveling for <TravelTimeInHours> hours"),
	MigrateByTrain = T(14431, "Traveling to a new home from <h SelectTravelSrcStation InfopanelSelect><em><TravelSrcStation></em></h>\n<nbsp><nbsp>Destination: <h SelectTravelDestination InfopanelSelect><em><TravelDestination></em></h>\n<nbsp><nbsp>Traveling for <TravelTimeInHours> hours"),
}

local TransportCommands = {
	GoToStation = true,
	WaitForTransport = true,
	BoardVehicle = true,
	MigrateByTrain = true,
}

function Colonist:Getui_command()
	local tcommand = ColonistCommands[self.command]
	if self.dreaming then
		return ColonistCommands["MysteryDream"]
	elseif (self.command == "Transport" or self.command == "TransportByFoot") and self.emigration_dome then 	
		return tcommand
	elseif TransportCommands[self.command] then
		return tcommand
	elseif self:IsInWorkCommand() then
		if self.status_effects.StatusEffect_StressedOut then 
			return ColonistCommands["WorkStressed"]
		elseif not self.workplace then                      
			return ColonistCommands["WorkUnemployed"]
		elseif IsKindOf(self.workplace, "TrainingBuilding") then
			if self.command == "Work" then
				return ColonistCommands["GoingTo"]
			else--if self.command == "WorkCycle" then
				if IsKindOf(self.workplace, "SanatoriumBase") then
					return  ColonistCommands["TreatedIn"]
				else
					return ColonistCommands["StudyingIn"]
				end
			end
		else
			return tcommand 
		end
	elseif self.command == "Rest" then 
		return not self.residence and ColonistCommands["RestHomeless"] or tcommand 
	elseif self.command == "VisitService" then
		return not self.assigned_to_service and ColonistCommands["VisitNoTarget"] or tcommand
	else
		return tcommand or ColonistCommands["Unknown"]
	end
end

----
function GetRareTraitChance(unit)
	local city = unit and unit.city or MainCity
	local rare_chance_mod
	
	if city and city.colony:IsTechResearched("GeneSelection") then
		local def = TechDef.GeneSelection
		rare_chance_mod = def.param1
	end
	return rare_chance_mod
end	

function GenerateTraits(unit, newborn, max, params)
	local traits = unit and table.copy(unit.traits) or {}
	local new_traits = {}
	if not newborn then
		local traits_count = Random(1,max or g_Consts.MaxColonistTraitsToGenerate, "Trait")	
		local nonerare, rare = {},{}
		
		local rare_chance_mod = GetRareTraitChance(unit)
		for i=1,traits_count do
			-- rare and none rare are changed after execution
			local trait = GetRandomTrait(traits, nonerare, rare, nil, "base", rare_chance_mod, params)
			traits[trait] = true
			new_traits[trait] = true
		end
	end
	
	local sponsor_trait = GetMissionSponsor().trait
	if sponsor_trait ~= "" and not traits[sponsor_trait] then
		new_traits[sponsor_trait] = true
	end
	
	return new_traits
end

function GenerateColonistData(city, age_trait, backstory, params, dome)
	city = city or MainCity
	-- birthplace and age	
	local martianborn = backstory == "martianborn" or false
	local newborn = age_trait=="Child"	
	local birthplace, age 
	if newborn and martianborn then
		birthplace = "Mars"
		age_trait = "Child"
		age = 0
	else	
		local sponsor_id = params and params.sponsor or g_CurrentMissionParams.idMissionSponsor
		local sponsor_nations = GetSponsorNations(sponsor_id)
		if #sponsor_nations <= 0 then
			sponsor_nations = GetSponsorNations("IMM")
		end
		birthplace = martianborn and "Mars" or GetWeightedRandNation(sponsor_nations) or "Mars"
		
		local trait_age_el = table.weighted_rand(const.ApplicantsWeights, function(el) return el[2] end)
		local start_age = age_trait
		age_trait = age_trait or trait_age_el and trait_age_el[1]or "Adult"		
		local data = const.ColonistAgeGroups[age_trait]
		local next_trait = data.next_agegroup
		if start_age then
			age = data.min
		else
			age = Random(data.min, next_trait and const.ColonistAgeGroups[next_trait].min-2 or Colonist.death_age-2, "age")	
		end
	end
	-- traits
	local traits =  params and params.no_traits and {} or GenerateTraits({city = city, traits = {Martianborn = (not not martianborn or newborn)}}, age_trait=="Child", false,  params)
	traits[birthplace] = true
	traits["Martianborn"] = not not martianborn or nil
	traits[age_trait]  = true
	--gender	
	local rand
	local gender, entity_gender 
	if params then
		gender, entity_gender = params.gender, params.entity_gender 
	end	
	if not gender or not entity_gender then
		rand = Random(1, 100)
		if rand<=g_Consts.Other_gender_chance then
			entity_gender = Random(1, 100) <= 50 and "Male" or "Female"
			gender = "OtherGender"
		else
			gender = rand <= 50 and "Male" or "Female"
			entity_gender = gender
		end	
	end
	
	traits[gender] = true
	
	-- specialist
	local specialist = "none"
	if not (newborn or params and params.no_specialization) then
		if Random(0, 100) > g_Consts.unskilled_arrival_chance then
			local spec_weights = table.map(ColonistSpecializationList, function(spec) return { spec, g_Consts[spec .. "_arrival_chance"] } end)
			specialist = table.weighted_rand(spec_weights, 2)[1]
		end
	end
	traits[specialist] = true	
	

	local colonist  = {
		city = city,
		traits = traits, 
		gender = gender,
		entity_gender = entity_gender,
		specialist = specialist,
		age_trait = age_trait,
		age =  age,
		birthplace = birthplace,
		race = 1 + AsyncRand(5),
	}
	NameUnit(colonist)	
	InitFactionStandings(colonist)
	return colonist
end
--[[
function Colonist:Getui_control_hint()
	return GetUnitControlInteractionHint(self, T{4339, "<UnitMoveControl()>: Move"} ,T{4340, "No available interaction"})
end
--]]
local hour_duration = const.HourDuration
local hours_per_day = const.HoursPerDay
local before_start_first_shift = (const.DefaultWorkshifts[1][1] + const.HoursPerDay - 1) % const.HoursPerDay

-- set to true when the tech "MartianbornStrength" is researched
GameVar("g_MartianbornStrength", false)

local unique_disaster_dust_storm_number = 4561
local unique_disaster_cold_wave_number = 7403

function Colonist:HourlyUpdate(t, hour)
	if hour == before_start_first_shift then
		self:DailyUpdate()
	end
	local status_effects = self.status_effects
	if next(status_effects) then
		-- highest-priority status effects tick last
		for i = #StatusEffectsList,1,-1 do
			local effect = StatusEffectsList[i]
			local start = status_effects[effect]
			if start then
				local class = _G[effect]
				if class then
					local h = (t - start) / hour_duration
					if h % hours_per_day == 0 then
						class:DailyUpdate(self, start, h)
					end
					class:HourlyUpdate(self, start, h)
				end
			end
		end
	end
	
	local traits = self.traits
	
	local coward_factor = traits.Coward and 2 or 1
	if not (g_MartianbornStrength and traits.Martianborn) then
		local decrease_percent = self.dome and self.dome:GetDamageDecrease() or 0
		
		if HasColdWave(self:GetMap()) then
			local damage = g_Consts.ColdWaveSanityDamage * coward_factor 
			damage = damage - MulDivRound(damage, decrease_percent, 100)
			
			local unique_seed = self.handle + unique_disaster_cold_wave_number --unique number per unit per disaster
			damage = MulDivRound(damage, 60 + BraidRandom(unique_seed, 100), 100)	

			self:ChangeSanity(-damage, decrease_percent>0 and "cold wave with securitystation" or "cold wave")
		end
		
		if HasDustStorm(self:GetMap()) then
			local damage = g_Consts.DustStormSanityDamage * coward_factor 
			damage = damage - MulDivRound(damage, decrease_percent, 100)
			
			local unique_seed = self.handle + unique_disaster_dust_storm_number --unique number per unit per disaster
			damage = MulDivRound(damage, 60 + BraidRandom(unique_seed, 100), 100)	

			self:ChangeSanity(-damage, decrease_percent>0 and "dust storm with securitystation" or "dust storm")
		end
	end

	if g_MysteryDream and (traits.Dreamer or traits.DreamerPostMystery) then
		local damage = g_Consts.MysteryDreamSanityDamage * coward_factor
		self:ChangeSanity(-damage, "dream")			
	end
	
	if self.outside_start then
		local outside_time = t - self.outside_start
		if outside_time >= g_Consts.OxygenMaxOutsideTime and not GetAtmosphereBreathable(self:GetMap()) then
			self:Affect("StatusEffect_Suffocating_Outside", "start", nil, "force")
		end
		if outside_time >= g_Consts.WaterMaxOutsideTime then
			self:Affect("StatusEffect_Dehydrated_Outside", "start", nil, "force")
		end
	else
		local dome = self.dome
		if dome then
			dome:CheckConditions(self, t)
		end
	end
end

function Colonist:GetFoodConsumptionPerVisit()
	return g_Consts.eat_food_per_visit
end

function Colonist:GetEatPerVisit()
	local eat_per_visit = self:GetFoodConsumptionPerVisit()
	if self.traits.Glutton then
		eat_per_visit = 2 * eat_per_visit
	end
	if DayStart - self.last_meal > const.DayDuration then -- if we have not eaten for more than a day
		eat_per_visit = 2 * eat_per_visit
	end
	
	return eat_per_visit
end

function Colonist:Eat(max_amount)
	local eat_per_visit = self:GetEatPerVisit()
	if max_amount < eat_per_visit then
		return 0
	end
	
	self.last_meal = DayStart
	self:Affect("StatusEffect_Starving")
	return eat_per_visit
end

function Colonist:GetHealth()
	return self.stat_health / stat_scale
end

function Colonist:AddToLog(log, amount, reason)
	local sol = UIColony.day
	for i = #log - 2, 1, -3 do
		local logsol = log[i]
		if sol>logsol then
			break
		end
		local logreason = log[i+2]
		if sol==logsol 
			and (IsT(reason) and IsT(logreason) and _InternalTranslate(reason)==_InternalTranslate(logreason) 
				  or type(reason)== "string" and type(logreason)=="string" and reason==logreason
				  )
		then
			log[i+1] = log[i+1] + amount
			return 
		end
	end
	
	local i = #log + 1
	log[i] = sol
	log[i+1] = amount or 0
	log[i+2] = reason or false
end

function Colonist:ChangeHealth(amount, reason)
	if amount == 0 then return end
	local min_stat = 0
	if IsGameRuleActive("IronColonists") then
		-- colonists can never lose health or sanity below 50
		min_stat = 50 * stat_scale
	end
	local old_value = self.stat_health
	local new_value = Clamp(old_value + amount, min_stat, max_stat)
	self.stat_health = new_value
	self:AddToLog(self.log_health, amount, reason)
	if new_value == 0 and not self:IsDying() then
		self:SetCommand("Die", reason)		
	else
		self:UpdateMorale()
		self:UpdateSatisfaction("health", old_value, new_value, g_Consts.SatisfactionHighStatBonus, g_Consts.SatisfactionPerfectStatBonus)
	end
	if reason then
		self:UpdateEmploymentLabels()-- update unemployed stat
	end
end

function Colonist:GetSanity()
	return self.stat_sanity / stat_scale
end

function Colonist:ChangeSanity(amount, reason)
	if amount == 0 then return end
	local traits = self.traits
	if amount < 0 and traits.Composed then
		amount = amount / 2
	end
	local min_stat = 0
	if IsGameRuleActive("IronColonists") then
		-- colonists can never lose health or sanity below 50
		min_stat = 50 * stat_scale
	end
	local old_value = self.stat_sanity
	local new_value = Clamp(old_value + amount, min_stat, max_stat)
	self.stat_sanity = new_value
	self:AddToLog(self.log_sanity, amount, reason)
	self:UpdateMorale()
	self:UpdateSatisfaction("sanity", old_value, new_value, g_Consts.SatisfactionHighStatBonus, g_Consts.SatisfactionPerfectStatBonus)
end

function Colonist:GetComfort()
	return self.stat_comfort / stat_scale
end

function Colonist:ChangeComfort(amount, reason)
	if amount == 0 then return end
	local old_value = self.stat_comfort
	local new_value = Clamp(old_value + amount, 0, max_stat)
	self.stat_comfort = new_value
	self:AddToLog(self.log_comfort, amount, reason)
	g_TotalColonistComfort = g_TotalColonistComfort - old_value/stat_scale + new_value/stat_scale
	self:UpdateMorale()
	self:UpdateSatisfaction("comfort", old_value, new_value, g_Consts.SatisfactionHighComfortBonus, g_Consts.SatisfactionPerfectComfortBonus)
	local become_earthsick
	if new_value <= g_Consts.MinEarthSickComfort then
		local traits = self.traits
		if not traits.Martianborn and not traits.Refugee
			and GetMissionSponsor().id ~= "IMM"
			and not IsGameRuleActive("IronColonists") 
		then
			local gt = GameTime()
			local cooldown = self.earthsick_cooldown
			-- do we have earthsick immunity on a cooldown?
			if not cooldown or gt > cooldown then
				local law = ActiveLaws.Policy_Earthsick_Discourage
				-- if the law is active, roll for immunity
				if law and self:Random(100) < law:GetParameterValue("discourage_chance") then
					-- earthsick immunity for a few days
					self.earthsick_cooldown = gt + law:GetParameterValue("discourage_cooldown_days") * const.DayDuration
				else
					-- actually become earthsick
					self:Affect("StatusEffect_Earthsick", "start")
					if HintsEnabled then
						HintTrigger("HintEarthsick")
					end
					self.earthsick_cooldown = false
				end
			end
		end
	end
	if new_value >= g_Consts.HighStatLevel then
		if self.status_effects.StatusEffect_Earthsick then
			self:Affect("StatusEffect_Earthsick", false)
		end
	end
	if old_value >= g_Consts.HighStatLevel and new_value <= g_Consts.HighStatLevel then
		UIColony.city_labels:RemoveFromLabel("ColonistHighComfort", self)
	end	
	if old_value<= g_Consts.HighStatLevel and new_value>= g_Consts.HighStatLevel then	
		UIColony.city_labels:AddToLabel("ColonistHighComfort", self)
	end
end

-- function Colonist:ChangeMorale() -- Morale is handled through UpdateMorale()

function Colonist:GetMorale()
	return Clamp(self.stat_morale, 0, max_stat) / stat_scale
end

function Colonist:ChangeSatisfaction(amount, reason)
	if amount > 0 then
		if self.sols > g_Consts.TouristSolsOnMarsMin and self.sols <= g_Consts.TouristSolsOnMarsMax then
			amount = DivRound(amount, 2)
		elseif self.sols >= g_Consts.TouristSolsOnMarsMax then
			 amount = 0
		end
	end
	if amount == 0 then return end
	local old_value = self.stat_satisfaction
	local new_value = Clamp(old_value + amount, 0, max_stat)
	self.stat_satisfaction = new_value
	self:AddToLog(self.log_satisfaction, amount, reason)
end

function Colonist:GetSatisfaction()
	return self.stat_satisfaction / stat_scale
end

function Colonist:OnModifiableValueChanged(prop)
	if prop == "base_morale" then
		self:UpdateMorale()
	end
end

-- set to TechDef[tech_id] when the tech "Vocation-Oriented Society" is researched
GameVar("g_VocationOrientedSociety", false)

function Colonist:IsMoraleMax()
	return self.stat_health >= max_stat and
		self.stat_sanity >= max_stat and
		self.stat_comfort >= max_stat and
		self.stat_morale >= max_stat
end

function Colonist:GetMoraleAdjustment()
	return ObjectIsInEnvironment(self, "Underground") and -g_Consts.LackOfLight_Morale or 0
end

function Colonist:UpdateMorale()
	if self:IsDead() then return end
	local old_value = self.stat_morale
	local new_value = self.base_morale
	local high_stat_threshold = g_Consts.HighStatLevel
	local low_stat_threshold = g_Consts.LowStatLevel
	local low_stat_morale_effect = g_Consts.LowStatMoraleEffect
	local high_stat_morale_effect = g_Consts.HighStatMoraleEffect
	if self.stat_health >= high_stat_threshold then 
		new_value = new_value + high_stat_morale_effect
	elseif self.stat_health < low_stat_threshold then 
		new_value = new_value - low_stat_morale_effect 
	end
	if self.stat_sanity >= high_stat_threshold then 
		new_value = new_value + high_stat_morale_effect 
	end
	if self.stat_sanity < low_stat_threshold then 
		new_value = new_value - low_stat_morale_effect 
	end
	-- remove for comfort policy to work
	--if self.stat_comfort >= high_stat_threshold then 
	--	new_value = new_value + high_stat_morale_effect
	--end
	if self.stat_comfort < low_stat_threshold then 
		new_value = new_value - low_stat_morale_effect 
	end
	
	if self.dome then
		new_value = new_value + self.dome:GetMoraleBonus(self)
	end

	if IsKindOf(self.workplace, "Workshop") and self.fulfill_workshift_boost then
		new_value = new_value + g_Consts.WorkInWorkshopMoraleBoost
	end
	
	new_value = new_value + self:GetMoraleAdjustment()
	
	self.stat_morale = new_value
	self:UpdateSatisfaction("morale", old_value, new_value, g_Consts.SatisfactionHighStatBonus, g_Consts.SatisfactionPerfectStatBonus)
	
	local performance = 50 + 100*Clamp(new_value, 0, max_stat)/max_stat

	if self.traits and self.traits.Enthusiast and new_value >= high_stat_threshold then
		performance = performance + TraitPresets.Enthusiast.param 
	elseif self.traits and self.traits.Melancholic and new_value < low_stat_threshold then
		performance = performance - TraitPresets.Melancholic.param
	end
	if new_value >= high_stat_threshold and
		self.stat_health >= high_stat_threshold and
		self.stat_sanity >= high_stat_threshold and
		self.stat_comfort >= high_stat_threshold then
		if g_VocationOrientedSociety then
			performance = performance + TechDef["Vocation-Oriented Society"].param1
		end
	end
	self:SetBase("performance", performance)
	Msg("MoraleChanged", self)
end

function Colonist:UpdateSatisfaction(stat, old_value, new_value, high_stat_bonus, perfect_stat_bonus)
	if not self.traits.Tourist or self:IsDead() then return end
	
	old_value = old_value / stat_scale
	new_value = new_value / stat_scale
	local low = g_Consts.LowStatLevel / stat_scale
	local high = g_Consts.HighStatLevel / stat_scale
	
	-- Low stat
	if new_value >= low and new_value < high and old_value < low then
		self:ChangeSatisfaction(g_Consts.SatisfactionLowStatPenalty * stat_scale, "+low " .. stat)
	elseif new_value < low and old_value >= low then
		self:ChangeSatisfaction(-g_Consts.SatisfactionLowStatPenalty * stat_scale, "-low " .. stat)
	end
	-- High stat
	if new_value >= high and new_value < 100 and old_value < high then
		self:ChangeSatisfaction(high_stat_bonus * stat_scale, "+high " .. stat)
	elseif new_value < high and old_value >= high then
		self:ChangeSatisfaction(-high_stat_bonus * stat_scale, "-high " .. stat)
	end
	-- Perfect stat
	if new_value == 100 and old_value < 100 then
		self:ChangeSatisfaction(perfect_stat_bonus * stat_scale, "+perfect " .. stat)
	elseif new_value < 100 and old_value == 100 then
		self:ChangeSatisfaction(-perfect_stat_bonus * stat_scale, "-perfect " .. stat)
	end
end

local ChangeMembers = {
	Health = "ChangeHealth",
	Sanity = "ChangeSanity",
	Comfort = "ChangeComfort",
--	Morale = "ChangeMorale",   -- intentionally removed from this list, as it is meant to be changed via modifiers or in UpdateMorale only
	Satisfaction = "ChangeSatisfaction"
}

local GetMembers = {
	Health = "stat_health",
	Sanity = "stat_sanity",
	Comfort = "stat_comfort",
	Morale = "stat_morale",
	Satisfaction = "stat_satisfaction",
}

function Colonist:GetStat(stat)
	return self[GetMembers[stat]]
end

function Colonist:ChangeStat(stat, amount, reason, time)
	local name = ChangeMembers[stat]
	return self[name](self, amount, reason, time)
end

function TFormat.Stat(context_obj,value)
	return T{4341, "<value>", value = value/stat_scale}
end

function Colonist:LogStatClear(log, time)
	local count = #log
	assert(count % 3 == 0)
	for i=1,count,3 do
		if log[i] >= time then
			if i > 1 then
				table.move(log, i, count, 1)
				for j=count-i+2,count do
					log[j] = nil
				end
			end
			break
		end
	end
end

Colonist.HourUpdate = empty_func

function Colonist:MysteryDream()
	if self.dome ~= self.holder then
		self:ExitBuilding()
		if not IsValid(self) then
			return
		end
		local current_dome = IsUnitInDome(self)
		if current_dome or self:EnterBuilding(self.dome) then
			if not IsValid(self) then
				return
			end
			self:GoToRandomPosInDome(current_dome or self.dome)
		end
	end

	self:PushDestructor(function(self)
		self.dreaming = true
		self:StartFX("MysteryDream")
		self:PlayState("sleepStart")
		if not IsValid(self) then
			return
		end
		self:PlayFXMoment("hit-moment")
		self:PlayState("sleepIdle", 1, 0, 0)
		if g_MysteryDream then
			WaitMsg("MysteryDreamEnded")
			Sleep(self:Random(500))
			if not IsValid(self) then
				return
			end
		end
		self:StopFX()
		self:PlayState("sleepEnd")
		self.dreaming = false
	end)

	self:PopAndCallDestructor()
end

function OnMsg.GatherFXActions(list)
	list[#list + 1] = "MysteryDream"
end

if Platform.developer then
	function AddColonistCallFreqStats()
		AddCallFreqStat(Colonist, "FindEmigrationDome")
		AddCallFreqStat(Colonist, "UpdateWorkplace")
		AddCallFreqStat(Colonist, "UpdateResidence")
	end
end

function Colonist:OnDisappear()
	self:ClearTransportRequest()
	self:SetWorkplace(false)
	self:SetResidence(false)
	self:AssignToService(false)
	self:SetDome(false)
	UpdateAttachedSign(self)
	self:SetOutside(false)
end

function Colonist:BoardExpeditionRocket(rocket)
	assert(rocket.expedition)
	self:SetDome(false)
	self:ClearTransportRequest()
	self.expedition_rocket = rocket
	table.insert(rocket.departures, self)
	
	local reached
	self:PushDestructor(function(self)
		assert(self.command == "Die" or self.command == "ExitImpassable", "unexpected command (" .. self.command .. ") breaking colonist boarding sequence")
		table.remove_entry(rocket.departures, self)
	end)
	
	if not self:GotoBuildingSpot(rocket, rocket.drone_entry_spot) -- the colonist cannot reach the rocket, don't try to pass through objects, mountains or walk above ground...
		or not IsValid(rocket) or not rocket:IsBoardingAllowed() then -- rocket already left
		self:PopDestructor()
		table.remove_entry(rocket.departures, self)
		return
	end
	
	self:PopDestructor()
	self:PushDestructor(function(self)
		table.remove_entry(rocket.departures, self)
		if not rocket:IsBoardingAllowed() then
			return
		end
		table.insert(rocket.boarding, self)
		
		rocket:LeadIn(self, rocket.waypoint_chains.rocket_entrance[1])		

		table.remove_entry(rocket.boarding, self)
		table.insert(rocket.expedition.crew, self)
		ObjModified(rocket)

		SelectionRemove(self)
		self:SetHolder(rocket)
		for effect in pairs(self.status_effects) do
			self:Affect(effect, false)
		end
		self:SetCommand("Disappear", "keep in holder")
	end)
	self:PopAndCallDestructor()
end

function Colonist:SetDisembarkAnim(rocket)
	self:SetAnim(1, GetAtmosphereBreathable(self:GetMap()) and self:HasState(rocket.disembark_anim_walk) and rocket.disembark_anim_walk or rocket.disembark_anim)
end

function Colonist:EnterTransporter(transporter)
	self:SetDome(false)
	Unit.EnterTransporter(self, transporter)
end

function Colonist:ReturnFromExpedition(rocket, dome)
	self.emigration_dome = nil
	self:PushDestructor(self.OnArrival)
		
	-- msg for return?
	--Msg("ColonistArrived", self)
		
	self:SetOutside(true)
	-- disembark
	local spot = rocket:GetSpotBeginIndex("Colonistout")
	local pos, angle = rocket:GetSpotLoc(spot)
	self:SetPos(pos)
	self:SetAngle(angle)
	self:SetHolder(false)
	self:SetDisembarkAnim(rocket)
	self:PushDestructor(function()
		Sleep(self:TimeToAnimEnd())
		self:Detach()
		self:SetPos(pos)
		self:SetState("idle")
	end)
	self:PopAndCallDestructor() -- Disembark uninterruptible

	if not dome then
		rocket.disembarking_confused = true
		local fn =  GenerateColonistsListNotificationsParamFunc(T(886675327151, "Confused Colonists"))
		RequestStaticDataNotif(g_ConfusedColonistsNotif,"ConfusedColonists", false, fn, self, self:GetMap())  	
	else
		self:SetDome(dome)
		self:EnterBuilding(dome)
	end
	self:PopAndCallDestructor() -- OnArrival
end

function Colonist:CanVote()
	local traits = self.traits
	return not (traits.Tourist or traits.Child or traits.Youth)
end

function Colonist:CheatAddTouristTrait()
	MakeTourist(self)
	self.city:RemoveFromLabel("FactionObject", self)
	if IsValid(self.dome) then
		self.dome:RemoveFromLabel("FactionObject", self)
	end
	
end

function Colonist:CheatMakeEarthsick()
	self:Affect("StatusEffect_Earthsick", "start")
end

function Colonist:CheatKill()
	self:SetCommand("Die")
end

function Colonist:CheatAddSolOnMars()
	self.sols = self.sols + 1
end

function Colonist:CheatAge1Year()
	self.age = self.age + 1
	self:UpdateAgeTrait()
end

local warnings = ColonistStatusEffectsWarnings
function Colonist:IsRoamOutsideDisabled()
	for effect in pairs(self.status_effects) do
		if warnings[effect] then
			return true
		end
	end
end

DefineClass.ScriptCheckColonistStatusEffects = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Value", editor = "choice", default = "StatusEffect_Homeless", items = function() return ClassDescendantsList("StatusEffect") end, },
	},
	EditorView = Untranslated("Colonist has <Value>"),
	EditorName = "Check colonist status effect",
	EditorSubmenu = "Colonists",
	CodeTemplate = "IsKindOf($self.Param1, 'Colonist') and $self.Param1.status_effects[self.Value]",
	Param1Name = "obj",
	HasNegate = true,
}

DefineClass.ScriptCheckLabelPercentage = {
	__parents = { "ScriptCondition", },

	properties = {
		{ id = "LabelNum", name = "Label", editor = "choice", default = "Colonist", items = function (self, prop_meta) return AllLabelsComboItems() end, },
		{ id = "LabelDenom", name = "as percent of Label", editor = "choice", default = "Colonist", items = function (self, prop_meta) return AllLabelsComboItems() end, },
		{ id = "Condition", editor = "choice", default = ">=", items = { ">=", "<=", ">", "<", "==", "~=" }, },
		{ id = "Value", editor = "number", default = 50, scale = "%", },
	},
	Param1Name = "Object",
	EditorView = Untranslated("#<LabelNum>/#<LabelDenom> <Condition> <percent(Value)>"),
	EditorName = "Check label as percent of label",
	EditorSubmenu = "Label",
	CodeTemplate = "#$self.Param1.labels.$self.LabelNum * 100 $self.Condition $self.Value * #$self.Param1.labels.$self.LabelDenom",
}

AppendClass.ScriptCheckLabelCount = {
	properties = {
		{ id = "Label", name = "Label", editor = "choice", default = "Colonist", items = function (self, prop_meta) return AllLabelsComboItems() end, },
	},
}

function Colonist:CheatStressedOut()
	self.ChangeSantiy = nil
	self:ChangeSanity(-self.stat_sanity)
	self:SetCommand("Idle")
end

function Colonist:CheatStarve()
	self:Affect("StatusEffect_Starving", "start")
end

function Colonist:CheatFeed()
	self:Eat(self:GetEatPerVisit())
end

DefineClass.ScriptCheckColonyGrowth = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Condition", editor = "choice", default = ">=", items = function (self, prop_meta) return { ">=", "<=", ">", "<", "==", "~=" } end, },
		{ id = "Value", editor = "number", default = 1, min = 0, float = true },
	},
	EditorView = Untranslated("Ratio of colonists to days <dotTwo(Value)>"),
	EditorName = "Check ratio of colonists to days",
	EditorSubmenu = "Conditions",
	CodeTemplate = "#UIColony.city_labels.labels.Colonist $self.Condition ($self.Value * UIColony.day)",
	Param1Name = "obj",
}
