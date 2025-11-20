GameVar("g_ApplicantPool",{})
GameVar("g_ApplicantPoolFilter",{})
GameVar("g_LastGeneratedApplicantTime", false)

local drop_out_time = 1000*const.HourDuration
const.BuyApplicantsCount = 50

-- icons for the rocket and infopanel UI
function GenerateApplicantFace(colonist)
	local inner_entity, ip_icon, pin_icon = GetSpecialistEntity(colonist.specialist, colonist.entity_gender, colonist.race, colonist.age_trait, colonist.traits)
	colonist.inner_entity = inner_entity
	colonist.infopanel_icon = ip_icon
	colonist.pin_icon = pin_icon
	colonist.ip_specialization_icon,colonist.pin_specialization_icon = g_Classes.Colonist.GetSpecializationIcons(colonist)
	return colonist 
end
-- icons for the rocket and infopanel UI
function ApplyApplicantFace(colonist, applicant)
	colonist.inner_entity = applicant.inner_entity
	colonist.infopanel_icon = applicant.ip_icon
	colonist.pin_icon = applicant.pin_icon
	colonist.ip_specialization_icon,colonist.pin_specialization_icon = applicant.ip_specialization_icon,applicant.pin_specialization_icon.ip_specialization_icon,colonist.pin_specialization_icon
	return colonist 
end

function GenerateApplicant(time, city)
	local colonist = GenerateColonistData(city, nil, nil, {Positive = g_Consts.ApplicantPositiveTraitWeightMod, no_specialization = IsGameRuleActive("Amateurs") or nil})
	local rand = Random(1, 100)
	if rand <= g_Consts.tourist_arrival_chance then
		MakeTourist(colonist)
	end	

-- icons for the rocket and infopanel UI
	colonist = GenerateApplicantFace(colonist)

	table.insert(g_ApplicantPool, 1, {colonist, time or GameTime()})
	DelayedCall(nil, 100, GenerateApplicantNotification)
	return colonist
end

function GenerateApplicantNotification()
	local t = GameTime()
	if t > 1000 then
		t = t - 1000
		local count = 0
		for _, applicant in ipairs(g_ApplicantPool) do
			if applicant[2] >= t then
				count = count + 1
			end
		end
		if count > 0 then
			UpdateHUDNotification("NewApplicantsInPool", function(context)
				context = context or {}
				context.count = (context.count or 0) + count
				return context
			end)
		end
	end
end

function GenerateApplicants(number, trait, specialization)
	assert(number)
	trait = trait ~= "" and trait or "random"
	specialization = specialization ~= "" and specialization or "any"
	local now = GameTime()
	for i=1,number do
		local colonist = GenerateApplicant(now)
		local to_add = trait
		if trait == "random_positive" then
			to_add = GetRandomTrait(colonist.traits, {}, {}, "Positive", "base")
		elseif trait == "random_negative" then
			to_add =  GetRandomTrait(colonist.traits, {}, {}, "Negative", "base")
		elseif trait == "random_rare" then
			to_add =  GetRandomTrait(colonist.traits, {}, {}, "Rare", "base")
		elseif trait == "random_common" then
			to_add =  GetRandomTrait(colonist.traits, {}, {}, "Common", "base")
		elseif trait == "random" then
			to_add = GenerateTraits(colonist, false, 1)
		else
			to_add = trait
		end
		if type(to_add) == "table" then
			for trait in pairs(to_add) do
				colonist.traits[trait] = true
			end
		elseif to_add then
			colonist.traits[to_add] = true
		end
		if specialization ~= "any" then
			colonist.traits[specialization] = true
			colonist.specialist = specialization
		end
	end
end

function MakeTourist(applicant)
	applicant.traits["Tourist"] = true
	applicant.traits["Safari"] = true
end

local function InitApplicantPoolFilter()
	ForEachPreset(TraitPreset, function(trait, group_list)
		if trait.initial_filter then
			g_ApplicantPoolFilter[trait.id] = TraitFilterState.Negative
		end
		if trait.initial_filter_up then
			g_ApplicantPoolFilter[trait.id] = TraitFilterState.Positive
		end	
	end)
end

function InitApplicantPool()
	g_LastGeneratedApplicantTime = 0
	local pool_size = g_Consts.ApplicantsPoolStartingSize
	if IsGameRuleActive("MoreApplicants") then
		pool_size = pool_size + 500
	end
	for i=1,pool_size do
		GenerateApplicant(-Random(0, drop_out_time/2))
	end
	if IsGameRuleActive("MoreTourists") then
		for i=1,20 do
			local applicant = GenerateApplicant(-Random(0, drop_out_time/2))
			MakeTourist(applicant)
		end
	end
	
	InitApplicantPoolFilter()
end

function ClearApplicantPool()
	g_ApplicantPool = {}
end

function OnMsg.NewHour(hour)
	if not g_LastGeneratedApplicantTime then return end
	local now = GameTime()
	if hour == 3 then
		-- drop old applicants
		local drop_threshold = now - drop_out_time
		for i = #g_ApplicantPool, 1, -1 do
			local applicant, application_time = unpack_params(g_ApplicantPool[i])
			if application_time and application_time - drop_threshold < 0 then
				table.remove(g_ApplicantPool, i)
				if not applicant.traits.Tourist then
					GenerateApplicant(now)
				end
			end
		end
	end
	if (g_Consts.ApplicantSuspendGenerate or 0) > 0 then
		return
	end
	-- generate new one
	if now - g_LastGeneratedApplicantTime >= g_Consts.ApplicantGenerationInterval then
		local non_tourists = 0
		for _, data in ipairs(g_ApplicantPool) do
			local applicant = data[1]
			if not applicant.traits.Tourist then
				non_tourists = non_tourists + 1
			end
		end
		local pool_size = g_Consts.ApplicantsPoolStartingSize
		if IsGameRuleActive("MoreApplicants") then
			pool_size = pool_size + 500
		end
		local tourists = #g_ApplicantPool - non_tourists
		if ActiveLaws.Policy_TouristCampaign and tourists < 10 then
			MakeTourist(GenerateApplicant(now))
			g_LastGeneratedApplicantTime = now
			tourists = tourists + 1
		end
		if non_tourists < pool_size then
			local applicant = GenerateApplicant(now)
			if ActiveLaws.Policy_TouristCampaign and tourists < MulDivRound(g_Consts.tourist_arrival_chance, #g_ApplicantPool, 100) then
				MakeTourist(applicant)
			end
			g_LastGeneratedApplicantTime = now
		end
	end
end

-- Cheats

function CheatGenerateApplicants(number)
	return GenerateApplicants(number)
end