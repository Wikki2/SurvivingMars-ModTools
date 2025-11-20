--- Path Finder related functions.

function pf.GetPosPath(map, src, dst, pfclass, range, min_range, path_owner, restrict_radius, restrict_center, path_flags) end

function pf.HasPosPath(map, src, dst, pfclass, range, min_range, path_owner, restrict_radius, restrict_center, path_flags) end

function pf.PosPathLen(map, src, dst, pfclass, range, min_range, path_owner, restrict_radius, restrict_center, path_flags) end

function pf.GetLinearDist(src, dst) end

function pf.GetPathLen(obj, end_idx, max_length, skip_tunnels) end

function ConnectivityCheck(map, source, dest, pfclass, search_passable_radius) end

function ConnectivityRandomTile(map, seed, target, center, max_dist, min_dist, obj_or_pfclass, retries, filter, ...) end
