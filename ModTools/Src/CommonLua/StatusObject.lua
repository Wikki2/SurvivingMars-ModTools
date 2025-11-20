DefineClass.StatusObject = {
	__parents = { "InitDone" },
	
	-- state
	active_statuses = false,
	active_statuses_params = false,
}

function StatusObject:Init()
	self.active_statuses = {}
	self.active_statuses_params = {}
end

function StatusObject:Done(done_map)
	if done_map then return end
	self:ClearStatuses()
end

function StatusObject:OnSetPlayer(new_player, old_player)
	-- changing the player should remove all active statuses
	-- all the different mechanics should reevaluate their statuses for the new player
	self:ClearStatuses(old_player)
end

function StatusObject:ClearStatuses(old_player)
	for _, status in ripairs(self.active_statuses) do
		self:RemoveStatus(status, old_player)
	end
end

function StatusObject:GetActiveStatuses()
	return self.active_statuses
end

function StatusObject:GetActiveStatusesParams()
	return self.active_statuses_params
end

function StatusObject:HasStatus(status)
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end
	return self.active_statuses[status]
end

function StatusObject:AddStatus(status, params)
	if not status then return end
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end
	if not self.active_statuses[status] then
		table.insert(self.active_statuses, status)
		self.active_statuses[status] = true
		self.active_statuses_params = table.create_set(self.active_statuses_params, status, params)
		if self.player then
			self.player:AddStatusObject(status, self, params)
		end
	else
		ObjModifiedDelayed(status)
	end
	Msg("OnStatusAdded", self, status, params)
end

function StatusObject:RemoveStatus(status, player)
	if not status then return end
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end
	if self.active_statuses[status] then
		player = player or self.player
		if player then
			player:RemoveStatusObject(status, self)
		end
		table.remove_entry(self.active_statuses, status)
		self.active_statuses[status] = nil
		if self.active_statuses_params then
			self.active_statuses_params[status] = nil
		end
	end
	Msg("OnStatusRemoved", self, status)
end

function StatusObject:AddStatusWithRefCount(status)
	if not status then return end
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end
	local count = self.active_statuses[status]
	if not count then
		return self:AddStatus(status)
	elseif count == true then
		count = 2
	elseif type(count) == "number" then
		count = count + 1
	else
		assert(false, "Ref count expected!")
		return
	end
	self.active_statuses[status] = count
end

function StatusObject:RemoveStatusWithRefCount(status, player)
	if not status then return end
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end
	local count = self.active_statuses[status]
	if not count then
		return self:AddStatus(status)
	elseif count == true then
		count = 0
	elseif type(count) == "number" then
		count = count - 1
	else
		assert(false, "Ref count expected!")
		return
	end
	if count <= 0 then
		return self:RemoveStatus(status, player)
	end
	self.active_statuses[status] = count
end

-- actual object class to be used in map enums
DefineClass("StatusCObject", "StatusObject", "Object")


----- AddEnemyObjectStatus

-- attach a special status object for a different player than the referenced object's player in order to show a notification
-- e.g. an enemy's squad is attacking your city so you need to be notified about it
-- these objects are deleted when the notification is dismissed
DefineClass("StatusObjectAttach", "StatusCObject")

function AddEnemyObjectStatus(obj, my_player, status, params)
	if not IsValid(obj) then return end
	my_player = my_player or UIPlayer
	local temp = StatusObjectAttach:new({
		player = my_player,
		delete_on_dismiss = true,
		status_on_parent = true,
	}, obj)
	obj:Attach(temp)
	temp:AddStatus(status, params)
end

function RemoveEnemyObjectStatus(obj, my_player, status)
	if not IsValid(obj) then return end
	if not my_player then return end
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end
	obj:DestroyAttaches("StatusObjectAttach", function(attach, my_player, status)
		return attach.player == my_player and attach.active_statuses[status]
	end, my_player, status)
end


----- ObjectStatus

DefineClass.ObjectStatusPreset = {
	__parents = { "MsgReactionsPreset" },
	
	properties = {
		category = "Display",
		{ id = "_", editor = "help", help = "For statuses that shouldn't be displayed in the UI, leave all Display properties empty." },
		{ id = "DisplayName", editor = "text", default = false, translate = true, },
		{ id = "DisplayNamePl", editor = "text", default = false, translate = true, },
		{ id = "Description", editor = "text", default = false, translate = true, },
		{ id = "DescriptionPl", editor = "text", default = false, translate = true, },
		{ id = "Icon", editor = "ui_image", default = false, },
		{ category = "Notification", id = "Notification", editor = "linked_presets", preset_classes = { "GameNotificationPreset" },
			help = "The notification preset used to show this status.",
		}
	},
	
	GlobalMap = "ObjectStatusPresets",
	EditorMenubarName = "Object statuses",
	EditorMenubar = "Editors.UI",
}

function ObjectStatusPreset:GetNotificationId()
	return self.id
end


----- PlayerStatusContainer

DefineClass.PlayerStatusContainer = {
	__parents = { "StatusObject" },
	
	status_map = false, -- map of status to objects
	status_dismissed_map = false, -- map of status to objects for dismissed statuses
}

function PlayerStatusContainer:Init()
	self.status_map = {}
	self.status_dismissed_map = {}
end

function PlayerStatusContainer:GetObjectsForStatus(status)
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end

	-- get only objects, which have not been dismissed
	local dismissed = self.status_dismissed_map[status]
	local list = self.status_map[status]
	if dismissed then
		list = table.ifilter(list, function(idx, item, dismissed)
			return not dismissed[item]
		end, dismissed)
	end
	return list
end

function PlayerStatusContainer:GetObjCountByStatus(status)
	if type(status) == "string" then
		status = ObjectStatusPresets[status] or status
	end
	
	-- count only objects, which have not been dismissed
	return #self.status_map[status] - #self.status_dismissed_map[status]
end

function PlayerStatusContainer:DismissObjectsStatus(status)
	local list = self.status_map[status]
	local dismissed = self.status_dismissed_map[status] or {}
	self.status_dismissed_map[status] = dismissed
	for _, obj in ripairs(list) do
		if obj.delete_on_dismiss then
			-- delete temporary status objects
			DoneObject(obj)
		elseif not dismissed[obj] then
			table.insert(dismissed, obj)
			dismissed[obj] = true
		end
	end
end

function PlayerStatusContainer:AddStatusObject(status, obj, params)
	local list = self.status_map[status] or {}
	self.status_map[status] = list
	if not list[obj] then
		table.insert(list, obj)
		list[obj] = true
		Msg("StatusObjectAdded", status, obj, params, self)
	end
end

function PlayerStatusContainer:RemoveStatusObject(status, obj)
	local dismissed = self.status_dismissed_map[status]
	if dismissed and dismissed[obj] then
		dismissed[obj] = nil
		table.remove_entry(dismissed, obj)
		if not next(dismissed) then
			self.status_dismissed_map[status] = nil
		end
	end
	local list = self.status_map[status]
	if list and list[obj] then
		list[obj] = nil
		table.remove_entry(list, obj)
		if not next(list) then
			self.status_map[status] = nil
		end
		Msg("StatusObjectRemoved", status, obj, self)
	end
end
