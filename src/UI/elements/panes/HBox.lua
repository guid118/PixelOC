local OOP = require("UI.OOP")
local Box = require("UI.elements.panes.Box")

local HBox = OOP.class("HBox", Box)

function HBox:initialize(x, y, width, height, color, spacing, padding)
	HBox.super.initialize(self, x, y, width, height, color, spacing, padding, "horizontal")
end

return HBox
