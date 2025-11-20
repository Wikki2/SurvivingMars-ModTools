
----- Recent events

DefineClass.RecentEvents = {
	__parents = { "PropertyObject" },
	recent_events = false,
	recent_events_param = false,
}

function RecentEvents:MarkRecentEvent(event, param)
	if not event then return end
	local recent_events = self.recent_events
	if not recent_events then
		recent_events = {}
		self.recent_events = recent_events
		self.recent_events_param = {}
	end
	recent_events[event] = GameTime()
	self.recent_events_param[event] = param or nil
end

function RecentEvents:IsEventRecent(time, event, param)
	if not event then return end
	local recent_events = self.recent_events
	local event_time = recent_events and recent_events[event]
	if not event_time or GameTime() - event_time >= time then return end
	local event_param = self.recent_events_param[event]
	if param and param ~= event_param then return end
	return true, not param and event_param
end

function RecentEventsCombo()
	return GatherMsgItems("GatherRecentEvents")
end

function RecentEventParamsCombo(event)
	local params = {}
	if not event then return params end
	Msg("GatherRecentEventParams", event, params)
	table.sort(params)
	return params
end


----- ScriptCheckRecentEvent

DefineClass.ScriptCheckRecentEvent = {
	__parents = { "ScriptCondition", },

	properties = {
		{ id = "RecentEvent", name = "Recent event", 
			editor = "choice", default = false, items = function (self) return RecentEventsCombo() end, },
		{ id = "Param", name = "Param", 
			editor = "choice", default = false, items = function (self) return RecentEventParamsCombo(self.RecentEvent) end, },
		{ id = "Time", name = "How recent", 
			editor = "number", default = 960000, scale = "h", },
	},
	HasNegate = true,
	EditorView = Untranslated("<Param1View> recently did <RecentEvent> <def(Param,'')>"),
	EditorViewNeg = Untranslated("<Param1View> recently did not do <RecentEvent> <def(Param,'')>"),
	EditorName = "Check recent event",
	EditorSubmenu = "Conditions",
	Documentation = "Checks if an object (e.g. a player or a character) has recently experienced an event.",
	CodeTemplate = "IsEventRecent($self.Param1, self.Time, self.RecentEvent, self.Param)",
	Params = "Object:RecentEvents",
}

local IsKindOf = IsKindOf
function IsEventRecent(obj, time, event, param)
	if IsKindOf(obj, "RecentEvents") then
		return obj:IsEventRecent(time, event, param)
	else
		assert(false, "Requires a valid RecentEvents object")
	end
end

