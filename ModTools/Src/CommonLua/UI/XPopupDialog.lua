DefineClass.XPopupDialog = {
	__parents = { "XDialog" },

	ZOrder = 100,
}

function XPopupDialog:OnSetFocus(...)
	HideGamepadCursor(self)
	XDialog.OnSetFocus(self, ...)
end

function XPopupDialog:OnKillFocus(...)
	ShowGamepadCursor(self)
	XDialog.OnKillFocus(self, ...)
end

function XPopupDialog:OnShortcut(shortcut, source, ...)
	if shortcut == "Escape" then
		self:Close()
		return "break"
	end
end