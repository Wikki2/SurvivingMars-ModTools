local find = table.find
local findfirst = table.findfirst
local find_value = table.find_value
local remove = table.remove
local remove_value = table.remove_value
local create_add = table.create_add
local MulDivRound = MulDivRound

if FirstLoad then
	ObjectUIAttachData = false
	AttachedUIDisplayMode = "Gameplay"
	g_DesktopBox = false
	g_ObjectToAttachedWindows = false
	g_ObjectToAttachedData = false
end

local function InitAttachedUITables()
	-- make sure no attached windows are getting updated after a map change
	CloseDialog("ObjectsUIAttachDialog")
	ObjectUIAttachData = {}
	g_ObjectToAttachedWindows = setmetatable({}, weak_keys_meta)
	g_ObjectToAttachedData = setmetatable({}, weak_keys_meta)
end

OnMsg.CurrentMapChange = InitAttachedUITables
OnMsg.LoadGame = InitAttachedUITables

local function RecalcDesktopBox(pt)
	pt = pt or UIL.GetScreenSize()
	local offset = 200
	g_DesktopBox = sizebox(-offset, -offset, pt:x() + 2 * offset, pt:y() + 2 * offset)
end

function OnMsg.SystemSize(pt)
	RecalcDesktopBox(pt)
end

DefineClass.ObjectsUIAttachDialog = {
	__parents = { "XDrawCacheDialog" },
	FocusOnOpen = "",
	ZOrder = 0,
	UseClipBox = false,
}

function ObjectsUIAttachDialog:Init()
	local cursor_text = XText:new({
		Id = "idCursorText",
		HAlign = "left",
		VAlign = "top",
		ZOrder = 10,
		Margins = box(30,30,0,0),
		Clip = false,
		TextStyle = "UIAttachCursorText",
		Translate = true,
		HideOnEmpty = true,
		UseClipBox = false,
	}, self)
	cursor_text:SetVisible(false)
end

function ObjectsUIAttachDialog:Open(...)
	XDrawCacheDialog.Open(self, ...)
	self:StartVisibilityThread()
end

function IsVisibleInAttachedUIDisplayMode(data)
	-- if there is no data, we can not say whether this should be hidden
	if not data then return true end
	local current_mode = AttachedUIDisplayMode
	local mode = data.attach_ui_mode or "Gameplay"
	-- Any means always visible
	if type(mode) == "table" then
		return find(mode, current_mode) or find(mode, "Any")
	else
		return mode == current_mode or mode == "Any"
	end
end

function ObjectsUIAttachDialog:StartVisibilityThread()
	self:DeleteThread("visibility_thread")
	self:CreateThread("visibility_thread", function()
		while true do
			Sleep(100)
			local cam_pos = camera.GetPos()
			local presets = Presets.AttachedUIPreset.Default
			for obj, windows in pairs(g_ObjectToAttachedWindows) do
				for _, win in ipairs(windows) do
					local data = windows[win]
					local visible = data.visible and IsVisibleInAttachedUIDisplayMode(data)
					local valid = IsValidPos(obj)
					if visible and valid then
						if obj.hide_attached_ui_when_transparent then
							visible = obj:GetOpacity() ~= 0
						end
						if visible then
							local spot = data and data.spot
							spot = spot and obj:HasSpot(spot) and spot or "Origin"
							local x, y, z = obj:GetSpotPosXYZ(obj:GetSpotBeginIndex(spot))
							if z and not data.visible_outside_screen then
								local front, sx, sy = GameToScreenXY(x, y, z)
								visible = front and g_DesktopBox:Point2DInside(sx, sy)
							end
							if visible and cam_pos:IsValid() then
								local modifier = find_value(win.modifiers, "id", "attached_ui")
								local dist = modifier and modifier.max_cam_dist_m
								local cam_dist = cam_pos:Dist(x, y, z)
								visible = not dist or dist*guim >= cam_dist
								if not data.keep_original_zorder then
									win.ZOrder = -cam_dist -- skip window invalidation by setting this directly instead of calling :SetZOrder
								end
							end
						end
					end
					win:SetVisible(visible)
					if visible and valid and PropObjHasMember(obj, "SetInViewUIInteractionBox") then
						local preset = presets[data.template]
						obj:SetInViewUIInteractionBox(win, data.spot, preset and preset.zoom)
					end
				end
			end
			self:SortChildren()
		end
	end)
end

function ObjectsUIAttachDialog:UpdateMeasure(max_width, max_height)
	-- skip some logic we don't need; the general logic called InvalidateLayout, triggering XTexts:UpdateMeasure which is slow
	self.last_max_width = max_width
	self.last_max_height = max_height
	if not self.measure_update then return end
	
	self.measure_update = false
	for _, win in ipairs(self) do
		win:UpdateMeasure(max_width, max_height)
	end
	self.measure_width = max_width
	self.measure_height = max_height
end

function SetAttachedUIDisplayMode(mode)
	AttachedUIDisplayMode = mode
end

local function get_align_margins(win, halign, valign)
	-- aligns to top left by default
	local offset_x, offset_y = 0, 0
	if win.attach_offset then
		offset_x, offset_y = win.attach_offset:xy()
	end
	-- right
	local margin_left = offset_x
	-- top
	local margin_top = (MulDivRound(-win.content_box:sizey(), 1000, win.scale:y()) - offset_y) + 1
	
	if valign == "center" then
		margin_top = MulDivRound(-win.content_box:sizey(), 1000, 2 * win.scale:y())
	elseif valign == "bottom" then
		margin_top = offset_y
	end
	
	if halign == "left" then
		margin_left = (MulDivRound(-win.content_box:sizex(), 1000, win.scale:x()) - offset_x) + 1
	elseif halign == "center" then
		margin_left = MulDivRound(-win.content_box:sizex(), 1000, 2 * win.scale:x())
	end
	
	return box(margin_left, margin_top, 0, 0)
end

local box0 = box(0, 0, 0, 0)
local function AttachUIToObject(obj, params)
	if (not IsValid(obj) and obj ~= "mouse" and obj ~= "gamepad") or not params.template then return end
	local win_parent = params.win_parent or GetDialog("ObjectsUIAttachDialog")
	local spot = params.spot
	spot = spot and IsValid(obj) and obj:HasSpot(spot) and spot or "Origin"
	local win = XTemplateSpawn(params.template, win_parent, params.context)
	if not win then return end
	win:SetVisible(false)
	g_ObjectToAttachedWindows[obj] = create_add(g_ObjectToAttachedWindows[obj], win)
	g_ObjectToAttachedWindows[obj][win] = params
	g_ObjectToAttachedData[obj] = create_add(g_ObjectToAttachedData[obj], params)
	local old_OnLayoutComplete = win.OnLayoutComplete
	win.OnLayoutComplete = function(self)
		old_OnLayoutComplete(self)
		if self.box ~= box0 then
			local idx = findfirst(ObjectUIAttachData[obj], function(idx, item, params)
				return item.template == params.template and item.spot == params.spot
			end, params)
			if (IsValid(obj) or obj == "mouse" or obj == "gamepad") and idx then
				local halign = self.attach_halign
				local valign = self.attach_valign
				self:SetMargins(get_align_margins(self, self.attach_halign, self.attach_valign))
			elseif self.window_state ~= "destroying" then
				if idx then
					remove(ObjectUIAttachData[obj], idx)
					if #ObjectUIAttachData[obj] == 0 then
						ObjectUIAttachData[obj] = nil
					end
				end
				local data = g_ObjectToAttachedWindows[obj]
				if data then
					remove_value(data, win)
					data[win] = nil
				end
				self:delete()
			end
		end
	end
	local preset = Presets.AttachedUIPreset.Default[params.template]
	win:AddDynamicPosModifier({
		id = "attached_ui",
		target = obj,
		spot_type = IsValid(obj) and EntitySpots[spot],
		zoom = preset and preset.zoom,
		zoom_min_scale = preset and preset.zoom and preset.zoom_min_scale,
		zoom_max_scale = preset and preset.zoom and preset.zoom_max_scale,
		max_cam_dist_m = preset and preset.max_cam_dist_m,
		visible = ShouldAttachedUIToObjectBeVisible(obj, params.template),
		faceTargetOffScreen = params.faceTargetOffScreen,
	})
	win:Open()
	return win
end

function AttachUIResolvePriority(obj)
	local data = ObjectUIAttachData[obj] or empty_table
	local max_priority = min_int
	local params
	for _, row in ipairs(data) do
		local current_priority = row.priority or 0
		if current_priority >= max_priority and IsVisibleInAttachedUIDisplayMode(row) then
			if current_priority > max_priority then
				-- new highest priority so start a new list
				max_priority = current_priority
				params = {row}
			else
				-- same as highest priority so add to the list
				params[#params + 1] = row
			end
		end
	end
	if not table.equal_values(g_ObjectToAttachedData[obj], params) then
		local windows = g_ObjectToAttachedWindows[obj]
		if windows then
			local data = g_ObjectToAttachedData[obj]
			-- only delete the ones no longer needed, keep the rest
			for i = #windows, 1, -1 do
				local win = windows[i]
				local row = windows[win]
				local required = find(params, row)
				if win.window_state ~= "destroying" and not required then
					win:delete()
					windows[win] = nil
					remove(windows, i)
					remove_value(data, row)
				elseif required then
					-- don't show it a second time
					remove_value(params, row)
				end
			end
			if #windows <= 0 then
				g_ObjectToAttachedWindows[obj] = nil
			end
			if #data <= 0 then
				g_ObjectToAttachedData[obj] = nil
			end
		end
		for _, row in ipairs(params) do
			AttachUIToObject(obj, row)
		end
	end
end

function GetAttachedUIsToObject(obj)
	return g_ObjectToAttachedWindows[obj]
end

-- returns the object, the attached UI, and the attached UI data/parameters, from any child window of the attached UI
function GetAttachedUIInfo(win)
	while win and win.parent and win.parent ~= Dialogs.ObjectsUIAttachDialog do
		win = win.parent
	end
	if win and win.parent then
		local attached_ui = win
		for obj, data in pairs(g_ObjectToAttachedWindows) do
			if table.find(data, attached_ui) then
				return obj, attached_ui, data[attached_ui]
			end
		end
	end
end

function UpdateAttachedUIPriorities(obj)
	if obj then
		AttachUIResolvePriority(obj)
	else
		for obj, data in pairs(ObjectUIAttachData) do
			AttachUIResolvePriority(obj)
		end
	end
end

ShouldAttachedUIToObjectBeVisible = return_true

function GetAttachedUIDataFromObject(obj, template, spot)
	if not obj or not ObjectUIAttachData then return end
	local data = ObjectUIAttachData[obj]
	if not data then return end
	local idx = findfirst(data, function(idx, item, template, spot)
		return item.template == template and (not spot or item.spot == spot)
	end, template, spot)
	return idx and data[idx], idx
end

function AddAttachedUIToObject(obj, template, spot, context, win_parent, params)
	local preset = table.get(Presets, "AttachedUIPreset", "Default", template) or AttachedUIPreset
	local priority = preset.SortKey
	assert(priority, string.format("Template %s has no corresponding entry with priority in AttachedUIPreset.Default", template))
	local data = ObjectUIAttachData[obj] or {}
	local idx = findfirst(data, function(idx, item, template, spot)
		return item.template == template and (not spot or item.spot == spot)
	end, template, spot)
	if idx then
		return -- can't attach same template twice on the same spot
	end
	local new_data = {
		template = template,
		spot = spot,
		priority = priority,
		context = context,
		win_parent = win_parent,
		attach_ui_mode = preset.attach_ui_modes,
		zoom = preset.zoom,
		visible = ShouldAttachedUIToObjectBeVisible(obj, template),
	}
	table.set_defaults(new_data, params)
	data[#data + 1] = new_data
	ObjectUIAttachData[obj] = data
	AttachUIResolvePriority(obj)
end

function RemoveAttachedUIToObject(obj, template, spot)
	local data = ObjectUIAttachData and ObjectUIAttachData[obj]
	if not data then return end
	local idx = findfirst(data, function(idx, item, template, spot)
		return item.template == template and (not spot or item.spot == spot)
	end, template, spot)
	if idx then
		remove(data, idx)
		if #data == 0 then
			ObjectUIAttachData[obj] = nil
		end
		AttachUIResolvePriority(obj)
	end
end

function RemoveAllAttachedUIsToObject(obj)
	if not g_ObjectToAttachedWindows then return end
	for _, win in ipairs(g_ObjectToAttachedWindows[obj]) do
		if win and win.window_state ~= "destroying" then
			win:delete()
		end
	end
	g_ObjectToAttachedWindows[obj] = nil
	g_ObjectToAttachedData[obj] = nil
	ObjectUIAttachData[obj] = nil
end

function SetAttachedUITemplatesVisible(visible, templates_set)
	for obj, data in pairs(ObjectUIAttachData) do
		for _, row in ipairs(data) do
			if templates_set[row.template] then
				row.visible = visible
			end
		end
	end
end

function GetAttachedUIFromScreen(classname, screen_pos)
	local dlg, attached_to
	for obj, windows in pairs(g_ObjectToAttachedWindows) do
		for _, win in ipairs(windows) do
			if win.visible and (not classname or IsKindOf(win, classname)) then
				if win:PointInWindow(win:GetInterpolatedPoint(screen_pos)) then
					if not dlg or IsCloser2D(camera.GetEye(), obj, attached_to) then
						dlg = win
						attached_to = obj
					end
				end
			end
		end
	end
	return dlg, attached_to
end

function InitObjectsUIAttachDialog()
	if not HasGameLogic(CurrentMap) then return end
	
	OpenDialog("ObjectsUIAttachDialog", GetInGameInterface())
	UpdateAttachedUIPriorities()
	
	Msg("InitObjectsUIAttach")
end


----- UI

local function SetResolveScrollMousePosRecursive(win, root)
	for _, win in ipairs(win) do
		SetResolveScrollMousePosRecursive(win, root)
	end
	if IsKindOf(win, "XScrollControl") then
		win.ResolveScrollMousePos = function(scroll, pt)
			return root:GetInterpolatedPoint(pt)
		end
	end
	if IsKindOf(win, "XContentTemplate") and not win.ResolveScrollMousePosSet then
		-- make sure scrolls inside XContentTemplate can resolve their mouse pos if attached
		local old_RespawnContent = win.RespawnContent
		win.RespawnContent = function(self, ...)
			old_RespawnContent(self, ...)
			SetResolveScrollMousePosRecursive(self, root)
		end
		win.ResolveScrollMousePosSet = true
	end
end

if FirstLoad then
	NextDynamicModifierWatchBoxHandle = 0
end

DefineClass.AttachedUIWindow = {
	__parents = { "XDrawCacheDialog" },
	
	VAlign = "center",
	HAlign = "center",
	UseClipBox = false,
	RolloverDrawOnTop = true,
	ContextUpdateOnOpen = true,
	FocusOnOpen = "",
	
	attach_offset = false, -- additional margins to be added to the attach position of the window
	watch_box_handle = false,
	visual_box = false,
	interpolation_pt = false,
}

function AttachedUIWindow:Open(...)
	XDrawCacheDialog.Open(self, ...)
	if not self:FindModifier("attached_ui") then return end
	
	-- override alignments because the system assumes top-left for correct positioning
	-- the provided alignment are used to align the UI to the object's spot, instead
	-- see AttachUIToObject and get_align_margins
	self.attach_valign = self.VAlign
	self.attach_halign = self.HAlign
	self.VAlign = "top"
	self.HAlign = "left"

	SetResolveScrollMousePosRecursive(self, self)

	self.watch_box_handle = NextDynamicModifierWatchBoxHandle
	self.visual_box = box()
	self.interpolation_pt = point()
	NextDynamicModifierWatchBoxHandle = NextDynamicModifierWatchBoxHandle + 1
end

function AttachedUIWindow:GetVisualBox()
	if not self.watch_box_handle then return end
	return UIL.GetWatchBox(self.watch_box_handle, self.visual_box)
end

function AttachedUIWindow:GetInterpolatedPoint(pt, screen_to_interp, apply_to_point)
	local interpolatedBox = self:GetVisualBox()
	if not interpolatedBox then
		return pt
	end
	
	local iminx, iminy = interpolatedBox:minxyz()
	local bminx, bminy
	if self.Dock == "ignore" then
		-- windows with dock ignore set their own boxes
		bminx, bminy = self.box:minxyz()
	else
		bminx, bminy = self:GetEffectiveMargins()
	end
	
	local box_size_x, box_size_y = self.box:sizexyz()
	local interp_size_x, interp_size_y = interpolatedBox:sizexyz()
	
	local x, y = pt:xy()
	local result_x = x
	local result_y = y

	if not apply_to_point then pt = self.interpolation_pt end
	if screen_to_interp then
		result_x = x - bminx
		result_y = y - bminy
		
		if box_size_x ~= 0 then
			result_x = MulDivRound(result_x, interp_size_x, box_size_x)
		end
		if box_size_y ~= 0 then
			result_y = MulDivRound(result_y, interp_size_y, box_size_y)
		end
	
		result_x = result_x + iminx
		result_y = result_y + iminy
	else -- interp_to_screen
		result_x = x - iminx
		result_y = y - iminy
		
		if interp_size_x ~= 0 then
			result_x = MulDivRound(result_x, box_size_x, interp_size_x)
		end
		if interp_size_y ~= 0 then
			result_y = MulDivRound(result_y, box_size_y, interp_size_y)
		end
	
		result_x = result_x + bminx
		result_y = result_y + bminy
	end
	
	pt:InplaceSet(result_x, result_y)
	return pt
end

local mouseEvents = { "MouseInWindow", "GetMouseTarget", "OnMouseButtonUp", "OnMouseButtonDown", "OnMouseWheelBack", "OnMouseWheelForward", "OnMousePos" }

for i, event in ipairs(mouseEvents) do
	AttachedUIWindow[event] = function(self, pt, ...)
		if self.visible and not self.outside_parent and self.window_state ~= "destroying" then
			return XWindow[event](self, self:GetInterpolatedPoint(pt), ...)
		end
	end
end

function AttachedUIWindow:DrawContent(...)
	if self.watch_box_handle then
		UIL.SetWatchBox(self.watch_box_handle, self.box)
	end
	return XDrawCacheDialog.DrawContent(self, ...)
end

----- Developer

if Platform.developer then

function GetAttachedUIsFor(obj)
	local result
	for _, win in ipairs(GetDialog("ObjectsUIAttachDialog")) do
		if ResolvePropObj(win.context) == obj then
			result = create_add(result, win)
		end
	end
	return result, #result
end

end