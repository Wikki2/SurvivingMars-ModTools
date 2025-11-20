-- Еngine for story bits (short UI interactions) via a system of triggers, categories, and cooldowns.
-- Depends on ClassDef and Constant groups with name "Negotiations"

if Platform.ged then return end

GameVar("g_NegotiationHistory", {})

RivalActionCooldowns = {
	["Offer help"] = 5,
	["Exchange Techs"] = 5,
	["Send Distress Call"] = 5,
	["Insult"] = 5,
	["Steal Drones"] = 5,
	["Recruit Colonist"] = 10,
	["Steal Tech"] = 5,
	["Sabotage"] = 5,
	["Sponsor-specific"] = 100,
}

DefineClass.NegotiationState = {
	__parents = { "InitDone" },
	id = false,
	object = false,
	parent_dlg = false,
}

function NegotiationState:PrepareT(loc_text, subcontext, ignore_localization)
	if not loc_text or loc_text == "" then return "" end
	if Platform.developer and not ignore_localization and loc_text.untranslated then
		assert(false, string.format("Negotiation %s is displaying an untranslated description:\n%s", self.id, _InternalTranslate(loc_text)))
	end
	if subcontext then
		return T{loc_text, Context:new{
			ResolveValue = function(context, key)
				return self:ResolveValue(key, subcontext)
			end,
		}}
	end
	return T{loc_text, self, self.object}
end

function NegotiationState:ResolveValue(key, subcontext)
	local value = subcontext and ResolveValue(subcontext, key)
	local negotiation = Negotiations[self.id]
	value = value or rawget(negotiation, key)
	return self:ResolveParam(value)
end

function NegotiationState:ResolveParam(value)
	return value
end

local function SetActionTime(sponsor, action)
	local history = g_NegotiationHistory[sponsor]
	if not history then
		history = {}
		g_NegotiationHistory[sponsor] = history
	end
	history[action] = GameTime()
	
end

function NegotiationState:SetActionTime(action, global)
	if (action or "") == "" then
		return
	end
	if not global then
		local sponsor = self.object and self.object.sponsor or ""
		SetActionTime(sponsor, action)
	else
		for sponsor in pairs(RivalAIs) do
			SetActionTime(sponsor, action)
		end
	end
end

function NegotiationState:GetActionCooldown(action, cooldown)
	if (action or "") == "" then
		return 0
	end
	cooldown = cooldown or RivalActionCooldowns[action]
	if not cooldown then
		assert(false, "Invalid cooldown for rival action: " .. tostring(action))
		return 0
	end
	local sponsor = self.object and self.object.sponsor or ""
	local time = (g_NegotiationHistory[sponsor] or empty_table)[action]
	return time and Max(0, time + cooldown - GameTime()) or 0
end

function NegotiationState:PrepareReplyText(reply, satisfied,unsatisfied_condition)
	-- condition text
	local text = self:PrepareT(reply.Text)
	local cooldown = self:GetActionCooldown(reply.Action, reply.Cooldown)
	if cooldown > 0 then
		local sols = cooldown / const.DayDuration
		local duration
		if sols > 1 then
			duration = T{4110, "<sols> Sols", sols = sols}
		elseif sols == 1 then
			duration = T(4111, "1 Sol")
		else
			local hours = cooldown / const.HourDuration
			duration = T{4112, "<hours> h", hours = hours}
		end
		return T{11468, "<condition_text>[Not available for <duration>]</condition_text> <reply>", duration = duration, reply = text }
	end
	local find_DisabledDescriptionOnly_cond_text = false
	local cond_texts = {}
	local cond_text
	for idx, cond in ipairs(reply.Prerequisites) do						
		local cond_text
		local disabled_only = cond:HasMember("DisabledDescriptionOnly") and cond.DisabledDescriptionOnly
		if unsatisfied_condition and idx==unsatisfied_condition and disabled_only then
			cond_text = cond.DisabledDescription
			find_DisabledDescriptionOnly_cond_text = true
		elseif not disabled_only then			
			local special_text = cond:HasMember("GetNegotiationsDisabledText") and cond:GetNegotiationsDisabledText()
			if special_text and unsatisfied_condition and idx==unsatisfied_condition then
				cond_text = special_text			
			else
				cond_text = cond:GetDescription()			
			end
		end	
		cond_text = cond_text and cond_text ~= "" and self:PrepareT(cond_text, cond)
		if cond_text then
			cond_texts[#cond_texts + 1] = cond_text
		end
	end
	cond_text = #cond_texts > 1 and table.concat(cond_texts, ", ") or cond_texts[1]
	
	if not find_DisabledDescriptionOnly_cond_text and not satisfied and reply.CustomDisabledText then
		cond_text = reply.CustomDisabledText
	end
	-- format text
	if cond_text then
		return T{1000824, "<condition_text>[<condition>]</condition_text> <reply>", condition = cond_text, reply = text }
	else
		return text
	end
end

function NegotiationState:PrepareOutcomeText(reply, reply_idx, enabled)
	local outcome_text = ""
	if reply.OutcomeText == "custom" then
		outcome_text = self:PrepareT(reply.CustomOutcomeText) or ""
	elseif reply.OutcomeText == "auto" then
		local negotiation = Negotiations[self.id]
		local function next_outcome(negotiation, idx)
			while not IsKindOf(negotiation[idx], "NegotiationOutcome") do
				if IsKindOf(negotiation[idx], "NegotiationReply") or idx > #negotiation then return end
				idx = idx + 1
			end
			return idx
		end
	
		local idx = next_outcome(negotiation, reply_idx + 1)
		if idx then
			local outcome_texts = {}
			for _, effect in ipairs(negotiation[idx].Effects) do
				local description = effect:GetDescription()
				if description and description ~= "" and not effect.NoIngameDescription then
					outcome_texts[#outcome_texts + 1] = self:PrepareT(description, effect)
				end
			end
			outcome_text = table.concat(outcome_texts, T(1000736, ", "))
		end
	end
	
	if outcome_text == "" then
		return ""
	end
	return enabled and
		T{1000826, "<outcome_text>(<outcome>)</outcome_text>", outcome = outcome_text} or
		T{1000827, "<disabled_text>(<outcome>)</disabled_text>", outcome = outcome_text}
end


function NegotiationState:GetImage(image)
	if image then
		if image:ends_with(".tga")then
			return image
		elseif self.object and self.object.sponsor then	
			return  "UI/Messages/"..image..self.object.sponsor..".tga"
		end
	end	
	if self.object and self.object.sponsor then
		return "UI/Messages/sponsor_"..self.object.sponsor..".tga"
	end
end

function NegotiationState:OpenPopup()
	local negotiation = Negotiations[self.id] or empty_table
	local container = negotiation
	if (negotiation.Replies or "") ~= "" then
		container = Negotiations[negotiation.Replies]
		assert(container and container ~= negotiation and #negotiation == 0)
	end
	local outcome
	local default_close
	local title = negotiation.Title or ""
	local text = negotiation.Text or ""
	local image = negotiation.Image ~= "" and negotiation.Image
	image = self:GetImage(image)
	local map = MainMap
	if container and title ~= "" and text ~= "" then
		-- gather all replies
		local replies, choices, enabled, extra_texts, reply_data = {}, {}, {}, {}, {}, {}
		local i = 1
		local valid
		for idx, reply in ipairs(container) do
			if reply:IsKindOf("NegotiationReplyGenerator") then
				local generated_replies = reply:GenerateReplies(self.object)
				for _, item in ipairs(generated_replies) do
					replies[i] = reply
					enabled[i] = item.enabled ~= false
					choices[i] = self:PrepareT(item.choice_text)
					extra_texts[i] = self:PrepareT(item.extra_text or "") -- TODO: add formatting as in PrepareOutcomeText
					reply_data[i] = item
					i = i + 1
					valid = valid or item.enabled ~= false
				end
			elseif reply:IsKindOf("NegotiationReply") then
				local satisfied = self:GetActionCooldown(reply.Action, reply.Cooldown) == 0
				local unsatisfied_condition = false
				if satisfied then
					for idx, condition in ipairs(reply.Prerequisites) do
						if not condition:Evaluate(map, self.object, self) then
							satisfied = false
							unsatisfied_condition = idx
							break
						end
					end
				end
				valid = valid or satisfied
				if not reply.HideIfDisabled or satisfied then
					enabled[i] = satisfied
					replies[i] = reply
					choices[i] = self:PrepareReplyText(reply, satisfied,unsatisfied_condition)
					if reply.DefaultCloseAction then
						default_close = i
					end
					extra_texts[i] = self:PrepareOutcomeText(reply, idx, satisfied)
					i = i + 1
				end
			end
		end
		
		-- display popup
		local reply
		local reply_idx
		if not valid then
			self:ShowError(valid, "No available negotiation replies!")
		else
			local enable_close = default_close == #choices
			reply_idx = WaitNegotiationPopup(self:PrepareT(title), self:PrepareT(text), image, choices, enabled, extra_texts, nil, enable_close)
			reply = replies[reply_idx]
		end
		if IsKindOf(reply, "NegotiationReplyGenerator") then
			reply:OnReplySelected(self.object, reply_data[reply_idx], self)
		elseif reply then
			-- gather possible outcomes
			local found, outcomes = false, {}
			for _, item in ipairs(container) do
				if not found then
					found = item == reply
				else
					if item:IsKindOf("NegotiationReply") then
						break
					elseif item:IsKindOf("NegotiationOutcome") then
						local fulfilled = true
						for _, condition in ipairs(item.Prerequisites) do
							if not condition:Evaluate(map, self.object, self) then
								fulfilled = false
								break
							end
						end
						if fulfilled then
							outcomes[#outcomes + 1] = item
						end
					end
				end
			end
			
			-- trigger outcome selected by weighted random
			if reply.OutcomePicker then
				outcome = table.find_value(outcomes, "Id",reply.OutcomePicker:PickOutcome(self.object))
			else
				outcome = table.weighted_rand(outcomes, "Weight")
			end
		end
	end
	
	if not outcome then
		return
	end
	
	if (outcome.Text or "") ~= "" then
		local outcome_image = outcome.Image ~= "" and outcome.Image or image
		local outcome_title = outcome.Title ~= "" and outcome.Title or title
		WaitNegotiationPopup(self:PrepareT(outcome_title), self:PrepareT(outcome.Text), outcome_image)
	end

	for _, effect in ipairs(outcome.Effects) do
		effect:Execute(map, self.object, self, outcome)
	end

	self:SetActionTime(outcome.Action, outcome.GlobalCooldown)
	if outcome.Action and  outcome.Action~="" then
		local sponsor = self.object and self.object.sponsor or ""
		local action = outcome.Action
		Msg("RivalsInteraction", action, sponsor)
	end
	if self.parent_dlg and self.parent_dlg.context then
		self.parent_dlg.context:SetUIResourceValues()
	end	
	
	local next_state
	if (outcome.Next or "") ~= "" then
		next_state = CreateNegotiationState(outcome.Next, self.object)
	elseif (outcome.NextGroup or "") ~= "" then
		next_state = CreateNegotiationStateFromGroup(outcome.NextGroup, self.object)
	end
	if next_state then
		next_state.parent_dlg = self.parent_dlg
		next_state:OpenPopup()
	end
end


function NegotiationState:ShowError(fo, ...)
	local texts = {
		print_format("Error:", ...),
		print_format("Negotiation:", self.id),
	}
	if fo then
		local desc = _InternalTranslate(self:PrepareT(fo:GetDescription(), fo, "ignore_localization"), nil, false)
		texts[#texts + 1] = print_format("Source:", fo.class, desc)
	end
	local text = table.concat(texts, "\n")
	assert(false, text)
end

function NegotiationState:CheckPrerequisites(map, object, forced)
	local result = true
	local negotiation = Negotiations[self.id]
	for _, condition in ipairs(negotiation.Prerequisites) do
		if not condition:Evaluate(map, object, self) then
			result = false
			if not forced then
				break
			end
		end
	end
	return result
end

function CreateNegotiationStateFromGroup(group, object)
	local negotiations = group and Presets.Negotiation[group] or empty_table
	assert(#negotiations > 0)
	local states = {}
	local map = MainMap
	for _, negotiation in ipairs(negotiations) do
		local state = NegotiationState:new{ id = negotiation.id, object = object }
		if state:CheckPrerequisites(map, object) then
			states[#states + 1] = state
		end
	end
	return table.rand(states)
end

function CreateNegotiationState(id, object)
	assert(Negotiations[id])
	return NegotiationState:new{ id = id, object = object }
end

function StartNegotiation(group, object, parent_dlg)
	local state = CreateNegotiationStateFromGroup(group, object)
	if state then
		state.parent_dlg = parent_dlg
		CreateRealTimeThread(state.OpenPopup, state)
	end
end

function GedRpcTestNegotiation(socket, negotiation)
	if not MainCity or not negotiation then return end
	local state = NegotiationState:new{ id = negotiation.id }
	state:CheckPrerequisites(false, true)
	state.parent_dlg = GetInGameInterface()
	CreateRealTimeThread(state.OpenPopup, state  )
end

function WaitNegotiationPopup(title, text, image, choices, choice_enabled, choice_extra_texts, parent_dlg, enable_escape)
	local context = {
		title = title,
		text = text,
		image = image,
		start_minimized = false,
		disallow_escape = not enable_escape and #choices > 1,
		disabled = {}
	}
	local choices_count = #choices
	for i, choice in ipairs(choices) do
		context["choice" .. i] = T{10551, "<choice><newline><extra_text>", choice = choices[i], extra_text = choice_extra_texts[i]}
		context.disabled[i] = not choice_enabled[i]
	end
	
	PlayFX("UIMenuNotificationStoryBit", "start")
	return WaitPopupNotification(false, context, nil, parent_dlg)
end