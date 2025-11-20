
-- Drag&drop logic

DefineClass.SIE_DragControl = {
	__parents = { "XDragAndDropControl", },
	Dock = "box",
}

function SIE_DragControl:OnMouseButtonDoubleClick(...)
	return self.NodeParent:OnMouseButtonDoubleClick(...)
end

function SIE_DragControl:GetDragAndDropError()
	return not ged_drag_target or not ged_drop_target
end

function SIE_DragControl:OnMouseButtonDown(pt, button)
	if button ~= "L" then return end
	local res = XDragAndDropControl.OnMouseButtonDown(self, pt, button)
	if not self.drag_win and self.pt_pressed then
		self:SetModal()

		local current_node = GetParentOfKind(self, "XTreeNode")
		if not terminal.IsKeyPressed(const.vkShift) and not terminal.IsKeyPressed(const.vkAlt) then
			if not self.NodeParent.tree.selected_nodes[current_node] then
				local path = current_node.path
				self.NodeParent.tree:SetSelection(path)
			end
		end
	end
	return next(self.NodeParent.tree.selected_nodes) and "break" or res
end

function SIE_DragControl:OnMouseButtonUp(pt, button)
	if not self.drag_win and self.pt_pressed then
		-- Checking for self.drag_win stops the call to OnMouseButtonDown when dragging has started.
		-- Checking for self.pt_pressed stops the call to OnMouseButtonDown when previous event was OnMouseButtonDoubleClick.
		self.NodeParent:OnMouseButtonDown(pt, button)
	end
	if self.desktop.modal_window == self then
		self:SetModal(false)
	end
	return XDragAndDropControl.OnMouseButtonUp(self, pt, button)
end

function SIE_DragControl:GetDropTarget(drag_win, pt, target)
	if not target then
		return self:GetDropTarget(drag_win, pt, self.desktop)
	end
	if target.ChildrenHandleMouse then
		for i = #target, 1, -1 do
			local win = target[i]
			if win:MouseInWindow(pt) then
				local newTarget = self:GetDropTarget(drag_win, pt, win)
				if newTarget and newTarget:IsDropTarget(drag_win, pt, self) then
					return newTarget
				end
			end
		end
	end
	if target.HandleMouse and target:IsDropTarget(drag_win, pt, self) then
		return target
	end
end

function SIE_DragControl:GetMouseCursor()
	if not self.enabled then return end
	if self.drag_win then
		if self:GetDragAndDropError() then
			return "CommonAssets/UI/ErrorCursor.tga"
		else
			return "CommonAssets/UI/HandCursor.tga"
		end
	end
end

function SIE_DragControl:OnDragStart(pt, button)
	local tree = self.NodeParent.tree
	if not tree then return end
	ged_drag_target = self
	ged_drag_initatior = self

	local drag_win = XWindow:new({
		LayoutMethod = "VList",
		ZOrder = 10,
		Clip = false,
		HideOnEmpty = true,
		UseClipBox = false,
	}, self.desktop)


	local sel, idxs = tree:GetSelection()
	for _, idx in ipairs(idxs) do
		local path = table.copy(sel)
		path[#path] = idx
		local node = tree:NodeByPath(path)
		local label_win = node.idLabel
		if label_win then
			XText:new({
				HAlign = "left",
				VAlign = "top",
				ZOrder = 10,
				Clip = false,
				TextStyle = GetDarkModeSetting() and "GedDefaultDarkMode" or "GedDefault",
				Translate = label_win.Translate,
				Text = label_win:GetText(),
				HideOnEmpty = true,
				UseClipBox = false,
				Background = RGBA(89, 126, 141, 100),
			}, drag_win)
		end
	end
	if #drag_win == 0 then
		drag_win:delete()
		return
	end
	drag_win:UpdateMeasure(drag_win.MaxWidth, drag_win.MaxHeight)
	local cursor_width = UIL.MeasureImage(GetMouseCursor())
	drag_win:SetBox(pt:x() + cursor_width - 10, pt:y(), drag_win.measure_width, drag_win.measure_height, true)

	return drag_win
end

function SIE_DragControl:GetDropTargetBox(drop_target)
	drop_target = drop_target or ged_drop_target
	return drop_target and drop_target.box
end

function SIE_DragControl:OnDragNewTarget(target, drag_win, drop_res, pt)
	ged_drop_target = target or false
	UIL.Invalidate()
end

function SIE_DragControl:OnDragEnded(drag_win, last_target, drag_res)
	drag_win:delete()
	ged_drag_target = false
	ged_drag_initatior = false
	ged_drop_target = false
	UIL.Invalidate()
end
