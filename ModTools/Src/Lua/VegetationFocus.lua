GameVar("g_VegSpreadFoci", {})
DefineClass.VegFocusTask = {
	__parents = { "Object" },
	
	--sq to apply
	min_sq = 0,
	max_sq = 20*const.SoilGridScale,
	min_foci = 4,
	max_foci = 5,
	min_to_spawn = 50,
	max_to_spawn = 100,
	min_rad = 20*guim,
	max_rad = 50*guim,
	max_spawn_per_tick = 250,
	min_spawn_per_tick = 50,
	
	to_spawn = 0,
	spawned = 0,
	spawned_this_tick = 0,
	
	foci_locations = false,
	foci_radii = false,
	veg_types = false,
}

function VegFocusTask:GameInit()
	assert(self:GetMap() == MainMap)
	local noise_obj = NoisePresets.VegFocus
	local foci_count = self.min_foci + SessionRandom:Random(self.max_foci + 1 - self.min_foci)
	assert(foci_count > 0)
	self.to_spawn = self.min_to_spawn + SessionRandom:Random(self.max_to_spawn + 1 - self.min_to_spawn)
	
	self.foci_locations = {}
	self.foci_radii = {}
	local map = self:GetMap()
	local twidth, theight = map.Width, map.Height
	local margin = GetVegetationMapMargin()
	
	CreateGameTimeThread(function(self, noise_obj, foci_count, twidth, theight)
		for i = 1, foci_count do
			local radius = self.min_rad + SessionRandom:Random(self.max_rad + 1 - self.min_rad)
			local mardius = margin + radius
			local x = mardius + SessionRandom:Random(twidth + 1 - mardius * 2)
			local y = mardius + SessionRandom:Random(theight + 1 - mardius * 2)
			local pt = point(x, y)
			--DbgAddVector(pt, point(0, 0, 99999))
			table.insert(self.foci_locations, pt)
			table.insert(self.foci_radii, radius)
			
			local noise_grid = noise_obj:GetNoise(SessionRandom:Random(), NewComputeGrid(256, 256, "F"))
			SoilAddCircleNoise(noise_grid, pt, radius, self.min_sq, self.max_sq)
			Sleep(1)
		end
		
		table.insert(g_VegSpreadFoci, self)
	end, self, noise_obj, foci_count, twidth, theight)
end

function VegFocusTask:OnSpawned(n)
	self.spawned = self.spawned + (n or 0)
	if self.spawned >= self.to_spawn then
		DoneObject(self)
	end
end

function VegFocusTask:Done()
	table.remove_entry(g_VegSpreadFoci, self)
end

function AddVegFocus(min_foci, max_foci, min_radii, max_radii, min_sq, max_sq, min_spawn, max_spawn, veg_types)	
	local o = PlaceObjectIn("VegFocusTask", MainMap, {min_sq = min_sq, max_sq = max_sq, 
														min_rad = min_radii, max_rad = max_radii,
														min_foci = min_foci, max_foci = max_foci,
														min_to_spawn = min_spawn, max_to_spawn = max_spawn,
														veg_types = veg_types,})
end

function TestVegF1()
	AddVegFocus(4, 5, 60*guim, 100*guim, 0, 20*const.SoilGridScale, 80, 200, {"Lichen", "Lichen", "Lichen", "Grass"})
end

function TestVegF2()
	AddVegFocus(8, 10, 80*guim, 160*guim, 0, 60*const.SoilGridScale, 160, 400, {"Lichen", "Grass", "Grass", "Bush"})
end

function TestVegF3()
	AddVegFocus(8, 10, 80*guim, 160*guim, 0, 100*const.SoilGridScale, 160, 400, {"Tree", "Tree", "Broadleaf", "Bush", "Grass"})
end

function OnMsg.TerraformThresholdPassed(id, reached)
	if not reached then return end
	if id == "VegetationBoom1" then
		TestVegF1()
	elseif id == "VegetationBoom2" then
		TestVegF2()
	elseif id == "VegetationBoom3" then
		TestVegF3()
	end
end
