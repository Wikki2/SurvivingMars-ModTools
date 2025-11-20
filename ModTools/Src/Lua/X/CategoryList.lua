DefineClass.CategoryList = {
	__parents = {"XControl"},
	id = "idCategoryList",
	HandleMouse = false,
}

function CategoryList:Init()
	local ctrl = XWindow:new( {
		Dock = "bottom",
		LayoutMethod = "VList",
	},self) 

	--categories list
	local list = XWindow:new({
		HAlign = "center",
		HandleMouse = true,
		MaxHeight = 54,
		MinHeight = 54,
	}, ctrl)
	XSeparatedBlurRect:new({
		Id = "idCategoriesPadBlur",
		Mask = "UI/HUDRemaster/hud_background",
		Margins = box(-100, -5, -100, -5),
		FrameLeft = 295,
		FrameRight = 295,
		BlurRadius = 10, 
		TintColor = RGBA(255, 255, 255, 255),
	}, list)	
	XFrame:new({
		Id = "idCategoriesPad",
		Image = "UI/HUDRemaster/hud_background",
		Margins = box(-100, -5, -100, -5),
		FrameBox = box(295, 5, 295, 5),
		Transparency = 76,
		IdNode = false,
	}, list)
	XWindow:new({
		Id = "idCategoriesList",
		LayoutMethod = "HList",
		LayoutHSpacing = -20,
		HAlign =  "center",
		VAlign =  "center",
		Pading	 = box(0, 5, 0, 5),
	}, list)
	--category title
	local win = XWindow:new({
		Margins = box(0, -1, 0,0 ),
	},ctrl)
	XSeparatedBlurRect:new({
		Id = "idCatBkgBlur",
		Mask = "UI/CommonRemaster/bm_category_title",
		Margins = box(0, -5, 0,-5 ),
		MinWidth = 300,
		HAlign = "center",
		BlurRadius = 10, 
		TintColor = RGBA(255, 255, 255, 255),
	}, win)	
	XFrame:new({
		Id = "idCatBkg",
		Image =  "UI/CommonRemaster/bm_category_title",
		Margins = box(0, -5, 0,-5 ),
		MinWidth = 300,
		Transparency = 76,
		HAlign = "center",
		IdNode = false,
		HandleMouse = true,
	}, win)
	XLabel:new({
		Id = "idSelectedCat",
		HAlign = "center",
		VAlign = "center",
		HandleKeyboard = false,
		TextStyle = "CategoryTitleR",
		Text = "",
		Translate = true,
		MinHeight = 42,
		MaxHeight = 42,
	}, win)
	
	self.idSelectedCat:SetText("")	
	if IsUIStyleUsingGamepad() then
		XImage:new({
			Id = "idGamepadHintLeft",
			Dock = "left",
			VAlign = "center",
			Image = GetPlatformSpecificImagePath("LB"),
		}, list)
		XImage:new({
			Id = "idGamepadHintRight",
			Dock = "right",
			VAlign = "center",
			Image = GetPlatformSpecificImagePath("RB"),
		}, list)
	end
end
