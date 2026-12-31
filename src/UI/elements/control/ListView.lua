local OOP = require("UI.OOP")
local Region = require("UI.elements.Region")
local ColorUtils = require("UI.lib.ColorUtils")

local ListView = OOP.class("ListView", Region)

function ListView:initialize(x, y, width, height, backgroundColor, textColor, selectedBackgroundColor, selectedTextColor, items, rowHeight)
	ListView.super.initialize(self, x, y, width, height)
	self.backgroundColor = backgroundColor or ColorUtils:new(0x202020, false)
	self.textColor = textColor or ColorUtils:new(0xFFFFFF, false)
	self.selectedBackgroundColor = selectedBackgroundColor or ColorUtils:new(0x245A88, false)
	self.selectedTextColor = selectedTextColor or ColorUtils:new(0xFFFFFF, false)
	self.rowHeight = math.max(1, math.floor(tonumber(rowHeight) or 1))
	self.items = items or {}
	if type(self.items) ~= "table" then error("ListView items must be a table") end
	self.selectedIndex = nil
	self.scrollOffset = 0
	self.onSelectionChanged = nil
	self:_clampScrollOffset()
end

function ListView:getVisibleRowCount()
	return math.max(0, math.floor((self.height or 0) / self.rowHeight))
end

function ListView:getSelectedItem()
	return self.selectedIndex and self.items[self.selectedIndex] or nil
end

function ListView:_clampScrollOffset()
	local maxOffset = math.max(0, #self.items - self:getVisibleRowCount())
	self.scrollOffset = math.max(0, math.min(maxOffset, math.floor(self.scrollOffset or 0)))
end

function ListView:setItems(items)
	if type(items) ~= "table" then error("ListView items must be a table") end
	self.items = items
	if self.selectedIndex and self.selectedIndex > #items then self.selectedIndex = nil end
	self:_clampScrollOffset()
	self:setNeedsRedraw(true)
end

function ListView:addItem(item)
	table.insert(self.items, item)
	self:_clampScrollOffset()
	self:setNeedsRedraw(true)
	return #self.items
end

function ListView:removeItem(index)
	if type(index) ~= "number" or index < 1 or index > #self.items then return nil end
	local oldIndex, oldItem = self.selectedIndex, self:getSelectedItem()
	local removed = table.remove(self.items, index)
	if self.selectedIndex == index then
		self.selectedIndex = nil
	elseif self.selectedIndex and self.selectedIndex > index then
		self.selectedIndex = self.selectedIndex - 1
	end
	self:_clampScrollOffset()
	self:setNeedsRedraw(true)
	if oldIndex ~= self.selectedIndex and self.onSelectionChanged then
		self.onSelectionChanged(self, self.selectedIndex, self:getSelectedItem(), oldIndex, oldItem)
	end
	return removed
end

function ListView:clear()
	self.items = {}
	self.selectedIndex = nil
	self.scrollOffset = 0
	self:setNeedsRedraw(true)
end

function ListView:setSelectedIndex(index)
	if index ~= nil then
		if type(index) ~= "number" then return false end
		index = math.floor(index)
		if index < 1 or index > #self.items then return false end
	end
	if index == self.selectedIndex then return false end
	local oldIndex, oldItem = self.selectedIndex, self:getSelectedItem()
	self.selectedIndex = index
	if index and index <= self.scrollOffset then
		self.scrollOffset = index - 1
	elseif index and index > self.scrollOffset + self:getVisibleRowCount() then
		self.scrollOffset = index - self:getVisibleRowCount()
	end
	self:_clampScrollOffset()
	self:setNeedsRedraw(true)
	if self.onSelectionChanged then
		self.onSelectionChanged(self, index, self:getSelectedItem(), oldIndex, oldItem)
	end
	return true
end

function ListView:onClick(clickX, clickY)
	if not self:isCoordinateInRegion(clickX, clickY) then return end
	local row = math.floor((clickY - self.y) / self.rowHeight) + 1 + self.scrollOffset
	if row >= 1 and row <= #self.items then self:setSelectedIndex(row) end
end

function ListView:onScroll(scrollX, scrollY, direction)
	if not self:isCoordinateInRegion(scrollX, scrollY) or type(direction) ~= "number" or direction == 0 then
		return false
	end
	local oldOffset = self.scrollOffset
	self.scrollOffset = self.scrollOffset - (direction > 0 and 1 or -1)
	self:_clampScrollOffset()
	if oldOffset ~= self.scrollOffset then
		self:setNeedsRedraw(true)
		return true
	end
	return false
end

local function itemText(item)
	if type(item) == "table" then item = item.text or item.label or item.value end
	if item == nil then return "" end
	return (string.gsub(tostring(item), "[\r\n\t]", " "))
end

function ListView:draw(gpu)
	if self.width <= 0 or self.height <= 0 then
		self:setNeedsRedraw(false)
		return
	end
	local oldForeground, oldForegroundPalette = gpu.getForeground()
	local oldBackground, oldBackgroundPalette = gpu.getBackground()
	local bg, bgPalette = self.backgroundColor:get()
	gpu.setBackground(bg, bgPalette)
	gpu.fill(self.x, self.y, self.width, self.height, " ")
	local visibleRows = self:getVisibleRowCount()
	for visibleIndex = 1, visibleRows do
		local itemIndex = self.scrollOffset + visibleIndex
		if itemIndex > #self.items then break end
		local rowY = self.y + (visibleIndex - 1) * self.rowHeight
		local isSelected = itemIndex == self.selectedIndex
		local rowBackground, rowBackgroundPalette = (isSelected and self.selectedBackgroundColor or self.backgroundColor):get()
		local rowForeground, rowForegroundPalette = (isSelected and self.selectedTextColor or self.textColor):get()
		gpu.setBackground(rowBackground, rowBackgroundPalette)
		gpu.fill(self.x, rowY, self.width, self.rowHeight, " ")
		local text = itemText(self.items[itemIndex])
		if string.len(text) > self.width then text = string.sub(text, 1, self.width) end
		gpu.setForeground(rowForeground, rowForegroundPalette)
		if text ~= "" then
			gpu.set(self.x, rowY + math.floor((self.rowHeight - 1) / 2), text)
		end
	end
	gpu.setForeground(oldForeground, oldForegroundPalette)
	gpu.setBackground(oldBackground, oldBackgroundPalette)
	self:setNeedsRedraw(false)
end

return ListView

