DefineClass.ThreadsObject = {
	__parents = { "InitDone" },
	
	game_time_threads = false
}

function ThreadsObject:Done()
	for name, thread in pairs(self.game_time_threads) do
		DeleteThread(thread, true)
	end
	self.game_time_threads = nil
end


function ThreadsObject:CreateThread(name, func, ...)
	func = func or name
	if not self.game_time_threads then
		self.game_time_threads = {}
	end
	assert(not func or type(func) == "function")
	assert(not self.game_time_threads[name] or not IsValidThread(self.game_time_threads[name]), "Thread '" .. tostring(name or "default") .. "' is being created anew")
	DeleteThread(self.game_time_threads[name])
	self.game_time_threads[name] = CreateGameTimeThread(func, ...)
end

function ThreadsObject:DeleteThread(name, allow_if_current)
	if not self.game_time_threads then return end
	if self.game_time_threads[name] then
		DeleteThread(self.game_time_threads[name], allow_if_current)
		self.game_time_threads[name] = nil
		if not next(self.game_time_threads) then 
			self.game_time_threads = false
		end
	end
end

function ThreadsObject:GetThread(name)
	local thread = self.game_time_threads and self.game_time_threads[name]
	return IsValidThread(thread) and thread
end

function ThreadsObject:IsThreadRunning(name)
	return IsValidThread(self.game_time_threads and self.game_time_threads[name])
end

function ThreadsObject:GetThreadName(thread)
	thread = thread or CurrentThread()
	for name, _thread in pairs(self.game_time_threads) do
		if _thread == thread then
			return name
		end
	end
end
