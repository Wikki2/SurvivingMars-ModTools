--[[@@@
@class Notifier
Simpler alternative to the Reaction system, intended for a single notification of registered objects
--]]
DefineClass.Notifier = {
	__parents = { "PropertyObject" },
	notify_registers = false,
}

--[[@@@
Register an object to be notified at a given event. The object needs to have a method with the same name as the event.
@function void Notifier:RegisterNotification(string event_name, object obj_to_notify)
--]]
function Notifier:RegisterNotification(event_name, obj_to_notify)
	assert(obj_to_notify and event_name and obj_to_notify[event_name])
	if not obj_to_notify or not event_name then
		return
	end
	local registers = self.notify_registers
	if not registers then
		self.notify_registers = { [event_name] = { obj_to_notify } }
		return
	end
	local objs_to_notify = registers[event_name]
	if not objs_to_notify then
		registers[event_name] = { obj_to_notify }
		return
	end
	table.insert_unique(objs_to_notify, obj_to_notify)
end

--[[@@@
Notify all registered object for a given event.
@function void Notifier:NotifyRegistered(string event_name, ...)
--]]
function Notifier:NotifyRegistered(event_name, ...)
	local registers = self.notify_registers
	local objs_to_notify = registers and registers[event_name]
	if not objs_to_notify then return end
	for _, obj_to_notify in ipairs(objs_to_notify) do
		local method = obj_to_notify[event_name]
		if not method then
			assert(false, string.format("No such method %s in %s", event_name, obj_to_notify.class))
		else
			sprocall(method, obj_to_notify, self, ...)
		end
	end
	return true
end

--[[@@@
Notify all registered object for a given event and remove them.
@function void Notifier:NotifyRegisteredAndForget(string event_name, ...)
--]]
function Notifier:NotifyRegisteredAndForget(event_name, ...)
	if self:NotifyRegistered(event_name, ...) then
		registers[event_name] = nil
		if not next(registers) then
			self.notify_registers = nil
		end
	end
end
