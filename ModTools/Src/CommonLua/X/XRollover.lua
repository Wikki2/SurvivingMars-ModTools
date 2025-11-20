DefineClass.XRollover = {
	__parents = { "InitDone" },
	properties = {
		{ category = "Rollover", id = "RolloverTranslate", editor = "bool", default = true, },
		{ category = "Rollover", id = "RolloverTemplate", editor = "choice", default = "", items = function() return XTemplateCombo("XRolloverWindow") end, },
		{ category = "Rollover", id = "RolloverAnchor", editor = "choice", default = "smart", items = xpopup_anchor_types, },
		{ category = "Rollover", id = "RolloverAnchorId", editor = "text", default = "", },
		{ category = "Rollover", id = "RolloverText", editor = "text", default = "", translate = function(obj) return obj:GetProperty("RolloverTranslate") end, lines = 3, },
		{ category = "Rollover", id = "RolloverDisabledText", editor = "text", default = "", translate = function(obj) return obj:GetProperty("RolloverTranslate") end, lines = 3, },
		{ category = "Rollover", id = "RolloverOffset", editor = "margins", default = box(0, 0, 0, 0), },
	
		{ category = "Rollover", id = "RolloverTitle", editor = "text", default = "", translate = true, },
		{ category = "Rollover", id = "RolloverDisabledTitle", editor = "text", default = "", translate = true, },
		{ category = "Rollover", id = "RolloverHint", editor = "text", default = "", translate = true, },
		{ category = "Rollover", id = "RolloverHintGamepad", editor = "text", default = "", translate = true, },
		{ category = "Rollover", id = "RolloverDisabledHint", editor = "text", default = "", translate = true, },
		{ category = "Rollover", id = "RolloverDisabledHintGamepad", editor = "text", default = "", translate = true, },
	},
}

XGenerateGetSetFuncs(XRollover)

function XRollover:ResolveRolloverAnchor(context, pos)
	if context and context.anchor then return context.anchor end
	local anchor
	local id = self.RolloverAnchorId
	if id ~= "" then
		local node = self
		anchor = node and rawget(node, id)
		if not anchor then
			while true do
				node = node:ResolveId("node")
				if not node then break end
				if id == "node" or node.Id == id then
					anchor = node
					break
				end
				anchor = node and rawget(node, id)
				if anchor then break end
			end
		end
	end
	local target = anchor
	if not anchor and not pos then
		target = self
	end
	if target then
		local attached_parent = GetParentOfKind(target, "AttachedUIWindow")
		if attached_parent then
			local pt_min = attached_parent:GetInterpolatedPoint(target.box:min(), "screen_to_interp", "apply_to_point")
			local pt_max = attached_parent:GetInterpolatedPoint(target.box:max(), "screen_to_interp", "apply_to_point")
			return box(pt_min, pt_max)
		else
			local resolved_anchor = target.interaction_box or target.box
			local xmap_window_parent = GetXMapWindowParent(target)
			if xmap_window_parent then
				local map = xmap_window_parent.map
				return map:MapToScreenBox(xmap_window_parent:GetInterpolatedBox(false, resolved_anchor), "end")
			else
				return resolved_anchor
			end
		end
	end
	return sizebox(pos:x(), pos:y(), 1, 1)
end

function XRollover:OnXTemplateSetProperty(prop_id, old_value)
	return XRollover.OnXDefSetProperty(self, prop_id, old_value)
end

function XRollover:OnXDefSetProperty(prop_id, old_value)
	-- toggle text properties between Ts and strings when RolloverTranslate is edited
	if prop_id == "RolloverTranslate" then
		self:UpdateLocalizedProperty("RolloverText", self.RolloverTranslate)
		self:UpdateLocalizedProperty("RolloverDisabledText", self.RolloverTranslate)
		ObjModified(self)
	end
end


----- XRolloverWindow

DefineClass.XRolloverWindow = {
	__parents = { "XPopup", "XDrawCache" },
	HandleMouse = false,
	ChildrenHandleMouse = false,
	ZOrder = 1000000,
	RefreshInterval = 1000,
}

function XRolloverWindow:Init(parent, context)
	assert(context.control)
	if context.control then
		self:SetAnchor(context.control:ResolveRolloverAnchor(context))
		self:SetAnchorType(context.RolloverAnchor or context.control:GetRolloverAnchor())
	end
	if self.RefreshInterval then
		self:CreateThread("UpdateRolloverContent", function(self)
			while true do
				Sleep(self.RefreshInterval)
				self:UpdateRolloverContent()
			end
		end, self)
	end
end

function XRolloverWindow:ControlMove(control)
	self:SetAnchor(control:ResolveRolloverAnchor())
	self:InvalidateLayout()
end

function XRolloverWindow:UpdateRolloverContent()
	local content = rawget(self, "idContent")
	if content then
		content:OnContextUpdate(content.context)
	end
end


----- Globals

if FirstLoad then
	RolloverWin = false
	RolloverControl = false
	RolloverGamepad = false
end

function XDestroyRolloverWindow(immediate)
	local win, control = RolloverWin, RolloverControl
	RolloverWin = false
	RolloverControl = false
	if win and win.window_state ~= "destroying" then
		Msg("DestroyRolloverWindow", win, control)
		if immediate then
			win:delete()
		else
			win:Close()
		end
	end
end

function XCreateRolloverWindow(control, gamepad, immediate, context)
	XDestroyRolloverWindow(immediate)
	local modal = terminal.desktop:GetModalWindow()
	if control and control:GetRolloverTemplate() ~= "" then
		local T_text = context and context.RolloverText or control:GetRolloverText()
		local T_context = SubContext(control:GetContext(), context)
		if (T_text or "") ~= "" and (not T_text or not IsT(T_text) or _InternalTranslate(T_text, T_context) ~= "") and (not modal or modal == terminal.desktop or control:IsWithin(modal)) then
			RolloverWin = control:CreateRolloverWindow(gamepad, context) or false
			RolloverControl = control
			RolloverGamepad = gamepad or false
			if Platform.ged then
				g_GedApp:UpdateChildrenDarkMode(RolloverWin)
			end
			Msg("CreateRolloverWindow", RolloverWin, control)
			Msg("XWindowRecreated", RolloverWin)
		end
	end
	return RolloverWin
end

function XGetRolloverControl(desktop)
	desktop = desktop or terminal.desktop
	local win = desktop.last_mouse_target or desktop.mouse_capture
	while win and win.window_state ~= "destroying" do
		local T_text = win:GetRolloverText()
		local T_context = win:GetContext()
		if (win:GetRolloverTemplate() or "") ~= "" and T_text ~= "" and (not T_text or not IsT(T_text) or _InternalTranslate(T_text, T_context) ~= "") then
			return win
		end
		win = win.parent
	end
end

function XRecreateRolloverWindow(win)
	if RolloverWin and RolloverControl == win and win.window_state ~= "destroying" then
		if XGetRolloverControl() == win then
			XCreateRolloverWindow(win, RolloverGamepad, true)
		end
	end
end

function XUpdateRolloverWindow(win)
	if RolloverWin and RolloverControl == win and win.window_state ~= "destroying" then
		RolloverWin:UpdateRolloverContent()
	end
end


----- Rollover thread

if FirstLoad then
	RolloverEnabled = true
	RolloverLastControl = false
	RolloverCurrentControl = false
	RolloverSuspendReasons = {}
end

function SetRolloverEnabled(enabled)
	RolloverEnabled = enabled
	if not enabled then
		XDestroyRolloverWindow(true)
	end
end

function SuspendRollover(reason)
	RolloverSuspendReasons[reason or false] = true
end

function ResumeRollover(reason)
	RolloverSuspendReasons[reason or false] = nil
end

function OnMsg.MouseInside()
	ResumeRollover("MouseOutside")
end

function OnMsg.MouseOutside()
	-- if there is a window inspector open, don't kill the rollover window
	if not next(GedXWindowInspectors) then
		XDestroyRolloverWindow()
	end
	SuspendRollover("MouseOutside")
end

function MouseRollover()
	local last_pos = point20
	local timer
	local desktop = terminal.desktop
	local RolloverTime = const.RolloverTime
	local RolloverRefreshDistance = const.RolloverRefreshDistance
	
	while true do
		if not next(RolloverSuspendReasons) then
			local pos = desktop.last_mouse_pos or terminal.GetMousePos()
			local ok, rollover_control = procall(XGetRolloverControl, desktop)
			RolloverCurrentControl = ok and rollover_control or false

			-- change rollover shortly
			if RolloverCurrentControl ~= RolloverLastControl
				or (RolloverLastControl and pos:Dist2D(last_pos) > RolloverRefreshDistance)
			then
				timer = timer or (RolloverCurrentControl ~= RolloverLastControl and RolloverTime or 0)
			elseif not RolloverLastControl then
				timer = false
			end

			if timer and timer < RolloverTime - const.RolloverDestroyTime then
				XDestroyRolloverWindow()
			end
			if timer and timer <= 0 and RolloverEnabled then
				XCreateRolloverWindow(RolloverCurrentControl, false)
				RolloverLastControl, last_pos = RolloverCurrentControl, pos
				timer = false
			end

			timer = timer and timer - 100
		end
		
		Sleep(100)
	end
end

if FirstLoad then
	RolloverThread = false
end
DeleteThread(RolloverThread)
RolloverThread = CreateRealTimeThread(MouseRollover)

if Platform.console then
	SuspendRollover()
	OnMsg.MouseConnected = ResumeRollover -- will also be invoked on startup if a mouse is connected
	OnMsg.MouseDisconnected = SuspendRollover
end