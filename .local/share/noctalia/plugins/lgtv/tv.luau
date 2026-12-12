-- LG TV bar icon, via ~/.config/hypr/scripts/lgtv. Click-only: the TV is
-- never polled (battery), so the glyph does not show its state.

local lgtv = noctalia.expandPath("~/.config/hypr/scripts/lgtv")
local busy = false

barWidget.setGlyph("device-tv")
barWidget.setTooltip({
    { key = "Left click", value = "TV panel" },
    { key = "Right click", value = "Next input" },
})

function onClick()
    noctalia.togglePanel("gabwag/lgtv:panel")
end

function onRightClick()
    -- Ignore clicks until the switch is done.
    if busy then return end
    busy = true
    noctalia.runAsync({ lgtv, "cycle" }, function(result)
        busy = false
        if result.exitCode ~= 0 and not result.timedOut then
            -- stderr is the whole log; the last line says why it gave up.
            local err = noctalia.string.trim(result.stderr or ""):match("([^\n]*)$")
            noctalia.notifyError("TV", err ~= "" and err or "lgtv cycle failed")
        end
    end)
end
