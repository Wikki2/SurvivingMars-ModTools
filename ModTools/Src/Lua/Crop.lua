local function folder_fn(obj)
	return {
		{ obj.mod.content_path, os_path = true },
		{ "UI", game_path = true },
	}
end

DefineModItemPreset("CropPreset", {
	properties = {
		{ id = "icon", name = T(94, "Icon"), editor = "browse", default = "UI/IconsRemaster/Buildings/crops_empty.tga", help = "Food Game Icon", folder = folder_fn, os_path = true, filter = "Image files|*.png;*.tga" },
	},
	EditorName = "Crop",
})

if FirstLoad then
	CropGrowthSequences = {
		__fallback = {
			initial = { "idle", "idle2", "idle3", "idle4" },
			repeating = { "idle", "idle2", "idle3", "idle4" },
		},
	}
end

local function GenerateCropGrowthSequences(crop)
	CropGrowthSequences = {
		__fallback = {
			initial = { "idle", "idle2", "idle3", "idle4" },
			repeating = { "idle", "idle2", "idle3", "idle4" },
		},
	}
	
	ForEachPreset(CropPreset, function(crop)
		local init_seq, rep_seq
		init_seq = string.split(crop.InitialGrowthSequence, "[^%w]+")
		rep_seq = string.split(crop.GrowthSequence, "[^%w]+")
		if #init_seq == 0 or init_seq[1] == "" then
			init_seq = CropGrowthSequences.__fallback.initial
		end
		if #rep_seq == 0 or rep_seq[1] == "" then
			rep_seq = CropGrowthSequences.__fallback.repeating
		end
		CropGrowthSequences[crop.id] = { initial = init_seq, repeating = rep_seq }
	end)
end

OnMsg.DataLoaded = GenerateCropGrowthSequences
OnMsg.ModsReloaded = GenerateCropGrowthSequences


local function LockDefaultLockedCrops()
	ForEachPreset(CropPreset, function(crop)
		if crop.Locked then
			LockCrop(crop.id, "default")
		end
	end)
end

OnMsg.CityStart = LockDefaultLockedCrops

GameVar("CropTechLocks", {})

--[[@@@
	Locks a crop from the crop selector. Once locked a crop will no longer be selectable for current and future farms until unlocked. Already selected crops are unaffected.

	@function void Gameplay@LockCrop(string crop_name, string lock_id)
	@param string crop_name - The template name of the crop to be locked.
	@param string lock_id - Lock id of the lock. For a crop to be unlocked all unique locks must be removed.
	@result void
]]
function LockCrop(crop, lock_id)
	local locks = CropTechLocks[crop] or {}
	CropTechLocks[crop] = locks
	locks[lock_id] = true
end

--[[@@@
	Removes a lock or all locks from a crop. Unlocked crops will appear in the farm crop selector of all current and future farms.

	@function void Gameplay@UnlockCrop(string crop_name[, string lock_id])
	@param string crop_name - The template name of the crop to be unlocked.
	@param string lock_id - Optional. Lock id of the lock. For a crop to be unlocked all unique locks must be removed. If omitted all locks for the relevant crop will be removed.
	@result void
]]
function UnlockCrop(crop, lock_id)
	if not lock_id then
		CropTechLocks[crop or false] = nil
	else
		local locks = CropTechLocks[crop or false]
		if locks then
			locks[lock_id] = nil
			if next(locks) == nil then
				CropTechLocks[crop or false] = nil
			end
		end
	end
end

--[[@@@
	Tests crop lock state controlled by LockCrop and UnlockCrop functions.

	@function bool ret Gameplay@IsCropAvailable(string crop_name)
	@param string crop_name - The template name of the crop.
	@result bool ret - Whether the crop is unlocked.
]]
function IsCropAvailable(crop)
	if type(crop) == "table" then
		crop = crop.id
	end
	
	return not CropTechLocks[crop]
end
