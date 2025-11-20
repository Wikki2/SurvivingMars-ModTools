DefineConstRange("Ranges", "RangeTessellationMinMax", range((Platform.xbox_one or Platform.ps4) and 4 or 2, 10), "m", nil, 1, 20, true, 0.5)

DefineConstInt("Ranges", "RangeDepthFadeoutDistance", -1, "m")
DefineConstInt("Ranges", "RangeGlowWidthMax", 2, "m")
DefineConstInt("Ranges", "RangeGlowWidthRatio", 30, "%")
DefineConstInt("Ranges", "RangeGlowOpacity", 0.7, 1000)
DefineConstInt("Ranges", "RangeLineOpacity", 0.8, 1000)
DefineConstInt("Ranges", "RangeLineThickness", 0.5, 1000)

DefineClass.RangeMesh = {
	__parents = { "ProcRenderable" },
}

function GetRingStripGeomData(axis, radius, color, center, thickness, geom, hseg)
	geom = geom or GetDefaultGeomData(nil, true)
	if not hseg then
		local consts = const.Ranges
		local circle_circumference = math.ceil(2 * const.pi * radius)
		local tessellation_min, tessellation_max = consts.RangeTessellationMinMax.from, consts.RangeTessellationMinMax.to
		local normalized_range_tessellation = MulDivRound((tessellation_max - tessellation_min) / (guim * 1.0), circle_circumference, 300) + tessellation_min / 1000.0
		hseg = Max(36, math.ceil(circle_circumference / normalized_range_tessellation))
	end
	color = color or RGB(254, 127, 156)
	local firstInd = GetGeomDataNumVertices(geom)
	GetCircleVerticesGeomData(nil, radius, color, center, geom, hseg, true)
	local lastInd = GetGeomDataNumVertices(geom)

	for i = firstInd, lastInd-1 do
		AddGeomDataTexCoords(geom, 0, 0)
	end

	local scale = (radius + thickness) / radius
	local v, otherV = vec3f(), vec3f()
	for i = firstInd, lastInd-1 do
		v:set_values(GetGeomDataVertexPos(geom, i))
		otherV:set_sub(v, center):set_mul(scale):set_add(center)
		AddGeomDataVertex(geom, otherV, color)
		AddGeomDataTexCoords(geom, 1, 0)
		AppendGeomDataIndices(geom, i, i + lastInd - firstInd)
	end
	return geom
end

function CreateCircleRangeMesh(radius, color, outer_glow, terrain_distortion)
	local orig_radius = radius
	radius = radius * inv_guim
	local consts = const.Ranges
	local glow_width = Min(radius * consts.RangeGlowWidthRatio / 100, consts.RangeGlowWidthMax / guim)
	local range_line_thickness = consts.RangeLineThickness / 1000.0

	local thickness = glow_width + range_line_thickness
	if outer_glow then
		radius = radius + thickness
		thickness = -thickness
	else
		radius = radius - thickness
	end

	local geom = GetRingStripGeomData(nil, radius, color, vec_zero, thickness)
	local mesh = RangeMesh:new({
		Material = ProcMaterial:new(nil, "range_mesh_strip"),
		Mesh = ProcMesh:new(nil, geom, "saveable"),
		radius = orig_radius,
		color = color,
		outer_glow = outer_glow,
		terrain_distortion = terrain_distortion,
	}, CurrentMap)
	local mat = mesh.Material
	mat:SetUniform("DepthFadeoutDistance", consts.RangeDepthFadeoutDistance / guim)
	mat:SetUniform("GlowOpacity", consts.RangeGlowOpacity / 1000.0)
	mat:SetUniform("LineThickness", range_line_thickness / (glow_width + range_line_thickness))
	mat:SetUniform("LineOpacity", consts.RangeLineOpacity / 1000.0)
	mat:SetUniform("TerrainDistortion", terrain_distortion and 1 or 0)
	local flags = const.gofLockedOrientation
	if radius > 16 then 
		flags = flags | const.gofAlwaysRenderable
	end
	mesh:SetGameFlags(flags)
	mesh:UpdateRenderData()
	return mesh
end

