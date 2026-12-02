-- Elvenide's Better Map Markers for Main Sequence
-- 1. Palette color button next to each checkbox in the World Map's Map Markers UI.
-- 2. Tints HUD marker arrows with the chosen palette color and appends the marker name below the arrow.
-- 3. Adds checkboxes and palette color buttons for Players in the Map Markers UI with live HUD tracking.
-- 4. Configurable keybind (default J) to create/edit/delete custom waypoints at the player's exact location,
--    listed in a Custom Waypoints section at the bottom of the Map Markers UI (100% save-safe sidecar JSON).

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
    WindowBaseClass    = "/Game/Blueprints/Widgets/Basic/WBP_WindowBase.WBP_WindowBase_C",
    WBPTextClass       = "/Game/Blueprints/Widgets/Basic/WBP_Text.WBP_Text_C",
    WBPButtonClass     = "/Game/Blueprints/Widgets/Basic/WBP_Button.WBP_Button_C",
    WBPTextInputClass  = "/Game/Blueprints/Widgets/Basic/WBP_TextInput.WBP_TextInput_C",
    BorderClass        = "/Script/UMG.Border",
    CanvasPanelClass   = "/Script/UMG.CanvasPanel",
    HorizontalBoxClass = "/Script/UMG.HorizontalBox",
    VerticalBoxClass   = "/Script/UMG.VerticalBox",
    SizeBoxClass       = "/Script/UMG.SizeBox",
    OverlayClass       = "/Script/UMG.Overlay",
    ImageClass         = "/Script/UMG.Image",
    ButtonClass        = "/Script/UMG.Button",
    CheckBoxClass      = "/Script/UMG.CheckBox",
}

-- Main Sequence palette colors (index 1 = vanilla marker cyan-blue)
local PALETTE_COLORS = {
    { Name = "Cyan",    R = 0.42, G = 0.80, B = 1.00 },
    { Name = "Gold",    R = 0.96, G = 0.72, B = 0.14 },
    { Name = "Orange",  R = 0.96, G = 0.46, B = 0.12 },
    { Name = "Red",     R = 0.95, G = 0.24, B = 0.24 },
    { Name = "Pink",    R = 0.96, G = 0.36, B = 0.68 },
    { Name = "Magenta", R = 0.82, G = 0.24, B = 0.92 },
    { Name = "Violet",  R = 0.56, G = 0.34, B = 0.98 },
    { Name = "Blue",    R = 0.24, G = 0.52, B = 1.00 },
    { Name = "Teal",    R = 0.16, G = 0.84, B = 0.76 },
    { Name = "Green",   R = 0.24, G = 0.88, B = 0.40 },
    { Name = "Lime",    R = 0.68, G = 0.94, B = 0.20 },
    { Name = "Yellow",  R = 0.98, G = 0.92, B = 0.24 },
    { Name = "White",   R = 0.95, G = 0.96, B = 0.98 },
    { Name = "Silver",  R = 0.68, G = 0.74, B = 0.82 },
    { Name = "Coral",   R = 1.00, G = 0.54, B = 0.46 },
    { Name = "Mint",    R = 0.54, G = 0.98, B = 0.78 },
}

local UI_COLORS = {
    HeaderOrange = { R = 0.84, G = 0.53, B = 0.06, A = 1.0 },
    RowDark      = { R = 0.07, G = 0.08, B = 0.10, A = 0.92 },
    RowAlt       = { R = 0.10, G = 0.11, B = 0.14, A = 0.92 },
    BorderDim    = { R = 0.28, G = 0.32, B = 0.38, A = 0.95 },
    DangerRed    = { R = 0.78, G = 0.18, B = 0.18, A = 0.95 },
    TextWhite    = { R = 0.96, G = 0.97, B = 0.99, A = 1.0 },
    TextMuted    = { R = 0.72, G = 0.76, B = 0.82, A = 1.0 },
}

--------------------------------------------------------------------------------
-- Per-Save Sidecar Persistence (100% Save-Safe)
--------------------------------------------------------------------------------

local State = {
    saveKey       = nil,
    colors        = {}, -- markerKey -> paletteIndex (1..#PALETTE_COLORS)
    playerEnabled = {}, -- playerKey -> bool
    waypoints     = {}, -- array of { id, name, x, y, z, colorIdx, enabled }
    nextWpId      = 1,
}

local function SafeStr(val)
    if type(val) == "string" then return val end
    if val == nil then return "" end
    local ok, s = pcall(function() return val:ToString() end)
    return (ok and type(s) == "string") and s or ""
end

local function SanitizeSaveKey(name)
    if type(name) ~= "string" or name == "" then return "default" end
    local s = name:gsub("_[sSmM]$", ""):gsub("[^%w%-%_]", "_")
    return (s ~= "") and s or "default"
end

local function GetSidecarDir()
    return Core.GetModDir() .. "/saves"
end

local function GetSidecarPath(saveKey)
    return GetSidecarDir() .. "/" .. SanitizeSaveKey(saveKey) .. ".json"
end

local function EscapeJson(s)
    return tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\r", "")
end

local function SaveStateToDisk()
    if not State.saveKey then return end
    local dir = GetSidecarDir()
    pcall(function() os.execute('mkdir "' .. dir:gsub("/", "\\") .. '" >nul 2>&1') end)
    local path = GetSidecarPath(State.saveKey)
    local f = io.open(path, "w")
    if not f then
        Core.Log("[BetterMapMarkers] Warning: could not write sidecar at " .. path)
        return
    end
    local lines = { "{" }
    lines[#lines + 1] = string.format('  "nextWpId": %d,', tonumber(State.nextWpId) or 1)

    -- colors
    lines[#lines + 1] = '  "colors": {'
    local cKeys = {}
    for k in pairs(State.colors) do cKeys[#cKeys + 1] = k end
    table.sort(cKeys)
    for i, k in ipairs(cKeys) do
        local comma = (i < #cKeys) and "," or ""
        lines[#lines + 1] = string.format('    "%s": %d%s', EscapeJson(k), tonumber(State.colors[k]) or 1, comma)
    end
    lines[#lines + 1] = '  },'

    -- playerEnabled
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

    -- waypoints
    lines[#lines + 1] = '  "waypoints": ['
    for i, wp in ipairs(State.waypoints) do
        local comma = (i < #State.waypoints) and "," or ""
        lines[#lines + 1] = string.format(
            '    {"id": %d, "name": "%s", "x": %.2f, "y": %.2f, "z": %.2f, "colorIdx": %d, "enabled": %s}%s',
            tonumber(wp.id) or i, EscapeJson(wp.name),
            tonumber(wp.x) or 0.0, tonumber(wp.y) or 0.0, tonumber(wp.z) or 0.0,
            tonumber(wp.colorIdx) or 1, (wp.enabled ~= false) and "true" or "false", comma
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

    local path = GetSidecarPath(State.saveKey)
    local f = io.open(path, "r")
    if not f then return end
    local raw = f:read("*a") or ""
    f:close()

    local nid = raw:match('"nextWpId"%s*:%s*(%d+)')
    if nid then State.nextWpId = math.max(1, tonumber(nid) or 1) end

    local colorsBlock = raw:match('"colors"%s*:%s*(%b{})')
    if colorsBlock then
        for k, v in colorsBlock:gmatch('"([^"]+)"%s*:%s*(%d+)') do
            local idx = tonumber(v)
            if idx and idx >= 1 and idx <= #PALETTE_COLORS then
                State.colors[k] = idx
            end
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
            local cIdx = tonumber(objStr:match('"colorIdx"%s*:%s*(%d+)')) or 1
            local enStr = objStr:match('"enabled"%s*:%s*(true|false)')
            if id and name and x and y and z then
                State.waypoints[#State.waypoints + 1] = {
                    id       = id,
                    name     = name:gsub('\\"', '"'):gsub("\\\\", "\\"),
                    x        = x,
                    y        = y,
                    z        = z,
                    colorIdx = Core.Clamp(cIdx, 1, #PALETTE_COLORS),
                    enabled  = (enStr ~= "false"),
                }
                if id >= State.nextWpId then State.nextWpId = id + 1 end
            end
        end
    end
    Core.Log(string.format("[BetterMapMarkers] Loaded state for '%s' (%d colors, %d waypoints)",
        State.saveKey, (function() local n=0; for _ in pairs(State.colors) do n=n+1 end; return n end)(), #State.waypoints))
end

local function NormalizeMarkerKey(name)
    if type(name) ~= "string" then return "" end
    return (name:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function GetPaletteEntry(idx)
    local i = Core.Clamp(tonumber(idx) or 1, 1, #PALETTE_COLORS)
    return PALETTE_COLORS[i], i
end

local function GetMarkerColor(markerKey)
    local idx = State.colors[markerKey] or 1
    return GetPaletteEntry(idx)
end

local function SetMarkerColor(markerKey, paletteIdx)
    if not markerKey or markerKey == "" then return end
    State.colors[markerKey] = Core.Clamp(tonumber(paletteIdx) or 1, 1, #PALETTE_COLORS)
    SaveStateToDisk()
end

--------------------------------------------------------------------------------
-- Native Icon & Widget Helpers
--------------------------------------------------------------------------------

local CachedTextures = {}
local function FindOptionalTexture(key, paths)
    if CachedTextures[key] ~= nil then
        return CachedTextures[key] or nil
    end
    for _, p in ipairs(paths) do
        local obj = Core.FindOrLoadClass(p)
        if Core.IsValidObj(obj) then
            CachedTextures[key] = obj
            return obj
        end
    end
    CachedTextures[key] = false
    return nil
end

local function GetPaletteIconTex()
    return FindOptionalTexture("palette", {
        "/Game/Materials/Icons/UI/T_UI_Paint.T_UI_Paint",
        "/Game/Materials/Icons/UI/T_UI_Palette.T_UI_Palette",
        "/Game/Materials/Icons/UI/T_UI_Color.T_UI_Color",
        "/Game/Materials/Icons/T_Paint.T_Paint",
        "/Game/Materials/UI_Textures/T_PaintIcon.T_PaintIcon",
    })
end

local function GetTrashIconTex()
    return FindOptionalTexture("trash", {
        "/Game/Materials/Icons/UI/T_UI_Trash.T_UI_Trash",
        "/Game/Materials/Icons/UI/T_UI_Delete.T_UI_Delete",
        "/Game/Materials/Icons/UI/T_UI_Disassemble.T_UI_Disassemble",
        "/Game/Materials/Icons/T_Trash.T_Trash",
        "/Game/Materials/UI_Textures/T_TrashIcon.T_TrashIcon",
    })
end

local function MakeLinearColor(entry, alpha)
    return { R = entry.R, G = entry.G, B = entry.B, A = alpha or 1.0 }
end

local function FormatDistanceMeters(distCm)
    local m = math.max(0.0, (tonumber(distCm) or 0.0) / 100.0)
    if m >= 1000.0 then
        return string.format("%.1f km", m / 1000.0)
    end
    return string.format("%.0f m", m)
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

-- Helper to create a reliable clickable button backed by WBP_Button_C + Overlay (so label/color renders cleanly)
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
    if labelStr and labelStr ~= "" then
        local txt = Core.CreateUserWidget(PATHS.WBPTextClass, parentWin, pc)
        if Core.IsValidObj(txt) then
            pcall(function()
                txt:SetVisibility(3) -- HitTestInvisible
                txt:SetSize(12)
                txt:SetText(Core.MakeText(labelStr))
            end)
            local tSlot = ov:AddChildToOverlay(txt)
            if Core.IsValidObj(tSlot) then
                pcall(function()
                    tSlot:SetHorizontalAlignment(2)
                    tSlot:SetVerticalAlignment(2)
                    tSlot:SetPadding({ Left = 8.0, Top = 2.0, Right = 8.0, Bottom = 2.0 })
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
    return box, btn, fillBorder
end

local function CreateColorSwatchButton(parentWin, pc, outer, paletteIdx, sizePx, onClick)
    local sz = sizePx or 24.0
    local col = GetPaletteEntry(paletteIdx)
    return CreateOverlayButton(parentWin, pc, outer, nil, MakeLinearColor(col, 1.0), sz, sz, onClick)
end

local function UpdateSwatchButtonColor(fillBorder, paletteIdx)
    if not Core.IsValidObj(fillBorder) then return end
    local col = GetPaletteEntry(paletteIdx)
    pcall(function()
        fillBorder:SetBrushColor(MakeLinearColor(col, 1.0))
    end)
end

--------------------------------------------------------------------------------
-- Palette Picker Popup (Native WBP_WindowBase_C)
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

local function OpenPalettePopup(title, currentIdx, onPicked)
    ClosePalettePopup()
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    local win = Core.CreateUserWidget(PATHS.WindowBaseClass, pc, pc)
    if not Core.IsValidObj(win) then return end
    ActivePaletteWin = win

    pcall(function()
        win:SetWindowName(Core.MakeText(title or "Marker Color"))
        win:AddToViewport(80)
        win:SetAnchorsInViewport({ Minimum = { X = 0.40, Y = 0.34 }, Maximum = { X = 0.60, Y = 0.62 } })
        if Core.IsValidObj(win.WBP_WindowHeader) and Core.IsValidObj(win.WBP_WindowHeader.CloseButton) then
            Core.RegisterWBPButtonClick(win.WBP_WindowHeader.CloseButton, function()
                ExecuteInGameThreadWithDelay(10, ClosePalettePopup)
            end)
        end
    end)

    local outer = Core.GetWidgetOuter(win)
    local rootV = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
    if Core.IsValidObj(rootV) then
        AttachToWindowBase(win, rootV)
        local colsPerRow = 4
        for rowStart = 1, #PALETTE_COLORS, colsPerRow do
            local hRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
            if Core.IsValidObj(hRow) then
                for c = 0, colsPerRow - 1 do
                    local pIdx = rowStart + c
                    if pIdx <= #PALETTE_COLORS then
                        local swatchBox, swatchBtn = CreateColorSwatchButton(win, pc, outer, pIdx, 36.0, function()
                            ClosePalettePopup()
                            if type(onPicked) == "function" then onPicked(pIdx) end
                        end)
                        if Core.IsValidObj(swatchBox) then
                            ActivePaletteButtons[#ActivePaletteButtons + 1] = swatchBtn
                            local slot = hRow:AddChildToHorizontalBox(swatchBox)
                            if Core.IsValidObj(slot) then
                                pcall(function() slot:SetPadding({ Left = 4.0, Top = 4.0, Right = 4.0, Bottom = 4.0 }) end)
                            end
                        end
                    end
                end
                rootV:AddChildToVerticalBox(hRow)
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Custom Waypoint Create / Edit Modal (Keybind: default J)
--------------------------------------------------------------------------------

local ActiveWpWin = nil
local ActiveWpButtons = {}
local ActiveWpInput = nil

local function CloseWaypointDialog()
    local wasOpen = Core.IsValidObj(ActiveWpWin)
    for _, b in ipairs(ActiveWpButtons) do
        Core.UnregisterWBPButtonClick(b)
    end
    ActiveWpButtons = {}
    ActiveWpInput = nil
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

local RefreshCustomWaypointsInMapUI = nil
local EnsureHudOverlay = nil

local function OpenWaypointDialog(existingWp)
    ClosePalettePopup()
    if Core.IsValidObj(ActiveWpWin) then
        CloseWaypointDialog()
        if not existingWp then return end
    end

    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    -- Capture player's exact current world position for new waypoints
    local wx, wy, wz = 0.0, 0.0, 0.0
    if existingWp then
        wx, wy, wz = existingWp.x, existingWp.y, existingWp.z
    elseif Core.IsValidObj(pc.Pawn) then
        local okL, loc = pcall(function() return pc.Pawn:K2_GetActorLocation() end)
        if okL and loc then
            wx, wy, wz = tonumber(loc.X) or 0.0, tonumber(loc.Y) or 0.0, tonumber(loc.Z) or 0.0
        end
    end

    local selectedColorIdx = existingWp and (existingWp.colorIdx or 1) or 2 -- Default Gold for custom waypoints
    local win = Core.CreateUserWidget(PATHS.WindowBaseClass, pc, pc)
    if not Core.IsValidObj(win) then return end
    ActiveWpWin = win

    pcall(function()
        win:SetWindowName(Core.MakeText(existingWp and "Edit Waypoint" or "Create Waypoint"))
        win:AddToViewport(70)
        win:SetAnchorsInViewport({ Minimum = { X = 0.36, Y = 0.30 }, Maximum = { X = 0.64, Y = 0.68 } })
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

    -- 1. Name label + text input
    local nameLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
    if Core.IsValidObj(nameLbl) then
        pcall(function()
            nameLbl:SetSize(13)
            nameLbl:SetText(Core.MakeText("Waypoint Name"))
        end)
        rootV:AddChildToVerticalBox(nameLbl)
    end

    local nameInput = Core.CreateUserWidget(PATHS.WBPTextInputClass, win, pc)
    if Core.IsValidObj(nameInput) then
        ActiveWpInput = nameInput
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

    -- 2. Palette color preview + swatch grid
    local colorHeaderRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    local previewFill = nil
    if Core.IsValidObj(colorHeaderRow) then
        local colLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
        if Core.IsValidObj(colLbl) then
            pcall(function()
                colLbl:SetSize(13)
                colLbl:SetText(Core.MakeText("Marker Color:"))
            end)
            local lSlot = colorHeaderRow:AddChildToHorizontalBox(colLbl)
            if Core.IsValidObj(lSlot) then
                pcall(function() lSlot:SetPadding({ Left = 0.0, Top = 2.0, Right = 8.0, Bottom = 2.0 }) end)
            end
        end
        local prevBox, _, pFill = CreateColorSwatchButton(win, pc, outer, selectedColorIdx, 22.0, nil)
        previewFill = pFill
        if Core.IsValidObj(prevBox) then
            colorHeaderRow:AddChildToHorizontalBox(prevBox)
        end
        rootV:AddChildToVerticalBox(colorHeaderRow)
    end

    local colsPerRow = 8
    for rowStart = 1, #PALETTE_COLORS, colsPerRow do
        local hRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
        if Core.IsValidObj(hRow) then
            for c = 0, colsPerRow - 1 do
                local pIdx = rowStart + c
                if pIdx <= #PALETTE_COLORS then
                    local swBox, swBtn = CreateColorSwatchButton(win, pc, outer, pIdx, 26.0, function()
                        selectedColorIdx = pIdx
                        UpdateSwatchButtonColor(previewFill, pIdx)
                    end)
                    if Core.IsValidObj(swBox) then
                        ActiveWpButtons[#ActiveWpButtons + 1] = swBtn
                        local sSlot = hRow:AddChildToHorizontalBox(swBox)
                        if Core.IsValidObj(sSlot) then
                            pcall(function() sSlot:SetPadding({ Left = 3.0, Top = 3.0, Right = 3.0, Bottom = 3.0 }) end)
                        end
                    end
                end
            end
            rootV:AddChildToVerticalBox(hRow)
        end
    end

    -- 3. Coordinates info
    local locLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
    if Core.IsValidObj(locLbl) then
        pcall(function()
            locLbl:SetSize(11)
            locLbl:SetText(Core.MakeText(string.format("Location: %.0f, %.0f, %.0f", wx / 100.0, wy / 100.0, wz / 100.0)))
        end)
        local lSlot = rootV:AddChildToVerticalBox(locLbl)
        if Core.IsValidObj(lSlot) then
            pcall(function() lSlot:SetPadding({ Left = 0.0, Top = 8.0, Right = 0.0, Bottom = 10.0 }) end)
        end
    end

    -- 4. Action buttons: Save, Delete (Trash) if editing, Cancel
    local btnRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    if Core.IsValidObj(btnRow) then
        local saveBox, saveBtn = CreateOverlayButton(win, pc, outer, "Save", { R = 0.14, G = 0.45, B = 0.22, A = 0.95 }, 92.0, 30.0, function()
            local wpName = ""
            pcall(function()
                if Core.IsValidObj(nameInput) and Core.IsValidObj(nameInput.EditableTextBox_80) then
                    wpName = SafeStr(nameInput.EditableTextBox_80:GetText())
                end
            end)
            wpName = NormalizeMarkerKey(wpName)
            if wpName == "" then wpName = "Waypoint " .. tostring(State.nextWpId) end

            if existingWp then
                existingWp.name = wpName
                existingWp.colorIdx = selectedColorIdx
            else
                local newWp = {
                    id       = State.nextWpId,
                    name     = wpName,
                    x        = wx,
                    y        = wy,
                    z        = wz,
                    colorIdx = selectedColorIdx,
                    enabled  = true,
                }
                State.nextWpId = State.nextWpId + 1
                State.waypoints[#State.waypoints + 1] = newWp
            end
            SaveStateToDisk()
            CloseWaypointDialog()
            if RefreshCustomWaypointsInMapUI then pcall(RefreshCustomWaypointsInMapUI) end
            if EnsureHudOverlay then pcall(EnsureHudOverlay) end
        end)
        if Core.IsValidObj(saveBox) then
            ActiveWpButtons[#ActiveWpButtons + 1] = saveBtn
            local sSlot = btnRow:AddChildToHorizontalBox(saveBox)
            if Core.IsValidObj(sSlot) then pcall(function() sSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 8.0, Bottom = 0.0 }) end) end
        end

        if existingWp then
            local delBox, delBtn = CreateOverlayButton(win, pc, outer, "Delete", UI_COLORS.DangerRed, 92.0, 30.0, function()
                for i = #State.waypoints, 1, -1 do
                    if State.waypoints[i].id == existingWp.id then
                        table.remove(State.waypoints, i)
                        break
                    end
                end
                SaveStateToDisk()
                CloseWaypointDialog()
                if RefreshCustomWaypointsInMapUI then pcall(RefreshCustomWaypointsInMapUI) end
            end)
            if Core.IsValidObj(delBox) then
                ActiveWpButtons[#ActiveWpButtons + 1] = delBtn
                local dSlot = btnRow:AddChildToHorizontalBox(delBox)
                if Core.IsValidObj(dSlot) then pcall(function() dSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 8.0, Bottom = 0.0 }) end) end
            end
        end

        local cancelBox, cancelBtn = CreateOverlayButton(win, pc, outer, "Cancel", { R = 0.18, G = 0.20, B = 0.24, A = 0.95 }, 92.0, 30.0, function()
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
-- HUD Overlay for Custom Waypoints & Live Player Markers
--------------------------------------------------------------------------------

local HudOverlayRoot = nil
local HudOverlayCanvas = nil
local HudMarkerPool = {} -- key -> { Root, Slot, ArrowBorder, NameTxt, DistTxt }
local HudOverlayPollActive = false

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
    if Core.IsValidObj(HudOverlayRoot) then
        pcall(function() HudOverlayRoot:RemoveFromParent() end)
    end
    HudOverlayRoot = nil
    HudOverlayCanvas = nil
    HudOverlayPollActive = false
end

local function GetOrCreateHudMarkerWidget(key, pc)
    local entry = HudMarkerPool[key]
    if entry and Core.IsValidObj(entry.Root) then
        return entry
    end
    if not Core.IsValidObj(HudOverlayCanvas) then return nil end

    local outer = Core.GetWidgetOuter(HudOverlayRoot)
    local vBox = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
    local arrowSize = Core.CreateRawWidget(PATHS.SizeBoxClass, outer)
    local arrowBorder = Core.CreateRawWidget(PATHS.BorderClass, outer)
    local labelTxt = Core.CreateUserWidget(PATHS.WBPTextClass, HudOverlayRoot, pc)
    if not (Core.IsValidObj(vBox) and Core.IsValidObj(arrowSize) and Core.IsValidObj(arrowBorder) and Core.IsValidObj(labelTxt)) then
        return nil
    end

    pcall(function()
        vBox:SetVisibility(3) -- HitTestInvisible
        arrowSize:SetWidthOverride(14.0)
        arrowSize:SetHeightOverride(14.0)
        arrowBorder:SetRenderTransformAngle(45.0)
        arrowSize:AddChild(arrowBorder)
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

    entry = {
        Root        = vBox,
        Slot        = cSlot,
        ArrowBorder = arrowBorder,
        LabelTxt    = labelTxt,
        LastText    = nil,
        LastColor   = nil,
    }
    HudMarkerPool[key] = entry
    return entry
end

local function UpdateCustomAndPlayerHudMarkers()
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) or not Core.IsValidObj(pc.Pawn) or not Core.IsValidObj(HudOverlayCanvas) then
        return false
    end

    -- Hide custom markers cleanly if a fullscreen map/window is open
    local widgetSub = Core.GetWorldSubsystem(pc, Core.PATHS.WidgetSubsystemClass)
    local hideAll = false
    if Core.IsValidObj(widgetSub) and Core.IsValidObj(widgetSub.CurrentWindow) then
        hideAll = true
    end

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

    -- Collect active targets: enabled custom waypoints + enabled live players
    local targets = {}
    if not hideAll then
        for _, wp in ipairs(State.waypoints) do
            if wp.enabled ~= false then
                targets[#targets + 1] = {
                    key      = "wp:" .. tostring(wp.id),
                    name     = wp.name,
                    x        = wp.x,
                    y        = wp.y,
                    z        = wp.z,
                    colorIdx = wp.colorIdx or 1,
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
                            key      = "pl:" .. pl.name,
                            name     = pl.name,
                            x        = pl.x,
                            y        = pl.y,
                            z        = pl.z,
                            colorIdx = State.colors["player:" .. pl.name] or 10, -- Default Green for players
                        }
                    end
                end
            end
        end
    end

    local activeKeys = {}
    local margin = 48.0
    local cx, cy = vpW * 0.5, vpH * 0.5

    for _, t in ipairs(targets) do
        activeKeys[t.key] = true
        local entry = GetOrCreateHudMarkerWidget(t.key, pc)
        if entry then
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
            local angleDeg = 45.0
            if onScreen and sx and sy then
                drawX, drawY = sx, sy
            else
                -- Clamp off-screen or behind-camera target to viewport edge
                local vx = (sx and (sx - cx)) or dx
                local vy = (sy and (sy - cy)) or dy
                if not sx then
                    -- Behind camera: flip screen-edge vector
                    vx, vy = -vx, -vy
                end
                local len = math.sqrt(vx * vx + vy * vy)
                if len < 0.001 then vx, vy, len = 0.0, -1.0, 1.0 end
                local nx, ny = vx / len, vy / len
                local maxX = cx - margin
                local maxY = cy - margin
                local scale = math.min(
                    (math.abs(nx) > 0.0001) and (maxX / math.abs(nx)) or 1e9,
                    (math.abs(ny) > 0.0001) and (maxY / math.abs(ny)) or 1e9
                )
                drawX = cx + nx * scale
                drawY = cy + ny * scale
                angleDeg = math.deg(math.atan(ny, nx)) + 90.0
            end

            local col = GetPaletteEntry(t.colorIdx)
            local labelStr = string.format("%s\n%s", FormatDistanceMeters(distCm), t.name)
            pcall(function()
                entry.Root:SetVisibility(3) -- HitTestInvisible
                if Core.IsValidObj(entry.Slot) then
                    entry.Slot:SetPosition({ X = drawX, Y = drawY })
                end
                if Core.IsValidObj(entry.ArrowBorder) then
                    entry.ArrowBorder:SetRenderTransformAngle(angleDeg)
                    if entry.LastColor ~= t.colorIdx then
                        entry.LastColor = t.colorIdx
                        entry.ArrowBorder:SetBrushColor(MakeLinearColor(col, 1.0))
                    end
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
            pcall(function() entry.Root:SetVisibility(1) end) -- Collapsed
        end
    end

    return AnyCustomOrPlayerMarkerEnabled()
end

EnsureHudOverlay = function()
    if not AnyCustomOrPlayerMarkerEnabled() then return end
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    if not Core.IsValidObj(HudOverlayRoot) then
        local root = Core.CreateUserWidget("/Script/UMG.UserWidget", pc, pc)
        if not Core.IsValidObj(root) then
            -- Fallback: attach directly to WBP_CharacterHUD_C if bare UserWidget cannot construct
            local okH, hud = pcall(FindFirstOf, "WBP_CharacterHUD_C")
            if okH and Core.IsValidObj(hud) then
                local outer = Core.GetWidgetOuter(hud)
                local canvas = Core.CreateRawWidget(PATHS.CanvasPanelClass, outer)
                if Core.IsValidObj(canvas) then
                    pcall(function()
                        local rw = hud.GetRootWidget and hud:GetRootWidget() or nil
                        if Core.IsValidObj(rw) and rw.AddChildToCanvas then
                            local s = rw:AddChildToCanvas(canvas)
                            if Core.IsValidObj(s) then
                                s:SetAnchors({ Minimum = { X = 0.0, Y = 0.0 }, Maximum = { X = 1.0, Y = 1.0 } })
                                s:SetOffsets({ Left = 0, Top = 0, Right = 0, Bottom = 0 })
                            end
                            HudOverlayRoot = hud
                            HudOverlayCanvas = canvas
                        end
                    end)
                end
            end
        else
            local outer = Core.GetWidgetOuter(root)
            local canvas = Core.CreateRawWidget(PATHS.CanvasPanelClass, outer)
            if Core.IsValidObj(canvas) then
                pcall(function()
                    root:AddToViewport(15)
                    root:SetVisibility(3) -- HitTestInvisible
                    HudOverlayRoot = root
                    HudOverlayCanvas = canvas
                end)
            end
        end
    end

    if HudOverlayPollActive or not Core.IsValidObj(HudOverlayCanvas) then return end
    HudOverlayPollActive = true
    local function TickOverlay()
        local keep = false
        local ok, res = pcall(UpdateCustomAndPlayerHudMarkers)
        keep = ok and (res == true)
        if keep and Core.IsValidObj(HudOverlayCanvas) then
            ExecuteInGameThreadWithDelay(33, TickOverlay) -- ~30 Hz only when markers are active
        else
            HudOverlayPollActive = false
        end
    end
    ExecuteInGameThreadWithDelay(33, TickOverlay)
end

--------------------------------------------------------------------------------
-- World Map "Map Markers" Panel Discovery & Built-in HUD Marker Styling
--------------------------------------------------------------------------------

local MapDiagLogged = false
local EnhancedMapRows = {} -- rowAddr -> { SwatchBtn, MarkerKey }
local InjectedMapSections = {} -- panelAddr -> { CustomBox, PlayerBox, Buttons = {} }

local function WalkWidgetSubtree(rootWidget, maxDepth, maxNodes, visitor)
    if not Core.IsValidObj(rootWidget) then return end
    local visited = {}
    local queue = { { w = rootWidget, d = 0 } }
    local head = 1
    local limitD = maxDepth or 10
    local limitN = maxNodes or 400
    while head <= #queue and head <= limitN do
        local item = queue[head]
        head = head + 1
        local w = item.w
        local d = item.d
        if Core.IsValidObj(w) then
            local addr = w:GetAddress()
            if not visited[addr] then
                visited[addr] = true
                if visitor(w, d) == false then return end
                if d < limitD then
                    if w.GetRootWidget then
                        local okR, rw = pcall(function() return w:GetRootWidget() end)
                        if okR and Core.IsValidObj(rw) then
                            queue[#queue + 1] = { w = rw, d = d + 1 }
                        end
                    end
                    if w.GetChildrenCount and w.GetChildAt then
                        local okN, n = pcall(function() return tonumber(w:GetChildrenCount()) or 0 end)
                        if okN and n > 0 then
                            local cap = math.min(n, 64)
                            for i = 0, cap - 1 do
                                local okC, child = pcall(function() return w:GetChildAt(i) end)
                                if okC and Core.IsValidObj(child) then
                                    queue[#queue + 1] = { w = child, d = d + 1 }
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function ExtractFirstTextInWidget(w)
    local found = nil
    WalkWidgetSubtree(w, 5, 30, function(node)
        if node.GetText then
            local okT, t = pcall(function() return SafeStr(node:GetText()) end)
            if okT and t ~= "" then
                found = t
                return false
            end
        end
    end)
    return found
end

local function EnhanceWorldMapMarkersPanel(mapWin)
    if not Core.IsValidObj(mapWin) then return end
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    local markerRows = {}
    local listScrollParent = nil
    local diagClasses = {}

    WalkWidgetSubtree(mapWin, 12, 500, function(node)
        local okC, clsName = pcall(function() return node:GetClass():GetFName():ToString() end)
        if not okC or type(clsName) ~= "string" then return end
        local low = clsName:lower()

        if not MapDiagLogged and (low:find("marker", 1, true) or low:find("map", 1, true) or low:find("check", 1, true) or low:find("scroll", 1, true)) then
            diagClasses[clsName] = true
        end

        -- Identify a marker row containing a CheckBox (or WBP_CheckBox) + label inside a HorizontalBox
        if low:find("checkbox", 1, true) then
            local parent = nil
            pcall(function() parent = node:GetParent() end)
            if Core.IsValidObj(parent) then
                local pCls = ""
                pcall(function() pCls = parent:GetClass():GetFName():ToString() end)
                if pCls == "HorizontalBox" then
                    local label = ExtractFirstTextInWidget(parent)
                    if label and label ~= "" then
                        markerRows[#markerRows + 1] = { row = parent, label = NormalizeMarkerKey(label) }
                        if not Core.IsValidObj(listScrollParent) then
                            -- Walk up to the VerticalBox / ScrollBox holding all marker sections
                            local cur = parent
                            for _ = 1, 5 do
                                local okP, p = pcall(function() return cur:GetParent() end)
                                if not okP or not Core.IsValidObj(p) then break end
                                local cn = ""
                                pcall(function() cn = p:GetClass():GetFName():ToString() end)
                                if cn == "ScrollBox" then
                                    listScrollParent = p
                                    break
                                end
                                cur = p
                            end
                        end
                    end
                end
            end
        end
    end)

    if not MapDiagLogged then
        MapDiagLogged = true
        local names = {}
        for k in pairs(diagClasses) do names[#names + 1] = k end
        table.sort(names)
        Core.Log(string.format("[BetterMapMarkers] MapWindow=%s markerRows=%d classes=[%s]",
            SafeStr(mapWin:GetClass():GetFName()), #markerRows, table.concat(names, ", ")))
    end

    -- (a) Inject palette color swatch button to the right of every built-in marker checkbox
    local outer = Core.GetWidgetOuter(mapWin)
    for _, item in ipairs(markerRows) do
        local rAddr = item.row:GetAddress()
        if not (EnhancedMapRows[rAddr] and Core.IsValidObj(EnhancedMapRows[rAddr].Btn)) then
            local mKey = item.label
            local _, curIdx = GetMarkerColor(mKey)
            local swBox, swBtn = CreateColorSwatchButton(mapWin, pc, outer, curIdx, 22.0, function()
                OpenPalettePopup("Color: " .. mKey, State.colors[mKey] or 1, function(pickedIdx)
                    SetMarkerColor(mKey, pickedIdx)
                    if EnhancedMapRows[rAddr] then
                        UpdateSwatchButtonColor(EnhancedMapRows[rAddr].Btn, pickedIdx)
                    end
                end)
            end)
            if Core.IsValidObj(swBox) then
                local slot = item.row:AddChildToHorizontalBox(swBox)
                if Core.IsValidObj(slot) then
                    pcall(function()
                        slot:SetPadding({ Left = 6.0, Top = 2.0, Right = 4.0, Bottom = 2.0 })
                        slot:SetVerticalAlignment(2)
                    end)
                end
                EnhancedMapRows[rAddr] = { Btn = swBtn, Key = mKey }
            end
        end
    end

    -- (c) & (d) Inject Players & Custom Waypoints sections at the bottom of the Map Markers ScrollBox
    if Core.IsValidObj(listScrollParent) then
        local sAddr = listScrollParent:GetAddress()
        local sec = InjectedMapSections[sAddr]
        if not (sec and Core.IsValidObj(sec.Root)) then
            local secRoot = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
            if Core.IsValidObj(secRoot) then
                listScrollParent:AddChild(secRoot)
                sec = { Root = secRoot, MapWin = mapWin, Buttons = {} }
                InjectedMapSections[sAddr] = sec
            end
        end
        if sec and Core.IsValidObj(sec.Root) then
            for _, b in ipairs(sec.Buttons) do Core.UnregisterWBPButtonClick(b) end
            sec.Buttons = {}
            pcall(function() if sec.Root.ClearChildren then sec.Root:ClearChildren() end end)

            local function AddSectionHeader(title)
                local hdrBorder = Core.CreateRawWidget(PATHS.BorderClass, outer)
                local hdrTxt = Core.CreateUserWidget(PATHS.WBPTextClass, mapWin, pc)
                if Core.IsValidObj(hdrBorder) and Core.IsValidObj(hdrTxt) then
                    pcall(function()
                        hdrBorder:SetBrushColor(UI_COLORS.HeaderOrange)
                        hdrTxt:SetSize(14)
                        hdrTxt:SetText(Core.MakeText("▼ " .. title))
                        hdrBorder:AddChild(hdrTxt)
                    end)
                    local s = sec.Root:AddChildToVerticalBox(hdrBorder)
                    if Core.IsValidObj(s) then pcall(function() s:SetPadding({ Left = 0.0, Top = 6.0, Right = 0.0, Bottom = 4.0 }) end) end
                end
            end

            -- Players section (multiplayer teammates)
            local players = StationData.GetAllPlayers and StationData.GetAllPlayers(pc) or {}
            local remotePlayers = {}
            for _, pl in ipairs(players) do
                if pl and not pl.isLocal and pl.name and pl.name ~= "" then
                    remotePlayers[#remotePlayers + 1] = pl
                end
            end
            if #remotePlayers > 0 then
                AddSectionHeader("Players")
                for _, pl in ipairs(remotePlayers) do
                    local row = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
                    if Core.IsValidObj(row) then
                        local nameTxt = Core.CreateUserWidget(PATHS.WBPTextClass, mapWin, pc)
                        if Core.IsValidObj(nameTxt) then
                            pcall(function()
                                nameTxt:SetSize(12)
                                nameTxt:SetText(Core.MakeText(pl.name))
                            end)
                            local ns = row:AddChildToHorizontalBox(nameTxt)
                            if Core.IsValidObj(ns) then pcall(function() ns:SetSize({ Value = 1.0, SizeRule = 1 }) end) end
                        end
                        -- Toggle button acting as checkbox
                        local isOn = (State.playerEnabled[pl.name] == true)
                        local chkBtn = Core.CreateUserWidget(PATHS.WBPButtonClass, mapWin, pc)
                        if Core.IsValidObj(chkBtn) then
                            sec.Buttons[#sec.Buttons + 1] = chkBtn
                            pcall(function()
                                if Core.IsValidObj(chkBtn.WBP_Text) then chkBtn.WBP_Text:SetText(Core.MakeText(isOn and "✓" or " ")) end
                            end)
                            Core.RegisterWBPButtonClick(chkBtn, function()
                                ExecuteInGameThreadWithDelay(10, function()
                                    State.playerEnabled[pl.name] = not (State.playerEnabled[pl.name] == true)
                                    SaveStateToDisk()
                                    if Core.IsValidObj(chkBtn.WBP_Text) then
                                        chkBtn.WBP_Text:SetText(Core.MakeText(State.playerEnabled[pl.name] and "✓" or " "))
                                    end
                                    EnsureHudOverlay()
                                end)
                            end)
                            local cs = row:AddChildToHorizontalBox(chkBtn)
                            if Core.IsValidObj(cs) then pcall(function() cs:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }) end) end
                        end
                        local pKey = "player:" .. pl.name
                        local _, pColIdx = GetMarkerColor(pKey)
                        local swBox, swBtn = CreateColorSwatchButton(mapWin, pc, outer, pColIdx, 22.0, function()
                            OpenPalettePopup("Color: " .. pl.name, State.colors[pKey] or 10, function(pickedIdx)
                                SetMarkerColor(pKey, pickedIdx)
                                UpdateSwatchButtonColor(swBtn, pickedIdx)
                            end)
                        end)
                        if Core.IsValidObj(swBox) then
                            sec.Buttons[#sec.Buttons + 1] = swBtn
                            row:AddChildToHorizontalBox(swBox)
                        end
                        sec.Root:AddChildToVerticalBox(row)
                    end
                end
            end

            -- Custom Waypoints section
            AddSectionHeader("Custom Waypoints")
            for _, wp in ipairs(State.waypoints) do
                local row = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
                if Core.IsValidObj(row) then
                    -- Clickable name to edit waypoint
                    local editBtn = Core.CreateUserWidget(PATHS.WBPButtonClass, mapWin, pc)
                    if Core.IsValidObj(editBtn) then
                        sec.Buttons[#sec.Buttons + 1] = editBtn
                        pcall(function()
                            if Core.IsValidObj(editBtn.WBP_Text) then editBtn.WBP_Text:SetText(Core.MakeText(wp.name)) end
                        end)
                        Core.RegisterWBPButtonClick(editBtn, function()
                            ExecuteInGameThreadWithDelay(10, function() OpenWaypointDialog(wp) end)
                        end)
                        local es = row:AddChildToHorizontalBox(editBtn)
                        if Core.IsValidObj(es) then pcall(function() es:SetSize({ Value = 1.0, SizeRule = 1 }) end) end
                    end
                    -- Toggle checkbox button
                    local chkBtn = Core.CreateUserWidget(PATHS.WBPButtonClass, mapWin, pc)
                    if Core.IsValidObj(chkBtn) then
                        sec.Buttons[#sec.Buttons + 1] = chkBtn
                        pcall(function()
                            if Core.IsValidObj(chkBtn.WBP_Text) then chkBtn.WBP_Text:SetText(Core.MakeText(wp.enabled ~= false and "✓" or " ")) end
                        end)
                        Core.RegisterWBPButtonClick(chkBtn, function()
                            ExecuteInGameThreadWithDelay(10, function()
                                wp.enabled = not (wp.enabled ~= false)
                                SaveStateToDisk()
                                if Core.IsValidObj(chkBtn.WBP_Text) then
                                    chkBtn.WBP_Text:SetText(Core.MakeText(wp.enabled and "✓" or " "))
                                end
                                EnsureHudOverlay()
                            end)
                        end)
                        local cs = row:AddChildToHorizontalBox(chkBtn)
                        if Core.IsValidObj(cs) then pcall(function() cs:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }) end) end
                    end
                    -- Palette color swatch
                    local swBox, swBtn = CreateColorSwatchButton(mapWin, pc, outer, wp.colorIdx or 2, 22.0, function()
                        OpenPalettePopup("Color: " .. wp.name, wp.colorIdx or 2, function(pickedIdx)
                            wp.colorIdx = pickedIdx
                            SaveStateToDisk()
                            UpdateSwatchButtonColor(swBtn, pickedIdx)
                        end)
                    end)
                    if Core.IsValidObj(swBox) then
                        sec.Buttons[#sec.Buttons + 1] = swBtn
                        local sws = row:AddChildToHorizontalBox(swBox)
                        if Core.IsValidObj(sws) then pcall(function() sws:SetPadding({ Left = 2.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }) end) end
                    end
                    -- Trash / Delete button
                    local delBtn = Core.CreateUserWidget(PATHS.WBPButtonClass, mapWin, pc)
                    if Core.IsValidObj(delBtn) then
                        sec.Buttons[#sec.Buttons + 1] = delBtn
                        pcall(function()
                            if delBtn.SetBackgroundColor then delBtn:SetBackgroundColor(UI_COLORS.DangerRed) end
                            if Core.IsValidObj(delBtn.WBP_Text) then delBtn.WBP_Text:SetText(Core.MakeText("X")) end
                        end)
                        Core.RegisterWBPButtonClick(delBtn, function()
                            ExecuteInGameThreadWithDelay(10, function()
                                for i = #State.waypoints, 1, -1 do
                                    if State.waypoints[i].id == wp.id then
                                        table.remove(State.waypoints, i)
                                        break
                                    end
                                end
                                SaveStateToDisk()
                                if RefreshCustomWaypointsInMapUI then pcall(RefreshCustomWaypointsInMapUI) end
                            end)
                        end)
                        row:AddChildToHorizontalBox(delBtn)
                    end
                    sec.Root:AddChildToVerticalBox(row)
                end
            end
        end
    end
end

RefreshCustomWaypointsInMapUI = function()
    for sAddr, sec in pairs(InjectedMapSections) do
        if sec and Core.IsValidObj(sec.MapWin) then
            EnhanceWorldMapMarkersPanel(sec.MapWin)
        else
            InjectedMapSections[sAddr] = nil
        end
    end
end

-- Lightweight watcher that checks widgetSub.CurrentWindow when cursor is visible (0ms in gameplay!)
-- Plus a one-shot discovery when M is pressed to log the exact Map Markers & HUD Marker Blueprint classes.
local MapWatcherActive = false
local LastInspectedWindowAddr = nil
local LoggedWindowClasses = {}
local MapDiscoveryLogged = false

local function DumpWidgetSchema(tag, clsName)
    local ok, w = pcall(FindFirstOf, clsName)
    if not ok or not Core.IsValidObj(w) then
        Core.Log(string.format("[BetterMapMarkers] Schema[%s] %s: not found", tag, clsName))
        return
    end
    local cls = nil
    pcall(function() cls = w:GetClass() end)
    if not Core.IsValidObj(cls) then return end
    local fullPath = SafeStr(cls:GetFullName())
    local props = {}
    local funcs = {}
    pcall(function()
        if cls.ForEachProperty then
            cls:ForEachProperty(function(p)
                local pn = SafeStr(p:GetFName())
                if pn ~= "" and #props < 40 then props[#props + 1] = pn end
            end)
        end
        if cls.ForEachFunction then
            cls:ForEachFunction(function(fn)
                local fnName = SafeStr(fn:GetFName())
                if fnName ~= "" and #funcs < 35 then funcs[#funcs + 1] = fnName end
            end)
        end
    end)
    Core.Log(string.format("[BetterMapMarkers] Schema[%s] path=%s props=[%s] funcs=[%s]",
        tag, fullPath, table.concat(props, ","), table.concat(funcs, ",")))
end

local function DiscoverMapMarkersWidgetOnce()
    if MapDiscoveryLogged then return end
    MapDiscoveryLogged = true
    for _, spec in ipairs({
        { "Palettes",   "WBP_ColourPalettes_C" },
        { "MapMarkers", "WBP_MapMarkers_C" },
        { "POIList",    "WBP_MapPOIList_C" },
        { "ObjEntry",   "WBP_MapObjectEntry_C" },
        { "HUDMgr",     "WBP_HUDMarkerManager_C" },
        { "HUDMarker",  "WBP_HUDMarker_C" },
    }) do
        pcall(DumpWidgetSchema, spec[1], spec[2])
    end
end

local function StartMapWindowWatcher()
    if MapWatcherActive then return end
    MapWatcherActive = true
    local function TickMapWatch()
        local pc = Core.GetLocalPlayerController()
        if Core.IsValidObj(pc) then
            local cursorVis = false
            pcall(function() cursorVis = (pc.bShowMouseCursor == true) end)
            if cursorVis then
                local widgetSub = Core.GetWorldSubsystem(pc, Core.PATHS.WidgetSubsystemClass)
                local curWin = Core.IsValidObj(widgetSub) and widgetSub.CurrentWindow or nil
                if Core.IsValidObj(curWin) then
                    local addr = curWin:GetAddress()
                    if addr ~= LastInspectedWindowAddr then
                        LastInspectedWindowAddr = addr
                        local clsName = ""
                        pcall(function() clsName = curWin:GetClass():GetFName():ToString() end)
                        if clsName ~= "" and not LoggedWindowClasses[clsName] then
                            LoggedWindowClasses[clsName] = true
                            Core.Log("[BetterMapMarkers] CurrentWindow opened: " .. clsName)
                        end
                        local low = clsName:lower()
                        if low:find("map", 1, true) or low:find("galaxy", 1, true) or low:find("sector", 1, true) or low:find("nav", 1, true) or low:find("universe", 1, true) then
                            ExecuteInGameThreadWithDelay(150, function()
                                if Core.IsValidObj(curWin) then
                                    pcall(EnhanceWorldMapMarkersPanel, curWin)
                                end
                            end)
                        end
                    end
                else
                    LastInspectedWindowAddr = nil
                end
            else
                LastInspectedWindowAddr = nil
            end
        end
        ExecuteInGameThreadWithDelay(400, TickMapWatch)
    end
    ExecuteInGameThreadWithDelay(600, TickMapWatch)
end

--------------------------------------------------------------------------------
-- Feature Lifecycle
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
    if Key and Key.M then
        RegisterKeyBind(Key.M, function()
            ExecuteInGameThreadWithDelay(350, DiscoverMapMarkersWidgetOnce)
        end)
    end
    if Key and Key.ESCAPE then
        RegisterKeyBind(Key.ESCAPE, function()
            if Core.IsValidObj(ActivePaletteWin) then
                ExecuteInGameThread(ClosePalettePopup)
            elseif Core.IsValidObj(ActiveWpWin) then
                ExecuteInGameThread(CloseWaypointDialog)
            end
        end)
    end
    StartMapWindowWatcher()
end

function Feature.RegisterHooks()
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
    EnhancedMapRows = {}
    InjectedMapSections = {}
    LastInspectedWindowAddr = nil
end

function Feature.OnClientRestart()
    ExecuteInGameThreadWithDelay(1500, EnsureHudOverlay)
end

function Feature.PruneCaches()
    for addr, entry in pairs(EnhancedMapRows) do
        if not entry or not Core.IsValidObj(entry.Btn) then
            EnhancedMapRows[addr] = nil
        end
    end
    for addr, sec in pairs(InjectedMapSections) do
        if not sec or not Core.IsValidObj(sec.Root) then
            InjectedMapSections[addr] = nil
        end
    end
end

return Feature
