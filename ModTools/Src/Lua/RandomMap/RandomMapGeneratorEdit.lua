if not Platform.editor then
	return
end

function PrefabDbgDrawResourceClusters()
	DbgSetVectorOffset(guim)
	local gen = GetRandomMapGenerator()
	local stats = gen and gen.debug_info and gen.debug_info.ClusterStats or empty_table
	for i=1,#stats do
		local stat = stats[i]
		DbgAddVector(stat.center, 100*guim, stat.color)
		DbgAddText(stat.txt, ValidateZ(CurrentMap, stat.center, 120*guim), stat.color)
		if stat.radius > 0 then
			DbgAddCircle(stat.center, stat.radius, stat.color, 90)
		end
	end
end
	
function PrefabDbgDrawDeposits()
	DbgSetVectorOffset(guim)
	local gen = GetRandomMapGenerator()
	local stats = gen and gen.debug_info and gen.debug_info.DepositStats or empty_table
	local res_to_color = {
		Concrete = yellow,
		Metals = red,
		Polymers = purple,
		PreciousMetals = yellow,
		Water = blue,
	}
	local layer_names = {
		surf = "Surface",
		subs = "Subsurface",
		terr = "Terrain",
	}
	local res_pesets = {}
	for i=1,#stats do
		local stat = stats[i]
		local res = stat.res
		local preset = res_pesets[res]
		if not preset then
			preset = Presets.ResourcePreset.Default[gen["ResPreset_"..res]] or ResourcePreset
			res_pesets[res] = preset
		end
		local color = res_to_color[res] or white
		DbgAddVector(stat.pos, 50*guim, color)
		local txt = stat.layer .. " " .. res
		DbgAddText(txt, ValidateZ(stat.pos, 70*guim), color)
		
		if stat.origin then
			DbgAddVector(stat.pos, stat.origin - stat.pos, white, 90)
		else
			DbgAddCircle(stat.pos, preset.RepulseSame,      color, 90)
			DbgAddCircle(stat.pos, preset.RepulseSameLayer, color, 90)
			DbgAddCircle(stat.pos, preset.RepulseAll,       color, 90)
		end
	end
end

function RandomMapGenerator:ActionEditResources(obj, prop_id)
	obj = obj or self
	
	local preset = Presets.ResourcePreset.Default[obj[prop_id]]
	if preset then
		preset:OpenEditor()
	end
end