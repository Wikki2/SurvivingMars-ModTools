XEditorPasteFuncs = {}

function editor.SelectByClass(...)
	editor.ClearSel()
	editor.AddToSel(CurrentMap:MapGet("map", ...) or empty_table)
end

function ToggleEnterExitEditor()
	CreateRealTimeThread(function()
		while IsChangingMap() or IsEditorSaving() do
			WaitChangeMapDone()
			if IsEditorSaving() then
				WaitMsg("SaveMapDone")
			end
		end
		if not CurrentMap then
			print("There is no map loaded")
			return
		end
		if IsEditorActive() then
			if editor.IsModdingEditor() then
				editor.StopModdingEditor()
			else
				EditorDeactivate()
			end
		else
			if config.ModdingToolsInUserMode then
				editor.StartModdingEditor(nil, CurrentMapName)
			else
				EditorActivate()
			end
		end
	end)	
end

function EditorViewMapObject(obj, dist, selection)
	local la = IsValid(obj) and obj:GetVisualPos() or InvalidPos()
	if la == InvalidPos() then
		return
	end
	if not cameraMax.IsActive() then cameraMax.Activate(1) end
	local cur_pos, cur_la = cameraMax.GetPosLookAt()
	if cur_la == cur_pos then
		-- cam not initialized
		cur_pos = cur_la - point(guim, guim, guim)
	end
	la = la:SetTerrainZ(obj)
	local pos = la - SetLen(cur_la - cur_pos, (dist or 40*guim) + obj:GetRadius())
	cameraMax.SetCamera(pos, la, 200, "Sin in/out")
	
	if selection then
		editor.ClearSel()
		editor.AddToSel{obj}
		OpenGedGameObjectEditor(editor.GetSel())
	end
end

local objs
function OnMsg.DoneMap()
	objs = nil
end
function _OpenGedGameObjectEditorInGame(reopen_only)
	if not g_GedObjectEditor then
		g_GedObjectEditor = OpenGedApp("GedObjectEditor", objs, { WarningsUpdateRoot = "root" }) or false
	else
		g_GedObjectEditor:UnbindObjs("root")
		if not reopen_only then
			g_GedObjectEditor:Call("rfnApp", "Activate")
		end
		g_GedObjectEditor:BindObj("root", objs)
	end
	g_GedObjectEditor:SelectAll("root")
	objs = nil
end

function OpenGedGameObjectEditorInGame(obj, reopen_only)
	if not obj or not g_GedObjectEditor and reopen_only then return end
	objs = table.create_add_unique(objs, obj)
	DelayedCall(CurrentMap, 0, _OpenGedGameObjectEditorInGame, reopen_only)
end
	
function CObject:AsyncCheatProperties()
	OpenGedGameObjectEditorInGame(self)
end

function OnMsg.SelectedObjChange(obj)
	OpenGedGameObjectEditorInGame(obj, "reopen_only")
end

function EditorWaitViewMapObjectByHandle(handle, map, ged)
	if GetMapName() ~= map then
		if ged then
			local answer = ged:WaitQuestion("Change map required!", string.format("Change map to %s?", map))
			if answer ~= "ok" then
				return
			end
		end
		CloseMenuDialogs()
		ChangeMap(map)
		StoreLastLoadedMap()
	end
	EditorActivate()
	WaitNextFrame()
	local obj = HandleToObject[handle]
	if not IsValid(obj) then
		print("ERROR: no such object")
		return
	end
	editor.ChangeSelWithUndoRedo({obj})
	EditorViewMapObject(obj)
end

----

if FirstLoad then
	g_GedSingleObjectPropEditor = false
end

function OpenGedSingleObjectPropEditor(obj, reopen_only)
	if not obj then return end
	CreateRealTimeThread(function()
		if not g_GedSingleObjectPropEditor and reopen_only then
			return
		end
		if not g_GedSingleObjectPropEditor then
			g_GedSingleObjectPropEditor = OpenGedApp("GedSingleObjectPropEditor", obj) or false
		else
			g_GedSingleObjectPropEditor:UnbindObjs("root")
			g_GedSingleObjectPropEditor:Call("rfnApp", "Activate")
			g_GedSingleObjectPropEditor:BindObj("root", obj)
		end
	end)
end

function OnMsg.GedClosing(ged_id)
	if g_GedSingleObjectPropEditor and g_GedSingleObjectPropEditor.ged_id == ged_id then
		g_GedSingleObjectPropEditor = false
	end
end

----

-- Grounds all selected objects.
-- If *relative* is true, grounds only the lowest one and then sets the rest of them relative to it
function editor.ResetZ(relative)
	local sel = editor.GetSel()
	if #sel < 1 then
		return
	end

	
	local min_z_ground = false
	local min_z_air = false
	local min_idx = false

	if relative then
		-- Get the lowest of all objects and where it will be grounded
		for i = 1, #sel do
			local obj = sel[i]
			
			local _, _, pos_z = obj:GetVisualPosXYZ()
			
			if not min_z_air or min_z_air > pos_z then
				min_z_air = pos_z
				min_idx = i
			end
		end

		if min_idx then
			local obj = sel[min_idx]

			local pos = obj:GetVisualPos2D()
			local o, z = GetWalkableObject(obj, pos)
			if o ~= nil and not IsFlagSet( obj:GetEnumFlags(), const.efWalkable ) then
				min_z_ground = z
			else
				min_z_ground = terrain.GetSurfaceHeight(obj, pos)
			end
		end
	end

	SuspendPassEditsForEditOp()
	XEditorUndo:BeginOp{ objects = sel, name = "Snap to terrain" }
	for i = 1, #sel do	
		local obj = sel[i]
		
		local pos = obj:GetVisualPos()
		local pos_z = pos:z()
		pos = pos:SetInvalidZ()
		local o, z = GetWalkableObject(obj, pos)

		if o ~= nil and not IsFlagSet( obj:GetEnumFlags(), const.efWalkable ) then
			if relative and min_z_air and min_z_ground then
				pos = point( pos:x(), pos:y(), pos_z - min_z_air + min_z_ground)
			else
				pos = point( pos:x(), pos:y())
			end
		elseif relative and min_z_air and min_z_ground then
			pos = point( pos:x(), pos:y(), pos_z - min_z_air + min_z_ground)
		end

		obj:SetPos( pos )
	end
	local objects = {}
	local cfEditorCallback = const.cfEditorCallback
	for i = 1, #sel do
		if sel[i]:GetClassFlags(cfEditorCallback) ~= 0 then
			objects[#objects + 1] = sel[i]
		end
	end
	if #objects > 0 then
		Msg("EditorCallback", "EditorCallbackMove", objects)
	end
	Msg("EditorResetZ", objects)
	XEditorUndo:EndOp(sel)
	ResumePassEditsForEditOp()
end

-- this method correctly resets anim back to game time, i.e. it resets the anim timestamps so it doesn't have to wait far in the future to start
function ObjectAnimToGameTime(object)
	object:SetRealtimeAnim(false)
	local e = object:GetEntity()
	if IsValidEntity(e) then
		object:SetAnimSpeed(1, object:GetAnimSpeed(), 0) -- so the obj can set its anim timestamps correctly in game time
	end
end

function editor.GetObjectsCenter(objs)
	local min_z
	local b = box()
	for i = 1, #objs do
		local pos = objs[i]:GetPos()
		b = Extend(b, pos)
		if pos:IsValidZ() then
			min_z = Min(min_z or pos:z(), pos:z())
		end
	end
	local center = b:Center()
	center = min_z and center:SetZ(min_z) or center
	return center
end

function editor.Serialize(objs, collections, center, options)
	local objs_orig = objs
	center = center or editor.GetObjectsCenter(objs)
	options = options or empty_table
	
	local GetVisualPosXYZ = CObject.GetVisualPosXYZ
	local GetOrientation = CObject.GetOrientation
	local GetClassFlags = CObject.GetClassFlags
	local GetGameFlags = CObject.GetGameFlags
	local GetCollectionIndex = CObject.GetCollectionIndex
	local IsValidPos = CObject.IsValidPos
	local cfLuaObject = const.cfLuaObject
	local InvalidPos = InvalidPos
	local IsT = IsT
	
	if not collections then
		collections = {}
		for i = 1, #objs do
			local col_idx = GetCollectionIndex(objs[i])
			if col_idx ~= 0 then
				collections[col_idx] = true
			end
		end
	end
	local cols = {}
	for idx in pairs(collections) do
		cols[#cols + 1] = CurrentMap.Collections[idx]
	end
	
	local cobjects
	if options.compact_cobjects then
		if objs == objs_orig then objs = table.icopy(objs) end
		for i = #objs,1,-1 do
			local obj = objs[i]
			if GetClassFlags(obj, cfLuaObject) == 0 then
				cobjects = cobjects or {}
				cobjects[#cobjects + 1] = obj
				table.remove(objs, i)
			end
		end
	end
	
	local get_collection_index_func
	local locked_idx = editor.GetLockedCollectionIdx()
	if locked_idx ~= 0 and not options.ignore_locked_coll then
		get_collection_index_func = function(obj)
			local idx = GetCollectionIndex(obj)
			if idx ~= locked_idx then
				return idx
			end
		end
	end
	
	local no_translation = options.no_translation
	local function get_prop(obj, prop_id)
		if prop_id == "CollectionIndex" and get_collection_index_func then
			return get_collection_index_func(obj)
		elseif prop_id == "Pos" then
			return IsValidPos(obj) and (obj:GetPos() - center) or InvalidPos()
		end
		local value = obj:GetProperty(prop_id)
		if no_translation and value ~= "" and IsT(value) then
			StoreErrorSource(obj, "Translation found for property", prop_id)
			return ""
		end
		return value
	end
	
	local code = pstr("", 1024)
	code:append(options.comment_tag or "--[[HGE place script]]--")
	code:append("\nSetObjectsCenter(")
	code:appendv(center)
	code:append(")\n")

	ObjectsToLuaCode(cols, code, get_prop)
	ObjectsToLuaCode(objs, code, get_prop)
	
	local err
	if cobjects then
		local test_encoding = options.test_encoding
		local collection_remap
		if get_collection_index_func then
			collection_remap = {}
			for _, obj in ipairs(cobjects) do
				collection_remap[obj] = get_collection_index_func(obj)
			end
		end
		code:append("\n--[[COBJECTS]]--\n")
		code:append("PlaceCObjects(\"")
		code, err = __DumpObjPropsForSave(CurrentMap, code, cobjects, true, center, nil, nil, collection_remap, test_encoding)
		code:append("\")\n")
	end
	if not options.pstr then
		local str = code:str()
		code:free()
		code = str
	end
	return code, err
end

function editor.Unserialize(script, no_z, forced_center)
	return LuaCodeToObjs(CurrentMap, script, {
		no_z = no_z,
		pos = forced_center or (terminal.desktop.inactive and GetTerrainGamepadCursor() or GetTerrainCursor())
	})
end

function editor.CopyToClipboard()
	if IsEditorActive() and #editor.GetSel() > 0 then
		local objs = editor.GetSel()
		local script = editor.Serialize(objs, empty_table)
		CopyToClipboard(script)
	end
end

function editor.PasteFromClipboard(no_z)
	if not IsEditorActive() then
		return
	end
	
	local script = GetFromClipboard(-1)
	local objs = editor.Unserialize(script, no_z)
	if not objs then
		return
	end
	
	objs = table.ifilter(objs, function (idx, o) return not o:IsKindOf("Collection") end)
	
	XEditorUndo:BeginOp{name = "Pasted objects"}
	XEditorUndo:EndOp(objs)
	
	editor.ClearSel()
	editor.AddToSel(objs)
	
	local objects = {}
	for i = 1,#objs do
		if IsFlagSet(objs[i]:GetClassFlags(), const.cfEditorCallback) then
			objects[#objects + 1] = objs[i]
		end
	end
	if #objects > 0 then
		SuspendPassEditsForEditOp()
		Msg("EditorCallback", "EditorCallbackPlace", objects)
		ResumePassEditsForEditOp()
	end
	return objs
end

editor.SelectDuplicates = function()
	local l = CurrentMap:MapGet("map") or empty_table
	local num = #l
	
	print( num )

	local function cmp_x(o1,o2) return o1:GetPos():x() < o2:GetPos():x() end
	table.sort( l, cmp_x )

	editor.ClearSel()	

	for i = 1,num do
		local pt = l[i]:GetPos()
		local axis = l[i]:GetAxis()
		local angle = l[i]:GetAngle()
		local class = l[i].class

		local function TestDuplicate(idx)
			local obj = l[idx]
			if pt == obj:GetPos() and axis == obj:GetAxis() and angle == obj:GetAngle() and class == obj.class then
				editor.AddToSel({obj})
				return true
			end
			return false
		end

		local j = i + 1
		local x = pt:x()
		while j <= num and x == l[j]:GetPos():x() do
			if TestDuplicate(j) then
				table.remove( l, j )
				num = num-1
			else
				j = j+1
			end
		end
	end
end

local function SetReplacedObjectDefaultFlags(new_obj)
	new_obj:SetGameFlags(const.gofPermanent)
	new_obj:SetEnumFlags(const.efVisible)
	local entity = new_obj:GetEntity()
	local passability_mesh = (entity or "") ~= "" and HasMeshWithCollisionMask(entity, const.cmPassability)
	local entity_collisions = (entity or "") ~= "" and HasAnySurfaces(entity, EntitySurfaces.Collision) or passability_mesh
	local entity_apply_to_grids = (entity or "") ~= "" and HasAnySurfaces(entity, EntitySurfaces.ApplyToGrids) or passability_mesh
	new_obj:SetCollision(entity_collisions)
	new_obj:SetApplyToGrids(entity_apply_to_grids)
end

function editor.ReplaceObjects(objs, class)
	if g_Classes[class] and #objs > 0 then
		SuspendPassEditsForEditOp()
		PauseInfiniteLoopDetection("ReplaceObjects")
		XEditorUndo:BeginOp{
			objects = objs,
			name = #objs == 1 and "Replaced 1 objects" or string.format("Replaced %d objects", #objs)
		}
		Msg("EditorCallback", "EditorCallbackDelete", objs, "replace")
		local ol = {}
		for i = 1, #objs do
			local obj = objs[i]
			local new_obj = PlaceObject(class, nil, obj)
			-- copy colorization manually, CopyProperties skips it because of dont_save
			local colors = obj:GetColorsAsTable()
			if colors then
				new_obj:SetColorizationPalette(obj:GetColorizationPalette())
				new_obj:SetColorsFromTable(colors)
			end
			new_obj:CopyProperties(obj)
			DoneObject(obj)
			SetReplacedObjectDefaultFlags(new_obj)
			ol[#ol + 1] = new_obj
		end
		if ol then
			editor.ClearSel()
			editor.AddToSel(ol)
		end
		Msg("EditorCallback", "EditorCallbackPlace", ol, "replace")
		XEditorUndo:EndOp(ol)
		ResumeInfiniteLoopDetection("ReplaceObjects")
		ResumePassEditsForEditOp()
		return ol
	else
		print("No such class: " .. class)
		return objs
	end
end

function editor.ReplaceObject(obj, class)
	local result = editor.ReplaceObjects({ obj }, class)
	return result[1]
end

function OnMsg.EditorCallback(id, objects, ...)	
	if id == "EditorCallbackClone" then
		local old = ...
		for i = 1, #old do
			local object = objects[i]
			if IsValid(object) and object:IsKindOf("EditorCallbackObject") then
				object:EditorCallbackClone(old[i])
			end
		end
	else
		local place = id == "EditorCallbackPlace"
		local clone = id == "EditorCallbackClone"
		local delete = id == "EditorCallbackDelete"
		for i = 1, #objects do
			local object = objects[i]
			if IsValid(object) then
				if (place or clone) and object:IsKindOf("AutoAttachObject") and object:GetForcedLODMin() then
					object:SetAutoAttachMode(object:GetAutoAttachMode())
				end
				if IsKindOf(object, "EditorCallbackObject") then
					object[id](object, ...)
				end
				if place then
					if IsKindOf(object, "EditorObject") then
						object:EditorEnter()
					end
				elseif delete then
					if IsKindOf(object, "EditorObject") then
						object:EditorExit()
					end
				end
			end
		end
	end
end

function editor.GetSingleSelectedCollection(objs)
	local collections, remaining = editor.ExtractCollections(objs or editor.GetSel())
	local first = collections and next(collections)
	return #remaining == 0 and first and not next(collections, first) and CurrentMap.Collections[first]
end

function editor.ExtractCollections(objs)
	local collections
	local remaining = {}
	local locked_idx = editor.GetLockedCollectionIdx()
	for _, obj in ipairs(objs) do
		local coll_idx = 0
		if obj:IsKindOf("Collection") then
			coll_idx = obj.Index
		else
			coll_idx = obj:GetCollectionIndex()
			if locked_idx ~= 0 then
				local relation = obj:GetCollectionRelation(locked_idx)
				if relation == "child" then -- add just this object
					coll_idx = 0
				elseif relation == "sub" then -- add the whole collection (use GetCollectionRoot)
					coll_idx = Collection.GetRoot(coll_idx)
				end
			else
				if coll_idx ~= 0 then -- try to find root
					coll_idx = Collection.GetRoot(coll_idx)
				end
			end
		end
		
		if coll_idx == 0 then -- add just this object
			remaining[#remaining + 1] = obj
		else -- add the whole collection
			collections = collections or {}
			collections[coll_idx] = true
		end
	end
	return collections, remaining
end

CObject.EditorAppendToSelection = empty_func
RecursiveCallMethods.EditorAppendToSelection = true

function CObject:GetStickySelectionSteps()
	return self:GetEntityBBox():sizexyz()
end

function CObject:GetStickySelectionAlign()
	return 0, 0, 0
end

local function EditorStickySelectionNeighbours(obj)
	local dx, dy, dz = obj:GetStickySelectionSteps()
	local ax, ay, az = obj:GetStickySelectionAlign()
	dx, dy, dz = dx or 0, dy or 0, dz or 0
	ax, ay, az = ax or 0, ay or 0, az or 0
	dx = ax > 0 and dx > 0 and Max(ax, round(dx, ax)) or dx
	dy = ay > 0 and dy > 0 and Max(ay, round(dy, ay)) or dy
	dz = az > 0 and dz > 0 and Max(az, round(dz, az)) or dz
	
	if dx == 0 and dy == 0 and dz == 0 then return end

	local GetRelativePointXYZ = obj.GetRelativePointXYZ
	local MapGetFirst = obj.MapGetFirst
	local class = obj.class
	
	local xf, yf, zf = GetRelativePointXYZ(obj, dx, 0, 0)
	local xb, yb, zb = GetRelativePointXYZ(obj, -dx, 0, 0)
	local xl, yl, zl = GetRelativePointXYZ(obj, 0, -dy, 0)
	local xr, yr, zr = GetRelativePointXYZ(obj, 0, dy, 0)
	local xt, yt, zt = GetRelativePointXYZ(obj, 0, 0, dz)
	local xu, yu, zu = GetRelativePointXYZ(obj, 0, 0, -dz)
	
	local objf = dx ~= 0 and MapGetFirst(obj, xf, yf, zf, 0, class) or false
	local objb = dx ~= 0 and MapGetFirst(obj, xb, yb, zb, 0, class) or false
	local objl = dy ~= 0 and MapGetFirst(obj, xl, yl, zl, 0, class) or false
	local objr = dy ~= 0 and MapGetFirst(obj, xr, yr, zr, 0, class) or false
	local objt = dz ~= 0 and MapGetFirst(obj, xt, yt, zt, 0, class) or false
	local obju = dz ~= 0 and MapGetFirst(obj, xu, yu, zu, 0, class) or false
	
	return objf, objb, objl, objr, objt, obju
end

local function EditorStickySelectionNeighboursToDirs(objf, objb, objl, objr, objt, obju)
	return not not (objf or objb), not not (objl or objr), not not (objt or obju)
end

local function EditorStickySelectionDirs(obj)
	return EditorStickySelectionNeighboursToDirs(EditorStickySelectionNeighbours(obj))
end

function CObject:EditorStickySelection(selection, visited, remaining, dirs)
	local objf, objb, objl, objr, objt, obju = EditorStickySelectionNeighbours(self)
	--[[
	if self == selo() then
		DbgClear(true)
		DbgAddBox(box(point(xf, yf, zf), 100), objf and green or red)
		DbgAddBox(box(point(xb, yb, zb), 100), objb and green or red)
		DbgAddBox(box(point(xl, yl, zl), 100), objl and green or red)
		DbgAddBox(box(point(xr, yr, zr), 100), objr and green or red)
		DbgAddBox(box(point(xt, yt, zt), 100), objt and green or red)
		DbgAddBox(box(point(xu, yu, zu), 100), obju and green or red)
	end
	--]]
	local objs
	if not dirs then
		objs = {objf, objb, objl, objr, objt, obju}
	else
		local dir1, dir2, dir3 = EditorStickySelectionNeighboursToDirs(objf, objb, objl, objr, objt, obju)
		if dir1 == dirs[1] and dir2 == dirs[2] and dir3 == dirs[3] then
			if dir1 then
				objs = table.append_tuple(objs, objf, objb)
			end
			if dir2 then
				objs = table.append_tuple(objs, objl, objr)
			end
			if dir3 then
				objs = table.append_tuple(objs, objt, obju)
			end
		end
	end
	if not objs then
		return
	end
	selection[#selection + 1] = self
	local count = table.maxn(objs)
	for i=1,count do
		local obj = objs[i]
		if obj and not visited[obj] then
			visited[obj] = true
			remaining[obj] = true
		end
	end
end

CObject.EditorPropagateSelectionToParent = empty_func

function editor.SelectionPropagate(objs)
	objs = objs or {}
	if XEditorSelectSingleObjects ~= 0 then
		return objs
	end
	
	for i, obj in ipairs(objs) do
		objs[i] = obj:EditorPropagateSelectionToParent() or obj
	end
	
	local collections, selection = editor.ExtractCollections(objs)
	for coll_idx, _ in sorted_pairs(collections) do
		table.iappend(selection, CurrentMap:MapGet("map", "collection", coll_idx, true))
	end
	
	if XEditorStickySelection ~= 0 and #objs == 1 then
		local visited = {}
		local remaining = { [objs[1]] = true }
		local dirs = XEditorStickySelection == 1 and { EditorStickySelectionDirs(objs[1]) }
		while next(remaining) do
			local processing = remaining
			remaining = {}
			for obj in pairs(processing) do
				obj:EditorStickySelection(selection, visited, remaining, dirs)
			end
		end
	end
	
	local visited = {}
	for _, obj in ipairs(selection) do
		if not visited[obj] then
			visited[obj] = true
			obj:EditorAppendToSelection(selection, visited)
		end
	end
	
	return table.get_unique(selection)
end

MapVar("EditorCursorObjs", {}, weak_keys_meta)
PersistableGlobals.EditorCursorObjs = nil

function editor.GetPlacementPoint(pt)
	local eye = camera.GetEye()
	local target = pt:SetTerrainZ(CurrentMap)
	
	-- snap onto aligned objects, i.e. slabs
	local objs = IntersectSegmentWithObjects(CurrentMap, eye, target, const.efBuilding | const.efVisible)
	local pos, dist
	if objs then
		for _, obj in ipairs(objs) do
			if not CurrentMap.EditorCursorObjs[obj] and obj:GetGameFlags(const.gofSolidShadow) == 0 and IsKindOf(obj, "AlignedObj") then
				local hit = obj:IntersectSegment(eye, target)
				if hit then
					local d = eye:Dist(hit)
					if not dist or d < dist then
						pos, dist = hit, d
					end
				end
			end
		end
	end
	return pos or pt:SetInvalidZ()
end

function editor.CycleDetailClass()
	local sel = editor.GetSel()
	if #sel < 1 then
		return
	end

	XEditorUndo:BeginOp{ objects = sel, name = "Toggle Detail Class" }
	local seldc = {}
	for _, obj in ipairs(sel) do
		local dc = obj:GetDetailClass()
		seldc[dc] = seldc[dc] or 0
		seldc[dc] = seldc[dc] + 1
	end
	
	local next_dc = "Eye Candy"
	if seldc["Eye Candy"] then 
		next_dc = "Optional" 
	elseif seldc["Optional"] then 
		next_dc = "Essential" 
	end
	
	for _, obj in ipairs(sel) do
		obj:SetDetailClass(next_dc)
	end

	XEditorUndo:EndOp(sel)
end

function editor.ForceEyeCandy()
	local sel = editor.GetSel()
	if #sel < 1 then
		return
	end

	XEditorUndo:BeginOp{ objects = sel, name = "Force Eye Candy" }
	SuspendPassEditsForEditOp(sel)
	for _, obj in ipairs(sel) do
		obj:ClearEnumFlags(const.efCollision + const.efApplyToGrids)
		obj:SetDetailClass("Eye Candy")
	end

	ResumePassEditsForEditOp(sel)
	XEditorUndo:EndOp(sel)
end


----- Modding editor
--
-- The Mod Editor starts the map editor in this mode when a user is editing a map.
--
-- The Mod Item that contains the map (or map patch) is stored in editor.ModItem;
-- for ModItemMapPatch Ctrl-S generates a patch via XEditorCreateMapPatch.
-- This mode also disables some shortcuts, e.g. closing the editor.

if FirstLoad then
	editor.ModdingEditor = false
end	

function editor.IsModdingEditor()
	return editor.ModdingEditor
end

function editor.AskSavingChanges()
	if editor.IsModdingEditor() and editor.ModItem and EditorMapDirty then
		if GedAskEverywhere("Warning", "There are unsaved changes on the map.\n\nSave before proceeding?", "Yes", "No") == "ok" then
			editor.ModItem:SaveMap()
		end
		SetEditorMapDirty(false)
	end
end

-- When changing the map via F5, ask the user for saving changes;
-- (in case the map is changed via editor.StartModdingEditor, we call editor.AskSavingChanges before updating editor.ModItem)
function OnMsg.ChangingMap(map_slot, map_name, map_instance, handler_fns)
	table.insert(handler_fns, editor.AskSavingChanges)
end

function editor.StartModdingEditor(mod_item, map)
	if ChangingMap then return end
	
	editor.AskSavingChanges()
	
	editor.ModdingEditor = true
	editor.ModItem = mod_item
	editor.ModItemMap = map
	
	UpdateModEditorsPropPanels() -- update buttons in Mod Item properties, e.g. "Edit Map"
	
	if editor.PreviousModItem ~= mod_item or CurrentMapName ~= map then
		editor.PreviousModItem = mod_item
		ChangeMap(map)
	end
	
	if not IsEditorActive() then
		EditorActivate()
	end
end

function editor.StopModdingEditor(return_to_mod_map)
	if ChangingMap or not editor.IsModdingEditor() then return end
	
	CreateRealTimeThread(function()
		-- change map first, so the OnMsg.ChangingMap asks for saving changes
		if return_to_mod_map and not IsModEditorMap() then
			editor.PreviousModItem = false
			WaitLoadModEditorMap()
		end
		
		editor.ModdingEditor = false
		editor.ModItem = nil
		editor.ModItemMap = nil
		
		UpdateModEditorsPropPanels() -- update buttons in Mod Item properties, e.g. "Edit Map"
		
		if IsEditorActive() then
			EditorDeactivate()
		end
	end)
end

function OnMsg.GedClosing(ged_id)
	local conn = GedConnections[ged_id]
	if conn and conn.app_template == "ModEditor" then
		if editor.IsModdingEditor() and editor.ModItem and conn.bound_objects.root[1] == editor.ModItem.mod then
			editor.StopModdingEditor("return to mod map") -- close map editor if the mod editor for its edited map is closed
		end
	end
end

-- the user may change the map to another one; if it is a mod-created map, find its mod item
function OnMsg.ChangeMap(map_slot, map_name, map_instance)
	if editor.IsModdingEditor() and editor.ModItemMap ~= map_name then
		editor.ModItemMap = nil
		editor.ModItem = nil
		for _, mod in ipairs(ModsLoaded) do
			mod:ForEachModItem(function(mod_item)
				if mod_item:GetMapName() == map_name then
					editor.ModItem = mod_item
					return "break"
				end
			end)
		end
		UpdateModEditorsPropPanels() -- update buttons in Mod Item properties, e.g. "Edit Map"
	end
end
