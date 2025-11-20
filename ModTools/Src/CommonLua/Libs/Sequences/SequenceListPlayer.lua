DefineClass.SequenceListPlayer =
{
	__parents = { "InitDone" },
	
	seq_list = false,
	seq_states = false,
	registers = false,
	watch_dog_rt = false,
	watch_dog_gt = false,
	manually_stopped = false,
	
	last_loop_time = -1,
	loops_count = 0,
	seed = 0,
	keep_alive = false,
	map = false,

	seq_started = false,
}

GameVar("s_SeqListPlayers", {})
GameVar("GlobalRegisters", {}, {__index = function(t, k) return rawget(_G, k) end})
GameVar("s_SeqRestarts", 0)

-- This should be used for debug/hedgehog only; override in your project if you want it smarter
function GetSequenceListPlayerForDebug(seq_list)
	assert(IsKindOf(seq_list, "SequenceList"))
	local seq_list_name = type(seq_list) == "string" and seq_list or seq_list.id
	local seq_list_class = IsKindOf(seq_list, "SequenceList") and seq_list.class
	local all_players = s_SeqListPlayers or empty_table
	for i = 1, #all_players do
		local sl = all_players[i].seq_list
		if sl.name == seq_list_name and (not seq_list_class or seq_list_class == sl.class) then
			return all_players[i]
		end
	end
end

-- When loading a savegame, s_SeqListPlayers contains persisted copies of the lists
--		We support requesting them by name so we can use the right one
function OnMsg.LoadGame()
	local all_players = s_SeqListPlayers
	s_SeqListPlayers = {} -- !!! Tropico 5 save game compatibility: wipe everything
	for i = 1, #all_players do
		local player = all_players[i]
		local seq_list = player.seq_list
		-- !!! Tropico 5 save game compatibility: re-key sequence states from sequences to sequence names
		s_SeqListPlayers[i] = player
		local seq_states = player.seq_states
		for i = 1, #seq_list do
			local seq = seq_list[i]
			if seq_states[seq] then
				seq_states[seq.name] = seq_states[seq]
				seq_states[seq] = nil
			end
		end
	end
	-- replace sequences with their local copies if they're the same
	for i = 1, #all_players do
		local player = all_players[i]
		local seq_list = player.seq_list
		local local_seq_list = Scenarios[seq_list.id]
		if local_seq_list then
			local equal = 0
			for i = 1, #seq_list do
				local seq = seq_list[i]
				local local_seq = #local_seq_list >= i and local_seq_list[i].name == seq.name and local_seq_list[i] or table.find_value(local_seq_list, "name", seq.name)
				if compare(seq, local_seq, 2) then
					seq_list[i] = local_seq
					equal = equal + 1
				end
			end
			-- if all savegame sequences are found in the local list replace the whole list
			if equal == #seq_list then
				player.seq_list = local_seq_list
			end
		end
	end
end

function SequenceListPlayer:Init()
	local seq_list = self.seq_list
	assert(seq_list, "Player initialized without sequence list")
	self.registers = self.registers or {}
	setmetatable(self.registers, { 
		__index = GlobalRegisters, 
		__newindex = function (table, key, value)
			if type(key) == "string" and string.starts_with(key, "g_") then
				GlobalRegisters[key] = value
			else
				rawset(table, key, value)
			end
		end,
	})
	if self.seed == 0 then
		if seq_list.seed == 0 then
			self.seed = seq_list.sync and InteractionRand(max_int, "sequence_player") or AsyncRand()
		else
			self.seed = xxhash(seq_list.seed, seq_list.id)
		end
	end
	self.seq_states = {}
	s_SeqListPlayers[#s_SeqListPlayers + 1] = self
end

function SequenceListPlayer:AutostartSequences()
	for i = 1, #self.seq_list do
		local seq = self.seq_list[i]
		if seq.autostart then
			self:StartSequence(seq.name)
		end
	end
end

function SequenceListPlayer:Done(status)
	if self.seq_started then
		Msg("SequenceListPlayerStop", self)
	end
	DeleteThread(self.watch_dog_rt)
	self.watch_dog_rt = nil
	DeleteThread(self.watch_dog_gt)
	self.watch_dog_gt = nil
	table.remove_entry(s_SeqListPlayers, self)
	for i = 1, #self.seq_list do
		local seq = self.seq_list[i]
		self:StopSequence(seq.name, status or "done")
	end
	self.seq_list = nil
end

function SequenceListPlayer:StartWatchDog(real_time)
	if real_time then
		if self.watch_dog_rt then return end
		self.watch_dog_rt = CreateRealTimeThread(function()
			while true do
				Sleep(2987)
				self:WatchDog(true)
			end
		end)
		MakeThreadPersistable(self.watch_dog_rt)
	else
		if self.watch_dog_gt then return end
		self.watch_dog_gt = CreateGameTimeThread(function(self)
			while true do
				Sleep(2987)
				self:WatchDog(false)
			end
		end, self)
	end
end

function SequenceListPlayer:WatchDog(real_time)
	local seq_list = self.seq_list
	for i = 1, #seq_list do
		local seq = seq_list[i]
		if seq.real_time == real_time then
			local seq_state = self.seq_states[seq.name]
			local thread = seq_state and seq_state.thread
			if thread and not IsValidThread(thread) and seq_state.action then
				local instance = seq_state.action
				instance:Cleanup(self, false)	-- cleanup after abnormal termination
				-- starting from the next action
				-- NOTE: if the action returns different instruction pointer we can't
				-- calculate it since the action can not execute normally
				if seq_state.ip + 1 <= #seq then
					self:StartSequenceInternal(seq, seq_state.status, seq_state.ip + 1, seq_state.end_ip)
				else
					seq_state.action = nil
					seq_state.thread = nil
					seq_state.ip = nil
					seq_state.status = "done"
					Msg("SequenceStop", self, seq.name)
					Msg(self)
				end
			end
		end
	end
end

function SequenceListPlayer:Random(max, seed)
	local rand
	if seed then
		rand, seed = BraidRandom(seed, max)
	elseif not self.seed then
		assert(false, "Random() should not be called for a player with seed member specifically set to false.")
		return 0
	else
		rand, self.seed = BraidRandom(self.seed, max)
	end
	NetUpdateHash("SequenceListPlayer:Random", rand, max)
	return rand
end
						
function SequenceListPlayer:GetSequenceStatus(seq)
	local seq_name = type(seq) == "table" and seq.name or seq
	local seq_state = self.seq_states[seq_name]
	return seq_state and seq_state.status
end

function SequenceListPlayer:InitSequenceState(seq, clear_state)
	local seq_state = self.seq_states[seq.name]
	if seq_state and not clear_state then
		return seq_state
	end
	local us = string.byte("_")
	local registers = {map = self.map}
	setmetatable(registers, { 
		__index = self.registers, 
		__newindex = function (table, key, value)
			if type(key) == "string" and (string.byte(key, 1) == us or string.byte(key, 2) == us) then
				self.registers[key] = value
			else
				rawset(table, key, value)
			end
		end,
	})

	seq_state = { status = "waiting", registers = registers }
	self.seq_states[seq.name] = seq_state
	if Platform.pc and Platform.developer then
		seq_state.executed = {}
		seq_state.errors = {}
		for i = 1, #seq do
			seq[i]:WarningsCheck(self, seq, registers)
		end
	end
	return seq_state
end

function SequenceListPlayer:IsSequenceRunning(name)
	local seq_state = self.seq_states[name]
	local thread = seq_state and seq_state.thread
	return IsValidThread(thread)
end

function SequenceListPlayer:IsRunning()
	local seq_list = self.seq_list or ""
	for i = 1, #seq_list do
		if self:IsSequenceRunning(seq_list[i].name) then
			return true
		end
	end
end

function SequenceListPlayer:EstimateDuration()
	local seq_list = self.seq_list or ""
	local max_duration = 0
	for i = 1, #seq_list do
		local seq_duration = 0
		local seq = seq_list[i]
		for j = 1, #seq do
			local action_duration = seq[j]:EstimateDuration()
			if not action_duration then
				return
			end
			seq_duration = seq_duration + action_duration
		end
		max_duration = Max(max_duration, seq_duration)
	end
	return max_duration
end

function SequenceListPlayer:WaitSequence(name)
	while self:IsSequenceRunning(name) do
		WaitMsg(self)
	end
end

function SequenceListPlayer:Wait()
	while self:IsRunning() do
		WaitMsg(self)
	end
end

function SequenceListPlayer:StopSequence(seq_name, status)
	if type(seq_name) == "table" then
		Msg(seq_name) -- !!! Tropico 5 savegame compatibility
		seq_name = seq_name.name
	end
	local seq_state = self.seq_states[seq_name]
	if not seq_state then return end
	seq_state.status = status or "stopped"
	seq_state.sync_iter = nil
	seq_state.local_iter = nil
	if seq_state.thread then
		local thread = seq_state.thread
		if seq_state.action then
			seq_state.action:Cleanup(self, false)
		end
		seq_state.action = nil
		seq_state.thread = nil
		seq_state.ip = nil

		Msg("SequenceStop", self, seq_name)
		Msg(self)

		DeleteThread(thread, status == "manually stopped") -- any command that stops its sequence should take care to kill its thread
	end
end

function SequenceListPlayer:StartSequenceInternal(seq, status, start_ip, end_ip, dynamic_data)
	status = status or "started"
	local seq_state = self.seq_states[seq.name]
	seq_state.status = status
	self:StartWatchDog(seq.real_time)
	if status ~= "done" and status ~= "manually stopped" then
		seq_state.thread = (seq.real_time and CreateMapRealTimeThread or CreateGameTimeThread)(function(self, seq, start_ip, end_ip, dynamic_data)
			self:ExecuteSequence(seq, start_ip, end_ip, dynamic_data)
		end, self, seq, start_ip, end_ip, dynamic_data)
	end
end

function SequenceListPlayer:StartSequence(seq_name, status, start_ip, end_ip, clear_state)
	local seq
	if type(seq_name) == "string" then
		seq = table.find_value(self.seq_list, "name", seq_name)
	else
		seq = seq_name
		seq_name = seq.name
	end
	if not seq or #seq == 0 then
		return
	end
	
	if not self.seq_started then
		self.seq_started = true
		Msg("SequenceListPlayerStart", self)
	end

	local state = self:InitSequenceState(seq, clear_state)
	self:StopSequence(seq.name)
	if type(start_ip) == "string" then
		start_ip, end_ip = seq:GetSectionBounds(start_ip)
	end
	self:StartSequenceInternal(seq, status, start_ip, end_ip)
	Msg("SequenceStart", self, seq.name, start_ip, end_ip)
	Msg(self)
	return state
end

function SequenceListPlayer:CleanUp()
end

function SequenceListPlayer:UpdateHash(seq, ip, action)
end

function SequenceListPlayer:AddHistory(action, ip, sequence)
end

----------------------------------------------------------------
if Platform.editor then
	function SequenceListPlayer:AddHistory(action, ip, sequence)
		local list = self.seq_list 
		if not list then
			return
		end
		if Platform.editor then
			list.history_count = list.history_count + 1
			local text = {GameTime(), sequence, ip, action, list.history_count}
			if #list.history_log == 0 then
				list.history_log = {text}
			else
				table.insert(list.history_log, 1, text)
			end
			if #list.history_log > list.logsize then
				while #list.history_log > list.logsize do
					table.remove(list.history_log)
				end
				table.insert(list.history_log, empty_table)
			end
			if PropEditor_IsObjectEdited(list) then
				PropEditorObjChanged(list)
				PropEditorObjChanged(list.history_log)
			end
		end
	end
end
----------------------------------------------------------------

function SequenceListPlayer:ExecuteSequence(seq, start_ip, end_ip, dynamic_data)
	local seq_state = self:InitSequenceState(seq)
	while true do
		seq_state.ip = start_ip or 1
		seq_state.end_ip = end_ip or 1000000
		local ip = seq_state.ip
		local action = ip and seq[ip]
		local start_time = GameTime()
		local executed = seq_state.executed
		local registers = seq_state.registers
		while action do
			action.__index = action
			local instance = setmetatable({}, action)

			seq_state.action = instance
			if executed then
				executed[action] = true
			end
			self:UpdateHash(seq, ip, action)
			self:AddHistory(instance, ip, seq)
			ip = instance:Exec(self, ip, seq, registers, dynamic_data)
			dynamic_data = false
			instance:Cleanup(self, true)
			ip = ip or seq_state.ip + 1
			action = ip <= seq_state.end_ip and rawget(seq, ip)
			seq_state.ip = ip
		end
		if not seq.loop then
			break
		end
		if GameTime() == start_time then
			Sleep(const.SequenceDefaultLoopDelay)
		end
		start_ip = nil
		end_ip = nil
		registers.loop = (registers.loop or 0) + 1
	end
	seq_state.action = nil
	seq_state.thread = nil
	seq_state.ip = nil
	seq_state.status = "done"
	Msg("SequenceStop", self, seq.name)
	Msg(self)
	local keep_for_debug = Platform.developer and Platform.editor and not self.seq_list:IsKindOf("Scene")
	if not (self.keep_alive or keep_for_debug or self:IsRunning()) then
		self:delete()
	else
		self:CleanUp()
	end
end

function SequenceListPlayer:UpdateCurrentIP(seq)
	local seq_state = self.seq_states[seq.name]
	local action    = seq_state and seq_state.action
	if action then
		local new_ip = table.find(seq, action) or table.find(seq, getmetatable(action))
		-- new_ip can be nil if the currently executed action is deleted
		seq_state.ip = new_ip or seq_state.ip - 1
	end
end

function SequenceListPlayer:Eval(expression, registers)
	if self.seq_list.user_sequence_list then
		-- set for challenges; changes Eval semantics to only accept registers and numbers
		local ret = expression:sub(1, 7)
		if ret ~= "return " then
			return 0
		end
		
		local val = expression:sub(8, -1)
		local num = tonumber(val)
		if num then
			return num
		end
		return (registers or self.registers)[val]
	end

	return dostring(expression, registers or self.registers)
end

function SequenceListPlayer:CheckForInfiniteLoop(action)
	local loops = self.loops_count
	if self.last_loop_time == now() then
		loops = loops + 1
	else
		self.last_loop_time = now()
		loops = 1
	end
	self.loops_count = loops
	if loops > 100 then
		self:Error(action, "Infinite loop detected!")
		Sleep(500)
	end
end

function SequenceListPlayer:Error(action, fmt, ...)
	if self.seq_list.id == "Help" then
		return
	end

	-- we could be passed a "wrapped" version of an action (see RunSequence) - if so unwrap it
	local action_index = getmetatable(action).__index
	if action_index ~= _G[action.class] then
		action = action_index
	end

	-- we will have to find the sequence by searching for the action
	local seq_name, seq
	for i = 1, #self.seq_list do
		seq = self.seq_list[i]
		for j = 1, #seq do
			if seq[j] == action then
				self:InitSequenceState(seq)
				seq_name = seq.name
				break
			end
		end
	end

	assert(not action.PropertyTranslation or IsT(fmt), "Translated sequence actions must have translated errors!")
	local msg = string.format(fmt, ...)
	local errors = seq_name and self.seq_states[seq_name].errors
	local full_error = string.format("Sequence [%s/%s]: %s", self.seq_list.id, seq_name or "unknown", msg)
	if errors then
		-- store the error message in the sequence run-time state
		print(full_error)
		errors[action] = msg
		if config.SequenceDebuggerPopOnError == 1 and Platform.developer then
			SequenceListNotifyError(self, seq)
		end
	else
		assert(false, full_error)
	end
end

function GetSequenceListPlayer(seq_list)
	-- ATTN: match by name so we can work with Pluto-loaded sequence lists
	local seq_list_name = seq_list.id
	local all_players = s_SeqListPlayers or ""
	for i = 1, #all_players do
		if all_players[i].seq_list.id == seq_list_name then
			return all_players[i]
		end
	end
end

function CreateSequenceListPlayer(seq_list, map)
	if seq_list.singleton then
		local seq_player = GetSequenceListPlayer(seq_list)
		if seq_player then
			return seq_player
		end
	end
	return SequenceListPlayer:new{seq_list = seq_list, map = map}
end

function StartSequenceList(seq_list, ...)
	local player = CreateSequenceListPlayer(seq_list, ...)
	player:AutostartSequences()
	return player
end

function StopAllSequenceListPlayers(seq_list)
	local seq_list_name = type(seq_list) == "string" and seq_list or seq_list.id
	local all_players = s_SeqListPlayers or empty_table
	for i = #all_players, 1, -1 do
		if all_players[i].seq_list.id == seq_list_name then
			all_players[i]:delete()
		end
	end
end

function RunSequenceList(seq_list, ...)
	StartSequenceList(seq_list, ...):Wait()
end

local function UpdateSequenceListPlayers(seq_list, seq, action)
	local all_players = s_SeqListPlayers or ""
	for i = 1, #all_players do
		if all_players[i].seq_list == seq_list then
			all_players[i]:UpdateCurrentIP(seq)
		end
	end
end

OnMsg.NewSequenceAction    = UpdateSequenceListPlayers
OnMsg.DeleteSequenceAction = UpdateSequenceListPlayers
OnMsg.MoveSequenceAction   = UpdateSequenceListPlayers

function NetGetScenarioData()
	local data, data_local = {}, {}
	data.registers = next(GlobalRegisters) ~= nil and table.copy(GlobalRegisters) or nil
	data.restarts = s_SeqRestarts ~= 0 and s_SeqRestarts or nil
	data.players = {}
	data_local.players = {}
	local all_players = s_SeqListPlayers or ""
	for i = 1, #all_players do
		local seq_player = all_players[i]
		local seq_list = seq_player.seq_list
		local pdata = {}
		local pdata_local
		if Scenarios[seq_list.id] then
			pdata.registers = next(seq_player.registers) ~= nil and table.copy(seq_player.registers) or nil
			pdata.seed = seq_player.seed
			pdata.seq_started = seq_player.seq_started
			pdata.seq_states = {}
			local seq_states = seq_player.seq_states
			for i = 1, #seq_list do
				local seq = seq_list[i]
				local seq_state = not seq.force_autostart and seq_states[seq.name]
				if seq_state then
					local state = {}
					local dynamic_data = {}
					if seq_state.action then
						seq_state.action:GetDynamicData(dynamic_data)
					end
					state.dynamic_data = next(dynamic_data) and dynamic_data or nil
					state.end_ip = seq_state.end_ip
					state.ip = seq_state.ip
					state.sync_iter = seq_state.sync_iter and next(seq_state.sync_iter) and table.copy(seq_state.sync_iter) or nil
					state.registers = next(seq_state.registers) ~= nil and table.copy(seq_state.registers) or nil
					state.status = seq_state.status
					if seq.is_local then
						pdata_local = pdata_local or {}
						pdata_local.registers = next(seq_player.registers) ~= nil and table.copy(seq_player.registers) or nil
						pdata_local.seed = seq_player.seed
						pdata_local.seq_started = seq_player.seq_started
						pdata_local.seq_states = pdata_local.seq_states or {}
						pdata_local.seq_states[seq.name] = state
					else
						pdata.seq_states[seq.name] = state
					end
				end
			end
			data.players[ seq_list.id ] = pdata
			data_local.players[ seq_list.id ] = pdata_local
		end
	end
	return data, data_local
end

function NetSetScenarioData(data, data_local)
	table.clear(GlobalRegisters)
	if data.registers then
		for k, v in pairs(data.registers) do GlobalRegisters[k] = v end
	end
	for i = 1, #Scenarios do
		local seq_list = Scenarios[i]
		local pdata = data.players[ seq_list.id ]
		local pdata_local = data_local and data_local.players[ seq_list.id ]

		-- ATTN: if an autostart seq_list has finished and the player was deleted, we'll start it again here (this is ok for FVH)
		if not pdata and not pdata_local and seq_list.autostart then
			-- Simple autostart
			StartSequenceList(seq_list)
		elseif pdata or pdata_local then
			local seq_player = CreateSequenceListPlayer(seq_list)
			-- 1. Copy the player registers from the sync and local data (sync has priority)
			if pdata and pdata.registers then
				for k, v in pairs(pdata.registers) do seq_player.registers[k] = v end
			end
			if pdata_local and pdata_local.registers then
				for k, v in pairs(pdata_local.registers) do 
					if not pdata or not pdata.registers[k] then
						seq_player.registers[k] = v 
					end
				end
			end
			--
			seq_player.seed = pdata and pdata.seed or pdata_local.seed
			seq_player.seq_started = pdata and pdata.seq_started or pdata_local and pdata_local.seq_started
			for i = 1, #seq_list do
				local seq = seq_list[i]
				local saved_state
				if not seq.force_autostart then
					if seq.is_local then
						saved_state = pdata_local and pdata_local.seq_states[seq.name]
					else
						saved_state = pdata and pdata.seq_states[seq.name]
					end
				end
				if seq.force_autostart or not saved_state and seq.autostart then
					seq_player:StartSequence(seq.name)
				elseif saved_state then
					local seq_state = seq_player:InitSequenceState(seq)
					if saved_state.registers then
						for k, v in pairs(saved_state.registers) do seq_state.registers[k] = v end
					end
					if saved_state.sync_iter then
						seq_state.sync_iter = table.copy(saved_state.sync_iter)
						seq_state.local_iter = table.copy(saved_state.sync_iter)
					end
					seq_player:StartSequenceInternal(seq, saved_state.status, saved_state.ip, saved_state.end_ip, saved_state.dynamic_data)
				end
			end
		end
	end
	s_SeqRestarts = data.restarts or 0
end
