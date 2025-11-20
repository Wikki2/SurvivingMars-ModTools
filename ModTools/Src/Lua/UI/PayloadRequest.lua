local AvailabilityStatusColor = {
	red,
	red,
	yellow,
	white,
	white,
}

DefineClass.CargoUI = {
	__parents = { "MarsDialog" },

	selected_column = false,
	selectable_columns = 1,
	NoTransparentMsgs = true,
}

function CargoUI:Open(...)
	self.selected_column = IsUIStyleUsingGamepad() and 1
	XDialog.Open(self, ...)
end

function CargoUI:OnContextUpdate(context, ...)
	local show_origin = context:IsTwoWayRequest()
	self.selectable_columns = show_origin and 2 or 1
	XDialog.OnContextUpdate(self, context, ...)
end

function CargoUI:OnShortcut(shortcut, source)
	if self.selectable_columns > 1 then
		if shortcut == "LeftShoulder" then
			self:SetSelectedColumn(1)
			return "break"
		elseif shortcut == "RightShoulder" then
			self:SetSelectedColumn(2)
			return "break"
		elseif shortcut == "Tab" then
			self:SetSelectedColumn(self.selected_column and self.selected_column + 1 or 2)
			return "break"
		end
	end
	
	return XDialog.OnShortcut(self, shortcut, source)
end

function CargoUI:OnMouseButtonDown(pos, button)
	self:SetSelectedColumn(false)
	return XDialog.OnMouseButtonDown(self, pos, button)
end

function CargoUI:SetSelectedColumn(column)
	self.selected_column = column
	if self.selected_column then
		self.selected_column = self.selected_column > self.selectable_columns and 1 or self.selected_column
	end
	ObjModified(self.context)
end

DefineClass.PayloadRequestRow = {
	__parents = { "XListItem" },
}

function PayloadRequestRow:Open(...)
	self:SetFocused(false)
	XListItem.Open(self, ...)
end

function PayloadRequestRow:UpdateSpinCtrl(ctrl, prop_meta)
	if self.window_state=="destroying" then
		return
	end
	local sub_menu = prop_meta.submenu or false
	ctrl:SetVisible(not sub_menu)
	ctrl:SetEnabled(not sub_menu)
	if sub_menu then
		return
	end
	
	local enabled = ctrl:GetEnabled()
	local transparency = self.rollover and 0 or enabled and 67 or 153
	local desaturation = enabled and 0 or 255
	local color = enabled and RGB(255, 255, 255) or const.GameColorJ
	
	ctrl:SetBackground(color)
	ctrl:SetTransparency(transparency)
	ctrl:SetDesaturation(desaturation)
end

function PayloadRequestRow:OnContextUpdate(context, ...)
	local prop_meta = context.prop_meta
	local id = prop_meta.id

	self.idName:SetText(prop_meta.name)

	local is_group = prop_meta.submenu or false
	self.idArrow:SetVisible(is_group)

	local transporter = context.transporter
	assert(transporter.city)
	local destination_map = transporter:GetCargoDestinationMap()

	local cargo_type = prop_meta.type

	local show_origin = context:IsTwoWayRequest()
	local is_automode = false
	local is_priority_mode = IsKindOf(transporter, "LanderRocketBase") and is_automode
	
	local origin_available = prop_meta.origin_available
	local destination_available = is_priority_mode and prop_meta.predicted_request or prop_meta.destination_available
	local template_abailable = prop_meta.template_available
	local format_tag = false

	if is_group or id == "Drone" then
		format_tag = cargo_type
	elseif cargo_type == CargoType.Resource then
		format_tag = id
	end

	local destination_requested = prop_meta.destination_requested
	local destination_remaining = context:GetDestinationRequestRemaining(prop_meta)
	local origin_requested = prop_meta.origin_requested
	local origin_remaining = context:GetOriginRequestRemaining(prop_meta)
	local template_requested = prop_meta.template_requested

	local show_direction = not is_group and destination_remaining ~= origin_remaining
	show_direction = not is_group and destination_requested ~= origin_requested
	self.idDirection:SetVisible(show_direction)
	if show_direction then
		local higher_request = destination_remaining > origin_remaining
		higher_request = destination_requested > origin_requested
		self.idDirection:SetFlipX(higher_request)
		self.idDirection:SetHAlign(higher_request and "left" or "right")
	end
	
	local destination_status = AvailabilityStatus.Loaded
	if not is_group and destination_requested > 0 then
		destination_status = context:GetDestinationRequestStatus(prop_meta)
	end

	local origin_status = AvailabilityStatus.Loaded
	if not is_group and origin_requested > 0 then
		origin_status = context:GetOriginRequestStatus(prop_meta)
	end
	
	local selected_column = false
	local dlg = GetDialog(self)
	if dlg then
		selected_column = dlg.selected_column
	end

	local destination_editable = not is_group and (not selected_column or selected_column == 1)
	local origin_editable = not is_group and (not selected_column or selected_column == 2)
	
	origin_editable, destination_editable, show_origin, is_priority_mode = true, true, true, false
	destination_editable = IsKindOf(transporter, "ElevatorBase") or transporter.city == MainCity
	
	local destination_can_unload = destination_editable and destination_requested > 0
	local destination_can_load = destination_editable and context:CanDestinationRequest(prop_meta, true)

	self.idDestinationRequested:SetVisible(not is_priority_mode and destination_editable)
	self.idDestinationRequest:SetVisible(not is_priority_mode and destination_editable)
	
	self.idDestinationRequested:SetControlsVisible(destination_editable)
	self.idDestinationRequested.idValue:SetTextColor(AvailabilityStatusColor[destination_status])
	self.idDestinationRequested:SetMin(destination_can_unload and 0 or destination_requested)
	self.idDestinationRequested:SetMax(destination_can_load and const.CargoRequestItemMax or destination_requested)
	self.idDestinationRequested:SetValue(destination_requested)

	local show_cargo = context.cargo_template_id and not context.transporter:GetDestinationSpot()

	self.idDestinationAvailable:SetVisible(is_priority_mode or destination_map ~= nil)
	--self.idCargoAvailable:SetVisible(show_cargo)
	if format_tag then
		local icon = const.TagLookupTable["icon_" .. format_tag]
		self.idDestinationAvailable:SetText(T{14347, "<center><num><right><icon>", num = destination_available, icon = icon})
		self.idOriginAvailable:SetText(T{14347, "<center><num><right><icon>", num = origin_available, icon = icon})
		--self.idCargoAvailable:SetText(T{14347, "<center><num><right><icon>", num = 0, icon = icon}) -- todo: get the setting from context
		self.idDestinationAvailable:SetPadding(box(10, 0, 50, 0))
		self.idOriginAvailable:SetPadding(box(10, 0, 50, 0))
		--self.idCargoAvailable:SetPadding(box(10, 0, 50, 0))
	else
		self.idDestinationAvailable:SetText(T{11592, "<num>", num = destination_available})
		self.idOriginAvailable:SetText(T{11592, "<num>", num = origin_available})
		--self.idCargoAvailable:SetText(T{11592, "<num>", num = 0}) -- todo: get value
	end

	local origin_can_unload = origin_editable and origin_requested > 0
	local origin_can_load = origin_editable and context:CanOriginRequest(prop_meta, true)

	if IsKindOf(transporter, "LanderRocket") and transporter.city == MainCity then
		self.idOriginRequest:SetVisible(false)
		self.idOriginRequested:SetControlsVisible(false)
		self.idOriginRequested:SetVisible(false)
	else
		self.idOriginRequest:SetVisible(show_origin)
		self.idOriginRequested:SetControlsVisible(origin_editable)
		self.idOriginRequested.idValue:SetTextColor(AvailabilityStatusColor[origin_status])
		self.idOriginRequested:SetMin(origin_can_unload and 0 or origin_requested)
		self.idOriginRequested:SetMax(origin_can_load and const.CargoRequestItemMax or origin_requested)
		self.idOriginRequested:SetValue(origin_requested)
	end
	
	local origin_add = self.idOriginRequested.idAdd
	local origin_remove = self.idOriginRequested.idRemove 
	local dest_add = self.idDestinationRequested.idAdd
	local dest_remove = self.idDestinationRequested.idRemove
	self:UpdateSpinCtrl(origin_add, prop_meta)
	self:UpdateSpinCtrl(origin_remove, prop_meta)
	self:UpdateSpinCtrl(dest_add, prop_meta)
	self:UpdateSpinCtrl(dest_remove, prop_meta)
	
	self.idDestinationRequested.OnValueChanged = function (self, value)
		local context = GetDialogContext(self)
		context:SetDestinationRequest(id, value)
	end

	self.idOriginRequested.OnValueChanged = function (self, value)
		local context = GetDialogContext(self)
		context:SetOriginRequest(id, value)
	end

	XListItem.OnContextUpdate(self, context, ...)
end

function PayloadRequestRow:SetFocused(selected)
	XListItem.SetFocused(self, selected)
	
	local selected_column = false
	local dlg = GetDialog(self)
	if dlg then
		selected_column = dlg.selected_column
	end

	local destination_focus = not selected_column or selected_column == 1
	local origin_focus = selected_column == 2
	local sub_menu = self.context and self.context.prop_meta.submenu

	if IsUIStyleUsingGamepad() and self.idDestinationRequested:GetVisible() then
		self.idDestinationRequested:SetFocus(selected and destination_focus)
		self.idDestinationRequested.idFocused:SetVisible(not sub_menu and selected and destination_focus)
	end

	if IsUIStyleUsingGamepad() and self.idOriginRequested:GetVisible() then
		self.idOriginRequested:SetFocus(selected and origin_focus)
		self.idOriginRequested.idFocused:SetVisible(not sub_menu and selected and (not selected_column or origin_focus))
	end
	
	XListItem.SetFocused(self, selected)
end

function PayloadRequestRow:SetSelected(selected)
	self:SetFocused(selected)
	XListItem.SetSelected(self, selected)
end

function PayloadRequestRow:OnShortcut(shortcut, source)
	local prop_meta = self.context.prop_meta
	if prop_meta and prop_meta.submenu then
		if shortcut == "ButtonA" or shortcut == "Enter" then
			self:OnMouseButtonDown(nil, "L")
			return "break"
		end
	end
	
	return XListItem.OnShortcut(self, shortcut, source)
end

function PayloadRequestRow:OnMouseButtonDown(pos, button)
	local result
	local prop_meta = self.context.prop_meta
	if prop_meta and prop_meta.submenu then
		if button == "L" then
			SetDialogMode(self, prop_meta.id, prop_meta)
			result = "break"
		end
	end

	return XListItem.OnMouseButtonDown(self, pos, button) or result
end

--------------------

function UIGetPayloadRequestDialogTitle(context)
	local is_elevator = IsKindOf(context.transporter, "ElevatorBase")
	if is_elevator then
		return T(13884, "TRANSPORT CARGO")
	else
		return context:GetAutoMode()
			and T(14348, "PRIORITIZE PAYLOAD") or T(13885, "EDIT PAYLOAD")
	end
end

function GetPayloadRequestModeTitle(mode, is_elevator)
	if mode == "colonists" then
		return T(13519, "COLONISTS")
	elseif mode == "prefabs" then
		return T(4068, "PREFABS")
	elseif mode == "vehicles" then
		return T(13520, "RC VEHICLES")
	end
	return is_elevator and T(13886, "CARGO") or T(4159, "PAYLOAD")
end

DefineClass.PayloadRequestHeader = {
	__parents = { "XContextControl" },
}

function PayloadRequestHeader:OnContextUpdate(context, ...)
	local transport = context.transporter
	local is_elevator = IsKindOf(transport, "ElevatorBase")
	local is_lander_rocket = IsKindOf(transport, "LanderRocketBase")
	local auto_min_mode = is_elevator and context:GetAutoMode()
	local destination_map = transport:GetCargoDestinationMap()
	local has_destination = destination_map ~= nil
	local is_priority_mode = is_lander_rocket and context:GetAutoMode()
	
	local mode = GetDialog(self):GetMode()
	self.idListTitle:SetText(GetPayloadRequestModeTitle(mode, is_elevator))
	
	local show_column_nav = context:IsTwoWayRequest() and IsUIStyleUsingGamepad()
	self.idNavColumnHintLeft:SetImage(GetPlatformSpecificImagePath("LB"))
	self.idNavColumnHintLeft:SetVisible(show_column_nav)
	if self.idNavColumnHintRight then
		self.idNavColumnHintRight:SetVisible(show_column_nav)
		self.idNavColumnHintRight:SetImage(GetPlatformSpecificImagePath("RB"))
		self.idNavColumnHintRightNoCargo:SetVisible(false)
	else
		self.idNavColumnHintRightNoCargo:SetVisible(show_column_nav)
		self.idNavColumnHintRightNoCargo:SetImage(GetPlatformSpecificImagePath("RB"))
	end

	local destination_name = transport:GetCargoDestinationDisplayName()
	local has_target = not not destination_name
	if not destination_name then
		destination_name = transport:GetDisplayName()
	end

	self.idOriginName:SetText(T{14361, "<truncate(origin,max)>", origin = transport:GetCargoOriginDisplayName(), max = is_elevator and 24 or 14})
	self.idDestinationName:SetText(T{14362, "<truncate(destination,max)>", destination = destination_name, max = has_destination and 24 or 14 })

	self.idOriginRequested:SetVisible(IsKindOf(transport, "ElevatorBase") or transport.city ~= MainCity)
	self.idDestinationAvailable:SetVisible(is_priority_mode or destination_map ~= nil)
	if self.idCargoName then
		self.idCargoName:SetVisible(not has_target)
		self.idCargoRequested:SetVisible(not has_target)
		self.idCargoAvailable:SetVisible(not has_target)
	end

	if auto_min_mode then
		self.idOriginRequested:SetText(T(13887, "Minimum"))
		self.idDestinationRequested:SetText(T(13887, "Minimum"))
	elseif is_priority_mode then
		self.idDestinationRequested:SetText(T(172, "Priority"))
		self.idDestinationAvailable:SetText(T(648224588253, "Current"))
	end
	self.idOriginRequested:SetText(T(274784995294, "Desired"))
	self.idDestinationRequested:SetText(T(274784995294, "Desired"))
	self.idDestinationRequested:SetVisible(IsKindOf(transport, "ElevatorBase") or destination_map.City ~= MainCity)

	XContextControl.OnContextUpdate(self, context, ...)
end
