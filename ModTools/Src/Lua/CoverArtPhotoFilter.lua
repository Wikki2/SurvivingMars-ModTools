-- we'll store here temporarily the deposition types we need to remove while the effect is active
GameVar("g_CoverArtStoredDepositionTypes", setmetatable({}, weak_values_meta))

-- list of classes of objects that will be hidden - small rocks that break up the surface of the terrain
g_CoverArtStyle_HideClasses = {
	"StonesDarkSmall_01",
	"StonesDarkSmall_02",
	"StonesDarkSmall_03",
	"StonesDarkSmall_04",
	"StonesDarkSmall_05",
	"StonesDarkSmall_06",
	"StonesDarkGroup_01",
	"StonesDarkGroup_02",
	"StonesDarkGroup_03",
	"StonesRedSmall_01",
	"StonesRedSmall_02",
	"StonesRedSmall_03",
	"StonesRedSmall_04",
	"StonesRedSmall_05",
	"StonesSlateSmall_01",
	"StonesSlateSmall_02",
	"StonesSlateSmall_03",
	"StonesSlateSmall_04",
	"StonesSlateSmall_05",
	"StonesSlateSmall_06",
}

function CoverArtStyle_Activate()
	CurrentMap:SuspendPassEdits("CoverArt") -- all operations modifying multiple objects need to be bracketed in SuspendPassEdits/ResumePassEdits with matching names for perf reasons
	CurrentMap:MapClearEnumFlags(const.efVisible, "map", g_CoverArtStyle_HideClasses) -- hide small rocks
	CurrentMap:ResumePassEdits("CoverArt")
	
	table.change(hr, "cover-art", {
		ResolutionUpscale = "none",
		ResolutionPercent = 100,
	})
end

function CoverArtStyle_Deactivate()
	table.restore(hr, "cover-art", true)

	CurrentMap:SuspendPassEdits("CoverArt")
	CurrentMap:MapSetEnumFlags(const.efVisible, "map", g_CoverArtStyle_HideClasses) -- show small rocks again
	CurrentMap:ResumePassEdits("CoverArt")
end