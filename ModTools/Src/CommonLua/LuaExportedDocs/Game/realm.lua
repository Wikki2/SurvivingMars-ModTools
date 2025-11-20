--- Pathfinding-related and map folder functions.
-- This file contains many pathfinder-related utility functions, e.g. functions for finding free positions near a specified map location.
-- Another batch of functions deals with checking and finding destination locks.
-- By definition, a position (with a radius) can be destination-locked if it's passable and there are no static units or other destination locks overlapping it.
-- Destination locks (special dummy objects with radius) are used by the pathfinder to guarantee that the destinations units are heading to will not be occupied by another unit before they reach these destinations.

--- Suspends passability updates (to reduce overhead when placing many objects in a row). Then call 'ResumePassEdits' to rebuild the passability grid.
-- @cstyle void engineSuspendPassEdits(Map map_or_obj).
-- @param Map map_or_obj;
-- @return void.

function engineSuspendPassEdits(map_or_obj)
end

--- Resumes passability updates and rebuild the passability for the map.
-- @cstyle void engineResumePassEdits(Map map_or_obj).
-- @param Map map_or_obj;
-- @return void.

function engineResumePassEdits(map_or_obj)
end

--- Returns whether passability updates are suspended.
-- @cstyle bool IsPassEditSuspended(Map map_or_obj).
-- @param Map map_or_obj;
-- @return bool; true if the passability updates are suspended, false otherwise.

function IsPassEditSuspended(map_or_obj)
end

--- Returns whether the specified point can be destlocked.
-- @cstyle bool CanDestlock(object this, int radius).
-- @param object this; the object which will be doing the destlocking.
-- @param point pt; the point to be checked.
-- @param radius int; radius for the destlock.
-- @return bool; true if the point can be destlocked, false otherwise.

function CanDestlock(obj, pt, radius)
end
function CanDestlock(obj, x, y, z, radius)
end

--- Finds a path from and places PathNode objects at the step specified.
-- @cstyle void AddPathTrace(object this, point src, point dst, int step).
-- @param src point; the source point.
-- @param dst point; the destination point.
-- @param step int; step interval at which to place a PathNode object along the path.
-- @return void.

function AddPathTrace(src, dst, step)
end

--- ATTENTION!!! This function works only in 2D, and returns only points in the same Z.
--- Finds a passable point nearby the specified point or nil if one can't be found.
-- @cstyle point GetPassablePointNearby(map, point/object/x,y pt, int pfClass, int nMaxDist, int nMinDist, func filter).
-- @param Map map;
-- @param pt/object point; center to look around for passable point.
-- @param pfClass int; optional. pathfind class
-- @param nMaxDist int; optional. max radius to look up.
-- @param nMinDist int; optional. min radius to look up.
-- @param filter func; optional. function to filter the passable points.
-- @return point; a passable point arount pt or nil if no such point exists.

function GetPassablePointNearby(map, pt, pfClass, nMaxDist, nMinDist, filter)
end

--- ATTENTION!!! This function works only in 2D, and returns only points in the same Z.
--- Finds a destlockable point nearby the specified point or nil if one can't be found.
-- @cstyle point GetDestlockablePointNearby(Map map, point pt, int radius, bool checkPassability).
-- @param Map map;
-- @param pt point; center to look around for destlockable point or object.
-- @param radius int; circle radius around the center to look for destlockable point.
-- @param checkPassability bool; indicates if the destlockable point should be passable (default false).
-- @param pfclass int; pathfinder class to use (optional, default object pathfinder class or 0)
-- @return point; a destlockable point in radius around pt or nil is no such point exists.

function GetDestlockablePointNearby(map, pt, radius, checkPassability, pfclass)
end

function GetDestlockablePointNearby(obj, radius, checkPassability)
end

--- Return the bounding box of the map.
-- @cstyle box GetMapBox(map, int border = 0).
-- @return box.

function GetMapBox(map, border)
end

function ResolveMap(number_gameobject_or_map)
end
