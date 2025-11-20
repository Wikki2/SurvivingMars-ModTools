DefineClass.LogClass = {
	__parents = { "PropertyObject" },
	LogFilePath = true, -- true means "<class>.log"
	LogClear = true, -- clear after executable restart
	LogClearOnNewGame = false, -- clear on new game
}

if FirstLoad then
	Logs = {}
end

function LogClass:GetLogOutputPath(log_path)
	log_path = log_path or self.LogFilePath
	if not log_path then return end
	if log_path == true then
		return string.concat("", "AppData/logs/", self.class, ".log")
	end
	return "AppData/logs/" .. log_path
end

function LogClass:GetLogOutput()
	local filepath = self:GetLogOutputPath()
	if not Logs[filepath] then
		Logs[filepath] = LogOutput:new({
			log_class = self.class,
			filepath = filepath,
			LogClearOnNewGame = self.LogClearOnNewGame,
		}, self.LogClear)
	end
	return Logs[filepath]
end

function LogClass:ClearLogOutput()
	local log = self:GetLogOutput()
	if not log then return end
	log:Flush(true) -- clear
end

function LogClass:LogPushIndent()
	local log = self:GetLogOutput()
	if not log then return end
	log.indent = log.indent .. "\t"
end

function LogClass:LogPopIndent()
	local log = self:GetLogOutput()
	if not log then return end
	assert(log.indent ~= "", "LogPopIndent() called without matching LogPushIndent()")
	log.indent = log.indent:sub(1, -2)
end

function LogClass:Log(...)
	local log = self:GetLogOutput()
	if not log then return end
	return log:Logf(log.indent, ...)
end

function LogClass:LogLevel(level, ...)
	assert(level > -2 and level < 2)
	local log = self:GetLogOutput()
	if not log then return end
	local indent = log.indent
	if level == -1 then
		indent = indent:sub(1, -2)
	elseif level == 1 then
		indent = indent .. "\t"
	end
	return log:Logf(indent, ...)
end

function LogClass:OpenLogFile()
	local log = self:GetLogOutputPath()
	OpenLogViewer(log)
end

function LogClass:OpenLogFileOnce()
	local log = self:GetLogOutputPath()
	OpenLogViewerOnce(log)
end

---- LogOutput

DefineClass.LogOutput = {
	__parents = { "InitDone" },
	indent = "",
	filepath = false,
	buffer = false,
	max_buffer_size = 4096,
	flush_thread = false,
}

function LogOutput:Init(clear)
	if self.parent_log then return end
	assert(self.filepath)
	if clear then
		self:Flush(true)
	else
		self.buffer = pstr("", self.max_buffer_size)
	end
end

function LogOutput:Logf(indent, ...)
	local log_buffer = self.buffer
	if not log_buffer then return end
	log_buffer:append(indent or "")
	log_buffer:appendf(...)
	log_buffer:append("\n")
	if #log_buffer > self.max_buffer_size - 256 then
		self:Flush()
	end
end

function LogOutput:Flush(clear, wait)
	if not clear and #self.buffer == 0 or not self.filepath then return end
	self.flush_thread = LaunchRealTimeThread(function(self, prev_flush, buffer, clear)
		if prev_flush then
			if not WaitMsg(prev_flush, 5000) then
				printf("LogFile %s timeout waiting previous flush (buffer %d)", self.filepath, #buffer)
			end
		end
		local err = AsyncStringToFile(self.filepath, clear and "" or buffer, clear and -2 or -1)
		if err then
			printf("LogFile %s writing error %s", self.filepath, err)
		end
		if buffer then buffer:free() end
		if self.flush_thread == CurrentThread() then
			self.flush_thread = false
		end
		Msg(CurrentThread())
	end, self, self.flush_thread, self.buffer, clear)
	self.buffer = pstr("", self.max_buffer_size)
	if wait and IsValidThread(self.flush_thread) then
		WaitMsg(self.flush_thread)
	end
end


----- periodic flush

function FlushLogs()
	for _, log in pairs(Logs) do
		if #log.buffer > 0 then
			log:Flush()
		end
	end
end

if FirstLoad then
	CreateRealTimeThread(function()
		while true do
			procall(FlushLogs)
			Sleep(353)
		end
	end)
end

function ClearLogsOnNewGame()
	for _, log in pairs(Logs) do
		if log.LogClearOnNewGame then
			log:Flush(true)
		end
	end
end

OnMsg.NewGame = ClearLogsOnNewGame
OnMsg.LoadGame = ClearLogsOnNewGame

----- globals

function LogIndentMethod(class, method)
	dbg(LogIndentMethodInternal(class, method))
end

function LogIndentMethodInternal(class, method)
	assert(class and class[method])
	local old_method = class[method]
	class[method] = function(self, ...)
		self:LogPushIndent()
		local res = pack_params(old_method(self, ...))
		self:LogPopIndent()
		return unpack_params(res)
	end
end

function GedOpenLogFile(ged_editor, class_name)
	local class = g_Classes[class_name]
	if class then
		class:OpenLogFile()
	end
end

function GedClearLogFile(ged_editor, class_name)
	local class = g_Classes[class_name]
	if class then
		class:ClearLogOutput()
	end
end
