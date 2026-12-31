local M = {}

function M.install()
    local state = {
        gpuCalls = {},
        listeners = {},
        buffers = {},
        nextBufferId = 0,
        activeBuffer = 0,
        foreground = 0xFFFFFF,
        background = 0x000000,
        palette = {},
    }

    local function record(name, ...)
        table.insert(state.gpuCalls, { name = name, ... })
    end

    local gpu = {}
    function gpu.getResolution() return 80, 25 end
    function gpu.getForeground() return state.foreground, false end
    function gpu.setForeground(color, isPalette)
        state.foreground = color
        record("setForeground", color, isPalette)
    end
    function gpu.getBackground() return state.background, false end
    function gpu.setBackground(color, isPalette)
        state.background = color
        record("setBackground", color, isPalette)
    end
    function gpu.fill(x, y, width, height, char) record("fill", x, y, width, height, char) end
    function gpu.set(x, y, text) record("set", x, y, text) end
    function gpu.setPaletteColor(index, color)
        state.palette[index] = color
        record("setPaletteColor", index, color)
    end
    function gpu.allocateBuffer(width, height)
        state.nextBufferId = state.nextBufferId + 1
        state.buffers[state.nextBufferId] = { width = width, height = height }
        record("allocateBuffer", width, height, state.nextBufferId)
        return state.nextBufferId
    end
    function gpu.getActiveBuffer() return state.activeBuffer end
    function gpu.setActiveBuffer(bufferId)
        state.activeBuffer = bufferId
        record("setActiveBuffer", bufferId)
    end
    function gpu.bitblt(destination, x, y, width, height, source, sourceX, sourceY)
        record("bitblt", destination, x, y, width, height, source, sourceX, sourceY)
    end
    function gpu.freeBuffer(bufferId)
        state.buffers[bufferId] = nil
        record("freeBuffer", bufferId)
    end
    function gpu.freeAllBuffers()
        state.buffers = {}
        record("freeAllBuffers")
    end

    local event = {}
    function event.listen(eventName, callback)
        state.listeners[eventName] = state.listeners[eventName] or {}
        table.insert(state.listeners[eventName], callback)
        return true
    end
    function event.ignore(eventName, callback)
        local listeners = state.listeners[eventName] or {}
        for index = #listeners, 1, -1 do
            if listeners[index] == callback then
                table.remove(listeners, index)
                return true
            end
        end
        return false
    end
    function event.timer() return 1 end
    function event.cancel() return true end

    package.preload.component = function() return { gpu = gpu } end
    package.preload.event = function() return event end
    package.preload.thread = function() return { create = function(fn, ...)
        return { fn = fn, args = { ... } }
    end } end
    package.preload.keyboard = function() return { keys = {} } end
    package.preload.computer = function() return { uptime = function() return 0 end } end
    package.preload["UI.lib.Logger"] = function()
        return { debug = function() end, info = function() end, warn = function() end, error = function() end }
    end

    return { state = state, gpu = gpu, event = event }
end

return M


