DefineClass.XFrame = {
	__parents = { "XControl" },
	
	properties = {
		{ category = "Image", id = "Image", name = "Frame image", editor = "ui_image", default = "", invalidate = true, },
		{ category = "Image", id = "ImageScale", name = "Frame scale", editor = "point2d", default = point(1000, 1000), invalidate = true, lock_ratio = true, },
		{ category = "Image", id = "FrameBox", name = "Frame box", editor = "padding", default = box(0, 0, 0, 0), invalidate = true, },
		{ category = "Image", id = "Rows", editor = "number", default = 1, invalidate = true, },
		{ category = "Image", id = "Columns", editor = "number", default = 1, invalidate = true, },
		{ category = "Image", id = "Row", editor = "number", default = 1, invalidate = true, },
		{ category = "Image", id = "Column", editor = "number", default = 1, invalidate = true, },
		{ category = "Image", id = "TileFrame", editor = "bool", default = false, invalidate = true, },
		{ category = "Image", id = "SqueezeX", editor = "bool", default = true, invalidate = true, },
		{ category = "Image", id = "SqueezeY", editor = "bool", default = true, invalidate = true, },
		{ category = "Image", id = "TransparentCenter", editor = "bool", default = false, invalidate = true, },
		{ category = "Image", id = "FlipX", editor = "bool", default = false, invalidate = true, },
		{ category = "Image", id = "FlipY", editor = "bool", default = false, invalidate = true, },
		{ category = "Image", id = "Desaturation", editor = "number", default = 0, min = 0, max = 255, slider = true, invalidate = true, },
		{ category = "Image", id = "DisabledDesaturation", editor = "number", default = 0, min = 0, max = 255, slider = true, invalidate = true, },
	},
	EditorIcon = "CommonAssets/UI/XWindow/XFrame.png",
	Background = RGB(255, 255, 255),
	FocusedBackground = RGB(255, 255, 255),
	HandleMouse = false,
	image_id = const.InvalidResourceID,
	image_obj = false,
}

function XFrame:Init()
	self:SetImage(self.Image, true)
end

function XFrame:Done()
	if self.image_obj ~= false then
		self.image_obj:ReleaseRef()
		self.image_obj = false
	end
end

function XFrame:CalcDesaturation()
	return self:GetEnabled() and self.Desaturation or self.DisabledDesaturation
end

local InvalidResourceID = const.InvalidResourceID
function XFrame:SetImage(image, force)
	if self.Image == (image or "") and not force then return end	
	self.Image = image or nil

	self:DeleteThread("LoadImage")
	if (self.Image or "") == "" then
		return
	end
	
	if self.image_obj ~= false then
		self.image_obj:ReleaseRef()
		self.image_obj = false
	end
	
	self.Image = GetImageIDString(self.Image)
	self.image_id = ResourceManager.GetResourceID(self.Image)
	if self.image_id == InvalidResourceID then
		printf("once", "Could not load image %s!", self.Image or "")
		return
	end
	
	self.image_obj = ResourceManager.GetResource(self.image_id)
	if self.image_obj then
		self:InvalidateMeasure()
		self:Invalidate()
	else
		self:CreateThread("LoadImage", function(self)
			self.image_obj = AsyncGetResource(self.image_id)
			self:InvalidateMeasure()
			self:Invalidate()
		end, self)
	end
end

function XFrame:Measure(preferred_width, preferred_height)
	local width, height = XControl.Measure(self, preferred_width, preferred_height)
	if self.image_id ~= InvalidResourceID and (not self.SqueezeX or not self.SqueezeY) then
		local image_width, image_height = ResourceManager.GetMetadataTextureSizeXY(self.image_id)
		image_width, image_height = ScaleXY(self.scale, ScaleXY(self.ImageScale, (image_width or 0) / self.Columns, (image_height or 0) / self.Rows))
		if not self.SqueezeX then
			width = Max(image_width, width)
		end
		if not self.SqueezeY then
			height = Max(image_height, height)
		end
	end
	return width, height
end

local UIL = UIL
local rgbWhite = RGB(255, 255, 255)
function XFrame:DrawBackground()
	if self.image_id ~= InvalidResourceID then
		local color = self:CalcBackground()
		if GetAlpha(color) == 0 then return end
		local desaturation = UIL.GetDesaturation()
		UIL.SetDesaturation(self:CalcDesaturation())
		UIL.SetColor(color)
		local scaleX, scaleY = ScaleXY(self.scale, self.ImageScale:xy())
		UIL.DrawFrame(self.image_id, self.box, self.Rows, self.Columns, self:GetRow(), self:GetColumn(),
			self.FrameBox, not self.TileFrame, self.TransparentCenter, scaleX, scaleY, self.FlipX, self.FlipY)
		UIL.SetColor(rgbWhite)
		UIL.SetDesaturation(desaturation)
	else
		XControl.DrawBackground(self)
	end
end


----- XFrameProgress

local PushClipRect = UIL.PushClipRect
local PopClipRect = UIL.PopClipRect

DefineClass.XFrameProgress = {
	__parents = { "XFrame", "XProgress" },
	properties = {
		{ category = "Image", id = "ProgressImage", name = "Progress frame image", editor = "ui_image", default = "", invalidate = true, },
		{ category = "Image", id = "ProgressFrameBox", name = "Progress frame box", editor = "padding", default = box(0, 0, 0, 0), invalidate = true, },
		{ category = "Image", id = "ProgressTileFrame", editor = "bool", default = false, invalidate = true, },
		{ category = "Image", id = "SeparatorImage", name = "Separator Image", editor = "ui_image", default = "", invalidate = true, },
		{ category = "Image", id = "SeparatorOffset", name = "Separator Offset", editor = "number", default = 0, invalidate = true, },
		
		{ category = "Progress", id = "BarColor", name = "Bar Color", editor = "color", default = RGB(255, 255, 255) },
	},
	EditorIcon = XFrame.EditorIcon,
	SqueezeY = false,
	separator_x = 0,
	separator_y = 0,
	TimeProgressInt = false,
}

function XFrameProgress:Init(parent, context)
	local h = self.Horizontal
	local progress_halign
	local progress_valign
	if self.ProgressClip then
		progress_halign = h and "stretch" or "center"
		progress_valign = h and "center" or "stretch"
	else
		progress_halign = h and "left" or "center"
		progress_valign = h and "center" or "bottom"
	end
	local progress = XFrame:new({
		Id = "idProgress",
		HAlign = progress_halign,
		VAlign = progress_valign,
		SqueezeY = not h,
		SqueezeX = h,
		DrawBackground = function(self)
			local clip = self.parent.ProgressClip and not self.TimeProgressInt
			if clip then
				local parent = self.parent
				local progress, max_progress = parent.Progress, Max(1, parent.MaxProgress)
				local min = ScaleXY(self.scale, parent.MinProgressSize)
				local min_x, min_y = self.content_box:minxyz()
				local width, height = self.content_box:sizexyz()
				if parent.Horizontal then
					local clip_width = (max_progress == 0) and min or min + (width - min) * progress / max_progress
					PushClipRect(min_x, min_y, min_x + clip_width, min_y + height, true)
				else
					local clip_height = (max_progress == 0) and min or min + (height - min) * progress / max_progress
					PushClipRect(min_x, min_y + height - clip_height, min_x + width, min_y + height, true)
				end
			end
			XFrame.DrawBackground(self)
			if clip then
				PopClipRect()
			end
		end,
		DrawContent = function(self)
			local parent = self.parent
			local image = parent.SeparatorImage
			if image ~= "" then
				local separator_x, separator_y = parent.separator_x, parent.separator_y
				local b = self.box
				local scale_x, scale_y = self.scale:xy()
				local offset = parent.SeparatorOffset * scale_x / 1000
				local rect
				local progressRatio = MulDivRound(parent.Progress, 1000, parent.MaxProgress)
				if parent.Horizontal then
					local w = MulDivRound(b:sizex(), progressRatio, 1000)
					b = sizebox(b:minx(), b:miny(), w, b:sizey())
					local right_spill = offset - ((parent.measure_width - self.measure_width) * scale_x / 1000)
					right_spill = Max(right_spill, 0)
					rect = box(Max(b:minx(), b:maxx() - separator_x - offset) + offset, b:miny(), Max(b:minx() + offset, b:maxx() - right_spill), b:maxy())
				else
					local h = MulDivRound(b:sizey(), progressRatio, 1000)
					b = sizebox(b:minx(), b:miny(), b:sizex(), h)
					local up_spill = offset - (b:miny() * scale_y / 1000)
					up_spill = Max(up_spill, 0)
					rect = box(b:minx(), Min(b:maxy() - offset, b:miny() + up_spill), b:maxx(), Min(b:maxy(), b:miny() + separator_y + offset) - offset)
				end
				UIL.DrawImage(image, rect, box(0, 0, separator_x, separator_y))
			end
		end,
	}, self, context)
	progress:SetImage(self.ProgressImage)
	progress:SetFrameBox(self.ProgressFrameBox)
	progress:SetTileFrame(self.ProgressTileFrame)
	progress:SetBackground(self:CalcBarColor())
	self:SetSqueezeY(not h)
	self:SetSqueezeX(h)
end

function XFrameProgress:CalcBarColor()
	return self.BarColor
end

LinkPropertyToChild(XFrameProgress, "ProgressImage", "idProgress", "Image")
LinkPropertyToChild(XFrameProgress, "ProgressFrameBox", "idProgress", "FrameBox")
LinkPropertyToChild(XFrameProgress, "ProgressTileFrame", "idProgress", "TileFrame")

function XFrameProgress:SetHorizontal(h)
	self.Horizontal = h
	local progress = self.idProgress
	if self.ProgressClip then
		progress:SetHAlign(h and "stretch" or "center")
		progress:SetVAlign(h and "center" or "stretch")
	else
		progress:SetHAlign(h and "left" or "center")
		progress:SetVAlign(h and "center" or "bottom")
	end
	progress:SetSqueezeY(not h)
	progress:SetSqueezeX(h)
	self:SetSqueezeY(not h)
	self:SetSqueezeX(h)
	self:InvalidateMeasure()
end

function XFrameProgress:SetProgressClip(clip)
	if self.ProgressClip == clip then return end
	self.ProgressClip = clip
	-- update the progress frame alignment
	self:SetHorizontal(self.Horizontal)
	self:Invalidate()
end

function XFrameProgress:SetSeparatorImage(image)
	image = image or false
	if self.SeparatorImage ~= image then
		self.SeparatorImage = image
		self.separator_x, self.separator_y = UIL.MeasureImage(image)
		self:Invalidate()
	end
end

function XFrameProgress:OnContextUpdate(context, ...)
	self.idProgress:SetBackground(self:CalcBarColor())
	XProgress.OnContextUpdate(self, context, ...)
end

function XFrameProgress:OnPropUpdate(context, prop_meta, value)
	if not self.TimeProgressInt then
		XProgress.OnPropUpdate(self, context, prop_meta, value)
	end
end

function XFrameProgress:SetTimeProgress(start_time, end_time, bGameTime, emptying)
	local prev = self.TimeProgressInt
	if prev and prev.start == start_time and prev.duration + prev.start == end_time and
		not bGameTime == not IsFlagSet(prev.flags or 0, const.intfGameTime) then
		-- setting the same time progress
		return
	end
	self.idProgress:RemoveModifier(prev)
	self.TimeProgressInt = nil
	if start_time and end_time then
		self.TimeProgressInt = {
			id = "TimeProgressBar",
			type = const.intRect,
			OnLayoutComplete = IntRectTopLeftRelative,
			OnWindowMove = IntRectTopLeftRelative,
			targetRect = sizebox(0, 0, 0, 100),
			originalRect = sizebox(0, 0, 100, 100),
			duration = end_time - start_time,
			start = start_time,
			interpolate_clip = self.UseClipBox and const.interpolateClipOnly or true,
			flags = (not emptying and const.intfInverse or 0) + (bGameTime and const.intfGameTime or 0),
		}
		self.idProgress:AddInterpolation(self.TimeProgressInt)
		self:SetMaxProgress(100)
		self:SetProgress(100)
	end
end


----- ColoredSection

DefineClass.ColoredSectionProps = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Image", name = "Image", editor = "ui_image", default = false, invalidate = true, help = "Image used for the section.", },
		{ id = "ImageFrame", name = "Image frame", editor = "padding", default = box(0, 0, 0, 0), },
		{ id = "Color", name = "Color", editor = "color", default = false, help = "Color of the progress bar.", },
		{ id = "RollovertText", name = "Rollover", editor = "text", default = false, translate = true, help = "The rollover text of the section.", },
		{ id = "RolloverTemplate", name = "Rollover template", editor = "choice", default = "", items = function() return XTemplateCombo("XRolloverWindow") end, },
		{ id = "Value", name = "Value", editor = "number", default = 0, help = "Value between 0 - 100. If the total value of the sections is not 100, the rest is displayed with the frame of the parent container." },
		{ id = "BindTo", name = "Bind to property", editor = "text", default = false, help = "Bind to id from the context.", },
		{ id = "InterpolationDuration", name = "Interpolation duration", editor = "number", default = 2000 },
		{ id = "InverseInterpolation", name = "Inverse interpolation", editor = "bool", default = false },
		{ id = "InterpolationStartValue", name = "Interpolation start value", editor = "number", default = -1, help = "Start value for the interpolation. If -1 then the section will not be interpolated." },
	},
}


----- XColoredSection

DefineClass.XColoredSection = {
	__parents = { "XFrame", "XPropControl" },
	EditorIcon = "CommonAssets/UI/XWindow/XFrame.png",
}


----- XColoredSectionsBar

DefineClass.XColoredSectionsBar = {
	__parents = { "XFrame", "XContextWindow" },
	properties = {
		{ category = "Colored sections", id = "Sections", name = "Sections", editor = "nested_list", base_class = "ColoredSectionProps", default = false, help = "List of segments that will form the progress bar." },
		{ category = "Progress", id = "MaxProgress", name = "Max progress", editor = "number", default = 100, },
		{ category = "Visual", id = "Easing", name = "Easing", editor = "combo", default = "linear", items = function(self) return GetEasingCombo() end, help = "Interpolation easing to be used of each section"},
		{ category = "Visual", id = "AlwaysStartFromTheBeginning", name = "Always start from the beginning", editor = "bool", default = false, help = "Interpolation will always start from the beginning of the section." },
	},
	EditorIcon = XFrame.EditorIcon,
	SqueezeY = false,
}

function XColoredSectionsBar:Init(parent, context)
	local total_sum = 0
	for idx, section in ipairs(self.Sections) do
		local section_frame = XColoredSection:new({
			Id = "idSectionFrame" .. idx,
			SqueezeY = false,
			HandleMouse = true,
			HAlign = "left",
			Measure = function(self, preferred_width, preferred_height)
				self.value = Min((self.value or section.Value) + self.parent.total_sum, 100)
				self.parent.total_sum = self.value
				local width, height = XControl.Measure(self, preferred_width, preferred_height)
				if self.image_id ~= InvalidResourceID and (not self.SqueezeX or not self.SqueezeY) then
					local image_width, image_height = ResourceManager.GetMetadataTextureSizeXY(self.image_id)
					image_width, image_height = ScaleXY(self.scale, ScaleXY(self.ImageScale, (image_width or 0) / self.Columns, (image_height or 0) / self.Rows))
					width = MulDivRound(self.parent.content_measure_width, self.value, self.parent.MaxProgress)
					if not self.SqueezeY then
						height = Max(image_height, height)
					end
				end
				return width, height
			end,
		}, self, context)
		
		section_frame:SetImage(section.Image)
		section_frame:SetFrameBox(section.ImageFrame)
		section_frame:SetBackground(section.Color)
		section_frame:SetRolloverText(section.RollovertText)
		section_frame:SetRolloverTemplate(section.RolloverTemplate)
		section_frame:SetRolloverAnchor("bottom")
		section_frame.BindTo = section.BindTo
	end
end

function XColoredSectionsBar:Measure(...)
	self.total_sum = 0
	return XFrame.Measure(self, ...)
end

function XColoredSectionsBar:OnLayoutComplete()
	local function CalcStartingPercentage(idx, new_value)
		if self.AlwaysStartFromTheBeginning then return end
		local old_value = table.get(self, "context", "old_value", idx)
		if not old_value or new_value == 0 then return end
		return MulDivRound(old_value, 1000, new_value)
	end

	for idx, section in ipairs(self) do
		local section_prop = self.Sections[idx]
		if section_prop and section_prop.InterpolationStartValue >= 0 then
			section:AddInterpolation{
				type = const.intRect,
				duration = section_prop.InterpolationDuration,
				originalRect = box(0, 0, 1000, 1000),
				targetRect = sizebox(0, 0, CalcStartingPercentage(idx, section.value) or section_prop.InterpolationStartValue, 1000),
				flags = (section_prop.InverseInterpolation and 0 or const.intfInverse), -- make the default from left to right
				easing = self.Easing,
				OnWindowMove = IntRectTopLeftRelative,
				OnLayoutComplete = IntRectTopLeftRelative,
				autoremove = true,
				on_complete = function(self)
					self.context.old_value = table.create_set(self.context.old_value, idx, self.value)
				end
			}
		end
	end
	XFrame.OnLayoutComplete(self)
end

local Intersect2D = box().Intersect2D
function XColoredSectionsBar:DrawChildren(clip_box) -- draw children in reverse order so that the shortest section is on top
	local chidren_on_top
	local UseClipBox = self.UseClipBox
	for _, win in ripairs(self) do
		if win.visible and not win.outside_parent and (not UseClipBox or Intersect2D(win.box, clip_box) ~= const.irOutside) then
			if win.DrawOnTop then
				chidren_on_top = true
			else
				win:DrawWindow(clip_box)
			end
		end
	end
	if chidren_on_top then
		for _, win in ipairs(self) do
			if win.DrawOnTop and win.visible and not win.outside_parent and (not UseClipBox or Intersect2D(win.box, clip_box) ~= const.irOutside) then
				win:DrawWindow(clip_box)
			end
		end
	end
end