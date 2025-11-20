local GetHeight = terrain.GetHeight
local height_tile = const.HeightTileSize
local InvalidZ = const.InvalidZ

function PlaceText(text, pos, color, editor_visibile_only)
	local obj = PlaceObject(editor_visibile_only and "ProcTextEditor" or "ProcText", nil, CurrentMap, nil, pos)
	obj:SetText(text)
	if color then
		obj:SetTextColor(color)
	end
	return obj
end

function RemoveAllTexts(map)
	map:MapDelete("map", "ProcText")
end

DefineClass.MeshParamSet = {
	__parents = { "PropertyObject" },
	properties = {
		
	},
	uniforms = false,
	uniforms_size = 0,
}

local uniform_sizes = {
	integer = 4,
	float = 4,
	color = 4,
	point2 = 8,
	point3 = 12,
}

function GetUniformMeta(properties)
	local uniforms = {}
	local offset = 0
	for _, prop in ipairs(properties) do
		local uniform_type = prop.uniform
		if uniform_type then
			if type(uniform_type) ~= "string" then
				if prop.editor == "number" then
					uniform_type = prop.scale and prop.scale ~= 1 and "float" or "integer"
				elseif prop.editor == "point" then
					uniform_type = "point3"
				else
					uniform_type = prop.editor
				end
			end
			local size = uniform_sizes[uniform_type]
			if not size then
				assert(false, "Unknown uniform type.")
			end
			local space = 16 - (offset % 16)
			if space < size then
				table.insert(uniforms, {id = false, type = "padding", offset = offset, size = space})
				offset = offset + space
			end
			table.insert(uniforms, {id = prop.id, type = uniform_type, offset = offset, size = size, scale = prop.scale})
			offset = offset + size
		end
	end
	return uniforms, offset
end

function OnMsg.ClassesPostprocess()
	ClassDescendantsList("MeshParamSet", function(name, def)
		def.uniforms, def.uniforms_size = GetUniformMeta(def:GetProperties())
	end)
end

function MeshParamSet:WriteBuffer(param_pstr, offset, getter)
	if not offset then
		offset = 0
	end
	if not getter then 
		getter = self.GetProperty
	end
	param_pstr = param_pstr or pstr("", self.uniforms_size)
	param_pstr:resize(offset)
	for _, prop in ipairs(self.uniforms) do
		local value
		if prop.type == "padding" then
			value = prop.size
		else
			value = getter(self, prop.id)
		end
		
		param_pstr:AppendUniform(prop.type, value, prop.scale)
	end
	return param_pstr
end

function MeshParamSet:ComposeBuffer(param_pstr, getter)
	return self:WriteBuffer(param_pstr, 0, getter)
end


function GetDefaultGeomData(color, no_tc_repeat)
	local clr = color and {GetRGBA(color)} or {}
	local tc = no_tc_repeat and {} or { 0, 0, }
	local data = {
		{name = "pos", format = const.fmt_float32_c3, values = {}},
		{name = "normal", format = const.fmt_float32_c3, repeat_values = true, values = {
			0, 0, 1,
		}},
		{name = "color", format = const.fmt_unorm8_c4, repeat_values = #clr > 0, values = clr},
		{name = "tc1", format = const.fmt_uint16_c2, repeat_values = not no_tc_repeat, values = tc},
		indices = {},
	}
	return data
end

function GetGeomDataNumVertices(data)
	if type(data) == "table" then
		return #data[1].values / 3
	end
	return data:get("numVertices")
end
local GetGeomDataNumVertices = GetGeomDataNumVertices

function GetGeomDataNumIndices(data)
	if type(data) == "table" then
		return #data.indices
	end
	return data:size("indices")
end

function AppendGeomDataIndices(data, ...)
	if type(data) == "table" then
		table.append_tuple(data.indices, ...)
		return
	end
	local n = select("#", ...)
	for i = 1,n do
		local arg = select(i, ...)
		data:push_back("indices", arg)
	end
end
local AppendGeomDataIndices = AppendGeomDataIndices

function AddGeomDataVertexValues(geom, x, y, z, color)
	local positions = geom[1]
	assert(positions.name == "pos")
	table.append_tuple(positions.values, x, y, z)

	local colors = geom[3]
	assert(colors.name == "color")
	if color and not colors.repeat_values then
		table.append_tuple(colors.values, GetRGBA(color))
	else
		assert(colors.repeat_values)
	end
end

local TmpVec3f = vec3f()
function AddGeomDataVertexCoords(geom, cx, cy, cz, color)
	if type(geom) == "table" then
		return AddGeomDataVertexValues(geom, cx*inv_guim, cy*inv_guim, cz*inv_guim, color)
	end
	AddProcMeshVertex(geom, TmpVec3f:set_values(cx*inv_guim, cy*inv_guim, cz*inv_guim), color)
end

function AddGeomDataVertex(geom, pos, color)
	if type(geom) == "table" then
		local x, y, z = pos:values()
		return AddGeomDataVertexValues(geom, x, y, z, color)
	end
	AddProcMeshVertex(geom, pos, color)
end
local AddGeomDataVertex = AddGeomDataVertex

function AddGeomDataTexCoords(geom, u, v)
	local tc = geom[4]
	assert(tc.name == "tc1")
	assert(not tc.repeat_values)
	table.append_tuple(tc.values, u, v)
end

function AddGeomDataNormalValues(geom, x, y, z)
	local tc = geom[2]
	assert(tc.name == "normal")
	assert(not tc.repeat_values)
	table.append_tuple(tc.values, x, y, z)
end

local TmpAnyRef = TypeInfo.AnyRef()
function GetGeomDataVertexPos(geom, vertInd)
	if type(geom) == "table" then
		local valInd = vertInd*3+1
		return table.unpack(geom[1].values, valInd, valInd+2)
	end
	geom:call("GetVertexAttrRef", vertInd, "pos", TmpAnyRef)
	TmpAnyRef:copy_to_value(TmpVec3f)
	return TmpVec3f:values()
	--return TmpAnyRef:get("x"), TmpAnyRef:get("y"), TmpAnyRef:get("z")
end

function GetCircleVerticesGeomData(axis, radius, color, center, data, hseg, cyclic)
	data = data or GetDefaultGeomData()
	radius = radius or 1
	axis = axis or vec_axis_z
	color = color or RGB(254, 127, 156)
	center = center or vec_zero
	hseg = hseg or 32
	local v = axis:orthogonal():set_normalized():set_mul(radius)
	local rot = quatf()
	local hscale = 2 * const.pi / hseg
	local pos = vec3f()
	for i = 0,hseg-1 do
		rot:set_angle_axis(i * hscale, axis)
		AddGeomDataVertex(data, pos:set_rotated(rot, v):set_add(center), color)
	end
	if cyclic then
		rot:set_angle_axis(0, axis)
		AddGeomDataVertex(data, pos:set_rotated(rot, v):set_add(center), color)
	end
	return data
end

local nextSideIndex = {1, 3, 0, 2}
function GetObbGeomData(obb, color, center, data, linelist)
	data = data or GetDefaultGeomData()
	color = color or white
	center = center or obb:center()
	local firstInd = GetGeomDataNumVertices(data)
	for i = 0,7 do
		AddGeomDataVertex(data, obb:corner(i) - center, color)
	end
	if linelist then
		for i = 0,3 do
			local ind = i + firstInd
			local nextInd = nextSideIndex[i+1] + firstInd
			AppendGeomDataIndices(data, ind, nextInd, nextInd, nextInd+4, nextInd+4, ind+4)
		end
	else
		for i = 0,3 do
			local ind = i + firstInd
			local nextInd = nextSideIndex[i+1] + firstInd
			AppendGeomDataIndices(data, ind, nextInd, ind+4, nextInd, nextInd+4, ind+4)
		end
		AppendGeomDataIndices(data, 0, 2, 1, 1, 2, 3)
		AppendGeomDataIndices(data, 6, 4, 5, 6, 5, 7)
	end
	return data
end

function AddLineStripIndices(data, startInd, endInd, cyclic)
	startInd = startInd or 0
	endInd = endInd or GetGeomDataNumVertices(data)
	for i=startInd,endInd-1 do
		AppendGeomDataIndices(data, i)
	end
	if cyclic and startInd < endInd-1 then
		AppendGeomDataIndices(data, startInd)
	end
	return data
end

function AddLineListIndices(data, startInd, endInd, cyclic)
	startInd = startInd or 0
	endInd = endInd or GetGeomDataNumVertices(data)
	for i=startInd+1,endInd-1 do
		AppendGeomDataIndices(data, i-1, i)
	end
	if cyclic and startInd < endInd-1 then
		AppendGeomDataIndices(data, endInd-1, startInd)
	end
	return data
end

function AddFanTriListIndices(data, centerInd, startInd, endInd, cyclic)
	startInd = startInd or 0
	endInd = endInd or GetGeomDataNumVertices(data)
	local indices = data.indices
	for i=startInd+1,endInd-1 do
		AppendGeomDataIndices(data, centerInd, i-1, i)
	end
	if cyclic and startInd < endInd-1 then
		AppendGeomDataIndices(data, centerInd, endInd-1, startInd)
	end
	return data
end	

function GetTriGeomData(v0, v1, v2, color, geom)
	geom = geom or GetDefaultGeomData()
	color = color or white
	local firstInd = GetGeomDataNumVertices(geom)
	AddGeomDataVertex(geom, v0, color)
	AddGeomDataVertex(geom, v1, color)
	AddGeomDataVertex(geom, v2, color)
	AppendGeomDataIndices(geom, firstInd, firstInd+1, firstInd+2)
	return geom
end

function GetQuadGeomData(v0, v1, v2, v3, color, geom)
	geom = geom or GetDefaultGeomData()
	color = color or white
	local firstInd = GetGeomDataNumVertices(geom)
	AddGeomDataVertex(geom, v0, color)
	AddGeomDataVertex(geom, v1, color)
	AddGeomDataVertex(geom, v2, color)
	AddGeomDataVertex(geom, v3, color)
	AppendGeomDataIndices(geom, 
		firstInd, firstInd+1, firstInd+2,
		firstInd+1, firstInd+2, firstInd+3)
	return geom
end

function GetCircleGeomData(radius, color, center, strip, data)
	local firstInd = data and GetGeomDataNumVertices(data)
	data = GetCircleVerticesGeomData(nil, radius, color, center, data)
	if strip then
		AddLineStripIndices(data, firstInd, nil, true)
	else
		AddLineListIndices(data, firstInd, nil, true)
	end
	return data
end

function GetDiscGeomData(axis, radius, center, color, data)
	local firstInd = data and GetGeomDataNumVertices(data) or 0
	data = GetCircleVerticesGeomData(axis, radius, color, center, data)
	return AddFanTriListIndices(data, firstInd, firstInd+1)
end

function GetConeGeomData(center, displacement, radius1, radius2, axis, angle, color, offset, data)
	data = data or GetDefaultGeomData()
	
	local HSeg = 10
	center = center or vec_zero
	displacement = displacement or vec3f(0, 0, 0.3)
	axis = axis or vec_axis_z
	angle = angle or 0
	offset = offset or vec_zero
	color = color or RGB(254, 127, 156)
	local rad = vec_axis_x
	local rot = quatf()
	local axisRot = quatf(angle, axis)
	local hscale = 2 * const.pi / HSeg
	local lastPt, lastUpperPt = vec3f(), vec3f()
	local pt, upperPt, rotated = vec3f(), vec3f(), vec3f()
	for i = 0, HSeg do
		rot:set_angle_axis(i * hscale, vec_axis_z)
		rotated:set_rotated(rot, rad)
		pt:set_mul(rotated, radius1):set_add(center)
		upperPt:set_mul(rotated, radius2):set_add(center):set_add(displacement)
		pt:set_rotated(axisRot):set_add(offset)
		upperPt:set_rotated(axisRot):set_add(offset)

		if i ~= 0 then
			local firstInd = GetGeomDataNumVertices(data)
			AddGeomDataVertex(data, pt, color)
			AddGeomDataVertex(data, lastPt, color)
			AddGeomDataVertex(data, upperPt, color)
			AppendGeomDataIndices(data, firstInd, firstInd+1, firstInd+2)
			if radius2 ~= 0 then
				AddGeomDataVertex(data, lastUpperPt, color)
				AppendGeomDataIndices(data, firstInd+2, firstInd+3, firstInd+1)
			end
		end
		lastPt:set(pt)
		lastUpperPt:set(upperPt)
	end
	
	return data
end

function GetTorusGeomData(radius1, radius2, axis, color, normal, data)
	data = data or GetDefaultGeomData()
	
	local HSeg = 32
	local VSeg = 10
	local rad1 = axis:orthogonal():set_normalized():set_mul(radius1)
	local hscale = 2 * const.pi / HSeg
	local vscale = 2 * const.pi / VSeg
	local localCenter1, localCenter2 = vec3f(), vec3f()
	local lastUpperPt, lastPt = vec3f(), vec3f()
	local rot = quatf()
	local pt, rad2, localAxis, upperPt = vec3f(), vec3f(), vec3f(), vec3f()
	for i = 1, HSeg do
		localCenter1:set_rotated(rot:set_angle_axis(i * hscale, axis), rad1)
		localCenter2:set_rotated(rot:set_angle_axis((i-1) * hscale, axis), rad1)
		if not normal or normal:dot((localCenter1 + localCenter2) / 2) <= 0 then
			for j = 0, VSeg do
				rad2:set_mul(localCenter1, radius2 / radius1)
				localAxis:set_cross(rad2, axis):set_normalized()
				pt:set_rotated(rot:set_angle_axis(j * vscale, localAxis), rad2)
				pt:set_add(localCenter1)
				rad2:set_mul(localCenter2, radius2 / radius1)
				localAxis:set_cross(rad2, axis):set_normalized()
				upperPt:set_rotated(rot:set_angle_axis(j * vscale, localAxis), rad2)
				upperPt:set_add(localCenter2)
				if j ~= 0 then
					local firstInd = GetGeomDataNumVertices(data)
					AddGeomDataVertex(data, pt, color)
					AddGeomDataVertex(data, lastPt, color)
					AddGeomDataVertex(data, upperPt, color)
					AddGeomDataVertex(data, lastUpperPt, color)
					AppendGeomDataIndices(data, firstInd, firstInd+1, firstInd+2, firstInd+2, firstInd+3, firstInd+1)
				end
				lastPt:set(pt)
				lastUpperPt:set(upperPt)
			end
		end
	end
	
	return data
end

function GetArrowGeomData(v, color, geom)
	geom = geom or GetDefaultGeomData()
	color = color or white
	local firstInd = GetGeomDataNumVertices(geom)
	AddGeomDataVertex(geom, vec_zero, color)
	AddGeomDataVertex(geom, v, color)
	AppendGeomDataIndices(geom, firstInd, firstInd + 1)

	local tipBase = v * 0.95
	local radius = v:length() * 0.05 * 0.25
	local segments = 4
	GetCircleVerticesGeomData(v:normalize(), radius, color, tipBase, geom, segments)
	for i = 1, segments/2 do
		AppendGeomDataIndices(geom, firstInd + 1 + i, firstInd + 1 + i + segments/2, firstInd + 1)
	end
	return geom
end

function GetTileGeomData(map, x, y, z, tileSize, color, origin, indices_kind, offset_z, get_height, geom)
	geom = geom or GetDefaultGeomData()
	offset_z = offset_z or 0
	z = z or InvalidZ
	local d = tileSize / 2
	local x1, y1, z1 = x - d, y - d
	local x2, y2, z2 = x - d, y + d
	local x3, y3, z3 = x + d, y + d
	local x4, y4, z4 = x + d, y - d
	get_height = get_height or GetHeight
	if z ~= InvalidZ and z ~= get_height(map, x, y) then
		z = z + offset_z
		z1, z2, z3, z4 = z, z, z, z
	else
		z1 = get_height(map, x1, y1) + offset_z
		z2 = get_height(map, x2, y2) + offset_z
		z3 = get_height(map, x3, y3) + offset_z
		z4 = get_height(map, x4, y4) + offset_z
	end
	local firstInd = GetGeomDataNumVertices(geom)
	origin = vec3f(origin)
	AddGeomDataVertex(geom, vec3f(x1 * inv_guim, y1 * inv_guim, z1 * inv_guim) - origin, color)
	AddGeomDataVertex(geom, vec3f(x2 * inv_guim, y2 * inv_guim, z2 * inv_guim) - origin, color)
	AddGeomDataVertex(geom, vec3f(x3 * inv_guim, y3 * inv_guim, z3 * inv_guim) - origin, color)
	AddGeomDataVertex(geom, vec3f(x4 * inv_guim, y4 * inv_guim, z4 * inv_guim) - origin, color)

	if indices_kind == "line_strip" then
		AddLineStripIndices(geom, firstInd, nil, true)
	elseif indices_kind == "line_list" then
		AddLineListIndices(geom, firstInd, nil, true)
	elseif indices_kind == "tri_list" then
		AddFanTriListIndices(geom, firstInd, firstInd+1)
	else
		assert(false)
end

	return geom
end

function PlaceTileProc(map, kind, pos, tileSize, color)
	map = map or CurrentMap
	pos = pos or GetTerrainCursor()
	tileSize = tileSize or guim
	color = color or white
	local x, y, z = pos:xyz()
	local geom = GetTileGeomData(CurrentMap, x, y, z, tileSize, color, pos, kind)
	local shader = kind == "line_list" and "mesh_linelist" or (kind == "line_strip" and "default_polyline" or "default_mesh")
	local mesh = ProcRenderable:new({
		Material = ProcMaterial:new(nil, shader, "depth_test"),
		Mesh = ProcMesh:new(nil, geom)
	}, map, nil, pos)
	mesh:UpdateRenderData()
	return mesh
end

DefineClass.Vector = {
	__parents = {"ProcRenderable"},
}

function Vector:Init()
	self.Material = ProcMaterial:new(nil, "default_polyline")
end

function Vector:Set(a, b, col)
	local x0, y0, z0 = a:xyz()
	local x1, y1, z1 = b:xyz()
	if not z0 then
		z0 = GetWalkableZ(CurrentMap, x0, y0)
	end
	if not z1 then
		z1 = GetWalkableZ(CurrentMap, x1, y1)
	end
	self:SetXYZ(x0, y0, z0, x1, y1, z1, col)
end

function Vector:SetXYZ(x0, y0, z0, x1, y1, z1, col)
	local vec = vec3f((x1 - x0) * inv_guim, (y1 - y0) * inv_guim, (z1 - z0) * inv_guim)
	local geom = GetArrowGeomData(vec, col)
	self.Mesh = ProcMesh:new(nil, geom)
	self:UpdateRenderData()
	self:SetPos(x0, y0, z0)
end

function Vector:GetA()
	return self:GetPos() 
end

function ShowVector(map, vector, origin, color, time)
	map = Maps[map]
	local mesh = Vector:new(nil, map)
	mesh:Set(origin, origin + vector, color)
	if time then
		map:CreateGameTimeThread(function(mesh, time)
			Sleep(time)
			DoneObject(mesh)
		end, mesh, time)
	end
	return mesh
end

DefineClass.Segment = {
	__parents = {"ProcRenderable"},
}

function Segment:Init()
	self.Material = ProcMaterial:new(nil, "default_polyline")
end

function Segment:Set(a, b, col)
	local x0, y0, z0 = a:xyz()
	local x1, y1, z1 = b:xyz()
	if not z0 then
		z0 = GetWalkableZ(CurrentMap, x0, y0)
	end
	if not z1 then
		z1 = GetWalkableZ(CurrentMap, x1, y1)
	end
	self:SetXYZ(x0, y0, z0, x1, y1, z1, col)
end

function Segment:SetXYZ(x0, y0, z0, x1, y1, z1, col)
	local geom = GetDefaultGeomData(col or white)
	AddGeomDataVertex(geom, vec_zero)
	AddGeomDataVertex(geom, vec3f((x1 - x0) * inv_guim, (y1 - y0) * inv_guim, (z1 - z0) * inv_guim))
	self.Mesh = ProcMesh:new(nil, geom)
	self:UpdateRenderData()
	self:SetPos(x0, y0, z0)
end

-- After loading the code renderables from C, fix their string custom data in the Lua
function OnMsg.PersistLoad(_dummy_)
	AllMapsForEach(true, "ProcRenderable", function(obj) 
		obj:ReinitRenderData()
	end)
end

----

local function ForTerrainPoints(map, pt1, pt2, step, fn)
	step = step or guim
	local diff = pt2 - pt1
	local steps = Max(2, 1 + diff:Len2D() / step)
	local mapw, maph = terrain.GetMapSize(map)
	for i=1,steps do
		local pos = pt1 + MulDivRound(diff, i - 1, steps - 1)
		local x, y = pos:xy()
		x = Clamp(x, 0, mapw - height_tile)
		y = Clamp(y, 0, maph - height_tile)
		fn(x, y)
	end
end

function GetSplineVertices(spline, step, min_steps, max_steps, pts)
	step = step or guim
	min_steps = min_steps or 7
	max_steps = max_steps or 1024
	pts = pts or {}
	local len = BS3_GetSplineLength3D(spline)
	local steps = Clamp(len / step, min_steps, max_steps)
	local x, y, z
	local x0, y0, z0 = BS3_GetSplinePos(spline, 0)
	table.append_tuple(pts, x0, y0, z0)
	for i = 1,steps-1 do
		local x, y, z = BS3_GetSplinePos(spline, i, steps)
		table.append_tuple(pts, x, y, z)
	end
	local x1, y1, z1 = BS3_GetSplinePos(spline, steps, steps)
	table.append_tuple(pts, x1, y1, z1)
	return pts, point((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
end

function AverageCoord3D(pts)
	local x, y, z = 0, 0, 0
	for i = 1, #pts, 3 do
		x = x + pts[i]
		y = y + pts[i+1]
		z = z + pts[i+2]
	end
	local count = #pts > 0 and #pts / 3 or 1
	return x / count, y / count, z / count
end

function GetCoordListGeomData(pts, color, pos, geom)
	geom = geom or GetDefaultGeomData()
	color = color or white
	pos = pos or AverageCoord3D(pts)
	local pos_x, pos_y, pos_z = pos:xyz()
	for i = 1, #pts, 3 do
		local v = vec3f((pts[i] - pos_x) * inv_guim, (pts[i+1] - pos_y) * inv_guim, (pts[i+2] - pos_z) * inv_guim)
		AddGeomDataVertex(geom, v, color)
	end
	return geom, pos
end

function PlaceCoordListLine(map, pts, color, pos, depth_test)
	local geom
	geom, pos = GetCoordListGeomData(pts, color, pos)
	local line = ProcRenderable:new({
		Material = ProcMaterial:new(nil, "default_polyline", depth_test),
		Mesh = ProcMesh:new(nil, geom),
	}, map, nil, pos)
	line:UpdateRenderData()
end

function PlaceSplineProc(map, spline, color, depth_test, step, min_steps, max_steps)
	local pts, pos = GetSplineVertices(spline, step, min_steps, max_steps)
	return PlaceCoordListLine(map, pts, color, pos, depth_test)
end

function PlaceSplinesProc(map, splines, color, depth_test, start_idx, step, min_steps, max_steps)
	local count = #splines
	local pos = point30
	local pts
	for i = (start_idx or 1), count do
		local posi
		pts, posi = GetSplineVertices(splines[i], step, min_steps, max_steps, pts)
		pos = pos + posi
	end
	if count > 0 then
		pos = pos / count
	end
	return PlaceCoordListLine(map, pts, color, pos, depth_test)
end

function PlaceSplineTest()
	local pt1 = GetTerrainCursor()
	local pt2 = pt1 + point(guim, guim, 0)
	local pt3 = pt2 + point(guim, guim, 0)
	local dir1 = point(guim, 0, 0)
	local dir2 = point(0, guim, 0)
	local dir3 = point(guim, 0, 0)
	
	local spline1 = {BS3_CreateSmoothSpline3D(pt1, dir1, pt2, dir2)}
	local spline2 = {BS3_CreateSmoothSpline3D(pt2, dir2, pt3, dir3)}
	local map = CurrentMap
	ShowVector(map, dir1, pt1, purple)
	ShowVector(map, dir2, pt2, red)
	ShowVector(map, dir3, pt3, blue)
	return PlaceSplinesProc(map, {spline1, spline2})
end

function PlaceVector(map, pos, vec, color, depth_test)
	vec = vec or 10*guim
	vec = type(vec) == "number" and point(0, 0, vec) or vec
	return PlacePolyLineProc(map, {pos, pos + vec}, color, nil, depth_test)
end

function GetOrientationGeomData()
	local r = 0.25
	local data = {
		{name = "pos", format = const.fmt_float32_c3, values = {
			0, 0, 0,
			r, 0, 0,
			0, 0, 0,
			0, r, 0,
			0, 0, 0,
			0, 0, r,
		}},
		{name = "normal", format = const.fmt_float32_c3, repeat_values = true, values = {
			0, 0, 1,
		}},
		{name = "color", format = const.fmt_unorm8_c4, values = {
			255, 0, 0, 255,
			255, 0, 0, 255,
			0, 255, 0, 255,
			0, 255, 0, 255,
			0, 0, 255, 255,
			0, 0, 255, 255,
		}},
		{name = "tc1", format = const.fmt_uint16_c2, repeat_values = true, values = {
			0, 0, 
		}},
	}
	return data
end

function CreateOrientationProcMesh(map, pos)
	local mesh = MemoizedCall(ProcMesh.new, ProcMesh, nil, GetOrientationGeomData, "recreate")
	local material = MemoizedCall(ProcMaterial.new, ProcMaterial, nil, "mesh_linelist")
	local rend = ProcRenderable:new({
		Material = material,
		Mesh = mesh,
	}, map, nil, pos)
	rend:UpdateRenderData()
	return rend
end

function CreateSphereMesh(map, radius, color, depth_test)
	local sphere_mesh = ProcRenderable:new({
		Material = ProcMaterial:new(nil, "mesh_linelist", depth_test),
		Mesh = ProcMesh:new(nil, CreateSphereGeom(radius, color)),
	}, map)
	sphere_mesh:UpdateRenderData();
	return sphere_mesh
end

function PlaceSphere(map, center, radius, color, depth_test)
	local sphere = CreateSphereMesh(map, radius, color, depth_test)
	sphere:SetPos(center)
	return sphere
end

function ShowMesh(time, func, ...)
	local ok, meshes = procall(func, ...)
	if not ok or not meshes then
		return
	end
	return CreateRealTimeThread(function(meshes, time)
		Msg("ShowMesh")
		WaitMsg("ShowMesh", time)
		if IsValid(meshes) then
			DoneObject(meshes)
		else
			DoneObjects(meshes)
		end
	end, meshes, time)
end

function CreateCircleProcMesh(map, radius, color, center)
	local mesh = MemoizedCall(ProcMesh.new, ProcMesh, nil, GetCircleGeomData, "recreate", nil, radius, color, center, true)
	local material = MemoizedCall(ProcMaterial.new, ProcMaterial, nil, "default_polyline")
	local rend = ProcRenderable:new({
		Material = material,
		Mesh = mesh,
	}, map)
	rend:UpdateRenderData()
	return rend
end

function PlaceCircle(map, center, radius, color, depth_test)
	local circle = CreateCircleProcMesh(map, radius * inv_guim, color)
	if depth_test ~= nil then
		circle:SetDepthTest(depth_test)
	end
	circle:SetPos(center)
	return circle
end

function PlaceBox(map, obb, color, pos, angle, color, depth_test)
	local obb = CreateBoxProc(map, obb, color, nil, depth_test, point30)
	obb:SetPos(pos)
	obb:SetAngle(angle)
	return obb
end

function CreateObb(map, obb, color, mesh_obj, depth_test, pos)
	if not mesh_obj then
		mesh_obj =  ProcRenderable:new({
			Material = ProcMaterial:new(nil, "mesh_linelist"),
		}, map)
		mesh_obj.Material:SetDepthTest(depth_test and true or false)
	end
	local linelist = mesh_obj.Material:GetShaderName() == "mesh_linelist"
	local geom = GetObbGeomData(obb, color, pos, nil, linelist)
	mesh_obj.Mesh = ProcMesh:new(nil, geom)
	mesh_obj:UpdateRenderData()
	return mesh_obj
end

function CreateBoxProc(map, box, color, mesh_obj, depth_test, pos)
	local minz, maxz = box:minz(), box:maxz()
	if not minz or not maxz then
		local p1, p2, p3, p4 = box:ToPoints2D()
		local z = GetHeight(map, p1)
		for _, pt in ipairs{p2, p3, p4} do
			z = Max(z, GetHeight(map, pt))
		end
		minz, maxz = z, z
	else
		maxz = maxz - 1
		maxz = Max(maxz, minz)
	end
	local bx = box3f(vec3f(box:min():SetZ(minz)), vec3f(box:max():SetZ(maxz)))
	local obb = obb3f(bx)
	pos = pos and vec3f(pos) or obb:center()
	local mesh_obj = CreateObb(map, obb, color, mesh_obj, depth_test, pos)
	return mesh_obj, pos
end

function PlaceBoxProc(map, box, color, mesh_obj, depth_test, pos)
	local mesh_obj, pos = CreateBoxProc(map, box, color, mesh_obj, depth_test, pos)
	mesh_obj:SetPos(pos:point())
	return mesh_obj
end

function PlacePolyLineProc(map, poly, colors, mesh_obj, depth_test, pos, offsetz)
	colors = colors or white
	local clr = type(colors) ~= "table" and colors
	if not mesh_obj then
		mesh_obj =  ProcRenderable:new({
			Material = ProcMaterial:new(nil, "default_polyline"),
		}, map)
	end
	mesh_obj.Material:SetDepthTest(depth_test and true or false)
	offsetz = offsetz or 0
	local ResolveVisualPosXYZ = ResolveVisualPosXYZ
	local AddProcMeshVertex = AddProcMeshVertex
	local x0, y0, z0
	if pos then
		x0, y0, z0 = ResolveVisualPosXYZ(map, pos)
	else
		x0, y0, z0 = AveragePoint(poly, #poly, true)
		z0 = z0 or terrain.GetHeight(map, x0, y0)
	end
	local geom = CreateProcMeshGeomData()
	for i = 1, #poly do
		local xi, yi, zi = ResolveVisualPosXYZ(map, poly[i])
		zi = zi + offsetz
		AddProcMeshVertex(geom,
			(xi - x0) * inv_guim,
			(yi - y0) * inv_guim,
			(zi - z0) * inv_guim,
			clr or colors[i])
	end
	mesh_obj.Mesh = ProcMesh:new(nil, geom)
	mesh_obj:UpdateRenderData()
	mesh_obj:SetPos(x0, y0, z0)
	return mesh_obj
end

function PlaceArrowProc(map, length, width, tip_length, tip_width, color, mesh_obj)
	if not mesh_obj then
		mesh_obj = ProcRenderable:new({Material = ProcMaterial:new(nil, "default_polyline")}, map)
	end
	local geom = GetDefaultGeomData(color or white)
	local l = length * inv_guim / 2
	local r = width * inv_guim / 2
	local ltip = tip_length * inv_guim
	local rtip = tip_width * inv_guim / 2
	table.append_tuple(geom[1].values,
		-l, -r, 0.0,
		l - ltip, -r, 0.0,
		l - ltip, -rtip, 0.0,
		l, 0.0, 0.0,
		l - ltip, rtip, 0.0,
		l - ltip, r, 0.0,
		-l, r, 0.0,
		-l, -r, 0.0)
	if not mesh_obj.Mesh then
		mesh_obj.Mesh = ProcMesh:new()
	end
	mesh_obj.Mesh:SetGeomData(geom)
	mesh_obj:UpdateRenderData()
	return mesh_obj
end

function PlaceBoxWithArrow(map, box, r, color, pos, angle, mesh_obj)
	mesh_obj = mesh_obj or ProcRenderable:new({Material = ProcMaterial:new(nil, "default_polyline")}, map)
	color = color or white
	local geom = GetDefaultGeomData(color)
	local positions = geom[1].values
	local minx, miny, maxx, maxy = box:xyxy()
	minx = (minx - r) * inv_guim
	miny = (miny - r) * inv_guim
	maxx = (maxx + r) * inv_guim
	maxy = (maxy + r) * inv_guim

	-- arrow in front
	local arrow_top = 1.5
	table.append_tuple(positions,
		maxx, maxy, 0,
		minx, maxy, 0,
		minx, miny, 0,
		maxx, miny, 0,
		maxx, miny, 0,
		maxx + arrow_top, (miny + maxy) * 0.5, 0,
		maxx, maxy, 0
	)

	mesh_obj.Mesh = ProcMesh:new(nil, geom)
	mesh_obj:UpdateRenderData()
	if pos then
		mesh_obj:SetPos(pos)
	end
	if angle then
		mesh_obj:SetAngle(angle)
	end
	return mesh_obj
end

function TestBoxWithArrow(angle)
	local offs = point(5*guim, 5*guim, 0)
	local center = GetTerrainCursor()
	local box = box(-offs, offs)
	PlaceBoxWithArrow(CurrentMap, box, 500, nil, center + point(0, 0, guim), angle)
end

function PlaceTerrainProcPoly(map, poly, color, step, offset, mesh_obj, dont_close_poly, depth_test, pos)
	offset = offset or guim
	color = color or white
	if not mesh_obj then
		mesh_obj =  ProcRenderable:new({
			Material = ProcMaterial:new(nil, "default_polyline"),
		}, map)
		mesh_obj.Material:SetDepthTest(depth_test and true or false)
		mesh_obj.Material:SetUniform("MeshFlags", const.mfTerrainDistorted)
		mesh_obj:SetGameFlags(const.gofAlwaysRenderable)
	end

	local geom = GetDefaultGeomData(color)
	pos = pos or AveragePoint(poly)
	local pos_x, pos_y = pos:xy()
	for i = 1, dont_close_poly and #poly-1 or #poly do
		ForTerrainPoints(map, poly[i], poly[i + 1] or poly[1], step, function(x, y)
			AddGeomDataVertex(geom, vec3f((x - pos_x)*inv_guim, (y - pos_y)*inv_guim, offset*inv_guim))
		end)
	end
	mesh_obj.Mesh = ProcMesh:new(nil, geom)
	mesh_obj.Mesh:SetInfinteBounds()
	mesh_obj:UpdateRenderData()
	mesh_obj:SetPos(pos)
	return mesh_obj
end

function PlaceTerrainProcBox(map, box, color, step, offset, mesh_obj, depth_test)
	local poly = {box:ToPoints2D()}
	mesh_obj = PlaceTerrainProcPoly(map, poly, color, step, offset, mesh_obj, false, depth_test)
	return mesh_obj
end

function PlaceTerrainProcLine(map, pt1, pt2, color, step, offset, mesh_obj, depth_test, pos)
	local poly = {pt1, pt2}
	mesh_obj = PlaceTerrainProcPoly(map, poly, color, step, offset, mesh_obj, true, depth_test)
	return mesh_obj
end

function PlaceTerrainProcCircle(map, center, radius, color, step, offset, max_steps)
	local steps = Min(Max(12, (44 * radius) / (7 * (step or guim))), max_steps or 360)
	local last_pt
	local mapw, maph = terrain.GetMapSize(map)
	local poly = {}
	for i = 0,steps do
		local x, y = RotateRadius(radius, MulDivRound(360*60, i, steps), center, true)
		x = Clamp(x, 0, mapw - height_tile)
		y = Clamp(y, 0, maph - height_tile)
		poly[#poly+1] = point(x, y, 0);
	end
	return PlaceTerrainProcPoly(map, poly, color, step, offset)
end

function CreateObjSurfaceMesh(obj, surface_flag, color1, color2)
	if not IsValidPos(obj) then
		return
	end
	local geom = GetDefaultGeomData()
	local pos = obj:GetPos()
	pos = pos:z() and pos or pos:SetTerrainZ(obj)
	ForEachSurface(obj, surface_flag, function(pt1, pt2, pt3)
		local color
		if color1 and color2 then
			local rand = xxhash(pt1, pt2, pt3) % 1024
			color = InterpolateRGB(color1, color2, rand, 1024)
		else
			color = color1 or white
		end
		AddGeomDataVertex(geom, vec3f(pt1 - pos), color)
		AddGeomDataVertex(geom, vec3f(pt2 - pos), color)
		AddGeomDataVertex(geom, vec3f(pt3 - pos), color)
	end)
	local mesh = ProcRenderable:new({
		Material = MemoizedCall(ProcMaterial.new, ProcMaterial, nil, "default_mesh", true),
		Mesh = ProcMesh:new(nil, geom)
	}, obj, nil, pos)
	mesh:UpdateRenderData()
	return mesh
end

DefineClass.FlatTextMesh = {
	__parents = { "ProcRenderable" },
	properties = {
		{id = "font_id", editor = "number", read_only = true, default = 0, category = "Rasterize" },
		{id = "text_style_id", editor = "preset_id", preset_class = "TextStyle", editor_preview = true, default = false, category = "Rasterize" },
		{id = "text_scale", editor = "number", default = 1000, category = "Rasterize" },
		{id = "text", editor = "text", default = "", category = "Rasterize" },
		{id = "padding", editor = "number", default = 0, category = "Rasterize", help = "How much pixels to leave around the text(for effects)"},

		{id = "width", editor = "number", default = 0, category = "Present", help = "In meters. Leave 0 to calculate automatically"},
		{id = "height", editor = "number", default = 0, category = "Present", help = "In meters. Leave 0 to calculate automatically"},
		{id = "text_color", editor = "color", default = white, category = "Present"},
		{id = "effect_type", editor = "choice", items = {"none", "glow"}, default = "glow", category = "Present" },
		{id = "effect_color", editor = "color", default = white, category = "Present"},
		{id = "effect_size", editor = "number", default = 0, help = "In pixels from the rasterized image.", category = "Present" },
		{id = "effect_period", editor = "number", default = 0, help = "1 pulse per each period seconds. ", category = "Present"},
	}
}

function FlatTextMesh:Init()
	self.Material = ProcMaterial:new(nil, "default_ui", true)
	self:ReinitRenderData()
end

function FlatTextMesh:FetchEffectsFromTextStyle()
	local text_style = TextStyles[self.text_style_id]
	if not text_style then return end
	self.text_color = text_style.TextColor
	self.effect_type = text_style.ShadowType == "glow" and "glow" or "none"
	self.effect_color = text_style.ShadowColor
	self.effect_size = text_style.ShadowSize
	self.textstyle_id = self.text_style_id
end

function FlatTextMesh:SetColorFromTextStyle(text_style_id)
	self.text_style_id = text_style_id
	self.textstyle_id = text_style_id
	self:FetchEffectsFromTextStyle()
	self:ReinitRenderData()
end

function FlatTextMesh:CalculateSizes(max_width, max_height, default_scale)
	local width_pixels, height_pixels = UIL.MeasureText(self.text, self.font_id)
	local scale = 0
	if max_width == 0 and max_height == 0 then
		scale = default_scale or 10000
	elseif max_width == 0 then
		max_width = 1000000
	elseif max_height == 0 then
		max_height = 1000000
	end

	if scale == 0 then
		local scale1 = MulDivRound(max_width, 1000, width_pixels)
		local scale2 = MulDivRound(max_height, 1000, height_pixels)
		scale = Min(scale1, scale2)
	end

	self.width = MulDivRound(width_pixels, scale, 1000)
	self.height = MulDivRound(height_pixels, scale, 1000)
end

function FlatTextMesh:ReinitRenderData()
	local text_style = TextStyles[self.text_style_id]
	if not text_style then return end
	local font_id = text_style:GetFontIdHeightBaseline(self.text_scale)
	self.font_id = font_id

	local effect_type = self.effect_type
	local use_sdf = false
	local padding = 0
	if effect_type == "glow" then
		use_sdf = true
		padding = 16
	end

	local width_pixels, height_pixels = UIL.MeasureText(self.text, font_id)
	local width = self.width
	local height = self.height
	if width == 0 and height == 0 then
		local default_scale = 10000
		width = MulDivRound(width_pixels, default_scale, 1000)
		height = MulDivRound(height_pixels, default_scale, 1000)
	end
	if width == 0 then
		width = MulDivRound(width_pixels, height, height_pixels)
	end
	if height == 0 then
		height = MulDivRound(height_pixels, width, width_pixels)
	end
	
	--add for padding
	width = width + MulDivRound(width, padding * 2 * 1000, width_pixels * 1000)
	height = height + MulDivRound(height, padding * 2 * 1000, height_pixels * 1000)

	local texture = GetRasterizedText(self.text, font_id, padding, use_sdf)

	local geom = CreateFlatGeomData(width, height, self.text_color)
	self.Mesh = ProcMesh:new(nil, geom)

	self.Material:SetUniform("Uniforms0", vec4f(use_sdf and 1 or 0, 0, self.effect_size, self.effect_period))
	local r, g, b = GetRGB(self.effect_color)
	self.Material:SetUniform("Uniforms1", vec4f(r / 255.0, g / 255.0, b / 255.0, 0))

	WaitResourceObject(texture)
	if not self.Material then
		return
	end
	self.Material:SetUniform("Texture0", texture)

	self:UpdateRenderData()
end

function CreateFlatTextMesh(map, text, textStyle, width, height, position, axis, angle )
	local flat_text = FlatTextMesh:new({
			text_style_id = textStyle,
			text = text,
			height = height,
		}, map)
	flat_text:SetGameFlags(const.gofRealTimeAnim)
	flat_text = UpdateFlatTextMesh(map, flat_text, text, textStyle, width, height, position, axis, angle )
	return flat_text
end

function UpdateFlatTextMesh(map, flat_text, text, textStyle, width, height, position, axis, angle )
	if not flat_text then
		flat_text = CreateFlatTextMesh(map, text, textStyle, width, height, position, axis, angle)
		return flat_text
	end
	if text then
		flat_text.text = text
	end
	if textStyle then
		flat_text.text_style_id = textStyle
		flat_text:FetchEffectsFromTextStyle()
	end
	if width then
		flat_text:CalculateSizes(width, height, 2500)
	end
	flat_text:ReinitRenderData()
	if position then
		flat_text:SetPos(position)
	end
	if axis and angle then
		flat_text:SetOrientation(axis, angle)
	elseif axis then
		flat_text:SetAxis(axis)
	elseif angle then	
		flat_text:SetAngle(angle)
	end
	
	return flat_text
end

function TestUIRenderables()
	local pt = GetTerrainCursor() + point(0, 0, 100)
	for i = 0, 4 do
		local height = 700
		local space = 5000

		local text = FlatTextMesh:new({
			text_style_id = "ProcMeshDefault",
			text_scale = 500 + 400 * i,
			text = "Hello world",
			height = height,
		}, CurrentMap)
		text:SetPos(pt + point(i * space, 0, 0))

		text = FlatTextMesh:new({
			text_style_id = "ProcMeshDefaultFX",
			text_scale = 500 + 400 * i,
			text = "Hello world",
			height = height,
			effect_type = "glow",
			effect_size = 8,
			effect_period = 200,
			effect_color = red,
		}, CurrentMap)
		text:SetPos(pt + point(i * space, 3000, 0))
		text:SetGameFlags(const.gofRealTimeAnim)

		local img = "UI/Icons/Buildings/granary.dds"

		local style = TextStyles.ProcMeshDefault
		local fontId, height, base_height = style:GetFontIdHeightBaseline(text.text_scale)
		local textTexture = GetRasterizedText("Hello Proc", fontId, 0, false)
		WaitResourceObject(textTexture)
		local mesh = FlatProcRenderable(CurrentMap, textTexture, 2000, 2000)
		mesh:SetPos(pt + point(i * space, 6000, 0))

		mesh = FlatProcRenderable(CurrentMap, img, 2000, 2000)
		mesh:SetPos(pt + point(i * space, 9000, 0))
	end
end

function DebugShowProcRenderables()
	local meshes = CurrentMap:MapGet("map", "ProcRenderable")
	OpenGedGameObjectEditor(meshes, true)
end

function CreateProcMesh(baseId, type)
	return CreateMesh(baseId and "#" .. baseId or "#ProcMesh", type ~= "permanent")
end

function CreateFlatGeomData(width, height, color)
	color = color or white
	local half_size_x = (width or 1000) * 0.5 * inv_guim
	local half_size_y = (height or 1000) * 0.5 * inv_guim
	local data = {
		{name = "pos", format = const.fmt_float32_c3, values = {
			-half_size_x, -half_size_y, 0,
			half_size_x, -half_size_y, 0,
			-half_size_x, half_size_y, 0,
			half_size_x, half_size_y, 0,
		}},
		{name = "normal", format = const.fmt_float32_c3, repeat_values = true, values = {
			0, 0, 1,
		}},
		{name = "color", format = const.fmt_unorm8_c4, repeat_values = true, values = {
			GetRGBA(color),
		}},
		{name = "tc1", format = const.fmt_uint16_c2, values = {
			0, 0, 
			1, 0,
			0, 1,
			1, 1,
		}},
		indices = {0, 1, 2, 1, 3, 2},
	}
	return data
end

function CreateFlatMesh(width, height)
	local data = CreateFlatGeomData(width, height)
	local geom = CreateGeomData(data)

	local meshRes = CreateProcMesh("FlatMesh")
	MeshSetGeomData(meshRes, geom, false)

	return meshRes
end

function FlatProcMesh(map, textureResource, width, height, depthTest)
	local meshRes = CreateFlatMesh(width, height)

	local procMat = TypeInfo.CreateValue("RCPtr<ProcMaterial>", true)
	ProcMaterialSetShader(procMat, ProceduralMeshShaders.default_ui.ref_id, depthTest or false)
	ProcMaterialSetUniform(procMat, "Uniforms0", vec4f(0, 0, 0, 0))
	ProcMaterialSetUniform(procMat, "Uniforms1", vec4f(1, 1, 1, 0))

	if type(textureResource) == "string" then
		textureResource = ResourceManager.GetResource(ResourceManager.GetResourceID(textureResource))
	end
	ProcMaterialSetUniform(procMat, "Texture0", textureResource)

	local procRenderData = TypeInfo.CreateValue("RCPtr<ProcRenderData>", true)
	procRenderData:set("mesh", meshRes)
	procRenderData:set("material", procMat)

	local meshObj = PlaceObject("ProcRenderable", nil, map)
	ProcRenderingSetRenderData(meshObj, procRenderData)

	return meshObj
end

function FlatProcRenderable(map, textureResource, width, height, depthTest)
	if type(textureResource) == "string" then
		textureResource = ResourceManager.GetResource(ResourceManager.GetResourceID(textureResource))
	end

	local mesh = ProcMesh:new(nil, CreateFlatGeomData(width, height))

	local material = ProcMaterial:new(nil, "default_ui")
	material:SetUniform("Uniforms0", vec4f(0, 0, 0, 0))
	material:SetUniform("Uniforms1", vec4f(1, 1, 1, 0))
	material:SetUniform("Texture0", textureResource)

	local rend = ProcRenderable:new({
		Material = material,
		Mesh = mesh,
	}, map)
	rend:UpdateRenderData()

	return rend
end

if FirstLoad then
	local val = TypeInfo.CreateValue("int32")
	TAnyValMeta = getmetatable(val)
	TAnyRefMeta = getmetatable(val:get_ref())
end

function GetProcShaderId(shaderIndex)
	for id,shader in pairs(ProceduralMeshShaders) do
		if shader.ref_id == shaderIndex then
			return id
		end
	end
end

local TestTextText = "Hello Texxxt!1\nThe quick brown fox\nsleeps tight."

function TestProcText(txt)
	local pt = GetTerrainCursor() + point(0, 0, 100)
	local mesh = ProcText:new({ Text = txt or TestTextText }, CurrentMap, nil, pt)
	return mesh
end


if FirstLoad then
	TextQuadMesh = false
	OnMsg.Autorun = function()
		local quadData = { indices = {
			0, 2, 1, 3, 1, 2, -- Shadows rect
			4, 6, 5, 7, 5, 6  -- Main rect
		}, }
		TextQuadMesh = ProcMesh:new(nil, quadData, "permanent", "TextQuad")
		local meshRef = TextQuadMesh.procMesh:AsAnyRef()
		local sphere = sphere3f(vec_zero, 1)
		meshRef:set("sphere", sphere)
		meshRef:set("box", sphere:box())
	end
end

function OnMsg.PersistGatherPermanents(permanents, direction)
	permanents["GetOrientationGeomData.func"] = GetOrientationGeomData
end

if FirstLoad then
	MemoizedFuncs = {}
end	

function MemoizedCall(func, ...)
	local memoizedParams = MemoizedFuncs[func]
	if not memoizedParams then
		memoizedParams = setmetatable({}, weak_values_meta)
		MemoizedFuncs[func] = memoizedParams
	end
	local params = TupleToLuaCode(...)
	local memoizedResult = memoizedParams[params]
	if memoizedResult == nil then
		memoizedResult = func(...)
		assert(memoizedResult ~= nil)
		memoizedParams[params] = memoizedResult
	end
	return memoizedResult
end

function GetRasterizedText(text, font_id, padding, sdf, fmt)
	return MemoizedCall(RasterizeText, text, font_id, padding, sdf, fmt or const.fmt_srgb_bc7)
end

DefineClass.ProcMaterial = {
	__parents = { "InitDone", },
	
	properties = {
		{ id = "DepthTest", editor = "bool", default = false, read_only = function(s) return not s.shader or s.shader.depth_test ~= "runtime" end, },
		{ id = "ShaderName", editor = "choice", default = "default_mesh", items = function() return table.keys2(ProceduralMeshShaders, "sorted") end},
	},
	
	procMat = false,
}

function ProcMaterial:Init(shader, depthTest)
	if self.procMat then
		return
	end
	self.procMat = TypeInfo.CreateValue("RCPtr<ProcMaterial>", true)
	self:SetShaderName(shader or "default_ui", depthTest and true or false)
end

function ProcMaterial:Done()
	self.procMat:clear()
end

function ProcMaterial:GetProperties()
	local shaderName = self:GetShaderName()
	local meshShader = ProceduralMeshShaders[shaderName]
	if not meshShader then
		return self.properties
	end
	if not meshShader.uniform_properties then
		meshShader.uniform_properties = table.imerge(self.properties, GetPropertiesForTypeInfo(ProcMaterialGetUniformType(self.procMat)))
	end
	return meshShader.uniform_properties
end

function ProcMaterial:GetProperty(id)
	local meta = table.find_value(self.properties, "id", id)
	if meta then
		return PropertyObject.GetProperty(self, id)
	end
	local val = ProcMaterialGetUniform(self.procMat, id)
	return val
end

function ProcMaterial:SetProcMat(procMat)
	self.procMat = procMat
end

function ProcMaterial:GetUniform(...)
	return ProcMaterialGetUniform(self.procMat, ...)
end

function ProcMaterial:SetUniform(...)
	local arg = {...}
	if type(arg[#arg]) == "string" then
		arg[#arg] = ResourceManager.GetResource(ResourceManager.GetResourceID(arg[#arg]))
	end
	ProcMaterialSetUniform(self.procMat, table.unpack(arg))
end

function ProcMaterial:GetDepthTest()
	local procMat = self.procMat
	if not procMat then
		return false
	end
	local shaderIndex, depthTest = ProcMaterialGetShader(procMat)
	return depthTest
end

function ProcMaterial:GetShaderName()
	local procMat = self.procMat
	if not procMat then
		return ""
	end
	local shaderIndex, depthTest = ProcMaterialGetShader(procMat)
	return GetProcShaderId(shaderIndex)
end

function ProcMaterial:SetDepthTest(depthTest)
	local shaderIndex, prevDepthTest = ProcMaterialGetShader(self.procMat)
	if depthTest ~= prevDepthTest then
		ProcMaterialSetShader(self.procMat, shaderIndex, depthTest)
	end
end

function ProcMaterial:SetShaderName(shaderId, depthTest)
	if depthTest == nil then
		depthTest = self:GetDepthTest()
	end
	ProcMaterialSetShader(self.procMat, ProceduralMeshShaders[shaderId].ref_id, depthTest)
end

function ProcMaterial:Clone()
	local shaderName = self:GetShaderName()
	local depthTest = self:GetDepthTest()
	local clone = ProcMaterial:new(nil, shaderName, depthTest)
	local uniformNames = ProcMaterialGetUniformNames(self.procMat)
	for _, name in ipairs(uniformNames) do
		clone:SetUniform(name, self:GetUniform(name))
	end
	return clone
end

DefineClass.ProcMesh = 
{
	__parents = { "InitDone", },
	properties = {

	},
	procMesh = false,
}

function ProcMesh:Init(geom, meshType, id, ...)
	self.procMesh = self.procMesh or CreateProcMesh(id, meshType)
	if meshType == "saveable" then
		self.procMesh:SetPersistTemporaryObject(true)
	end
	if meshType == "recreate" then
		assert(type(geom) == "function")
		self.createFunc = geom
		self.createParams = {...}
		geom = geom(...)
	end
	if geom then
		self:SetGeomData(geom, meshType == "saveable" or meshType == "keep_on_cpu")
	end
end

function ProcMesh:Done()
	self.procMesh:ReleaseRef()
end

function ProcMesh:Recreate()
	if self.createFunc then
		local geom = self.createFunc(table.unpack(self.createParams))
		self.procMesh = self.procMesh:HasObject() and self.procMesh or CreateProcMesh()
		self:SetGeomData(geom)
	end
end	

function ProcMesh:SetGeomData(data, keepCpuData)
	if type(data) == "table" then
		data = CreateGeomData(data)
	end
	data = data or TypeInfo.CreateValue("GeomData")
	MeshSetGeomData(self.procMesh, data, false, not keepCpuData)
end

function ProcMesh:SetInfinteBounds()
	local mesh = self.procMesh:AsAnyRef()
	mesh:set("sphere", "radius", 1.0 / 0.0)
end

DefineClass.ProcRenderable = 
{
	__parents = { "Object", "ComponentAttach", "ComponentProcRendering", "NoRecursiveVisualsObject" },
	entity = "",
	flags = {
		cfProcRenderable = true,
		efWalkable = false, efCollision = false, efApplyToGrids = false, efSelectable = false, efShadow = false, efSunShadow = false
	},
	
	properties = {
		{ id = "Material", editor = "nested_obj", base_class = "ProcMaterial", default = false, },
		{ id = "Mesh", editor = "nested_obj", base_class = "ProcMesh", default = false, },
	},
}

function ProcRenderable:Done()
	self.Material = nil
	self.Mesh = nil
end

function WaitResourceObject(resource)
	while true do
		if resource:HasObject() then
			return true
		end
		if not CanYield() then
			return
		end
		WaitNextFrame()
	end
end

function ProcRenderable:GetDepthTest()
	local mat = self.Material
	return mat and mat:GetDepthTest() or false
end

function ProcRenderable:SetDepthTest(test)
	self.Material:SetDepthTest(test)
	if self.Mesh then
		self:UpdateRenderData()
	end
end

function ProcRenderable:IsMeshMaterialUsed()
	local renderData = ProcRenderingGetRenderData(self)
	if not renderData:ref_valid(true) then
		return false, false
	end
	local mesh = renderData:get("mesh")
	local mat = renderData:get("material", false)
	local meshUsed = self.Mesh and mesh == self.Mesh.procMesh
	local matUsed = self.Material and mat:eq(self.Material.procMat)
	return meshUsed, matUsed
end

function ProcRenderable:CloneMaterialIfUsed()
	local meshUsed, matUsed = self:IsMeshMaterialUsed()
	if matUsed then
		self.Material = self.Material:Clone()
	end
end

function ProcRenderable:ReinitRenderData()
	if not self.Mesh then return end
	if IsKindOf(self.Mesh, "ProcMesh") then
		self.Mesh:Recreate()
	end
	self:UpdateRenderData()
end

function ProcRenderable:UpdateRenderData()
	if not self.Mesh or not self.Material then return end
	local renderData = ProcRenderingGetRenderData(self)
	if not (renderData and renderData:ref_valid(true) and renderData:get("mesh") == self.procMesh and renderData:get("material") == self.Material.procMaterial) then
		renderData = TypeInfo.CreateValue("RCPtr<ProcRenderData>", true)
		if type(self.Mesh) == "userdata" then
			renderData:set("mesh", self.Mesh)
		else
			renderData:set("mesh", self.Mesh.procMesh)
		end
		renderData:set("material", self.Material.procMat)
	end
	ProcRenderingSetRenderData(self, renderData)
end

DefineClass.ProcText = 
{
	__parents = { "ProcRenderable", },
	--flags = { gofAlwaysRenderable = true, },
	properties = {
		{id = "Text", editor = "text", default = "Text", category = "Rasterize" },
		{id = "TextStyleId", editor = "preset_id", preset_class = "TextStyle", editor_preview = true, default = "EditorText", category = "Rasterize" },
		{id = "TextScale", editor = "number", default = false, category = "Rasterize" },
		{id = "Padding", editor = "number", default = 0, category = "Rasterize", help = "How much pixels to leave around the text(for effects)"},		
	},
	hide_in_editor = true,
}

function ProcText:Init()
	self.TextScale = self.TextScale or terminal.desktop.scale:y()

	self.Material = ProcMaterial:new(nil, "default_text", false)
	self.Mesh = TextQuadMesh

	self:UpdateTextStyle()
	self:UpdateRenderData()
end

function ProcText:SetText(txt, wait)
	if txt == self.Text then
		return
	end
	self.Text = txt
	if self:UpdateTextTexture(nil, wait) then
		self:UpdateRenderData()
	end
end

function ProcText:SetTextStyleId(styleId, wait)
	self.TextStyleId = styleId
	self:UpdateTextStyle(nil, wait)
	self:UpdateRenderData()
end

function ProcText:GetColorElem(idx)
	return RGBA(vec4i(self.Material:GetUniform("Colors", idx) * 255):values())
end

function ProcText:SetColorElem(idx, clr)
	self:CloneMaterialIfUsed()
	self.Material:SetUniform("Colors", idx, vec4f(GetRGBA(clr)) / 255.0)
end

function ProcText:GetTextColor()
	return self:GetColorElem(2)
end

function ProcText:SetTextColor(clr)
	self:SetColorElem(2, clr)
	self:UpdateRenderData()
end

function ProcText:GetShadowColor()
	return self:GetColorElem(1)
end

function ProcText:SetShadowColor(clr)
	self:SetColorElem(1, clr)
	self:UpdateRenderData()
end

function ProcText:UpdateTextTexture(style, wait)
	style = style or TextStyles[self.TextStyleId]

	local font_id = style:GetFontIdHeightBaseline(self.TextScale)
	local textTexture = GetRasterizedText(self.Text, font_id, self.Padding, false, const.fmt_unorm8_c1)
	if wait then
		WaitResourceObject(textTexture)
		if not self.Material then
			return
		end
	end
	self:CloneMaterialIfUsed()
	self.Material:SetUniform("image", textTexture)
	return true
end

function ProcText:ReinitRenderData()
	self:UpdateTextStyle()
	return ProcRenderable.ReinitRenderData(self)
end

function ProcText:UpdateTextStyle(style, wait)
	style = style or TextStyles[self.TextStyleId]
	
	self:CloneMaterialIfUsed()	
	local mat = self.Material
	mat:SetUniform("ShadowOffset", vec2f(style.ShadowDir:x(), style.ShadowDir:y()))
	mat:SetUniform("Colors", { vec4f(GetRGBA(style.ShadowColor)) / 255.0, vec4f(GetRGBA(style.TextColor)) / 255.0 })
	
	return self:UpdateTextTexture(style, wait)
end

DefineClass.ProcTextEditor = {
	__parents = {"ProcText", "EditorVisibleObject"},
}
