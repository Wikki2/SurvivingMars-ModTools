GameVar("Seed", function()
	return Game.Seed or AsyncRand()
end)
MapVar("Seed", function(map)
	return map.Seed or (Game and HasGameLogic(map) and InteractionRand(nil, "Seed") or AsyncRand())
end)
function OnMsg.PlayerInit(player)
	player.Seed = player.Seed or AsyncRand()
end
function OnMsg.MapPlayerInit(map_player, map)
	map_player.Seed = map_player.Seed or (Game and HasGameLogic(map) and InteractionRand(nil, "Seed") or AsyncRand())
end


function CheckStaticChance(seed_obj, chance, static_seed)
	if chance <= 0 then return end
	if chance >= 100 then return true end
	return chance > BraidRandom((seed_obj and seed_obj.Seed or 799613) + BraidRandom(static_seed or 1047157), 100)
end


DefineClass.ScriptCheckStaticRandom = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Chance", editor = "number", default = 10, scale = "%", min = 0, max = 100, slider = true },
		{ id = "Seed", editor = "number", default = 0, help = "This (typically random) seed allows different instances to have different outcomes for the same game/map/player."},
	},
	Param1 = "Game",
	Params = "Object:any?",
	Param1Help = "Game, Map, Player or MapPlayer. The same object will produce the same outcome.",
	EditorSubmenu = "Select",
	EditorName = "Check game/map chance",
	Documentation = "Has the same (presudo-random) outcome for the same game/map/player. Can be used to make some events have a chance to ever appear for a given game/map/player.",
	EditorView = Untranslated("Check <Param1View> <Chance>% static chance"),
	CodeTemplate = "CheckStaticChance($self.Param1, self.Chance, self.Seed)"
}

function ScriptCheckStaticRandom:OnEditorNew(parent, ged, is_paste)
	self.Seed = AsyncRand() & 0xffffffff
end

function GetRandomMapPosGetters()
	local getters = {
		RandomBorderPos = "At edges",
		RandomPosInBox = "Inside"
	}
	Msg("GatherRandomMapPosGetters", getters)
	return getters
end

function OnMsg.GatherTypeCasting(register_cast)
	TypeDefs["MapOrMapObject"] = "Map | MapObject"
	TypeDefs["PointOrMapObject"] = "point | MapObject"

	register_cast("MapObject", "Map", "ResolveMap($Param)")
	register_cast("MapObject", "point", "$Param:GetPos()", "position of $Param")
end

DefineClass.ScriptRandomMapPos = {
	__parents = { "ScriptValue", },
	properties = {
		{ id = "Attempts", name = "Number of attempts", editor = "number", default = 100, },
		{ id = "MinDistToBorder", name = "Min dist to border", editor = "number", default = 1*guim, scale = "m", },
		{ id = "Where", name = "Where", editor = "choice", default = "RandomBorderPos", items = ToCombo(GetRandomMapPosGetters), },
		{ id = "PFClass", name = "PF class", editor = "choice", default = "", items = function () return table.keys2(PFClasses, true, "") end,
			help = "Check if the position is passable for this class", },
		{ id = "PassRadius", name = "Pass Radius", editor = "number", default = 0, require_prop = "PFClass",
			help = "Ensures a passable radius around", scale = "m", min = 0 },
		{ id = "PassArea", name = "Pass Area (m^2)", editor = "number", default = 0, require_prop = "PFClass",
			help = "Ensures that the passable area is big enough, in square meters", min = 0 },
		{ id = "Filter", name = "Filter", editor = "func", default = false, params = "map, pos",
			help = "Return true if the position is appropriate", },
	},
	Params = "Map:MapOrMapObject", 
	ReturnTypes = "point",
	Param1Help = "Map or a map object",
	EditorView = Untranslated("Random map pos <WhereStr>"),
	EditorName = "Find random pos on Map",
	EditorSubmenu = "Select",
	Documentation = "Generates a random map position.",
	CodeTemplate = "RandomMapPos($self.Param1, self.Attempts, self.MinDistToBorder, $self.Where, self.PFClass, self.PassRadius, self.PassArea, self.Filter)",
}

function ScriptRandomMapPos:GetWhereStr()
	local getters = GetRandomMapPosGetters()
	return getters[self.Where] or ""
end

function RandomMapPos(map, Attempts, MinDistToBorder, RandomPos, pfClass, pass_radius, pass_area, filter, seed)
	map = ResolveMap(map)
	if not map then return end
	local area = GrowBox(map:GetPlayArea(), - MinDistToBorder)
	seed = seed or InteractionRand(nil, "RandomMapPos")
	if type(pfClass) == "string" then
		assert(PFClasses[pfClass], "No such PF class!")
		pfClass = PFClasses[pfClass]
	end
	pass_radius = pass_radius or 0
	pass_area = pass_area or 0
	if pass_area > 0 then
		local pass_tile = const.PassTileSize
		pass_area = MulDivRound(pass_area, guim * guim, pass_tile * pass_tile)
	end
	local InvalidZ = const.InvalidZ
	local pos
	for i = 1, Attempts do
		local x, y
		x, y, seed = RandomPos(area, seed, map)
		if not x then
			goto continue
		end
		local z = InvalidZ
		if pfClass then
			z = terrain.FindPassableZ(map, x, y, z, pfClass)
			if not z or not terrain.CirclePassable(map, x, y, z, pass_radius, pfClass) then
				goto continue
			end
			if pass_area > 0 and not terrain.AreaPassable(map, x, y, z, pass_area, pfClass) then
				goto continue
			end
		end
		pos = pos or point()
		pos:InplaceSet(x, y, z)
		if not filter or filter(map, pos) then
			--DbgAddVector(pos, 10*guim) DbgAddCircle(pos, pass_radius) DbgAddText(i, ResolveVisualPos(map, pos):AddZ(11*guim))
			return pos, map
		end
		::continue::
	end
	assert(false, "RandomMapPos could not find a position!")
	return nil, seed
end

function RandomBorderPos(box, seed)
	local x, y
	if (seed & 1) == 0 then
		x, seed = BraidRandom(seed >> 2, box:sizex())
		y = (seed & 2) == 0 and 0 or (box:sizey() - 1)
	else
		x = (seed & 2) == 0 and 0 or (box:sizex() - 1)
		y, seed = BraidRandom(seed >> 2, box:sizey())
	end
	return box:minx() + x, box:miny() + y, seed
end

function RandomPosInBox(box, seed)
	local x, y
	x, seed = BraidRandom(seed, box:sizex())
	y, seed = BraidRandom(seed, box:sizey())
	return box:minx() + x, box:miny() + y, seed
end

function RandomPosAround(center, min_radius, max_radius, area, seed)
	local radius, angle
	min_radius = min_radius or 0
	max_radius = max_radius or max_int
	seed = seed or InteractionRand(nil, "RandomPosAround")
	if not area or max_radius < max_int then
		radius, seed = BraidRandom(seed, min_radius, max_radius)
		angle, seed = BraidRandom(seed, 360*60)
		local pos = RotateRadius(radius, angle, center)
		if not area or area:Point2DInside(pos) then
			return pos, seed
		end
	else
		local x, y
		x, y, seed = RandomPosInBox(area, seed)
		if min_radius == 0 or not IsCloser2D(center, x, y, min_radius) then
			local xc, yc, zc = ResolvePosXYZ(center)
			return point(x, y, zc), seed
		end
	end
	return nil, seed
end

----

DefineClass.ScriptRandomPosAround = {
	__parents = { "ScriptValue", },
	properties = {
		{ id = "Attempts", name = "Number of attempts", editor = "number", default = 100 },
		{ id = "MinDistToCenter", name = "Min dist to center", editor = "number", default = false, scale = "m", min = 0 },
		{ id = "MaxDistToCenter", name = "Max dist to center", editor = "number", default = false, scale = "m", min = 0 },
		{ id = "PFClass", name = "PF class", editor = "choice", default = false, items = function () return table.keys(PFClasses, true) end,
			help = "Check if the position is passable for this class. If missing will use the reachable object's class if any", },
		{ id = "MinDistToReach", name = "Min dist to reach", editor = "number", default = false, scale = "m", min = 0, require_prop = "Param3" },
		{ id = "MaxDistToReach", name = "Max dist to reach", editor = "number", default = false, scale = "m", min = 0, require_prop = "Param3" },
		{ id = "MinPassArea", name = "Min pass area", editor = "number", default = 1, min = 1, require_prop = "PFClass", help = "Number of passable tiles around" },
		{ id = "SameTerritory", name = "Same territory as center", editor = "bool", default = false, no_edit = function() return not Libs.TerritoryGen end },
		{ id = "DestlockRadius", name = "Destlock Radius", editor = "number", default = 0, scale = "m", min = 0, require_prop = "PFClass", help = "Will search for destlockable position if positive" },
		{ id = "Filter", name = "Filter", editor = "func", default = false, params = "x, y, z, map",
			help = "Return true if the position is appropriate", },
	},
	Params = "Map:MapOrMapObject, Center:PointOrMapObject, Reachable_From:PointOrMapObject?",
	ReturnTypes = "point",
	Param1Help = "Map or a map object",
	Param2Help = "Center pos or object.",
	Param3Help = "Reachable from pos or object",
	EditorView = Untranslated("Random pos around <Param2View>"),
	EditorName = "Find random pos around Target",
	EditorSubmenu = "Select",
	Documentation = "Generates a random position around a center.",
	CodeTemplate = "RandomPassableAround($self.Param1, $self.Param2, self.MinDistToCenter, self.MaxDistToCenter, $self.Param3, self.MaxDistToReach, self.MinDistToReach, false, self.PFClass, self.DestlockRadius, self.MinPassArea, self.SameTerritory, self.Attempts, self.Filter)",
}

function ScriptRandomPosAround:GetError()
	if self.MinDistToCenter and self.MaxDistToCenter and self.MinDistToCenter >= self.MaxDistToCenter then
		return "The min distance should be smaller than the max distance"
	end
end

local function RandomPassableAroundFilter(x, y, z, map, territory, filter)
	if territory and territory ~= ReadObjGridPoint(map, map.TerritoryGrid, x, y, z) then
		return
	elseif not filter then
		return true
	end
	return filter(x, y, z, map)
end

function RandomPassableAround(map, center, min_dist_to_center, max_dist_to_center,
	reachable_from, min_dist_to_reach, max_dist_to_reach, seed, pfclass, destlock_radius,
	pass_area, same_territory, attempts, filter)
	
	map = ResolveMap(map or center)
	if not map or not center then return end
	if not IsValidPos(center) then
		assert(false, "Invalid center position provided!")
		return nil, seed
	end

	min_dist_to_center = min_dist_to_center or 0
	max_dist_to_center = max_dist_to_center or max_int
	if max_dist_to_center < min_dist_to_center then
		return nil, seed
	end
	min_dist_to_reach = min_dist_to_reach or 0
	max_dist_to_reach = max_dist_to_reach or max_int
	destlock_radius = destlock_radius or 0
	attempts = attempts or 100
	pass_area = pass_area or 1
	if pfclass then
		pfclass = PFClasses[pfclass] or pfclass
	elseif reachable_from then
		pfclass = IsValid(reachable_from) and reachable_from:GetPfClass() or 0
	end
	if pfclass and IsValid(reachable_from) then
		if not reachable_from:IsValidPos() or reachable_from:GetMap() ~= map then
			return nil, seed
		end
		if not reachable_from:CheckPassable() then
			local area = 100 -- tiles
			reachable_from = terrain.FindAreaPassable(map, reachable_from, area, max_dist_to_center, pfclass)
		end
	end
	local territory_grid = same_territory and map.TerritoryGrid
	local territory = territory_grid and ReadObjGridPoint(map, territory_grid, center)
	local terrain = terrain
	local attempts0 = attempts
	local found, area
	seed = seed or InteractionRand(nil, "RandomPosAround")
	if pfclass and reachable_from and pass_area <= 1 and max_dist_to_reach <= 64 * guim then
		local pos_filter = territory and RandomPassableAroundFilter or filter 
		found = terrain.FindReachable(map, reachable_from,
			"Random", seed,
			"CanDestlock", destlock_radius,
			"LimitDist", max_dist_to_reach, min_dist_to_reach,
			"CenterRadius", max_dist_to_center, min_dist_to_center, center,
			"PassClass", pfclass,
			"LuaFilter", pos_filter, map, territory, filter)
	else
		area = territory and GetAreaBBox(map, territory) or map:GetPlayArea()
		local IsCloser = IsCloser
		local ConnectivityCheck = ConnectivityCheck
		local pos
		while not found and attempts > 0 do
			pos, seed = RandomPosAround(center, min_dist_to_center, max_dist_to_center, area, seed + 1)
			if not pos then
				goto continue
			end
			if pfclass then
				if pass_area > 1 then
					local search_dist = max_dist_to_center - min_dist_to_center
					local avoid_tunnels = false
					pos = terrain.FindAreaPassable(map, pos, pass_area, search_dist, pfclass, destlock_radius, avoid_tunnels)
				elseif not terrain.IsPassable(map, pos, pfclass) then
					local z = terrain.FindPassableZ(map, pos, pfclass)
					if z then
						pos:InplaceSetZ(z)
					else
						pos = terrain.FindPassableTile(map, pos,
							"PassClass", pfclass,
							"LimitDist", max_dist_to_center - min_dist_to_center, 0,
							"CanDestlock", destlock_radius)
					end
				end
				if not pos then
					goto continue
				end
				if max_dist_to_center < max_int and not IsCloser(pos, center, max_dist_to_center) then
					goto continue
				end
				if min_dist_to_center > 0 and IsCloser(pos, center, min_dist_to_center) then
					goto continue
				end
			end
			if territory and territory ~= ReadObjGridPoint(map, territory_grid, pos) then
				goto continue
			end
			if reachable_from and pfclass then
				if max_dist_to_reach < max_int and not IsCloser(pos, reachable_from, max_dist_to_reach) then
					goto continue
				end
				if min_dist_to_reach > 0 and IsCloser(pos, reachable_from, min_dist_to_reach) then
					goto continue
				end
				if not ConnectivityCheck(map, reachable_from, pos, pfclass) then
					goto continue
				end
			end
			if filter then
				local x, y, z = pos:xyz()
				if not filter(x, y, z, map) then
					goto continue
				end
			end
			found = pos
			::continue::
			attempts = attempts - 1
		end
	end

	assert(not found or not reachable_from or not pfclass or pf.HasPosPath(map, reachable_from, found, pfclass))
	--[[
	DbgClear()
	DbgAddCircle(center, min_dist_to_center, red)
	DbgAddCircle(center, max_dist_to_center, green)
	if pfclass and reachable_from then
		if min_dist_to_reach > 0 then
			DbgAddCircle(reachable_from, min_dist_to_reach, orange)
		end
		if max_dist_to_reach < max_int then
			DbgAddCircle(reachable_from, max_dist_to_reach, cyan)
		end
		if found then
			DbgAddPoly(pf.GetPosPath(map, reachable_from, found, pfclass), magenta, true)
		end
	end
	if found then
		DbgAddVector(found)
		DbgAddSegment(found, center)
	end
	print("found", found, "attempts", attempts0 - attempts, "area", area, "seed", seed)
	--]]
	return found, seed
end
