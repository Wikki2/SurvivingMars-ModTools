GameVar("OpacityReasons", {}) -- reason to obj to opacity
GameVar("OriginalOpacity", {}) -- obj to opacity
GameVar("OpacityRelatedObjs", {}) -- keep all child objects affected

local IsValid = IsValid
local gofSolidShadow = const.gofSolidShadow

local Min = Min

local function __SetOpacityReasonRecursve(obj, ...)
	obj:SetOpacityReasonRecursve(...)
end

-- a method in order to stub it if necessary:
function CObject:SetOpacityReasonRecursve(reason, opacity, time, data, original, reasons, objs)
	local current_opacity = original[self]
	if current_opacity then
		for reasoni, datai in pairs(reasons) do
			if reasoni ~= reason then
				current_opacity = Min(current_opacity, datai[self])
			end
		end
	else
		current_opacity = self:GetOpacity()
		original[self] = current_opacity
	end
	data[self] = opacity
	objs[self] = true
	if current_opacity > opacity then
		self:SetOpacity(opacity, time)
	end
	return self:ForEachAttach(__SetOpacityReasonRecursve, reason, opacity, time, data, original, reasons, objs)
end

-- Will only reduce the opacity (to avoid managing weights)
function SetOpacityReason(obj, reason, opacity, time)
	if not IsValid(obj) or opacity == 100 then
		return
	end
	opacity = opacity or 0
	time = time or 0
	reason = reason or ""
	local reasons, original, related = OpacityReasons, OriginalOpacity, OpacityRelatedObjs
	local data = reasons[reason]
	if not data then
		data = {}
		reasons[reason] = data 
	end
	local objs = related[obj]
	if not objs then
		objs = {}
		related[obj] = objs 
	end
	return __SetOpacityReasonRecursve(obj, reason, opacity, time, data, original, reasons, objs)
end

__ClearOpacityReason = function(obj, reason, time, data, original, reasons)
	if not data[obj] then
		return
	end
	data[obj] = nil
	if not IsValid(obj) then
		original[obj] = nil
		return
	end
	local new_opacity
	for reasoni, datai in pairs(reasons) do
		new_opacity = Min(new_opacity, datai[obj])
	end
	local orig_opacity = original[obj] or 100
	if not new_opacity then
		original[obj] = nil
	end
	new_opacity = Min(new_opacity, orig_opacity)
	obj:SetOpacity(new_opacity, time)
end

function ClearOpacityReason(obj, reason, time)	
	reason = reason or ""
	local reasons = OpacityReasons
	local data = reasons[reason]
	if not data then
		return
	end
	time = time or 0
	local original, related = OriginalOpacity, OpacityRelatedObjs
	__ClearOpacityReason(obj, reason, time, data, original, reasons)
	for obji in pairs(related[obj]) do
		__ClearOpacityReason(obji, reason, time, data, original, reasons)
	end
	if not original[obj] then
		related[obj] = nil
	end
end

function ClearOpacityReasons(obj, time)
	for reason, data in pairs(OpacityReasons) do
		ClearOpacityReason(obj, reason, time)
	end
end

function RemoveOpacityReason(reason, time)
	for obj in pairs(OpacityReasons[reason]) do
		ClearOpacityReason(obj, reason, time)	
	end
end

function ValidateOpacityReasons()
	local validate_map = table.validate_map
	local IsValid = IsValid
	for obj, objs in pairs(OpacityRelatedObjs) do
		validate_map(objs)
		if not IsValid(obj) then
			ClearOpacityReasons(obj)
		end
	end
	for reason, data in pairs(OpacityReasons) do
		validate_map(data)
	end
	validate_map(OriginalOpacity)
end

OnMsg.SaveGameStart = ValidateOpacityReasons
OnMsg.PostLoadGame = ValidateOpacityReasons
OnMsg.PostDoneMap = ValidateOpacityReasons
