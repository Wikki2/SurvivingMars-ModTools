DefineClass.VegetationObstructor = {
	__parents = { "Object" },
	vo_apply_on_game_init = true,
	vo_rem_on_done = true,
}

function VegetationObstructor:GameInit()
	if self.vo_apply_on_game_init then
		self:ApplyVegObstruction()
	end
end

function VegetationObstructor:Done(done_map)
	if done_map then return end
	if self.vo_rem_on_done then
		self:RemoveVegObstruction()
	end
end

local sss = { 
	point(0, 0), 
	point(1, 0),
	point(0, 1),
	point(-1, 1),
	point(-1, 0),
	point(0, -1),
	point(1, -1),
}
function VegetationObstructor:GetVegObstructionShape()
	return sss
end

function VegetationObstructor:ApplyVegObstruction()
	if MainMap then
		ApplyIDToOverlayGrid(VegetationGrid, self, self:GetVegObstructionShape(), forbid_growth)
	end
end

function VegetationObstructor:RemoveVegObstruction()
	if MainMap then
		ApplyIDToOverlayGrid(VegetationGrid, self, self:GetVegObstructionShape(), ~forbid_growth, true)
	end
end

function dbg_GetGrowthForbidAtCursor()
	local data = dbg_GetVegGridValueAtCursor()
	if (data & forbid_growth) == forbid_growth then
		return 1
	else
		return 0
	end
end
