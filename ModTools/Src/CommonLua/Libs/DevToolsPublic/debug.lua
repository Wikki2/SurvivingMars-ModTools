if FirstLoad then
	s_ShowGossipMatch = false
	dbg_color = false
	dbg_objects = false
end

function DbgClearColors()
	for obj in pairs(dbg_color) do
		if IsValid(obj) then
			ClearColorModifierReason(obj, "DbgColor")
		end
	end
	dbg_color = false
end

function DbgSetColor(obj, color)
	if not IsValid(obj) then return end
	if not color then
		if dbg_color then dbg_color[obj] = nil end
		ClearColorModifierReason(obj, "DbgColor")
	else
		dbg_color = table.create_set(dbg_color, obj, true)
		SetColorModifierReason(obj, "DbgColor", color, 1000)
	end
end

function DbgClearObjs()
	DoneObjects(dbg_objects)
	dbg_objects = false
end

function DbgAddObj(obj)
	dbg_objects = table.create_add_unique(dbg_objects, obj)
end

function OnMsg.SaveGameStart()
	-- avoid saving temp changes
	DbgClearColors()
	DbgClearObjs()
end

if FirstLoad then
	DbgClearLast = false
	DbgClearMsg = false
end

function DbgClear(once)
	if DbgClearMsg then
		return
	end
	local time = RealTime()
	if once and DbgClearLast == time then
		return
	end
	DbgClearLast = time
	DbgClearVectors()
	DbgClearTexts()
	DbgClearColors()
	DbgClearObjs()
	DbgClearMsg = true
	Msg("DbgClear")
	DbgClearMsg = false
end
OnMsg.ChangeMap = DbgClear
function OnMsg.ClearScreen()
	DbgClear(true)
end

function DbgClearLists(name)
	local map = rawget(_G, name)
	if map then
		for _, objs in pairs(map) do
			DoneObjects(objs)
			if IsValid(objs) then
				DoneObject(objs)
			end
		end
		_G[name] = false
	end
end

function ShowGossip(gossip_match)
	s_ShowGossipMatch = gossip_match or false
	
	NetGossip = function(...)
		local params = table.pack(...)
		for idx, param in ipairs(params) do
			if type(param) == "string" and not utf8.IsValidString(param) then
				params[idx] = UnicodeEscapeCharactersToUtf8(param)
			end
		end
		if not s_ShowGossipMatch or string.match(s_ShowGossipMatch, params[1]) then
			print(table.unpack(params)) 
		end
	end
	
	netAllowGossip = true
end

function TracePos(o, color)
	local origSetPos = o.SetPos
	g_PosTraced[o] = color or RGB(255, 255, 255)
	o.SetPos = function(self, pos, ...)
		origSetPos(self, pos, ...)
		dbgDrawPosHistory(pos)
	end
end

g_PosTraced = rawget(_G, "g_PosTraced") or {}
function TraceCollisionOverstep(o, method)
	method = method or "GetCollisionRadius"
	local origSetPos = o.SetPos
	o.SetPos = function(self, pos, ...)
		local bad = {}
		self:MapForEach( pos, 5*guim, "Unit", 
				function(o)
					if o ~= self and not o:IsDead() and o:GetVisualDist2D(self) < self[method](self) + o[method](self) - 10 * guic then
						table.insert(bad, o)
					end
				end)
		if #bad > 0 then
			self:Trace("Overlaping", bad, GetStack(1))
			self:SetColorModifier(RGB(255, 0, 0))
			CreateGameTimeThread(function()
				Sleep(1000)
				if IsValid(self) then
					self:SetColorModifier(RGB(128, 128, 128))
				end
			end)
		end
		origSetPos(self, pos, ...)
	end
end

function dbgDrawPosHistory(pos)
	dbgOutputClear()
	for o, color in pairs(g_PosTraced) do
		local r, g, b = GetRGB(color)
		dbgDrawCircle(o:GetPos(), o:GetCollisionRadius(), RGB(r/2, g/2, b/2))
		dbgDrawArrow(o:GetVisualPos(), o:GetPos(), color)
		dbgInfo(o:GetPos(), RGB(255, 255, 255), false, o.class .. " " .. o:GetStateText())
	end
end

CameraDebugSegments = {}
CameraDebugPoints = {}

function dbgDrawCameraCollision()
	for i = 1, #CameraDebugPoints do
		DbgAddVector(CameraDebugSegments[i*2], CameraDebugSegments[i*2+1]-CameraDebugSegments[i*2], RGB(0, 255, 0))
		DbgAddVector(CameraDebugSegments[i*2], CameraDebugPoints[i]-CameraDebugSegments[i*2], RGB(0, 255, 0))
	end
end

function ShowRect(box, color, angle)
	CreateRealTimeThread(function()
		local rc = PlaceTerrainProcBox(CurrentMap, box, color)
		if angle then
			rc:SetAngle(angle)
		end
		
		Sleep(1000)
		rc:delete()
	end)
end


function ShowObj(obj)
	CreateRealTimeThread(function()
		local cm = obj:GetColorModifier()
		obj:SetColorModifier(blue)
		Sleep(1000)
		obj:SetColorModifier(cm)
	end)
end

if FirstLoad then
	showme_markers = {}
end

function ShowMe(o, color, time)
	if o == nil then
		return ClearShowMe()
	end
	if type(o) == "table" and #o == 2 then
		if IsPoint(o[1]) and terrain.IsPointInBounds(CurrentMap, o[1]) and 
			IsPoint(o[2]) and terrain.IsPointInBounds(CurrentMap, o[2]) then
			local m = Vector:new(nil, CurrentMap)
			m:Set(ValidateZ(CurrentMap, o[1]), ValidateZ(CurrentMap, o[2]), color)
			showme_markers[m] = "vector"
			o = m
		end
	elseif IsPoint(o) then
		if terrain.IsPointInBounds(CurrentMap, o) then
			local m = CreateSphereMesh(CurrentMap, 50 * guic, color or RGB(0, 255, 0))
			m:SetPos(o)
			showme_markers[m] = "point"
			if not time then
				ViewPos(o)
			end
			o = m
		end
	elseif IsValid(o) then
		showme_markers[o] = showme_markers[o] or o:GetColorModifier()
		o:SetColorModifier(color or RGB(0, 255, 0))
		local pos = o:GetVisualPos()
		if not time and terrain.IsPointInBounds(CurrentMap, pos) then
			ViewPos(pos)
		end
	else
		if not showme_markers[o] then
			showme_markers[o] = "expression"
			AddTrackerText(false, o)
		end
	end
	if time then
		CreateGameTimeThread(function(o, time)
			Sleep(time)
			local v = showme_markers[o]
			if IsValid(o) then
				if v == "point" or v == "vector" then
					DoneObject(o)
				else
					o:SetColorModifier(v)
				end
			end
			if ClearTextTrackers then
				ClearTextTrackers(o)
			end
		end, o, time)
	end
end

function ClearShowMe()
	for k, v in pairs(showme_markers) do
		if IsValid(k) then
			if v == "point" then
				DoneObject(k)
			else
				k:SetColorModifier(v)
			end
		end
	end
	if ClearTextTrackers then
		ClearTextTrackers()
	end
	showme_markers = {}
end

function ShowCircle(map, pt, r, color)
	local c = CreateCircleProcMesh(map, r * inv_guim, color or RGB(255, 255, 255))
	c:SetPos(pt:SetTerrainZ(10*guic))
	CreateGameTimeThread(function()
		Sleep(7000)
		if IsValid(c) then
			c:delete()
		end
	end)
end

function DbgShowClassHierarchy(class, filter, unique_only)
	local html = "<!DOCTYPE html><html><head><meta http-equiv='refresh' content = '0; url = %s' /></head></html>"
	local url = "http://magjac.com/graphviz-visual-editor/?dot="
	local dot = {'strict digraph { rankdir=TB'}
	local node_style = '[shape="polygon" style="filled" fillcolor="#1f77b4" fontcolor="#ffffff"]'
	local edge_style = '[fillcolor="#a6cee3" color="#1f78b4"]'
	local ignored_node_style = '[shape="polygon" style="filled" fillcolor="#7d91a0" fontcolor="#ffffff"]'
	if type(filter) == "string" then
		local member = filter
		filter = function(cls) return rawget(cls, member) ~= nil end
	end
	local queue, seen, inherited = {class}, {}, {}
	while next(queue) do
		local curr = table.remove(queue, #queue)
		if not seen[curr] then
			local curr_cls = g_Classes[curr]
			local ignored = filter and not filter(curr_cls)
			local curr_style = ignored and ignored_node_style or node_style
			table.insert(dot, string.format('"%s" %s', curr, curr_style))
			local parents = curr_cls.__parents
			for i, parent in ipairs(parents) do
				if not unique_only or not inherited[parent] then
					inherited[parent] = true
					table.insert(dot, string.format('"%s" -> "%s" %s', curr, parent, edge_style))
					table.insert(queue, parent)
				end
			end
		end
	end
	table.insert(dot, "}")
	url = url .. EncodeURL(table.concat(dot, "\n"))
	html = string.format(html, url)
	local path = ConvertToOSPath("TmpData/ClassGraph.html")
	AsyncStringToFile(path, html)
	OpenUrl(path)
end

function GetCollisionMasksLegend()
	local legend = {}
	local colors = const.ColliderColors or empty_table
	local current = hr.ShowColliders
	local disabled = {}
	local hidden = {}
	local masks = GetColliderMasks()
	local text_to_value = {}
	for name, value in pairs(masks) do
		local color = colors[value]
		if color then
			local text = string.starts_with(name, "cm") and string.sub(name, 3) or name
			table.insert(legend, {color = color, text = text, value = value})
			if (current & value) == 0 then
				disabled[text] = true
			end
			text_to_value[text] = value
			if not IsPowerOf2(value) then
				hidden[text] = true
			end
		end
	end
	table.sort(legend, function(a, b)
		local h1 = hidden[a.text] and 1 or 0
		local h2 = hidden[b.text] and 1 or 0
		if h1 == h2 then
			return a.text < b.text
		end
		return h1 < h2
	end)
	
	legend.show_checks = {
		hidden = hidden,
		disabled = disabled,
		on_check_changed = function(text, check)
			disabled[text] = not check or nil
			local mask = -1
			for text, remove in pairs(disabled) do
				if remove then
					local value = text_to_value[text]
					mask = mask & ~value
				end
			end
			hr.ShowColliders = mask
			config.ShowCollidersMask = mask
		end,
	}

	return legend
end

function GetSpotNameOverrideColor(spot_name)
	for color_match, color in pairs(const.SpotColors) do
		if string.match(spot_name, color_match) then
			return color
		end
	end
end

function GetSpotNameColor(obj, spot)
	local spot_name = obj:GetSpotName(spot)
	local color = GetSpotNameOverrideColor(spot_name)
	if color or (color == false) then
		return spot_name, color
	end

	local hash = xxhash(spot_name, obj:GetSpotAnnotation(spot), obj:GetSpotsType(spot))
	local color = RGB(hash & 0xFF, (hash >> 8) & 0xFF, (hash >> 16) & 0xFF)

	return spot_name, color
end

function GetSpotsLegend(obj, show_checks)
	local spot_seen = {}
	local legend = {}
	local spot_start, spot_end = obj:GetAllSpots(obj:GetState())
	for spot = spot_start, spot_end do
		local spot_name, color = GetSpotNameColor(obj, spot)
		if not spot_seen[spot_name] then
			spot_seen[spot_name] = true
			table.insert(legend, {color = color, text = spot_name})
		end
	end

	if show_checks then
		legend.show_checks = {disabled = {}}
		for spot, disabled in pairs(LocalStorage.SpotsDebugDisabled) do
			legend.show_checks.disabled[spot] = disabled
		end
	end
	table.sortby_field(legend, "text")

	return legend
end

function SetSpotDebugDraw(spot_name, check)
	local color = GetSpotNameOverrideColor(spot_name)
	if color ~= false then
		LocalStorage.SpotsDebugDisabled = LocalStorage.SpotsDebugDisabled or {}
		LocalStorage.SpotsDebugDisabled[spot_name] = (not check) or nil
		SaveLocalStorageDelayed(100)
		RecreateSpotsVisibility()
	end
end

function FindNearestSimilar(obj, class)
	obj = obj or SelectedObj
	if not obj then return end
	class = class or obj.class
	return obj:MapFindNearest(obj, "map", class, function(other, obj) return other ~= obj end, obj)
end
