local OOP = require("UI.OOP")
local Box = require("UI.elements.panes.Box")

local VBox = OOP.class("VBox", Box)

function VBox:initialize(x, y, width, height, color, spacing, padding)
	VBox.super.initialize(self, x, y, width, height, color, spacing, padding, "vertical")
end

return VBox
