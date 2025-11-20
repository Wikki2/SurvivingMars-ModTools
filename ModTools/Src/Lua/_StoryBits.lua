-- Еngine for story bits (short UI interactions) via a system of triggers, categories, and cooldowns.
-- Depends on ClassDef and Constant groups with name "StoryBits"

if Platform.ged then return end

config.StoryBitLogPrints = false

if FirstLoad then
	g_StoryBitTesting = config.StoryBitTesting or false
	VoiceActors = { "narrator" }
end

StoryBitTriggersCombo = {}

-- msg("msg_name", obj)
function DefineStoryBitTrigger(name, msg_name)
	StoryBitTriggersCombo[#StoryBitTriggersCombo + 1] = { text = name, value = msg_name }
	table.sortby_field(StoryBitTriggersCombo, "text")
	OnMsg[msg_name] = function(obj)
		local map = (obj and obj:HasMember("GetMap")) and obj:GetMap() or MainMap
		StoryBitTrigger(msg_name, map, obj)
	end
end

-- msg("msg_name", map, [[obj]])
function DefineStoryBitTriggerMap(name, msg_name)
	StoryBitTriggersCombo[#StoryBitTriggersCombo + 1] = { text = name, value = msg_name }
	table.sortby_field(StoryBitTriggersCombo, "text")
	OnMsg[msg_name] = function(map, obj) StoryBitTrigger(msg_name, map or MainMap, obj) end
end

function StoryBitPrint(text)
	assert(config.StoryBitLogPrints)
	print("<color 247 235 3>" .. text .. "</color>")
end

----- Debug log

if Platform.developer then
	local log_limit = 20
	GameVar("g_StoryBitsLog", {})
	GameVar("g_StoryBitsScopeStack", false)
	
	g_StoryBitsLogOld = false
	function OnMsg.NewGame()
		g_StoryBitsLogOld = g_StoryBitsLog
	end
	
	function StoryBitLogScope(...)
		local stack = g_StoryBitsScopeStack or { g_StoryBitsLog }
		g_StoryBitsScopeStack = stack
		
		local scope = stack[#stack]
		scope[#scope + 1] = { name = print_format(...) }
		stack[#stack + 1] = scope[#scope]
		if #g_StoryBitsLog > log_limit then table.remove(g_StoryBitsLog, 1) end
		ObjModified(g_StoryBitsLog)
	end
	
	function StoryBitLogScopeEnd()
		table.remove(g_StoryBitsScopeStack)
	end
	
	function StoryBitLog(...)
		local stack = g_StoryBitsScopeStack or { g_StoryBitsLog }
		g_StoryBitsScopeStack = stack
		
		local scope = stack[#stack]
		scope[#scope + 1] = print_format(...)
		if #g_StoryBitsLog > log_limit then table.remove(g_StoryBitsLog, 1) end
		ObjModified(g_StoryBitsLog)
	end
else
	function StoryBitLogScope(name) end
	function StoryBitLogScopeEnd(name) end
	function StoryBitLog(name) end
end


----- StoryBitCategory (each category has an independent cooldown; used to logically group StoryBits)

UndefineClass('StoryBitCategory')
DefineClass.StoryBitCategory = {
	__parents = { "Preset" },
	properties = {
		{ id = "Trigger", editor = "combo", default = "", items = function() return StoryBitTriggersCombo end, help = "The trigger that activates the StoryBits from that category. For randomly occuring ones use 'Tick'." },
		{ id = "Chance", editor = "number", default = 5, scale = "%", help = "The chance that this category will be picked for activating a StoryBit when the trigger fires." },
		{ id = "DecreaseCooldownPercent", editor = "number", default = 0, scale = "percent", help = "This category's cooldown is this percent LESS than the globally defined StoryBit cooldown constants.", },
		{ id = "Prerequisites", editor = "nested_list", base_class = "Condition", default = false, help = "Common prerequisites for all StoryBits from the category.", },
	},
	GlobalMap = "StoryBitCategories",
	EditorMenubarName = "Story Bits Categories",
	EditorMenubar = "Editors",
	PropertyTranslation = false,
}


----- StoryBit states

GameVar("g_StoryBitCategoryStates", {}) -- separate tables per trigger
GameVar("g_StoryBitStates", {})
GameVar("g_StoryBitActive", {}) -- running storybit states (they are not found in g_StoryBitStates as the state unregisters on activation)

function OnMsg.LoadGame() -- cleanup states of story bits that no longer exist (as presets)
	for _, states_for_trigger in pairs(g_StoryBitCategoryStates) do
		for _, category_state in pairs(states_for_trigger) do
			for _, storybit_state in ipairs(table.copy(category_state.storybit_states)) do
				if not StoryBits[storybit_state.id] then
					g_StoryBitStates[storybit_state.id] = nil
					category_state:UnregisterStoryBit(storybit_state)
				end
			end
		end
	end
end

function OnMsg.DoneMap(map)
	local to_remove
	for _, storybit_state in ipairs(g_StoryBitActive) do
		if storybit_state.map == map then
			to_remove = to_remove or {}
			to_remove[#to_remove + 1] = storybit_state
		end
	end
	DoneObjects(to_remove)
end

UndefineClass('StoryBitCategoryState')
DefineClass.StoryBitCategoryState = {
	__parents = { "InitDone" },
	id = false,
	trigger = false,
	storybit_states = false,
	cooldown_end = false,
}

function StoryBitCategoryState:Init()
	self.storybit_states = {}
	self.cooldown_end = StoryBitGetGameTime()
end

function StoryBitCategoryState:RegisterStoryBit(storybit_state)
	table.insert(self.storybit_states, storybit_state)
end

function StoryBitCategoryState:UnregisterStoryBit(storybit_state)
	table.remove_entry(self.storybit_states, storybit_state)
end

function StoryBitCategoryState:CheckPrerequisites(map, object)
	local category_preset = StoryBitCategories[self.id]
	for _, condition in ipairs(category_preset and category_preset.Prerequisites) do
		local valid = condition:ValidateObject(object or self.object, "Storybit category " .. self.id)
		if not valid or not condition:Evaluate(map, object or self.object, nil) then -- the conditions expect StoryBitState as context
			StoryBitLog("Category", self.id, "rejected due to condition:", _InternalTranslate(T{condition:GetDescription(), condition}, nil, false))
			return
		end
	end
	return true
end

function StoryBitCategoryState:ArrangeStoryBits(list)
	list = table.copy(list)
	if g_StoryBitTesting then
		return StoryBitsSortForTesting(list)
	end
	table.shuffle(list)
	return list
end

function StoryBitCategoryState:TryActivateStoryBit(map, object, sleep)
	if #self.storybit_states == 0 then return end
	StoryBitLogScope("Trying category", self.id)
	
	-- shuffle/order the story bits and activate the first with satisfied prerequisites
	local list = self:ArrangeStoryBits(self.storybit_states)
	local match_found, to_delete = false, {}
	for _, storybit_state in ipairs(list) do
		local obj = storybit_state.object
		if obj and not IsStoryBitObjectValid(obj) then
			StoryBitLog("StoryBit", storybit_state.id, "deleted due to invalid object")
			to_delete[#to_delete + 1] = storybit_state
		elseif storybit_state:CheckPrerequisites(map, object or obj) and table.find(self.storybit_states, storybit_state) then
			storybit_state:ActivateStoryBit(map, obj or storybit_state.object or object)
			self:TriggerCooldowns()
			match_found = true
			break
		else
			storybit_state.object = obj -- CheckPrerequisites sometimes "picks" an object, clean it up
		end
		
		-- for the StoryBitTick trigger, this distributes the load to prevent "stuttering"
		if sleep then Sleep(sleep) end
	end
	
	for _, storybit_state in ipairs(to_delete) do
		storybit_state:Unregister()
	end
	StoryBitLogScopeEnd()
	return match_found
end

function StoryBitCategoryState:TriggerCooldowns()
	local testing = g_StoryBitTesting
	local min, max = const.StoryBits.MinCooldown, const.StoryBits.MaxCooldown
	for _, states_for_trigger in pairs(g_StoryBitCategoryStates) do
		for _, category in pairs(states_for_trigger) do
			local category_preset = StoryBitCategories[category.id]
			local cooldown = category == self and const.StoryBits.ExtraCooldown or 0
			if testing then
				cooldown = cooldown / 10
			elseif category_preset then
				cooldown = cooldown + AsyncRandRange(min, max) * (100 - category_preset.DecreaseCooldownPercent) / 100
			end
			category.cooldown_end = StoryBitGetGameTime() + cooldown
		end
	end
end

function StoryBitCategoryState.ClearCooldowns()
	for _, states_for_trigger in pairs(g_StoryBitCategoryStates) do
		for _, category in pairs(states_for_trigger) do
			category.cooldown_end = StoryBitGetGameTime()
		end
	end
end

function GetStoryBitCategoryState(storybit_id)
	local storybit = StoryBits[storybit_id]
	local category, trigger = storybit.Category, storybit.Trigger
	local states_for_trigger = g_StoryBitCategoryStates[trigger]
	if not states_for_trigger then
		states_for_trigger = {}
		g_StoryBitCategoryStates[trigger] = states_for_trigger
	end
	local state = states_for_trigger[category]
	if not state then
		state = StoryBitCategoryState:new{ id = category, trigger = trigger }
		states_for_trigger[category] = state
	end
	return state
end

UndefineClass('StoryBitState')
DefineClass.StoryBitState = {
	__parents = { "InitDone" },
	id = false,
	time_created = false,
	object = false,
	run_thread = false,
	inherited_title = false,
	inherited_image = false,
	chosen_reply_id = false,
	map = false,
}

function StoryBitState:Init()
	self.time_created = StoryBitGetGameTime()
	self:Register()
end

function StoryBitState:Done()
	self:Unregister()
	DeleteThread(self.run_thread)
	self:OnStopRunning()
end

function StoryBitState:Register()
	g_StoryBitStates[self.id] = self
	GetStoryBitCategoryState(self.id):RegisterStoryBit(self)
end

function StoryBitState:Unregister()
	g_StoryBitStates[self.id] = nil
	GetStoryBitCategoryState(self.id):UnregisterStoryBit(self)
end

function StoryBitState:CheckPrerequisites(map, object, force)
	assert(type(map) == "table" and map:IsValid())
	local storybit = StoryBits[self.id]
	local supress_time = self:ResolveParam(storybit.SuppressTime)
	if g_StoryBitTesting then
		supress_time = supress_time / 10
	end
	if not force and StoryBitGetGameTime() <= self.time_created + supress_time then
		StoryBitLog("StoryBit", self.id, "suppressed for", self.time_created + supress_time - StoryBitGetGameTime(), "ms")
		return
	end

	if self.map and self.map ~= map then
		return
	end
	
	if storybit.MainMapExclusive and map ~= MainMap then
		return
	end
	
	local result = true
	for _, condition in ipairs(storybit.Prerequisites) do
		local valid = condition:ValidateObject(object, "Storybit " .. self.id)
		if not valid or not condition:Evaluate(map, object, self, force) then
			StoryBitLog("StoryBit", self.id, "rejected due to condition:", _InternalTranslate(self:PrepareT(condition:GetDescription(), condition, "ignore_localization"), nil, false))
			result = false
			if not force then break end
		end
	end
	return result
end

function StoryBitState:TestPrerequisites(object)
	local test = {}
	local storybit = StoryBits[self.id]
	for i, condition in ipairs(storybit.Prerequisites) do
		local desc = self:PrepareT(condition:GetDescription(), condition, "ignore_localization")
		test[i] = {
			text = _InternalTranslate(desc, nil, false),
			res = condition:ValidateObject(object or self.object, "Storybit " .. self.id) and condition:Evaluate(CurrentMap, object or self.object, self) and true or false,
		}
	end
	self.object = nil
	return test
end

function StoryBitState:TestCategoryPrerequisites(object)
	local test = {}
	local storybit = StoryBits[self.id]
	local category = StoryBitCategories[storybit.Category].Prerequisites
	for i, condition in ipairs(StoryBitCategories[storybit.Category].Prerequisites) do
		local desc = self:PrepareT(condition:GetDescription(), condition, "ignore_localization")
		test[i] = {
			text = _InternalTranslate(desc, nil, false),
			res = condition:ValidateObject(object, "Storybit " .. self.id) and condition:Evaluate(CurrentMap, object, self) and true or false,
		}
	end
	self.object = nil
	return test
end

function StoryBitState:PrepareT(loc_text, subcontext, ignore_localization)
	if not loc_text or loc_text == "" then return "" end
	if Platform.developer and not ignore_localization and type(loc_text) == "table" and loc_text.untranslated then
		assert(false, string.format("Story bit %s is displaying an untranslated description:\n%s", self.id, _InternalTranslate(loc_text)))
	end
	if subcontext then
		return T{loc_text, Context:new{
			ResolveValue = function(context, key)
				return self:ResolveValue(key, subcontext)
			end,
		}}
	end
	return T{loc_text, self}
end

function StoryBitState:ResolveValue(key, subcontext)
	local value = subcontext and ResolveValue(subcontext, key)
	local storybit = StoryBits[self.id]
	if not value then
		for _, item in ipairs(storybit) do
			if item:IsKindOf("StoryBitParam") and item.Name == key then
				value = item.Value
				break
			end
		end	
		for _, item in ipairs(storybit.Parameters) do
			if item:IsKindOf("StoryBitParam") and item.Name == key then
				value = item.Value
				break
			end
		end
	end
	value = value or rawget(storybit, key)
	value = value or self.object and self.object:ResolveValue(key)
	return self:ResolveParam(value)
end

function StoryBitState:ResolveParam(value)
	local new_value = StoryBit_ResolveParam(StoryBits[self.id], value)
	--if new_value == nil then
	--	self:ShowError(false, "Use of invalid parameter", value)
	--	return 0
	--end
	return new_value
end

function StoryBitState:PrepareReplyText(reply)
	-- condition text
	local cond = reply.Prerequisite
	local cond_text = cond and cond:GetDescription()
	cond_text = cond_text and cond_text ~= "" and self:PrepareT(cond_text, cond)
	
	-- cost text
	local cost = self:ResolveParam(reply.Cost)
	local cost_text = cost > 0 and StoryBitFormatCost(cost)
	
	-- format text
	local reply = self:PrepareT(reply.Text)
	if cond_text and cost_text then
		return T{1000823, "<condition_text>[<condition>, cost: <cost>]</condition_text> <reply>", condition = cond_text, cost = cost_text, reply = reply }
	elseif cond_text then
		return T{1000824, "<condition_text>[<condition>]</condition_text> <reply>", condition = cond_text, reply = reply }
	elseif cost_text then
		return T{1000825, "<condition_text>[Cost: <cost>]</condition_text> <reply>", cost = cost_text, reply = reply }
	else
		return reply
	end
end

function StoryBitState:PrepareOutcomeText(reply, reply_idx, enabled)
	local outcome_text = ""
	if reply.OutcomeText == "custom" then
		outcome_text = self:PrepareT(reply.CustomOutcomeText) or ""
	elseif reply.OutcomeText == "auto" then
		local storybit = StoryBits[self.id]
		local function next_outcome(storybit, idx)
			while not IsKindOf(storybit[idx], "StoryBitOutcome") do
				if IsKindOf(storybit[idx], "StoryBitReply") or idx > #storybit then return end
				idx = idx + 1
			end
			return idx
		end
	
		local idx = next_outcome(storybit, reply_idx + 1)
		if idx then
			local outcome_texts = {}
			for _, effect in ipairs(storybit[idx].Effects) do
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
		T{576117783534, "<outcome_text><outcome></outcome_text>", outcome = outcome_text} or
		T{716545931076, "<disabled_text><outcome></disabled_text>", outcome = outcome_text}
end

function OnStoryBitStateActivated(storybit_state)
end

function StoryBitState:ActivateStoryBit(map, object, immediate)
	assert(type(map) == "table" and map:IsValid())
	if g_StoryBitTesting then
		StoryBitSaveTime(self.id)
	end
	
	StoryBitLog("StoryBit", self.id, "activated", immediate and "immediate" or "")
	OnStoryBitStateActivated(self)

	self:Unregister()
	self:DisableStoryBits(StoryBits[self.id].Disables)
	
	self.object = object or self.object
	self.map = map or self.map or CurrentMap
	self.run_thread = CreateGameTimeThread(self.RunWrapper, self, immediate)
end

function StoryBitState:GetTitle()
	local storybit = StoryBits[self.id]
	local has_title = storybit.Title and storybit.Title ~= ""
	return has_title and storybit.Title or self.inherited_title
end

function StoryBitState:GetImage()
	local storybit = StoryBits[self.id]
	local has_image = storybit.Image and storybit.Image ~= ""
	return has_image and storybit.Image or self.inherited_image
end

function StoryBitState:RunWrapper(immediate)
	self:OnStartRunning()
	local success = self:Run(immediate)
	self:OnStopRunning()
	if success then
		self:OpenPopup()
	else
		self:Complete()
	end
end

function StoryBitState:OnStartRunning()
	local running = g_StoryBitActive
	running[#running + 1] = self
	running[self.id] = (running[self.id] or 0) + 1
end

function StoryBitState:OnStopRunning()
	RemoveStoryBitNotification(self.id, self.map)
	self.run_thread = false
	local running = g_StoryBitActive
	if not running[self.id] then
		return
	end
	for i=#running,1,-1 do
		local state = running[i]
		if state == self or not IsValidThread(state.run_thread) then
			table.remove(running, i)
			running[state.id] = (running[state.id] or 0) - 1
			if running[state.id] <= 0 then
				running[state.id] = nil
			end
		end
	end
end

function StoryBitState:Run(immediate)
	StoryBitLog("["..StoryBitFormatGameTime().."]", self.id, "started", immediate and "immediate" or nil)
	
	local storybit = StoryBits[self.id]
	
	-- delay
	if not immediate then
		if storybit.DetachObj then
			self.object = false
		end
		StoryBitDelay(self:ResolveParam(storybit.Delay))
	end
	
	if self.object and not IsStoryBitObjectValid(self.object) then
		return
	end
	
	if config.StoryBitLogPrints then
		StoryBitPrint("Story bits: Triggered story bit - " .. self.id)
	end
	
	-- activation effects
	for _, effect in ipairs(storybit.ActivationEffects) do
		if effect:ValidateObject(self.object, "Storybit " .. self.id) then
			effect:Execute(self.map, self.object, self)
		end
	end
	
	-- if no title complete immediately
	local title = self:GetTitle()
	if not title and not immediate then
		self:ProcessOutcomeEffects(storybit)
		return
	end
	
	-- if no notification text is present (deleted from editor - there is a default), directly pop up
	local has_popup = storybit.VoicedText and storybit.VoicedText ~= "" or storybit.Text and storybit.Text ~= ""
	local default = StoryBit:GetDefaultPropertyValue("NotificationText")
	if immediate or const.StoryBits.NotificationTimeout == 0 or storybit.NotificationText == "" or (storybit.NotificationText == default and not has_popup) then
		return true
	end
	
	-- add notification, handle timeout with a thread
	local stop_wait
	AddStoryBitNotification(self.id, self.map, self:PrepareT(title), self:PrepareT(storybit.NotificationText), not has_popup, function()
		stop_wait = true
		Wakeup(self.run_thread)
	end)
	local end_time = StoryBitGetGameTime() + const.StoryBits.NotificationTimeout
	while not stop_wait and StoryBitGetGameTime() < end_time do
		WaitWakeup(100)
		if self.object and not IsStoryBitObjectValid(self.object) then
			return
		end
	end
	return true
end

function StoryBitState:OpenPopup()
	DeleteThread(rawget(self, "notification_thread")) -- compatibility
	
	local storybit = StoryBits[self.id]
	local has_popup = storybit.VoicedText and storybit.VoicedText ~= "" or storybit.Text and storybit.Text ~= ""
	if has_popup then
		-- gather all replies
		local counter = 0
		local all_disabled = true
		local replies, choices, enabled, extra_texts = {}, {}, {}, {}
		local i = 1
		for idx, reply in ipairs(storybit) do
			if reply:IsKindOf("StoryBitReply") then
				counter = counter + 1
				local condition = reply.Prerequisite
				local valid = condition and condition:ValidateObject(self.object, string.format("Storybit reply %d in %s", i, self.id))
				local satisfied = not condition or valid and condition:Evaluate(self.map, self.object, self)
				local cost = self:ResolveParam(reply.Cost)
				if cost > 0 and not StoryBitCheckCost(cost) then
					satisfied = false
				end
				if satisfied then
					all_disabled = false
				end
				if not reply.HideIfDisabled or satisfied then
					enabled[i] = satisfied
					replies[i] = reply
					choices[i] = self:PrepareReplyText(reply)
					extra_texts[i] = self:PrepareOutcomeText(reply, idx, satisfied)
					i = i + 1
				end
			end
		end
		if counter > 0 and all_disabled then
			self:ShowError(valid, "No available storybit replies!")
		end
		-- display popup
		Msg("StoryBitPopup", self.id)
		local reply_idx = WaitStoryBitPopup(
			self:PrepareT(self:GetTitle()), self:PrepareT(storybit.VoicedText), self:PrepareT(storybit.Text),
			storybit.Actor, self:GetImage(), choices, enabled, extra_texts,
			storybit.SelectObject and self.object, self.map)
		local reply = replies[reply_idx]
		if reply then
			if config.StoryBitLogPrints then
				StoryBitPrint("Story bits: Reply selected - " .. _InternalTranslate(reply.Text))
			end
			self.chosen_reply_id = reply.unique_id
			local reply_counter = 0
			for _, reply_i in ipairs(storybit) do
				if reply_i:IsKindOf("StoryBitReply") then
					reply_counter = reply_counter + 1
					if reply_i == reply then
						OnStoryBitReplyActivated(self, reply_counter)
						break
					end
				end
			end
			-- gather possible outcomes
			local found, outcomes = false, {}
			local log_text = string.format("Storybit outcome for reply %d in %s", reply_idx, self.id)
			for _, outcome in ipairs(storybit) do
				if not found then
					found = outcome == reply
				else
					if outcome:IsKindOf("StoryBitReply") then
						break
					elseif outcome:IsKindOf("StoryBitOutcome") then
						local fulfilled = true
						for _, condition in ipairs(outcome.Prerequisites) do
							local valid = condition:ValidateObject(self.object, log_text)
							if not valid or not condition:Evaluate(self.map, self.object, self) then
								fulfilled = false
								break
							end
						end
						if fulfilled then
							outcomes[#outcomes + 1] = outcome
						end
					end
				end
			end
			
			-- charge the reply's cost if present
			local cost = self:ResolveParam(reply.Cost)
			if cost > 0 then
				StoryBitPayCost(cost)
			end
			
			-- trigger outcome selected by weighted random
			local result
			if g_StoryBitTesting then
				local outcome_id
				result = StoryBitOutcomeTestingPick(outcomes, storybit)
			else
				result = table.weighted_rand(outcomes, "Weight")
			end
			if result then
				if result.VoicedText and result.VoicedText ~= "" or result.Text and result.Text ~= "" then
					local image = result.Image
					if not image or image == "" then
						image = storybit.Image
					end
					local title = (result.Title and result.Title ~= "") and result.Title or self:GetTitle()
					WaitStoryBitPopup(self:PrepareT(title), self:PrepareT(result.VoicedText), self:PrepareT(result.Text), result.Actor, image)
				end
				self:ProcessOutcomeEffects(result, log_text)
			end
		end
	elseif storybit.SelectObject and IsValid(self.object) and self.map == CurrentMap then
		ViewAndSelectObject(self.object)
	end
	
	self:ProcessOutcomeEffects(storybit, "Storybit " .. self.id)
	self:Complete()
end

function StoryBitState:Complete()
	self.object = nil
	local storybit = StoryBits[self.id]
	if not storybit.OneTime then
		self:Register()
	end
end

function StoryBitState:ShowError(fo, ...)
	local texts = {
		print_format("Error:", ...),
		print_format("Storybit:", self.id),
	}
	if fo then
		local desc = _InternalTranslate(self:PrepareT(fo:GetDescription(), fo, "ignore_localization"), nil, false)
		texts[#texts + 1] = print_format("Source:", fo.class, desc)
	end
	local text = table.concat(texts, "\n")
	assert(false, text)
end

-- called with both StoryBitOutcome and StoryBit parameter
function StoryBitState:ProcessOutcomeEffects(outcome, parentobj_text)
	for _, effect in ipairs(outcome.Effects) do
		if effect:ValidateObject(self.object, parentobj_text) then
			if config.StoryBitLogPrints then
				local log_msg = "Story bits: Effect triggered - " .. effect.class
				if effect:HasMember("Effects") and type(effect.Effects) == "table" and #effect.Effects > 0 then
					log_msg = log_msg .. ": "
					for i = 1, #effect.Effects do
						if i == #effect.Effects then
							log_msg = log_msg .. effect.Effects[i].class
						else
							log_msg = log_msg .. effect.Effects[i].class .. ", "
						end
					end
				end
				StoryBitPrint(log_msg)
			end
			effect:Execute(self.map, self.object, self)
		end
	end
	self:DisableStoryBits(outcome.Disables)
	self:EnableStoryBits(outcome.Enables)
end

function StoryBitState:DisableStoryBits(list, disabled_by)
	if #list == 0 then return end
	disabled_by = disabled_by or self
	StoryBitLog("["..StoryBitFormatGameTime().."]", disabled_by.id, "disables storybits:", table.concat(list, ", "))
	local waiting = g_StoryBitStates
	local running = g_StoryBitActive
	for _, id in ipairs(list) do
		local storybit_state = waiting[id]
		if storybit_state then
			storybit_state:delete()
		end
		if running[id] then
			local to_delete = {}
			for i=#running,1,-1 do
				local storybit_state = running[i]
				if storybit_state.id == id then
					to_delete[#to_delete + 1] = storybit_state
				end
			end
			for _, storybit_state in ipairs(to_delete) do
				storybit_state:delete()
			end
		end
	end
end

function StoryBitState:EnableStoryBits(list, enabled_by)
	if #list == 0 then return end
	enabled_by = enabled_by or self
	StoryBitLog("["..StoryBitFormatGameTime().."]", enabled_by.id, "activates storybits:", table.concat(list, ", "))
	for _, id in ipairs(list) do
		local storybit_state = g_StoryBitStates[id]
		if not storybit_state then
			local storybit = StoryBits[id]
			if not storybit then
				self:ShowError(false, "No such storybit", id)
			else
				assert(not storybit.Enabled)
				StoryBitState:new{
					id = id,
					map = enabled_by.map,
					object = storybit.InheritsObject and enabled_by.object or nil,
					inherited_title = enabled_by:GetTitle(),
					inherited_image = enabled_by:GetImage(),
				}
			end
		end
	end
end


----- StoryBit trigger engine

function StoryBitTrigger(msg, map, object)
	assert(type(map) == "table" and map:IsValid())
	if IsStoryBitsDisabled() then
		return
	end
	
	local states = g_StoryBitCategoryStates[msg]
	if states == nil then StoryBitLog("["..StoryBitFormatGameTime().."]", "Trigger", msg, "- no active story bits with this trigger!") return end

	local class = object and object.class or ""
	StoryBitLogScope("["..StoryBitFormatGameTime().."]", "Trigger", msg, class, "on", map.name)

	-- process follow ups if present
	local follow_ups = states["FollowUp"]
	if follow_ups and follow_ups:TryActivateStoryBit(map, object) then
		StoryBitLogScopeEnd()
		return
	end

	-- gather categories with this trigger
	if g_StoryBitTesting then
		local category = StoryBitCategoryTestingPick(map, states, object)
		if category then
			category:TryActivateStoryBit(map, object)
		end
	else
		local total, random = 0, AsyncRand(100)
		local activated = false
		for category_name, category in pairs(states) do
			if category_name ~= "FollowUp" and category:CheckPrerequisites(map, object) then
				local category_preset = StoryBitCategories[category_name]
				local chance = category_preset and category_preset.Chance or 0
				if random >= 0 and random < chance then
					-- the execution passes through here just once, guaranteed
					if StoryBitGetGameTime() < category.cooldown_end then
						StoryBitLog("Category", category.id, "rejected due to cooldown")
					elseif msg == "StoryBitTick" and #category.storybit_states > 0 then
						-- calculate sleep time to distribute the load of checking prerequisites (try to fit in 1/10 the tick time)
						local sleep_time = (const.StoryBits.TickDuration / 10) / #category.storybit_states
						assert(sleep_time ~= 0)
						CreateGameTimeThread(function() category:TryActivateStoryBit(map, object, Clamp(sleep_time, 1, 10)) end)
					else
						category:TryActivateStoryBit(map, object)
					end
					activated = true
				end
				random = random - chance
				total = total + chance
			end
		end
		assert(total <= 100, string.format("Total chance of categories with trigger %s exceeds 100%%.", msg))
		--[[
		if not activated then
			StoryBitLog("No category was selected for activation (due to chance)")
		end
		--]]
	end
	
	StoryBitLogScopeEnd()
end

function OnMsg.Autorun()
	if const.StoryBits.TickDuration then
		table.insert(StoryBitTriggersCombo, 1, { text = "Tick", value = "StoryBitTick" })
	end
end

GameTimeRepeat("StoryBitsTickThread", const.StoryBits.TickDuration, function(dt)
	if not next(StoryBits) then return end -- no StoryBits defined
	if rawget(_G, "g_StoryBitsLogOld") then
		GedRebindRoot(g_StoryBitsLogOld, g_StoryBitsLog)
		g_StoryBitsLogOld = false
	end

	if not dt then
		ForEachPreset("StoryBit", function(storybit)
			if storybit.Enabled and (storybit.EnableChance == 100 or AsyncRand(100) < storybit.EnableChance) then
				StoryBitState:new{ id = storybit.id }
			end
		end)
	end

	for _, map in ipairs(LoadedMaps) do
		if map.City then
			StoryBitTrigger("StoryBitTick", map, nil)
		end
	end
end, function () return Game and const.StoryBits.TickDuration end)

function ForceActivateStoryBit(id, map, object, immediate, activated_by, no_cooldown)
	assert(type(map) == "table" and map:IsValid())
	local storybit_state = g_StoryBitStates[id] or StoryBitState:new{ id = id }
	storybit_state.object = object
	if activated_by then
		storybit_state.inherited_title = activated_by:GetTitle()
		storybit_state.inherited_image = activated_by:GetImage()
	end
	-- the prerequisites have not been checked, do it now as they might pick an object for the story bit
	storybit_state:CheckPrerequisites(map, object, "force")
	storybit_state:ActivateStoryBit(map, nil, immediate)
	if not no_cooldown then
		GetStoryBitCategoryState(id):TriggerCooldowns()
	end
end

function GedRpcTestStoryBit(socket, storybit)
	if not GameState.gameplay or not storybit then return end
	ForceActivateStoryBit(storybit.id, CurrentMap, SelectedObj, "immediate")
end

function GedRpcTestPrerequisitesStoryBit(socket, storybit)
	if not GameState.gameplay or not storybit then return end

	local output = {}
	local id = storybit.id
	local storybit_state = g_StoryBitStates[id] or StoryBitState:new{ id = id, object = SelectedObj }
	for i, p in ipairs(storybit_state:TestPrerequisites(storybit_state.object)) do
		table.insert(output, string.format("Prerequisite %d: %s --> %s", i, p.text, p.res))
	end

	storybit_state.object = SelectedObj
	for i, p in ipairs(storybit_state:TestCategoryPrerequisites(storybit_state.object)) do
		table.insert(output, string.format("Category prerequisite %d: %s --> %s", i, p.text, p.res))
	end
	
	socket:ShowMessage("Test Prerequisites", table.concat(output, "\n"))
end

function GedRpcStatSheetStoryBit(socket, story_bit)
	local all_story_bits = #table.keys(StoryBits)
	local story_bit_texts = 0
	local story_bit_chains = 0
	local story_bits_by_groups = {}
	
	local replies_sponsor = {}
	for _, sponsor in ipairs(Presets.MissionSponsorPreset.Default) do
		if sponsor.id ~= "random" and sponsor.id ~= "None" then
			replies_sponsor[sponsor.id] = 0
		end
	end
	
	local replies_commander = {}
	for _, sponsor in ipairs(Presets.CommanderProfilePreset.Default) do
		if sponsor.id ~= "random" and sponsor.id ~= "None" then
			replies_commander[sponsor.id] = 0
		end
	end
	
	for name, story_bit in pairs(StoryBits) do
		if story_bit.Text then
			story_bit_texts = story_bit_texts + 1
		end
		if story_bit.Enabled == true then
			story_bit_chains = story_bit_chains + 1
			if story_bit.group then
				if not story_bits_by_groups[story_bit.group] then
					story_bits_by_groups[story_bit.group] = 0
				end
				story_bits_by_groups[story_bit.group] = story_bits_by_groups[story_bit.group] + 1
			end
		end
		for idx, element in ipairs(story_bit) do
			if IsKindOf(element, "StoryBitReply") and element.Prerequisite then
				if IsKindOf(element.Prerequisite, "IsSponsor") then
					local sponsor = element.Prerequisite.SponsorName
					replies_sponsor[sponsor] = replies_sponsor[sponsor] + 1
				elseif IsKindOf(element.Prerequisite, "IsSponsors") then
					for _, sponsor in pairs(element.Prerequisite.Sponsors) do
						replies_sponsor[sponsor] = replies_sponsor[sponsor] + 1
					end
				elseif IsKindOf(element.Prerequisite, "IsCommander") then
					local commander = element.Prerequisite.CommanderProfile
					replies_commander[commander] = replies_commander[commander] + 1
				elseif IsKindOf(element.Prerequisite, "IsCommander2") then
					replies_commander[element.Prerequisite.CommanderProfile1] = replies_commander[element.Prerequisite.CommanderProfile1] + 1
					replies_commander[element.Prerequisite.CommanderProfile2] = replies_commander[element.Prerequisite.CommanderProfile2] + 1
				end
			end
		end
	end
	local text = {}
	text[#text + 1] = string.format("Total Story Bits: %d\n\nStory Bit Chains: %d\n\nStory Bit Text: %d\n\nCommander Profiles as conditions in Story Bits: \n", all_story_bits, story_bit_chains, story_bit_texts)
	for commander, count in pairs(replies_commander) do 
		text[#text + 1] = string.format("\t- %s: %d", Presets.CommanderProfilePreset.Default[commander].display_name[2], count)
	end
	text[#text + 1] = "\nMission Sponsors as conditions in Story Bits: "
	for sponsor, count in pairs(replies_sponsor) do 
		text[#text + 1] = string.format("\t- %s: %d", Presets.MissionSponsorPreset.Default[sponsor].display_name[2], count)
	end
	text[#text + 1] = "\nStory Bit Chains by groups:"
	for group, count in pairs(story_bits_by_groups) do 
		text[#text + 1] = string.format("\t- %s: %d", group, count)
	end
	socket:Rpc("rpcApp", "ShowMessage", "Story Bits Stats sheet" , table.concat(text, "\n"))
end

function GedRpcConditionsStoryBits(socket, story_bit)
	local conditions = {}
	for name, story_bit in pairs(StoryBits) do
		for idx, element in ipairs(story_bit) do
			if IsKindOf(element, "StoryBitReply") and element.Prerequisite then
				local cond_class = element.Prerequisite.class
				if not conditions[cond_class] then
					conditions[cond_class] = {count = 0, story_bits = {}}
				end
				conditions[cond_class].count = conditions[cond_class].count + 1
				conditions[cond_class].story_bits[#conditions[cond_class].story_bits + 1] = story_bit.id
			end
		end
	end
	local text = {}
	for cond_class, elements in pairs(conditions) do
		table.sort(elements.story_bits)
		text[#text + 1] = string.format("%s used %d times in:", cond_class, elements.count)
		for _, story_bits in ipairs(elements.story_bits) do
			text[#text + 1] = string.format("\t- %s", story_bits)
		end
		text[#text + 1] = ""
	end
	socket:Rpc("rpcApp", "ShowMessage", "Conditions used in Replies" , table.concat(text, "\n"))
end

----- Override these in the game Lua code

function IsStoryBitsDisabled()
end

function IsStoryBitObjectValid(obj)
	-- override to check for object-specific validity, e.g. is the unit alive
	if obj:IsKindOf("CObject") then
		return IsValid(obj)
	end
	return true
end

function AddStoryBitNotification(id, map, title, text, dismissable, callback)
	-- display a notification about a StoryBit with the specified 'title' and 'text', invoke 'callback(id)' when the notification is clicked
end

function RemoveStoryBitNotification(id, map)
	-- remove the notification with the provided id
end

function WaitStoryBitPopup(title, voiced_text, text, actor, image, choices, choice_enabled, choice_extra_texts, ...)
	-- display a game popup with the specified parameters
	-- 'choices' is an array of T values
	-- 'choice_enabled' specifies which choices are enabled
	-- 'choice_extra_texts' specifies optional extra comments for each choice, e.g. why is this choice present / not present
	local context = {
		translate = true,
		title = title,
		text = text,
		disabled = {},
	}
	local choices_count = #choices
	for i, choice in ipairs(choices) do
		context["choice" .. i] = T{10551, "<choice><newline><extra_text>", choice = choices[i], extra_text = choice_extra_texts[i]}
		context.disabled[i] = not choice_enabled[i]
	end
	return WaitPopupChoice(false, context)
end

function StoryBitFormatCost(cost)
	return T{1000828, "<cost>", cost = cost}
end

function StoryBitCheckCost(cost)
	return true
end

function StoryBitPayCost(cost)
end

-- for a turn-based game, this could be the number of the turn instead; cooldown logic uses this function
function StoryBitGetGameTime()
	return GameTime()
end

-- for the Delay property; for a turn-based game 'time' will likely to be number of turns, and this should be reimplemented
function StoryBitDelay(time)
	Sleep(time)
end

-- formats time-stamps for the Story Bit Log debug utility
function StoryBitFormatGameTime()
	local time = GameTime() / 1000
	return (time / 3600) .. ":" .. (time / 60 % 60) .. ":" .. (time % 60)
end

function DumpStoryBits()
	ForEachPreset("StoryBit", function(storybit)
		if storybit.Enabled then
			local category = GetStoryBitCategoryState(storybit.id)
			local idx = table.find_value(category.storybit_states, "id", storybit.id)
			if not idx then
				print(storybit.id)
			end
		end
	end)
end

function DescribeStoryBits(dest_folder)
	local function AddText(tbl, indent, ...)
		tbl[#tbl + 1] = print_format(...)
		tbl[#tbl + 1] = "\n"
		for i = 1,indent do
			tbl[#tbl + 1] = "    "
		end
	end
	local function GetText(obj, indent)
		if IsT(obj) then
			return _InternalTranslate(obj)
		elseif type(obj) == "table" then
			indent = (indent or 0) + 1
			local tbl = {}
			local init
			if obj.class then
				local def = g_Classes[obj.class]
				AddText(tbl, indent, obj.class)
				for _, prop in ipairs(obj:GetProperties()) do
					local id = prop.id
					local value = obj:GetProperty(id)
					local default = def:GetProperty(id)
					if value ~= default then
						local text = GetText(value, indent) or ""
						if text ~= "" then
							AddText(tbl, indent, id, "=", text)
						end
					end
				end
			else
				AddText(tbl, indent)
				init = #tbl
			end
			for _, value in ipairs(obj) do
				local text = GetText(value, indent) or ""
				if text ~= "" then
					AddText(tbl, indent, text)
				end
			end
			if init and init == #tbl then
				return
			end
			return table.concat(tbl)
		elseif type(obj) ~= "function" then
			return tostring(obj)
		end
	end
	CreateRealTimeThread(function()
		local count, errs = 0, 0
		dest_folder = dest_folder or "AppData/StoryBitDscr"
		local err = AsyncCreatePath(dest_folder)
		if err then
			print(err, "while trying to create path", ConvertToOSPath(dest_folder))
			return
		end
		print("Describing story bits...")
		local texts = {}
		local function Describe(preset)
			local text = GetText(preset)
			local err = AsyncStringToFile(dest_folder .. "/" .. preset.id .. ".txt", text)
			if err then
				errs = errs + 1
				print(preset.id, "failed to save:", err)
				return
			end
			count = count + 1
			print(preset.id)
			texts[#texts + 1] = text
			texts[#texts + 1] = "\n\n------------------------------------------------------------------\n\n"
		end
		ForEachPreset("StoryBit", Describe)
		ForEachPreset("StoryBitCategory", Describe)
		local err = AsyncStringToFile(dest_folder .. "/__ALL__.txt", texts)
		print("\n", count, "presets described in", ConvertToOSPath(dest_folder))
		if errs > 0 then
			print(err, "preset descriptions failed")
		end
	end)
end

function StoryBitSaveTime(id)
	local timestamp = AccountStorage.StoryBitTimestamp or {}
	timestamp[id] = os.time()
	AccountStorage.StoryBitTimestamp = timestamp
	SaveAccountStorage(3000)
end

function DeleteStoryBitTestingBacklog()
	CreateRealTimeThread(function()
		local params = {
			title = Untranslated("Delete StoryBit Testing Backlog"),
			text = Untranslated("The testing backlog ensures that all events are tested before being triggered again. Are you sure to delete it?"),
			choice1 = Untranslated("OK"),
			choice1_img = "UI/CommonNew/message_box_ok.tga",
			choice2 = Untranslated("Cancel"),
			choice2_img = "UI/CommonNew/message_box_cancel.tga",
			start_minimized = false,
		}
		local res = WaitPopupNotification(false, params, nil, terminal.desktop)
		if res == 1 then
			AccountStorage.StoryBitTimestamp = nil
			SaveAccountStorage(3000)
		end
	end)
end

function StoryBitsSortForTesting(list)
	local timestamp = AccountStorage.StoryBitTimestamp or empty_table
	table.sort(list, function(a, b) return (timestamp[a.id] or 0) < (timestamp[b.id] or 0) end)
	return list
end

function StoryBitOutcomeTestingPick(outcomes, storybit)
	local ids = {}
	local id = storybit.id
	local counter = 0
	for _, outcome in ipairs(storybit) do
		if outcome:IsKindOf("StoryBitOutcome") then
			counter = counter + 1
			ids[outcome] = id .. "_outcome_" .. counter
		end
	end
	local timestamp = AccountStorage.StoryBitTimestamp or empty_table
	table.sort(outcomes, function(a, b)
		local ta = timestamp[ids[a]] or 0
		local tb = timestamp[ids[b]] or 0
		if ta < tb then
			return true
		end
		return a.Weight > b.Weight
	end)
	local result = outcomes[1]
	if not result then
		return
	end
	StoryBitSaveTime(ids[result])
	return result
end

function StoryBitCategoryTestingPick(map, states, object)
	local candidates
	for category_name, category in pairs(states) do
		if category_name ~= "FollowUp"
		and category:CheckPrerequisites(map, object)
		and StoryBitGetGameTime() >= category.cooldown_end
		and #category.storybit_states > 0 then
			candidates = candidates or {}
			candidates[#candidates + 1] = category
		end
	end
	if not candidates then
		return
	end
	local timestamp = AccountStorage.StoryBitTimestamp or empty_table
	local max_weight = 7*24*60*60 -- one week
	local now = os.time()
	local category = table.weighted_rand(candidates, function(category)
		local weight = 0
		for _, state in ipairs(category.storybit_states) do
			local weight_i = Min(max_weight, now - (timestamp[state.id] or 0))
			weight = weight + weight_i
		end
		local weight_cat = Min(max_weight, now - (timestamp[category.id] or 0))
		local weight_res = MulDivRound(weight, weight_cat, max_weight)
		return 1 + weight_res
	end)
	if category then
		StoryBitSaveTime(category.id)
		return category
	end
end

function ToggleStoryBitTesting()
	g_StoryBitTesting = not g_StoryBitTesting
	UpdateStoryBitTestingUI()
end

function UpdateStoryBitTestingUI() end -- override in project

function InterruptStoryBitSupressionTimes()
	for id, state in pairs(g_StoryBitStates) do
		local storybit = StoryBits[id]
		local supress_time = state:ResolveParam(storybit.SuppressTime)
		state.time_created = -supress_time
	end
end

if FirstLoad then
	old_FunctionObjectGetDesctiption = FunctionObject.GetDescription
end
function FunctionObject:GetDescription()
	if IsT(self.Description) and self.Description ~= "" and not IsUntranslated(self.Description) then
		return self.Description
	end
	
	if self.Negate then
		local negative_text = self.EditorViewNeg
		if negative_text and not IsUntranslated(negative_text) then
			return negative_text
		end
	else
		local positive_text = self.EditorView
		if positive_text and not IsUntranslated(positive_text) then
			return positive_text
		end
	end
	
	return old_FunctionObjectGetDesctiption(self)
end
