DefineClass.ScaleGizmo = {
	__parents = { "XEditorGizmo" },
	
	HasLocalCSSetting = false,
	HasSnapSetting = false,
	
	Title = "Scale gizmo (R)",
	Description = false,
	ActionSortKey = "3",
	ActionIcon = "CommonAssets/UI/Editor/Tools/ScaleGizmo.tga",
	ActionShortcut = "R",
	UndoOpName = "Scaled %d object(s)",

	side_mesh_a = geom_empty,
	side_mesh_b = geom_empty,
	side_mesh_c = geom_empty,
	
	b_over_a = false,
	b_over_b = false,
	b_over_c = false,
	
	scale = 100,
	thickness = 100,
	opacity = 255,
	sensitivity = 100,
	
	operation_started = false,
	initial_scales = false,
	text = false,
	scale_text = "",
	init_pos = false,
	init_mouse_pos = false,
	group_scale = false,
}

function ScaleGizmo:Done()
	self:DeleteText()
end

function ScaleGizmo:DeleteText()
	if self.text then
		self.text:delete()
		self.text = nil
		self.scale_text = ""
	end
end

function ScaleGizmo:CheckStartOperation(pt)
	if #editor.GetSel() == 0 then
		return false
	end
	local ptGame = ScreenToGame(pt)
	return self:IntersectRay(vec3f(camera.GetEye()), vec3f(ptGame))
end

function ScaleGizmo:StartOperation(pt)
	self.text = XTemplateSpawn("XFloatingText")
	self.text:SetTextStyle("GizmoText")
	self.text:AddDynamicPosModifier({id = "attached_ui", target = self:GetPos()})
	self.text.TextColor = RGB(255, 255, 255)
	self.text.ShadowType = "outline"
	self.text.ShadowSize = 1
	self.text.ShadowColor = RGB(64, 64, 64)
	self.text.Translate = false
	self.init_pos = self:GetPos()
	self.init_mouse_pos = terminal.GetMousePos()
	self.initial_scales = {}
	for _, obj in ipairs(editor.GetSel()) do
		self.initial_scales[obj] = { scale = obj:GetScale(), offset = obj:GetVisualPos() - self.init_pos }
	end
	self.group_scale = terminal.IsKeyPressed(const.vkAlt)
	self.operation_started = true
end

function ScaleGizmo:PerformOperation(pt)
	local screenHeight = UIL.GetScreenSize():y()
	local mouseY = 4096.0 * (terminal.GetMousePos():y() - screenHeight / 2) / screenHeight
	local initY = 4096.0 * (self.init_mouse_pos:y() - screenHeight / 2) / screenHeight
	local scale
	if mouseY < initY then
		scale = 100 * (mouseY + 4096) / (initY + 4096) + 250  * (initY - mouseY) / (initY + 4096)
	else
		scale = 100 * (4096 - mouseY) / (4096 - initY) + 10  * (mouseY - initY) / (4096 - initY)
	end
	scale = math.floor(100 + MulDivRound(scale - 100, self.sensitivity, 100) + 0.5)
	self:SetScaleClamped(scale)
	
	for obj, data in pairs(self.initial_scales) do
		obj:SetScaleClamped(MulDivRound(data.scale, scale, 100))
		if self.group_scale then
			XEditorSetPosAxisAngle(obj, self.init_pos + data.offset * scale / 100)
		end
	end
	
	local objs = table.keys(self.initial_scales)
	self.scale_text = #objs == 1 and
		string.format("%.2f", objs[1]:GetScale() / 100.0) or
		((scale >= 100 and "+" or "-") .. string.format("%d%%", abs(scale - 100)))
	Msg("EditorCallback", "EditorCallbackScale", objs)
end

function ScaleGizmo:EndOperation()
	self:DeleteText()
	self:SetScale(100)
	self.init_pos = false
	self.init_mouse_pos = false
	self.initial_scales = false
	self.group_scale = false
	self.operation_started = false
end

function ScaleGizmo:RenderGizmo()
	local FloorPtA = vec3f(MulDivRound(point(0, 4096, 0), self.scale * 25, 40960))
	local FloorPtB = vec3f(MulDivRound(point(-3547, -2048, 0), self.scale * 25, 40960))
	local FloorPtC = vec3f(MulDivRound(point(3547, -2048, 0), self.scale * 25, 40960))
	local UpperPt = vec3f(MulDivRound(point(0, 0, 5900), self.scale * 25, 40960))
	local PyramidSize = (FloorPtA - FloorPtB):length()
	
	self.side_mesh_a = self:RenderPlaneGeom(CreateProcMeshGeomData(), UpperPt, FloorPtB, FloorPtC)
	self.side_mesh_b = self:RenderPlaneGeom(CreateProcMeshGeomData(), FloorPtA, UpperPt, FloorPtC)
	self.side_mesh_c = self:RenderPlaneGeom(CreateProcMeshGeomData(), FloorPtA, UpperPt, FloorPtB)
	
	if self.text then
		self.text:SetText(self.scale_text)
	end
	
	local geom = CreateProcMeshGeomData()
	geom = self:RenderCylinderGeom(geom, PyramidSize, FloorPtA, const.pi/2, FloorPtB)
	geom = self:RenderCylinderGeom(geom, PyramidSize, FloorPtB, const.pi/2, FloorPtC)
	geom = self:RenderCylinderGeom(geom, PyramidSize, FloorPtC, const.pi/2, FloorPtA)
	geom = self:RenderCylinderGeom(geom, PyramidSize, FloorPtA:cross(vec_axis_z), 35*const.pi_over_180, FloorPtA)
	geom = self:RenderCylinderGeom(geom, PyramidSize, FloorPtB:cross(vec_axis_z), 35*const.pi_over_180, FloorPtB)
	geom = self:RenderCylinderGeom(geom, PyramidSize, FloorPtC:cross(vec_axis_z), 35*const.pi_over_180, FloorPtC)
	
	if self.b_over_a then geom = self:RenderPlaneGeom(geom, UpperPt, FloorPtB, FloorPtC)
	elseif self.b_over_b then geom = self:RenderPlaneGeom(geom, FloorPtA, UpperPt, FloorPtC)
	elseif self.b_over_c then geom = self:RenderPlaneGeom(geom, FloorPtA, UpperPt, FloorPtB) end
	return geom
end

function ScaleGizmo:ChangeScale()
	local eye = camera.GetEye()
	local dir = self:GetVisualPos()
	local ray = dir - eye
	local cameraDistanceSquared = ray:x() * ray:x() + ray:y() * ray:y() + ray:z() * ray:z()
	local cameraDistance = 0
	if cameraDistanceSquared >= 0 then cameraDistance = sqrt(cameraDistanceSquared) end
	self.scale = cameraDistance / 20 * self.scale / 100
end

function ScaleGizmo:Render()
	local obj = not XEditorIsContextMenuOpen() and selo()
	local geom
	if obj then
		self:SetPos(AveragePoint(editor.GetSel()))
		self:ChangeScale()
		geom = self:RenderGizmo()
	end
	self.Mesh = ProcMesh:new(nil, geom)
	self:UpdateRenderData()
end

function ScaleGizmo:CursorIntersection(mouse_pos)
	if self.b_over_a or self.b_over_b or self.b_over_c then
		local pos = self:GetVisualPos()
		local planeB = pos + axis_z
		local planeC = pos + axis_x
		local pt1 = camera.GetEye()
		local pt2 = ScreenToGame(mouse_pos)
		local intersection = IntersectRayPlane(pt1, pt2, pos, planeB, planeC)
		return ClosestPtToRay(intersection, pos, pos + axis_z)
	end
end

function ScaleGizmo:IntersectRay(pt1, pt2)
	self.b_over_a = false
	self.b_over_b = false
	self.b_over_c = false
	
	local transform = self:GetTransformMatrix()
	local overA = IntersectRayGeomData(pt1, pt2, self.side_mesh_a, transform)
	local overB = IntersectRayGeomData(pt1, pt2, self.side_mesh_b, transform)
	local overC = IntersectRayGeomData(pt1, pt2, self.side_mesh_c, transform)
	local lenA = overA and (overA - pt1):length()
	local lenB = overB and (overB - pt1):length()
	local lenC = overC and (overC - pt1):length()
	
	if not (overA or overB or overC) then return end
	
	if lenA and lenB then
		if lenA < lenB then self.b_over_a = overA
		else self.b_over_b = overB end
	elseif lenA and lenC then
		if lenA < lenC then self.b_over_a = overA
		else self.b_over_c = overC end
	elseif lenB and lenC then
		if lenB < lenC then self.b_over_b = overB
		else self.b_over_c = overC end
	elseif lenA then self.b_over_a = overA
	elseif lenB then self.b_over_b = overB
	elseif lenC then self.b_over_c = overC end
	
	return self.b_over_a or self.b_over_b or self.b_over_c
end

function ScaleGizmo:RenderPlaneGeom(geom, ptA, ptB, ptC)
	local color = RGBA(255, 255, 0, MulDivRound(200, self.opacity, 255))
	geom = geom or GetDefaultGeomData()
	local firstInd = GetGeomDataNumVertices(geom)
	AddGeomDataVertex(geom, ptA, color)
	AddGeomDataVertex(geom, ptB, color)
	AddGeomDataVertex(geom, ptC, color)
	AppendGeomDataIndices(geom, firstInd, firstInd+1, firstInd+2)
	return geom
end

function ScaleGizmo:RenderCylinderGeom(geom, height, axis, angle, offset)
	local center = vec_zero
	local radius = 0.10 * self.scale * self.thickness / 100 * inv_guim
	local color = RGBA(0, 192, 192, self.opacity)
	return GetConeGeomData(center, vec3f(0, 0, height), radius, radius, axis:normalize(), angle, color, offset, geom)
end