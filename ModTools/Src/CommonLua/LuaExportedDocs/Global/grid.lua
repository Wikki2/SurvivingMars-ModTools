-- This file is to provide function information to the language server

---------- Common grid functions ------------------------------------------------------------------------------------------

function IsGrid(grid)
end

function NewGrid(width, height, bits, def)
end

function NewHierarchicalGrid(width, height, patch_size, bits, def)
end

function grid:size()
end

function grid:free()
end

function grid:clone()
end

function grid:copy(other)
end

function grid:get(x, y)
end

function grid:set(x, y, value)
end


---------- ComputeGrid specific ------------------------------------------------------------------------------------------
--[[
The majority of the functions have inplace variant AND a variant with a provided different destination grid:
Grid<Operation>(grid, ...)
Grid<Operation>(grid, dest, ...)
--]]

function IsComputeGrid(grid)
end

function NewComputeGrid(width, height, format, bits)
end

function GridMulDivAdd(grid, mul, div, add, scale)
--[[
	-- `mul` can be grid or number
	-- `scale` is the scale of the arguments
	grid = grid * mul / div + add / scale
--]]
end

function GridAddMulDiv(grid, add, mul, div)
--[[
	-- `add` can be grid only
	grid = grid + add * mul / div
--]]
end

-- distance field
function GridDistance(grid, tile, max)
end

-- change data format: F, U(16), U(8)
function GridRepack(grid, format, bits)
end

-- create a similar grid to serve as destination of grid operations
function GridDest(grid)
end

function GridMask(grid, from, to, scale)
end

function GridNormalize(grid, from, to, scale)
end

-- compute the min and the max values in the grid(mask is optional)
function GridMinMax(grid, mask, scale, return_offset)
end

-- remove the invalid values around valid ones
function GridFence(grid, value)
end
