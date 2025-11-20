
function GetDepositResourcesList(randommap_preset)
	local deposit_res = {}
	for i=1,#DepositResources do
		local res = DepositResources[i]
		local res_enabled_prop = randommap_preset["ResEnabled_" .. res]
		local res_enabled = res_enabled_prop == true or (res_enabled_prop ~= false and table.find(DepositResourcesDefault, res))
		if res_enabled then
			table.insert(deposit_res, res)
		end
	end
	return deposit_res
end

function PreGenerateResourceInfo(randommap_preset, out_randommap_preset)
	local pregen_print = CreatePrint{ "RMP", format = print_format, color = yellow}
	local rrand = function(value)
		return SessionRandom:Random(value.from, value.to)
	end
	
	local cluster_categories = { "Big", "Small" }
	local deposit_res = GetDepositResourcesList(randommap_preset)
	
	return GenerateResourceInfo(rrand, pregen_print, cluster_categories, deposit_res, randommap_preset, true)
end	

local function GenerateRanges(range, count, rrand)
	local ranges = {}
	local total_value = 0
	for i=1,count do
		local value = rrand(range)
		ranges[i] = value
		total_value = total_value + value
	end
	return ranges, total_value
end

function GenerateResourceInfo(rrand, rm_print, cluster_categories, deposit_res, randommap_preset, pregen)
	local res_presets = Presets.ResourcePreset.Default
	local features_ratio = randommap_preset.FeaturesRatio
	local res_info = {}
	local total_clust_count = 0

	for i=1,#deposit_res do
		local res = deposit_res[i]
		local res_tag = string.lower(randommap_preset["ResTag_" .. res] or res)
		local preset_name = randommap_preset["ResPreset_" .. res] or ""
		local preset = table.find_value(res_presets, "id", preset_name)
		if not preset then
			for j=1,#res_presets do
				if res_presets[j].resource == res then
					preset = res_presets[j]
					preset_name = preset.id
					rm_print("Default preset", preset_name, "selected for", res)
					break
				end
			end
		end
		local surf = { deposits = {}, count = 0 }
		local subs = { deposits = {}, count = 0 }
		local terr = { deposits = {}, count = 0 }
		if not preset then
			rm_print("Missing resource preset for", res)
		elseif preset.resource ~= res then
			rm_print("Wrong resource preset", preset_name, "selected for", res)
		end
		--Make sure that we do have a preset, no matter what
		preset = preset or setmetatable({}, { __index = ResourcePreset })
		
		--Surface deposits
		surf.volume = preset.DepositVolume
		surf.spawned = 0
		local clusters = {}
		for k=1,#cluster_categories do
			local cat_name = cluster_categories[k]
			--target number of clusters in this category for this resource type
			local count = rrand(preset[cat_name.."ClustersCount"])
			--total size (deposits count) of the cluster category
			local total_size = 0
			--predetermined sizes for each cluster in this category
			local sizes = {}
			for l=1,count do
				local size = rrand(preset[cat_name.."ClusterDeposits"])
				total_size = total_size + size
				table.insert(sizes, size)
			end
			surf.count = surf.count + total_size
			total_clust_count = total_clust_count + count
			--define the actual cluster info
			clusters[cat_name] = {
				name = cat_name,
				count = count,
				clusters = {}, --list of clusters
				sizes = sizes,
				total_size = total_size,
			}
			table.insert(clusters, clusters[cat_name])
		end

		if pregen then
			surf.volumes, surf.total_volume = GenerateRanges(surf.volume, surf.count, rrand)
		end

		-- check cluster count vs count
		surf.clust = clusters
		local distrib = preset.PrefabSizeDistrib
		surf[1] = { spawned = 0, count = MulDivRound(surf.count, distrib.from, 100) }
		surf[2] = { spawned = 0, count = MulDivRound(surf.count, distrib.to - distrib.from, 100) }
		surf[3] = { spawned = 0, count = surf.count - surf[1].count - surf[2].count }

		--Terrain deposits
		terr.density = preset.TerrDensity
		terr.density2 = preset.TerrDensity2
		for k=1,3 do
			local count = rrand(preset["TerrSizeCount" .. k])
			terr.count = terr.count + count
			local info = {
				spawned = 0,
				count = count,
				volume = preset["TerrSizeVol" .. k],
			}
			if pregen then
				info.volumes, info.total_volume = GenerateRanges(info.volume, count, rrand)
			end
			terr[k] = info
		end
		local grades = {}
		for k=1,#DepositGradesTable do
			grades[k] = {
				weight = preset["TerrWeightGrade" .. k] or 0
			}
		end
		terr.grades = grades
		
		--Subsurface deposits
		for k=1,const.DepositDeepestLayer do
			local trunc_id = "Subs" .. k
			local count = rrand(preset[trunc_id .. "Count"])
			subs.count = subs.count + count
			local info = {
				spawned = 0,
				count = count,
				volume = preset[trunc_id .. "Volume"],
			}
			if pregen then
				info.volumes, info.total_volume = GenerateRanges(info.volume, count, rrand)
			end
			for g=1,#DepositGradesTable do
				info[g] = {
					weight = preset[trunc_id .. "Weight" .. DepositGradesTable[g]] or 0,
				}
			end
			subs[k] = info
		end
		local common_count = surf.count + subs.count + terr.count
		res_info[res] = {
			preset_name = preset_name,
			res_tag = res_tag,
			features_count = MulDivRound(common_count, features_ratio, 100),
			surf = surf,
			subs = subs,
			terr = terr,
		}
	end

	return res_info
end
