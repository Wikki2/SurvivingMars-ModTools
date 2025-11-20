ArtSpecConfig = {}

ArtSpecConfig.assetsFolder = "MarsAssets"
ArtSpecConfig.maxProjectBoneCount = 72
ArtSpecConfig.platforms = '#( "win32" )'

ArtSpecConfig.ArtSets = { "Common", }
ArtSpecConfig.Categories = { "Decors", "Decal", "Deposits", "StonesRocksCliffs", "Buildings",
	"Vegetation","Vehicles", "Units", "Animals", "Markers", "Effects",
}

ArtSpecConfig.VegsCategories = { "Tree", "Bush", "Low", "Hanging", "Dead", "Grass", "Other" }
ArtSpecConfig.DecalCategories = { "Terrain", "Other" }

ArtSpecConfig.ReturnAnimationCategories = {
	"All",
	"Movement",
	"Attack",
	"Death",
}

ArtSpecConfig.EntityProducers = {
	"HaemimontGames",
}

ArtSpecConfig.LODLimits = {
	{ text = "unlimited", value = -1 },
	{ text = "default", value = 0 },
	{ text = "100", value = 100 },
	{ text = "170", value = 170 },
	{ text = "300", value = 300 },
	{ text = "550", value = 550 },
	{ text = "1 000", value = 1000 },
	{ text = "1 700", value = 1700 },
	{ text = "3 000", value = 3000 },
	{ text = "5 500", value = 5500 },
	{ text = "10 000", value = 10000 },
	{ text = "17 000", value = 17000 },
	{ text = "30 000", value = 30000 },
}
