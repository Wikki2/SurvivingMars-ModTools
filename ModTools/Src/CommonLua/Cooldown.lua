function GetCooldownScalesCombo(obj, prop_meta)
	return GetTimeScalesCombo()
end

DefineClass.CooldownDef = {
	__parents = { "Preset", },
	properties = {
		{ category = "General", id = "DisplayName", name = "Display name",
			editor = "text", default = false, translate = true, },
		{ category = "General", id = "TimeScale", name = "Time scale",
			editor = "choice", default = "sec", items = function(...) return GetCooldownScalesCombo(...) end, },
		{ category = "General", id = "TimeMin", name = "Default min", help = "The time of the cooldown. If 'Default max' is specified, a random time between the two is chosen.",
			editor = "number", default = 1000,
			scale = function(obj) return obj.TimeScale end, },
		{ category = "General", id = "TimeMax", name = "Default max",
			editor = "number", default = false,
			scale = function(obj) return obj.TimeScale end, },
		{ category = "General", id = "MaxTime", name = "Max time", help = "The maximum time the cooldown can accumulate to.",
			editor = "number", default = false,
			scale = function(obj) return obj.TimeScale end, },
		{ category = "General", id = "InitialCooldownTime", name = "Initial cooldown time",
			editor = "class_list", default = false, base_class = "CooldownObj", inclusive = true, item_default = "",
			add_prop = true, prop_name = "Time", prop_default = 0, prop_scale = function(obj) return obj.TimeScale end, },
		{ category = "General", id = "ExpireMsg", name = "Send CooldownExpired message",
			editor = "bool", default = false },
		{ category = "General", id = "OnExpire", name = "OnExpire",
			editor = "script", default = false, params = "cooldown_obj, cooldown_def" },
		{ category = "Debug", id = "DebugActions", editor = "buttons", default = false,
			buttons = { { name = "Reset Cooldown", func = "DebugResetCooldown" } }
		},
	},
	GlobalMap = "CooldownDefs",
	EditorMenubarName = "Cooldowns",
	EditorMenubar = "Editors.Lists",
	EditorIcon = "CommonAssets/UI/Icons/cooldown.png",
	EditorViewPresetPostfix = Untranslated("<GetCrossRefText> <color 220 165 18><GetActiveCooldowns></color>"),
	EditorCustomActions = {
		{
			FuncName = "CooldownsRefreshInEditor",
			Icon = "CommonAssets/UI/Ged/play.tga",
			Menubar = "Actions",
			Name = "Refresh cooldowns",
			Rollover = "Refreshes displayed cooldowns",
		},
	},
}

local function show_cooldown(self, str, obj, obj_name)
	if not IsKindOf(obj, "CooldownObj") then return str end
	local time = obj:GetCooldown(self.id)
	if not time then return str end
	local HourDuration = const.Scale.h or const.DayDuration and const.DayDuration * 24 or 60*60*1000
	local DayDuration = const.DayDuration or 24 * HourDuration
	local time_str
	local days = time / DayDuration
	time = time % DayDuration
	if days > 0 then
		return string.format("%s%s%s: %dd%02dh%02dm%02ds", str, str == "" and "" or " ", obj_name,
			days, time / HourDuration, (time % HourDuration) / (HourDuration/60), (time % (HourDuration/60)) / (HourDuration/60/60))
	end
	return string.format("%s%s%s: %dh%02dm%02ds", str, str == "" and "" or " ", obj_name,
		time / HourDuration, (time % HourDuration) / (HourDuration/60), (time % (HourDuration/60)) / (HourDuration/60/60))
end

function CooldownDef:GetActiveCooldowns()
	local str = ""
	str = show_cooldown(self, str, Game, "Game")
	str = show_cooldown(self, str, UIPlayer, "UIPlayer")
	str = show_cooldown(self, str, SelectedObj, "Selected")
	return Untranslated(str)
end

function CooldownsRefreshInEditor(root, obj, context)
	ObjModified(Presets.CooldownDef)
end


DefineClass.CooldownObj = {
	__parents = { "InitDone" },
	cooldowns = false,
	cooldowns_thread = false,
}

function CooldownObj:Init()
	self.cooldowns = {}
	ForEachPreset("CooldownDef", function(preset, group, self)
		for _, initial in ipairs(preset.InitialCooldownTime) do
			if self:IsKindOf(initial[1]) then
				self:SetCooldown(preset.id, initial[2])
			end
		end
	end, self)
	
	if debug_CooldownObjs then
		debug_CooldownObjs[self] = true
	end
end

function CooldownObj:Done()
	self.cooldowns = nil
	DeleteThread(self.cooldowns_thread)
	self.cooldowns_thread = nil
	
	if debug_CooldownObjs then
		debug_CooldownObjs[self] = nil
	end
end

function CooldownObj:GetCooldown(cooldown_id)
	local cooldowns = self.cooldowns
	local time = cooldowns and cooldowns[cooldown_id]
	if not time or time == true then return time end
	time = time - GameTime()
	if time >= 0 then
		return time
	end
	cooldowns[cooldown_id] = nil
end

function CooldownObj:GetCooldowns()
	for id in pairs(self.cooldowns) do
		self:GetCooldown(id)
	end
	return self.cooldowns
end

function CooldownObj:OnCooldownExpire(cooldown_id)
	local def = CooldownDefs[cooldown_id]
	assert(def)
	if def.ExpireMsg then
		Msg("CooldownExpired", self, cooldown_id, def)
	end
	local OnExpire = def.OnExpire
	if OnExpire then
		return OnExpire(self, def)
	end
end

function CooldownObj:DefaultCooldownTime(cooldown_id, def)
	def = def or CooldownDefs[cooldown_id]
	local min, max = def.TimeMin, def.TimeMax
	if not max or min > max then
		return min < 0 and true or min
	end
	return InteractionRandRange(min, max, cooldown_id)
end

function CooldownObj:SetCooldown(cooldown_id, time, max)
	local cooldowns = self.cooldowns
	if not cooldowns then return end
	local def = CooldownDefs[cooldown_id]
	assert(def)
	if not def then return end
	time = time or self:DefaultCooldownTime(cooldown_id, def)
	local prev_time = cooldowns[cooldown_id]
	local now = GameTime()
	if time == true then
		cooldowns[cooldown_id] = true
	else
		if max then
			if prev_time == true or prev_time and prev_time - now >= time then
				return
			end
		end
		time = Min(time, def.MaxTime)
		cooldowns[cooldown_id] = now + time
		if def.OnExpire or def.ExpireMsg then
			if IsValidThread(self.cooldowns_thread) then
				Wakeup(self.cooldowns_thread)
			else
				self.cooldowns_thread = CreateGameTimeThread(function(self)
					while self:UpdateCooldowns() do end
				end, self)
			end
		end
	end
	if not prev_time or prev_time ~= true and prev_time - now < 0 then
		Msg("CooldownSet", self, cooldown_id, def)
	end
end

function CooldownObj:ModifyCooldown(cooldown_id, delta_time)
	local cooldowns = self.cooldowns
	if not cooldowns or (delta_time or 0) == 0 then return end
	local def = CooldownDefs[cooldown_id]
	assert(def)
	local time = cooldowns[cooldown_id]
	if not time or time == true then
		return
	end
	local now = GameTime()
	if time - now < 0 then
		assert(not (def.OnExpire or def.ExpireMsg)) -- messages with expiration effects should be removed by now
		cooldowns[cooldown_id] = nil
		return
	end
	cooldowns[cooldown_id] = now + Min(time + delta_time - now, def.MaxTime)
	if delta_time < 0 and (def.OnExpire or def.ExpireMsg) then
		Wakeup(self.cooldowns_thread)
	end
	return true
end

function CooldownObj:ModifyCooldowns(delta_time, filter)
	local cooldowns = self.cooldowns
	if not cooldowns or (delta_time or 0) == 0 then
		return
	end
	if delta_time <= 0 then
		Wakeup(self.cooldowns_thread)
	end
	local now = GameTime()
	for cooldown_id, time in sorted_pairs(cooldowns) do
		if time ~= true and time - now >= 0 or (not filter or filter(cooldown_id, time)) then
			cooldowns[id] = now + Min(time + delta_time - now, def.MaxTime)
		end
	end
end

function CooldownObj:RemoveCooldown(cooldown_id)
	local cooldowns = self.cooldowns
	if not cooldowns then return end
	local def = CooldownDefs[cooldown_id]
	assert(def)
	local time = cooldowns[cooldown_id]
	if time then
		cooldowns[cooldown_id] = nil
		if time == true or time - GameTime() >= 0 then
			self:OnCooldownExpire(cooldown_id)
		end
	end
end

function CooldownObj:RemoveCooldowns(filter)
	local cooldowns = self.cooldowns
	if not cooldowns then return end
	local removed
	local now = GameTime()
	for cooldown_id, time in sorted_pairs(cooldowns) do
		if not filter or filter(cooldown_id) then
			cooldowns[id] = nil
			if time == true or time - now >= 0 then
				removed = removed or {}
				removed[#removed + 1] = id
			end
		end
	end
	for _, id in ipairs(removed) do
		self:OnCooldownExpire(id)
	end
end

function CooldownObj:UpdateCooldowns()
	local cooldowns = self.cooldowns
	if not cooldowns then return end
	local now = GameTime()
	local next_time
	local CooldownDefs = CooldownDefs
	while true do
		local expired, more_expired
		for cooldown_id, time in pairs(cooldowns) do
			if time ~= true then
				local def = CooldownDefs[cooldown_id]
				time = time - now
				if time <= 0 then
					if def.OnExpire or def.ExpireMsg then
						if expired then
							more_expired = true
							if expired > cooldown_id then
								expired = cooldown_id
							end
						else
							expired = cooldown_id
						end
					else
						cooldowns[cooldown_id] = nil
					end
				else
					if def.OnExpire or def.ExpireMsg then
						next_time = Min(next_time, time)
					end
				end
			end	
		end
		if expired then
			cooldowns[expired] = nil
			self:OnCooldownExpire(expired)
		end
		if not more_expired then break end
	end
	if next_time then
		WaitWakeup(next_time)
		return true -- get called again
	end
	self.cooldowns_thread = nil
end

function CooldownObj:GetDynamicData(data)
	local cooldowns = self.cooldowns
	if not cooldowns then return end
	local now = GameTime()
	for cooldown_id, time in pairs(cooldowns) do
		if time ~= true and time - now < 0 then
			cooldowns[cooldown_id] = nil
		end
	end
	data.cooldowns = next(cooldowns) and cooldowns or nil
end

function CooldownObj:SetDynamicData(data)
	local cooldowns = data.cooldowns
	if not cooldowns then
		self.cooldowns = {}
		DeleteThread(self.cooldowns_thread)
		self.cooldowns_thread = nil
		return
	end
	self.cooldowns = cooldowns
	local CooldownDefs = CooldownDefs
	for cooldown_id, time in pairs(cooldowns) do
		local def = CooldownDefs[def]
		if not def then
			cooldowns[cooldown_id] = nil
		elseif time ~= true then
			if def.OnExpire or def.ExpireMsg then
				if IsValidThread(self.cooldowns_thread) then
					Wakeup(self.cooldowns_thread)
				else
					self.cooldowns_thread = CreateGameTimeThread(function(self)
						while self:UpdateCooldowns() do end
					end, self)
				end
				return
			end
		end
	end
	DeleteThread(self.cooldowns_thread)
	self.cooldowns_thread = nil
end

function CooldownObj:CheatClearCooldowns()
	local cooldowns = self.cooldowns
	if not cooldowns then return end
	for cooldown_id in pairs(cooldowns) do
		cooldowns[cooldown_id] = nil
		self:OnCooldownExpire(cooldown_id)
	end
	self.cooldowns_thread = nil
	ObjModified(self)
end


function CheckCooldowns(obj, cooldowns)
	if not obj then return end
	for _, cooldown_id in ipairs(cooldowns) do
		if obj:GetCooldown(cooldown_id) then
			return cooldown_id
		end
	end
end

function SetCooldowns(obj, cooldowns)
	if not obj then return end
	for _, cooldown_id in ipairs(cooldowns) do
		obj:SetCooldown(cooldown_id)
	end
end


----- ScriptCheckCooldown

DefineClass.ScriptCheckCooldown = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Cooldown", 
			editor = "preset_id", default = "Disabled", preset_class = "CooldownDef", },
	},
	HasNegate = true,
	EditorName = "Check cooldown",
	EditorSubmenu = "Conditions",
	Documentation = "Checks if a given cooldown is active.",
	Params = "Object:CooldownObj",
}

function ScriptCheckCooldown:GetEditorView()
	return string.format("%s: Cooldown %s is %sactive", self:GetView(self.Param1), self.Cooldown, self.Negate and "not " or "")
end

function ScriptCheckCooldown:GenerateCode(pstr, indent)
	if self.Negate then
		pstr:append("not ")
	end
	self:AddCodeTemplate(pstr, indent, "$self.Param1:GetCooldown(self.Cooldown)")
end


----- ScriptModifyCooldown

DefineClass.ScriptModifyCooldown = {
	__parents = { "ScriptSimpleStatement" },
	properties = {
		{ id = "Action",
			editor = "choice", default = "add", items = { "add", "modify", "remove" }, },
		{ id = "Cooldown",
			editor = "preset_id", default = "Disabled", preset_class = "CooldownDef", },
		{ id = "TimeScale", name = "Time Scale",
			editor = "choice", default = "sec", items = function(...) return GetCooldownScalesCombo(...) end,
			no_edit = function(self) return self.Action == "remove" end, },
		{ id = "TimeMin", name = "Time min", help = function(self) return self.Action == "add" and "If time is not provided the default time from the cooldown definition is used." end,
			editor = "number", default = false,
			scale = function(self) return self.TimeScale end,
			no_edit = function(self) return self.Action == "remove" end, },
		{ id = "TimeMax", name = "Time max", help = function(self) return self.Action == "add" and "If time is not provided the default time from the cooldown definition is used." end,
			editor = "number", default = false,
			scale = function(self) return self.TimeScale end,
			no_edit = function(self) return self.Action == "remove" or not self.TimeMin end, },
	},
	EditorName = "Add/modify/remove cooldown",
	EditorSubmenu = "Effects",
	Documentation = "Sets a new named cooldown to an object, or removes/modifies an existing one.",
	Params = "Object:CooldownObj",
}

function ScriptModifyCooldown:GetEditorView()
	if self.Action == "add" or self.Action == "modify" then
		local range = ""
		if self.TimeMin then range = range .. " <FormatScale(TimeMin,TimeScale)>" end
		if self.TimeMax then range = range .. " - <FormatScale(TimeMax,TimeScale)>" end
		if self.TimeMin or self.TimeMax then range = range .. " <TimeScale>" end
		return Untranslated(self.Action == "add" and
			string.format("<GetView(Param1)>: Set cooldown <Cooldown>%s", range) or
			string.format("<GetView(Param1)>: Add%s to cooldown <Cooldown>", range))
	elseif self.Action == "remove" then
		return Untranslated("<GetView(Param1)>: Clear cooldown <Cooldown>.")
	end
end

function ScriptModifyCooldown:GenerateCode(pstr, indent)
	if self.Action == "add" then
		if self.TimeMin and self.TimeMax then
			self:AddCodeTemplate(pstr, indent, "$self.Param1:SetCooldown(self.Cooldown, InteractionRandRange(self.TimeMin, self.TimeMax, self.Cooldown))")
		elseif self.TimeMin then
			self:AddCodeTemplate(pstr, indent, "$self.Param1:SetCooldown(self.Cooldown, self.TimeMin)")
		else
			self:AddCodeTemplate(pstr, indent, "$self.Param1:SetCooldown(self.Cooldown)")
		end
	elseif self.Action == "modify" then
		if self.TimeMax then
			self:AddCodeTemplate(pstr, indent, "$self.Param1:ModifyCooldown(self.Cooldown, InteractionRandRange(self.TimeMin, self.TimeMax, self.Cooldown))")
		else
			self:AddCodeTemplate(pstr, indent, "$self.Param1:ModifyCooldown(self.Cooldown, self.TimeMin)")
		end
	elseif self.Action == "remove" then
		self:AddCodeTemplate(pstr, indent, "$self.Param1:RemoveCooldown(self.Cooldown)")
	end
end

function ScriptModifyCooldown:GetError()
	if self.Action == "modify" and not self.TimeMin then
		return "Please specify time to add to the cooldown."
	end
end


----- Debug

if FirstLoad then
debug_CooldownObjs = setmetatable({}, weak_keys_meta)
end

function DebugResetCooldown(cooldown)
	local id = cooldown.id
	for cooldown_obj, _ in pairs(debug_CooldownObjs) do
		if cooldown_obj then
			cooldown_obj:RemoveCooldown(id)
		end
	end
end