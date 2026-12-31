-- UI/elements/control/TextField.lua
local OOP = require("UI.OOP")
local Label = require("UI.elements.Label")
local event = require("event")
local keyboard = require("keyboard")
local computer = require("computer")
local Logger = require("UI.lib.Logger")

local TextField = OOP.class("TextField", Label)

-- Shared in-app clipboard (OpenComputers has no API to write to the player's OS clipboard)
TextField._clipboard = ""
TextField._focusedInstance = nil
TextField._globalListeners = {}
TextField._blinkTimerId = nil
TextField._listenersQueued = false

local MAX_UNDO_HISTORY = 50

local function isWordChar(ch)
    return ch ~= "" and string.match(ch, "[%w_]") ~= nil
end

local function isSpaceChar(ch)
    return ch ~= "" and string.match(ch, "%s") ~= nil
end

local function findPrevWordStart(text, pos)
    local i = pos - 1
    while i >= 1 and isSpaceChar(string.sub(text, i, i)) do
        i = i - 1
    end
    if i < 1 then return 1 end
    if isWordChar(string.sub(text, i, i)) then
        while i >= 1 and isWordChar(string.sub(text, i, i)) do
            i = i - 1
        end
    else
        while i >= 1 do
            local ch = string.sub(text, i, i)
            if isWordChar(ch) or isSpaceChar(ch) then
                break
            end
            i = i - 1
        end
    end
    return i + 1
end

local function findNextWordPos(text, pos)
    local len = string.len(text)
    local i = pos
    if i > len then return len + 1 end
    local ch = string.sub(text, i, i)
    if isSpaceChar(ch) then
        while i <= len and isSpaceChar(string.sub(text, i, i)) do
            i = i + 1
        end
        return i
    elseif isWordChar(ch) then
        while i <= len and isWordChar(string.sub(text, i, i)) do
            i = i + 1
        end
    else
        while i <= len do
            local c = string.sub(text, i, i)
            if isWordChar(c) or isSpaceChar(c) then
                break
            end
            i = i + 1
        end
    end
    while i <= len and isSpaceChar(string.sub(text, i, i)) do
        i = i + 1
    end
    return i
end

local function findWordBoundsAt(text, pos)
    local len = string.len(text or "")
    if len == 0 then
        return nil, nil
    end

    local idx = math.max(1, math.min(len, math.floor(pos or 1)))
    local ch = string.sub(text, idx, idx)
    local startPos = idx
    local endPos = idx + 1

    if isWordChar(ch) then
        while startPos > 1 and isWordChar(string.sub(text, startPos - 1, startPos - 1)) do
            startPos = startPos - 1
        end
        while endPos <= len and isWordChar(string.sub(text, endPos, endPos)) do
            endPos = endPos + 1
        end
    elseif isSpaceChar(ch) then
        while startPos > 1 and isSpaceChar(string.sub(text, startPos - 1, startPos - 1)) do
            startPos = startPos - 1
        end
        while endPos <= len and isSpaceChar(string.sub(text, endPos, endPos)) do
            endPos = endPos + 1
        end
    else
        while startPos > 1 do
            local prev = string.sub(text, startPos - 1, startPos - 1)
            if isWordChar(prev) or isSpaceChar(prev) then
                break
            end
            startPos = startPos - 1
        end
        while endPos <= len do
            local nextCh = string.sub(text, endPos, endPos)
            if isWordChar(nextCh) or isSpaceChar(nextCh) then
                break
            end
            endPos = endPos + 1
        end
    end

    return startPos, endPos
end

local function sanitizeSingleLine(text)
    if type(text) ~= "string" then return "" end
    -- Strip trailing line endings, flatten internal newlines/tabs to spaces, drop control bytes
    local cleaned = string.gsub(text, "[\r\n]+$", "")
    cleaned = string.gsub(cleaned, "[\r\n\t]+", " ")
    cleaned = string.gsub(cleaned, "[%z\1-\31\127]", "")
    return cleaned
end

function TextField.getClipboard()
    return TextField._clipboard
end

function TextField.setClipboard(text)
    TextField._clipboard = sanitizeSingleLine(text)
end

function TextField.hasFocusedField()
    return TextField._focusedInstance ~= nil
end

local function safeDispatch(eventLabel, handler)
    local ok, err = xpcall(handler, function(msg)
        if debug and debug.traceback then
            return debug.traceback(msg, 2)
        end
        return tostring(msg)
    end)
    if not ok then
        Logger.error("TextField " .. eventLabel .. " error: " .. tostring(err))
    end
end

function TextField._ensureGlobalListeners()
    -- Do not register if nothing is focused anymore (e.g. unfocused/shutdown before queued task ran)
    if not TextField._focusedInstance then return end

    local listeners = TextField._globalListeners
    if not listeners["key_down"] then
        local fn = function(eventName, address, charCode, keyCode, playerName)
            local focused = TextField._focusedInstance
            if not focused or not focused.isFocused then return end
            safeDispatch("key_down", function()
                focused:_onKeyDownHandler(eventName, address, charCode, keyCode, playerName)
            end)
        end
        event.listen("key_down", fn)
        listeners["key_down"] = fn
    end

    if not listeners["touch"] then
        local fn = function(eventName, address, x, y, button, playerName)
            local focused = TextField._focusedInstance
            if not focused or not focused.isFocused then return end
            safeDispatch("touch", function()
                focused:_onExternalTouchHandler(eventName, address, x, y, button, playerName)
            end)
        end
        event.listen("touch", fn)
        listeners["touch"] = fn
    end

    if not listeners["clipboard"] then
        local fn = function(eventName, address, value, playerName)
            local focused = TextField._focusedInstance
            if not focused or not focused.isFocused then return end
            safeDispatch("clipboard", function()
                focused:_onClipboardHandler(eventName, address, value, playerName)
            end)
        end
        event.listen("clipboard", fn)
        listeners["clipboard"] = fn
    end

    if not TextField._blinkTimerId then
        TextField._blinkTimerId = event.timer(0.1, function()
            local focused = TextField._focusedInstance
            if not focused or not focused.isFocused then return end
            local now = computer.uptime()
            local last = focused._lastBlinkTime or now
            if (now - last) >= (focused.cursorBlinkRate or 0.5) then
                focused._lastBlinkTime = now
                focused.showCursorChar = not focused.showCursorChar
                focused:setNeedsRedraw(true)
            end
        end, math.huge)
    end
end

local function scheduleGlobalListeners()
    local listeners = TextField._globalListeners
    if listeners["key_down"] and listeners["touch"] and listeners["clipboard"] and TextField._blinkTimerId then
        return
    end
    -- OpenOS automatically cancels event listeners and timers registered inside a thread.create()
    -- once that thread exits, so registration MUST run on the main thread.
    if type(_G.queueOnMainThread) == "function" then
        if not TextField._listenersQueued then
            TextField._listenersQueued = true
            _G.queueOnMainThread(function()
                TextField._listenersQueued = false
                safeDispatch("register_listeners", function()
                    TextField._ensureGlobalListeners()
                end)
            end)
        end
    else
        TextField._ensureGlobalListeners()
    end
end

function TextField._cleanupGlobalListeners()
    TextField._listenersQueued = false
    if TextField._blinkTimerId then
        event.cancel(TextField._blinkTimerId)
        TextField._blinkTimerId = nil
    end
    local listeners = TextField._globalListeners
    for eventName, fn in pairs(listeners) do
        event.ignore(eventName, fn)
        listeners[eventName] = nil
    end
end

function TextField:initialize(x, y, width, height, bgColor, initialText, textColor, maxLength, placeholder, filter, validator, placeholderColor)
    TextField.super.initialize(self, x, y, width, height, bgColor, initialText or "", textColor)
    if filter ~= nil and type(filter) ~= "function" then
        error("TextField filter must be a function or nil")
    end
    if validator ~= nil and type(validator) ~= "function" then
        error("TextField validator must be a function or nil")
    end

    self.isFocused = false
    self.cursorPos = string.len(self.displayText) + 1
    self.selectionAnchor = nil
    self.viewStart = 1
    self.originalText = self.displayText
    self.maxLength = maxLength
    self.placeholder = type(placeholder) == "string" and placeholder or ""
    self.placeholderColor = placeholderColor or textColor
    self.filter = filter
    self.validator = validator
    self.isValid = true
    self.validationMessage = nil

    self.undoStack = {}
    self.redoStack = {}
    self._lastActionKind = nil

    self.cursorBlinkRate = 0.5
    self._lastBlinkTime = nil
    self.showCursorChar = false

    self.multiClickInterval = 0.5
    self._lastClickTime = nil
    self._lastClickX = nil
    self._lastClickY = nil
    self._clickCount = 0
    if self.filter then
        local filtered = self:_filterText(self.displayText)
        if filtered then
            self.displayText = filtered
            self.originalText = filtered
        end
    end
    if self.maxLength and string.len(self.displayText) > self.maxLength then
        self.displayText = string.sub(self.displayText, 1, self.maxLength)
        self.originalText = self.displayText
    end
    self:_refreshValidation(self.displayText, true)
    -- self.eventListeners is initialized by Region:initialize
end

function TextField:_filterText(text)
    text = sanitizeSingleLine(text)
    if not self.filter then return text end
    local ok, filtered = pcall(self.filter, text, self)
    if not ok then
        Logger.error("TextField filter error: " .. tostring(filtered))
        return nil
    end
    if type(filtered) ~= "string" then return nil end
    return sanitizeSingleLine(filtered)
end

function TextField:_validateText(text)
    if not self.validator then return true, nil end
    local ok, valid, message = pcall(self.validator, text, self)
    if not ok then
        Logger.error("TextField validator error: " .. tostring(valid))
        return false, tostring(valid)
    end
    return not not valid, message and tostring(message) or nil
end

function TextField:_refreshValidation(text, initializing)
    local valid, message = self:_validateText(text or "")
    local changed = self.isValid ~= valid or self.validationMessage ~= message
    self.isValid = valid
    self.validationMessage = message
    if changed and not initializing and self.onValidationChanged then
        self.onValidationChanged(self, valid, message)
    end
    return valid, message
end

function TextField:validate(text)
    return self:_validateText(text ~= nil and text or self.displayText or "")
end

function TextField:setPlaceholder(placeholder, color)
    self.placeholder = type(placeholder) == "string" and placeholder or ""
    if color ~= nil then self.placeholderColor = color end
    self:setNeedsRedraw(true)
end

function TextField:setPlaceholderColor(color)
    self.placeholderColor = color
    self:setNeedsRedraw(true)
end

function TextField:setFilter(filter)
    if filter ~= nil and type(filter) ~= "function" then
        error("TextField filter must be a function or nil")
    end
    self.filter = filter
    local filtered = self:_filterText(self.displayText or "")
    if filtered then self:setText(filtered) end
end

function TextField:setValidator(validator)
    if validator ~= nil and type(validator) ~= "function" then
        error("TextField validator must be a function or nil")
    end
    self.validator = validator
    self:_refreshValidation(self.displayText or "")
end

function TextField:getText()
    if self.isFocused then
        return self.originalText
    else
        return self.displayText
    end
end

function TextField:getLiveText()
    return self.displayText
end

function TextField:setText(newText, internalSet)
    newText = self:_filterText(newText or "")
    if newText == nil then return false end
    local oldText = self.displayText
    if self.maxLength and string.len(newText) > self.maxLength then
        newText = string.sub(newText, 1, self.maxLength)
    end
    if oldText ~= newText or internalSet then
        Label.setText(self, newText)
        self.cursorPos = math.min(self.cursorPos, string.len(self.displayText) + 1)
        self.selectionAnchor = nil
        self:_updateViewStart()
        if not internalSet and self.onTextChanged then
            self.onTextChanged(self, oldText, self.displayText)
        end
        if self.isFocused then
            self.originalText = self.displayText
        end
        self:_refreshValidation(self.displayText)
    end
    return true
end

--region Selection Helpers
function TextField:hasSelection()
    return self.selectionAnchor ~= nil and self.selectionAnchor ~= self.cursorPos
end

function TextField:getSelectionRange()
    if not self:hasSelection() then
        return nil, nil
    end
    if self.selectionAnchor < self.cursorPos then
        return self.selectionAnchor, self.cursorPos
    else
        return self.cursorPos, self.selectionAnchor
    end
end

function TextField:getSelectedText()
    local selStart, selEnd = self:getSelectionRange()
    if not selStart then return "" end
    return string.sub(self.displayText or "", selStart, selEnd - 1)
end

function TextField:clearSelection()
    self.selectionAnchor = nil
end

function TextField:selectAll()
    local len = string.len(self.displayText or "")
    self.selectionAnchor = 1
    self.cursorPos = len + 1
    self._lastActionKind = nil
    self:_updateViewStart()
    self:setNeedsRedraw(true)
end

function TextField:selectWordAt(pos)
    local text = self.displayText or ""
    local selStart, selEnd = findWordBoundsAt(text, pos or self.cursorPos)
    if not selStart then
        self.selectionAnchor = nil
        self.cursorPos = 1
    else
        self.selectionAnchor = selStart
        self.cursorPos = selEnd
    end
    self._lastActionKind = nil
    self:_updateViewStart()
    self:setNeedsRedraw(true)
end

function TextField:_moveCursor(newPos, extendSelection)
    local len = string.len(self.displayText or "")
    newPos = math.max(1, math.min(len + 1, newPos))
    if extendSelection then
        if self.selectionAnchor == nil then
            self.selectionAnchor = self.cursorPos
        end
    else
        self.selectionAnchor = nil
    end
    self.cursorPos = newPos
    self._lastActionKind = nil
    self:_updateViewStart()
end
--endregion

--region Undo / Redo & Text Editing Helpers
function TextField:_pushUndoState(actionKind)
    if actionKind == "typing" and self._lastActionKind == "typing" then
        return
    end
    table.insert(self.undoStack, {
        text = self.displayText or "",
        cursorPos = self.cursorPos,
    })
    if #self.undoStack > MAX_UNDO_HISTORY then
        table.remove(self.undoStack, 1)
    end
    self.redoStack = {}
    self._lastActionKind = actionKind
end

function TextField:_applyTextChange(newText, newCursorPos, oldText)
    if self.maxLength and string.len(newText) > self.maxLength then
        newText = string.sub(newText, 1, self.maxLength)
    end
    self.displayText = newText
    self.originalText = newText
    self.cursorPos = math.max(1, math.min(string.len(newText) + 1, newCursorPos))
    self.selectionAnchor = nil
    self:_updateViewStart()
    if oldText ~= self.displayText and self.onTextChanged then
        self.onTextChanged(self, oldText, self.displayText)
    end
    self:_refreshValidation(self.displayText)
end

function TextField:_deleteSelection()
    local selStart, selEnd = self:getSelectionRange()
    if not selStart then return false end
    local text = self.displayText or ""
    local newText = string.sub(text, 1, selStart - 1) .. string.sub(text, selEnd)
    self:_applyTextChange(newText, selStart, text)
    return true
end

function TextField:_insertText(str, actionKind)
    str = self:_filterText(str)
    if str == nil then return false end
    if str == "" then return false end

    local text = self.displayText or ""
    local selStart, selEnd = self:getSelectionRange()
    local before, after

    if selStart then
        before = string.sub(text, 1, selStart - 1)
        after = string.sub(text, selEnd)
    else
        before = string.sub(text, 1, self.cursorPos - 1)
        after = string.sub(text, self.cursorPos)
    end

    if self.maxLength then
        local remaining = self.maxLength - (string.len(before) + string.len(after))
        if remaining <= 0 then
            if selStart then
                self:_pushUndoState(actionKind or "edit")
                self:_applyTextChange(before .. after, string.len(before) + 1, text)
                return true
            end
            return false
        end
        if string.len(str) > remaining then
            str = string.sub(str, 1, remaining)
        end
    end

    self:_pushUndoState(actionKind or "edit")
    local newText = before .. str .. after
    local newCursorPos = string.len(before) + string.len(str) + 1
    self:_applyTextChange(newText, newCursorPos, text)
    return true
end

function TextField:copy()
    if not self:hasSelection() then return false end
    TextField._clipboard = self:getSelectedText()
    return true
end

function TextField:cut()
    if not self:hasSelection() then return false end
    TextField._clipboard = self:getSelectedText()
    self:_pushUndoState("cut")
    self:_deleteSelection()
    self:setNeedsRedraw(true)
    return true
end

function TextField:paste(text)
    local toPaste = text ~= nil and text or TextField._clipboard
    local changed = self:_insertText(toPaste, "paste")
    if changed then
        self:setNeedsRedraw(true)
    end
    return changed
end

function TextField:undo()
    local state = table.remove(self.undoStack)
    if not state then return false end
    local currentText = self.displayText or ""
    table.insert(self.redoStack, {
        text = currentText,
        cursorPos = self.cursorPos,
    })
    self._lastActionKind = nil
    self:_applyTextChange(state.text, state.cursorPos, currentText)
    self:setNeedsRedraw(true)
    return true
end

function TextField:redo()
    local state = table.remove(self.redoStack)
    if not state then return false end
    local currentText = self.displayText or ""
    table.insert(self.undoStack, {
        text = currentText,
        cursorPos = self.cursorPos,
    })
    self._lastActionKind = nil
    self:_applyTextChange(state.text, state.cursorPos, currentText)
    self:setNeedsRedraw(true)
    return true
end
--endregion

function TextField:_updateViewStart()
    local width = self.width or 0
    if width <= 0 then
        self.viewStart = 1
        return
    end
    local textLen = string.len(self.displayText or "")
    local viewStart = self.viewStart or 1

    if self.isFocused then
        if self.cursorPos < viewStart then
            viewStart = self.cursorPos
        elseif self.cursorPos > viewStart + width - 1 then
            viewStart = self.cursorPos - width + 1
        end
        local maxViewStart = math.max(1, textLen - width + 2)
        viewStart = math.max(1, math.min(maxViewStart, viewStart))
    else
        local maxViewStart = math.max(1, textLen - width + 1)
        viewStart = math.max(1, math.min(maxViewStart, viewStart))
    end

    self.viewStart = viewStart
end

function TextField:_startBlinking()
    self:_resetCursorBlink()
end

function TextField:_stopBlinking()
    self._lastBlinkTime = nil
    if self.showCursorChar then
        self.showCursorChar = false
        self:setNeedsRedraw(true)
    end
end

function TextField:_resetCursorBlink()
    if not self.isFocused then return end
    self.showCursorChar = true
    self._lastBlinkTime = computer.uptime()
    self:setNeedsRedraw(true)
end

function TextField:_handleFocusLoss(calledByUnregister)
    if not self.isFocused then return end
    self.isFocused = false
    if TextField._focusedInstance == self then
        TextField._focusedInstance = nil
    end
    self.selectionAnchor = nil
    self._lastActionKind = nil
    self._lastClickTime = nil
    self._lastClickX = nil
    self._lastClickY = nil
    self._clickCount = 0
    self:_stopBlinking()
    self:_updateViewStart()
    -- Decide whether to commit or revert text. For now, assume text is live.
    -- self.displayText = self.originalText -- To revert on focus loss

    -- Unregister listeners if this was the focused field and unregisterListeners is not handling it
    -- (Global listeners stay active until unregisterListeners() cleans them up when nothing is focused)
    self:setNeedsRedraw(true)
end

function TextField:_localXToCursorPos(localX)
    local viewStart = self.viewStart or 1
    local len = string.len(self.displayText or "")
    local pos = math.floor(localX) + viewStart - 1
    return math.max(1, math.min(len + 1, pos))
end

function TextField:onClick(clickX, clickY)
    local hasCoords = type(clickX) == "number" and type(clickY) == "number"
    local localX, localY
    if hasCoords then
        localX = math.floor(clickX - self.x + 1)
        localY = math.floor(clickY - self.y + 1)
    end

    local now = computer.uptime()
    local isMultiClick = self._lastClickTime ~= nil
        and (now - self._lastClickTime) <= self.multiClickInterval
        and (not hasCoords or (localX == self._lastClickX and localY == self._lastClickY))

    if isMultiClick then
        self._clickCount = (self._clickCount % 3) + 1
    else
        self._clickCount = 1
    end

    self._lastClickTime = now
    self._lastClickX = localX
    self._lastClickY = localY

    local clickedPos = hasCoords and self:_localXToCursorPos(localX) or nil
    local wasFocused = self.isFocused

    if not wasFocused then
        self:setFocus(true, clickedPos)
    end

    if self._clickCount == 1 then
        if clickedPos then
            self:_moveCursor(clickedPos, false)
        end
    elseif self._clickCount == 2 then
        self:selectWordAt(clickedPos or self.cursorPos)
    elseif self._clickCount == 3 then
        self:selectAll()
    end

    if wasFocused then
        self:_resetCursorBlink()
    end
    self:setNeedsRedraw(true)
end

function TextField:setFocus(isFocused, initialCursorPos)
    if self.isFocused == isFocused then return end

    if isFocused then
        if TextField._focusedInstance and TextField._focusedInstance ~= self then
            TextField._focusedInstance:_handleFocusLoss(false)
        end
        self.isFocused = true
        TextField._focusedInstance = self
        self.originalText = self.displayText
        local len = string.len(self.displayText or "")
        if type(initialCursorPos) == "number" then
            self.cursorPos = math.max(1, math.min(len + 1, math.floor(initialCursorPos)))
        else
            self.cursorPos = len + 1
        end
        self.selectionAnchor = nil
        self._lastActionKind = nil
        self:_updateViewStart()
        scheduleGlobalListeners()
        self:_startBlinking()
    else
        self:_handleFocusLoss(false)
    end
    self:setNeedsRedraw(true)
end

-- Specific handler for external touch events
function TextField:_onExternalTouchHandler(_, _, x, y, _, _)
    -- Check if the touch is outside this TextField's bounds (convert global touch to local)
    if self.isFocused and type(x) == "number" and type(y) == "number" then
        local localX, localY = self:globalToLocal(x, y)
        if localX < 1 or localX > self.width or localY < 1 or localY > self.height then
            self:setFocus(false)
        end
    end
end

-- Specific handler for OpenComputers OS clipboard paste events (Shift+Insert / Middle Click)
function TextField:_onClipboardHandler(_, _, value, _)
    if not self.isFocused then return end
    if type(value) ~= "string" or value == "" then return end

    if self:paste(value) then
        self:_resetCursorBlink()
        self:setNeedsRedraw(true)
    end
end

-- Specific handler for key down events
function TextField:_onKeyDownHandler(eventName, address, charCode, keyCode, playerName)
    if not self.isFocused then return end -- Should not happen if listeners are managed correctly

    local keys = keyboard.keys
    local ctrl = keyboard.isControlDown()
    local shift = keyboard.isShiftDown()
    local alt = keyboard.isAltDown()
    local text = self.displayText or ""
    local len = string.len(text)

    if ctrl and not alt then
        if keyCode == keys.a then -- Ctrl+A: Select all
            self:selectAll()
            self:_resetCursorBlink()
            return
        elseif keyCode == keys.c then -- Ctrl+C: Copy selection to in-app clipboard
            self:copy()
            return
        elseif keyCode == keys.x then -- Ctrl+X: Cut selection to in-app clipboard
            if self:cut() then
                self:_resetCursorBlink()
            end
            return
        elseif keyCode == keys.v then -- Ctrl+V: Paste from in-app clipboard
            if self:paste() then
                self:_resetCursorBlink()
            end
            return
        elseif keyCode == keys.z then -- Ctrl+Z: Undo / Ctrl+Shift+Z: Redo
            if shift then
                self:redo()
            else
                self:undo()
            end
            self:_resetCursorBlink()
            return
        elseif keyCode == keys.y then -- Ctrl+Y: Redo
            self:redo()
            self:_resetCursorBlink()
            return
        elseif keyCode == keys.back then -- Ctrl+Backspace: Delete previous word
            if self:hasSelection() then
                self:_pushUndoState("delete")
                self:_deleteSelection()
            elseif self.cursorPos > 1 then
                local wordStart = findPrevWordStart(text, self.cursorPos)
                self:_pushUndoState("delete")
                local newText = string.sub(text, 1, wordStart - 1) .. string.sub(text, self.cursorPos)
                self:_applyTextChange(newText, wordStart, text)
            end
            self:_resetCursorBlink()
            self:setNeedsRedraw(true)
            return
        elseif keyCode == keys.delete then -- Ctrl+Delete: Delete next word
            if self:hasSelection() then
                self:_pushUndoState("delete")
                self:_deleteSelection()
            elseif self.cursorPos <= len then
                local wordEnd = findNextWordPos(text, self.cursorPos)
                self:_pushUndoState("delete")
                local newText = string.sub(text, 1, self.cursorPos - 1) .. string.sub(text, wordEnd)
                self:_applyTextChange(newText, self.cursorPos, text)
            end
            self:_resetCursorBlink()
            self:setNeedsRedraw(true)
            return
        elseif keyCode == keys.left then -- Ctrl+Left (with optional Shift)
            local target = findPrevWordStart(text, self.cursorPos)
            self:_moveCursor(target, shift)
            self:_resetCursorBlink()
            self:setNeedsRedraw(true)
            return
        elseif keyCode == keys.right then -- Ctrl+Right (with optional Shift)
            local target = findNextWordPos(text, self.cursorPos)
            self:_moveCursor(target, shift)
            self:_resetCursorBlink()
            self:setNeedsRedraw(true)
            return
        elseif keyCode == keys.home then -- Ctrl+Home
            self:_moveCursor(1, shift)
            self:_resetCursorBlink()
            self:setNeedsRedraw(true)
            return
        elseif keyCode == keys["end"] then -- Ctrl+End
            self:_moveCursor(len + 1, shift)
            self:_resetCursorBlink()
            self:setNeedsRedraw(true)
            return
        end
    end

    if keyCode == keys.enter or keyCode == keys.numpadenter then -- Enter
        if self.onSubmit then self.onSubmit(self) end
        self:setFocus(false)
        return
    elseif keyCode == 0x01 or keyCode == keys.escape then -- Escape
        if self:hasSelection() then
            self:clearSelection()
            self:_resetCursorBlink()
            self:setNeedsRedraw(true)
        else
            self:setFocus(false)
        end
        return
    elseif keyCode == keys.back then -- Backspace
        if self:hasSelection() then
            self:_pushUndoState("delete")
            self:_deleteSelection()
        elseif self.cursorPos > 1 then
            self:_pushUndoState("delete")
            local newText = string.sub(text, 1, self.cursorPos - 2) .. string.sub(text, self.cursorPos)
            self:_applyTextChange(newText, self.cursorPos - 1, text)
        end
    elseif keyCode == keys.delete then -- Delete
        if self:hasSelection() then
            self:_pushUndoState("delete")
            self:_deleteSelection()
        elseif self.cursorPos <= len then
            self:_pushUndoState("delete")
            local newText = string.sub(text, 1, self.cursorPos - 1) .. string.sub(text, self.cursorPos + 1)
            self:_applyTextChange(newText, self.cursorPos, text)
        end
    elseif keyCode == keys.left then -- Left
        if not shift and self:hasSelection() then
            local selStart = self:getSelectionRange()
            self:_moveCursor(selStart, false)
        else
            self:_moveCursor(self.cursorPos - 1, shift)
        end
    elseif keyCode == keys.right then -- Right
        if not shift and self:hasSelection() then
            local _, selEnd = self:getSelectionRange()
            self:_moveCursor(selEnd, false)
        else
            self:_moveCursor(self.cursorPos + 1, shift)
        end
    elseif keyCode == keys.home then -- Home
        self:_moveCursor(1, shift)
    elseif keyCode == keys["end"] then -- End
        self:_moveCursor(len + 1, shift)
    elseif charCode and charCode > 0 and charCode <= 255
        and not keyboard.isControl(charCode)
        and not (ctrl and not alt) then
        local char = string.char(charCode)
        local kind = isSpaceChar(char) and "space" or "typing"
        self:_insertText(char, kind)
    else
        return
    end

    self:_resetCursorBlink()
    self:setNeedsRedraw(true)
end

function TextField:_registerSpecificInputListeners()
    scheduleGlobalListeners()
end

function TextField:_unregisterSpecificInputListeners()
    if TextField._focusedInstance == nil then
        TextField._cleanupGlobalListeners()
    end
end

-- Override Region's unregisterListeners
function TextField:unregisterListeners()
    self:_handleFocusLoss(true)
    if TextField._focusedInstance == nil then
        TextField._cleanupGlobalListeners()
    end
    TextField.super.unregisterListeners(self)
end

function TextField:draw(gpu)
    if self.width <= 0 or self.height <= 0 then
        self:setNeedsRedraw(false)
        return
    end

    local pF, pFIsPalette = gpu.getForeground()
    local pB, pBIsPalette = gpu.getBackground()

    gpu.setBackground(self.color:get())
    gpu.fill(self.x, self.y, self.width, self.height, " ")

    self:_updateViewStart()
    local currentDisplay = self.displayText or ""
    local viewStart = self.viewStart
    local visibleText = string.sub(currentDisplay, viewStart, viewStart + self.width - 1)

    local textX = self.x
    local textY = math.floor(self.y + (self.height - 1) / 2)

    local displayColor = self.textColor
    if currentDisplay == "" and self.placeholder ~= "" and not self.isFocused then
        visibleText = string.sub(self.placeholder, 1, self.width)
        displayColor = self.placeholderColor or self.textColor
    end
    local displayForeground, displayPalette = displayColor:get()
    gpu.setForeground(displayForeground, displayPalette)
    gpu.set(textX, textY, visibleText)

    if self.isFocused then
        local hasSel = self:hasSelection()
        if hasSel then
            local selStart, selEnd = self:getSelectionRange()
            local visibleEnd = viewStart + string.len(visibleText) - 1
            local drawStart = math.max(selStart, viewStart)
            local drawEnd = math.min(selEnd - 1, visibleEnd)
            if drawStart <= drawEnd then
                local selStr = string.sub(currentDisplay, drawStart, drawEnd)
                local selX = textX + (drawStart - viewStart)
                gpu.setBackground(self.textColor:get())
                gpu.setForeground(self.color:get())
                gpu.set(selX, textY, selStr)
            end
        elseif self.showCursorChar then
            local cursorScreenX = textX + (self.cursorPos - viewStart)
            if cursorScreenX >= self.x and cursorScreenX <= self.x + self.width - 1 then
                local cursorChar = string.sub(currentDisplay, self.cursorPos, self.cursorPos)
                if cursorChar == "" then
                    cursorChar = " "
                end
                gpu.setBackground(self.textColor:get())
                gpu.setForeground(self.color:get())
                gpu.set(cursorScreenX, textY, cursorChar)
            end
        end
    end

    gpu.setForeground(pF, pFIsPalette)
    gpu.setBackground(pB, pBIsPalette)
    self:setNeedsRedraw(false)
end

return TextField