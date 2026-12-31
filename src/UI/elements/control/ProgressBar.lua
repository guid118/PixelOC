local OOP = require("UI.OOP")
local Region = require("UI.elements.Region")
local ColorUtils = require("UI.lib.ColorUtils")

local ProgressBar = OOP.class("ProgressBar", Region)

function ProgressBar:initialize(x, y, width, height, backgroundColor, fillColor, value, minValue, maxValue, showText, textColor)
	ProgressBar.super.initialize(self, x, y, width, height)
	self.backgroundColor = backgroundColor or ColorUtils:new(0x303030, false)
	self.fillColor = fillColor or ColorUtils:new(0x32CD32, false)
	self.textColor = textColor or ColorUtils:new(0xFFFFFF, false)
	self.minValue = minValue or 0
	self.maxValue = maxValue or 100
	if self.maxValue <= self.minValue then
		error("ProgressBar maxValue must be greater than minValue")
	end
	self.showText = not not showText
	self.value = self.minValue
	self.onValueChanged = nil
	self:setValue(value == nil and self.minValue or value)
end

function ProgressBar:getValue()
	return self.value
end

function ProgressBar:getProgress()
	return (self.value - self.minValue) / (self.maxValue - self.minValue)
end

function ProgressBar:setValue(value)
	value = tonumber(value)
	if not value then return false end
	value = math.max(self.minValue, math.min(self.maxValue, value))
	if value == self.value then return false end
	self.value = value
	self:setNeedsRedraw(true)
	if self.onValueChanged then self.onValueChanged(self, value) end
	return true
end

function ProgressBar:setRange(minValue, maxValue)
	minValue, maxValue = tonumber(minValue), tonumber(maxValue)
	if not minValue or not maxValue or maxValue <= minValue then
		error("ProgressBar range requires maxValue greater than minValue")
	end
	self.minValue, self.maxValue = minValue, maxValue
	self.value = math.max(minValue, math.min(maxValue, self.value))
	self:setNeedsRedraw(true)
end

function ProgressBar:draw(gpu)
	if self.width <= 0 or self.height <= 0 then
		self:setNeedsRedraw(false)
		return
	end
	local oldForeground, oldForegroundPalette = gpu.getForeground()
	local oldBackground, oldBackgroundPalette = gpu.getBackground()
	local background, backgroundPalette = self.backgroundColor:get()
	local fill, fillPalette = self.fillColor:get()
	gpu.setBackground(background, backgroundPalette)
	gpu.fill(self.x, self.y, self.width, self.height, " ")
	local filledWidth = math.floor(self.width * self:getProgress() + 0.5)
	if filledWidth > 0 then
		gpu.setBackground(fill, fillPalette)
		gpu.fill(self.x, self.y, filledWidth, self.height, " ")
	end
	if self.showText then
		local text = tostring(math.floor(self:getProgress() * 100 + 0.5)) .. "%"
		if string.len(text) > self.width then text = string.sub(text, 1, self.width) end
		local textX = self.x + math.floor((self.width - string.len(text)) / 2)
		local textY = self.y + math.floor((self.height - 1) / 2)
		local textForeground, textPalette = self.textColor:get()
		gpu.setForeground(textForeground, textPalette)
		gpu.set(textX, textY, text)
	end
	gpu.setForeground(oldForeground, oldForegroundPalette)
	gpu.setBackground(oldBackground, oldBackgroundPalette)
	self:setNeedsRedraw(false)
end

return ProgressBar
