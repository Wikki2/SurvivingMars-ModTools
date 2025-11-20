pathfind = {
	{ -- default
		depth = 30000,
		min_depth = 30000,
		max_path_search_radius_coef = 1000,
		pass_grid = 0,
		terrain = 100,
		road = 100,
		complex_areas = 100,
		heuristic_mul = 2 * 4, -- 2 bit fixed point
		heuristic_start_depth = 0,
		task_sleep = 20,
		tunnel_mask = -1,
	},
	{ -- rovers
		depth = 120000,
		min_depth = 40000,
		max_path_search_radius_coef = 1000,
		pass_grid = 1,
		terrain = 100,
		road = 100,
		complex_areas = 120,
		heuristic_mul = 2 * 4, -- 2 bit fixed point
		heuristic_start_depth = 20000,
		task_sleep = 20,
		tunnel_mask = 4, -- tunnels
	},
	{ -- drones
		depth = 30000,
		min_depth = 30000,
		max_path_search_radius_coef = 1000,
		pass_grid = 0,
		terrain = 100,
		road = 100,
		complex_areas = 100,
		heuristic_mul = 2 * 4, -- 2 bit fixed point
		heuristic_start_depth = 0,
		task_sleep = 20,
		tunnel_mask = 1 + 4, -- dome entrances (for drones) + tunnels
	},
	{ -- colonists
		depth = 30000,
		min_depth = 10000,
		max_path_search_radius_coef = 1000,
		pass_grid = 0,
		terrain = 100,
		road = 100,
		complex_areas = 100,
		heuristic_mul = 1 * 4, -- 2 bit fixed point
		heuristic_start_depth = 0,
		task_sleep = 20,
		tunnel_mask = 2 + 4, -- dome entrances (for people) + passages + tunnels
	},
}

const.MaxPassableTerrainSlope = 15 * 60
const.PathMaxUnitRadius = 6*guim
const.PathMaxZTolerance = 2*guim
const.PathStrandedArea = (70*guim/const.PassTileSize) ^ 2 -- supercell impassable cells are counted too

pathfind_pass_types = { -- !!!
	"DefaultPass",
	"DifficultTerrain",
	"RoadTerrain",
}
pathfind_pass_grid_types = {
	"DefaultPass",
	"DifficultTerrain",
}
pathfind_water_pass_type = "DifficultTerrain"
pathfind_water_pass_type_idx = (table.find(pathfind_pass_types, pathfind_water_pass_type) or 0) - 1 -- zero based
pathfind_surf_types = {}

pathfind_road_pass_type = "RoadTerrain"