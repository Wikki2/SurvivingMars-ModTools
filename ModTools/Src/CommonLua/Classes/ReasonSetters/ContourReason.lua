MapVar("ContourReasons", false)

function SetContourReason(obj, contour, reason)
	if not IsValid(obj) then return end
	local map = ResolveMap(obj)
	if not map.ContourReasons then
		map.ContourReasons = {}
	end
	local contours = map.ContourReasons[obj]
	if not contours then
		contours = {}
		map.ContourReasons[obj] = contours
	end
	local data = contours[contour]
	if not data then
		data = { reasons = {}, objs = {} }
		contours[contour] = data
		obj:SetContourRecursive(true, contour, data.objs)
	end
	data.reasons[reason] = true
end

local function lClearContourReasonInner(map, obj, contour, reason)
	local contours = (map.ContourReasons or empty_table)[obj]
	local data = contours and contours[contour]
	if not data or not data.reasons[reason] then
		return
	end
	data.reasons[reason] = nil
	if next(data.reasons) then
		return
	end
	obj:SetContourRecursive(false, contour)
	for _, obj in ipairs(data.objs) do
		if IsValid(obj) and not IsBeingDestructed(obj) then
			obj:SetContourOuterID(false, contour)
		end
	end
	contours[contour] = nil
	if not next(contours) then
		map.ContourReasons[obj] = nil
	end
end

function ClearContourReason(obj, contour, reason)
	local map = ResolveMap(obj)
	if type(reason) == "number" then reason = tostring(reason) end -- avoid collision with array part
	if map then
		lClearContourReasonInner(map, obj, contour, reason)
	else
		assert(not IsValid(obj))
		for _, m in ipairs(LoadedMaps) do
			lClearContourReasonInner(m, obj, contour, reason)
		end
	end
end

local function lClearObjContoursReasonInner(map, obj, reason)
	local contours = (map.ContourReasons or empty_table)[obj]
	if not contours then return end
	for contour, data in pairs(contours) do
		data.reasons[reason] = nil
		if not next(data.reasons) then
			obj:SetContourRecursive(false, contour)
			for _, obj in ipairs(data.objs) do
				if IsValid(obj) and not IsBeingDestructed(obj) then
					obj:SetContourOuterID(false, contour)
				end
			end
			contours[contour] = nil
		end
	end
	if not next(contours) then
		map.ContourReasons[obj] = nil
	end
end

function ClearObjContoursReason(obj, reason)
	local map = ResolveMap(obj)
	if type(reason) == "number" then reason = tostring(reason) end -- avoid collision with array part
	if map then
		lClearObjContoursReasonInner(map, obj, reason)
	else
		assert(not IsValid(obj))
		for _, m in ipairs(LoadedMaps) do
			lClearObjContoursReasonInner(m, obj, reason)
		end
	end
end

function ClearAllContours()
	for _, map in ipairs(LoadedMaps) do
		for obj, contours in pairs(map.ContourReasons) do
			for contour, data in pairs(contours) do
				obj:SetContourRecursive(false, contour)
				for _, obji in ipairs(data.objs) do
					if IsValid(obji) and not IsBeingDestructed(obji) then
						obji:SetContourOuterID(false, contour)
					end
				end
			end
		end
		map.ContourReasons = false
	end
end

function ClearAllContoursReason(reason)
	for _, map in ipairs(LoadedMaps) do
		for obj, contours in pairs(map.ContourReasons) do
			for contour, data in pairs(contours) do
				data.reasons[reason] = nil
				if not next(data.reasons) then
					obj:SetContourRecursive(false, contour)
					for _, obji in ipairs(data.objs) do
						if IsValid(obji) and not IsBeingDestructed(obji) then
							obji:SetContourOuterID(false, contour)
						end
					end
					contours[contour] = nil
				end
			end
			if not next(contours) then
				map.ContourReasons[obj] = nil
			end
		end
	end
end

function ValidateAllContours()
	for _, map in ipairs(LoadedMaps) do
		for obj, contours in pairs(map.ContourReasons) do
			if not IsValid(obj) then
				map.ContourReasons[obj] = nil
				for contour, data in pairs(contours) do
					for _, obj in ipairs(data.objs) do
						if IsValid(obj) and not IsBeingDestructed(obj) then
							obj:SetContourOuterID(false, contour)
						end
					end
				end
			else
				for contour, data in pairs(contours) do
					table.validate(data.objs)
				end
			end
		end
	end
end

function OnMsg.LoadGame()
	ValidateAllContours()
end

function OnMsg.SaveGameStart()
	ValidateAllContours()
end