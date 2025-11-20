--[[@@@
@class PinnableObject
class overview...
--]]

MapVar("pinned", {})

local function AddPinnedObjs(objects_to_add, list, used, sort)
	local IsKindOf = IsKindOf
	local buildings = {}
	for i,obj in ipairs(objects_to_add) do
		if IsKindOf(obj, "PinnableObject") and obj:IsPinned() and not used[obj] then
			if sort then 
				buildings[#buildings + 1] = obj
			else
				list[#list + 1] = obj
			end
			used[obj] = true
		end
	end
	if sort then
		table.sortby(buildings, "class")
		table.iappend(list,buildings)
	end
end

function SortPins(map)
	local used, new_order = {}, {}
	local map = map or CurrentMap
	local labels = map.City and map.City.labels or empty_table	
	local pinned_objects = map.pinned
	
	if #pinned_objects > 1 then
		--supply rockets
		AddPinnedObjs(labels.SupplyRocket, new_order, used)
		--rovers
		AddPinnedObjs(labels.Rover, new_order, used)
		--domes
		AddPinnedObjs(labels.Dome, new_order, used)
		--drones
		AddPinnedObjs(labels.Drone, new_order, used)
		--orbital probes (only the first in the label is pinned)
		local probes = labels.OrbitalProbe or empty_table
		if IsKindOf(probes[1], "PinnableObject") and probes[1]:IsPinned() then
			new_order[#new_order + 1] = probes[1]
			used[probes[1]] = true
		end
		--buildings
		AddPinnedObjs(labels.Building, new_order, used, "sort")
		--colonists
		AddPinnedObjs(labels.Colonist, new_order, used)
		--everything else
		AddPinnedObjs(pinned_objects, new_order, used)
		
		map.pinned = new_order
	end
	Msg("PinsSorted", map)
end

function UnpinAll(force)
	for _, map in ipairs(LoadedMaps) do
		for i, obj in ripairs(map.pinned) do
			if force or obj:CanBeUnpinned() then 
				obj:TogglePin(force)
			end
		end
	end
end

function OnMsg.PostLoadGame()
	for _, map in ipairs(LoadedMaps) do
		SortPins(map)
	end
end

DefineClass.PinnableObject = {
	__parents = { "Object" },
	
	properties = {
		{ template = true, name = T(3459, "Pin Rollover Context"), id = "pin_rollover_context", category = "Pin",  editor = "text", default = "", },
		{ template = true, name = T(765, "Pin Rollover"), id = "pin_rollover", category = "Pin",  editor = "text", default = "", translate = true, },
		{ template = true, name = T(3460, "Pin Rollover Hint"), id = "pin_rollover_hint", category = "Pin",  editor = "text", default = T(7604, "<left_click> Select"), translate = true, },
		{ template = true, name = T(3461, "Pin Rollover Hint Xbox"), id = "pin_rollover_hint_xbox", category = "Pin",  editor = "text", default = T(7605, "<ButtonA> View"), translate = true, },
		{ template = true, name = T(9622, "Pin Summary 2"), id = "pin_summary2", category = "Pin",  editor = "text", default = "", translate = true, },
		{ template = true, name = T(3462, "Pin Summary 1"), id = "pin_summary1", category = "Pin",  editor = "text", default = "", translate = true, },
		{ template = true, name = T(3465, "Pin Progress Value"), id = "pin_progress_value", category = "Pin",  editor = "text", default = "", },
		{ template = true, name = T(3466, "Pin Progress Max"), id = "pin_progress_max", category = "Pin",  editor = "text", default = "", },
		{ template = true, name = T(3467, "Pin on Start"), id = "pin_on_start", category = "Pin",  editor = "bool", default = false, },
		{ template = true, name = T(3468, "Blink"), id = "pin_blink", category = "Pin",  editor = "bool", default = false, },
		{ template = true, name = T(3469, "Obvious Blink"), id = "pin_obvious_blink", category = "Pin",  editor = "bool", default = false, },
	},
	
	pinned_on_map = false,
	show_pin_toggle = true,
}

function PinnableObject:GameInit()	
	if self.pin_on_start then
		if self:GetMap().changing or self:AutoPinAvailable() then 
			self:TogglePin()
		end
	end 
end

function PinnableObject:OnTransferToMapDone(old_map)
	if self:IsPinned() then
		self:TogglePin(true)
		self:TogglePin()
	end
end

function PinnableObject:AutoPinAvailable()
	local pin_it = false

	local pinned = self:GetMap().pinned
	if #pinned > GetAccountStorageOptionValue("AutoPinMaxNum") then
		return pin_it
	end
	
	if ( self:IsKindOf("Dome") and GetAccountStorageOptionValue("AutoPinDomes") ) or
		( self:IsKindOf("DroneHubBase") and GetAccountStorageOptionValue("AutoPinDroneHubs") ) or 
		( self:IsKindOf("BaseRover") and GetAccountStorageOptionValue("AutoPinRovers") ) then  
			pin_it = true
	elseif self:IsKindOf("Colonist") then
		local colonist_traits = self.traits
		if colonist_traits.Founder and GetAccountStorageOptionValue("AutoPinFounders") then
			pin_it = true
		end
		if GetAccountStorageOptionValue("AutoPinRareColonists") then
			for trait_id, _ in pairs(self.traits) do
				if g_RareTraits[trait_id] then
					pin_it = true
					break
				end	
			end
		end
	end
	return pin_it
end

function PinnableObject:Done()
	if self:IsPinned() then
		self:TogglePin()
	end
end

function PinnableObject:GetPinProgress()
	local context = self.pin_rollover_context ~= "" and self:HasMember(self.pin_rollover_context) and self[self.pin_rollover_context] or self
	local max = context:GetProperty(self.pin_progress_max) or 100
	local progress = context:GetProperty(self.pin_progress_value) or 0
	return MulDivRound(progress, 100, max)
end

function PinnableObject:GetPinIcon()
	return self.display_icon
end

function PinnableObject:GetTitle()
	return self:GetDisplayName()
end

function PinnableObject:GetPinSummary()
	if self.pin_summary2 ~= "" then
		return T(9623, "<pin_summary1><newline><pin_summary2>")
	else
		return self.pin_summary1
  end
end

function PinnableObject:TogglePin(force, map)
	map = map or self:GetMap()
	local pins_dlg = GetDialog("PinsDlg")
	if self:IsPinned() then
		if self:CanBeUnpinned() or force then
			map = self.pinned_on_map
			table.remove_entry(map.pinned, self)
			self.pinned_on_map = false
			if pins_dlg and map == CurrentMap then
				pins_dlg:Unpin(self)
			end
		end
	else
		assert(IsValid(self), "Pinning an invalid object")
		self.pinned_on_map = map
		table.insert_unique(map.pinned, self)
		if pins_dlg and map == CurrentMap then
			pins_dlg:Pin(self)
			SortPins(map)
		end
	end
end

function PinnableObject:IsPinned()
	return self.pinned_on_map
end

function PinnableObject:GetPinnedMap()
	return self.pinned_on_map
end

function PinnableObject:CanBeUnpinned()
	return true
end

function PinnableObject:OnPinClicked(gamepad)
	-- return true to disable the standard select/view funcionality of the pin dialog
end

