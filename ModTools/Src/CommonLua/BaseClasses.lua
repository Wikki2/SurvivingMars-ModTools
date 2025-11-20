MapVar("HiddenSpawnedObjects", false)

function ToggleSpawnedObjects(map)
	map = map or CurrentMap
	map:HideSpawnedObjects(not map.HiddenSpawnedObjects)
end
OnMsg.GameEnterEditor = function(map)
	map:HideSpawnedObjects(true)
end
OnMsg.GameExitEditor = function(map)
	map:HideSpawnedObjects(false)
end

----

local function SortByItems(self)
	return self:GetSortItems()
end

DefineClass.SortedBy = {
	__parents = {"PropertyObject"},
	properties = {
		{ id = "SortBy", editor = "set", default = false, items = SortByItems, max_items_in_set = 1, border = 2, three_state = true },
	},
}

function SortedBy:GetSortItems()
	return {}
end

function SortedBy:SetSortBy(sort_by)
	self.SortBy = sort_by
	self:Sort()
end

function SortedBy:ResolveSortKey()
	for key, value in pairs(self.SortBy) do
		return key, value
	end
end

function SortedBy:Cmp(c1, c2, sort_by)
end

function SortedBy:Sort()
	local key, dir = self:ResolveSortKey()
	table.sort(self, function(c1, c2)
		return self:Cmp(c1, c2, key)
	end)
	if not dir then
		table.reverse(self)
	end
end

----

