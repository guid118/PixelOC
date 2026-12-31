local OOP = require("UI.OOP")
local Pane = require("UI.elements.panes.Pane")

local Box = OOP.class("Box", Pane)

function Box:initialize(x, y, width, height, color, spacing, padding, orientation)
	Box.super.initialize(self, x, y, width, height, color)
	self.spacing = math.max(0, math.floor(tonumber(spacing) or 0))
	self.padding = math.max(0, math.floor(tonumber(padding) or 0))
	self.orientation = orientation == "horizontal" and "horizontal" or "vertical"
end

function Box:addChild(element)
	Box.super.addChild(self, element)
	self:layoutChildren()
	return element
end

function Box:removeChild(element)
	Box.super.removeChild(self, element)
	self:layoutChildren()
end

function Box:layoutChildren()
	local cursor = self.padding + 1
	for _, child in ipairs(self.children or {}) do
		if self.orientation == "horizontal" then
			child.x = cursor
			child.y = self.padding + 1
			cursor = cursor + math.max(0, child.width or 0) + self.spacing
		else
			child.x = self.padding + 1
			child.y = cursor
			cursor = cursor + math.max(0, child.height or 0) + self.spacing
		end
	end
	self:setNeedsRedraw(true)
end

function Box:setSpacing(spacing)
	self.spacing = math.max(0, math.floor(tonumber(spacing) or 0))
	self:layoutChildren()
end

function Box:setPadding(padding)
	self.padding = math.max(0, math.floor(tonumber(padding) or 0))
	self:layoutChildren()
end

return Box
