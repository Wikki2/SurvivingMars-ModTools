
MapVar("supply_connection_grid", function(map)
	return HasGameLogic(map) and SupplyConnectionGrid:new({}, map.hex_width, map.hex_height) or false
end)

function GetSupplyConnectionGrid(obj)
	return obj:GetMap().supply_connection_grid
end

DefineClass.SupplyConnectionGrid = {
	__parents = { "InitDone" },
	water = false,
	electricity = false,
}

function SupplyConnectionGrid:Init(hex_width, hex_height)
	self.electricity = NewHierarchicalGrid(hex_width, hex_height, 16, 32)
	self.water = NewHierarchicalGrid(hex_width, hex_height, 16, 32)
end
