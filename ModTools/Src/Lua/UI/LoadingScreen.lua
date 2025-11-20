DefineClass.MarsBaseLoadingScreen = {
	__parents = { "BaseLoadingScreen" },
	MouseCursor = "UI/Cursors/Loading.tga",
}

DefineClass.MarsLoadingScreen = {
	__parents = { "MarsBaseLoadingScreen" },
	FadeOutTime = 300,
 	Background = RGB(0, 0, 0),
	MouseCursor = "UI/Cursors/Loading.tga",
}

function MarsLoadingScreen:Init()
	local dlg = GetDialog("OnScreenIndication")
	if dlg then dlg:SetVisible(false) end
end

function MarsLoadingScreen:Done()
	local dlg = GetDialog("OnScreenIndication")
	if dlg then dlg:SetVisible(true) end
end

g_LoadingScreens = {
	"UI/SplashScreen.tga",
	"UI/LoadingScreens/002",
	"UI/LoadingScreens/003",
	"UI/LoadingScreens/004",
	"UI/LoadingScreens/005",
	"UI/LoadingScreens/006",
	"UI/LoadingScreens/007",
	"UI/LoadingScreens/008",
	"UI/LoadingScreens/009",
	"UI/LoadingScreens/010",
	"UI/LoadingScreens/011",
	"UI/LoadingScreens/asteroid_01",
	"UI/LoadingScreens/asteroid_02",
	"UI/LoadingScreens/asteroid_03",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_01_Worlds",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_02_Pillars",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_03_Picnic",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_04_StarLake",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_05_Fireworks",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_06_Rain",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_07_Pines",
	"UI/LoadingScreens/GP_Green_Mars_Loading_Screen_08_Sand",
	"UI/LoadingScreens/underground_01",
	"UI/LoadingScreens/underground_02",
	"UI/LoadingScreens/underground_03",
}

g_FirstLoadingScreen = true

function MarsLoadingScreen:Open(...)
	self.image = g_FirstLoadingScreen and "UI/SplashScreen.tga" or table.rand(g_LoadingScreens)
	g_FirstLoadingScreen = false
	MarsBaseLoadingScreen.Open(self, ...)
end

DefineClass.MarsAutosaveScreen = {
	__parents = { "BaseLoadingScreen" },
	MouseCursor = "UI/Cursors/Loading.tga",
}

DefineClass.MarsDeleteGameScreen = {
	__parents = { "BaseLoadingScreen" },
	MouseCursor = "UI/Cursors/Loading.tga",
}

function LoadingScreenGetClassById(id)
	if id == "idSaveProfile" then
		return "BaseSavingScreen"
	elseif id == "idAutosaveScreen" then
		return "XMarsAutosaveScreen"
	elseif id == "idDeleteScreen" then
		return "XMarsDeleteGameScreen"
	elseif id == "idChangeCurrentMapSlot" then
		return "XChangeCurrentMapScreen"
	elseif id == "idQuickSaveScreen" then
		return "XMarsQuickSaveScreen"
	end
	return "XMarsLoadingScreen"
end