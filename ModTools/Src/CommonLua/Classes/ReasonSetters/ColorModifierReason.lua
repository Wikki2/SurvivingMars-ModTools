local function GetColorModifierReasons()
	local reasons = {
		--{id = "reason_name", weight = default reason weight number, color = default reason color},
	}
	Msg("GatherColorModifierReasons", reasons)
	return reasons
end

ColorModifierReasons = {}
function OnMsg.Autorun()
	table.iappend(ColorModifierReasons, GetColorModifierReasons())
end

GameVar("ColorModifierReasonsData", false)
local table_find = table.find
local clrNoModifier = const.clrNoModifier
local InterpolateRGB = InterpolateRGB
local default_color_modifier = RGBA(100, 100, 100, 0)

local function __SetColorModifierReason(obj, ...)
	obj:SetColorModifierReasonRecursive(...)
end

local function __SetColorModifierReasonRecursive(obj, reason, color, weight, blend, color_data, parent_data)
	local mrt = color_data[obj]
	local orig_color
	if not mrt then
		orig_color = obj:GetColorModifier()
		mrt = { orig_color = orig_color }
		color_data[obj] = mrt
	end
	local color0 = color
	if blend then
		orig_color = orig_color or mrt.orig_color
		if orig_color ~= clrNoModifier then
			color = InterpolateRGB(orig_color, color, blend, 100)
		end
	end
	local idx = table_find(mrt, "reason", reason)
	local entry = idx and mrt[idx]
	if entry then
		entry.weight = weight
		entry.color = color
	else
		entry = { reason = reason, weight = weight, color = color }
		table.insert(mrt, entry)
	end
	table.stable_sort(mrt, function(a, b)
		return a.weight < b.weight
	end)
	obj:SetColorModifier(mrt[#mrt].color)

	if parent_data then
		local children = parent_data.children
		if children then
			children[obj] = true
		else
			parent_data.children = setmetatable({[obj] = true}, weak_keys_meta)
		end
	else
		parent_data = mrt
	end
	
	obj:ForEachAttach(__SetColorModifierReason, reason, color0, weight, blend, color_data, parent_data)
end

CObject.SetColorModifierReasonRecursive = __SetColorModifierReasonRecursive -- a method in order to stub it if necessary

function SetColorModifierReason(obj, reason, color, weight, blend)
	assert(reason)
	if not reason then
		return
	end
	
	if not color or not weight then
		local reasons = ColorModifierReasons
		local idx = table_find(reasons, "id", reason)
		local rdata = idx and reasons[idx] or false
		color = color or rdata and rdata.color
		if not color then
			printf("[WARNING] SetColorModifierReason no color! reason %s, color %s, weight %s", reason, tostring(color), tostring(weight))
			return
		end
		weight = weight or rdata and rdata.weight or const.DefaultColorModWeight or 100
	end
	
	local color_data = ColorModifierReasonsData
	if not color_data then
		color_data = {}
		ColorModifierReasonsData = color_data 
	end
	
	return __SetColorModifierReason(obj, reason, color, weight, blend, color_data)
end

function SetOrigColorModifier(obj, color)
	local data = ColorModifierReasonsData
	local mrt = data and data[obj]
	if not mrt then
		obj:SetColorModifier(color)
	else
		mrt.orig_color = color
		for child in pairs(mrt.children) do
			SetOrigColorModifier(child, color)
		end
	end
end

function GetOrigColorModifier(obj)
	local modifier = obj:GetColorModifier()
	return modifier == default_color_modifier and table.get(ColorModifierReasonsData, obj, "orig_color") or modifier
end

function ValidateColorReasons()
	table.validate_map(ColorModifierReasonsData)
end

function ClearColorModifierReason(obj, reason, skip_color_change, parent_data)	
	assert(reason)
	if not reason then
		return
	end
	local data = ColorModifierReasonsData
	local mrt = data and data[obj]
	if not mrt then
		return
	end
	if not IsValid(obj) then
		data[obj] = nil
		return
	end
	local idx = table_find(mrt, "reason", reason)
	if not idx then
		return
	end
	local update = idx == #mrt
	table.remove(mrt, idx)
	if #mrt == 0 then
		data[obj] = nil
		if not next(data) then
			ColorModifierReasonsData = false
		end
	end
	if update and not skip_color_change then
		local active = mrt[#mrt]
		local color = active and active.color or mrt.orig_color or const.clrNoModifier
		obj:SetColorModifier(color)
	end
	if parent_data then
		return
	end
	for child in pairs(mrt.children) do
		ClearColorModifierReason(child, reason, skip_color_change, mrt)
	end
end

function ClearColorModifierReasons(obj)
	local data = ColorModifierReasonsData
	local mrt = data and data[obj]
	if not mrt then
		return
	end
	if IsValid(obj) then
		obj:SetColorModifier(mrt.orig_color or const.clrNoModifier)
		for child in pairs(mrt.children) do
			ClearColorModifierReasons(child)
		end
	end
	data[obj] = nil
end

function ClearAllColorModifierReason(reason)
	for obj in pairs(ColorModifierReasonsData) do
		ClearColorModifierReason(obj, reason, nil, true)
	end
end
		

OnMsg.SaveGameStart = ValidateColorReasons
OnMsg.PostLoadGame = ValidateColorReasons
OnMsg.PostDoneMap = ValidateColorReasons
	
----

MapVar("InvisibleReasons", {}, weak_keys_meta)

local efVisible = const.efVisible

function SetInvisibleReason(obj, reason)
	local invisible_reasons = Maps[obj].InvisibleReasons
	local obj_reasons = invisible_reasons[obj]
	if obj_reasons then
		obj_reasons[reason] = true
		return
	end
	invisible_reasons[obj] = { [reason] = true }
	obj:ClearHierarchyEnumFlags(efVisible)
end

function ClearInvisibleReason(obj, reason)
	local invisible_reasons = Maps[obj].InvisibleReasons
	local obj_reasons = invisible_reasons[obj]
	if not obj_reasons or not obj_reasons[reason] then
		return
	end
	obj_reasons[reason] = nil
	if next(obj_reasons) then
		return
	end
	invisible_reasons[obj] = nil
	obj:SetHierarchyEnumFlags(efVisible)
end

function ClearInvisibleReasons(obj)
	local invisible_reasons = Maps[obj].InvisibleReasons
	if not invisible_reasons[obj] then
		return
	end
	invisible_reasons[obj] = nil
	obj:SetHierarchyEnumFlags(efVisible)
end

----