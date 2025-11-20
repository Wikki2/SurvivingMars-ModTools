DefineClass.AsteroidSkirt = {
	__parents = { "Object" }
} 

function AsteroidSkirt:GameInit()
	local map = self:GetMap()
	local asteroid_type = map.mapdata.RandomMapPreset
	if string.find(asteroid_type,"TypeM") or string.find(asteroid_type,"TypeP") or string.find(asteroid_type,"TypeS") then
		self:ChangeEntity("AsteroidSkirt_Light")
	else
		self:ChangeEntity("AsteroidSkirt_Dark")
	end
end