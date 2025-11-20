-- game-specific implementations for StoryBits.lua

function OnMsg.ClassesPreprocess()
	local prop = table.find_value(StoryBit.properties, "id", "SuppressTime")
	prop.scale = "h"
	prop.name = "Suppress for (hours)"
	prop = table.find_value(StoryBit.properties, "id", "Delay")
	prop.scale = "h"
	prop.name = "Delay (hours)"
end

DefineStoryBitTrigger("Building constructed", "ConstructionComplete")
DefineStoryBitTrigger("Colonist became Youth", "ColonistBecameYouth")
DefineStoryBitTrigger("Tech researched", "TechResearchedTrigger")
DefineStoryBitTrigger("Sanity breakdown", "SanityBreakdown")

DefineStoryBitTrigger("Construction Prefab Placed", "ConstructionPrefabPlaced")
DefineStoryBitTrigger("Colonist Death", "ColonistDied")

DefineStoryBitTrigger("Rocket Manual Launch", "RocketManualLaunch")
DefineStoryBitTrigger("Rocket Landing Attempt", "RocketLandAttempt")

DefineStoryBitTrigger("Repaired", "Repaired")

DefineStoryBitTriggerMap("Cold Wave", "ColdWave")
DefineStoryBitTriggerMap("Dust Storm", "DustStorm")
DefineStoryBitTriggerMap("Meteor Storm", "MeteorStorm")

DefineStoryBitTriggerMap("Cold Wave Ended", "ColdWaveEnded")
DefineStoryBitTriggerMap("Dust Storm Ended", "DustStormEnded")
DefineStoryBitTriggerMap("Meteor Storm Ended", "MeteorStormEnded")

function IsStoryBitsDisabled()
	return g_Tutorial or IsGameRuleActive("StoryBitsDisabled") or (Platform.developer and config.DisableStoryBits)
end

function IsStoryBitObjectValid(obj)
	if obj:IsKindOf("Building") then
		return ValidateBuilding(obj)
	end
	if obj:IsKindOf("Colonist") then
		return not obj:IsDying()
	end
	if obj:IsKindOf("CObject") then
		return IsValid(obj)
	end
	return true
end

function AddStoryBitNotification(id, map, title, text, dismissable, callback)
	AddCustomOnScreenNotification(id, title, text, nil, callback, { dismissable = dismissable, priority = "CriticalBlue" }, map)
end

function RemoveStoryBitNotification(id, map)
	RemoveOnScreenNotification(id, map)
end

function WaitStoryBitPopup(title, voiced_text, text, actor, image, choices, choice_enabled, choice_extra_texts, object, map)
	local context = {
		-- we ignore 'actor' in Mars
		is_storybit = true,
		title = title,
		voiced_text = voiced_text,
		text = text,
		image = image,
		start_minimized = false,
		disallow_escape = #choices > 1,
		disabled = {},
	}
	for i, choice in ipairs(choices) do
		context["choice" .. i] = T{10551, "<choice><newline><extra_text>", choice = choices[i], extra_text = choice_extra_texts[i]}
		context.disabled[i] = not choice_enabled[i]
	end
	if IsValid(object) and IsKindOf(object, "CObject") and object:IsValidPos() and map == CurrentMap then
		ViewAndSelectObject(object)
	end
	PlayFX("UIMenuNotificationStoryBit", "start")
	return WaitPopupNotification(false, context)
end

function OnStoryBitStateActivated(storybit_state)
	local storybit_id = storybit_state.id
	local storybit = StoryBits[storybit_id]
	TelemetryStoryBitTriggered(storybit_id, storybit.Category)
end

function OnStoryBitReplyActivated(storybit_state, reply_number)
	local storybit_id = storybit_state.id
	TelemetryStoryBitReply(storybit_id, reply_number)
end

function StoryBitFormatCost(cost)
	return T{11237, "<funding(cost)>", cost = cost}
end

function StoryBitCheckCost(cost)
	return UIColony.funds:GetFunding() >= cost
end

function StoryBitPayCost(cost)
	UIColony.funds:ChangeFunding(-cost)
end

function StoryBitFormatGameTime()
	return "Sol" .. UIColony.day .. " h" .. UIColony.hour
end

----

function RemoveShuttles(city, count, idle_shuttles_first, logical_object_only)
	local k1 = idle_shuttles_first and 1 or 2
	for k=k1,2 do
		-- first pass try to remove only idle shuttles
		local infos = {}
		for _, hub in ipairs(city.labels.ShuttleHub) do
			for _, info in ipairs(hub.shuttle_infos) do
				if k > 1 or not info.shuttle_obj then
					assert(info.hub)
					infos[#infos + 1] = info
				end
			end
		end
		while count > 0 do
			local info, idx = table.rand(infos)
			if not info then
				break
			end
			table.remove(infos, idx)
			table.remove_entry(info.hub.shuttle_infos, info)
			RebuildInfopanel(info.hub)
			info.hub = false
			if not logical_object_only and IsValid(info.shuttle_obj) then
				DoneObject(info.shuttle_obj)
			end
			DoneObject(info)
			count = count - 1
			if count == 0 then
				return
			end
		end
	end
end

----

local ColonistDeathStatSols = 10
GameVar("ColonistDeathStats", {})

function OnMsg.ColonistDie(colonist, reason)
	local now = GameTime()
	local stats = ColonistDeathStats
	local stat_time = ColonistDeathStatSols * const.DayDuration
	stats[#stats + 1] = {now, reason}
	while now - stats[1][1] > stat_time do
		table.remove(stats, 1)
	end
end

function CountColonistDeaths(reasons, sols)
	sols = sols or ColonistDeathStatSols
	assert(sols <= ColonistDeathStatSols)
	local start_time = GameTime() - sols * const.DayDuration
	local stats = ColonistDeathStats
	local count = 0
	for i=#stats,1,-1 do
		local stat = stats[i]
		if stat[1] < start_time then
			break
		end
		if not reasons or reasons[stat[2]] then
			count = count + 1
		end
	end
	return count
end

function StoryBits_GetMaintenanceResourcesDropDownItems()
	local ret = GetMaintenanceResourcesDropDownItems()	
	table.insert(ret, 1, {text = T(11033, "Default maintenance"), value = "default"})
	return ret
end

local ColonistSpecializationComboList
function ColonistSpecializationCombo()
	if not ColonistSpecializationComboList then
		ColonistSpecializationComboList = table.copy(ColonistSpecializationList)
		table.insert(ColonistSpecializationComboList, 1, false)
	end
	return ColonistSpecializationComboList
end

function RoverTypesCombo()
	local list = {}
	ForEachPresetInGroup("Cargo", "Rovers", function(preset)
		list[#list + 1] = preset.id
	end)
	table.sort(list)
	table.insert(list, 1, false)
	return list
end

function GetRandomResearchableTech(field, only_discovered, include_repeatables)
	local available_techs = {}
	if field == "Breakthroughs" then
		local techs = UIColony:UpdateAvailableBreackthroughTechs()
		available_techs = table.imap(techs, "id")
	else
		local status = UIColony.tech_status
		for field_i, techs in pairs(UIColony.tech_field) do
			if field == "" or field_i == field then
				for _,tech in ipairs(techs) do
					local ts = status[tech]
					if (not only_discovered or ts.discovered) and (not ts.researched or include_repeatables and ts.repeatable) then
						available_techs[#available_techs + 1] = tech
					end
				end
			end
		end
		if #available_techs == 0 and not include_repeatables then
			return GetRandomResearchableTech(field, only_discovered, true)
		end
	end
	return table.rand(available_techs)
end

function GetRandomDiscoverableTechField()
	local fields = {}
	for name, field in pairs(TechFields) do
		if field.discoverable then
			fields[#fields + 1] = name
		end
	end
	return table.rand(fields)
end

----- display notification about story bit testing mode

function UpdateStoryBitTestingUI()
	local id = "StoryBitTesting"
	if g_StoryBitTesting then
		local title = Untranslated("Testing StoryBits")
		OnScreenNotificationPresets[id] = OnScreenNotificationPresets[id] or OnScreenNotificationPreset:new{
			title = title,
			text = Untranslated("Show Details"),
			dismissable = false,
			id = id,
			close_on_read = false,
			priority = "Critical",
			ShowVignette = true,
			VignetteImage = "UI/Onscreen/onscreen_gradient_red.tga",
			VignettePulseDuration = 2000,
		}
		AddOnScreenNotification(id, function()
			local params = {
				title = title,
				text = Untranslated("In this debug mode the events trigger more frequently with relaxed prerequisites."),
				start_minimized = false,
				choice1 = Untranslated("OK"),
				choice1_img = "UI/CommonNew/message_box_ok.tga",
				choice2 = Untranslated("Turn OFF"),
				choice2_img = "UI/CommonNew/message_box_cancel.tga",
			}
			CreateRealTimeThread(function()
				local res = WaitPopupNotification(false, params, false, terminal.desktop)
				if res == 2 then
					g_StoryBitTesting = false
					UpdateStoryBitTestingUI()
				end
			end)
		end)
	else
		RemoveOnScreenNotification(id)
	end
end

OnMsg.NewGame = UpdateStoryBitTestingUI
OnMsg.LoadGame = UpdateStoryBitTestingUI

UndefineClass('ActivateStoryBit')
DefineClass.ActivateStoryBit = {
	__parents = { "Effect", },
	properties = {
		{ id = "NoCooldown", help = "Don't activate any cooldowns for subsequent StoryBit activations", 
			editor = "bool", default = false, },
		{ id = "Id", name = "Id", help = "Id of the StoryBit to be activated", 
			editor = "choice", default = false, items = function (self) return PresetsCombo("StoryBit") end, },
		{ id = "ForcePopup", name = "Force Popup", help = "Specifying true skips the notification phase, and directly displays the popup", 
			editor = "bool", default = true, },
	},
	EditorView = Untranslated('"Activate StoryBit <Id>"'),
	Documentation = "Activates a StoryBit with the specified Id",
	NoIngameDescription = true,
}

function ActivateStoryBit:Execute(map, obj, context)
	ForceActivateStoryBit(self.Id, map, obj, self.ForcePopup and "immediate", context, self.NoCooldown)
end

function ActivateStoryBit:GetWarning()
	if not self.Id then
		return "No Id specified"
	elseif not StoryBits[self.Id] then
		return "StoryBit with this Id does not exist"
	end
end

UndefineClass('EnableRandomStoryBit')
DefineClass.EnableRandomStoryBit = {
	__parents = { "Effect", },
	properties = {
		{ id = "StoryBits", name = "Story Bits", help = "List of StoryBit ids to pick from", 
			editor = "string_list", default = {}, item_default = "", items = function (self) return PresetsCombo("StoryBit") end, },
		{ id = "Weights", name = "Weights", help = "Weights for the entries in StoryBits (default 100)", 
			editor = "number_list", default = {}, item_default = 100, items = false, },
	},
	Documentation = "Performs a weighted random on a list of story bits and enables the one that is picked (if any)",
}

function EnableRandomStoryBit:GetEditorView(...)
	local items = {}
	for i, id in ipairs(self.StoryBits) do
		local w = self.Weights[i]
		if w then
			id = id .. " (" .. w .. ")"
		end
		items[i] = id
	end
	local names_text = next(items) and table.concat(items, ", ") or "None"
	return Untranslated(string.format("Enable random event: %s", names_text))
end

function EnableRandomStoryBit:Execute(map, obj, context)
	local items = {}
	for i, id in ipairs(self.StoryBits) do
		local state = g_StoryBitStates[id]
		if not state then
			local def = StoryBits[id]
			if def and not def.Enabled then
				local w = self.Weights[i] or 100
				items[i] = {id = id, w = w}
			end
		end
	end
	local item = table.weighted_rand(items, "w")
	if not item then
		return
	end
	local storybit = StoryBits[item.id]
	StoryBitState:new{
		id = item.id,
		map = map,
		object = storybit.InheritsObject and context and context.object or nil,
		inherited_title = context and context:GetTitle() or nil,
		inherited_image = context and context:GetImage() or nil,
	}
end

function EnableRandomStoryBit:GetWarning()
	if not next(self.StoryBits) then
		return "No StoryBits to pick from "
	else
		for i, id in ipairs(self.StoryBits) do
			if not StoryBits[id] then
				return string.format("No such storybit: %s", id)
			end
		end
	end
end

