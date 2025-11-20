NetEvents = {}
NetSyncEvents = {}
NetSyncLocalEffects = {}
NetSyncRevertLocalEffects = {}
if FirstLoad then
	netInGame = false
end

netAllowGossip = false
function NetGossip() end

function NetTempObject(o) end
function OnHandleAssigned(handle) end

function IsAsyncCode() return true end

function SuspendDesyncErrors(reason) end
function ResumeDesyncErrors(reason) end

local function ExecEvent(event, ...)
	if NetSyncRevertLocalEffects[event] then
		NetSyncRevertLocalEffects[event](...)
	end
	Msg("SyncEvent", event, ...)
	NetSyncEvents[event](...)
end

function NetSyncEvent(event, ...)
	assert(NetSyncEvents[event])
	if NetSyncLocalEffects[event] then
		NetSyncLocalEffects[event](...)
	end
	local params, err = Serialize(...)
	assert(params, err)
	procall(ExecEvent, event, Unserialize(params))
end
