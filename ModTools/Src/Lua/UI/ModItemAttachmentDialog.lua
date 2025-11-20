--------------------------------------------------------------------------------------------------------------------------------------------
DefineClass.ModItemAttachmentDialogClass = {
	__parents = {"MouseTrackWin"},
	camera = false,
	MarginPolicy = "AddSafeArea",
}

function ModItemAttachmentDialogClass:Init()
	self:SetModal()
	self.camera = {GetCamera()}
	OnGameEnterEditor()
	XSuppressInputLayer:new(nil, self)
	XPauseLayer:new({togglePauseDialog = false}, self)
end

function ModItemAttachmentDialogClass:Done()
	if self.camera then
		SetCamera(table.unpack(self.camera))
		self.camera = false
	end
	OnGameExitEditor()
end

function ModItemAttachmentDialogClass:OnShortcut(shortcut, source, repeated)
	if not repeated then
		if shortcut == "X" then
			self.idAxisX:SetToggled(true)
			return "break"
		elseif shortcut == "-X" then
			self.idAxisX:SetToggled(false)
			return "break"
		end
		
		if shortcut == "C" then
			self.idAxisY:SetToggled(true)
			return "break"
		elseif shortcut == "-C" then
			self.idAxisY:SetToggled(false)
			return "break"
		end
		
		if shortcut == "Z" then
			self.idAxisZ:SetToggled(true)
			return "break"
		elseif shortcut == "-Z" then
			self.idAxisZ:SetToggled(false)
			return "break"
		end
		
		if shortcut == "Alt" then
			self.idParent:SetToggled(true)
			return "break"
		elseif shortcut == "-Alt" then
			self.idParent:SetToggled(false)
			return "break"
		end
	end
end