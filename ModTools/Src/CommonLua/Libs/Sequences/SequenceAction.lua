DefineClass.SequenceAction = {
	__parents = { "PropertyObject" },
	__hierarchy_cache = true,
	
	properties = {
		{ id = "DevInfo", name = "Dev info", default = "", editor = "text", category = "General", dont_save = true},
		{ id = "comment", name = "Comment", default = "", editor = "text", category = "General"},
		{ id = "description", name = "Description", default = "", editor = "text", category = "General"},
	},
	
	PropertyTranslation = false,

	Menu = "Wait", 
	MenuName = false, 
	MenuSection = 1,
	RestrictToList = false,
	
	Shortcut = "",
	Button = "",

	mutable = false, -- true if the action modifies its members during Exec (typically when Cleanup is present)
}

function SequenceAction:GetDevInfo()
	local id_info = ''
	if self:HasMember('sa_id') and self.sa_id then 
		id_info = id_info .. string.format("sa_id=%d ", self.sa_id)
	end
	if self:HasMember('parent') and self.parent then 
		id_info = id_info .. string.format("parent=%d ", self.parent)
	end
	if self:HasMember('else_block') and self.else_block then 
		id_info = id_info .. string.format("else_block=%d ", self.else_block)
	end
	if self:HasMember('end_block') and self.end_block then 
		id_info = id_info .. string.format("end_block=%d ", self.end_block)
	end
	return string.format("%s %s('%s' -> '%s')", self.class, id_info, self:HasMember("Menu") and IsT(self.Menu) and TDevModeGetEnglishText(self.Menu) or "", tostring(self.MenuName))
end

SequenceAction.GetDynamicData = empty_func

function SequenceAction:ResolvePlayer()
	local players = s_SeqListPlayers or ""
	for i = 1, #players do
		local player = players[i]
		local list = player.seq_list
		for j = 1, #list do
			local seq = list[j]
			for k = 1,#seq do
				if seq[k] == self then
					return {
						player = player,
						list = list,
						seq = seq,
						ip = k,
						state = player.seq_states[seq.name],
					}
				end
			end
		end
	end
end

function SequenceAction:EstimateDuration()
	return 0
end

function SequenceAction:OnCreate(sequence, ip, seq_list)
	-- called when an action is first created and added to a sequence
end

function SequenceAction:OnDelete(sequence)
	-- called before an action is deleted from a sequence
end

function SequenceAction:UndoDelete(sequence)
	-- called to undo the actions performed by OnDelete
end

function SequenceAction:Exec(sequence_player, ip)
	-- called in a thread to execute the action
end

function SequenceAction:Cleanup(sequence_player, ok)
	-- called to cleanup the action 
	-- if Exec() returned ok is true
end

function SequenceAction:DeclareRegisters(register_types)
	-- called to declare the registers used by the action in the form register_types[name] = type
	-- register_types["count"] = "number"
end

function SequenceAction:DeclareParams(params)
	-- called to declare external parameters in an array of {name, type, value} triples
	-- params[#params + 1] = {self.param_name, self.param_type, self.param_default)
end

function SequenceAction:GetEditorViewIndent()
	local seq = GetParentTable(self)
	if not seq then return descr end
	local idx = table.find(seq, self) or 0
	return string.rep("    ", seq:CalcIndent(idx))
end

function SequenceAction:GetEditorView()
	return Untranslated(self:GetEditorViewIndent()) .. T{self:ShortDescription(), b = "<color 50 50 255 >" , ["/b"] = "</color>"}
end

function SequenceAction:ShortDescription()
	return self.MenuName or string.sub(self.class, 4)
end

function SequenceAction:IndentChange()
	return 0, 0
end

function SequenceAction:GetVoiceover()
	return false
end

local voice_components = { "voice", "description_voiced", "fail_voiced" }

function SequenceAction:WarningsCheck(player)
	-- use player:Error here to indicate a detected problem with this
	-- sequence action's properties, e.g. empty property that's required

	for i = 1, #voice_components do
		local component = voice_components[i]
		if self:HasMember(component) then
			local voice = _InternalTranslate(self[component])
			if string.find(voice, "<.*>") then
				player:Error(self, "<tag> in \"voiced component "..voice.."\"")
			end
		end
	end
end

function SequenceAction:PropertyChanged(prop_id, old_value)
end

function SequenceAction:HasLocalizedProperties()
	local props = self:GetProperties()
	local translate
	for i=1, #props do
		local prop = props[i]
		if prop.translate then
			local no_edit = prop.no_edit or false
			if type(no_edit) == "function" then
				no_edit = no_edit(self, prop.id)
			end
			if not no_edit then
				return true
			end
		end
	end
end

DefineClass.SA_ID = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "sa_id", default = false, editor = "number", no_edit = true},
	},
}

function SA_ID:OnCreate(sequence, ip)
	SequenceAction.OnCreate(self, sequence, ip)
	self.sa_id = sequence:FindFreeId()
end
	
DefineClass.SA_WaitBase = {
	__parents = { "SequenceAction" },
	properties = {
		{ id = "NetSync", name = "Net Sync", default = true, editor = "bool", category = "General", help = "Sync the ending of this wait in async multiplayer"},
		{ id = "IterInfo", name = "Iterations", default = "", editor = "text", category = "General", dont_save = true, read_only = true, developer = true, help = "Sync / Local iterations"},
	},
	msg = "",
	duration = 1423,
	rand_duration = 100,
	loops = false,
	meta = false,
}

function SA_WaitBase:Getmsg(player, ip, sequence, registers)
	return self.msg
end

function SA_WaitBase:StopWait()
	return false
end

function SA_WaitBase:StartWait()
	return true
end

function SA_WaitBase:EndWait(meta, param)
end

-- Handle message results via static handlers to avoid losing data if two messages are fired in the same ms
GameVar("WaitingActions", {})
local IsStaticMsg = { [""] = true }
function OnMsg.ClassesPostprocess()
	ClassDescendants("SA_WaitBase", function(class_name, class)
		local msg = class.msg
		if msg == "" or IsStaticMsg[msg] then return end
		IsStaticMsg[msg] = true
		OnMsg[msg] = function(...)
			local metas = WaitingActions[msg] or ""
			for i=#metas,1,-1 do
				local meta = metas[i]
				if not IsValidThread(meta.thread) then
					table.remove(metas, i)
				elseif meta.action:StopWait(...) then
					meta.finished = true
					Msg(meta, ...)
				end
			end
		end
	end)
end

function SA_WaitBase:GetDynamicData(data)
	data.elapsed_time = self.meta and self.meta.start_time and (GameTime() - self.meta.start_time) or nil
end

function SA_WaitBase:Cleanup()
	local meta = self.meta
	if not meta then
		return
	end
	DeleteThread(meta.sync_thread)
	DeleteThread(meta.msg_thread)
	local metas = WaitingActions[meta.static_msg] or ""
	if #metas > 0 then
		table.remove_value(metas, meta)
		if #metas == 0 then
			WaitingActions[meta.static_msg] = nil
		end
	end
	self.meta = false
end

function SA_WaitBase:Exec(player, ip, sequence, registers, dynamic_data)
	local wait_thread = CurrentThread()
	local elapsed_time = dynamic_data and dynamic_data.elapsed_time or 0
	local start_time = GameTime() - (elapsed_time or 0)
	local meta = {
		thread = wait_thread,
		action = self,
		player = player,
		ip = ip,
		sequence = sequence,
		registers = registers,
		finished = false,
		start_time = start_time,
		sync_thread = false,
		msg_thread = false,
		static_msg = false,
	}
	self.meta = meta
	local wait = self:StartWait() and not self:StopWait()
	local seq_list = player.seq_list
	local should_sync = netInGame and not sequence.is_local and config.Network == "async" and self.NetSync
	local sync_iter, local_iter
	
	if should_sync then
		local seq_state = player.seq_states[sequence.name]
		sync_iter = seq_state.sync_iter or {}
		seq_state.sync_iter = sync_iter
		local_iter = seq_state.local_iter or {}
		seq_state.local_iter = local_iter
		meta.sync_thread = wait and CreateGameTimeThread(function()
			local msg_fired, msg_param
			while (sync_iter[ip] or 0) <= (local_iter[ip] or 0) do
				if not IsValidThread(wait_thread) then
					return
				end
				msg_fired, msg_param = WaitMsg("SequenceSync", 17393)
			end
			--print("MP sync:", sequence.name, ip, self.class, "sync", sync_iter[ip], "local", local_iter[ip])
			meta.finished = true
			Msg(meta, msg_param)
		end)
	end
	
	if wait then
		local interval, rand_interval
		local msg = self:Getmsg() or ""
		if msg == "" then
			-- repeat
			interval = self.duration
			rand_interval = self.rand_duration or 0
		elseif IsStaticMsg[msg] then
			-- static msg
			meta.static_msg = msg
			local metas = WaitingActions[msg] or {}
			WaitingActions[msg] = metas
			metas[#metas + 1] = meta
		else
			-- dynamic msg
			meta.msg_thread = CreateGameTimeThread(function()
				while IsValidThread(wait_thread) do
					local msg_fired, msg_param = WaitMsg(msg, 19391)
					if msg_fired then
						Msg(meta, msg_param)
					end
				end
			end)
		end
		
		local max_count = self.loops
		local count = 0
		local check_interval
		local _, msg_param
		while true do
			local msg_fired = true
			if not interval then
				check_interval = check_interval or (1369 + player:Random(300))
				msg_fired, msg_param = WaitMsg(meta, check_interval)
			else
				local rand = rand_interval > 0 and player:Random(rand_interval) or 0
				_, msg_param = WaitMsg(meta, interval + rand - elapsed_time)
			end
			if msg_fired and max_count then
				if count == max_count then break end
				count = count + 1
			end
			if meta.finished or self:StopWait() then
				break
			end
			elapsed_time = 0
		end
		meta.action:EndWait(meta, msg_param)
	end
	
	if should_sync then
		local new_iter = (local_iter[ip] or 0) + 1
		local_iter[ip] = new_iter
		if (sync_iter[ip] or 0) < new_iter then
			sync_iter[ip] = new_iter
			local restarts = s_SeqRestarts ~= 0 and s_SeqRestarts or nil
			NetEvent("SeqSync", seq_list.id, ip, sequence.name, new_iter, restarts)
		end
	end
	
	self:Cleanup()
end

function SA_WaitBase:GetIterInfo()
	local info = self:ResolvePlayer()
	if not info then return "" end
	local sync_iter = (info.state and info.state.sync_iter or empty_table)[info.ip] or 0
	local local_iter = (info.state and info.state.local_iter or empty_table)[info.ip] or 0
	if sync_iter == 0 and local_iter == 0 then return "" end
	return string.format("Sync %d / Local %d", sync_iter, local_iter)
end

local function IsScenarioPlayer(player, scenario)
	return player.seq_list.id == scenario and player.seq_list.class == "Scenario"
end

local function GetScenarioPlayer(scenario)
	local all_players = s_SeqListPlayers or ""
	for i = 1, #all_players do
		if IsScenarioPlayer(all_players[i], scenario) then
			return all_players[i]
		end
	end
end

local function SyncSeqState(seq_state, ip, iters)
	local sync_iter = seq_state.sync_iter or {}
	if (sync_iter[ip] or 0) < iters then
		sync_iter[ip] = iters
		seq_state.sync_iter = sync_iter
		assert(GameTime() < 1000 or iters - (seq_state.local_iter and seq_state.local_iter[ip] or 0) < 10, "Sequence desync too large!")
		Msg("SequenceSync")
	end
end

---- NetEvents isn't registered yet:
function OnMsg.Autorun() ----------------------------------------------------------------------
----
if config.Network == "sync" then
function NetEvents.SeqSync(scenario, ip, sequence, iters, restarts)
	restarts = restarts or 0
	if s_SeqRestarts > restarts then
		return
	elseif s_SeqRestarts == restarts then
		local player = GetScenarioPlayer(scenario)
		local seq_state = player and player.seq_states[sequence]
		if seq_state then
			SyncSeqState(seq_state, ip, iters)
			return
		end
	end
	-- player not yet executing the same sequence, postpone sync
	CreateGameTimeThread(function()
		local player = GetScenarioPlayer(scenario)
		local seq_state = player and player.seq_states[sequence]
		local start_wait = GameTime()
		while not seq_state or s_SeqRestarts ~= restarts do
			local _, seq_player, seq_name = WaitMsg("SequenceStart", 12379)
			if s_SeqRestarts > restarts or GameTime() - start_wait > 10*1000 then
				return
			elseif seq_name == sequence and IsScenarioPlayer(seq_player, scenario) then
				seq_state = seq_player.seq_states[sequence]
			end
		end
		SyncSeqState(seq_state, ip, iters)
	end)
end
end
----
end -- OnMsg.Autorun() -----------------------------------------------------------------------
----

DefineClass.SA_WaitTime = {
	__parents = { "SA_WaitBase" },
	
	properties = {
		{ id = "duration", name = "Duration (ms)", editor = "number" },
		{ id = "rand_duration", name = "Random Duration (ms)", editor = "number", help = "Additional random interval" },
	},
	
	MenuName = "Wait Time",
	Menu = "Logic",
	loops = 0,
	duration = 1000,
	rand_duration = 0,
}

function SA_WaitTime:ShortDescription()	
	return string.format("Wait %s %sms", 
		SequenceMarkup_Parameter(self.duration),
		(self.rand_duration > 0) and "+ ( 0 - " .. SequenceMarkup_Parameter(self.rand_duration).. ") " or ""
	)
end


local ConditionTypes = {
	{ text = "if <cond> then ... end", value = "if-then"},
	{ text = "if <cond> then ... else ... end", value = "if-then-else"},
	{ text = "while <cond> do ... end", value = "while-do"},
	{ text = "break if <cond>", value = "break-if"},
	{ text = "flag A = <cond>", value = "A="},
	{ text = "flag B = <cond>", value = "B="},
	{ text = "flag C = <cond>", value = "C="},
	{ text = "flag A = A or <cond>", value = "A|="},
	{ text = "flag A = A and <cond>", value = "A&="},
	{ text = "flag B = B or <cond>", value = "B|="},
	{ text = "flag B = B and <cond>", value = "B&="},
}

DefineClass.SA_Condition = {
	__parents = { "SA_ID" },
	
	properties = {
		{ id = "Form", name = "Type of condition", default = "if-then", editor = "dropdownlist", items = ConditionTypes},
		{ id = "end_block", default = false, editor = "number", no_edit = true},
		{ id = "else_block", default = false, editor = "number", no_edit = true},
	},
	
	Menu = "Logic",
}

function SA_Condition:OnCreate(sequence, ip)
	SA_ID.OnCreate(self, sequence, ip)
	self.end_block, self.else_block = false, false
	self:RebuildForm(sequence, ip)
end

function SA_Condition:OnDelete(sequence)
	self.end_block = self.end_block and sequence:FindById(self.end_block)
	if self.end_block then table.remove(sequence, self.end_block) end

	self.else_block = self.else_block and sequence:FindById(self.else_block)
	if self.else_block then table.remove(sequence, self.else_block) end
end

function SA_Condition:OnBreak(player, ip, seq, registers)
end

function SA_Condition:UndoDelete(sequence)
	if self.end_block then
		local id = sequence:FindFreeId()
		table.insert(sequence, self.end_block + 1, SA_Block:new{sa_id = id, parent = self.sa_id})
		self.end_block = id
	end
	if self.else_block then
		local id = sequence:FindFreeId()
		table.insert(sequence, self.else_block + 1, SA_Block:new{sa_id = id, parent = self.sa_id, is_else = true})
		self.else_block = id
	end
end

function SA_Condition:RebuildForm(sequence, ip)
	local function remove_by_id(id)
		id = sequence:FindById(id)
		if id then table.remove(sequence, id) end
	end
	
	local function place_block(ip)
		local id = sequence:FindFreeId()
		table.insert(sequence, ip, SA_Block:new{sa_id = id, parent = self.sa_id})
		return id
	end
	
	assert(self.end_block or not self.else_block, "Condition has else block without an end block " .. StoreErrorSource(sequence))
	
	if self.Form == "if-then" or self.Form == "while-do" then
		if self.end_block and self.else_block then
			remove_by_id(self.end_block)
			self.end_block = self.else_block
			self.else_block = nil
		elseif not self.end_block then
			self.end_block = place_block(ip + 1)
		end
	elseif self.Form == "if-then-else" then
		if not self.else_block then
			if self.end_block then
				self.else_block = self.end_block
				self.end_block = place_block((sequence:FindById(self.else_block) or ip) + 1)
			else
				self.end_block = place_block(ip + 1)
				self.else_block = place_block(ip + 1)
			end
		end
	else
		remove_by_id(self.end_block)
		remove_by_id(self.else_block)
		self.else_block = nil
		self.end_block = nil
	end
	
	local ip, action = sequence:FindById(self.end_block)
	if action then action.is_else = nil end
	
	ip, action = sequence:FindById(self.else_block)
	if action then action.is_else = true end
end

function SA_Condition:GetError()
	local seq = GetParentTable(self)
	if self.Form == "if-then" then
		local ip = seq:FindById(self.end_block)
		if not ip then return "Sequence 'If' has no matching end" end
	elseif self.Form == "if-then-else" then
		local ip = seq:FindById(self.else_block)
		if not ip then return "Sequence 'If' has no matching else" end
	elseif self.Form == "while-do" then
		local ip = seq:FindById(self.end_block)
		if not ip then return "Sequence 'while' has no matching end" end
	end
end

function SA_Condition:Exec(sequence_player, ip, seq, registers)
	local cond = self:TestCondition(sequence_player, ip, seq, registers) and true or false
	if self.Form == "if-then" then
		if cond then return end
		ip = seq:FindById(self.end_block)
		assert(ip, "Sequence 'If' has no matching end " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
		return ip and ip + 1
	elseif self.Form == "if-then-else" then
		if cond then return end
		ip = seq:FindById(self.else_block)
		assert(ip, "Sequence 'If' has no matching else " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
		return ip and ip + 1
	elseif self.Form == "while-do" then
		sequence_player:CheckForInfiniteLoop(self)
		if cond then return end
		ip = seq:FindById(self.end_block)
		assert(ip, "Sequence 'while' has no matching end " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
		return ip and ip + 1
	elseif self.Form == "break-if" then
		if not cond then return end
		for i = ip + 1, #seq do
			local action = seq[i]
			if rawget(action, "parent") and not action.is_else then
				local parent_ip, parent = seq:FindById(action.parent)
				if parent and (parent.Form == "repeat" or parent.Form == "while-do") then
					parent:OnBreak(sequence_player, parent_ip, seq, registers)
					return i + 1
				end 
			end
		end
		assert(false, "break if used outside of a loop")
	elseif self.Form == "A=" then
		registers.A = cond
	elseif self.Form == "B=" then
		registers.B = cond
	elseif self.Form == "C=" then
		registers.C = cond
	elseif self.Form == "A|=" then
		registers.A = registers.A or cond
	elseif self.Form == "A&=" then
		registers.A = registers.A and cond
	elseif self.Form == "B|=" then
		registers.B = registers.B or cond
	elseif self.Form == "B&=" then
		registers.B = registers.B and cond
	else
		assert(false, "Sequence condition has invalid form " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
	end
end

function SA_Condition:ShortDescription()
	local text
	local condition_text = self:ConditionText()
	if self.Form == "if-then" or self.Form == "if-then-else" then
		text = SequenceMarkup_Keyword("if ") .. condition_text .. SequenceMarkup_Keyword(" then")
	elseif self.Form == "while-do" then
		text = SequenceMarkup_Keyword("while ") .. condition_text .. SequenceMarkup_Keyword(" do")
	elseif self.Form == "break-if" then
		if condition_text == "true" or condition_text == "1" then
			text = SequenceMarkup_Keyword("break")
		else
			text = SequenceMarkup_Keyword("break if ") .. condition_text
		end
	elseif self.Form == "A=" then
		text = "A = " .. condition_text
	elseif self.Form == "B=" then
		text = "B = " .. condition_text
	elseif self.Form == "C=" then
		text = "C = " .. condition_text
	elseif self.Form == "A|=" then
		text = "A = A or " .. condition_text
	elseif self.Form == "A&=" then
		text = "A = A and " .. condition_text
	elseif self.Form == "B|=" then
		text = "B = B or " .. condition_text
	elseif self.Form == "B&=" then
		text = "B = B and " .. condition_text
	else
		text = "invalid form in condition"
	end
	return text
end

function SA_Condition:TestCondition(sequence_player, ip)
	-- to be filled in the specific conditions
end

function SA_Condition:ConditionText()
	-- to be filled in the specific conditions
end

function SA_Condition:IndentChange()
	if self.Form == "if-then" or self.Form == "if-then-else" or self.Form == "while-do" then
		return 0, 1
	end
	return 0, 0
end

if Platform.developer then
function OnMsg.DataLoaded()
	local scenarios = Scenarios
	for i=1, #scenarios do
		local seq_list = scenarios[i]
		for j=1, #seq_list do
			local seq = seq_list[j]
			for k=1, #seq do
				local sa = seq[k]
				if sa:IsKindOf("SA_Block") then
					local parent
					for l=1, k do
						if seq[l]:HasMember("sa_id") and seq[l].sa_id == sa.parent then
							parent = seq[l]
							break
						end
					end
					if not parent then
						print("once", string.format("End block with unexisting parent in %s::%s (ip: %d)", seq_list.id, seq.name, k))
					else
						if sa.is_else then
							if parent.Form ~= "if-then-else" then
								print("once", string.format("Else block with parent who is not if-then-else %s::%s (ip: %d)", seq_list.id, seq.name, k))
							end
							if parent.else_block ~= sa.sa_id then
								print("once", string.format("Else block with parent who has another else block in %s::%s (ip: %d)", seq_list.id, seq.name, k))
							end
						elseif parent.end_block ~= sa.sa_id then
							print("once", string.format("End block (sa_id='%d') with parent (sa_id='%d') who has another end block (sa_id='%d') in %s::%s (ip: %d)", sa.sa_id, parent.sa_id, parent.end_block, seq_list.id, seq.name, k))
						end
					end
				end
			end
		end
	end
end
end

DefineClass.SA_Block = {
	__parents = { "SA_ID" },
	
	properties = {
		{ id = "parent", default = false, editor = "number", no_edit = true},
		{ id = "is_else", default = false, editor = "bool", no_edit = true},
	},
}

function SA_Block:GetError()
	local seq = GetParentTable(self)
	local ip, parent = seq:FindById(self.parent)
	if not parent then
		return "Sequence 'end' has no matching if or while statement"
	end
	if parent.Form == "if-then" then
		if self.is_else then return "Sequence 'else' not inside an if-then-else statement" end
	elseif parent.Form == "if-then-else" then
		if self.is_else ~= (self.sa_id == parent.else_block) then
			return "Mismatching else block"
		elseif self.sa_id == parent.else_block then
			local ip = seq:FindById(parent.end_block)
			if not ip then return "Sequence 'if' has no matching end" end
		end
	elseif parent.Form == "while-do" or parent.Form == "repeat" then
		if self.is_else then return "Sequence 'else' not valid in while-do or repeat blocks" end
	else
		return "Sequence 'end' has no matching if or while statement"
	end
end

function SA_Block:Exec(sequence_player, ip, seq)
	seq = seq or sequence_player.sequence
	local parent_ip, parent = seq:FindById(self.parent)
	assert(parent, "Sequence 'end' has no matching if or while statement " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
	if not parent then return end
	if parent.Form == "if-then" then
		assert(not self.is_else)
		-- do nothing
	elseif parent.Form == "if-then-else" then
		assert(self.is_else == (self.sa_id == parent.else_block))
		if self.sa_id == parent.else_block then
			ip = seq:FindById(parent.end_block)
			assert(ip, "Sequence 'if' has no matching end " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
			return ip and ip + 1
		end
	elseif parent.Form == "while-do" or parent.Form == "repeat" then
		assert(not self.is_else)
		return parent_ip
	else
		assert(false, "Sequence 'end' has no matching if or while statement " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
	end
end

function SA_Block:ShortDescription()
	return SequenceMarkup_Keyword(self.is_else and "else" or "end")
end

function SA_Block:IndentChange()
	if self.is_else then
		return -1, 1
	else
		return -1, 0
	end
end

function SA_Block:OnDelete(sequence)
	local ip, action = sequence:FindById(self.parent)
	if ip and action then
		table.remove(sequence, ip)
		action:OnDelete(sequence)
	end
end

DefineClass.SA_Repeat = {
	__parents = { "SA_ID" },

	properties = {
		{ id = "expression", name = "Count", default = "", editor = "text"},
		{ id = "end_block", default = false, editor = "number", no_edit = true},
	},
	
	Form = "repeat",
	PropertyTranslation = false,
	Menu = "Logic",
	MenuName = "Repeat",
}

function SA_Repeat:Exec(sequence_player, ip, seq, registers)
	if self.expression == "" then
		-- endless repeats will sleep for you if the code in the loop hasn't slept
		local time_reg = "repeattime "..ip
		local time = registers[time_reg]
		if time and time == now() then
			Sleep(const.SequenceDefaultLoopDelay)
		end
		registers[time_reg] = now()
		return
	end

	sequence_player:CheckForInfiniteLoop(self)

	if self.expression == "" then return end

	local reg = "repeat " .. ip
	local n = registers[reg]
	n = n or sequence_player:Eval("return " .. self.expression, registers) or 0
	if n <= 0 then 
		ip = seq:FindById(self.end_block)
		assert(ip, "Sequence 'repeat' has no matching end " .. sequence_player.seq_list.id .. " " .. seq.name .. " " .. ip)
		registers[reg] = nil
		return ip and ip + 1
	end
	n = n - 1
	registers[reg] = n
end

function SA_Repeat:RebuildForm(sequence, ip)
	self.sa_id = self.sa_id or sequence:FindFreeId()
	if not self.end_block then
		self.end_block = sequence:FindFreeId()
		table.insert(sequence, ip + 1, SA_Block:new{sa_id = self.end_block, parent = self.sa_id})
	end
end

function SA_Repeat:OnCreate(sequence, ip)
	SA_ID.OnCreate(self, sequence, ip)
	self.end_block = false
	self:RebuildForm(sequence, ip)
end

function SA_Repeat:OnDelete(sequence)
	self.end_block = self.end_block and sequence:FindById(self.end_block)
	if self.end_block then table.remove(sequence, self.end_block) end
end

function SA_Repeat:OnBreak(player, ip, seq, registers)
	local reg = "repeat " .. ip
	registers[reg] = nil
end

function SA_Repeat:UndoDelete(sequence)
	if self.end_block then
		local id = sequence:FindFreeId()
		table.insert(sequence, self.end_block + 1, SA_Block:new{sa_id = id, parent = self.sa_id})
		self.end_block = id
	end
end

function MLEscape(x)
	x = string.gsub(x, "<", "\\<")
	return x
end

function SA_Repeat:ShortDescription()
	return SequenceMarkup_Keyword("repeat ") .. (self.expression == "" and "forever" or MLEscape(self.expression)) 
end

function SA_Repeat:IndentChange()
	return 0, 1
end

DefineClass.SA_CheckExpression = {
	__parents = { "SA_Condition" },
	
	properties = {
		{ id = "expression", name = "Condition", default = "1", editor = "text"},
	},
	
	MenuName = "Check Expression",
}

function SA_CheckExpression:TestCondition(sequence_player, ip, seq, registers)
	return sequence_player:Eval("return " .. self.expression, registers)
end

function SA_CheckExpression:ConditionText()
	return MLEscape(self.expression)
end


DefineClass.SA_Exec = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "expression", name = "Code", default = "", editor = "text", lines = 3, wordwrap = false},
	},
	
	Menu = "Logic",
	MenuName = "Run Code",	
}

function SA_Exec:Exec(sequence_player, ip, seq, registers)
	--registers.map = registers.map or sequence_player.map	-- can be used for savegame fix
	sequence_player:Eval(self.expression, registers)
end

function  SA_Exec:GetEditorView()
	return Untranslated(self:GetEditorViewIndent()) .. Untranslated("Run code: <color 155 50 255> <u(expression)></color>")
end

function SA_Exec:ShortDescription()
	return self.description ~= "" and self.description or self.expression == "" and "(enter code)" or MLEscape(self.expression)
end

DefineClass.SA_Log = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "Text", name = "Text", default = "", editor = "text"},
		{ id = "DevOnly", name = "Dev Only", default = false, editor = "bool"},
	},
	
	Menu = "Logic",
	MenuName = "Log",
}

function SA_Log:Exec(player, ip, seq, registers)
	local text = player:Eval("return " .. self.Text, registers)
	text = string.format("%s.%s: %s", player.seq_list.id, seq.name, tostring(text))
	if Platform.developer then	
		print(text)
	elseif not self.DevOnly then
		DebugPrint(text)
	end
end

local function SequencesCombo(self, parent)
	local items = {}
	local list =  {Scenarios[self.sequence_list]}
	if not self.sequence_list or self.sequence_list=="" then
		 list = Scenarios
	end
	for k = 1, #list do
		local seq_list = list[k]
		local data = seq_list or parent or {}
		for i = 1, #data do
			local name = data[i].name
			if name then
				table.insert_unique(items,{ value = name, text = Untranslated(name)})
			else
				for j = 1, #data[i] do
					local name = data[i][j].name
					if name then
						table.insert_unique(items,{ value = name, text = Untranslated(name)})
					end
				end	
			end	
		end
	end	
	table.insert(items, 1, { value = false, text = "" })
	return items
end

function EditSequence(editor, object, property, ...)
	local seq_idx
	local sequence_list = editor
	if object.sequence_list ~= "" then
		sequence_list = Scenarios[object.sequence_list]
		if not sequence_list then
			assert(false, "No such seq list: " .. object.sequence_list)
			return
		end
	end
	seq_idx  = table.find(editor, "name", object.sequence)
	if sequence_list then
		sequence_list:OpenEditor()
	end
end

DefineClass.SA_RunSequence = {
	__parents = { "SA_WaitBase" },
	
	properties =
	{
		{ id = "sequence_list",  name = "Sequence List",        default = "",    editor = "dropdownlist", items = PresetsCombo("Scenario", false, "") },
		{ id = "sequence",       name = "Sequence",             default = false, editor = "dropdownlist", items = function(self, parent) return SequencesCombo(self, parent) end, buttons = {{"Edit", "EditSequence"}}},
		{ id = "sequence_reg",   name = "Sequence Register",    default = "",    editor = "text", help = "Provide the sequence name as a register"},
		{ id = "wait",           name = "Wait to finish",       default = false, editor = "bool", },	
		{ id = "ignore_running", name = "Ingore running",       default = false, editor = "bool", help = "Don't throw an error if already running" },
		{ id = "clear_state",    name = "Clear existing state", default = true,  editor = "bool", help = "Clear sequence state if existing" },
		{ id = "arg1",           name = "arg1",                 default = "",    editor = "text", help = "Sequence argument" },
		{ id = "arg2",           name = "arg2",                 default = "",    editor = "text", help = "Sequence argument" },
		{ id = "arg3",           name = "arg3",                 default = "",    editor = "text", help = "Sequence argument" },
	},

	Menu = "Logic",
	MenuName = "Run Sequence",
	MenuSection = "RunSequence",
	NetSync = false,
	EditorView = Untranslated("Run Seq: <sequence> <arg1><arg2><arg3>"),
}

function SA_RunSequence:Getmsg()
	return self.meta.started_player
end

function SA_RunSequence:StartWait()
	local meta = self.meta
	local seq_list
	if self.sequence_list ~= "" then
		seq_list = Scenarios[self.sequence_list]
		if not seq_list then
			assert(false, "No such scenario: " .. self.sequence_list)
			return false
		end
	end
	local player = seq_list and CreateSequenceListPlayer(seq_list) or meta.player
	if self.sequence_reg ~= "" then
		local seq_name = meta.registers[self.sequence_reg] or ""
		if seq_name == "" then
			player:Error(self, string.format("sequence name missing in register %s", self.sequence_reg))
			return false
		end
		self.sequence = seq_name
	end
	if player:IsSequenceRunning(self.sequence) then
		if not self.ignore_running and GameTime() > 1 then
			player:Error(self, string.format("attempt to start sequence %s that is already running", self.sequence))
		end
	else
		local status = "manually started"
		local start_ip, end_ip
		local clear_state = self.clear_state
		local seq_state = player:StartSequence(self.sequence, status, start_ip, end_ip, clear_state)
		if not seq_state then
			assert(false, "Couldn't start sequence " .. self.sequence .. " in scenario " .. player.seq_list.id .. " -- started by sequence " .. meta.sequence.name)
			return false
		else
			assert(player:IsSequenceRunning(self.sequence))
			local registers = seq_state.registers
			registers.call_hash = xxhash(meta.registers.call_hash, player.seq_list.id, meta.sequence.name, meta.ip)
			if self.arg1 ~= "" then registers.arg1 = self.arg1 end
			if self.arg2 ~= "" then registers.arg2 = self.arg2 end
			if self.arg3 ~= "" then registers.arg3 = self.arg3 end
		end
	end
	
	meta.started_player = player
	return self.wait
end

function SA_RunSequence:StopWait()
	local player = self.meta.started_player
	return not player or not player:IsSequenceRunning(self.sequence)
end

function SA_RunSequence:ShortDescription()
	local sequence = self.sequence_reg ~= "" and self.sequence_reg or self.sequence
	if not sequence then
		return "Start sequence "
	end
	local sequence, source_str, arg_str, wait_str = self:GetDesriptionParams()
	return string.format("Start sequence '%s'%s%s %s", sequence, source_str, arg_str, wait_str)
end

function SA_RunSequence:GedEditorView()
	local sequence = self.sequence_reg ~= "" and self.sequence_reg or self.sequence
	if not sequence then
		return "Start sequence "
	end
	local sequence, source_str, arg_str, wait_str = self:GetDesriptionParams()
	return string.format("Start sequence <color 50 50 155>'%s'%s%s %s</color>", sequence, source_str, arg_str, wait_str)
end

function SA_RunSequence:GetDesriptionParams()
	local sequence = self.sequence_reg ~= "" and self.sequence_reg or self.sequence
	if not sequence then
		return "","","",""
	end
	local source_str = (self.sequence_list == "") and "" or "(from " .. self.sequence_list .. ")"
	local arg_str = ""
	if self.arg1 ~= "" then arg_str = arg_str .. (arg_str ~= "" and ", " or "(") .. self.arg1 end
	if self.arg2 ~= "" then arg_str = arg_str .. (arg_str ~= "" and ", " or "(") .. self.arg2 end
	if self.arg3 ~= "" then arg_str = arg_str .. (arg_str ~= "" and ", " or "(") .. self.arg3 end
	if arg_str ~= "" then arg_str = arg_str .. ")" end
	local wait_str = self.wait and "and wait for it to finish" or ""
	return sequence, source_str, arg_str, wait_str
end

DefineClass.SA_StopSequence =
{
	__parents = { "SequenceAction" },
	
	properties =
	{
		{ id = "sequence_list", name = "Sequence List", default = "", editor = "dropdownlist", items = PresetsCombo("Scenario", false, "") },
		{ id = "sequence", name = "Sequence", default = "", editor = "dropdownlist", items = function(self, parent) return SequencesCombo(self, parent) end, },
	},

	Menu = "Logic",
	MenuName = "Stop Sequence",
	MenuSection = "RunSequence",
}

function SA_StopSequence:Exec(seq_player)
	if self.sequence_list ~= "" then
		local all_players = s_SeqListPlayers or ""
		for i = 1, #all_players do
			local player = all_players[i]
			local sl = player.seq_list
			if sl.id == self.sequence_list then
				player:StopSequence(self.sequence, "manually stopped")
				break
			end
		end
	else
		seq_player:StopSequence(self.sequence, "manually stopped")
	end
end

function SA_StopSequence:ShortDescription()
	return string.format("Stop sequence %s%s", self.sequence, (self.sequence_list == "") and "" or "(from " .. self.sequence_list ..")")
end

function SA_StopSequence:WarningsCheck(seq_player, seq, registers)
	local idx = table.find(seq_player.seq_list, "name", self.sequence)
	if not idx then
		seq_player:Error(self, string.format("attempt to stop an inexistent sequence %s", self.sequence))
	end
	SequenceAction.WarningsCheck(self, seq_player, seq, registers)
end

DefineClass.SA_StopList =
{
	__parents = { "SequenceAction" },
	
	Menu = "Logic",
	MenuName = "Stop List",
	MenuSection = "RunSequence",
}

function SA_StopList:Exec(seq_player, ip, seq)
	for idx = 1, #seq_player.seq_list do
		if seq ~= seq_player.seq_list[idx] then
			seq_player:StopSequence(seq_player.seq_list[idx].name, "manually stopped")
		end
	end
end

function SA_StopList:ShortDescription()
	return string.format("Stops all sequences")
end

DefineClass.SA_Comment = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "loc_section", name = "Loc Section", editor = "text", translate = true, default = T{""}, context = SectionContext,  },
		{ id = "description", no_edit = true  },
	},
	
	Menu = "Logic",
	PropertyTranslation = false,
	MenuName = "Comment",
}

function SA_Comment:Exec(sequence_player, ip)
end

function SA_Comment:ShortDescription()
	return self.comment ~= "" and "" or "(no comment)"
end


DefineClass.SA_Exit = {
	__parents = { "SequenceAction" },
	
	Menu = "Logic",
	PropertyTranslation = false,
	MenuName = "Exit all sequences",
	MenuSection = "RunSequence",
}

function SA_Exit:ShortDescription()
	return SequenceMarkup_Keyword("Exit all sequences")
end

function SA_Exit:Exec(player, ip)
	CreateRealTimeThread(function(player)
		player:delete("manually stopped")
	end, player)
	Halt()
end

DefineClass.SA_ExitSequence = {
	__parents = { "SequenceAction" },
	
	Menu = "Logic",
	PropertyTranslation = false,
	MenuName = "Exit Sequence",
	MenuSection = "RunSequence",
}

function SA_ExitSequence:ShortDescription()
	return SequenceMarkup_Keyword("Exit sequence")
end

function SA_ExitSequence:Exec(sequence_player, ip, seq)
	sequence_player:StopSequence(seq, "manually stopped")
end

DefineClass.SA_Random = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "TargetReg",             name = "Target Register",   editor = "text",   default = ""},
		{ id = "RandomType",            name = "Random Type",       editor = "combo",  default = "Static", items = {"Static", "Sync", "Async"} },
		{ id = "RandomMin",             name = "Random Min",        editor = "number", default = 0 },
		{ id = "RandomMax",             name = "Random Max",        editor = "number", default = max_int - 1 },
		{ id = "StaticUseIpIndex",      name = "Use Action Pos",    editor = "bool",   default = true, no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random depending on the position in the sequence" },
		{ id = "StaticUseRepeatCount",  name = "Use Repeat Count",  editor = "bool",   default = true, no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random at each loop" },
		{ id = "StaticUseRestartCount", name = "Use Restart Count", editor = "bool",   default = true, no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random at each sequence player restart" },
		{ id = "StaticUseMapRandom",    name = "Use Map Random",    editor = "bool",   default = true, no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random at each map reload" },
		{ id = "StaticUseCallStack",    name = "Use Call Stack",    editor = "bool",   default = true, no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random if sequence invoked by another sequence" },
		{ id = "StaticUseSeed1",        name = "Use Custom Seed",   editor = "text",   default = "",   no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random seed (registers accepted)" },
		{ id = "StaticUseSeed2",        name = "Use Custom Seed",   editor = "text",   default = "",   no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random seed (registers accepted)" },
		{ id = "StaticUseSeed3",        name = "Use Custom Seed",   editor = "text",   default = "",   no_edit = function(self) return self.RandomType ~= "Static" end, help = "Different random seed (registers accepted)" },
	},
		
	Menu = "Logic",
	MenuName = "Random number"
}

function SA_Random:Exec(player, ip, seq, registers)
	local rand, seed, seed_reg
	local range = self.RandomMax - self.RandomMin + 1
	if range  < 0 then
		seq_player:Error(self, "Invalid min max limits")
	end
	if self.RandomType == "Static" then
		local repeat_count, ip_index, restarts, loop_count, map_random, call_hash, seed1, seed2, seed3
		if self.StaticUseMapRandom then
			map_random = GameSeed
		end
		if self.StaticUseIpIndex then
			ip_index = ip
		end
		if self.StaticUseRepeatCount then
			local reg = "repeat " .. ip
			repeat_count = registers[reg] or 0
			registers[reg] = repeat_count + 1
			loop_count = registers.loop
		end
		if self.StaticUseRestartCount then
			restarts =  s_SeqRestarts
		end
		if self.StaticUseCallStack then
			call_hash = registers.call_hash
		end
		if self.StaticUseSeed1 ~= "" then
			seed1 = registers[self.StaticUseSeed1] or self.StaticUseSeed1
		end
		if self.StaticUseSeed2 ~= "" then
			seed2 = registers[self.StaticUseSeed2] or self.StaticUseSeed2
		end
		if self.StaticUseSeed3 ~= "" then
			seed3 = registers[self.StaticUseSeed3] or self.StaticUseSeed3
		end
		seed = xxhash(seq.name, player.seq_list.id, map_random, repeat_count, loop_count, ip_index, restarts, call_hash, seed1, seed2, seed3)
	elseif self.RandomType == "Sync" then
		seed = player:Random(max_int)
	else
		seed = AsyncRand()
	end
	rand, seed = BraidRandom(seed, range)
	rand = self.RandomMin + rand
	if self.TargetReg ~= "" then
		registers[self.TargetReg] = rand
		if Platform.editor then
			PropEditorObjChanged(self)
		end
	end
end

function SA_Random:ShortDescription()
	return string.format("Generate %s random number in reg '%s'", self.RandomType, self.TargetReg)
end

function SA_Random:WarningsCheck(seq_player, sequence, registers)
	if self.TargetReg == "" then
		seq_player:Error(self, "Unspecified target register!")
	end
end
	
DefineClass.SA_Music = {
	__parents = { "SequenceAction" },

	properties = {
		{ id = "Music", name = "Music", editor = "combo", default = "", items = function() return MusicSoundNames() end },
		{ id = "enableFade", name = "Enable Fade", editor = "bool", default = true, help = "When On, will fade in/out the music on play/stop" },
	},
	
	Menu = "Effects",
	MenuName = "Music",
	MenuSection = 2,
}

function SA_Music:Exec(sequence_player, ip)
	if self.Music ~= "" and not IsBattleMusicPlaying() then
		if CameraControlScene then
			CameraControlScene:Wait()
			Sleep(1000)
		end
	
		SetMusic( self.Music, self.enableFade and 2000, function()
			Msg( "SAMusicChange" )
		end )
		
		while not WaitMsg( "SAMusicChange", 1000 ) do
			if not IsMusicPlaying() then
				break
			end
		end
	end
end

function SA_Music:ShortDescription()
	local arg = (self.Music == "" and "()" or self.Music)
	return string.format("Music %s", arg)
end

DefineClass.SA_Sound = {
	__parents = { "SequenceAction" },

	properties = {
		{ id = "Source", name = "Source", editor = "point", default = InvalidPos(), helper = "absolute_pos", button = "ViewSource" },
		{ id = "Sound", name = "Sound", editor = "text", default = "", },
		{ id = "Repeat", name = "Repeat", editor = "number", default = 1 },
		{ id = "delay", name = "Fixed Delay", editor = "number", default = 1000 },
		{ id = "random_delay", name = "Random Delay", editor = "number", default = 0 },
	},
	
	Menu = "Effects",
	MenuName = "Sound",
	MenuSection = 2,
	
	obj = false,
	mutable = true,
}

function SA_Sound:ViewSource(o) 
	PropertyHelpers_ViewHelper(o, "Source", true) 
end

function SA_Sound:Exec(sequence_player, ip)
	if self.Sound == "" then return end
	local obj = OneShotSoundEmitter:new()
	if self.Source and self.Source ~= InvalidPos() then obj:SetPos(self.Source) end
	self.obj = obj

	if IsSoundLooping(self.Sound) then
		obj:SetSound(self.Sound)
		local sound_duration = (GetSoundDuration(obj) or 1000) * GetTimeFactor() / 1000
		Sleep(sound_duration * self.Repeat)
	else
		for i = 1, self.Repeat do
			if not IsValid(obj) then return end
			obj:SetSound(self.Sound)
			local sound_duration = (GetSoundDuration(obj) or 1000) * GetTimeFactor() / 1000
			Sleep(sound_duration + self.delay + AsyncRand(self.random_delay))
		end
	end
end

function SA_Sound:Cleanup(sequence_player, ok)
	if IsValid(self.obj) then self.obj:delete() end
end

function SA_Sound:ShortDescription()
	local sound = self.Sound == "" and "()" or self.Sound
	return string.format("Sound %s", sound)
end

DefineClass.SA_SetGameSpeed = {
	__parents = { "SequenceAction" },

	properties = {
		{ id = "speed_mod", name = "Game speed modifier", editor = "number", default = 100, help = "In percents of the normal game speed." },
	},
	
	Menu = "Effects",
	MenuName = "Set Game Speed",
	MenuSection = 2,
}

function SA_SetGameSpeed:Exec(sequence_player, ip, sequence)
	SetTimeFactor(MulDivRound(const.DefaultTimeFactor, self.speed_mod, 100))
end

DefineClass.SA_Sync = {
	__parents = { "SequenceAction" },
	
	properties = {
		{ id = "name", editor = "text", default = "" },
	},

	Menu = "Synchronization",
	MenuName = "Sync Point",
}

function SA_Sync:Exec(sequence_player, ip, sequence)
	local seq_list = sequence_player.seq_list
	local total_containing = 0
	local total_reached = 0
	for i = 1, #seq_list do
		local seq = seq_list[i]
		local seq_state = sequence_player.seq_states[seq.name]
		for j = 1, #seq do
			local sa = seq[j]
			if sa:IsKindOf("SA_Sync") and sa.name == self.name then
				total_containing = total_containing + 1
				if seq_state and seq_state.ip == j then
					total_reached = total_reached + 1
				end
			end
		end
	end
	
	if total_reached == total_containing then	
		Msg("sa_sync_" .. seq_list.id .. "_" .. self.name)
	else
		WaitMsg("sa_sync_" .. seq_list.id .. "_" .. self.name)
	end
end

DefineClass.SA_Event = {
	__parents = { "SequenceAction" },
	properties = {
		{ id = "name", editor = "text", default = "" },
	},

	Menu = "Synchronization",
	MenuName = "Event",
}

function SA_Event:Exec(sequence_player, ip, sequence)
	local seq_list = sequence_player.seq_list
	Msg("sa_event_" .. seq_list.id .. "_" .. self.name)
end

local function list_events(this, seq_list)
	local event_set = {}
	local events = {}
	
	for i = 1, #seq_list do
		local seq = seq_list[i]
		for j = 1, #seq do
			if seq[j]:IsKindOf("SA_Event") and not event_set[seq[j].name] then
				event_set[seq[j].name] = true
				events[#events + 1] = seq[j].name
			end
		end
	end
	table.sort(events)
	return events
end

DefineClass.SA_WaitEvent = {
	__parents = { "SA_WaitBase" },
	properties = {
		{ id = "event", name = "Event", editor = "combo", items = list_events, default = "" },
	},

	Menu = "Synchronization",
	MenuName = "Wait Event",
	loops = 0,
}

function SA_WaitEvent:Getmsg()
	return "sa_event_" .. self.meta.player.seq_list.id .. "_" .. self.event
end

function SA_WaitEvent:StartWait()
	return self.event ~= ""
end

function SA_WaitEvent:WarningsCheck(seq_player, sequence, registers)
	if self.event == "" then
		seq_player:Error(self, "Unspecified event")
	end
end

DefineClass.SA_WaitExpression = {
	__parents = { "SA_WaitBase" },
	
	properties = {
		{ id = "expression", name = "Condition", default = "1", editor = "text"},
		{ id = "duration", name = "Check Interval (ms)", editor = "number" },
	},
	
	Menu = "Logic",
	MenuName = "Wait Expression",
}

function SA_WaitExpression:StopWait()
	return self.meta.player:Eval("return " .. self.expression, self.meta.registers)
end

function SA_WaitExpression:ShortDescription()
	return SequenceMarkup_Keyword("Wait until ") .. self.expression
end

DefineClass.SA_WaitMsg = {
	__parents = { "SA_WaitBase" },
	
	properties = {
		{ id = "msg", name = "Msg", editor = "combo", items = function() return MsgDefKnownMsgCombo() end, help = "This should be used by a programmer only"},
		{ id = "register", name = "Register", editor = "text", default = "" },
	},
	
	Menu = "Logic",
	MenuName = "Wait Msg",	
	loops = 0,
}

function SA_WaitMsg:StartWait()
	return self.msg ~= ""
end

function SA_WaitMsg:EndWait(meta, param)
	if self.register ~= "" and meta.registers then
		meta.registers[self.register] = param
	end
end

function SA_WaitMsg:WarningsCheck(seq_player, sequence, registers)
	if self.msg == "" then
		seq_player:Error(self, "Unspecified message")
	end
end

function SA_WaitMsg:ShortDescription()
	local text = SequenceMarkup_Keyword("Wait msg ") .. SequenceMarkup_Parameter(self.msg)
	if self.register ~= "" then
		text = text .. " and store param in register " .. SequenceMarkup_Parameter(self.register)
	end
	return text
end


------------[ Named sections and starting of random sequences ]------------

DefineClass.SA_Section = {
	__parents = {"SequenceAction"},

	properties =	{
		{ id = "name"      , default = "Main"            , name = "Section Name", editor = "combo", 
			items = { 
				{text = "Main", value = "Main"},
				{text = "Condition", value = "Condition"},
				{text = "Weight", value = "Weight"},
			},
		},
		{ id = "back_color", default = RGB(255, 255, 255), name = "Color"       , editor = "color" },
	},
	
	Menu = "Logic",
	MenuName = "Sequence Section",
	MenuSection = "RunSequence",
}

function SA_Section:Setname(name)
	if name == "Main" then
		self.back_color = RGB(255, 255, 255)
	elseif name == "Condition" then
		self.back_color = RGB(200, 255, 200)
	elseif name == "Weight" then
		self.back_color = RGB(200, 200, 255)
	end
	self.name = name	
end

function SA_Section:ShortDescription()
	return string.format("<center>>>> %s <<<</center>", self.name)
end


DefineClass.SA_SetWeight = {
	__parents = {"SequenceAction"},
	properties =	{
		{ id = "weight",  category = "Misc", name = "Weight", editor = "number", default = 0 },
	},
	Menu = "Effects",
	MenuName = "Set Weight",
	MenuSection = 2,
}

function SA_SetWeight:ShortDescription()
	return string.format("Weight = %d", self.weight)
end

function SA_SetWeight:Exec(seq_player, ip, seq, registers)
	registers.Weight = self.weight
end

DefineClass.SA_RunRandomSequence =
{
	__parents = { "SequenceAction" },
	
	properties =
	{
		{ id = "prefix",                name = "Prefix",                default = "",    editor = "text" },
		{ id = "wait",                  name = "Wait to finish",        default = false, editor = "bool" },
		{ id = "prefix_register",       name = "Prefix Register",       default = "",    editor = "text" },
		{ id = "weighted",              name = "Weighted Choice",       default = true,  editor = "bool", help = "Use weights when making the choice" },
		{ id = "fixed_choice_register", name = "Fixed Choice Register", default = "",    editor = "text", help = "If given, the value of the register is taken as sequence name instead of the random choice" },
		{ id = "seed_register",         name = "Seed Register",         default = "",    editor = "text", help = "If given, the random is based on the provided seed" },
		{ id = "chosen_seq_register",   name = "Result Register",       default = "RunRandomSequenceChoice", editor = "text", help = "Used to keep the chosen sequence"  },
	},

	Menu = "Logic",
	MenuName = "Run Random Sequence",
	MenuSection = "RunSequence",
}

function SAGetCondition(seq_player, seq, start_ip, end_ip)
	local registers = seq_player:InitSequenceState(seq).registers
	registers.A, registers.B = nil, nil
	seq_player:ExecuteSequence(seq, start_ip, end_ip)
	local regA, regB = registers.A, registers.B
	registers.A, registers.B = nil, nil
	if type(regA) ~= "boolean" or type(regB) ~= "boolean" then
		if start_ip ~= end_ip then
			if type(regA) ~= "boolean" and type(regB) ~= "boolean" then
				seq_player:Error(seq[start_ip], string.format("sequence %s has a Condition section that doesn't correctly set the condition variables", seq.name))
			end
		end
		regA, regB = regA == nil and true or regA, regB == nil and true or regB
	end
	return regA, regB
end

function SAGetWeight(seq_player, seq, start_ip, end_ip)
	local registers = seq_player:InitSequenceState(seq).registers
	registers.Weight = nil
	seq_player:ExecuteSequence(seq, start_ip, end_ip)
	local weight = registers.Weight
	registers.Weight = nil
	if type(weight) ~= "number" then
		seq_player:Error(seq[start_ip], "Weight section doesn't set the Weight register correctly (or at all)", seq.name)
		weight = 100
	end
	return weight
end

function SA_RunRandomSequence:GetList(seq_player, filter, registers)
	local prefix = self.prefix_register ~= "" and registers[self.prefix_register] or self.prefix
	local list = {}
	local prefix_len = #prefix
	local total_weight = 0

	-- collect all sequences for which the Condition section returns true (or is absent)
	--   (the section must store a return value in the A condition variable)
	-- also calculate weights for sequences that have a Weight section
	--   (the section must store a return value in the Weight register)
	local seq_list = seq_player.seq_list
	for i = 1, #seq_list do
		local seq = seq_list[i]
		local name = seq.name
		local seq_state = seq_player.seq_states[name]
		if		remove_prefix(name, prefix) and 
				not seq_player:IsSequenceRunning(name) and 
				(not filter or filter(seq)) and
				(not seq.choose_once or not (seq_state and seq_state.chosen_as_random))
		then
			local condition, weight = true, 100
			local start_ip, end_ip = seq:GetSectionBounds("Condition")
			if start_ip then
				condition = SAGetCondition(seq_player, seq, start_ip, end_ip)
			end
			if condition then
				start_ip, end_ip = seq:GetSectionBounds("Weight")
				if start_ip then
					weight = SAGetWeight(seq_player, seq, start_ip, end_ip)
				end
				total_weight = total_weight + weight
				table.insert(list, { seq = seq, weight = total_weight })
			end
		end
	end
	
	return list, total_weight
end

function SA_RunRandomSequence:ChooseSequence(seq_player, list, total_weight, seed)
	if self.weighted then
		local rand = seq_player:Random(total_weight, seed)
		for i = 1, #list do
			if list[i].weight > rand then
				return list[i].seq
			end
		end
	else
		local idx = seq_player:Random(#list, seed)
		return list[1 + idx].seq
	end
end

function SA_RunRandomSequence:GetRandomSequence(seq_player, filter, registers)
	local list, total_weight = self:GetList(seq_player, filter, registers)
	local seed = self.seed_register ~= "" and registers[self.seed_register]
	local seq = self:ChooseSequence(seq_player, list, total_weight, seed)
	local seq_name = seq and seq.name
	if seq_name then
		registers[self.chosen_seq_register] = seq_name
		seq_player:InitSequenceState(seq).chosen_as_random = true
	end
	return seq_name
end

function SA_RunRandomSequence:Exec(seq_player, ip, sequence, registers)
	local seq_name
	if self.fixed_choice_register ~= "" and registers[self.fixed_choice_register] and registers[self.fixed_choice_register] ~= "" then
		seq_name = registers[self.fixed_choice_register]
		local seq = table.find_value(seq_player.seq_list, "name", seq_name)
		assert(seq, "Couldn't find sequence " .. tostring(seq_name) .. " given in register " .. self.fixed_choice_register)
		if seq then
			registers[self.chosen_seq_register] = seq_name
			seq_player:InitSequenceState(seq).chosen_as_random = true
		end
	end 
	-- a trully random choice or fallback if the above fails
	if not seq_name then
		seq_name = self:GetRandomSequence(seq_player, false, registers)
	end
	if seq_name then
		seq_player:StartSequence(seq_name, "manually started", "Main")
		if self.wait then
			seq_player:WaitSequence(seq_name)
		end
	end
end

function SA_RunRandomSequence:ShortDescription()
	if self.fixed_choice_register ~= "" then
		return string.format("Start random sequence with fixed choice (in register '%s') or, if not specified, starting with '%s'", self.fixed_choice_register, self.prefix_register ~= "" and "register "..self.prefix_register or self.prefix)
	else
		local type_str = ""
		local prefix_str = self.prefix
		if self.prefix_register ~= "" then
			type_str = "register "
			prefix_str = self.prefix_register
		end
		return string.format("Start random sequence starting with %s'%s'", type_str, prefix_str)
	end
end

function SA_RunRandomSequence:WarningsCheck(seq_player, sequence, registers)
	if self.prefix == "" and self.prefix_register == "" then
		seq_player:Error(self, "unspecified sequence prefix of random sequence to run")
		return
	end

	local prefix_len = #self.prefix
	local found = false
	for i = 1, #seq_player.seq_list do
		local seq = seq_player.seq_list[i]
		if seq.name:sub(1, prefix_len) == self.prefix then
			found = true
			break
		end
	end
	if not found then
		seq_player:Error(self, string.format("no sequence name starts with ", prefix))
	end
	SequenceAction.WarningsCheck(self, seq_player, sequence, registers)
end

--------------------------Achievements----------------------
DefineClass.SA_UnlockAchievement =
{
	__parents = { "SequenceAction" },
	
	properties =
	{
		{ id = "achievement", name = "Achievement", default = "all", editor = "dropdownlist", items = PresetsCombo("Achievement") }
	},

	Menu = "Gameplay",
	MenuName = "Unlock Achievement",
	MenuSection = "Achievement",
	RestrictToList = "Scenario",
}

function SA_UnlockAchievement:ShortDescription()
	return string.format("Unlock achievement '%s'", self.achievement)
end

function SA_UnlockAchievement:Exec(sequence_player, ip, seq, registers)
	if self.achievement == "all" then
		for id, achievement_data in sorted_pairs(AchievementPresets) do
			AchievementUnlock(id)
		end		
	else
		AchievementUnlock(self.achievement)
	end
end

-----------------------------

DefineClass.SA_Modifier = {
	__parents = { "SequenceAction" },

	properties = {
		{ id = "id",      name = "Id",      editor = "text",         default = "", help = "Use only in case of multiple references!"},
		{ id = "action",  name = "Action",  editor = "dropdownlist", default = "add", items = {"add", "change", "remove"}, help = "Add, change or remove the modifier", no_edit = true}, -- backward compatibility
		{ id = "amount",  name = "Amount",  editor = "number",       default = 0 },
		{ id = "percent", name = "Percent", editor = "number",       default = 0 },
	},
	Menu = "Logic",
	MenuName = false,
}

function SA_Modifier:GetModifierTarget()
end

function SA_Modifier:GetModifierTargetDescription()
end

function SA_Modifier:GetModifierProperty()
end

function SA_Modifier:WarningsCheck(seq_player, seq, registers)
	local obj = self:GetModifierTarget()
	if not obj then
		return
	end
	if not obj:IsKindOf("Modifiable") then
		seq_player:Error(self, string.format("%s isn't a modifiable object!", obj.class))
		return
	end
	local property_name = self:GetModifierProperty() or ""
	if property_name == "" then
		seq_player:Error(self, string.format("No property specified for modification!"))
		return
	end
	local meta = obj:GetPropertyMetadata(property_name)
	if not meta then
		seq_player:Error(self, string.format("No such property %s.%s!", obj.class, property_name))
		return
	end
	if not meta.modifiable then
		seq_player:Error(self, string.format("Property %s.%s isn't modifiable!", obj.class, property_name))
		return
	end
end
		
function SA_Modifier:Exec(player, ip, seq, registers)
	local action = self.action
	local property_name = self:GetModifierProperty()
	local obj = self:GetModifierTarget()
	if not obj or property_name == "" then
		return
	end
	-- object modifications are referenced by ID and property name
	local modifications = obj.modifications and obj.modifications[property_name] or nil
	local id = self.id ~= "" and self.id or player.seq_list.id
	local old_mod = table.find_value(modifications, "id", id)
	if old_mod then
		obj:UpdateModifier("remove", old_mod, -old_mod.amount, -old_mod.percent)
	end
	if action == "remove" or self.amount == 0 and self.percent == 0 then
		return
	end
	local scale = GetModifiablePropScale(property_name)
	local modifier = Modifier:new{
		id = id,
		prop = property_name,
		amount = self.amount * scale,
		percent = self.percent
	}
	obj:UpdateModifier("add", modifier, modifier.amount, modifier.percent)
end

function SA_Modifier:ShortDescription()
	local property_name = self:GetModifierProperty()
	if property_name == "" then
		return self.MenuName or self.class
	end
	property_name = "<italic>" .. property_name .. "</italic>"
	
	local obj_dscr = self:GetModifierTargetDescription()
	local obj_str = obj_dscr and (property_name .. " in " .. obj_dscr) or property_name
	local id_str = self.id ~= "" and ("'" .. self.id .. "'") or ""
	local remove = self.action == "remove" or self.amount == 0 and self.percent == 0
	if remove then
		return string.format("Remove %s modification  %s", obj_str, id_str)
	else
		local mod_str = self.amount ~= 0 and tostring(self.amount) or tostring(self.percent) .. "%"
		return string.format("Modify %s by %s %s", obj_str, mod_str, id_str)
	end
end

DefineClass.SA_GameplayConstModifier = {
	__parents = { "SA_Modifier" },
	properties = {
		{ id = "target_category",      name = "Target const category", help = "Category of constants",                   editor = "combo", default = "Gameplay", items = ClassCategoriesCombo("Consts"), },
		{ id = "target_gameplayconst", name = "Target Constant",       help = "Target is one of the gameplay constants", editor = "combo", default = "", items = ClassPropertiesCombo("Consts", "target_category", ""), },
	},
	MenuName = "Gameplay Const Modifier",
}

function SA_GameplayConstModifier:GetModifierTargetDescription()
	return self.target_category
end

function SA_GameplayConstModifier:GetModifierTarget()
	return g_Consts
end

function SA_GameplayConstModifier:GetModifierProperty()
	return self.target_gameplayconst:trim_spaces()
end

----

DefineClass.SA_Error = {
	__parents = { "SequenceAction" },

	properties = {
		{ id = "Text", name = "Text", editor = "text", default = "" },
	},
	
	Menu = "Logic",
	MenuName = "Error",
}

function SA_Error:ShortDescription()
	return string.format("Error '%s'", self.Text)
end

function SA_Error:Exec(player, ip, seq, registers)
	player:Error(self, self.Text)
end