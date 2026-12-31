package.path = "src/?.lua;src/?/init.lua;tests/host/?.lua;" .. package.path

local mocks = require("mocks").install()
local passed = 0
local failed = 0

local function test(name, callback)
    local ok, err = pcall(callback)
    if ok then
        passed = passed + 1
        print("PASS " .. name)
    else
        failed = failed + 1
        io.stderr:write("FAIL " .. name .. ": " .. tostring(err) .. "\n")
    end
end

local function equal(actual, expected, message)
    if actual ~= expected then
        error((message or "values differ") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual), 2)
    end
end

local function findCall(name)
    for _, call in ipairs(mocks.state.gpuCalls) do
        if call.name == name then return call end
    end
end

test("class construction and inheritance", function()
    local OOP = require("UI.OOP")
    local Region = require("UI.elements.Region")
    local Color = require("UI.lib.ColorUtils")
    local ColoredRegion = require("UI.elements.ColoredRegion")
    local color = Color:new(0x123456, false)
    local region = Region:new(3, 4, 5, 6)
    local colored = ColoredRegion:new(1, 2, 3, 4, color)

    equal(region.x, 3)
    equal(region.y, 4)
    equal(region.width, 5)
    equal(getmetatable(colored), ColoredRegion)
    equal(getmetatable(ColoredRegion).__index, Region)
    equal(OOP.class("Child", Region).super, Region)
end)

test("inclusive region bounds and global/local coordinates", function()
    local Region = require("UI.elements.Region")
    local Pane = require("UI.elements.panes.Pane")
    local Color = require("UI.lib.ColorUtils")
    local parent = Pane:new(10, 20, 30, 12, Color:new(0, false))
    local child = Region:new(4, 3, 5, 2)
    child.parent = parent

    equal(child:isCoordinateInRegion(4, 3), true)
    equal(child:isCoordinateInRegion(8, 4), true)
    equal(child:isCoordinateInRegion(9, 4), false)
    local globalX, globalY = child:getGlobalCoordinates()
    equal(globalX, 13)
    equal(globalY, 22)
    local localX, localY = child:globalToLocal(15, 23)
    equal(localX, 3)
    equal(localY, 2)
end)

test("redraw state propagates to parent", function()
    local Region = require("UI.elements.Region")
    local parent = { needsRedraw = false }
    local child = Region:new(1, 1, 2, 2)
    child.parent = parent

    child:setNeedsRedraw(false)
    child:setNeedsRedraw(true)
    equal(parent.needsRedraw, true)
    equal(child.needsRedraw, true)
end)

test("colored region draws and restores GPU background", function()
    local Color = require("UI.lib.ColorUtils")
    local ColoredRegion = require("UI.elements.ColoredRegion")
    local color = Color:new(0xABCDEF, false)
    local region = ColoredRegion:new(2, 3, 4, 5, color)

    region:draw(mocks.gpu)

    local fill = findCall("fill")
    equal(fill[1], 2)
    equal(fill[2], 3)
    equal(fill[3], 4)
    equal(fill[4], 5)
    equal(fill[5], " ")
    equal(mocks.state.background, 0x000000)
    equal(region.needsRedraw, false)
end)

test("pane draws children through a temporary GPU buffer and releases it", function()
    local Color = require("UI.lib.ColorUtils")
    local Pane = require("UI.elements.panes.Pane")
    local child = {}
    child.draw = function() child.drawn = true end
    local pane = Pane:new(7, 8, 10, 6, Color:new(0x101010, false))
    pane:addChild(child)

    pane:draw(mocks.gpu)

    equal(child.drawn, true)
    equal(pane.needsRedraw, false)
    equal(mocks.state.activeBuffer, 0)
    equal(next(mocks.state.buffers), nil)
    local blit = findCall("bitblt")
    equal(blit[1], 0)
    equal(blit[2], 7)
    equal(blit[3], 8)
    equal(blit[6], 1)
end)

test("palette requests allocate a slot and reuse matching colors", function()
    local Color = require("UI.lib.ColorUtils")
    Color.setGPU(mocks.gpu)
    local first = Color.requestPaletteColor(0x334455)
    local second = Color.requestPaletteColor(0x334455)
    local index, isPalette = first:get()
    local reusedIndex, reusedIsPalette = second:get()

    equal(index, 0)
    equal(isPalette, true)
    equal(reusedIndex, index)
    equal(reusedIsPalette, true)
    equal(mocks.state.palette[index], 0x334455)
end)

print(string.format("\nHost tests: %d passed, %d failed", passed, failed))
if failed > 0 then error(string.format("%d host test(s) failed", failed)) end

