-- LG TV panel: power and input. The state is read once per open (`lgtv json`)
-- and after each action; the TV is never polled.
--
-- Styled after the built-in control center tabs (noctalia src/shell/
-- control_center/tab.cpp, bluetooth_tab.cpp): primary title, section cards,
-- device-style rows with square action buttons.

local lgtv = noctalia.expandPath("~/.config/hypr/scripts/lgtv")
local GLYPHS = { Laptop = "device-laptop", Desktop = "device-desktop" }

-- lib/ui/style.h
local SPACE_XS, SPACE_SM, SPACE_MD = 4, 8, 12
local RADIUS_MD, RADIUS_XL = 6, 12
local FONT_CAPTION, FONT_BODY, FONT_TITLE = 13, 14, 16
local CONTROL_SM, CONTROL_LG = 32, 44

local state = nil -- decoded `lgtv json`, nil while loading
local err = nil -- why the last call failed
local busy = nil -- what is running, shown as the status
local closeButton = true
local render

local function lastLine(s)
    -- stderr is the whole log; the last line says why it gave up.
    return noctalia.string.trim(s or ""):match("([^\n]*)$")
end

local function refresh()
    noctalia.runAsync({ lgtv, "json" }, function(result)
        if result.exitCode == 0 then
            state = noctalia.json.decode(result.stdout)
        else
            state = nil
            err = lastLine(result.stderr)
            if err == "" then err = "TV unreachable" end
        end
        render()
    end)
end

local function run(label, argv)
    if busy then return end
    busy = label
    err = nil
    render()
    noctalia.runAsync(argv, function(result)
        busy = nil
        if result.exitCode ~= 0 and not result.timedOut then
            err = lastLine(result.stderr)
        end
        refresh()
    end)
end

local function card(children)
    return ui.column({ fill = "surface_container", radius = RADIUS_XL, padding = SPACE_MD, gap = SPACE_SM }, children)
end

local function caption(text, color)
    return ui.label({ text = text, fontSize = FONT_CAPTION, color = color or "on_surface_variant" })
end

local function iconButton(glyph, props)
    props.glyph = glyph
    props.glyphSize = FONT_BODY
    props.controlSize = "sm"
    props.width = CONTROL_SM
    return ui.button(props)
end

local function powerCard(on)
    local status = busy and (busy .. "…") or (state == nil and not err and "Checking…") or (on and "On") or (state and "Standby") or ""
    local children = {
        ui.row({ align = "center", gap = SPACE_SM, minHeight = CONTROL_SM }, {
            ui.label({ text = "Power", fontSize = FONT_BODY, color = "on_surface", flexGrow = 1 }),
            caption(status),
            ui.toggle({
                checked = on,
                enabled = state ~= nil and busy == nil,
                onChange = function(value)
                    if value == "true" then
                        run("Turning on", { lgtv, "on" })
                    else
                        run("Turning off", { lgtv, "off" })
                    end
                end,
            }),
        }),
    }
    if err then
        table.insert(children, ui.label({ text = err, fontSize = FONT_CAPTION, color = "error", maxLines = 2 }))
    end
    return card(children)
end

local function inputRow(input, on)
    local current = on and input.id == state.input
    -- Like a connected bluetooth device: filled button on the current one.
    local action = iconButton(current and "device-tv" or "screen-share", {
        variant = current and "primary" or "default",
        tooltip = current and "On screen" or "Show on TV",
        enabled = current or (input.active and busy == nil),
        onClick = function()
            if not current then
                run("Switching to " .. input.name, { lgtv, "input", input.id })
            end
        end,
    })
    return ui.row({
        fill = "surface",
        radius = RADIUS_MD,
        paddingH = SPACE_MD,
        paddingV = SPACE_SM,
        minHeight = CONTROL_LG,
        align = "center",
        gap = SPACE_SM,
    }, {
        ui.glyph({ name = GLYPHS[input.name] or "plug", size = FONT_BODY, color = "on_surface" }),
        ui.label({
            text = input.name,
            fontSize = FONT_BODY,
            fontWeight = current and "bold" or "normal",
            color = "on_surface",
            flexGrow = 1,
        }),
        caption(not input.active and "No signal" or current and "On screen" or input.id:gsub("_", " ")),
        action,
    })
end

local function inputsCard(on)
    local children = {
        ui.row({ align = "center", minHeight = CONTROL_SM }, {
            ui.label({ text = "Inputs", fontSize = FONT_BODY, fontWeight = "bold", color = "on_surface", flexGrow = 1 }),
        }),
    }
    for _, input in ipairs(state.inputs) do
        table.insert(children, inputRow(input, on))
    end
    return card(children)
end

render = function()
    local on = state ~= nil and state.power == "on"

    local header = {
        ui.label({ text = "TV", fontSize = FONT_TITLE, fontWeight = "bold", color = "primary", flexGrow = 1 }),
    }
    if closeButton then
        table.insert(header, iconButton("close", { variant = "default", onClick = function() panel.close() end }))
    end

    local body = {
        ui.row({ align = "center", justify = "space_between", gap = SPACE_SM }, header),
        powerCard(on),
    }
    if state ~= nil then
        table.insert(body, inputsCard(on))
    end
    panel.render(ui.column({ gap = SPACE_MD }, body))
end

function onOpen(_context)
    closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
    state, err, busy = nil, nil, nil
    render()
    refresh()
end
