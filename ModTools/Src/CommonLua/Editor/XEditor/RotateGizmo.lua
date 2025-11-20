DefineClass.RotateGizmo = {
	__parents = { "XEditorGizmo" },
	
	HasLocalCSSetting = true,
	HasSnapSetting = false,
	
	Title = "Rotate gizmo (E)",
	Description = false,
	ActionSortKey = "2",
	ActionIcon = "CommonAssets/UI/Editor/Tools/RotateGizmo.tga",
	ActionShortcut = "E",
	UndoOpName = "Rotated %d object(s)",

	mesh_x = geom_empty,
	mesh_y = geom_empty,
	mesh_z = geom_empty,
	mesh_big = geom_empty,
	mesh_sphere = geom_empty,
	
	b_over_x = false,
	b_over_y = false,
	b_over_z = false,
	b_over_big = false,
	b_over_sphere = false,
	
	v_axis_x = axis_x,
	v_axis_y = axis_y,
	v_axis_z = axis_z,
	
	scale = 100,
	thickness = 100,
	opacity = 255,
	sensitivity = 100,
	
	operation_started = false,
	
	tangent_vector = false,
	tangent_offset = false,
	tangent_axis = false,
	tangent_angle = false,
	
	initial_orientations = false,
	init_intersect = false,
	init_pos = false,
	rotation_center = false,
	rotation_axis = false,
	rotation_angle = 0,
	rotation_snap = false,
	
	text = false,
}

function RotateGizmo:Done()
	self:DeleteText()
end

function RotateGizmo:DeleteText()
	if self.text then
		self.text:delete()
		self.text = nil
	end
end

function RotateGizmo:CheckStartOperation(pt)
	local ptGame = ScreenToGame(pt)
	return #editor.GetSel() > 0 and self:IntersectRay(vec3f(camera.GetEye()), vec3f(ptGame))
end

function RotateGizmo:StartOperation(pt)
	if not self.b_over_sphere then
		self.text = XTemplateSpawn("XFloatingText")
		self.text:SetTextStyle("GizmoText")
		self.text:AddDynamicPosModifier({id = "attached_ui", target = self:GetPos()})
		self.text.TextColor = RGB(255, 255, 255)
		self.text.ShadowType = "outline"
		self.text.ShadowSize = 1
		self.text.ShadowColor = RGB(64, 64, 64)
		self.text.Translate = false
	end
	
	-- with Slabs in the selection, rotate around a half-grid aligned point (if rotating around the Z axis)
	-- to ensure Slab positions are aligned after the rotation
	local center = self:GetPos()
	local objs = editor.GetSel()
	self:CursorIntersection(pt) -- initialize rotation_axis
	if not self.b_over_sphere and self.rotation_axis == axis_z and HasAlignedObjs(objs) then
		local snap = const.SlabSizeX or 1
		center = point(center:x() / snap * snap, center:y() / snap * snap, center:z()) or center
	end
	
	self.init_intersect = self:CursorIntersection(pt)
	self.init_pos = self:GetPos()
	self.rotation_center = center
	self.initial_orientations = {}
	for i, obj in ipairs(objs) do
		self.initial_orientations[obj] = { axis = obj:GetVisualAxis(), angle = obj:GetVisualAngle(), offset = obj:GetVisualPos() - center }
	end
	self.operation_started = true
end

function RotateGizmo:PerformOperation(pt)
	local intersection = self:CursorIntersection(pt)
	if not intersection then return end
	
	self.rotation_angle = 0
	
	local axis, angle
	local offset = MulDivRound(intersection - self.init_intersect, 9 * self.sensitivity, self.scale) -- 9 is the magic number that gives +/-45 degree range
	if self.b_over_sphere then
		local normal = Normalize(self:GetVisualPos() - camera.GetEye())
		local axisX = Normalize(Cross(normal, axis_z))
		local axisY = Normalize(Cross(normal, axisX))
		local angleX = Dot(offset, axisY) / 4096
		local angleY = -Dot(offset, axisX) / 4096
		axis, angle = ComposeRotation(axisX, angleX, axisY, angleY)
	else
		axis, angle = self.rotation_axis, Dot(offset, self.tangent_vector) / 4096
		if XEditorSettings:GetGizmoRotateSnapping() then
			local new_angle = self:SnapAngle(angle)
			angle, self.rotation_snap = new_angle, new_angle ~= angle
		end
		self.rotation_angle = angle / 60.0
	end
	
	local center = self.rotation_center
	for obj, data in pairs(self.initial_orientations) do
		local newPos = center + RotateAxis(data.offset, axis, angle)
		if not obj:IsValidZ() then
			newPos = newPos:SetInvalidZ()
		end
		XEditorSetPosAxisAngle(obj, newPos, ComposeRotation(data.axis, data.angle, axis, angle))
	end
	Msg("EditorCallback", "EditorCallbackRotate", table.keys(self.initial_orientations))
end

function RotateGizmo:EndOperation()
	self.tangent_vector = false
	self.tangent_offset = false
	self.tangent_axis = false
	self.tangent_angle = false
	self.rotation_axis = false
	self.initial_orientations = false
	self.init_intersect = false
	self.init_pos = false
	self.operation_started = false
	self:DeleteText()
end

function RotateGizmo:SnapAngle(angle)
	local snapAngle = 15 * 60
	local snapAngleTollerance = 120
	if abs(angle) > snapAngleTollerance then -- don't snap at the 0 degree rotation, allowing for small adjustments
		if abs(angle % snapAngle) < snapAngleTollerance or abs(angle % snapAngle) > (snapAngle - snapAngleTollerance) then
			angle = (angle + snapAngleTollerance) / snapAngle * snapAngle
		end
	end
	return angle
end

function RotateGizmo:Render()
	local obj = not XEditorIsContextMenuOpen() and selo()
	local geom
	if obj then
		if self.local_cs then
			self.v_axis_x, self.v_axis_y, self.v_axis_z = GetAxisVectors(obj)
		else
			self.v_axis_x = axis_x
			self.v_axis_y = axis_y
			self.v_axis_z = axis_z
			self:SetOrientation(axis_z, 0)
		end
		self:SetPos(self.init_pos or AveragePoint(editor.GetSel()))
		self:CalculateScale()
		geom = self:RenderGizmo()
	end
	self.Mesh = ProcMesh:new(nil, geom)
	self:UpdateRenderData()
end

function RotateGizmo:RenderGizmo()
	local pos = selo() and selo():GetVisualPos() or GetTerrainCursor()
	local normal = vec3f(pos - camera.GetEye()):normalize()
	local bigTorusAxis = vec3f(camera.GetEye() - self:GetPos()):normalize()
	local vAxisX = vec3f(self.v_axis_x):normalize()
	local vAxisY = vec3f(self.v_axis_y):normalize()
	local vAxisZ = vec3f(self.v_axis_z):normalize()
	
	self.mesh_big = self:RenderBigTorusGeom(CreateProcMeshGeomData(), bigTorusAxis)
	self.mesh_sphere = self:RenderCircleGeom(CreateProcMeshGeomData(), bigTorusAxis)
	self.mesh_x = self:RenderTorusAndAxisGeom(CreateProcMeshGeomData(), vAxisX, self.b_over_x, normal)
	self.mesh_y = self:RenderTorusAndAxisGeom(CreateProcMeshGeomData(), vAxisY, self.b_over_y, normal)
	self.mesh_z = self:RenderTorusAndAxisGeom(CreateProcMeshGeomData(), vAxisZ, self.b_over_z, normal)
	
	if self.text then
		self.text:SetText((self.rotation_snap and "<color 255 235 64>" or "") .. string.format("%.2f°", self.rotation_angle))
	end
	
	local geom = CreateProcMeshGeomData()
	geom = self:RenderBigTorusGeom(geom, bigTorusAxis, self.b_over_big, true)
	geom = self:RenderOutlineTorusGeom(geom, bigTorusAxis)
	geom = self:RenderCircleGeom(geom, bigTorusAxis, self.b_over_sphere)
	geom = self:RenderTorusAndAxisGeom(geom, vAxisX, self.b_over_x, normal, RGBA(192, 0, 0, self.opacity), true)
	geom = self:RenderTorusAndAxisGeom(geom, vAxisY, self.b_over_y, normal, RGBA(0, 192, 0, self.opacity), true)
	geom = self:RenderTorusAndAxisGeom(geom, vAxisZ, self.b_over_z, normal, RGBA(0, 0, 192, self.opacity), true)
	return self:RenderTangentGeom(geom)
end

function RotateGizmo:CalculateScale()
	local eye = camera.GetEye()
	local dir = self:GetVisualPos()
	local ray = dir - eye
	local cameraDistanceSquared = ray:x() * ray:x() + ray:y() * ray:y() + ray:z() * ray:z()
	local cameraDistance = 0
	if cameraDistanceSquared >= 0 then cameraDistance = sqrt(cameraDistanceSquared) end
	self.scale = cameraDistance / 20 * self.scale / 100
end

function RotateGizmo:IntersectRay(pt1, pt2)
	local transform = self:GetTransformMatrix()
	self.b_over_z = IntersectRayGeomData(pt1, pt2, self.mesh_z, transform)
	self.b_over_x = IntersectRayGeomData(pt1, pt2, self.mesh_x, transform)	
	self.b_over_y = IntersectRayGeomData(pt1, pt2, self.mesh_y, transform)
	self.b_over_big = IntersectRayGeomData(pt1, pt2, self.mesh_big, transform)

	self.b_over_sphere = false
	if self.b_over_z then
		self.b_over_x = false
		self.b_over_y = false
		return true
	elseif self.b_over_x then
		self.b_over_y = false
		self.b_over_z = false
		return true
	elseif self.b_over_y then
		self.b_over_z = false
		self.b_over_x = false
		return true
	elseif self.b_over_big then
		return true
	end
	
	self.b_over_sphere = IntersectRayGeomData(pt1, pt2, self.mesh_sphere, transform)
	return self.b_over_sphere
end

function RotateGizmo:CursorIntersection(mouse_pos)
	local pt1 = camera.GetEye()
	local pt2 = ScreenToGame(mouse_pos)
	local pos = self:GetVisualPos()
	local pt_intersection = self.b_over_x or self.b_over_y or self.b_over_z or self.b_over_big
	if pt_intersection then
		pt_intersection = pt_intersection:point()
		if not self.operation_started then
			self.rotation_axis =
				self.b_over_x and self.v_axis_x or
				self.b_over_y and self.v_axis_y or
				self.b_over_z and self.v_axis_z or
				self.b_over_big and (camera.GetEye() - pos)
			self.rotation_axis = Normalize(self.rotation_axis)
			self.tangent_offset = pt_intersection - pos
			self.tangent_vector = Cross(self.rotation_axis, Normalize(self.tangent_offset))
			self.tangent_vector = Normalize(self.tangent_vector)
			self.tangent_axis, self.tangent_angle = GetAxisAngle(axis_z, self.tangent_vector)
			self.tangent_axis, self.tangent_angle = Normalize(self.tangent_axis), self.tangent_angle / 60
		end
		
		local axis
		if self.b_over_x then
			axis = self.v_axis_x
		elseif self.b_over_y then
			axis = self.v_axis_y
		elseif self.b_over_z then
			axis = self.v_axis_z
		elseif self.b_over_big then
			axis = camera.GetEye() - pos
		end
		local camDir = Normalize(camera.GetEye() - pos)
		local camX = Normalize(Cross((camDir), axis_z))
		local planeB = pos + camX
		local planeC = pos + Normalize(Cross((camDir), camX))
		local ptA = pos + self.tangent_offset
		local ptB = ptA + self.tangent_vector
		local intersection = IntersectRayPlane(pt1, pt2, pos, planeB, planeC)
		return ClosestPtToRay(intersection, ptA, ptB)
	elseif self.b_over_sphere then
		local axis = Normalize(camera.GetEye() - pos)
		local screenX = Cross(axis, axis_z)
		local screenY = Cross(axis, axis_x)
		local planeB = pos + screenX
		local planeC = pos + screenY
		return IntersectRayPlane(pt1, pt2, pos, planeB, planeC)
	end
end

function RotateGizmo:RenderTangentGeom(geom)
	if self.tangent_vector then
		local radius = 0.1 * self.scale * self.thickness / 100 * inv_guim
		local length = 2.5 * self.scale * inv_guim
		local coneHeight = 0.50 * self.scale * inv_guim
		local coneRadius = 0.30 * self.scale * self.thickness / 100 * inv_guim
		local color = RGBA(255, 0, 255, self.opacity)
		local offset = self.tangent_offset and vec3f(self.tangent_offset)
		local axis = self.tangent_axis and vec3f(self.tangent_axis):normalize()
		local angle = self.tangent_angle * const.pi_over_180
		geom = GetConeGeomData(vec3f(0, 0, -length), vec3f(0, 0, length * 2), radius, radius, axis, angle, color, offset, geom)
		geom = GetConeGeomData(vec3f(0, 0, -length), vec3f(0, 0, -coneHeight), coneRadius, 0, axis, angle, color, offset, geom)
		geom = GetConeGeomData(vec3f(0, 0, length), vec3f(0, 0, coneHeight), coneRadius, 0, axis, angle, color, offset, geom)
	end
	return geom
end

function RotateGizmo:RenderCircleGeom(geom, axis, selected)
	local center = vec_zero
	local radius = 2.3 * self.scale * inv_guim
	local color = selected and RGBA(255, 255, 0, 70 * self.opacity / 255) or RGBA(0, 0, 0, 0)
	return GetDiscGeomData(axis, radius, center, color, geom)
end

function RotateGizmo:RenderBigTorusGeom(geom, axis, selected, visual)
	local radius1 = 3.5 * self.scale * inv_guim
	local radius2 = (visual and 0.15 * self.scale * self.thickness / 100 or 0.15 * self.scale) * inv_guim
	local color = selected and RGBA(255, 255, 0, self.opacity) or RGBA(0, 192, 192, self.opacity)
	return GetTorusGeomData(radius1, radius2, axis, color, nil, geom)
end

function RotateGizmo:RenderTorusAndAxisGeom(geom, axis, selected, normal, color, visual)
	local radius1 = 2.3 * self.scale * inv_guim
	local radius2 = (visual and 0.15 * self.scale * self.thickness / 100 or 0.15 * self.scale) * inv_guim
	color = selected and RGBA(255, 255, 0, self.opacity) or (color or RGBA(0, 192, 192, self.opacity))
	
	local height = 1.5 * self.scale * inv_guim
	local radius = 0.05 * self.scale * inv_guim
	geom = GetTorusGeomData(radius1, radius2, axis, color, normal, geom)
	local vHeight = vec3f(0, 0, height)
	local rot = quatf(vHeight, axis)
	local axis = rot:axis()
	local angle = rot:angle()
	return GetConeGeomData(nil, vHeight, radius, radius, axis, angle, color, nil, geom)
end

function RotateGizmo:RenderOutlineTorusGeom(geom, axis)
	local radius1 = 2.3 * self.scale * inv_guim
	local radius2 = 0.15 * self.scale * self.thickness / 100 * inv_guim
	local color = RGBA(128, 128, 128, 192 * self.opacity / 255)
	return GetTorusGeomData(radius1, radius2, axis, color, nil, geom)
end