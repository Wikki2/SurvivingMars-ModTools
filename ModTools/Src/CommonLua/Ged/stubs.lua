if not Platform.ged then return end
--[ Stubs for game specific functions and values needed by the Ged Tool ]--

TerrainTextures = {}

GetTerrainNamesCombo = empty_func
GedRebindRoot = empty_func
AreCheatsEnabled = empty_func
GetModFromObj = empty_func
IsEditorActive = empty_func

function OnMsg.Autorun()
	StoreErrorSource = empty_func -- disable VMEs popping because of wrong text tags
end

ShadowBias = {
	Disable = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	},
	Small = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	},
	Medium = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	},
	Large = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	},
}