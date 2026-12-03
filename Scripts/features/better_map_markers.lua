-- Elvenide's Better Map Markers for Main Sequence
-- 1. Injects a palette color button next to each checkbox on WBP_MapObjectEntry_C rows inside WBP_MapMarkers_C,
--    opening Main Sequence's native WBP_ColourPalettes_C picker.
-- 2. Hooks WBP_HUDMarker_C to tint HUD marker arrows with the chosen color (via native Set Colour)
--    and append the marker name below the off-screen distance label.
-- 3. Enables checkboxes & palette color pickers on Player rows in WBP_MapMarkers_C with live HUD tracking.
-- 4. Configurable keybind (default J) to create/edit/delete custom waypoints at the player's exact location,
--    listed in a Custom Waypoints section at the bottom of WBP_MapMarkers_C (100% save-safe sidecar JSON).

local Core = require("core")
local StationData = require("station_data")

local Feature = {
    Name        = "BetterMapMarkers",
    DisplayName = "Better Map Markers",
    Description = "Custom marker colors, named HUD arrows, live player markers, and custom save-safe waypoints.",
}

local DEFAULT_WAYPOINT_KEY = "J"
local WAYPOINT_MAPPING     = "BMM_CreateWaypoint"

local PATHS = {
    WindowBaseClass     = "/Game/Blueprints/Widgets/Basic/WBP_WindowBase.WBP_WindowBase_C",
    WBPTextClass        = "/Game/Blueprints/Widgets/Basic/WBP_Text.WBP_Text_C",
    WBPButtonClass      = "/Game/Blueprints/Widgets/Basic/WBP_Button.WBP_Button_C",
    WBPTextInputClass   = "/Game/Blueprints/Widgets/Basic/WBP_TextInput.WBP_TextInput_C",
    ColourPalettesClass = "/Game/Blueprints/Widgets/Display/WBP_ColourPalettes.WBP_ColourPalettes_C",
    MapMarkersClass     = "/Game/Blueprints/Widgets/Display/WBP_MapMarkers.WBP_MapMarkers_C",
    MapObjectEntryClass = "/Game/Blueprints/Widgets/HUDs/Map/WBP_MapObjectEntry.WBP_MapObjectEntry_C",
    HUDMarkerClass      = "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarker.WBP_HUDMarker_C",
    BorderClass         = "/Script/UMG.Border",
    CanvasPanelClass    = "/Script/UMG.CanvasPanel",
    HorizontalBoxClass  = "/Script/UMG.HorizontalBox",
    VerticalBoxClass    = "/Script/UMG.VerticalBox",
    SizeBoxClass        = "/Script/UMG.SizeBox",
    OverlayClass        = "/Script/UMG.Overlay",
    ImageClass          = "/Script/UMG.Image",
}

local DEFAULT_COLOR = { R = 0.42, G = 0.80, B = 1.00 }
local DEFAULT_WP_COLOR = { R = 0.96, G = 0.72, B = 0.14 }
local DEFAULT_PLAYER_COLOR = { R = 0.24, G = 0.88, B = 0.40 }

local UI_COLORS = {
    HeaderOrange = { R = 0.62, G = 0.24, B = 0.005, A = 1.0 }, -- Linear RGB matching native sRGB orange headers
    DangerRed    = { R = 0.78, G = 0.18, B = 0.18, A = 0.95 },
    SaveGreen    = { R = 0.14, G = 0.48, B = 0.24, A = 0.95 },
    CancelGray   = { R = 0.18, G = 0.20, B = 0.24, A = 0.95 },
    CheckOn      = { R = 0.92, G = 0.94, B = 0.98, A = 1.0 },
    CheckOff     = { R = 0.10, G = 0.12, B = 0.15, A = 0.95 },
}

local PALETTE_SWATCHES = {
    { R = 0.18, G = 0.62, B = 1.00 }, -- Vanilla Cyan
    { R = 0.88, G = 0.48, B = 0.02 }, -- Gold / Amber
    { R = 0.92, G = 0.20, B = 0.02 }, -- Orange
    { R = 0.85, G = 0.06, B = 0.06 }, -- Red
    { R = 0.90, G = 0.12, B = 0.42 }, -- Pink
    { R = 0.62, G = 0.06, B = 0.85 }, -- Magenta
    { R = 0.30, G = 0.10, B = 0.95 }, -- Violet
    { R = 0.06, G = 0.26, B = 0.98 }, -- Blue
    { R = 0.03, G = 0.68, B = 0.56 }, -- Teal
    { R = 0.06, G = 0.72, B = 0.14 }, -- Green
    { R = 0.44, G = 0.86, B = 0.04 }, -- Lime
    { R = 0.95, G = 0.82, B = 0.04 }, -- Yellow
    { R = 0.92, G = 0.94, B = 0.98 }, -- White
    { R = 0.45, G = 0.52, B = 0.62 }, -- Silver
    { R = 0.98, G = 0.28, B = 0.20 }, -- Coral
    { R = 0.26, G = 0.94, B = 0.58 }, -- Mint
}

--------------------------------------------------------------------------------
-- Per-Save Sidecar Persistence (100% Save-Safe, stores exact RGB colors)
--------------------------------------------------------------------------------

local State = {
    saveKey       = "default",
    colors        = {}, -- markerKey -> { R, G, B }
    playerEnabled = {}, -- playerName -> bool
    waypoints     = {}, -- array of { id, name, x, y, z, color = {R,G,B}, enabled }
    nextWpId      = 1,
}

local function SafeStr(val)
    if type(val) == "string" then return val end
    if val == nil then return "" end
    local ok, s = pcall(function() return val:ToString() end)
    return (ok and type(s) == "string") and s or ""
end

local function NormalizeKey(name)
    if type(name) ~= "string" then return "" end
    return (name:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function SanitizeSaveKey(name)
    if type(name) ~= "string" or name == "" then return "default" end
    local s = name:gsub("_[sSmM]$", ""):gsub("[^%w%-%_]", "_")
    return (s ~= "") and s or "default"
end

local function GetSidecarPath(saveKey)
    -- Store directly in mod dir (never call os.execute('mkdir ...') on the game thread!)
    return Core.GetModDir() .. "/bmm_" .. SanitizeSaveKey(saveKey) .. ".json"
end

local function EscapeJson(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "")
end

local function MakeLinearColor(c, alpha)
    local src = c or DEFAULT_COLOR
    return { R = tonumber(src.R) or 0.42, G = tonumber(src.G) or 0.80, B = tonumber(src.B) or 1.0, A = alpha or 1.0 }
end

local function SaveStateToDisk()
    local path = GetSidecarPath(State.saveKey)
    local f = io.open(path, "w")
    if not f then
        Core.Log("[BetterMapMarkers] Warning: could not write " .. path)
        return
    end

    local lines = { "{" }
    lines[#lines + 1] = string.format('  "nextWpId": %d,', tonumber(State.nextWpId) or 1)

    lines[#lines + 1] = '  "colors": {'
    local cKeys = {}
    for k in pairs(State.colors) do cKeys[#cKeys + 1] = k end
    table.sort(cKeys)
    for i, k in ipairs(cKeys) do
        local c = State.colors[k]
        local comma = (i < #cKeys) and "," or ""
        lines[#lines + 1] = string.format('    "%s": [%.4f, %.4f, %.4f]%s',
            EscapeJson(k), tonumber(c.R) or 0.42, tonumber(c.G) or 0.80, tonumber(c.B) or 1.0, comma)
    end
    lines[#lines + 1] = '  },'

    lines[#lines + 1] = '  "playerEnabled": {'
    local pKeys = {}
    for k, v in pairs(State.playerEnabled) do
        if v == true then pKeys[#pKeys + 1] = k end
    end
    table.sort(pKeys)
    for i, k in ipairs(pKeys) do
        local comma = (i < #pKeys) and "," or ""
        lines[#lines + 1] = string.format('    "%s": true%s', EscapeJson(k), comma)
    end
    lines[#lines + 1] = '  },'

    lines[#lines + 1] = '  "waypoints": ['
    for i, wp in ipairs(State.waypoints) do
        local c = wp.color or DEFAULT_WP_COLOR
        local comma = (i < #State.waypoints) and "," or ""
        lines[#lines + 1] = string.format(
            '    {"id": %d, "name": "%s", "x": %.2f, "y": %.2f, "z": %.2f, "r": %.4f, "g": %.4f, "b": %.4f, "enabled": %s}%s',
            tonumber(wp.id) or i, EscapeJson(wp.name),
            tonumber(wp.x) or 0.0, tonumber(wp.y) or 0.0, tonumber(wp.z) or 0.0,
            tonumber(c.R) or 0.96, tonumber(c.G) or 0.72, tonumber(c.B) or 0.14,
            (wp.enabled ~= false) and "true" or "false", comma
        )
    end
    lines[#lines + 1] = '  ]'
    lines[#lines + 1] = "}"
    f:write(table.concat(lines, "\n") .. "\n")
    f:close()
end

local function LoadStateFromDisk(saveKey)
    State.saveKey = SanitizeSaveKey(saveKey)
    State.colors = {}
    State.playerEnabled = {}
    State.waypoints = {}
    State.nextWpId = 1

    local f = io.open(GetSidecarPath(State.saveKey), "r")
    if not f then return end
    local raw = f:read("*a") or ""
    f:close()

    local nid = raw:match('"nextWpId"%s*:%s*(%d+)')
    if nid then State.nextWpId = math.max(1, tonumber(nid) or 1) end

    local colorsBlock = raw:match('"colors"%s*:%s*(%b{})')
    if colorsBlock then
        for k, r, g, b in colorsBlock:gmatch('"([^"]+)"%s*:%s*%[%s*([%-%.%d]+)%s*,%s*([%-%.%d]+)%s*,%s*([%-%.%d]+)%s*%]') do
            State.colors[k] = { R = tonumber(r) or 0.42, G = tonumber(g) or 0.80, B = tonumber(b) or 1.0 }
        end
    end

    local playersBlock = raw:match('"playerEnabled"%s*:%s*(%b{})')
    if playersBlock then
        for k, v in playersBlock:gmatch('"([^"]+)"%s*:%s*(true|false)') do
            State.playerEnabled[k] = (v == "true")
        end
    end

    local wpBlock = raw:match('"waypoints"%s*:%s*(%b[])')
    if wpBlock then
        for objStr in wpBlock:gmatch('(%b{})') do
            local id = tonumber(objStr:match('"id"%s*:%s*(%d+)'))
            local name = objStr:match('"name"%s*:%s*"([^"]*)"')
            local x = tonumber(objStr:match('"x"%s*:%s*([%-%.%d]+)'))
            local y = tonumber(objStr:match('"y"%s*:%s*([%-%.%d]+)'))
            local z = tonumber(objStr:match('"z"%s*:%s*([%-%.%d]+)'))
            local r = tonumber(objStr:match('"r"%s*:%s*([%-%.%d]+)')) or DEFAULT_WP_COLOR.R
            local g = tonumber(objStr:match('"g"%s*:%s*([%-%.%d]+)')) or DEFAULT_WP_COLOR.G
            local b = tonumber(objStr:match('"b"%s*:%s*([%-%.%d]+)')) or DEFAULT_WP_COLOR.B
            local enStr = objStr:match('"enabled"%s*:%s*(true|false)')
            if id and name and x and y and z then
                State.waypoints[#State.waypoints + 1] = {
                    id      = id,
                    name    = name:gsub('\\"', '"'):gsub("\\\\", "\\"),
                    x       = x,
                    y       = y,
                    z       = z,
                    color   = { R = r, G = g, B = b },
                    enabled = (enStr ~= "false"),
                }
                if id >= State.nextWpId then State.nextWpId = id + 1 end
            end
        end
    end
end

local function GetMarkerColor(key, fallback)
    return State.colors[key] or fallback or DEFAULT_COLOR
end

local function SetMarkerColor(key, rgb)
    if not key or key == "" or not rgb then return end
    State.colors[key] = { R = rgb.R, G = rgb.G, B = rgb.B }
    SaveStateToDisk()
end

--------------------------------------------------------------------------------
-- UI Primitives & Native WBP_ColourPalettes_C Integration
--------------------------------------------------------------------------------

local CachedArrowTexture = nil
local PaletteCallbackByWidget = {} -- palWidgetAddr -> fn(rgb)
local RefreshAllBuiltinHudMarkers = nil
local RefreshAllMapMarkersPanels = nil
local EnsureHudOverlay = nil

local function ExtractColorFromPaletteParam(param)
    if param == nil then return nil end
    local unwrapped = Core.UnwrapStruct(param) or param
    -- Direct FLinearColor { R, G, B, A }
    local okRGB, r, g, b = pcall(function() return unwrapped.R, unwrapped.G, unwrapped.B end)
    if okRGB and type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return { R = r, G = g, B = b }
    end
    -- Palette struct containing named color fields (Primary / Accent / Main / Base / Colour1 / Color1)
    for _, field in ipairs({ "Primary", "Accent", "PrimaryColour", "PrimaryColor", "Colour", "Color", "Main", "Base", "Secondary", "Trim", "Highlight" }) do
        local okF, col = pcall(function() return unwrapped[field] end)
        if okF and col ~= nil then
            local c = Core.UnwrapStruct(col) or col
            local okC, cr, cg, cb = pcall(function() return c.R, c.G, c.B end)
            if okC and type(cr) == "number" and type(cg) == "number" and type(cb) == "number" then
                return { R = cr, G = cg, B = cb }
            end
        end
    end
    -- Generic reflection fallback: first FLinearColor property on the struct
    local found = nil
    pcall(function()
        local cls = unwrapped.GetStruct and unwrapped:GetStruct() or (unwrapped.GetClass and unwrapped:GetClass() or nil)
        if Core.IsValidObj(cls) and cls.ForEachProperty then
            cls:ForEachProperty(function(prop)
                if found then return end
                local pn = SafeStr(prop:GetFName())
                if pn ~= "" then
                    local okV, v = pcall(function() return unwrapped[pn] end)
                    if okV and v ~= nil then
                        local c = Core.UnwrapStruct(v) or v
                        local okC, cr, cg, cb = pcall(function() return c.R, c.G, c.B end)
                        if okC and type(cr) == "number" and type(cg) == "number" and type(cb) == "number" then
                            found = { R = cr, G = cg, B = cb }
                        end
                    end
                end
            end)
        end
    end)
    return found
end

local function SetCursorMode(pc, win, active)
    if not Core.IsValidObj(pc) then return end
    pcall(function() pc.bShowMouseCursor = active end)
    local widgetSub = Core.GetWorldSubsystem(pc, Core.PATHS.WidgetSubsystemClass)
    if Core.IsValidObj(widgetSub) then
        pcall(function() widgetSub:SetCursorVisible(active) end)
    end
    local wbl = Core.GetCDO(Core.PATHS.WidgetBlueprintLibCDO)
    if Core.IsValidObj(wbl) then
        pcall(function()
            if active then
                wbl:SetInputMode_GameAndUIEx(pc, win, 0, false, false)
            else
                wbl:SetInputMode_GameOnly(pc, false)
            end
        end)
    end
end

local function AttachToWindowBase(win, contentWidget)
    if not (Core.IsValidObj(win) and Core.IsValidObj(contentWidget)) then return end
    local outer = Core.GetWidgetOuter(win)
    local padBorder = Core.CreateRawWidget(PATHS.BorderClass, outer)
    local wrapped = contentWidget
    if Core.IsValidObj(padBorder) then
        pcall(function()
            padBorder:SetBrushColor({ R = 0.0, G = 0.0, B = 0.0, A = 0.0 })
            padBorder:SetPadding({ Left = 14.0, Top = 12.0, Right = 14.0, Bottom = 12.0 })
            padBorder:AddChild(contentWidget)
            wrapped = padBorder
        end)
    end
    local attached = false
    if Core.IsValidObj(win.Content) then
        local okC = pcall(function() win.Content:AddChild(wrapped) end)
        if okC then attached = true end
    end
    if not attached and Core.IsValidObj(win.ContentBorder) then
        pcall(function() win.ContentBorder:AddChild(wrapped) end)
    end
    pcall(function() win:SetContentForSlot(FName("Content"), wrapped) end)
end

local function CreateOverlayButton(parentWin, pc, outer, labelStr, bgColor, widthPx, heightPx, onClick)
    local box = Core.CreateRawWidget(PATHS.SizeBoxClass, outer)
    local ov = Core.CreateRawWidget(PATHS.OverlayClass, outer)
    local btn = Core.CreateUserWidget(PATHS.WBPButtonClass, parentWin, pc)
    if not (Core.IsValidObj(box) and Core.IsValidObj(ov) and Core.IsValidObj(btn)) then return nil, nil, nil end
    pcall(function()
        if widthPx then box:SetWidthOverride(widthPx) end
        if heightPx then box:SetHeightOverride(heightPx) end
    end)
    local bSlot = ov:AddChildToOverlay(btn)
    if Core.IsValidObj(bSlot) then
        pcall(function() bSlot:SetHorizontalAlignment(0); bSlot:SetVerticalAlignment(0) end)
    end
    local fillBorder = nil
    if bgColor then
        fillBorder = Core.CreateRawWidget(PATHS.BorderClass, outer)
        if Core.IsValidObj(fillBorder) then
            pcall(function()
                fillBorder:SetVisibility(3) -- HitTestInvisible
                fillBorder:SetBrushColor(bgColor)
            end)
            local fSlot = ov:AddChildToOverlay(fillBorder)
            if Core.IsValidObj(fSlot) then
                pcall(function()
                    fSlot:SetHorizontalAlignment(0)
                    fSlot:SetVerticalAlignment(0)
                    fSlot:SetPadding({ Left = 2.0, Top = 2.0, Right = 2.0, Bottom = 2.0 })
                end)
            end
        end
    end
    local txtWidget = nil
    if labelStr ~= nil then
        txtWidget = Core.CreateUserWidget(PATHS.WBPTextClass, parentWin, pc)
        if Core.IsValidObj(txtWidget) then
            pcall(function()
                txtWidget:SetVisibility(3) -- HitTestInvisible
                txtWidget:SetSize(12)
                txtWidget:SetText(Core.MakeText(labelStr))
            end)
            local tSlot = ov:AddChildToOverlay(txtWidget)
            if Core.IsValidObj(tSlot) then
                pcall(function()
                    tSlot:SetHorizontalAlignment(2)
                    tSlot:SetVerticalAlignment(2)
                    tSlot:SetPadding({ Left = 6.0, Top = 2.0, Right = 6.0, Bottom = 2.0 })
                end)
            end
        end
    end
    box:AddChild(ov)
    if type(onClick) == "function" then
        Core.RegisterWBPButtonClick(btn, function()
            ExecuteInGameThreadWithDelay(10, onClick)
        end)
    end
    return box, btn, fillBorder, txtWidget
end

local ColourDiagLogged = false

local function BuildColourPickerGrid(parentWin, pc, outer, btnRegistry, onColorPicked)
    if not ColourDiagLogged then
        ColourDiagLogged = true
        -- One-shot log of any native Colour/Color/Picker widget classes so we can adopt native HSV picker if present
        pcall(function()
            local okAll, list = pcall(FindAllOf, "WidgetBlueprintGeneratedClass")
            if okAll and list then
                local matches = {}
                for _, c in ipairs(list) do
                    if Core.IsValidObj(c) then
                        local n = SafeStr(c:GetFName())
                        local low = n:lower()
                        if low:find("colour", 1, true) or low:find("color", 1, true) or low:find("picker", 1, true) or low:find("palette", 1, true) then
                            matches[#matches + 1] = n
                        end
                    end
                end
                table.sort(matches)
                Core.Log("[BetterMapMarkers] Native colour classes: " .. table.concat(matches, ", "))
            end
        end)
    end

    local gridV = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
    if not Core.IsValidObj(gridV) then return nil end
    local colsPerRow = 8
    for rowStart = 1, #PALETTE_SWATCHES, colsPerRow do
        local hRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
        if Core.IsValidObj(hRow) then
            for c = 0, colsPerRow - 1 do
                local idx = rowStart + c
                local col = PALETTE_SWATCHES[idx]
                if col then
                    local swBox, swBtn = CreateOverlayButton(parentWin, pc, outer, nil, MakeLinearColor(col, 1.0), 30.0, 26.0, function()
                        if type(onColorPicked) == "function" then
                            onColorPicked({ R = col.R, G = col.G, B = col.B })
                        end
                    end)
                    if Core.IsValidObj(swBox) then
                        if btnRegistry then btnRegistry[#btnRegistry + 1] = swBtn end
                        local sSlot = hRow:AddChildToHorizontalBox(swBox)
                        if Core.IsValidObj(sSlot) then
                            pcall(function() sSlot:SetPadding({ Left = 3.0, Top = 3.0, Right = 3.0, Bottom = 3.0 }) end)
                        end
                    end
                end
            end
            gridV:AddChildToVerticalBox(hRow)
        end
    end
    return gridV
end

--------------------------------------------------------------------------------
-- Palette Picker Popup
--------------------------------------------------------------------------------

local ActivePaletteWin = nil
local ActivePaletteButtons = {}

local function ClosePalettePopup()
    for _, b in ipairs(ActivePaletteButtons) do
        Core.UnregisterWBPButtonClick(b)
    end
    ActivePaletteButtons = {}
    if Core.IsValidObj(ActivePaletteWin) then
        if Core.IsValidObj(ActivePaletteWin.WBP_WindowHeader) and Core.IsValidObj(ActivePaletteWin.WBP_WindowHeader.CloseButton) then
            Core.UnregisterWBPButtonClick(ActivePaletteWin.WBP_WindowHeader.CloseButton)
        end
        pcall(function() ActivePaletteWin:RemoveFromParent() end)
    end
    ActivePaletteWin = nil
end

local function OpenPalettePopup(title, onPicked)
    ClosePalettePopup()
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    local win = Core.CreateUserWidget(PATHS.WindowBaseClass, pc, pc)
    if not Core.IsValidObj(win) then return end
    ActivePaletteWin = win

    pcall(function()
        win:SetWindowName(Core.MakeText(title or "Select Marker Colour"))
        win:AddToViewport(80)
        win:SetAnchorsInViewport({ Minimum = { X = 0.36, Y = 0.36 }, Maximum = { X = 0.64, Y = 0.56 } })
        if Core.IsValidObj(win.WBP_WindowHeader) and Core.IsValidObj(win.WBP_WindowHeader.CloseButton) then
            Core.RegisterWBPButtonClick(win.WBP_WindowHeader.CloseButton, function()
                ExecuteInGameThreadWithDelay(10, ClosePalettePopup)
            end)
        end
    end)

    local outer = Core.GetWidgetOuter(win)
    local gridV = BuildColourPickerGrid(win, pc, outer, ActivePaletteButtons, function(rgb)
        ClosePalettePopup()
        if type(onPicked) == "function" then onPicked(rgb) end
    end)
    if Core.IsValidObj(gridV) then
        AttachToWindowBase(win, gridV)
    end
end

--------------------------------------------------------------------------------
-- Custom Waypoint Create / Edit Modal (Keybind: default J)
--------------------------------------------------------------------------------

local ActiveWpWin = nil
local ActiveWpButtons = {}
local ActiveWpPalWidget = nil

local function CloseWaypointDialog()
    local wasOpen = Core.IsValidObj(ActiveWpWin)
    for _, b in ipairs(ActiveWpButtons) do
        Core.UnregisterWBPButtonClick(b)
    end
    ActiveWpButtons = {}
    if Core.IsValidObj(ActiveWpPalWidget) then
        PaletteCallbackByWidget[ActiveWpPalWidget:GetAddress()] = nil
    end
    ActiveWpPalWidget = nil
    if wasOpen then
        if Core.IsValidObj(ActiveWpWin.WBP_WindowHeader) and Core.IsValidObj(ActiveWpWin.WBP_WindowHeader.CloseButton) then
            Core.UnregisterWBPButtonClick(ActiveWpWin.WBP_WindowHeader.CloseButton)
        end
        pcall(function() ActiveWpWin:RemoveFromParent() end)
    end
    ActiveWpWin = nil
    if wasOpen then
        SetCursorMode(Core.GetLocalPlayerController(), nil, false)
    end
end

local function OpenWaypointDialog(existingWp)
    ClosePalettePopup()
    if Core.IsValidObj(ActiveWpWin) then
        CloseWaypointDialog()
        if not existingWp then return end
    end

    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    -- (3) Place new waypoints at the camera's exact position (not the player's feet!)
    local wx, wy, wz = 0.0, 0.0, 0.0
    if existingWp then
        wx, wy, wz = existingWp.x, existingWp.y, existingWp.z
    else
        local gotCam = false
        pcall(function()
            local camMgr = pc.PlayerCameraManager
            if Core.IsValidObj(camMgr) and camMgr.GetCameraLocation then
                local cloc = camMgr:GetCameraLocation()
                if cloc and type(cloc.X) == "number" then
                    wx, wy, wz = cloc.X, cloc.Y or 0.0, cloc.Z or 0.0
                    gotCam = true
                end
            end
        end)
        if not gotCam and Core.IsValidObj(pc.Pawn) then
            local okL, loc = pcall(function() return pc.Pawn:K2_GetActorLocation() end)
            if okL and loc then
                wx, wy, wz = tonumber(loc.X) or 0.0, tonumber(loc.Y) or 0.0, tonumber(loc.Z) or 0.0
            end
        end
    end

    local selectedColor = existingWp and existingWp.color or { R = DEFAULT_WP_COLOR.R, G = DEFAULT_WP_COLOR.G, B = DEFAULT_WP_COLOR.B }
    local win = Core.CreateUserWidget(PATHS.WindowBaseClass, pc, pc)
    if not Core.IsValidObj(win) then return end
    ActiveWpWin = win

    pcall(function()
        win:SetWindowName(Core.MakeText(existingWp and "Edit Waypoint" or "Create Waypoint"))
        win:AddToViewport(70)
        win:SetAnchorsInViewport({ Minimum = { X = 0.35, Y = 0.28 }, Maximum = { X = 0.65, Y = 0.68 } })
        if Core.IsValidObj(win.WBP_WindowHeader) and Core.IsValidObj(win.WBP_WindowHeader.CloseButton) then
            Core.RegisterWBPButtonClick(win.WBP_WindowHeader.CloseButton, function()
                ExecuteInGameThreadWithDelay(10, CloseWaypointDialog)
            end)
        end
    end)

    local outer = Core.GetWidgetOuter(win)
    local rootV = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
    if not Core.IsValidObj(rootV) then
        CloseWaypointDialog()
        return
    end
    AttachToWindowBase(win, rootV)

    -- 1. Waypoint Name
    local nameLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
    if Core.IsValidObj(nameLbl) then
        pcall(function() nameLbl:SetSize(13); nameLbl:SetText(Core.MakeText("Waypoint Name")) end)
        rootV:AddChildToVerticalBox(nameLbl)
    end

    local nameInput = Core.CreateUserWidget(PATHS.WBPTextInputClass, win, pc)
    if Core.IsValidObj(nameInput) then
        Core.RegisterTextInput(nameInput, win)
        local defaultName = existingWp and existingWp.name or string.format("Waypoint %d", State.nextWpId)
        pcall(function()
            if Core.IsValidObj(nameInput.EditableTextBox_80) then
                nameInput.EditableTextBox_80:SetText(Core.MakeText(defaultName))
            end
        end)
        local slot = rootV:AddChildToVerticalBox(nameInput)
        if Core.IsValidObj(slot) then
            pcall(function() slot:SetPadding({ Left = 0.0, Top = 4.0, Right = 0.0, Bottom = 10.0 }) end)
        end
    end

    -- 2. Selected colour preview + native WBP_ColourPalettes_C
    local colRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    local previewFill = nil
    if Core.IsValidObj(colRow) then
        local colLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
        if Core.IsValidObj(colLbl) then
            pcall(function() colLbl:SetSize(13); colLbl:SetText(Core.MakeText("Marker Colour:")) end)
            local lSlot = colRow:AddChildToHorizontalBox(colLbl)
            if Core.IsValidObj(lSlot) then pcall(function() lSlot:SetPadding({ Left = 0.0, Top = 2.0, Right = 8.0, Bottom = 2.0 }) end) end
        end
        local prevBox, _, pFill = CreateOverlayButton(win, pc, outer, nil, MakeLinearColor(selectedColor, 1.0), 28.0, 22.0, nil)
        previewFill = pFill
        if Core.IsValidObj(prevBox) then colRow:AddChildToHorizontalBox(prevBox) end
        local rSlot = rootV:AddChildToVerticalBox(colRow)
        if Core.IsValidObj(rSlot) then pcall(function() rSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 6.0 }) end) end
    end

    local palGrid = BuildColourPickerGrid(win, pc, outer, ActiveWpButtons, function(rgb)
        selectedColor = rgb
        if Core.IsValidObj(previewFill) then
            pcall(function() previewFill:SetBrushColor(MakeLinearColor(rgb, 1.0)) end)
        end
    end)
    if Core.IsValidObj(palGrid) then
        local pSlot = rootV:AddChildToVerticalBox(palGrid)
        if Core.IsValidObj(pSlot) then
            pcall(function()
                pSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 10.0 })
            end)
        end
    end

    -- 3. Coordinates & Action Buttons (Save, Delete, Cancel)
    local locLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
    if Core.IsValidObj(locLbl) then
        pcall(function()
            locLbl:SetSize(11)
            locLbl:SetText(Core.MakeText(string.format("Location: %.0f, %.0f, %.0f", wx / 100.0, wy / 100.0, wz / 100.0)))
        end)
        local lSlot = rootV:AddChildToVerticalBox(locLbl)
        if Core.IsValidObj(lSlot) then pcall(function() lSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 8.0 }) end) end
    end

    local btnRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    if Core.IsValidObj(btnRow) then
        local saveBox, saveBtn = CreateOverlayButton(win, pc, outer, "Save", UI_COLORS.SaveGreen, 96.0, 30.0, function()
            local wpName = ""
            pcall(function()
                if Core.IsValidObj(nameInput) and Core.IsValidObj(nameInput.EditableTextBox_80) then
                    wpName = SafeStr(nameInput.EditableTextBox_80:GetText())
                end
            end)
            wpName = NormalizeKey(wpName)
            if wpName == "" then wpName = "Waypoint " .. tostring(State.nextWpId) end

            if existingWp then
                existingWp.name = wpName
                existingWp.color = { R = selectedColor.R, G = selectedColor.G, B = selectedColor.B }
            else
                State.waypoints[#State.waypoints + 1] = {
                    id      = State.nextWpId,
                    name    = wpName,
                    x       = wx,
                    y       = wy,
                    z       = wz,
                    color   = { R = selectedColor.R, G = selectedColor.G, B = selectedColor.B },
                    enabled = true,
                }
                State.nextWpId = State.nextWpId + 1
            end
            SaveStateToDisk()
            Core.Log(string.format("[BetterMapMarkers] Saved waypoint '%s' (total=%d)", wpName, #State.waypoints))
            CloseWaypointDialog()
            if RefreshAllMapMarkersPanels then pcall(RefreshAllMapMarkersPanels) end
            if EnsureHudOverlay then pcall(EnsureHudOverlay) end
        end)
        if Core.IsValidObj(saveBox) then
            ActiveWpButtons[#ActiveWpButtons + 1] = saveBtn
            local sSlot = btnRow:AddChildToHorizontalBox(saveBox)
            if Core.IsValidObj(sSlot) then pcall(function() sSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 8.0, Bottom = 0.0 }) end) end
        end

        if existingWp then
            local delBox, delBtn = CreateOverlayButton(win, pc, outer, "Delete", UI_COLORS.DangerRed, 96.0, 30.0, function()
                for i = #State.waypoints, 1, -1 do
                    if State.waypoints[i].id == existingWp.id then
                        table.remove(State.waypoints, i)
                        break
                    end
                end
                SaveStateToDisk()
                CloseWaypointDialog()
                if RefreshAllMapMarkersPanels then pcall(RefreshAllMapMarkersPanels) end
            end)
            if Core.IsValidObj(delBox) then
                ActiveWpButtons[#ActiveWpButtons + 1] = delBtn
                local dSlot = btnRow:AddChildToHorizontalBox(delBox)
                if Core.IsValidObj(dSlot) then pcall(function() dSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 8.0, Bottom = 0.0 }) end) end
            end
        end

        local cancelBox, cancelBtn = CreateOverlayButton(win, pc, outer, "Cancel", UI_COLORS.CancelGray, 96.0, 30.0, function()
            CloseWaypointDialog()
        end)
        if Core.IsValidObj(cancelBox) then
            ActiveWpButtons[#ActiveWpButtons + 1] = cancelBtn
            btnRow:AddChildToHorizontalBox(cancelBox)
        end

        rootV:AddChildToVerticalBox(btnRow)
    end

    SetCursorMode(pc, win, true)
end

--------------------------------------------------------------------------------
-- (b) Native Built-in HUD Marker Styling (WBP_HUDMarker_C)
--------------------------------------------------------------------------------

local TrackedHudMarkers = {} -- markerAddr -> { Widget, Name }

local function ExtractTextFromWBPText(w)
    if not Core.IsValidObj(w) then return "" end
    local res = ""
    pcall(function()
        if Core.IsValidObj(w.TextBlock) and w.TextBlock.GetText then
            res = SafeStr(w.TextBlock:GetText())
        end
        if res == "" and w.GetText then
            res = SafeStr(w:GetText())
        end
        if res == "" and w.Text ~= nil then
            res = SafeStr(w.Text)
        end
        if res == "" and w.GetRootWidget then
            local rw = w:GetRootWidget()
            if Core.IsValidObj(rw) and rw.GetText then
                res = SafeStr(rw:GetText())
            end
        end
    end)
    return NormalizeKey(res)
end

local function ResolveHudMarkerName(marker)
    if not Core.IsValidObj(marker) then return nil end
    local name = nil
    local function tryObj(obj)
        if not Core.IsValidObj(obj) or name then return end
        -- Note: obj.Blueprint is a UStruct (NOT a UObject!), so NEVER guard it with Core.IsValidObj!
        pcall(function()
            local bp = obj.Blueprint
            if bp ~= nil then
                local bpName = SafeStr(bp.DisplayName)
                if bpName ~= "" then name = bpName end
            end
        end)
        if not name and StationData.GetStationDisplayName then
            pcall(function()
                local sn = StationData.GetStationDisplayName(obj)
                if type(sn) == "string" and sn ~= "" and sn ~= "Station" then name = sn end
            end)
        end
        if not name then
            pcall(function()
                for _, prop in ipairs({ "DisplayName", "Name", "ShipName", "StationName", "PlayerName" }) do
                    local v = SafeStr(obj[prop])
                    if v ~= "" then name = v break end
                end
            end)
        end
    end

    pcall(function() tryObj(marker.DMSObject) end)
    if not name then
        pcall(function()
            local a = marker.Actor
            if Core.IsValidObj(a) then
                if a.GetSimulationObject then tryObj(a:GetSimulationObject()) end
                if not name and a.SimulationObject then tryObj(a.SimulationObject) end
                if not name then tryObj(a) end
            end
        end)
    end
    if not name then
        pcall(function()
            local mcw = marker.MarkerContentWidget
            if Core.IsValidObj(mcw) then
                local function findFirstLabel(w, depth)
                    if name or depth > 6 or not Core.IsValidObj(w) then return end
                    local txt = ExtractTextFromWBPText(w)
                    if txt ~= "" and not txt:match("^%d+%.?%d*%s*[kKmM]+$") then
                        name = txt
                        return
                    end
                    if w.GetRootWidget then
                        local okR, rw = pcall(function() return w:GetRootWidget() end)
                        if okR and Core.IsValidObj(rw) then findFirstLabel(rw, depth + 1) end
                    end
                    if w.GetChildrenCount and w.GetChildAt then
                        local okN, n = pcall(function() return tonumber(w:GetChildrenCount()) or 0 end)
                        if okN and n > 0 then
                            for i = 0, math.min(n, 24) - 1 do
                                local okC, child = pcall(function() return w:GetChildAt(i) end)
                                if okC and Core.IsValidObj(child) then findFirstLabel(child, depth + 1) end
                            end
                        end
                    end
                end
                findFirstLabel(mcw, 0)
            end
        end)
    end
    return name and NormalizeKey(name) or nil
end

local HudMarkerDiagLogged = false

local function ApplyStylingToBuiltinHudMarker(marker)
    if not Core.IsValidObj(marker) then return end
    local addr = marker:GetAddress()
    local cached = TrackedHudMarkers[addr]
    local mName = (cached and cached.Name) or ResolveHudMarkerName(marker)
    TrackedHudMarkers[addr] = { Widget = marker, Name = mName }

    -- Capture vanilla OffscreenArrowTexture once from OffscreenArrowTexture or OffscreenIndicator.Brush.ResourceObject
    if not Core.IsValidObj(CachedArrowTexture) then
        pcall(function()
            if Core.IsValidObj(marker.OffscreenArrowTexture) then
                CachedArrowTexture = marker.OffscreenArrowTexture
            elseif Core.IsValidObj(marker.OffscreenIndicator) and marker.OffscreenIndicator.Brush then
                local res = marker.OffscreenIndicator.Brush.ResourceObject
                if Core.IsValidObj(res) then CachedArrowTexture = res end
            end
        end)
    end

    if not HudMarkerDiagLogged then
        HudMarkerDiagLogged = true
        local dmsCls = Core.IsValidObj(marker.DMSObject) and SafeStr(marker.DMSObject:GetClass():GetFName()) or "nil"
        local actCls = Core.IsValidObj(marker.Actor) and SafeStr(marker.Actor:GetClass():GetFName()) or "nil"
        Core.Log(string.format("[BetterMapMarkers] HUDMarker diag: name='%s' dms=%s actor=%s onScreen=%s hasTex=%s",
            tostring(mName), dmsCls, actCls, tostring(marker.OnScreen), tostring(Core.IsValidObj(CachedArrowTexture))))
    end

    if not mName or mName == "" then return end

    -- 1. Apply custom colour if user set one for this marker
    local customCol = State.colors[mName]
    if customCol then
        local lc = MakeLinearColor(customCol, 1.0)
        pcall(function()
            if marker["Set Colour"] then
                marker["Set Colour"](marker, lc)
            else
                marker.Colour = lc
            end
            if Core.IsValidObj(marker.OffscreenIndicator) and marker.OffscreenIndicator.SetColorAndOpacity then
                marker.OffscreenIndicator:SetColorAndOpacity(lc)
            end
        end)
    end

    -- 2. When off-screen, append marker name below the distance text label
    pcall(function()
        if marker.OnScreen == false and Core.IsValidObj(marker.DistanceText) then
            local dt = marker.DistanceText
            local curTxt = ExtractTextFromWBPText(dt)
            if curTxt ~= "" and not curTxt:find(mName, 1, true) then
                local newTxt = curTxt .. "\n" .. mName
                if dt.SetText then
                    dt:SetText(Core.MakeText(newTxt))
                elseif Core.IsValidObj(dt.TextBlock) and dt.TextBlock.SetText then
                    dt.TextBlock:SetText(Core.MakeText(newTxt))
                end
            end
        end
    end)
end

RefreshAllBuiltinHudMarkers = function()
    local okAll, list = pcall(FindAllOf, "WBP_HUDMarker_C")
    if okAll and list then
        for _, m in ipairs(list) do
            if Core.IsValidObj(m) then
                pcall(ApplyStylingToBuiltinHudMarker, m)
            end
        end
    end
    for addr, entry in pairs(TrackedHudMarkers) do
        if not entry or not Core.IsValidObj(entry.Widget) then
            TrackedHudMarkers[addr] = nil
        end
    end
end

--------------------------------------------------------------------------------
-- (c) & (d) HUD Overlay for Live Player Markers & Custom Waypoints
--------------------------------------------------------------------------------

local HudOverlayRoot = nil
local HudOverlayCanvas = nil
local HudMarkerPool = {}
local HudOverlayPollActive = false

local function FormatDistanceMeters(distCm)
    local m = math.max(0.0, (tonumber(distCm) or 0.0) / 100.0)
    if m >= 1000.0 then
        return string.format("%.1f km", m / 1000.0)
    end
    return string.format("%.0f m", m)
end

local function AnyCustomOrPlayerMarkerEnabled()
    for _, en in pairs(State.playerEnabled) do
        if en == true then return true end
    end
    for _, wp in ipairs(State.waypoints) do
        if wp.enabled ~= false then return true end
    end
    return false
end

local function DestroyHudOverlay()
    HudMarkerPool = {}
    if Core.IsValidObj(HudOverlayRoot) and HudOverlayRoot ~= HudOverlayCanvas then
        pcall(function()
            if Core.IsValidObj(HudOverlayCanvas) then HudOverlayCanvas:RemoveFromParent() end
        end)
    end
    HudOverlayRoot = nil
    HudOverlayCanvas = nil
    HudOverlayPollActive = false
end

local function GetOrCreateHudMarkerWidget(key, pc)
    local entry = HudMarkerPool[key]
    if entry and Core.IsValidObj(entry.Root) then return entry end
    if not Core.IsValidObj(HudOverlayCanvas) then return nil end

    local outer = Core.GetWidgetOuter(HudOverlayRoot)
    local vBox = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
    local arrowSize = Core.CreateRawWidget(PATHS.SizeBoxClass, outer)
    local arrowImg = Core.CreateRawWidget(PATHS.ImageClass, outer)
    local labelTxt = Core.CreateUserWidget(PATHS.WBPTextClass, HudOverlayRoot, pc)
    if not (Core.IsValidObj(vBox) and Core.IsValidObj(arrowSize) and Core.IsValidObj(arrowImg) and Core.IsValidObj(labelTxt)) then
        return nil
    end

    pcall(function()
        vBox:SetVisibility(3) -- HitTestInvisible
        arrowSize:SetWidthOverride(22.0)
        arrowSize:SetHeightOverride(22.0)
        if Core.IsValidObj(CachedArrowTexture) and arrowImg.SetBrushFromTexture then
            arrowImg:SetBrushFromTexture(CachedArrowTexture, false)
        end
        arrowSize:AddChild(arrowImg)
        local aSlot = vBox:AddChildToVerticalBox(arrowSize)
        if Core.IsValidObj(aSlot) then aSlot:SetHorizontalAlignment(2) end

        labelTxt:SetSize(11)
        local tSlot = vBox:AddChildToVerticalBox(labelTxt)
        if Core.IsValidObj(tSlot) then
            tSlot:SetHorizontalAlignment(2)
            tSlot:SetPadding({ Left = 0.0, Top = 3.0, Right = 0.0, Bottom = 0.0 })
        end
    end)

    local cSlot = HudOverlayCanvas:AddChildToCanvas(vBox)
    if Core.IsValidObj(cSlot) then
        pcall(function()
            cSlot:SetAnchors({ Minimum = { X = 0.0, Y = 0.0 }, Maximum = { X = 0.0, Y = 0.0 } })
            cSlot:SetAlignment({ X = 0.5, Y = 0.5 })
            cSlot:SetAutoSize(true)
        end)
    end

    entry = { Root = vBox, Slot = cSlot, ArrowImg = arrowImg, LabelTxt = labelTxt, LastText = nil, HasTex = Core.IsValidObj(CachedArrowTexture) }
    HudMarkerPool[key] = entry
    return entry
end

local function UpdateCustomAndPlayerHudMarkers()
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) or not Core.IsValidObj(pc.Pawn) or not Core.IsValidObj(HudOverlayCanvas) then
        return false
    end

    local widgetSub = Core.GetWorldSubsystem(pc, Core.PATHS.WidgetSubsystemClass)
    local hideAll = Core.IsValidObj(widgetSub) and Core.IsValidObj(widgetSub.CurrentWindow)

    local px, py, pz = 0.0, 0.0, 0.0
    pcall(function()
        local loc = pc.Pawn:K2_GetActorLocation()
        if loc then px, py, pz = loc.X or 0, loc.Y or 0, loc.Z or 0 end
    end)

    local vpW, vpH = 1920.0, 1080.0
    pcall(function()
        local outX, outY = {}, {}
        if pc.GetViewportSize then
            pc:GetViewportSize(outX, outY)
            local w = tonumber(outX.SizeX or outX[1])
            local h = tonumber(outY.SizeY or outY[1])
            if w and w > 100 and h and h > 100 then vpW, vpH = w, h end
        end
    end)

    local targets = {}
    if not hideAll then
        for _, wp in ipairs(State.waypoints) do
            if wp.enabled ~= false then
                targets[#targets + 1] = {
                    key   = "wp:" .. tostring(wp.id),
                    name  = wp.name,
                    x     = wp.x,
                    y     = wp.y,
                    z     = wp.z,
                    color = wp.color or DEFAULT_WP_COLOR,
                }
            end
        end

        local anyPlayer = false
        for _, en in pairs(State.playerEnabled) do
            if en == true then anyPlayer = true break end
        end
        if anyPlayer then
            local players = StationData.GetAllPlayers and StationData.GetAllPlayers(pc) or {}
            for _, pl in ipairs(players) do
                if pl and not pl.isLocal and pl.name and State.playerEnabled[pl.name] == true then
                    if type(pl.x) == "number" and type(pl.y) == "number" and type(pl.z) == "number" then
                        targets[#targets + 1] = {
                            key   = "pl:" .. pl.name,
                            name  = pl.name,
                            x     = pl.x,
                            y     = pl.y,
                            z     = pl.z,
                            color = GetMarkerColor("player:" .. pl.name, DEFAULT_PLAYER_COLOR),
                        }
                    end
                end
            end
        end
    end

    local activeKeys = {}
    local margin = 52.0
    local cx, cy = vpW * 0.5, vpH * 0.5

    for _, t in ipairs(targets) do
        activeKeys[t.key] = true
        local entry = GetOrCreateHudMarkerWidget(t.key, pc)
        if entry then
            if not entry.HasTex and Core.IsValidObj(CachedArrowTexture) and Core.IsValidObj(entry.ArrowImg) then
                entry.HasTex = true
                pcall(function() entry.ArrowImg:SetBrushFromTexture(CachedArrowTexture, false) end)
            end
            local dx, dy, dz = t.x - px, t.y - py, t.z - pz
            local distCm = math.sqrt(dx * dx + dy * dy + dz * dz)
            local sx, sy = nil, nil
            local onScreen = false
            pcall(function()
                local outPos = {}
                local okProj = pc:ProjectWorldLocationToScreen({ X = t.x, Y = t.y, Z = t.z }, outPos, false)
                if okProj and outPos then
                    local ox = tonumber(outPos.X or (outPos.ScreenLocation and outPos.ScreenLocation.X))
                    local oy = tonumber(outPos.Y or (outPos.ScreenLocation and outPos.ScreenLocation.Y))
                    if ox and oy then
                        sx, sy = ox, oy
                        onScreen = (sx >= margin and sx <= (vpW - margin) and sy >= margin and sy <= (vpH - margin))
                    end
                end
            end)

            local drawX, drawY = cx, margin
            local angleDeg = 0.0
            if onScreen and sx and sy then
                drawX, drawY = sx, sy
            else
                local vx = (sx and (sx - cx)) or dx
                local vy = (sy and (sy - cy)) or dy
                if not sx then vx, vy = -vx, -vy end
                local len = math.sqrt(vx * vx + vy * vy)
                if len < 0.001 then vx, vy, len = 0.0, -1.0, 1.0 end
                local nx, ny = vx / len, vy / len
                local maxX, maxY = cx - margin, cy - margin
                local scale = math.min(
                    (math.abs(nx) > 0.0001) and (maxX / math.abs(nx)) or 1e9,
                    (math.abs(ny) > 0.0001) and (maxY / math.abs(ny)) or 1e9
                )
                drawX = cx + nx * scale
                drawY = cy + ny * scale
                angleDeg = math.deg(math.atan(ny, nx)) + 90.0
            end

            local labelStr = string.format("%s\n%s", FormatDistanceMeters(distCm), t.name)
            pcall(function()
                entry.Root:SetVisibility(3)
                if Core.IsValidObj(entry.Slot) then entry.Slot:SetPosition({ X = drawX, Y = drawY }) end
                if Core.IsValidObj(entry.ArrowImg) then
                    entry.ArrowImg:SetRenderTransformAngle(angleDeg)
                    entry.ArrowImg:SetColorAndOpacity(MakeLinearColor(t.color, 1.0))
                end
                if Core.IsValidObj(entry.LabelTxt) and entry.LastText ~= labelStr then
                    entry.LastText = labelStr
                    entry.LabelTxt:SetText(Core.MakeText(labelStr))
                end
            end)
        end
    end

    for k, entry in pairs(HudMarkerPool) do
        if not activeKeys[k] and Core.IsValidObj(entry.Root) then
            pcall(function() entry.Root:SetVisibility(1) end)
        end
    end

    return AnyCustomOrPlayerMarkerEnabled()
end

EnsureHudOverlay = function()
    if not AnyCustomOrPlayerMarkerEnabled() then return end
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    if not Core.IsValidObj(HudOverlayCanvas) then
        -- Attach directly to Main Sequence's own WBP_HUDMarkerManager_C.CanvasPanel!
        local okM, mgrList = pcall(FindAllOf, "WBP_HUDMarkerManager_C")
        if okM and mgrList then
            for _, mgr in ipairs(mgrList) do
                if Core.IsValidObj(mgr) and Core.IsValidObj(mgr.CanvasPanel) then
                    HudOverlayRoot = mgr
                    HudOverlayCanvas = mgr.CanvasPanel
                    Core.Log("[BetterMapMarkers] Attached custom HUD marker overlay to WBP_HUDMarkerManager_C.CanvasPanel")
                    break
                end
            end
        end
    end

    if HudOverlayPollActive or not Core.IsValidObj(HudOverlayCanvas) then return end
    HudOverlayPollActive = true
    local function TickOverlay()
        local ok, keep = pcall(UpdateCustomAndPlayerHudMarkers)
        if ok and keep and Core.IsValidObj(HudOverlayCanvas) then
            ExecuteInGameThreadWithDelay(33, TickOverlay)
        else
            HudOverlayPollActive = false
        end
    end
    ExecuteInGameThreadWithDelay(33, TickOverlay)
end

--------------------------------------------------------------------------------
-- (a), (c), (d) Native WBP_MapMarkers_C & WBP_MapObjectEntry_C Enhancement
--------------------------------------------------------------------------------

local TrackedMapPanels = {} -- panelAddr -> { Panel, CustomBox, Buttons = {} }
local EnhancedEntries  = {} -- entryAddr -> { SwatchBtn, SwatchFill, Key }

local function WalkChildren(parent, visitor)
    if not Core.IsValidObj(parent) then return end
    if parent.GetRootWidget then
        local okR, rw = pcall(function() return parent:GetRootWidget() end)
        if okR and Core.IsValidObj(rw) then
            visitor(rw)
            WalkChildren(rw, visitor)
        end
    end
    if parent.GetChildrenCount and parent.GetChildAt then
        local okN, n = pcall(function() return tonumber(parent:GetChildrenCount()) or 0 end)
        if okN and n > 0 then
            for i = 0, math.min(n, 128) - 1 do
                local okC, child = pcall(function() return parent:GetChildAt(i) end)
                if okC and Core.IsValidObj(child) then
                    visitor(child)
                    WalkChildren(child, visitor)
                end
            end
        end
    end
end

local PlayerCheckboxEntries = {} -- entryAddr -> playerName
local CustomWaypointEntries = {} -- entryAddr -> wp table

local function NavigateWorldMapToLocation(wx, wy, wz)
    pcall(function()
        local okP, poiList = pcall(FindAllOf, "WBP_MapPOIList_C")
        if okP and poiList then
            for _, poi in ipairs(poiList) do
                if Core.IsValidObj(poi) and Core.IsValidObj(poi.MapPawn) then
                    local mp = poi.MapPawn
                    -- Preserve current World Map altitude/zoom (never drop camera inside the station!)
                    local targetZ = wz + 120000.0
                    if mp.K2_GetActorLocation then
                        local curLoc = mp:K2_GetActorLocation()
                        if curLoc and type(curLoc.Z) == "number" then
                            targetZ = math.max(wz + 80000.0, curLoc.Z)
                        end
                    end
                    if mp.K2_SetActorLocation then
                        mp:K2_SetActorLocation({ X = wx, Y = wy, Z = targetZ }, false, {}, false)
                        return
                    end
                end
            end
        end
    end)
end

local function SetNativeCheckBoxState(wbpCheck, checked)
    if not Core.IsValidObj(wbpCheck) then return end
    pcall(function()
        if wbpCheck.SetIsChecked then wbpCheck:SetIsChecked(checked == true) end
        if Core.IsValidObj(wbpCheck.CheckBox) and wbpCheck.CheckBox.SetIsChecked then
            wbpCheck.CheckBox:SetIsChecked(checked == true)
        elseif Core.IsValidObj(wbpCheck.CheckBox_0) and wbpCheck.CheckBox_0.SetIsChecked then
            wbpCheck.CheckBox_0:SetIsChecked(checked == true)
        end
    end)
end

local function IsLocalPlayerNameOrObj(pc, titleStr, saveableObj)
    if Core.IsValidObj(pc) then
        if Core.IsValidObj(saveableObj) and Core.IsValidObj(pc.PlayerObject) then
            if saveableObj:GetAddress() == pc.PlayerObject:GetAddress() then
                return true
            end
        end
        local localName = ""
        pcall(function()
            if Core.IsValidObj(pc.PlayerState) and pc.PlayerState.GetPlayerName then
                localName = NormalizeKey(SafeStr(pc.PlayerState:GetPlayerName()))
            end
        end)
        if localName ~= "" and titleStr ~= "" and localName:lower() == titleStr:lower() then
            return true
        end
    end
    return false
end

local function UpdateAllSwatchesForKey(mKey, rgb)
    local lc = MakeLinearColor(rgb, 1.0)
    for _, info in pairs(EnhancedEntries) do
        if info and info.Key == mKey and Core.IsValidObj(info.SwatchFill) then
            pcall(function()
                info.SwatchFill:SetBrushColor(lc)
                if info.SwatchFill.InvalidateLayoutAndVolatility then
                    info.SwatchFill:InvalidateLayoutAndVolatility()
                end
            end)
        end
    end
end

local function EnhanceMapObjectEntry(entry, pc, isPlayerRow)
    if not Core.IsValidObj(entry) then return end
    local addr = entry:GetAddress()
    if EnhancedEntries[addr] and Core.IsValidObj(EnhancedEntries[addr].SwatchBtn) then return end

    local titleStr = ExtractTextFromWBPText(entry.TitleText)
    local so = nil
    pcall(function() so = entry["Saveable Object"] end)
    if titleStr == "" and Core.IsValidObj(so) then
        pcall(function()
            if StationData.GetStationDisplayName then
                local sn = StationData.GetStationDisplayName(so)
                if type(sn) == "string" and sn ~= "" and sn ~= "Station" then titleStr = NormalizeKey(sn) end
            end
            if titleStr == "" then
                for _, prop in ipairs({ "DisplayName", "Name", "PlayerName", "ShipName", "StationName" }) do
                    local v = SafeStr(so[prop])
                    if v ~= "" then titleStr = NormalizeKey(v) break end
                end
            end
        end)
    end
    if titleStr == "" then return end

    -- (5) Never add a checkbox or colour picker next to the local player's own username!
    if isPlayerRow and IsLocalPlayerNameOrObj(pc, titleStr, so) then
        return
    end

    local rowHBox = nil
    pcall(function()
        local cur = Core.IsValidObj(entry.WBP_CheckBox) and entry.WBP_CheckBox or entry.TitleText
        for _ = 1, 5 do
            if not Core.IsValidObj(cur) or not cur.GetParent then break end
            local p = cur:GetParent()
            if not Core.IsValidObj(p) then break end
            if SafeStr(p:GetClass():GetFName()) == "HorizontalBox" then
                rowHBox = p
                break
            end
            cur = p
        end
    end)
    if not Core.IsValidObj(rowHBox) then return end

    -- (1) Collapse hidden DeleteButton / WBP_Toggle_Icon spacers so the colour swatch sits RIGHT next to WBP_CheckBox!
    pcall(function()
        if Core.IsValidObj(entry.DeleteButton) and entry.DeleteButton:GetVisibility() == 2 then
            entry.DeleteButton:SetVisibility(1) -- Collapsed (free reserved space!)
        end
        if Core.IsValidObj(entry.WBP_Toggle_Icon) and entry.WBP_Toggle_Icon:GetVisibility() == 2 then
            entry.WBP_Toggle_Icon:SetVisibility(1)
        end
        if Core.IsValidObj(entry.WBP_CheckBox) and Core.IsValidObj(entry.WBP_CheckBox.Slot) then
            entry.WBP_CheckBox.Slot:SetPadding({ Left = 4.0, Top = 0.0, Right = 4.0, Bottom = 0.0 })
        end
    end)

    local outer = Core.GetWidgetOuter(entry)
    local mKey = isPlayerRow and ("player:" .. titleStr) or titleStr
    local curCol = GetMarkerColor(mKey, isPlayerRow and DEFAULT_PLAYER_COLOR or DEFAULT_COLOR)

    -- (2) For Player rows, unhide & reuse the REAL native entry.WBP_CheckBox!
    if isPlayerRow and Core.IsValidObj(entry.WBP_CheckBox) then
        PlayerCheckboxEntries[addr] = titleStr
        pcall(function()
            entry.WBP_CheckBox:SetVisibility(0) -- Visible
            SetNativeCheckBoxState(entry.WBP_CheckBox, State.playerEnabled[titleStr] == true)
        end)
    end

    -- (a) Inject palette colour swatch button right next to the checkbox
    local swBox, swBtn, swFill = CreateOverlayButton(entry, pc, outer, nil, MakeLinearColor(curCol, 1.0), 22.0, 22.0, function()
        OpenPalettePopup("Colour: " .. titleStr, function(rgb)
            SetMarkerColor(mKey, rgb)
            UpdateAllSwatchesForKey(mKey, rgb)
            if RefreshAllBuiltinHudMarkers then pcall(RefreshAllBuiltinHudMarkers) end
        end)
    end)
    if Core.IsValidObj(swBox) then
        local s = rowHBox:AddChildToHorizontalBox(swBox)
        if Core.IsValidObj(s) then
            pcall(function() s:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }); s:SetVerticalAlignment(2) end)
        end
        EnhancedEntries[addr] = { SwatchBtn = swBtn, SwatchFill = swFill, Key = mKey }
    end
end

local function EnhanceMapMarkersPanel(panel)
    if not Core.IsValidObj(panel) then return end
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end
    local container = panel.Container
    if not Core.IsValidObj(container) then return end

    -- 1. Enhance every built-in WBP_MapObjectEntry_C row (direct FindAllOf: only ~15-30 instances exist!)
    local okEntries, entries = pcall(FindAllOf, "WBP_MapObjectEntry_C")
    if okEntries and entries then
        for _, node in ipairs(entries) do
            if Core.IsValidObj(node) then
                local isPlayerRow = false
                pcall(function()
                    if Core.IsValidObj(node.WBP_CheckBox) then
                        local vis = node.WBP_CheckBox:GetVisibility()
                        if vis == 1 or vis == 2 then isPlayerRow = true end
                    end
                    local so = node["Saveable Object"]
                    if Core.IsValidObj(so) then
                        local soCls = SafeStr(so:GetClass():GetFName()):lower()
                        if soCls:find("player", 1, true) then isPlayerRow = true end
                    end
                end)
                pcall(EnhanceMapObjectEntry, node, pc, isPlayerRow)
            end
        end
    end

    -- 2. (d) Append / refresh Custom Waypoints section at the bottom of panel.Container
    -- Note: WBP_MapMarkers_C:RefreshList calls container:ClearChildren(), which detaches CustomBox
    -- even though CustomBox is still a valid UObject — always verify parent == container!
    local pAddr = panel:GetAddress()
    local tracked = TrackedMapPanels[pAddr]
    local outer = Core.GetWidgetOuter(panel)
    local isAttachedToContainer = false
    if tracked and Core.IsValidObj(tracked.CustomBox) and tracked.CustomBox.GetParent then
        pcall(function()
            local curP = tracked.CustomBox:GetParent()
            if Core.IsValidObj(curP) and curP:GetAddress() == container:GetAddress() then
                isAttachedToContainer = true
            end
        end)
    end
    if not isAttachedToContainer then
        if tracked and tracked.Buttons then
            for _, b in ipairs(tracked.Buttons) do Core.UnregisterWBPButtonClick(b) end
        end
        local cBox = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
        if Core.IsValidObj(cBox) then
            pcall(function() container:AddChild(cBox) end)
            tracked = { Panel = panel, CustomBox = cBox, Buttons = {} }
            TrackedMapPanels[pAddr] = tracked
        end
    end

    if tracked and Core.IsValidObj(tracked.CustomBox) then
        for _, b in ipairs(tracked.Buttons) do Core.UnregisterWBPButtonClick(b) end
        tracked.Buttons = {}
        pcall(function() if tracked.CustomBox.ClearChildren then tracked.CustomBox:ClearChildren() end end)

        -- Orange header bar matching ▼ Stations / ▼ Ships / ▼ Players
        local hdrBorder = Core.CreateRawWidget(PATHS.BorderClass, outer)
        local hdrTxt = Core.CreateUserWidget(PATHS.WBPTextClass, panel, pc)
        if Core.IsValidObj(hdrBorder) and Core.IsValidObj(hdrTxt) then
            pcall(function()
                hdrBorder:SetBrushColor(UI_COLORS.HeaderOrange)
                hdrBorder:SetPadding({ Left = 8.0, Top = 4.0, Right = 8.0, Bottom = 4.0 })
                hdrTxt:SetSize(14)
                hdrTxt:SetText(Core.MakeText("▼ Custom Waypoints"))
                hdrBorder:AddChild(hdrTxt)
            end)
            local hs = tracked.CustomBox:AddChildToVerticalBox(hdrBorder)
            if Core.IsValidObj(hs) then pcall(function() hs:SetPadding({ Left = 0.0, Top = 6.0, Right = 0.0, Bottom = 4.0 }) end) end
        end

        -- Native WBP_MapObjectEntry_C rows for every custom waypoint (native checkbox, native delete icon, seamless row click)
        for _, wp in ipairs(State.waypoints) do
            local entry = Core.CreateUserWidget(PATHS.MapObjectEntryClass, panel, pc)
            if Core.IsValidObj(entry) then
                local eAddr = entry:GetAddress()
                CustomWaypointEntries[eAddr] = wp
                EnhancedEntries[eAddr] = { SwatchBtn = entry, Key = "wp:" .. tostring(wp.id) }

                pcall(function()
                    if Core.IsValidObj(entry.TitleText) then
                        if entry.TitleText.SetText then entry.TitleText:SetText(Core.MakeText(wp.name))
                        elseif Core.IsValidObj(entry.TitleText.TextBlock) then entry.TitleText.TextBlock:SetText(Core.MakeText(wp.name)) end
                    end
                    if Core.IsValidObj(entry.WBP_Toggle_Icon) then entry.WBP_Toggle_Icon:SetVisibility(1) end
                    if Core.IsValidObj(entry.WBP_CheckBox) then
                        entry.WBP_CheckBox:SetVisibility(0)
                        SetNativeCheckBoxState(entry.WBP_CheckBox, wp.enabled ~= false)
                        if Core.IsValidObj(entry.WBP_CheckBox.Slot) then
                            entry.WBP_CheckBox.Slot:SetPadding({ Left = 4.0, Top = 0.0, Right = 4.0, Bottom = 0.0 })
                        end
                    end
                    if Core.IsValidObj(entry.DeleteButton) then
                        entry.DeleteButton:SetVisibility(0)
                    end
                end)

                local rowHBox = nil
                pcall(function()
                    local cur = Core.IsValidObj(entry.WBP_CheckBox) and entry.WBP_CheckBox or entry.TitleText
                    for _ = 1, 5 do
                        if not Core.IsValidObj(cur) or not cur.GetParent then break end
                        local p = cur:GetParent()
                        if not Core.IsValidObj(p) then break end
                        if SafeStr(p:GetClass():GetFName()) == "HorizontalBox" then rowHBox = p break end
                        cur = p
                    end
                end)
                if Core.IsValidObj(rowHBox) then
                    local eOuter = Core.GetWidgetOuter(entry)
                    -- Use ASCII "E" (Main Sequence's UI font doesn't include Unicode pencil glyph) tinted with waypoint colour
                    local editBox, editBtn = CreateOverlayButton(entry, pc, eOuter, "E", MakeLinearColor(wp.color or DEFAULT_WP_COLOR, 0.90), 22.0, 22.0, function()
                        OpenWaypointDialog(wp)
                    end)
                    if Core.IsValidObj(editBox) then
                        tracked.Buttons[#tracked.Buttons + 1] = editBtn
                        local es = rowHBox:AddChildToHorizontalBox(editBox)
                        if Core.IsValidObj(es) then
                            pcall(function() es:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }); es:SetVerticalAlignment(2) end)
                        end
                    end
                end

                tracked.CustomBox:AddChildToVerticalBox(entry)
            end
        end
    end
end

RefreshAllMapMarkersPanels = function()
    for addr, tracked in pairs(TrackedMapPanels) do
        if tracked and Core.IsValidObj(tracked.Panel) then
            pcall(EnhanceMapMarkersPanel, tracked.Panel)
        else
            TrackedMapPanels[addr] = nil
        end
    end
end

--------------------------------------------------------------------------------
-- Feature Lifecycle & Native Blueprint Hooks
--------------------------------------------------------------------------------

function Feature.Init()
    Core.RegisterConfigurableKeybind({
        ConfigKey   = "CreateWaypointKey",
        DefaultKey  = DEFAULT_WAYPOINT_KEY,
        MappingName = WAYPOINT_MAPPING,
        Label       = "Create Waypoint",
        OnPress     = function()
            OpenWaypointDialog(nil)
        end,
    })
    if Key and Key.ESCAPE then
        RegisterKeyBind(Key.ESCAPE, function()
            if Core.IsValidObj(ActivePaletteWin) then
                ExecuteInGameThread(ClosePalettePopup)
            elseif Core.IsValidObj(ActiveWpWin) then
                ExecuteInGameThread(CloseWaypointDialog)
            end
        end)
    end
end

function Feature.RegisterHooks()
    -- 1. Window close button for our Waypoint & Palette popups
    Core.TryRegisterHook(
        "WindowBase_CloseWindow_BMM",
        "/Game/Blueprints/Widgets/Basic/WBP_WindowBase.WBP_WindowBase_C:BndEvt__WBP_WindowBase_WBP_WindowHeader_K2Node_ComponentBoundEvent_1_CloseWindow__DelegateSignature",
        function(Context)
            local w = Context:get()
            if not Core.IsValidObj(w) then return end
            local wAddr = w:GetAddress()
            if Core.IsValidObj(ActivePaletteWin) and wAddr == ActivePaletteWin:GetAddress() then
                ExecuteInGameThreadWithDelay(10, ClosePalettePopup)
            elseif Core.IsValidObj(ActiveWpWin) and wAddr == ActiveWpWin:GetAddress() then
                ExecuteInGameThreadWithDelay(10, CloseWaypointDialog)
            end
        end
    )

    -- 2. Native WBP_ColourPalettes_C selection callback
    Core.TryRegisterHook(
        "BMM_ColourPalettes_Bubble",
        "/Game/Blueprints/Widgets/Display/WBP_ColourPalettes.WBP_ColourPalettes_C:BubblePaletteEvent",
        function(Context, PaletteParam)
            local palW = Context:get()
            if not Core.IsValidObj(palW) then return end
            local cb = PaletteCallbackByWidget[palW:GetAddress()]
            if type(cb) ~= "function" then return end
            local rgb = ExtractColorFromPaletteParam(PaletteParam)
            if rgb then
                ExecuteInGameThreadWithDelay(10, function() pcall(cb, rgb) end)
            end
        end
    )

    -- 3. Native WBP_MapMarkers_C:RefreshList (fires every time the World Map opens/refreshes!)
    Core.TryRegisterHook(
        "BMM_MapMarkers_RefreshList",
        "/Game/Blueprints/Widgets/Display/WBP_MapMarkers.WBP_MapMarkers_C:RefreshList",
        function(Context)
            local panel = Context:get()
            if not Core.IsValidObj(panel) then return end
            ExecuteInGameThreadWithDelay(60, function()
                if Core.IsValidObj(panel) then
                    pcall(EnhanceMapMarkersPanel, panel)
                end
            end)
        end
    )

    -- 3b. Direct hook on WBP_MapObjectEntry_C:SetObject so every row gets enhanced immediately on creation
    Core.TryRegisterHook(
        "BMM_MapObjectEntry_SetObject",
        "/Game/Blueprints/Widgets/HUDs/Map/WBP_MapObjectEntry.WBP_MapObjectEntry_C:SetObject",
        function(Context)
            local entry = Context:get()
            if not Core.IsValidObj(entry) then return end
            ExecuteInGameThreadWithDelay(40, function()
                if not Core.IsValidObj(entry) then return end
                local pc = Core.GetLocalPlayerController()
                if not Core.IsValidObj(pc) then return end
                local isPlayerRow = false
                pcall(function()
                    if Core.IsValidObj(entry.WBP_CheckBox) then
                        local vis = entry.WBP_CheckBox:GetVisibility()
                        if vis == 1 or vis == 2 then isPlayerRow = true end
                    end
                    local so = entry["Saveable Object"]
                    if Core.IsValidObj(so) then
                        local soCls = SafeStr(so:GetClass():GetFName()):lower()
                        if soCls:find("player", 1, true) then isPlayerRow = true end
                    end
                end)
                pcall(EnhanceMapObjectEntry, entry, pc, isPlayerRow)
            end)
        end
    )

    -- 3c. Hook native WBP_MapObjectEntry_C checkbox, delete, and row-click delegates for Player & Custom Waypoint rows!
    Core.TryRegisterHook(
        "BMM_MapObjectEntry_CheckChanged",
        "/Game/Blueprints/Widgets/HUDs/Map/WBP_MapObjectEntry.WBP_MapObjectEntry_C:BndEvt__WBP_MapObjectEntry_WBP_CheckBox_K2Node_ComponentBoundEvent_3_OnCheckStateChanged__DelegateSignature",
        function(Context, CheckedParam)
            local entry = Context:get()
            if not Core.IsValidObj(entry) then return end
            local addr = entry:GetAddress()
            local pName = PlayerCheckboxEntries[addr]
            local wp = CustomWaypointEntries[addr]
            if not pName and not wp then return end
            local isChecked = nil
            pcall(function()
                if type(CheckedParam) == "boolean" then isChecked = CheckedParam
                elseif CheckedParam and CheckedParam.get then isChecked = (CheckedParam:get() == true) end
            end)
            -- Update state SYNCHRONOUSLY so if the native Blueprint triggers RefreshList immediately,
            -- the rebuilt checkbox already reflects the new toggled state!
            if pName then
                State.playerEnabled[pName] = (isChecked ~= nil) and isChecked or (not (State.playerEnabled[pName] == true))
            elseif wp then
                wp.enabled = (isChecked ~= nil) and isChecked or (not (wp.enabled ~= false))
            end
            ExecuteInGameThreadWithDelay(10, function()
                SaveStateToDisk()
                EnsureHudOverlay()
            end)
        end
    )
    Core.TryRegisterHook(
        "BMM_MapObjectEntry_Delete",
        "/Game/Blueprints/Widgets/HUDs/Map/WBP_MapObjectEntry.WBP_MapObjectEntry_C:BndEvt__WBP_MapObjectEntry_DeleteButton_K2Node_ComponentBoundEvent_2_OnButtonPressedEvent__DelegateSignature",
        function(Context)
            local entry = Context:get()
            if not Core.IsValidObj(entry) then return end
            local wp = CustomWaypointEntries[entry:GetAddress()]
            if not wp then return end
            ExecuteInGameThreadWithDelay(10, function()
                for i = #State.waypoints, 1, -1 do
                    if State.waypoints[i].id == wp.id then
                        table.remove(State.waypoints, i)
                        break
                    end
                end
                SaveStateToDisk()
                if RefreshAllMapMarkersPanels then pcall(RefreshAllMapMarkersPanels) end
            end)
        end
    )
    Core.TryRegisterHook(
        "BMM_MapObjectEntry_RowClick",
        "/Game/Blueprints/Widgets/HUDs/Map/WBP_MapObjectEntry.WBP_MapObjectEntry_C:BndEvt__WBP_MapObjectEntry_Button_K2Node_ComponentBoundEvent_0_OnButtonPressedEvent__DelegateSignature",
        function(Context)
            local entry = Context:get()
            if not Core.IsValidObj(entry) then return end
            local wp = CustomWaypointEntries[entry:GetAddress()]
            if not wp then return end
            ExecuteInGameThreadWithDelay(10, function()
                NavigateWorldMapToLocation(wp.x, wp.y, wp.z)
            end)
        end
    )

    -- 4. Native WBP_HUDMarker_C hooks for arrow colour + appending marker name below distance
    for _, spec in ipairs({
        { "BMM_HUDMarker_SetDistance", "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarker.WBP_HUDMarker_C:SetDistance" },
        { "BMM_HUDMarker_SetOnScreen", "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarker.WBP_HUDMarker_C:SetOnScreen" },
        { "BMM_HUDMarker_Construct",   "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarker.WBP_HUDMarker_C:Construct" },
    }) do
        Core.TryRegisterHook(spec[1], spec[2], function(Context)
            local marker = Context:get()
            if Core.IsValidObj(marker) then
                ExecuteInGameThread(function()
                    if Core.IsValidObj(marker) then
                        pcall(ApplyStylingToBuiltinHudMarker, marker)
                    end
                end)
            end
        end)
    end

    -- 5. Per-save persistence hooks
    Core.TryRegisterHook(
        "BMM_LoadExistingGame",
        "/Script/MainSequence.DMSWorldSubsystem:LoadExistingGame",
        function(_, SaveNameParam)
            local saveName = SafeStr(Core.UnwrapStruct(SaveNameParam))
            ExecuteInGameThread(function()
                if saveName ~= "" then
                    LoadStateFromDisk(saveName)
                    ExecuteInGameThreadWithDelay(1500, EnsureHudOverlay)
                end
            end)
        end
    )
    Core.TryRegisterHook(
        "BMM_SaveGame",
        "/Script/MainSequence.DMSWorldSubsystem:SaveGame",
        function(_, SlotNameParam)
            local slotName = SafeStr(Core.UnwrapStruct(SlotNameParam))
            ExecuteInGameThread(function()
                if slotName ~= "" then State.saveKey = SanitizeSaveKey(slotName) end
                SaveStateToDisk()
            end)
        end
    )
    Core.TryRegisterHook(
        "BMM_StartNewGame",
        "/Script/MainSequence.DMSWorldSubsystem:StartNewGame",
        function()
            ExecuteInGameThread(function()
                State.saveKey = "new_game"
                State.colors = {}
                State.playerEnabled = {}
                State.waypoints = {}
                State.nextWpId = 1
            end)
        end
    )
end

function Feature.OnMapLoad()
    ClosePalettePopup()
    CloseWaypointDialog()
    DestroyHudOverlay()
    TrackedMapPanels = {}
    EnhancedEntries = {}
    TrackedHudMarkers = {}
end

function Feature.OnClientRestart()
    -- Re-register Blueprint hooks once /Game/ widgets (WBP_HUDMarker_C, WBP_MapMarkers_C, etc.) are loaded in memory!
    ExecuteInGameThreadWithDelay(1500, function()
        Feature.RegisterHooks()
        pcall(RefreshAllBuiltinHudMarkers)
        pcall(EnsureHudOverlay)
    end)
end

function Feature.PruneCaches()
    for addr, entry in pairs(EnhancedEntries) do
        if not entry or not Core.IsValidObj(entry.SwatchBtn) then EnhancedEntries[addr] = nil end
    end
    for addr, tracked in pairs(TrackedMapPanels) do
        if not tracked or not Core.IsValidObj(tracked.Panel) then TrackedMapPanels[addr] = nil end
    end
    for addr, entry in pairs(TrackedHudMarkers) do
        if not entry or not Core.IsValidObj(entry.Widget) then TrackedHudMarkers[addr] = nil end
    end
end

return Feature
