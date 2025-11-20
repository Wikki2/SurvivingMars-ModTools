if FirstLoad then
	MouseButtonImages = {
		["MouseL"] = "UI/Common/mouse_left_click.tga",
		["MouseR"] = "UI/Common/mouse_right_click.tga",
		["MouseM"] = "UI/Common/mouse_middle_click.tga",
		["MouseX1"] = "UI/Common/mouse_button_4.tga",
		["MouseX2"] = "UI/Common/mouse_button_5.tga",
		["MouseWheelFwd"] = "UI/Common/mouse_scroll_up.tga",
		["MouseWheelBack"] = "UI/Common/mouse_scroll_down.tga",
	}
	
	MouseButtonImagesInText = {
		["MouseL"] = "UI/Infopanel/left_click.tga",
		["MouseR"] = "UI/Infopanel/right_click.tga",
		["MouseM"] = "UI/Infopanel/middle_click.tga",
		["MouseX1"] = "UI/Infopanel/button_4.tga",
		["MouseX2"] = "UI/Infopanel/button_5.tga",
		["MouseWheelFwd"] = "UI/Infopanel/scroll_up.tga",
		["MouseWheelBack"] = "UI/Infopanel/scroll_down.tga",
	}

	MouseButtonNames = {
		MouseL = T(3839, "Left Mouse Button"),
		MouseR = T(3840, "Right Mouse Button"),
		MouseM = T(3841, "Middle Mouse Button"),
		MouseX1 = T(3842, "Mouse Button 4"),
		MouseX2 = T(3843, "Mouse Button 5"),
		MouseWheelFwd = T(3844, "Mouse Wheel Forward"),
		MouseWheelBack = T(3845, "Mouse Wheel Back"),
	}
	
	ForbiddenShortcutKeys = {
		Lwin = true,
		Rwin = true,
		Menu = true,
		MouseL = true,
		MouseR = true,
		MouseM = true,
		Enter = true,
	}
end

function GetShortcutText(shortcut,scale)
	local keys = SplitShortcut(shortcut)
	scale = scale or ShortcutIconScale	local texts = {}
	for _, key in ipairs(keys) do
		local img = MouseButtonImagesInText[key]
		if img then
			texts[#texts + 1] = Untranslated(string.format("<image %s %d>", img, tonumber(scale)))
			goto continue
		end
		local text = MouseButtonNames[key] or KeyNames[VKStrNamesInverse[key]]
		assert(key=="" or text, "Unknown mouse button name")		
		if not text then
			text = ""
		end
		if EmShortcutNames then
			texts[#texts + 1] = T{399372771879, "<em><name></em>", name = text}
		else
			texts[#texts + 1] = T{629765447024, "<name>", name = text}
		end
		::continue::
    end
	return table.concat(texts, "-")
end

TFormat.KeyboardAndMouseShortcutName = function(context_obj, shortcut, scale, unassigned_str, alternate)
	if not shortcut or shortcut == "" then
		return unassigned_str or T(149947595240, "not set")
	end
	local shortcut1 = shortcut
	local shortcut2 = false
	if type(shortcut)=="table" then
		shortcut1 = shortcut[1]
		shortcut2 = shortcut[2]
	end
	local text1 = shortcut1 and GetShortcutText(shortcut1,scale)
	local text2 = shortcut2 and GetShortcutText(shortcut2,scale)
	text1 = text1~="" and text1 or false
	text2 = text2~="" and text2 or false
	if text1 and not text2 then
		return text1
	elseif text2 and not text1 then
		return text2
	elseif text1 and text2 then
		if alternate then
			return text1.."/"..text2
		else
			return text1
		end
	else
		return unassigned_str
	end
end

TFormat.ShortcutName = function(context_obj,action_id,source,scale, unassigned_str, alternate)
	local shortcuts = GetShortcuts(action_id)
	if not shortcuts then return "" end
	if UseGamepadUI() and (not source or source == "gamepad") then
		return TFormat.GamepadShortcutName(context_obj, shortcuts and shortcuts[3],scale, "")
	else
		return TFormat.KeyboardAndMouseShortcutName(context_obj, shortcuts, scale, unassigned_str or T(149947595240, "not set"))
	end
end

function GetShortcuts(action_id)
	if AccountStorage and AccountStorage.Shortcuts[action_id] then
		return AccountStorage.Shortcuts[action_id]
	elseif XShortcutsTarget then
		local action = table.find_value(XShortcutsTarget.actions, "ActionId", action_id)		
		if action and (action.ActionShortcut ~= "" or action.ActionShortcut2 ~= "" or action.ActionGamepad ~= "") then
			return {action.ActionShortcut ~= "" and action.ActionShortcut, 
					  action.ActionShortcut2 ~= "" and action.ActionShortcut2, 
					  action.ActionGamepad ~= "" and action.ActionGamepad}
		end
	end
	return false
end

function GetShortcutActionById(action_id)
	local action = s_XShortcutsTargetCache[action_id]
	if not action then
		action = XShortcutsTarget and XShortcutsTarget:ActionById(action_id)
		s_XShortcutsTargetCache[action_id] = action
	end
	return action 
end