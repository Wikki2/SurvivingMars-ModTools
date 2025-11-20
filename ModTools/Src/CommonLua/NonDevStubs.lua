DbgClear = empty_func
DbgSetColor = empty_func
DbgClearColors = empty_func

SaveMinimap = empty_func
PrepareMinimap = empty_func

DbgSetErrorOnPassEdit = empty_func
DbgClearErrorOnPassEdit = empty_func

ToggleFramerateBoost = empty_func

GetBugReportTagsForGed = empty_func

FindFunctionByAddress = empty_func

FunctionProfilerStart = empty_func
FunctionProfilerStop  = empty_func

function OnMsg.Autorun()
	DbgShowOverlay = rawget(_G, "DbgShowOverlay") or empty_func
	DbgCloseOverlay = rawget(_G, "DbgCloseOverlay") or empty_func
	DbgToggleOverlay = rawget(_G, "DbgToggleOverlay") or empty_func
	DbgUpdateOverlay = rawget(_G, "DbgUpdateOverlay") or empty_func
end

OpenUserConfig = empty_func
IsProfilingActive = empty_func
