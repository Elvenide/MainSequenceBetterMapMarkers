-- Elvenide's Better Map Markers for Main Sequence
-- 1. Injects a palette color button next to each checkbox on WBP_MapObjectEntry_C rows inside WBP_MapMarkers_C,
--    opening Main Sequence's native WBP_ColourPalettes_C picker.
-- 2. Hooks WBP_HUDMarker_C to tint HUD marker arrows with the chosen color (via native Set Colour)
--    and append the marker name below the off-screen distance label.
-- 3. Enables checkboxes & palette color pickers on Player rows in WBP_MapMarkers_C with live HUD tracking.
-- 4. Configurable keybind (default U) to create/edit/delete custom waypoints at the camera's exact location,
--    listed in a Custom Waypoints section at the bottom of WBP_MapMarkers_C (100% save-safe sidecar JSON).

local Core = require("core")
local StationData = require("station_data")

local Feature = {
    Name        = "BetterMapMarkers",
    DisplayName = "Better Map Markers",
    Description = "Custom marker colors, named HUD arrows, live player markers, and custom save-safe waypoints.",
}

local DEFAULT_WAYPOINT_KEY = "U"
local WAYPOINT_MAPPING     = "BMM_CreateWaypoint"

local PATHS = {
    WindowBaseClass       = "/Game/Blueprints/Widgets/Basic/WBP_WindowBase.WBP_WindowBase_C",
    WBPTextClass          = "/Game/Blueprints/Widgets/Basic/WBP_Text.WBP_Text_C",
    WBPButtonClass        = "/Game/Blueprints/Widgets/Basic/WBP_Button.WBP_Button_C",
    WBPTextInputClass     = "/Game/Blueprints/Widgets/Basic/WBP_TextInput.WBP_TextInput_C",
    WBPDropdownClass      = "/Game/Blueprints/Widgets/Basic/WBP_Dropdown.WBP_Dropdown_C",
    ComboBoxStringClass   = "/Script/UMG.ComboBoxString",
    ColourPalettesClass   = "/Game/Blueprints/Widgets/Display/WBP_ColourPalettes.WBP_ColourPalettes_C",
    MapMarkersClass       = "/Game/Blueprints/Widgets/Display/WBP_MapMarkers.WBP_MapMarkers_C",
    MapObjectEntryClass   = "/Game/Blueprints/Widgets/HUDs/Map/WBP_MapObjectEntry.WBP_MapObjectEntry_C",
    HUDMarkerClass        = "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarker.WBP_HUDMarker_C",
    HUDMarkerManagerClass = "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarkerManager.WBP_HUDMarkerManager_C",
    MarkerDefaultPinClass = "/Game/Blueprints/Widgets/HUDs/WBP_Marker_DefaultPin.WBP_Marker_DefaultPin_C",
    PinnedHUDActorClass   = "/Game/Blueprints/Player/BP_PinnedHUDActor.BP_PinnedHUDActor_C",
    MapPawnClass          = "/Game/Blueprints/Player/Map/BP_MapPawn.BP_MapPawn_C",
    GearIconTex           = "/Game/Materials/Icons/UI/T_UI_Gear.T_UI_Gear",
    PaletteIconTex        = "/Game/Materials/Icons/UI/T_UI_ColourPallete.T_UI_ColourPallete",
    EditIconTex           = "/Game/Materials/UI_Textures/T_UI_Edit.T_UI_Edit",
    DeleteIconTex         = "/Game/Materials/Icons/UI/T_UI_Delete.T_UI_Delete",
    CheckboxEmptyTex      = "/Game/Materials/UI_Textures/T_UI_Checkbox2_Empty.T_UI_Checkbox2_Empty",
    CheckboxHoveredTex    = "/Game/Materials/UI_Textures/T_UI_Checkbox2_Hovered.T_UI_Checkbox2_Hovered",
    CheckboxSelectedTex   = "/Game/Materials/UI_Textures/T_UI_Checkbox2_Selected.T_UI_Checkbox2_Selected",
    OffscreenArrowTex     = "/Game/Materials/UI_Textures/T_UI_OffscreenHUDArrow.T_UI_OffscreenHUDArrow",
    GameplayStaticsCDO    = "/Script/Engine.Default__GameplayStatics",
    ActorClass            = "/Script/Engine.Actor",
    BorderClass           = "/Script/UMG.Border",
    CanvasPanelClass      = "/Script/UMG.CanvasPanel",
    HorizontalBoxClass    = "/Script/UMG.HorizontalBox",
    VerticalBoxClass      = "/Script/UMG.VerticalBox",
    SizeBoxClass          = "/Script/UMG.SizeBox",
    OverlayClass          = "/Script/UMG.Overlay",
    ImageClass            = "/Script/UMG.Image",
    SpacerClass           = "/Script/UMG.Spacer",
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
-- Visibility Rule Presets (Distance & Environment)
--------------------------------------------------------------------------------

local DISTANCE_OPTIONS_GLOBAL = {
    { key = "any",   label = "Any Distance", maxCm = nil },
    { key = "25m",   label = "25 m",         maxCm = 2500.0 },
    { key = "50m",   label = "50 m",         maxCm = 5000.0 },
    { key = "100m",  label = "100 m",        maxCm = 10000.0 },
    { key = "250m",  label = "250 m",        maxCm = 25000.0 },
    { key = "500m",  label = "500 m",        maxCm = 50000.0 },
    { key = "1km",   label = "1 km",         maxCm = 100000.0 },
    { key = "2.5km", label = "2.5 km",       maxCm = 250000.0 },
    { key = "5km",   label = "5 km",         maxCm = 500000.0 },
    { key = "10km",  label = "10 km",        maxCm = 1000000.0 },
    { key = "25km",  label = "25 km",        maxCm = 2500000.0 },
}

local DISTANCE_OPTIONS_MARKER = {
    { key = "inherit", label = "Inherit" },
}
for _, opt in ipairs(DISTANCE_OPTIONS_GLOBAL) do
    DISTANCE_OPTIONS_MARKER[#DISTANCE_OPTIONS_MARKER + 1] = opt
end

local DISTANCE_MAX_CM = {}
for _, opt in ipairs(DISTANCE_OPTIONS_GLOBAL) do
    if opt.maxCm then DISTANCE_MAX_CM[opt.key] = opt.maxCm end
end

local ENVIRONMENT_OPTIONS_GLOBAL = {
    { key = "everywhere",   label = "Everywhere" },
    { key = "solar_system", label = "Solar System" },
    { key = "sector",       label = "Sector" },
}

local ENVIRONMENT_OPTIONS_MARKER = {
    { key = "inherit", label = "Inherit" },
}
for _, opt in ipairs(ENVIRONMENT_OPTIONS_GLOBAL) do
    ENVIRONMENT_OPTIONS_MARKER[#ENVIRONMENT_OPTIONS_MARKER + 1] = opt
end

local ENVIRONMENT_OPTIONS_STATION_WP = {}
for _, opt in ipairs(ENVIRONMENT_OPTIONS_MARKER) do
    ENVIRONMENT_OPTIONS_STATION_WP[#ENVIRONMENT_OPTIONS_STATION_WP + 1] = opt
end
ENVIRONMENT_OPTIONS_STATION_WP[#ENVIRONMENT_OPTIONS_STATION_WP + 1] = { key = "same_station", label = "Same Station" }

local function GetOptionLabel(options, key, fallback)
    for _, opt in ipairs(options) do
        if opt.key == key then return opt.label end
    end
    return fallback or (options[1] and options[1].label) or ""
end

local function IsValidOptionKey(options, key)
    if type(key) ~= "string" then return false end
    for _, opt in ipairs(options) do
        if opt.key == key then return true end
    end
    return false
end

--------------------------------------------------------------------------------
-- Per-Save Sidecar Persistence (100% Save-Safe, stores exact RGB colors & rules)
--------------------------------------------------------------------------------

local State = {
    saveKey            = "default",
    defaultDistance    = "any",        -- global default distance key
    defaultEnvironment = "everywhere", -- global default environment key
    colors             = {},           -- markerKey -> { R, G, B }
    markerRules        = {},           -- markerKey -> { distance = "inherit"|..., environment = "inherit"|..., shipOnly = bool }
    playerEnabled      = {},           -- playerName -> bool
    waypoints          = {},           -- array of { id, name, x, y, z, color = {R,G,B}, enabled, distance, environment, shipOnly, stationKey }
    nextWpId           = 1,
    wpVersion          = 1,            -- incremented ONLY when waypoints change (avoids rebuilding CustomBox on native checkbox RefreshList!)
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
    State.wpVersion = (State.wpVersion or 1) + 1
    local path = GetSidecarPath(State.saveKey)
    local f = io.open(path, "w")
    if not f then
        Core.Log("[BetterMapMarkers] Warning: could not write " .. path)
        return
    end

    local lines = { "{" }
    lines[#lines + 1] = string.format('  "nextWpId": %d,', tonumber(State.nextWpId) or 1)
    lines[#lines + 1] = string.format('  "defaultDistance": "%s",', EscapeJson(State.defaultDistance or "any"))
    lines[#lines + 1] = string.format('  "defaultEnvironment": "%s",', EscapeJson(State.defaultEnvironment or "everywhere"))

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

    lines[#lines + 1] = '  "markerRules": {'
    local rKeys = {}
    for k, r in pairs(State.markerRules) do
        if r and ((r.distance and r.distance ~= "inherit") or (r.environment and r.environment ~= "inherit") or (r.shipOnly == true)) then
            rKeys[#rKeys + 1] = k
        end
    end
    table.sort(rKeys)
    for i, k in ipairs(rKeys) do
        local r = State.markerRules[k]
        local comma = (i < #rKeys) and "," or ""
        local shipPart = (r.shipOnly == true) and ', "s": true' or ""
        lines[#lines + 1] = string.format('    "%s": {"d": "%s", "e": "%s"%s}%s',
            EscapeJson(k), EscapeJson(r.distance or "inherit"), EscapeJson(r.environment or "inherit"), shipPart, comma)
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
        local shipPart = (wp.shipOnly == true) and ', "s": true' or ""
        local skPart = (type(wp.stationKey) == "string" and wp.stationKey ~= "")
            and string.format(', "sk": "%s"', EscapeJson(wp.stationKey)) or ""
        lines[#lines + 1] = string.format(
            '    {"id": %d, "name": "%s", "x": %.2f, "y": %.2f, "z": %.2f, "r": %.4f, "g": %.4f, "b": %.4f, "enabled": %s, "d": "%s", "e": "%s"%s%s}%s',
            tonumber(wp.id) or i, EscapeJson(wp.name),
            tonumber(wp.x) or 0.0, tonumber(wp.y) or 0.0, tonumber(wp.z) or 0.0,
            tonumber(c.R) or 0.96, tonumber(c.G) or 0.72, tonumber(c.B) or 0.14,
            (wp.enabled ~= false) and "true" or "false",
            EscapeJson(wp.distance or "inherit"),
            EscapeJson(wp.environment or "inherit"),
            shipPart, skPart,
            comma
        )
    end
    lines[#lines + 1] = '  ]'
    lines[#lines + 1] = "}"
    f:write(table.concat(lines, "\n") .. "\n")
    f:close()
end

local function LoadStateFromDisk(saveKey)
    State.saveKey = SanitizeSaveKey(saveKey)
    State.defaultDistance = "any"
    State.defaultEnvironment = "everywhere"
    State.colors = {}
    State.markerRules = {}
    State.playerEnabled = {}
    State.waypoints = {}
    State.nextWpId = 1

    local f = io.open(GetSidecarPath(State.saveKey), "r")
    if not f then return end
    local raw = f:read("*a") or ""
    f:close()

    local nid = raw:match('"nextWpId"%s*:%s*(%d+)')
    if nid then State.nextWpId = math.max(1, tonumber(nid) or 1) end

    local defD = raw:match('"defaultDistance"%s*:%s*"([^"]+)"')
    if IsValidOptionKey(DISTANCE_OPTIONS_GLOBAL, defD) then State.defaultDistance = defD end

    local defE = raw:match('"defaultEnvironment"%s*:%s*"([^"]+)"')
    if IsValidOptionKey(ENVIRONMENT_OPTIONS_GLOBAL, defE) then State.defaultEnvironment = defE end

    local colorsBlock = raw:match('"colors"%s*:%s*(%b{})')
    if colorsBlock then
        for k, r, g, b in colorsBlock:gmatch('"([^"]+)"%s*:%s*%[%s*([%-%.%d]+)%s*,%s*([%-%.%d]+)%s*,%s*([%-%.%d]+)%s*%]') do
            State.colors[k] = { R = tonumber(r) or 0.42, G = tonumber(g) or 0.80, B = tonumber(b) or 1.0 }
        end
    end

    local rulesBlock = raw:match('"markerRules"%s*:%s*(%b{})')
    if rulesBlock then
        for k, objStr in rulesBlock:gmatch('"([^"]+)"%s*:%s*(%b{})') do
            local d = objStr:match('"d"%s*:%s*"([^"]+)"') or "inherit"
            local e = objStr:match('"e"%s*:%s*"([^"]+)"') or "inherit"
            local sVal = (objStr:match('"s"%s*:%s*(%a+)') == "true")
            if not IsValidOptionKey(DISTANCE_OPTIONS_MARKER, d) then d = "inherit" end
            if not IsValidOptionKey(ENVIRONMENT_OPTIONS_MARKER, e) then e = "inherit" end
            if d ~= "inherit" or e ~= "inherit" or sVal then
                State.markerRules[k] = { distance = d, environment = e, shipOnly = sVal }
            end
        end
    end

    local playersBlock = raw:match('"playerEnabled"%s*:%s*(%b{})')
    if playersBlock then
        for k, v in playersBlock:gmatch('"([^"]+)"%s*:%s*(%a+)') do
            if v == "true" or v == "false" then
                State.playerEnabled[k] = (v == "true")
            end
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
            local enStr = objStr:match('"enabled"%s*:%s*(%a+)')
            local d = objStr:match('"d"%s*:%s*"([^"]+)"') or "inherit"
            local e = objStr:match('"e"%s*:%s*"([^"]+)"') or "inherit"
            local sVal = (objStr:match('"s"%s*:%s*(%a+)') == "true")
            local sk = objStr:match('"sk"%s*:%s*"([^"]*)"')
            if sk == "" then sk = nil end
            if not IsValidOptionKey(DISTANCE_OPTIONS_MARKER, d) then d = "inherit" end
            local envPool = sk and ENVIRONMENT_OPTIONS_STATION_WP or ENVIRONMENT_OPTIONS_MARKER
            if not IsValidOptionKey(envPool, e) then e = "inherit" end
            if id and name and x and y and z then
                State.waypoints[#State.waypoints + 1] = {
                    id          = id,
                    name        = name:gsub('\\"', '"'):gsub("\\\\", "\\"),
                    x           = x,
                    y           = y,
                    z           = z,
                    color       = { R = r, G = g, B = b },
                    enabled     = (enStr ~= "false"),
                    distance    = d,
                    environment = e,
                    shipOnly    = sVal,
                    stationKey  = sk,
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

local function GetMarkerRuleOverride(key)
    local r = key and State.markerRules[key] or nil
    return (r and r.distance) or "inherit", (r and r.environment) or "inherit", (r and r.shipOnly == true) or false
end

local function SetMarkerRuleOverride(key, distKey, envKey, shipOnly)
    if not key or key == "" then return end
    local d = IsValidOptionKey(DISTANCE_OPTIONS_MARKER, distKey) and distKey or "inherit"
    local e = IsValidOptionKey(ENVIRONMENT_OPTIONS_MARKER, envKey) and envKey or "inherit"
    local s = (shipOnly == true)
    if d == "inherit" and e == "inherit" and not s then
        State.markerRules[key] = nil
    else
        State.markerRules[key] = { distance = d, environment = e, shipOnly = s }
    end
end

local function ResolveEffectiveRules(distOverride, envOverride, shipOnly)
    local d = (distOverride and distOverride ~= "inherit") and distOverride or (State.defaultDistance or "any")
    local e = (envOverride and envOverride ~= "inherit") and envOverride or (State.defaultEnvironment or "everywhere")
    return d, e, (shipOnly == true)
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

local CachedGearIconTex = nil
local CachedPaletteIconTex = nil
local CachedEditIconTex = nil
local CachedDeleteIconTex = nil
local CachedCheckboxEmptyTex = nil
local CachedCheckboxHoveredTex = nil
local CachedCheckboxSelectedTex = nil

local function LoadTextureCached(path, cur)
    if Core.IsValidObj(cur) then return cur end
    local res = nil
    pcall(function()
        res = StaticFindObject(path)
        if not Core.IsValidObj(res) and LoadAsset then
            res = LoadAsset(path)
        end
    end)
    return res
end

local function GetGearIconTexture()
    CachedGearIconTex = LoadTextureCached(PATHS.GearIconTex, CachedGearIconTex)
    return CachedGearIconTex
end

local function GetPaletteIconTexture()
    CachedPaletteIconTex = LoadTextureCached(PATHS.PaletteIconTex, CachedPaletteIconTex)
    return CachedPaletteIconTex
end

local function GetEditIconTexture()
    CachedEditIconTex = LoadTextureCached(PATHS.EditIconTex, CachedEditIconTex)
    return CachedEditIconTex
end

local function GetDeleteIconTexture()
    CachedDeleteIconTex = LoadTextureCached(PATHS.DeleteIconTex, CachedDeleteIconTex)
    return CachedDeleteIconTex
end

local function GetCheckboxTextures()
    CachedCheckboxEmptyTex    = LoadTextureCached(PATHS.CheckboxEmptyTex, CachedCheckboxEmptyTex)
    CachedCheckboxHoveredTex  = LoadTextureCached(PATHS.CheckboxHoveredTex, CachedCheckboxHoveredTex)
    CachedCheckboxSelectedTex = LoadTextureCached(PATHS.CheckboxSelectedTex, CachedCheckboxSelectedTex)
    return CachedCheckboxEmptyTex, CachedCheckboxHoveredTex, CachedCheckboxSelectedTex
end

local HOVER_ORANGE      = { R = 0.88, G = 0.45, B = 0.02, A = 1.0 }
local HOVER_HEADER_BG   = { R = 0.08, G = 0.08, B = 0.10, A = 0.38 }
local TRANSPARENT_COLOR = { R = 0.0,  G = 0.0,  B = 0.0,  A = 0.0 }
local BORDER_WHITE      = { R = 1.0,  G = 1.0,  B = 1.0,  A = 1.0 }

-- Tracked hover visual targets by WBP_Button_C address so we can tint border OR fill background on hover
local HoverBorderByButton = {} -- btnAddr -> { Btn, FrameImg, BgBorder, HoverBg, IsCheckbox, GetCheckedFn }

local function ApplyBorderHoverState(btnAddr, hovered)
    local info = HoverBorderByButton[btnAddr]
    if not info then return end
    pcall(function()
        if Core.IsValidObj(info.BgBorder) then
            info.BgBorder:SetBrushColor(hovered and (info.HoverBg or HOVER_ORANGE) or TRANSPARENT_COLOR)
        elseif Core.IsValidObj(info.FrameImg) then
            if info.IsCheckbox then
                local emptyTex, _, selTex = GetCheckboxTextures()
                local isChecked = info.GetCheckedFn and info.GetCheckedFn() or false
                local tex = (isChecked and Core.IsValidObj(selTex)) and selTex or emptyTex
                if Core.IsValidObj(tex) and info.FrameImg.SetBrushFromTexture then
                    info.FrameImg:SetBrushFromTexture(tex, false)
                end
                -- Native checkboxes only tint the border orange on hover (never partial-fill!)
                info.FrameImg:SetColorAndOpacity(hovered and HOVER_ORANGE or BORDER_WHITE)
            else
                info.FrameImg:SetColorAndOpacity(hovered and HOVER_ORANGE or BORDER_WHITE)
            end
        end
    end)
end

-- Creates a clickable button rendering one of Main Sequence's native UI icon textures.
-- styleMode:
--   nil / "bordered"     -> crisp square white border turning orange on hover (e.g. dialog trash button)
--   "bg_hover"           -> borderless icon with solid orange background highlight on hover (matches native row delete icon)
--   "header_hover"       -> borderless icon with subtle translucent dark highlight on hover (for orange header bar)
local function CreateNativeIconButton(parentWin, pc, outer, iconTex, tintColor, sizePx, onClick, styleMode)
    local box = Core.CreateRawWidget(PATHS.SizeBoxClass, outer)
    local ov = Core.CreateRawWidget(PATHS.OverlayClass, outer)
    local btn = Core.CreateUserWidget(PATHS.WBPButtonClass, parentWin, pc)
    local img = Core.CreateRawWidget(PATHS.ImageClass, outer)
    if not (Core.IsValidObj(box) and Core.IsValidObj(ov) and Core.IsValidObj(btn) and Core.IsValidObj(img)) then
        return nil, nil, nil
    end
    local sz = sizePx or 32.0
    local isBgHover = (styleMode == "bg_hover" or styleMode == "header_hover")
    local hoverBgColor = (styleMode == "header_hover") and HOVER_HEADER_BG or HOVER_ORANGE
    local iconPad = (styleMode == "header_hover") and 3.0 or 5.0
    pcall(function()
        box:SetWidthOverride(sz)
        box:SetHeightOverride(sz)
        -- Keep WBP_Button hit-testable while visually transparent so our hover highlight + icon draw cleanly
        if btn.SetRenderOpacity then btn:SetRenderOpacity(0.01) end
    end)
    local bSlot = ov:AddChildToOverlay(btn)
    if Core.IsValidObj(bSlot) then
        pcall(function() bSlot:SetHorizontalAlignment(0); bSlot:SetVerticalAlignment(0) end)
    end
    local frameImg, bgBorder = nil, nil
    if isBgHover then
        bgBorder = Core.CreateRawWidget(PATHS.BorderClass, outer)
        if Core.IsValidObj(bgBorder) then
            pcall(function()
                bgBorder:SetVisibility(3) -- HitTestInvisible
                bgBorder:SetBrushColor(TRANSPARENT_COLOR)
            end)
            local bgSlot = ov:AddChildToOverlay(bgBorder)
            if Core.IsValidObj(bgSlot) then
                pcall(function() bgSlot:SetHorizontalAlignment(0); bgSlot:SetVerticalAlignment(0) end)
            end
        end
    else
        frameImg = Core.CreateRawWidget(PATHS.ImageClass, outer)
        if Core.IsValidObj(frameImg) then
            local emptyTex = GetCheckboxTextures()
            pcall(function()
                frameImg:SetVisibility(3) -- HitTestInvisible
                if Core.IsValidObj(emptyTex) and frameImg.SetBrushFromTexture then
                    frameImg:SetBrushFromTexture(emptyTex, false)
                end
                frameImg:SetColorAndOpacity(BORDER_WHITE)
            end)
            local fSlot = ov:AddChildToOverlay(frameImg)
            if Core.IsValidObj(fSlot) then
                pcall(function() fSlot:SetHorizontalAlignment(0); fSlot:SetVerticalAlignment(0) end)
            end
        end
    end
    -- Centered native icon tinted to the marker's color
    pcall(function()
        img:SetVisibility(3) -- HitTestInvisible
        if Core.IsValidObj(iconTex) and img.SetBrushFromTexture then
            img:SetBrushFromTexture(iconTex, false)
        end
        if tintColor and img.SetColorAndOpacity then
            img:SetColorAndOpacity(MakeLinearColor(tintColor, 1.0))
        end
    end)
    local iSlot = ov:AddChildToOverlay(img)
    if Core.IsValidObj(iSlot) then
        pcall(function()
            iSlot:SetHorizontalAlignment(0)
            iSlot:SetVerticalAlignment(0)
            iSlot:SetPadding({ Left = iconPad, Top = iconPad, Right = iconPad, Bottom = iconPad })
        end)
    end
    box:AddChild(ov)
    HoverBorderByButton[btn:GetAddress()] = {
        Btn        = btn,
        FrameImg   = frameImg,
        BgBorder   = bgBorder,
        HoverBg    = hoverBgColor,
        IsCheckbox = false,
    }
    if type(onClick) == "function" then
        Core.RegisterWBPButtonClick(btn, function()
            ExecuteInGameThreadWithDelay(10, onClick)
        end)
    end
    return box, btn, img
end

-- Creates a pixel-identical native-style checkbox using T_UI_Checkbox2_Empty / T_UI_Checkbox2_Selected
-- that NEVER triggers WBP_MapObjectEntry_C's built-in ToggleHUDMarker (so Players never get dumped into User!).
local function CreateNativeCheckboxButton(parentWin, pc, outer, getCheckedFn, onToggle)
    local box = Core.CreateRawWidget(PATHS.SizeBoxClass, outer)
    local ov = Core.CreateRawWidget(PATHS.OverlayClass, outer)
    local btn = Core.CreateUserWidget(PATHS.WBPButtonClass, parentWin, pc)
    local chkImg = Core.CreateRawWidget(PATHS.ImageClass, outer)
    if not (Core.IsValidObj(box) and Core.IsValidObj(ov) and Core.IsValidObj(btn) and Core.IsValidObj(chkImg)) then
        return nil, nil, nil
    end
    pcall(function()
        box:SetWidthOverride(32.0)
        box:SetHeightOverride(32.0)
        if btn.SetRenderOpacity then btn:SetRenderOpacity(0.01) end
    end)
    local bSlot = ov:AddChildToOverlay(btn)
    if Core.IsValidObj(bSlot) then
        pcall(function() bSlot:SetHorizontalAlignment(0); bSlot:SetVerticalAlignment(0) end)
    end
    local function syncVisual()
        local emptyTex, _, selTex = GetCheckboxTextures()
        local checked = getCheckedFn and getCheckedFn() or false
        pcall(function()
            chkImg:SetVisibility(3) -- HitTestInvisible
            local tex = (checked and Core.IsValidObj(selTex)) and selTex or emptyTex
            if Core.IsValidObj(tex) and chkImg.SetBrushFromTexture then
                chkImg:SetBrushFromTexture(tex, false)
            end
            chkImg:SetColorAndOpacity(BORDER_WHITE)
        end)
    end
    syncVisual()
    local iSlot = ov:AddChildToOverlay(chkImg)
    if Core.IsValidObj(iSlot) then
        pcall(function() iSlot:SetHorizontalAlignment(0); iSlot:SetVerticalAlignment(0) end)
    end
    box:AddChild(ov)
    local bAddr = btn:GetAddress()
    HoverBorderByButton[bAddr] = { Btn = btn, FrameImg = chkImg, IsCheckbox = true, GetCheckedFn = getCheckedFn }
    Core.RegisterWBPButtonClick(btn, function()
        -- Replicate native checkbox on-click brief T_UI_Checkbox2_Hovered press flash before showing the toggled state
        ExecuteInGameThread(function()
            local _, pressTex = GetCheckboxTextures()
            if Core.IsValidObj(chkImg) and Core.IsValidObj(pressTex) and chkImg.SetBrushFromTexture then
                pcall(function()
                    chkImg:SetBrushFromTexture(pressTex, false)
                    chkImg:SetColorAndOpacity(HOVER_ORANGE)
                end)
            end
        end)
        ExecuteInGameThreadWithDelay(85, function()
            if type(onToggle) == "function" then pcall(onToggle) end
            syncVisual()
        end)
    end)
    return box, btn, chkImg
end

local DumpedSchemas = {}

local function DumpClassSchemaOnce(tag, cls)
    if DumpedSchemas[tag] or not Core.IsValidObj(cls) then return end
    DumpedSchemas[tag] = true
    pcall(function()
        local props, funcs = {}, {}
        if cls.ForEachProperty then
            cls:ForEachProperty(function(p)
                local pn = SafeStr(p:GetFName())
                local pt = SafeStr(p:GetClass():GetFName())
                if pn ~= "" then props[#props + 1] = pn .. ":" .. pt end
            end)
        end
        if cls.ForEachFunction then
            cls:ForEachFunction(function(fn)
                local fnName = SafeStr(fn:GetFName())
                if fnName ~= "" and not fnName:find("ExecuteUbergraph", 1, true) then
                    local params = {}
                    if fn.ForEachProperty then
                        fn:ForEachProperty(function(pp)
                            local ppn = SafeStr(pp:GetFName())
                            local ppt = SafeStr(pp:GetClass():GetFName())
                            if ppn ~= "" then params[#params + 1] = ppn .. ":" .. ppt end
                        end)
                    end
                    funcs[#funcs + 1] = fnName .. "(" .. table.concat(params, ",") .. ")"
                end
            end)
        end
        Core.Log("[BetterMapMarkers] SCHEMA " .. tag .. " props=[" .. table.concat(props, ", ") .. "]")
        Core.Log("[BetterMapMarkers] SCHEMA " .. tag .. " funcs=[" .. table.concat(funcs, "; ") .. "]")
    end)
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
-- Custom Waypoint Create / Edit Modal (Keybind: default U)
--------------------------------------------------------------------------------

local ActiveWpWin = nil
local ActiveWpButtons = {}
local ActiveWpPalWidget = nil
local WpDialogHadCursor = false

local ActiveSettingsWin = nil
local ActiveSettingsButtons = {}
local ActiveSettingsDropdowns = {}
local SettingsDialogHadCursor = false
local EvaluateAllMarkerRulesNow = nil

local ActiveWpDropdowns = {}
local DropdownStateByAddr = {} -- ddAddr -> { options = options, selectedKey = key }
local DropdownHookRegistered = false

local function EnsureDropdownOptionHook()
    if DropdownHookRegistered then return end
    local ok = Core.TryRegisterHook(
        "BMM_WBP_Dropdown_OptionSelected",
        "/Game/Blueprints/Widgets/Basic/WBP_Dropdown.WBP_Dropdown_C:OptionSelected",
        function(self, OptionIndex)
            pcall(function()
                local dd = self and self:get() or nil
                if not Core.IsValidObj(dd) then return end
                local st = DropdownStateByAddr[dd:GetAddress()]
                if not st or not st.options then return end
                local idx = tonumber(OptionIndex and OptionIndex:get() or nil)
                if idx ~= nil and st.options[idx + 1] then
                    st.selectedKey = st.options[idx + 1].key
                end
            end)
        end
    )
    if ok then DropdownHookRegistered = true end
end

local function IsWorldMapOpen()
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return false end
    local open = false
    pcall(function()
        if Core.IsValidObj(pc.Pawn) and SafeStr(pc.Pawn:GetClass():GetFName()) == "BP_MapPawn_C" then
            open = true
        end
    end)
    return open
end

local function FindChildComboBox(widget, depth)
    if (depth or 0) > 6 or not Core.IsValidObj(widget) then return nil end
    local clsName = ""
    pcall(function() clsName = SafeStr(widget:GetClass():GetFName()) end)
    if clsName == "ComboBoxString" then return widget end
    local found = nil
    pcall(function()
        if Core.IsValidObj(widget.WidgetTree) and Core.IsValidObj(widget.WidgetTree.RootWidget) then
            found = FindChildComboBox(widget.WidgetTree.RootWidget, (depth or 0) + 1)
        end
        if not found and widget.GetRootWidget then
            local rw = widget:GetRootWidget()
            if Core.IsValidObj(rw) and rw:GetAddress() ~= widget:GetAddress() then
                found = FindChildComboBox(rw, (depth or 0) + 1)
            end
        end
        if not found and widget.GetChildrenCount and widget.GetChildAt then
            local n = tonumber(widget:GetChildrenCount()) or 0
            for i = 0, math.min(n, 24) - 1 do
                local ch = widget:GetChildAt(i)
                if Core.IsValidObj(ch) then
                    found = FindChildComboBox(ch, (depth or 0) + 1)
                    if found then break end
                end
            end
        end
    end)
    return found
end

local function PopulateComboBox(cb, options, initialKey)
    if not Core.IsValidObj(cb) then return false end
    local ok = pcall(function()
        if cb.ClearOptions then cb:ClearOptions() end
        for _, opt in ipairs(options) do
            cb:AddOption(opt.label)
        end
        local initLabel = GetOptionLabel(options, initialKey)
        if cb.SetSelectedOption then
            cb:SetSelectedOption(initLabel)
        elseif cb.SetSelectedIndex then
            for i, opt in ipairs(options) do
                if opt.key == initialKey then
                    cb:SetSelectedIndex(i - 1)
                    break
                end
            end
        end
    end)
    return ok
end

local function ReadComboBoxKey(cb, options, fallbackKey)
    if not Core.IsValidObj(cb) then return fallbackKey end
    local selLabel = nil
    local selIdx = nil
    pcall(function()
        if cb.GetSelectedOption then selLabel = SafeStr(cb:GetSelectedOption()) end
        if (not selLabel or selLabel == "") and cb.GetSelectedIndex then
            selIdx = tonumber(cb:GetSelectedIndex())
        end
    end)
    if selLabel and selLabel ~= "" then
        for _, opt in ipairs(options) do
            if opt.label == selLabel then return opt.key end
        end
    end
    if selIdx and selIdx >= 0 and options[selIdx + 1] then
        return options[selIdx + 1].key
    end
    return fallbackKey
end

-- Native select menu row using Main Sequence's WBP_Dropdown_C (with native UMG ComboBoxString fallback).
-- Returns (rowWidget, getSelectedKeyFn).
local function CreateNativeSelectMenu(parentWin, pc, outer, ddRegistry, labelStr, options, initialKey)
    local row = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    if not Core.IsValidObj(row) then return nil, function() return initialKey end end

    local lbl = Core.CreateUserWidget(PATHS.WBPTextClass, parentWin, pc)
    if Core.IsValidObj(lbl) then
        pcall(function() lbl:SetSize(13); lbl:SetText(Core.MakeText(labelStr)) end)
        local lSlot = row:AddChildToHorizontalBox(lbl)
        if Core.IsValidObj(lSlot) then
            pcall(function()
                lSlot:SetSize({ SizeRule = 1, Value = 1.0 })
                lSlot:SetVerticalAlignment(2)
                lSlot:SetPadding({ Left = 0.0, Top = 2.0, Right = 8.0, Bottom = 2.0 })
            end)
        end
    end

    local selBox = Core.CreateRawWidget(PATHS.SizeBoxClass, outer)
    if Core.IsValidObj(selBox) then
        pcall(function()
            selBox:SetWidthOverride(196.0)
            selBox:SetHeightOverride(32.0)
        end)
    end

    local ctrlWidget = nil
    local getSelectedKey = nil

    -- 1. Bind Main Sequence's native WBP_Dropdown_C directly (SetDropdownOptions + SetSelectedOption + OptionSelected hook)
    local dd = Core.CreateUserWidget(PATHS.WBPDropdownClass, parentWin, pc)
    if Core.IsValidObj(dd) and dd.SetDropdownOptions and dd.SetSelectedOption then
        local ftexts = {}
        local initIdx = 0
        for i, opt in ipairs(options) do
            ftexts[i] = Core.MakeText(opt.label)
            if opt.key == initialKey then initIdx = i - 1 end
        end
        local okBind = pcall(function()
            dd["Min Width"] = 196.0
            dd:SetDropdownOptions(ftexts)
            dd:SetSelectedOption(initIdx)
        end)
        if okBind then
            EnsureDropdownOptionHook()
            local ddAddr = dd:GetAddress()
            local st = { options = options, selectedKey = initialKey }
            DropdownStateByAddr[ddAddr] = st
            if ddRegistry then ddRegistry[#ddRegistry + 1] = ddAddr end
            ctrlWidget = dd
            getSelectedKey = function()
                -- Cross-check WBP_Text in case selection updated without triggering OptionSelected
                local shown = nil
                pcall(function()
                    if Core.IsValidObj(dd) and Core.IsValidObj(dd.WBP_Text) then
                        shown = ExtractTextFromWBPText(dd.WBP_Text)
                    end
                end)
                if shown and shown ~= "" then
                    for _, opt in ipairs(options) do
                        if opt.label == shown then return opt.key end
                    end
                end
                return st.selectedKey or initialKey
            end
        end
    end

    -- 2. Native UMG ComboBoxString fallback
    if not Core.IsValidObj(ctrlWidget) then
        local cb = Core.CreateRawWidget(PATHS.ComboBoxStringClass, outer)
        if Core.IsValidObj(cb) and PopulateComboBox(cb, options, initialKey) then
            pcall(function()
                if cb.Font then cb.Font.Size = 12 end
                cb.ForegroundColor = { SpecifiedColor = { R = 0.94, G = 0.95, B = 0.98, A = 1.0 }, ColorUseRule = 0 }
                local ws = cb.WidgetStyle
                if ws and ws.ComboButtonStyle and ws.ComboButtonStyle.ButtonStyle then
                    local bs = ws.ComboButtonStyle.ButtonStyle
                    if bs.Normal and bs.Normal.TintColor then
                        bs.Normal.TintColor = { SpecifiedColor = { R = 0.16, G = 0.17, B = 0.20, A = 1.0 }, ColorUseRule = 0 }
                    end
                    if bs.Hovered and bs.Hovered.TintColor then
                        bs.Hovered.TintColor = { SpecifiedColor = { R = 0.88, G = 0.45, B = 0.02, A = 1.0 }, ColorUseRule = 0 }
                    end
                    if bs.Pressed and bs.Pressed.TintColor then
                        bs.Pressed.TintColor = { SpecifiedColor = { R = 0.72, G = 0.36, B = 0.02, A = 1.0 }, ColorUseRule = 0 }
                    end
                end
            end)
            ctrlWidget = cb
            getSelectedKey = function()
                return ReadComboBoxKey(cb, options, initialKey)
            end
        end
    end

    if Core.IsValidObj(selBox) and Core.IsValidObj(ctrlWidget) then
        pcall(function() selBox:AddChild(ctrlWidget) end)
        local rSlot = row:AddChildToHorizontalBox(selBox)
        if Core.IsValidObj(rSlot) then
            pcall(function() rSlot:SetVerticalAlignment(2) end)
        end
    end

    return row, (getSelectedKey or function() return initialKey end)
end

-- Labeled native checkbox row for settings & marker edit dialogs
local function CreateLabeledCheckboxRow(parentWin, pc, outer, btnRegistry, labelStr, getCheckedFn, onToggle)
    local row = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    if not Core.IsValidObj(row) then return nil end

    local lbl = Core.CreateUserWidget(PATHS.WBPTextClass, parentWin, pc)
    if Core.IsValidObj(lbl) then
        pcall(function() lbl:SetSize(13); lbl:SetText(Core.MakeText(labelStr)) end)
        local lSlot = row:AddChildToHorizontalBox(lbl)
        if Core.IsValidObj(lSlot) then
            pcall(function()
                lSlot:SetSize({ SizeRule = 1, Value = 1.0 })
                lSlot:SetVerticalAlignment(2)
                lSlot:SetPadding({ Left = 0.0, Top = 2.0, Right = 8.0, Bottom = 2.0 })
            end)
        end
    end

    local chkBox, chkBtn = CreateNativeCheckboxButton(parentWin, pc, outer, getCheckedFn, onToggle)
    if Core.IsValidObj(chkBox) then
        if btnRegistry and Core.IsValidObj(chkBtn) then
            btnRegistry[#btnRegistry + 1] = chkBtn
        end
        local cSlot = row:AddChildToHorizontalBox(chkBox)
        if Core.IsValidObj(cSlot) then
            pcall(function() cSlot:SetVerticalAlignment(2) end)
        end
    end
    return row
end

local function CloseMarkerSettingsDialog()
    local wasOpen = Core.IsValidObj(ActiveSettingsWin)
    local keepCursor = SettingsDialogHadCursor or IsWorldMapOpen()
    SettingsDialogHadCursor = false
    for _, b in ipairs(ActiveSettingsButtons) do
        Core.UnregisterWBPButtonClick(b)
    end
    ActiveSettingsButtons = {}
    for _, ddAddr in ipairs(ActiveSettingsDropdowns) do
        DropdownStateByAddr[ddAddr] = nil
    end
    ActiveSettingsDropdowns = {}
    if wasOpen then
        if Core.IsValidObj(ActiveSettingsWin.WBP_WindowHeader) and Core.IsValidObj(ActiveSettingsWin.WBP_WindowHeader.CloseButton) then
            Core.UnregisterWBPButtonClick(ActiveSettingsWin.WBP_WindowHeader.CloseButton)
        end
        pcall(function() ActiveSettingsWin:RemoveFromParent() end)
    end
    ActiveSettingsWin = nil
    if wasOpen then
        SetCursorMode(Core.GetLocalPlayerController(), nil, keepCursor)
    end
end

local function CloseWaypointDialog()
    local wasOpen = Core.IsValidObj(ActiveWpWin)
    local keepCursor = WpDialogHadCursor or IsWorldMapOpen()
    WpDialogHadCursor = false
    for _, b in ipairs(ActiveWpButtons) do
        Core.UnregisterWBPButtonClick(b)
    end
    ActiveWpButtons = {}
    for _, ddAddr in ipairs(ActiveWpDropdowns) do
        DropdownStateByAddr[ddAddr] = nil
    end
    ActiveWpDropdowns = {}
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
        -- Preserve mouse cursor when closing Edit Marker/Waypoint from inside the World Map!
        SetCursorMode(Core.GetLocalPlayerController(), nil, keepCursor)
    end
end

local function OpenMarkerSettingsDialog()
    ClosePalettePopup()
    CloseWaypointDialog()
    if Core.IsValidObj(ActiveSettingsWin) then
        CloseMarkerSettingsDialog()
        return
    end

    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end
    SettingsDialogHadCursor = (pc.bShowMouseCursor == true) or IsWorldMapOpen()

    local win = Core.CreateUserWidget(PATHS.WindowBaseClass, pc, pc)
    if not Core.IsValidObj(win) then return end
    ActiveSettingsWin = win

    pcall(function()
        win:SetWindowName(Core.MakeText("Map Marker Settings"))
        win:AddToViewport(75)
        win:SetAnchorsInViewport({ Minimum = { X = 0.35, Y = 0.36 }, Maximum = { X = 0.65, Y = 0.64 } })
        if Core.IsValidObj(win.WBP_WindowHeader) and Core.IsValidObj(win.WBP_WindowHeader.CloseButton) then
            Core.RegisterWBPButtonClick(win.WBP_WindowHeader.CloseButton, function()
                ExecuteInGameThreadWithDelay(10, CloseMarkerSettingsDialog)
            end)
        end
    end)

    local outer = Core.GetWidgetOuter(win)
    local rootV = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
    if not Core.IsValidObj(rootV) then
        CloseMarkerSettingsDialog()
        return
    end
    AttachToWindowBase(win, rootV)

    local descLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
    if Core.IsValidObj(descLbl) then
        pcall(function()
            descLbl:SetSize(11)
            descLbl:SetText(Core.MakeText("Default visibility rules for all markers set to Inherit:"))
        end)
        local ds = rootV:AddChildToVerticalBox(descLbl)
        if Core.IsValidObj(ds) then pcall(function() ds:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 10.0 }) end) end
    end

    local selDist = State.defaultDistance or "any"
    local selEnv  = State.defaultEnvironment or "everywhere"

    local distSel, getDistKey = CreateNativeSelectMenu(win, pc, outer, ActiveSettingsDropdowns, "Max Distance:", DISTANCE_OPTIONS_GLOBAL, selDist)
    if Core.IsValidObj(distSel) then
        local ds = rootV:AddChildToVerticalBox(distSel)
        if Core.IsValidObj(ds) then pcall(function() ds:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 8.0 }) end) end
    end

    local envSel, getEnvKey = CreateNativeSelectMenu(win, pc, outer, ActiveSettingsDropdowns, "Environment:", ENVIRONMENT_OPTIONS_GLOBAL, selEnv)
    if Core.IsValidObj(envSel) then
        local es = rootV:AddChildToVerticalBox(envSel)
        if Core.IsValidObj(es) then pcall(function() es:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 8.0 }) end) end
    end

    local vSpacer = Core.CreateRawWidget(PATHS.SpacerClass, outer)
    if Core.IsValidObj(vSpacer) then
        local vs = rootV:AddChildToVerticalBox(vSpacer)
        if Core.IsValidObj(vs) then pcall(function() vs:SetSize({ SizeRule = 1, Value = 1.0 }) end) end
    end

    local btnRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    if Core.IsValidObj(btnRow) then
        local cancelBox, cancelBtn = CreateOverlayButton(win, pc, outer, "Cancel", nil, 104.0, 34.0, function()
            CloseMarkerSettingsDialog()
        end)
        if Core.IsValidObj(cancelBox) then
            ActiveSettingsButtons[#ActiveSettingsButtons + 1] = cancelBtn
            btnRow:AddChildToHorizontalBox(cancelBox)
        end

        local hSpacer = Core.CreateRawWidget(PATHS.SpacerClass, outer)
        if Core.IsValidObj(hSpacer) then
            local hs = btnRow:AddChildToHorizontalBox(hSpacer)
            if Core.IsValidObj(hs) then pcall(function() hs:SetSize({ SizeRule = 1, Value = 1.0 }) end) end
        end

        local saveBox, saveBtn = CreateOverlayButton(win, pc, outer, "Save", nil, 104.0, 34.0, function()
            State.defaultDistance    = getDistKey()
            State.defaultEnvironment = getEnvKey()
            SaveStateToDisk()
            CloseMarkerSettingsDialog()
            if EvaluateAllMarkerRulesNow then pcall(EvaluateAllMarkerRulesNow) end
        end)
        if Core.IsValidObj(saveBox) then
            ActiveSettingsButtons[#ActiveSettingsButtons + 1] = saveBtn
            btnRow:AddChildToHorizontalBox(saveBox)
        end
        rootV:AddChildToVerticalBox(btnRow)
    end

    SetCursorMode(pc, win, true)
end

-- Unified Create/Edit Marker dialog:
--   waypointMode = true  -> Create or Edit a Custom Waypoint (with rename box + top-right trash delete)
--   waypointMode = false -> Edit a Vanilla or Player marker (colour + distance/environment rules, no rename/delete)
local function OpenUnifiedMarkerDialog(opts)
    ClosePalettePopup()
    CloseMarkerSettingsDialog()
    local existingWp = opts and opts.waypoint or nil
    local isWaypoint = (opts == nil) or (opts.isWaypoint ~= false)
    if Core.IsValidObj(ActiveWpWin) then
        CloseWaypointDialog()
        if isWaypoint and not existingWp then return end
    end

    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end

    -- Record whether cursor was already visible (e.g. World Map open) BEFORE we enable cursor for this modal
    WpDialogHadCursor = (pc.bShowMouseCursor == true) or IsWorldMapOpen()

    -- Place new waypoints at the camera's exact position (not the player's feet!)
    local wx, wy, wz = 0.0, 0.0, 0.0
    local wpStationKey = nil
    if isWaypoint then
        if existingWp then
            wx, wy, wz = existingWp.x, existingWp.y, existingWp.z
            wpStationKey = existingWp.stationKey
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
            -- Record station identity if created inside a station (enables "Same Station" environment rule)
            local okSt, inStation, walkFrame, station = pcall(StationData.IsPlayerInStation, pc)
            if okSt and inStation then
                wpStationKey = StationData.GetObjectKey(station or walkFrame)
            end
        end
    end

    local markerKey   = opts and opts.markerKey or nil
    local markerTitle = opts and opts.markerTitle or ""
    local selectedColor
    local selDist, selEnv, selShipOnly
    if isWaypoint then
        selectedColor = existingWp and existingWp.color or { R = DEFAULT_WP_COLOR.R, G = DEFAULT_WP_COLOR.G, B = DEFAULT_WP_COLOR.B }
        selDist     = (existingWp and existingWp.distance) or "inherit"
        selEnv      = (existingWp and existingWp.environment) or "inherit"
        selShipOnly = (existingWp and existingWp.shipOnly == true) or false
    else
        selectedColor = (opts and opts.initialColor) or GetMarkerColor(markerKey, DEFAULT_COLOR)
        selDist, selEnv, selShipOnly = GetMarkerRuleOverride(markerKey)
    end
    local envOptions = (isWaypoint and type(wpStationKey) == "string" and wpStationKey ~= "")
        and ENVIRONMENT_OPTIONS_STATION_WP or ENVIRONMENT_OPTIONS_MARKER

    local win = Core.CreateUserWidget(PATHS.WindowBaseClass, pc, pc)
    if not Core.IsValidObj(win) then return end
    ActiveWpWin = win

    local winTitle = isWaypoint and (existingWp and "Edit Waypoint" or "Create Waypoint") or ("Edit Marker: " .. markerTitle)
    pcall(function()
        win:SetWindowName(Core.MakeText(winTitle))
        win:AddToViewport(70)
        if isWaypoint then
            win:SetAnchorsInViewport({ Minimum = { X = 0.34, Y = 0.25 }, Maximum = { X = 0.66, Y = 0.75 } })
        else
            win:SetAnchorsInViewport({ Minimum = { X = 0.34, Y = 0.29 }, Maximum = { X = 0.66, Y = 0.71 } })
        end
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

    local nameInput = nil
    if isWaypoint then
        -- 1. Top row: "Waypoint Name" label on left + square-bordered Trash Delete icon button on top-right (Edit mode)
        local topRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
        if Core.IsValidObj(topRow) then
            local nameLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
            if Core.IsValidObj(nameLbl) then
                pcall(function() nameLbl:SetSize(13); nameLbl:SetText(Core.MakeText("Waypoint Name")) end)
                local lSlot = topRow:AddChildToHorizontalBox(nameLbl)
                if Core.IsValidObj(lSlot) then
                    pcall(function()
                        lSlot:SetSize({ SizeRule = 1, Value = 1.0 })
                        lSlot:SetVerticalAlignment(2)
                    end)
                end
            end
            if existingWp then
                local delTex = GetDeleteIconTexture()
                local delBox, delBtn = CreateNativeIconButton(win, pc, outer, delTex, BORDER_WHITE, 30.0, function()
                    for i = #State.waypoints, 1, -1 do
                        if State.waypoints[i].id == existingWp.id then
                            table.remove(State.waypoints, i)
                            break
                        end
                    end
                    SaveStateToDisk()
                    CloseWaypointDialog()
                    if EnsureHudOverlay then pcall(EnsureHudOverlay) end
                    if RefreshAllMapMarkersPanels then pcall(RefreshAllMapMarkersPanels) end
                end)
                if Core.IsValidObj(delBox) then
                    ActiveWpButtons[#ActiveWpButtons + 1] = delBtn
                    local dSlot = topRow:AddChildToHorizontalBox(delBox)
                    if Core.IsValidObj(dSlot) then pcall(function() dSlot:SetVerticalAlignment(2) end) end
                end
            end
            rootV:AddChildToVerticalBox(topRow)
        end

        nameInput = Core.CreateUserWidget(PATHS.WBPTextInputClass, win, pc)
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
    end

    -- 2. Selected colour preview + colour swatches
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
            pcall(function() pSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 10.0 }) end)
        end
    end

    -- 3. Per-marker Distance, Environment, and Ship-Only visibility rules
    local distSel, getDistKey = CreateNativeSelectMenu(win, pc, outer, ActiveWpDropdowns, "Max Distance:", DISTANCE_OPTIONS_MARKER, selDist)
    if Core.IsValidObj(distSel) then
        local ds = rootV:AddChildToVerticalBox(distSel)
        if Core.IsValidObj(ds) then pcall(function() ds:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 6.0 }) end) end
    end

    local envSel, getEnvKey = CreateNativeSelectMenu(win, pc, outer, ActiveWpDropdowns, "Environment:", envOptions, selEnv)
    if Core.IsValidObj(envSel) then
        local es = rootV:AddChildToVerticalBox(envSel)
        if Core.IsValidObj(es) then pcall(function() es:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 6.0 }) end) end
    end

    local shipRow = CreateLabeledCheckboxRow(win, pc, outer, ActiveWpButtons, "Only show while flying ships",
        function() return selShipOnly end,
        function()
            selShipOnly = not selShipOnly
        end
    )
    if Core.IsValidObj(shipRow) then
        local ss = rootV:AddChildToVerticalBox(shipRow)
        if Core.IsValidObj(ss) then pcall(function() ss:SetPadding({ Left = 0.0, Top = 2.0, Right = 0.0, Bottom = 8.0 }) end) end
    end

    -- 4. Coordinates (Custom Waypoints only)
    if isWaypoint then
        local locLbl = Core.CreateUserWidget(PATHS.WBPTextClass, win, pc)
        if Core.IsValidObj(locLbl) then
            pcall(function()
                locLbl:SetSize(11)
                locLbl:SetText(Core.MakeText(string.format("Location: %.0f, %.0f, %.0f", wx / 100.0, wy / 100.0, wz / 100.0)))
            end)
            local lSlot = rootV:AddChildToVerticalBox(locLbl)
            if Core.IsValidObj(lSlot) then pcall(function() lSlot:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 8.0 }) end) end
        end
    end

    -- Push bottom action row to the bottom of the dialog window
    local vSpacer = Core.CreateRawWidget(PATHS.SpacerClass, outer)
    if Core.IsValidObj(vSpacer) then
        local vs = rootV:AddChildToVerticalBox(vSpacer)
        if Core.IsValidObj(vs) then pcall(function() vs:SetSize({ SizeRule = 1, Value = 1.0 }) end) end
    end

    -- 5. Native chamfered WBP_Button_C action row: Cancel (bottom-left) and Save (bottom-right)
    local btnRow = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
    if Core.IsValidObj(btnRow) then
        local cancelBox, cancelBtn = CreateOverlayButton(win, pc, outer, "Cancel", nil, 104.0, 34.0, function()
            CloseWaypointDialog()
        end)
        if Core.IsValidObj(cancelBox) then
            ActiveWpButtons[#ActiveWpButtons + 1] = cancelBtn
            btnRow:AddChildToHorizontalBox(cancelBox)
        end

        local hSpacer = Core.CreateRawWidget(PATHS.SpacerClass, outer)
        if Core.IsValidObj(hSpacer) then
            local hs = btnRow:AddChildToHorizontalBox(hSpacer)
            if Core.IsValidObj(hs) then pcall(function() hs:SetSize({ SizeRule = 1, Value = 1.0 }) end) end
        end

        local saveBox, saveBtn = CreateOverlayButton(win, pc, outer, "Save", nil, 104.0, 34.0, function()
            local finalDist = getDistKey()
            local finalEnv  = getEnvKey()
            local finalShip = (selShipOnly == true)
            if isWaypoint then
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
                    existingWp.distance = finalDist
                    existingWp.environment = finalEnv
                    existingWp.shipOnly = finalShip
                else
                    State.waypoints[#State.waypoints + 1] = {
                        id          = State.nextWpId,
                        name        = wpName,
                        x           = wx,
                        y           = wy,
                        z           = wz,
                        color       = { R = selectedColor.R, G = selectedColor.G, B = selectedColor.B },
                        enabled     = true,
                        distance    = finalDist,
                        environment = finalEnv,
                        shipOnly    = finalShip,
                        stationKey  = wpStationKey,
                    }
                    State.nextWpId = State.nextWpId + 1
                end
                SaveStateToDisk()
                Core.Log(string.format("[BetterMapMarkers] Saved waypoint '%s' (total=%d)", wpName, #State.waypoints))
                CloseWaypointDialog()
                if RefreshAllMapMarkersPanels then pcall(RefreshAllMapMarkersPanels) end
                if EnsureHudOverlay then pcall(EnsureHudOverlay) end
                if EvaluateAllMarkerRulesNow then pcall(EvaluateAllMarkerRulesNow) end
            else
                State.colors[markerKey] = { R = selectedColor.R, G = selectedColor.G, B = selectedColor.B }
                SetMarkerRuleOverride(markerKey, finalDist, finalEnv, finalShip)
                SaveStateToDisk()
                CloseWaypointDialog()
                if opts and type(opts.onSaved) == "function" then pcall(opts.onSaved, selectedColor) end
                if RefreshAllBuiltinHudMarkers then pcall(RefreshAllBuiltinHudMarkers) end
                if EnsureHudOverlay then pcall(EnsureHudOverlay) end
                if EvaluateAllMarkerRulesNow then pcall(EvaluateAllMarkerRulesNow) end
            end
        end)
        if Core.IsValidObj(saveBox) then
            ActiveWpButtons[#ActiveWpButtons + 1] = saveBtn
            btnRow:AddChildToHorizontalBox(saveBox)
        end

        rootV:AddChildToVerticalBox(btnRow)
    end

    SetCursorMode(pc, win, true)
end

local function OpenWaypointDialog(existingWp)
    OpenUnifiedMarkerDialog({ isWaypoint = true, waypoint = existingWp })
end

local function OpenMarkerEditDialog(markerKey, titleStr, curCol, onSaved)
    OpenUnifiedMarkerDialog({
        isWaypoint   = false,
        markerKey    = markerKey,
        markerTitle  = titleStr,
        initialColor = curCol,
        onSaved      = onSaved,
    })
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

local function IsValidMarkerLabel(s)
    if type(s) ~= "string" then return false end
    local trimmed = NormalizeKey(s)
    if trimmed == "" then return false end
    local low = trimmed:lower()
    if low == "unspecified" or low == "none" or low == "text block" or low == "default" then return false end
    if trimmed:match("^%d+%.?%d*%s*[kKmM]+$") then return false end
    if trimmed:find("/Game/", 1, true) or trimmed:find("/Script/", 1, true) then return false end
    return true
end

local function SetWidgetTextSafe(w, textStr)
    if not Core.IsValidObj(w) then return false end
    local okSet = false
    pcall(function()
        local ft = Core.MakeText(textStr)
        if Core.IsValidObj(w.TextBlock) and w.TextBlock.SetText then
            w.TextBlock:SetText(ft)
            okSet = true
        end
        if w.SetText then
            w:SetText(ft)
            okSet = true
        end
    end)
    return okSet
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
                if IsValidMarkerLabel(bpName) then name = NormalizeKey(bpName) end
            end
        end)
        if not name and StationData.GetStationDisplayName then
            pcall(function()
                local sn = StationData.GetStationDisplayName(obj)
                if type(sn) == "string" and IsValidMarkerLabel(sn) and sn ~= "Station" then name = NormalizeKey(sn) end
            end)
        end
        if not name then
            pcall(function()
                for _, prop in ipairs({ "DisplayName", "Title", "MarkerName", "PinName", "ObjectName", "ShipName", "StationName", "PlayerName", "Name", "Label" }) do
                    local okP, val = pcall(function() return obj[prop] end)
                    if okP and val ~= nil then
                        local v = SafeStr(val)
                        if IsValidMarkerLabel(v) then name = NormalizeKey(v) break end
                    end
                end
            end)
        end
    end

    -- 0. Check MarkerContentWidget.DisplayNameText FIRST (gives exact "Nickel Ore Asteroid", Station, Ship names!)
    pcall(function()
        local mcw = marker.MarkerContentWidget
        if Core.IsValidObj(mcw) and Core.IsValidObj(mcw.DisplayNameText) then
            local txt = ExtractTextFromWBPText(mcw.DisplayNameText)
            if IsValidMarkerLabel(txt) then name = NormalizeKey(txt) end
        end
    end)

    if not name then pcall(function() tryObj(marker.DMSObject) end) end

    if not name then
        pcall(function()
            local a = marker.Actor
            if Core.IsValidObj(a) then
                -- Check BP_PinnedHUDActor:GetScanItem() for asteroid ore descriptor (e.g. "Nickel Ore")
                if a.GetScanItem then
                    local outItem = {}
                    pcall(function() a:GetScanItem(outItem) end)
                    local itemObj = outItem.Item or outItem[1]
                    if Core.IsValidObj(itemObj) then tryObj(itemObj) end
                end
                if not name and a.GetSimulationObject then tryObj(a:GetSimulationObject()) end
                for _, refProp in ipairs({ "SimulationObject", "SaveableObject", "Saveable Object", "TargetObject", "DMSObject", "Object", "Target", "Station", "Ship" }) do
                    if name then break end
                    local okR, ref = pcall(function() return a[refProp] end)
                    if okR and Core.IsValidObj(ref) then tryObj(ref) end
                end
                if not name then tryObj(a) end
                -- Generic reflection sweep on BP_PinnedHUDActor_C properties (SKIP Solar System / Planet refs so asteroids never resolve to "Pacrainor"!)
                if not name and a:GetClass().ForEachProperty then
                    a:GetClass():ForEachProperty(function(prop)
                        if name then return end
                        local pn = SafeStr(prop:GetFName())
                        local low = pn:lower()
                        if low:find("solar", 1, true) or low:find("system", 1, true) or low:find("planet", 1, true) then return end
                        local pt = SafeStr(prop:GetClass():GetFName())
                        if pt == "ObjectProperty" or pt == "SoftObjectProperty" then
                            local okV, v = pcall(function() return a[pn] end)
                            if okV and Core.IsValidObj(v) and v:GetAddress() ~= a:GetAddress() then
                                tryObj(v)
                            end
                        elseif pt == "TextProperty" or pt == "StrProperty" then
                            local okV, v = pcall(function() return a[pn] end)
                            if okV and v ~= nil then
                                local s = SafeStr(v)
                                if IsValidMarkerLabel(s) then name = NormalizeKey(s) end
                            end
                        end
                    end)
                end
            end
        end)
    end

    if not name then
        pcall(function()
            local mcw = marker.MarkerContentWidget
            if Core.IsValidObj(mcw) then
                DumpClassSchemaOnce("MarkerContentWidget", mcw:GetClass())
                local function findFirstLabel(w, depth)
                    if name or depth > 6 or not Core.IsValidObj(w) then return end
                    local txt = ExtractTextFromWBPText(w)
                    if IsValidMarkerLabel(txt) then
                        name = NormalizeKey(txt)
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

    -- Spatial fallback: match BP_PinnedHUDActor location to known Stations / Ships within 500m
    if not name then
        pcall(function()
            local loc = nil
            if Core.IsValidObj(marker.Actor) and marker.Actor.K2_GetActorLocation then
                loc = marker.Actor:K2_GetActorLocation()
            elseif marker.GetLocation then
                loc = marker:GetLocation()
            end
            if loc and type(loc.X) == "number" then
                local bestName, bestDistSq = nil, 50000.0 * 50000.0
                local function checkCandidate(cName, cx, cy, cz)
                    if not IsValidMarkerLabel(cName) or type(cx) ~= "number" then return end
                    local dx, dy, dz = cx - loc.X, cy - loc.Y, cz - loc.Z
                    local d2 = dx * dx + dy * dy + dz * dz
                    if d2 < bestDistSq then
                        bestDistSq = d2
                        bestName = NormalizeKey(cName)
                    end
                end
                if StationData.GetAllStations then
                    local stations = StationData.GetAllStations()
                    if stations then
                        for _, st in ipairs(stations) do
                            if st and st.name and st.x then checkCandidate(st.name, st.x, st.y, st.z) end
                        end
                    end
                end
                local okAll, ships = pcall(FindAllOf, "DMSShip")
                if okAll and ships then
                    for _, sh in ipairs(ships) do
                        if Core.IsValidObj(sh) and sh.K2_GetActorLocation then
                            local sl = sh:K2_GetActorLocation()
                            local sn = nil
                            pcall(function()
                                if sh.Blueprint ~= nil then sn = SafeStr(sh.Blueprint.DisplayName) end
                                if not IsValidMarkerLabel(sn) then sn = SafeStr(sh.DisplayName or sh.Name) end
                            end)
                            if sl and sn then checkCandidate(sn, sl.X, sl.Y, sl.Z) end
                        end
                    end
                end
                if bestName then name = bestName end
            end
        end)
    end

    return name and NormalizeKey(name) or nil
end

local HudMarkerDiagLogged = false
local TrackedDistanceTexts = {} -- distanceTextAddr -> markerName (for O(1) WBP_Text_C:SetText name injection!)

local function IsWarpJumpMarker(marker, mName)
    if type(mName) == "string" and mName:lower() == "warp destination" then
        return true
    end
    local isJump = false
    pcall(function()
        if Core.IsValidObj(marker) then
            local objs = { marker, marker.DMSObject, marker.Actor, marker.MarkerContentWidget }
            if Core.IsValidObj(marker.Actor) then
                objs[#objs + 1] = marker.Actor.SaveableObject
                objs[#objs + 1] = marker.Actor.SimObject
            end
            for _, o in ipairs(objs) do
                if Core.IsValidObj(o) then
                    local cn = SafeStr(o:GetClass():GetFName()):lower()
                    if cn:find("jumptarget", 1, true) then
                        isJump = true
                        return
                    end
                end
            end
        end
    end)
    return isJump
end

local function IsAsteroidMarker(marker, mName)
    local isAst = false
    pcall(function()
        if Core.IsValidObj(marker) then
            local objs = { marker.DMSObject }
            if Core.IsValidObj(marker.Actor) then
                objs[#objs + 1] = marker.Actor.SaveableObject
                objs[#objs + 1] = marker.Actor.SimObject
            end
            for _, o in ipairs(objs) do
                if Core.IsValidObj(o) then
                    local cn = SafeStr(o:GetClass():GetFName()):lower()
                    if cn:find("asteroid", 1, true) or cn:find("resource", 1, true) then
                        isAst = true
                        return
                    end
                end
            end
        end
    end)
    return isAst
end

local function TintMarkerContentCard(mcw, rgb)
    if not (Core.IsValidObj(mcw) and rgb) then return end
    local lc = MakeLinearColor(rgb, 1.0)
    local bgCol = { R = (rgb.R or 0.4) * 0.22, G = (rgb.G or 0.7) * 0.22, B = (rgb.B or 1.0) * 0.22, A = 0.75 }
    local white = { R = 1.0, G = 1.0, B = 1.0, A = 1.0 }
    local visited = {}
    local function walk(w, depth)
        if depth > 8 or not Core.IsValidObj(w) then return end
        local a = w:GetAddress()
        if visited[a] then return end
        visited[a] = true
        local cls = SafeStr(w:GetClass():GetFName())
        if cls == "Image" then
            pcall(function()
                if w.SetColorAndOpacity then w:SetColorAndOpacity(lc) end
            end)
        elseif cls == "Border" then
            pcall(function()
                if w.SetBrushColor then w:SetBrushColor(bgCol) end
                if w.SetContentColorAndOpacity then w:SetContentColorAndOpacity(white) end
            end)
        elseif cls == "TextBlock" or cls == "WBP_Text_C" then
            pcall(function()
                if w.SetColorAndOpacity then
                    if cls == "TextBlock" then
                        w:SetColorAndOpacity({ SpecifiedColor = white, ColorUseRule = 0 })
                    else
                        w:SetColorAndOpacity(white)
                    end
                end
                if Core.IsValidObj(w.TextBlock) and w.TextBlock.SetColorAndOpacity then
                    w.TextBlock:SetColorAndOpacity({ SpecifiedColor = white, ColorUseRule = 0 })
                end
            end)
            return -- don't recolor inside text widget
        end
        if Core.IsValidObj(w.WidgetTree) and Core.IsValidObj(w.WidgetTree.RootWidget) then
            walk(w.WidgetTree.RootWidget, depth + 1)
        end
        if w.GetRootWidget then
            local okR, rw = pcall(function() return w:GetRootWidget() end)
            if okR and Core.IsValidObj(rw) then walk(rw, depth + 1) end
        end
        if w.GetChildrenCount and w.GetChildAt then
            local okN, n = pcall(function() return tonumber(w:GetChildrenCount()) or 0 end)
            if okN and n > 0 then
                for i = 0, math.min(n, 32) - 1 do
                    local okC, child = pcall(function() return w:GetChildAt(i) end)
                    if okC and Core.IsValidObj(child) then walk(child, depth + 1) end
                end
            end
        end
    end
    pcall(walk, mcw, 0)
end

-- Zero-allocation 100ms timer for off-screen NameWidget alignment + 200ms (5 Hz) visibility rule filtering!
local OffscreenLabelLoopActive = false
local ReusableTransVec = { X = 0.0, Y = 0.0 }
local RuleEvalTickCounter = 0

local SECTOR_RADIUS_CM_SQ = 1000000.0 * 1000000.0 -- 10 km sector/asteroid-field neighborhood

-- Reusable per-pass player context (sampled ONCE per 200ms pass, zero allocations!)
local RulePlayerCtx = {
    hasPos     = false,
    px         = 0.0,
    py         = 0.0,
    pz         = 0.0,
    sysAddr    = nil,
    frameAddr  = nil,
    shipAddr   = nil,
    stationKey = nil,
}
local LastSampledFrameAddr  = nil
local LastSampledStationKey = nil

local function SampleRulePlayerContext()
    RulePlayerCtx.hasPos = false
    RulePlayerCtx.sysAddr = nil
    RulePlayerCtx.frameAddr = nil
    RulePlayerCtx.shipAddr = nil
    RulePlayerCtx.stationKey = nil
    local pc = Core.GetLocalPlayerController()
    if not pc or not pc:IsValid() then return end
    local pawn = pc.Pawn
    if pawn and pawn:IsValid() and pawn.K2_GetActorLocation then
        local loc = pawn:K2_GetActorLocation()
        if loc and type(loc.X) == "number" then
            RulePlayerCtx.px = loc.X
            RulePlayerCtx.py = loc.Y or 0.0
            RulePlayerCtx.pz = loc.Z or 0.0
            RulePlayerCtx.hasPos = true
        end
    end
    local po = pc.PlayerObject
    if po and po:IsValid() then
        if po.GetSolarSystem then
            local ss = po:GetSolarSystem()
            if ss and ss:IsValid() then RulePlayerCtx.sysAddr = ss:GetAddress() end
        end
        if po.GetFrame then
            local fr = po:GetFrame()
            if fr and fr:IsValid() then RulePlayerCtx.frameAddr = fr:GetAddress() end
        end
        local ship = po.PilotedShip
        if ship and ship:IsValid() then RulePlayerCtx.shipAddr = ship:GetAddress() end

        -- Resolve current station key ONLY when frame changes (zero per-tick overhead!)
        if RulePlayerCtx.shipAddr ~= nil or RulePlayerCtx.frameAddr == nil then
            LastSampledFrameAddr = nil
            LastSampledStationKey = nil
            RulePlayerCtx.stationKey = nil
        else
            if RulePlayerCtx.frameAddr ~= LastSampledFrameAddr then
                LastSampledFrameAddr = RulePlayerCtx.frameAddr
                LastSampledStationKey = nil
                local okSt, inStation, walkFrame, station = pcall(StationData.IsPlayerInStation, pc)
                if okSt and inStation then
                    LastSampledStationKey = StationData.GetObjectKey(station or walkFrame)
                end
            end
            RulePlayerCtx.stationKey = LastSampledStationKey
        end
    end
end

local function GetRulesForTrackedMarker(cached)
    local dOvr, eOvr, sOvr = "inherit", "inherit", nil
    if cached.WaypointRef then
        dOvr = cached.WaypointRef.distance or "inherit"
        eOvr = cached.WaypointRef.environment or "inherit"
        sOvr = cached.WaypointRef.shipOnly
    elseif cached.IsPlayer and cached.Name then
        dOvr, eOvr, sOvr = GetMarkerRuleOverride("player:" .. cached.Name)
    elseif cached.Name then
        dOvr, eOvr, sOvr = GetMarkerRuleOverride(cached.Name)
    end
    return ResolveEffectiveRules(dOvr, eOvr, sOvr)
end

local function EvaluateSingleMarkerRule(cached, marker)
    local distRule, envRule, shipOnly = GetRulesForTrackedMarker(cached)
    local shouldHide = false

    -- 1. Ship-only filter (only show while piloting any ship)
    if shipOnly and RulePlayerCtx.shipAddr == nil then
        shouldHide = true
    end

    if not shouldHide and (distRule ~= "any" or envRule ~= "everywhere") then
        -- Obtain marker world position (from WaypointRef table or Actor:K2_GetActorLocation)
        local mx, my, mz = nil, nil, nil
        local mSysAddr = nil
        if cached.WaypointRef then
            mx, my, mz = cached.WaypointRef.x, cached.WaypointRef.y, cached.WaypointRef.z
        end
        local actor = marker.Actor
        if actor and actor:IsValid() then
            if mx == nil and actor.K2_GetActorLocation then
                local loc = actor:K2_GetActorLocation()
                if loc and type(loc.X) == "number" then
                    mx, my, mz = loc.X, loc.Y or 0.0, loc.Z or 0.0
                end
            end
            local ss = actor["Solar System"]
            if ss and ss:IsValid() then mSysAddr = ss:GetAddress() end
        end

        local distSq = nil
        if RulePlayerCtx.hasPos and mx ~= nil then
            local dx = mx - RulePlayerCtx.px
            local dy = my - RulePlayerCtx.py
            local dz = mz - RulePlayerCtx.pz
            distSq = dx * dx + dy * dy + dz * dz
        end

        -- 2. Distance rule check
        if distRule ~= "any" then
            local maxCm = DISTANCE_MAX_CM[distRule]
            if maxCm and distSq ~= nil and distSq > (maxCm * maxCm) then
                shouldHide = true
            end
        end

        -- 3. Environment rule check
        if not shouldHide and envRule ~= "everywhere" then
            local sameSystem = (RulePlayerCtx.sysAddr == nil or mSysAddr == nil or RulePlayerCtx.sysAddr == mSysAddr)
            if envRule == "solar_system" then
                if not sameSystem then shouldHide = true end
            elseif envRule == "sector" then
                if not sameSystem then
                    shouldHide = true
                elseif distSq ~= nil and distSq > SECTOR_RADIUS_CM_SQ then
                    shouldHide = true
                end
            elseif envRule == "same_station" then
                local wpStationKey = cached.WaypointRef and cached.WaypointRef.stationKey or nil
                if not wpStationKey or wpStationKey == "" or RulePlayerCtx.stationKey ~= wpStationKey then
                    shouldHide = true
                end
            end
        end
    end

    -- Zero-overhead visibility toggle: only call SetVisibility when state actually flips!
    if shouldHide ~= (cached.HiddenByRule == true) then
        cached.HiddenByRule = shouldHide
        if shouldHide then
            marker:SetVisibility(1) -- Collapsed
            local nameW = cached.NameWidget
            if nameW and nameW:IsValid() then
                cached.LastVis = 1
                nameW:SetVisibility(1)
            end
        else
            marker:SetVisibility(4) -- SelfHitTestInvisible (restores native HUD marker visibility)
            cached.LastVis = nil
        end
    end
end

local function SyncSingleOffscreenMarker(cached, marker, nameW)
    if cached.HiddenByRule == true then
        if cached.LastVis ~= 1 then
            cached.LastVis = 1
            nameW:SetVisibility(1)
        end
        return
    end
    if marker.OnScreen ~= false then
        if cached.LastVis ~= 1 then
            cached.LastVis = 1
            nameW:SetVisibility(1)
        end
        return
    end
    if cached.LastVis ~= 3 then
        cached.LastVis = 3
        nameW:SetVisibility(3)
    end
    local dt = cached.DistanceText
    if not dt or not dt:IsValid() then
        dt = marker.DistanceText
        cached.DistanceText = dt
        if not dt or not dt:IsValid() then return end
    end
    local rt = dt.RenderTransform
    if rt and rt.Translation then
        local tx, ty = rt.Translation.X, rt.Translation.Y
        if type(tx) == "number" and type(ty) == "number" then
            if cached.LastTx == nil or math.abs(tx - cached.LastTx) > 0.5 or math.abs(ty - cached.LastTy) > 0.5 then
                cached.LastTx, cached.LastTy = tx, ty
                ReusableTransVec.X = tx
                ReusableTransVec.Y = ty + ((ty < 0.0) and -16.0 or 16.0)
                nameW:SetRenderTranslation(ReusableTransVec)
            end
        end
    end
end

local function SyncAllOffscreenNameWidgets(forceRuleEval)
    -- Pause HUD marker evaluation while the World Map is open (gameplay HUD is hidden behind BP_MapPawn_C)
    if not forceRuleEval and IsWorldMapOpen() then
        return next(TrackedHudMarkers) ~= nil
    end
    RuleEvalTickCounter = RuleEvalTickCounter + 1
    local evalRules = forceRuleEval or ((RuleEvalTickCounter % 2) == 0)
    if evalRules then
        pcall(SampleRulePlayerContext)
    end
    local anyValid = false
    for addr, cached in pairs(TrackedHudMarkers) do
        local marker = cached and cached.Widget or nil
        if not marker or not marker:IsValid() then
            TrackedHudMarkers[addr] = nil
        else
            anyValid = true
            if evalRules then
                pcall(EvaluateSingleMarkerRule, cached, marker)
            end
            local nameW = cached.NameWidget
            if nameW and nameW:IsValid() then
                pcall(SyncSingleOffscreenMarker, cached, marker, nameW)
            end
        end
    end
    return anyValid
end

EvaluateAllMarkerRulesNow = function()
    pcall(SyncAllOffscreenNameWidgets, true)
end

local function TickOffscreenLabels()
    local ok, keep = pcall(SyncAllOffscreenNameWidgets, false)
    if ok and keep then
        ExecuteInGameThreadWithDelay(100, TickOffscreenLabels)
    else
        OffscreenLabelLoopActive = false
    end
end

local function EnsureOffscreenLabelLoop()
    if OffscreenLabelLoopActive then return end
    OffscreenLabelLoopActive = true
    ExecuteInGameThreadWithDelay(100, TickOffscreenLabels)
end

local function ApplyStylingToBuiltinHudMarker(marker, forceRestyle)
    if not Core.IsValidObj(marker) then return end
    if not forceRestyle and IsWorldMapOpen() then return end
    local addr = marker:GetAddress()
    local cached = TrackedHudMarkers[addr]
    local mName = (cached and IsValidMarkerLabel(cached.Name) and cached.Name) or nil
    if not mName then
        mName = ResolveHudMarkerName(marker)
    end
    -- Never customize or hide warp jump destination markers (high-priority immediate action markers)
    if IsWarpJumpMarker(marker, mName) then
        TrackedHudMarkers[addr] = nil
        return
    end
    if cached then
        cached.Widget = marker
        if IsValidMarkerLabel(mName) then cached.Name = mName end
    else
        TrackedHudMarkers[addr] = { Widget = marker, Name = IsValidMarkerLabel(mName) and mName or nil }
        cached = TrackedHudMarkers[addr]
    end

    -- If name wasn't populated yet (e.g. asteroid MarkerContentWidget:SetHUDActor runs right after Construct),
    -- schedule ONE delayed retry so "Nickel Ore Asteroid" is picked up once DisplayNameText is populated!
    if not IsValidMarkerLabel(mName) then
        if not cached.RetryScheduled then
            cached.RetryScheduled = true
            ExecuteInGameThreadWithDelay(180, function()
                if Core.IsValidObj(marker) then
                    pcall(ApplyStylingToBuiltinHudMarker, marker)
                end
            end)
        end
        return
    end

    -- 1. Skip asteroid markers for card tinting & name labels, but STILL ensure rule loop tracks them!
    if IsAsteroidMarker(marker, mName) then
        EnsureOffscreenLabelLoop()
        if cached.HiddenByRule == true then pcall(marker.SetVisibility, marker, 1) end
        return
    end
    if cached.HiddenByRule == true then
        pcall(marker.SetVisibility, marker, 1)
    end

    -- 1a. Apply custom colour to arrow AND on-screen card ONCE (or when colour changes)
    local customCol = (cached and cached.CustomColor) or State.colors[mName] or nil
    if customCol then
        local colKey = string.format("%.3f,%.3f,%.3f", customCol.R or 0, customCol.G or 0, customCol.B or 0)
        if forceRestyle or cached.StyledColorKey ~= colKey then
            cached.StyledColorKey = colKey
            local lc = MakeLinearColor(customCol, 1.0)
            pcall(function()
                if marker["Set Colour"] then
                    marker["Set Colour"](marker, lc)
                end
                marker.Colour = lc
                if Core.IsValidObj(marker.OffscreenIndicator) and marker.OffscreenIndicator.SetColorAndOpacity then
                    marker.OffscreenIndicator:SetColorAndOpacity(lc)
                end
                local mcw = marker.MarkerContentWidget
                if Core.IsValidObj(mcw) then
                    TintMarkerContentCard(mcw, customCol)
                end
            end)
        end
    end

    -- 1b. For our custom waypoints & live player markers, replace "Unspecified" on the native on-screen card ONCE (or when renamed)!
    if cached and cached.IsCustom and cached.CardNameApplied ~= mName and Core.IsValidObj(marker.MarkerContentWidget) then
        cached.CardNameApplied = mName
        pcall(SetContentWidgetName, marker.MarkerContentWidget, mName)
    end

    -- 2. Dedicated sibling NameText widget next to DistanceText so SetDistance can NEVER overwrite it!
    pcall(function()
        if not Core.IsValidObj(marker.DistanceText) then return end
        local dt = marker.DistanceText
        local nameW = cached.NameWidget
        if not Core.IsValidObj(nameW) then
            local pc = Core.GetLocalPlayerController()
            local parent = dt.GetParent and dt:GetParent() or nil
            if Core.IsValidObj(pc) and Core.IsValidObj(parent) then
                local pCls = SafeStr(parent:GetClass():GetFName())
                local w = Core.CreateUserWidget(PATHS.WBPTextClass, marker, pc)
                if Core.IsValidObj(w) then
                    w:SetVisibility(3) -- HitTestInvisible
                    if w.SetSize then w:SetSize(11) end
                    if pCls == "VerticalBox" and parent.AddChildToVerticalBox then
                        local s = parent:AddChildToVerticalBox(w)
                        if Core.IsValidObj(s) then pcall(function() s:SetHorizontalAlignment(2) end) end
                    elseif pCls == "CanvasPanel" and parent.AddChildToCanvas then
                        local s = parent:AddChildToCanvas(w)
                        if Core.IsValidObj(s) and Core.IsValidObj(dt.Slot) then
                            pcall(function()
                                if dt.Slot.GetAnchors then s:SetAnchors(dt.Slot:GetAnchors()) end
                                if dt.Slot.GetAlignment then s:SetAlignment(dt.Slot:GetAlignment()) end
                                s:SetAutoSize(true)
                            end)
                        end
                    elseif pCls == "Overlay" and parent.AddChildToOverlay then
                        local s = parent:AddChildToOverlay(w)
                        if Core.IsValidObj(s) then
                            pcall(function()
                                s:SetHorizontalAlignment(2)
                                s:SetVerticalAlignment(2)
                                s:SetPadding({ Left = 0.0, Top = 0.0, Right = 0.0, Bottom = 0.0 })
                            end)
                        end
                    elseif parent.AddChild then
                        parent:AddChild(w)
                    end
                    cached.NameWidget = w
                    cached.NameParentCls = pCls
                    nameW = w
                    Core.Log("[BetterMapMarkers] Attached NameWidget to DistanceText parent=" .. pCls .. " for '" .. tostring(mName) .. "'")
                end
            end
        end

        if Core.IsValidObj(nameW) then
            EnsureOffscreenLabelLoop()
            if cached.LastNameText ~= mName then
                cached.LastNameText = mName
                SetWidgetTextSafe(nameW, mName)
            end
            if marker.OnScreen == false then
                nameW:SetVisibility(3) -- HitTestInvisible
                -- Offset AWAY from the arrow so NameWidget NEVER overlaps OffscreenIndicator at any 360-deg angle!
                if dt.RenderTransform and dt.RenderTransform.Translation and nameW.SetRenderTranslation then
                    local tr = dt.RenderTransform.Translation
                    if type(tr.X) == "number" and type(tr.Y) == "number" then
                        local dy = (tr.Y < 0.0) and -16.0 or 16.0
                        nameW:SetRenderTranslation({ X = tr.X, Y = tr.Y + dy })
                    end
                elseif cached.NameParentCls == "CanvasPanel" and Core.IsValidObj(dt.Slot) and Core.IsValidObj(nameW.Slot) then
                    local okPos, pos = pcall(function() return dt.Slot:GetPosition() end)
                    if okPos and pos and type(pos.X) == "number" and type(pos.Y) == "number" then
                        local dy = (pos.Y < 0.0) and -16.0 or 16.0
                        nameW.Slot:SetPosition({ X = pos.X, Y = pos.Y + dy })
                    end
                end
            else
                nameW:SetVisibility(1) -- Collapsed when on-screen (on-screen overlay already displays the name!)
            end
        end
    end)
end

RefreshAllBuiltinHudMarkers = function()
    local okAll, list = pcall(FindAllOf, "WBP_HUDMarker_C")
    if okAll and list then
        for _, m in ipairs(list) do
            if Core.IsValidObj(m) then
                pcall(ApplyStylingToBuiltinHudMarker, m, true)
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
-- (c) & (d) ACTUAL Native HUD Marker System (WBP_HUDMarkerManager_C + BP_PinnedHUDActor_C)
-- 100% Save-Safe: transient client-only actors destroyed on toggle-off / OnMapLoad.
--------------------------------------------------------------------------------

local ActiveNativeMarkers = {} -- key -> { Actor, Marker, Name, Color, IsPlayer, PlayerName }
local PlayerTrackerPollActive = false

local function GetActiveHudMarkerManager()
    local okM, mgrList = pcall(FindAllOf, "WBP_HUDMarkerManager_C")
    if okM and mgrList then
        for _, mgr in ipairs(mgrList) do
            if Core.IsValidObj(mgr) and Core.IsValidObj(mgr.CanvasPanel) then
                DumpClassSchemaOnce("WBP_HUDMarkerManager", mgr:GetClass())
                return mgr
            end
        end
    end
    return nil
end

local function SpawnTransientPinActor(pc, x, y, z)
    if not Core.IsValidObj(pc) then return nil end
    local gs = Core.GetCDO(PATHS.GameplayStaticsCDO)
    if not Core.IsValidObj(gs) then
        Core.Log("[BetterMapMarkers] SpawnTransientPinActor: GameplayStatics CDO not found")
        return nil
    end
    local cls = StaticFindObject(PATHS.PinnedHUDActorClass)
    if not Core.IsValidObj(cls) and LoadAsset then
        pcall(function() cls = LoadAsset(PATHS.PinnedHUDActorClass) end)
    end
    if not Core.IsValidObj(cls) then
        cls = StaticFindObject(PATHS.ActorClass)
    end
    if not Core.IsValidObj(cls) then
        Core.Log("[BetterMapMarkers] SpawnTransientPinActor: BP_PinnedHUDActor_C class not found")
        return nil
    end

    local xf = {
        Rotation    = { X = 0.0, Y = 0.0, Z = 0.0, W = 1.0 },
        Translation = { X = tonumber(x) or 0.0, Y = tonumber(y) or 0.0, Z = tonumber(z) or 0.0 },
        Scale3D     = { X = 1.0, Y = 1.0, Z = 1.0 },
    }
    local spawned = nil
    -- UE5.4+ BeginDeferredActorSpawnFromClass takes 6 args AND FinishSpawningActor takes 3 args (TransformScaleMethod = 0)!
    local ok6, err6 = pcall(function()
        local a = gs:BeginDeferredActorSpawnFromClass(pc, cls, xf, 1, nil, 0)
        if Core.IsValidObj(a) then
            gs:FinishSpawningActor(a, xf, 0)
            spawned = a
        end
    end)
    if not Core.IsValidObj(spawned) then
        local ok5, err5 = pcall(function()
            local a = gs:BeginDeferredActorSpawnFromClass(pc, cls, xf, 1, nil, 0)
            if Core.IsValidObj(a) then
                gs:FinishSpawningActor(a, xf)
                spawned = a
            end
        end)
        if not Core.IsValidObj(spawned) then
            Core.Log(string.format("[BetterMapMarkers] SpawnTransientPinActor failed: ok6=%s(%s) ok5=%s(%s)",
                tostring(ok6), tostring(err6), tostring(ok5), tostring(err5)))
        end
    end
    return spawned
end

local function SetActorNameProperties(actor, displayName)
    if not Core.IsValidObj(actor) then return end
    pcall(function()
        local cls = actor:GetClass()
        if cls and cls.ForEachProperty then
            cls:ForEachProperty(function(prop)
                local pn = SafeStr(prop:GetFName())
                local pt = SafeStr(prop:GetClass():GetFName())
                local low = pn:lower()
                if low:find("name", 1, true) or low:find("title", 1, true) or low:find("label", 1, true) or low:find("text", 1, true) then
                    if pt == "TextProperty" then
                        pcall(function() actor[pn] = Core.MakeText(displayName) end)
                    elseif pt == "StrProperty" then
                        pcall(function() actor[pn] = displayName end)
                    end
                end
            end)
        end
    end)
end

local function SetContentWidgetName(mcw, displayName)
    if not Core.IsValidObj(mcw) or not displayName or displayName == "" then return end
    DumpClassSchemaOnce("MarkerContentWidget", mcw:GetClass())
    pcall(function()
        local setAny = false
        -- 1. Direct property reflection on MarkerContentWidget (WBP_Marker_DefaultPin_C / WBP_HUDMarkerContent_C):
        --    replaces any WBP_Text_C / TextBlock child property showing "Unspecified" (or named Title/Name/Label/Header)!
        local cls = mcw:GetClass()
        if Core.IsValidObj(cls) and cls.ForEachProperty then
            cls:ForEachProperty(function(prop)
                local pn = SafeStr(prop:GetFName())
                local pt = SafeStr(prop:GetClass():GetFName())
                local low = pn:lower()
                if low:find("dist", 1, true) then return end
                if pt == "ObjectProperty" then
                    local okV, v = pcall(function() return mcw[pn] end)
                    if okV and Core.IsValidObj(v) then
                        local cur = ExtractTextFromWBPText(v)
                        if cur:lower() == "unspecified"
                           or (cur ~= "" and not cur:match("^%d+%.?%d*%s*[kKmM]+$") and (low:find("title", 1, true) or low:find("name", 1, true) or low:find("label", 1, true) or low:find("header", 1, true) or low:find("text", 1, true))) then
                            if SetWidgetTextSafe(v, displayName) then setAny = true end
                        end
                    end
                elseif pt == "TextProperty" and (low:find("title", 1, true) or low:find("name", 1, true) or low:find("label", 1, true)) then
                    pcall(function() mcw[pn] = Core.MakeText(displayName) end)
                elseif pt == "StrProperty" and (low:find("title", 1, true) or low:find("name", 1, true) or low:find("label", 1, true)) then
                    pcall(function() mcw[pn] = displayName end)
                end
            end)
        end

        -- 2. Tree walk fallback (checks both WidgetTree.RootWidget and GetRootWidget)
        if not setAny then
            local function walkAndSet(w, depth)
                if setAny or depth > 6 or not Core.IsValidObj(w) then return end
                local txt = ExtractTextFromWBPText(w)
                if txt ~= "" and not txt:match("^%d+%.?%d*%s*[kKmM]+$") then
                    if SetWidgetTextSafe(w, displayName) then setAny = true end
                    return
                end
                if Core.IsValidObj(w.WidgetTree) and Core.IsValidObj(w.WidgetTree.RootWidget) then
                    walkAndSet(w.WidgetTree.RootWidget, depth + 1)
                end
                if w.GetRootWidget then
                    local okR, rw = pcall(function() return w:GetRootWidget() end)
                    if okR and Core.IsValidObj(rw) then walkAndSet(rw, depth + 1) end
                end
                if w.GetChildrenCount and w.GetChildAt then
                    local okN, n = pcall(function() return tonumber(w:GetChildrenCount()) or 0 end)
                    if okN and n > 0 then
                        for i = 0, math.min(n, 24) - 1 do
                            local okC, child = pcall(function() return w:GetChildAt(i) end)
                            if okC and Core.IsValidObj(child) then walkAndSet(child, depth + 1) end
                        end
                    end
                end
            end
            walkAndSet(mcw, 0)
        end
    end)
end

local function CreateNativeMarkerInManager(mgr, actor, displayName, rgb)
    if not (Core.IsValidObj(mgr) and Core.IsValidObj(actor)) then return nil end

    -- Configure BP_PinnedHUDActor_C native DisplayName and Solar System
    pcall(function()
        actor.DisplayName = Core.MakeText(displayName)
        local pc = Core.GetLocalPlayerController()
        if Core.IsValidObj(pc) and Core.IsValidObj(pc.PlayerObject) and pc.PlayerObject.GetSolarSystem then
            local ss = pc.PlayerObject:GetSolarSystem()
            if Core.IsValidObj(ss) then actor["Solar System"] = ss end
        end
    end)

    -- Snapshot existing WBP_HUDMarker_C instances (and grab a built-in pinned marker's exact LifetimeEnd for reference!)
    local before = {}
    local builtinLifetimeEnd = 0.0
    local okB, listB = pcall(FindAllOf, "WBP_HUDMarker_C")
    if okB and listB then
        for _, w in ipairs(listB) do
            if Core.IsValidObj(w) then
                before[w:GetAddress()] = true
                local le = tonumber(w.LifetimeEnd)
                if le ~= nil then builtinLifetimeEnd = le end
            end
        end
    end

    local lc = MakeLinearColor(rgb, 1.0)
    local created = nil

    -- Call Main Sequence's exact native WBP_HUDMarkerManager_C:ShowHUDMarker(HUD Marker Actor, Lifetime)
    -- CRITICAL: Lifetime = 0.0 means infinite! Passing -1.0 set LifetimeEnd = GameTime - 1s, causing immediate destruction on next Tick!
    pcall(function()
        if mgr.ShowHUDMarker then
            mgr:ShowHUDMarker(actor, 0.0)
        elseif mgr.CreateHUDMarker then
            local outWidget = {}
            mgr:CreateHUDMarker(actor, 0.0, outWidget)
            if Core.IsValidObj(outWidget.Widget) then created = outWidget.Widget end
        end
    end)

    -- Identify the newly spawned WBP_HUDMarker_C
    if not Core.IsValidObj(created) then
        local okA, listA = pcall(FindAllOf, "WBP_HUDMarker_C")
        if okA and listA then
            for _, w in ipairs(listA) do
                if Core.IsValidObj(w) and not before[w:GetAddress()] then
                    created = w
                    break
                end
            end
        end
    end

    if Core.IsValidObj(created) then
        local addr = created:GetAddress()
        -- Preserve any NameWidget already attached during Construct so we NEVER create a duplicate name label!
        local existing = TrackedHudMarkers[addr] or {}
        existing.Widget = created
        existing.Name = displayName
        existing.CustomColor = rgb
        existing.IsCustom = true
        TrackedHudMarkers[addr] = existing
        pcall(function()
            if created["Set Lifetime"] then created["Set Lifetime"](created, 0.0) end
            created.LifetimeEnd = builtinLifetimeEnd
            if created["Set Colour"] then created["Set Colour"](created, lc) end
            created.Colour = lc
            if Core.IsValidObj(created.MarkerContentWidget) then
                SetContentWidgetName(created.MarkerContentWidget, displayName)
            end
        end)
        pcall(ApplyStylingToBuiltinHudMarker, created)
        Core.Log(string.format("[BetterMapMarkers] Spawned NATIVE WBP_HUDMarker_C via ShowHUDMarker for '%s' (lifetimeEnd=%.1f)",
            tostring(displayName), tonumber(created.LifetimeEnd) or 0))
    else
        Core.Log(string.format("[BetterMapMarkers] Warning: ShowHUDMarker did not produce a WBP_HUDMarker_C for '%s'", tostring(displayName)))
    end

    return created
end

local function DestroySingleNativeMarker(key, mgr)
    local entry = ActiveNativeMarkers[key]
    if not entry then return end
    ActiveNativeMarkers[key] = nil
    pcall(function()
        if Core.IsValidObj(entry.Marker) then
            TrackedHudMarkers[entry.Marker:GetAddress()] = nil
            if Core.IsValidObj(entry.Marker.DistanceText) then
                TrackedDistanceTexts[entry.Marker.DistanceText:GetAddress()] = nil
            end
        end
        -- Verified schema: DestroyHUDMarker(Actor:ObjectProperty) takes the actor!
        if Core.IsValidObj(mgr) and mgr.DestroyHUDMarker and Core.IsValidObj(entry.Actor) then
            mgr:DestroyHUDMarker(entry.Actor)
        elseif Core.IsValidObj(entry.Marker) and entry.Marker.RemoveFromParent then
            entry.Marker:RemoveFromParent()
        end
        if Core.IsValidObj(entry.Actor) and entry.Actor.K2_DestroyActor then
            entry.Actor:K2_DestroyActor()
        end
    end)
end

local function DestroyHudOverlay()
    local mgr = GetActiveHudMarkerManager()
    local keys = {}
    for k in pairs(ActiveNativeMarkers) do keys[#keys + 1] = k end
    for _, k in ipairs(keys) do
        DestroySingleNativeMarker(k, mgr)
    end
    ActiveNativeMarkers = {}
    PlayerTrackerPollActive = false
end

local function AnyPlayerMarkerEnabled()
    for _, en in pairs(State.playerEnabled) do
        if en == true then return true end
    end
    return false
end

local LastPlayerSnapshotFallbackTime = 0.0

local function UpdateTrackedPlayerActorPositions()
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return false end
    local anyActive = false
    local needSnapshot = false
    for _, entry in pairs(ActiveNativeMarkers) do
        if entry and entry.IsPlayer and Core.IsValidObj(entry.Actor) then
            anyActive = true
            -- Fast path: read cached PlayerActor directly with ZERO FindAllOf scans!
            if Core.IsValidObj(entry.PlayerActor) and entry.PlayerActor.K2_GetActorLocation then
                pcall(function()
                    local loc = entry.PlayerActor:K2_GetActorLocation()
                    if loc and type(loc.X) == "number" then
                        entry.Actor:K2_SetActorLocation(loc, false, {}, false)
                    end
                end)
            else
                needSnapshot = true
            end
        end
    end
    -- For offline / out-of-relevancy players (no replicated Actor), re-query snapshot at most once every 15s
    -- (StationData.GetAllPlayersInfo has a 2s TTL with 4x FindAllOf scans, which caused periodic 120->80 FPS dips!)
    if needSnapshot then
        local now = os.clock()
        if (now - LastPlayerSnapshotFallbackTime) >= 15.0 then
            LastPlayerSnapshotFallbackTime = now
            local players = StationData.GetAllPlayersInfo and StationData.GetAllPlayersInfo(pc, false) or {}
            local byName = {}
            for _, pl in ipairs(players) do
                local pName = pl and (pl.Name or pl.name) or nil
                local isLoc = pl and (pl.IsLocal == true or pl.isLocal == true) or false
                if pName and not isLoc then byName[pName] = pl end
            end
            for _, entry in pairs(ActiveNativeMarkers) do
                if entry and entry.IsPlayer and Core.IsValidObj(entry.Actor) and not Core.IsValidObj(entry.PlayerActor) then
                    local pl = byName[entry.PlayerName]
                    if pl then
                        if Core.IsValidObj(pl.Actor) then entry.PlayerActor = pl.Actor end
                        local px, py, pz = pl.X or pl.x, pl.Y or pl.y, pl.Z or pl.z
                        if type(px) == "number" and type(py) == "number" and type(pz) == "number" then
                            pcall(function()
                                entry.Actor:K2_SetActorLocation({ X = px, Y = py, Z = pz }, false, {}, false)
                            end)
                        end
                    end
                end
            end
        end
    end
    return anyActive and AnyPlayerMarkerEnabled()
end

EnsureHudOverlay = function()
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end
    local mgr = GetActiveHudMarkerManager()
    if not Core.IsValidObj(mgr) then return end

    -- Build desired set of native custom markers (custom waypoints + enabled other players)
    local desired = {}
    for _, wp in ipairs(State.waypoints) do
        if wp.enabled ~= false then
            desired["wp:" .. tostring(wp.id)] = {
                name = wp.name, x = wp.x, y = wp.y, z = wp.z,
                color = wp.color or DEFAULT_WP_COLOR, isPlayer = false, wpRef = wp,
            }
        end
    end

    if AnyPlayerMarkerEnabled() then
        local players = StationData.GetAllPlayersInfo and StationData.GetAllPlayersInfo(pc, false) or {}
        for _, pl in ipairs(players) do
            local pName = pl and (pl.Name or pl.name) or nil
            local isLoc = pl and (pl.IsLocal == true or pl.isLocal == true) or false
            local px = pl and (pl.X or pl.x) or nil
            local py = pl and (pl.Y or pl.y) or nil
            local pz = pl and (pl.Z or pl.z) or nil
            if pName and not isLoc and State.playerEnabled[pName] == true then
                if type(px) == "number" and type(py) == "number" and type(pz) == "number" then
                    desired["pl:" .. pName] = {
                        name = pName, x = px, y = py, z = pz,
                        color = GetMarkerColor("player:" .. pName, DEFAULT_PLAYER_COLOR),
                        isPlayer = true, playerName = pName, playerActor = pl.Actor,
                    }
                end
            end
        end
    end

    -- Destroy any active markers no longer desired
    local toRemove = {}
    for k in pairs(ActiveNativeMarkers) do
        if not desired[k] then toRemove[#toRemove + 1] = k end
    end
    for _, k in ipairs(toRemove) do
        DestroySingleNativeMarker(k, mgr)
    end

    -- Spawn or update desired native markers
    for k, spec in pairs(desired) do
        local existing = ActiveNativeMarkers[k]
        if existing and Core.IsValidObj(existing.Actor) and Core.IsValidObj(existing.Marker) then
            existing.Name = spec.name
            existing.Color = spec.color
            if Core.IsValidObj(spec.playerActor) then existing.PlayerActor = spec.playerActor end
            local addr = existing.Marker:GetAddress()
            -- Preserve NameWidget on existing TrackedHudMarkers entry!
            local th = TrackedHudMarkers[addr] or {}
            th.Widget = existing.Marker
            th.Name = spec.name
            th.CustomColor = spec.color
            th.IsCustom = true
            th.IsPlayer = spec.isPlayer
            th.WaypointRef = spec.wpRef
            TrackedHudMarkers[addr] = th
            pcall(function()
                if Core.IsValidObj(existing.Marker.MarkerContentWidget) then
                    SetContentWidgetName(existing.Marker.MarkerContentWidget, spec.name)
                end
                ApplyStylingToBuiltinHudMarker(existing.Marker, true)
            end)
        else
            if existing then DestroySingleNativeMarker(k, mgr) end
            local actor = SpawnTransientPinActor(pc, spec.x, spec.y, spec.z)
            if Core.IsValidObj(actor) then
                SetActorNameProperties(actor, spec.name)
                local markerW = CreateNativeMarkerInManager(mgr, actor, spec.name, spec.color)
                if Core.IsValidObj(markerW) then
                    local th = TrackedHudMarkers[markerW:GetAddress()]
                    if th then
                        th.IsPlayer = spec.isPlayer
                        th.WaypointRef = spec.wpRef
                    end
                    ActiveNativeMarkers[k] = {
                        Actor       = actor,
                        Marker      = markerW,
                        Name        = spec.name,
                        Color       = spec.color,
                        IsPlayer    = spec.isPlayer,
                        PlayerName  = spec.playerName,
                        PlayerActor = spec.playerActor,
                    }
                else
                    pcall(function() actor:K2_DestroyActor() end)
                end
            end
        end
    end
    if EvaluateAllMarkerRulesNow then pcall(EvaluateAllMarkerRulesNow) end

    -- Start lightweight 500ms position updater only if any live player marker is active (uses cached PlayerActor, zero FindAllOf!)
    if AnyPlayerMarkerEnabled() and not PlayerTrackerPollActive then
        PlayerTrackerPollActive = true
        local function TickPlayers()
            local ok, keep = pcall(UpdateTrackedPlayerActorPositions)
            if ok and keep then
                ExecuteInGameThreadWithDelay(500, TickPlayers)
            else
                PlayerTrackerPollActive = false
            end
        end
        ExecuteInGameThreadWithDelay(500, TickPlayers)
    end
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
        if not (okP and poiList) then return end
        for _, poi in ipairs(poiList) do
            if Core.IsValidObj(poi) and Core.IsValidObj(poi.MapPawn) then
                local mp = poi.MapPawn
                local scale = 0.01 -- Default Sector scale (verified from MapView:GetCurrentScale() = 0.01)
                pcall(function()
                    if Core.IsValidObj(mp.MapView) and mp.MapView.GetCurrentScale then
                        local s = tonumber(mp.MapView:GetCurrentScale())
                        if s and s > 0 then scale = s end
                    end
                end)

                local targetWX, targetWY, targetWZ = tonumber(wx) or 0.0, tonumber(wy) or 0.0, tonumber(wz) or 0.0
                local mapX, mapY, mapZ = targetWX * scale, targetWY * scale, targetWZ * scale
                local calibrated = false

                -- Calibrate Sector map origin (subtracting CenterChunk!) using any BP_MapActorBase_C whose
                -- SimulationObject has a real world location: W_map = S_map + (W_world - S_world) * scale!
                pcall(function()
                    local okMA, mapActors = pcall(FindAllOf, "BP_MapActorBase_C")
                    if okMA and mapActors then
                        for _, ma in ipairs(mapActors) do
                            if Core.IsValidObj(ma) and ma.K2_GetActorLocation and ma.GetSimulationObject then
                                local sim = ma:GetSimulationObject()
                                if Core.IsValidObj(sim) then
                                    local sWorld = nil
                                    if sim.GetWorldLocation then
                                        sWorld = sim:GetWorldLocation()
                                    elseif sim.K2_GetActorLocation then
                                        sWorld = sim:K2_GetActorLocation()
                                    end
                                    if sWorld and type(sWorld.X) == "number" and (math.abs(sWorld.X) > 100.0 or math.abs(sWorld.Y) > 100.0) then
                                        local sMap = ma:K2_GetActorLocation()
                                        if sMap and type(sMap.X) == "number" then
                                            mapX = sMap.X + (targetWX - sWorld.X) * scale
                                            mapY = sMap.Y + (targetWY - sWorld.Y) * scale
                                            mapZ = sMap.Z + (targetWZ - sWorld.Z) * scale
                                            calibrated = true
                                            break
                                        end
                                    end
                                end
                            end
                        end
                    end
                end)

                local mv = mp.MapView
                local curLoc = mp.K2_GetActorLocation and mp:K2_GetActorLocation() or { X = 0, Y = 0, Z = 0 }

                -- Call C++ UDMSMapView::AddCameraOffset(FFPVector) with the EXACT delta in meters from curLoc / scale!
                -- (Avoids 2048m chunk wrap errors from comparing against CenterChunk/UnscaledOffset!)
                local vlInfo = "none"
                if Core.IsValidObj(mv) and mv.ViewLocation ~= nil and mv.AddCameraOffset then
                    local okAdd, errAdd = pcall(function()
                        local curWorldX = (curLoc.X or 0.0) / scale
                        local curWorldY = (curLoc.Y or 0.0) / scale
                        local curWorldZ = (curLoc.Z or 0.0) / scale
                        local dX = (targetWX - curWorldX) * 0.01
                        local dY = (targetWY - curWorldY) * 0.01
                        local dZ = (targetWZ - curWorldZ) * 0.01
                        local fpDelta = {
                            X = { Value = math.floor(dX * 65536.0 + 0.5) },
                            Y = { Value = math.floor(dY * 65536.0 + 0.5) },
                            Z = { Value = math.floor(dZ * 65536.0 + 0.5) },
                        }
                        mv:AddCameraOffset(fpDelta)
                        local afterX, afterY, afterZ = Core.GetFPVector(mv.ViewLocation)
                        vlInfo = string.format("delta=(%.1f,%.1f,%.1f) after=(%.1f,%.1f,%.1f)",
                            dX, dY, dZ, afterX, afterY, afterZ)
                    end)
                    if not okAdd then
                        vlInfo = "AddCameraOffset_err=" .. tostring(errAdd)
                    end
                end

                Core.Log(string.format("[BetterMapMarkers] MapNav: scale=%.6f curMap=(%.1f,%.1f,%.1f) targetMap=(%.1f,%.1f,%.1f) vl=%s",
                    scale, curLoc.X or 0, curLoc.Y or 0, curLoc.Z or 0, mapX, mapY, mapZ, vlInfo))

                -- Smoothly glide BP_MapPawn to targetMap
                pcall(function()
                    if mp.TargetCameraLocation ~= nil then
                        mp.TargetCameraLocation.X = mapX
                        mp.TargetCameraLocation.Y = mapY
                        mp.TargetCameraLocation.Z = mapZ
                    end
                    mp.UseCameraInterp = true
                end)
                return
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
        if info and info.Key == mKey then
            if Core.IsValidObj(info.IconImg) then
                pcall(function()
                    info.IconImg:SetColorAndOpacity(lc)
                    if info.IconImg.InvalidateLayoutAndVolatility then
                        info.IconImg:InvalidateLayoutAndVolatility()
                    end
                end)
            elseif Core.IsValidObj(info.SwatchFill) then
                pcall(function()
                    info.SwatchFill:SetBrushColor(lc)
                    if info.SwatchFill.InvalidateLayoutAndVolatility then
                        info.SwatchFill:InvalidateLayoutAndVolatility()
                    end
                end)
            end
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

    -- Never customize Warp Destination markers or asteroid/resource objects (class-based, never substring-matching user titles!)
    if titleStr:lower() == "warp destination" then
        return
    end
    if Core.IsValidObj(so) then
        local soClsLow = SafeStr(so:GetClass():GetFName()):lower()
        if soClsLow:find("asteroid", 1, true) or soClsLow:find("resource", 1, true)
            or soClsLow:find("jumptarget", 1, true) then
            return
        end
    end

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

    -- (2) For Player rows, collapse native WBP_CheckBox (so it NEVER calls ToggleHUDMarker / dumps players into User!)
    -- and inject our pixel-identical native-textured checkbox button right before the palette icon.
    if isPlayerRow then
        pcall(function()
            if Core.IsValidObj(entry.WBP_CheckBox) then entry.WBP_CheckBox:SetVisibility(1) end
        end)
        local pName = titleStr
        local chkBox = CreateNativeCheckboxButton(entry, pc, outer,
            function() return State.playerEnabled[pName] == true end,
            function()
                State.playerEnabled[pName] = not (State.playerEnabled[pName] == true)
                SaveStateToDisk()
                EnsureHudOverlay()
            end
        )
        if Core.IsValidObj(chkBox) then
            local cs = rowHBox:AddChildToHorizontalBox(chkBox)
            if Core.IsValidObj(cs) then
                pcall(function() cs:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }); cs:SetVerticalAlignment(2) end)
            end
        end
    end

    -- (a) Inject bordered native Edit icon button (T_UI_Edit, tinted to marker colour) right next to the checkbox
    local editTex = GetEditIconTexture()
    local swBox, swBtn, swImg = nil, nil, nil
    local onEditClick = function()
        local liveCol = GetMarkerColor(mKey, isPlayerRow and DEFAULT_PLAYER_COLOR or DEFAULT_COLOR)
        OpenMarkerEditDialog(mKey, titleStr, liveCol, function(rgb)
            UpdateAllSwatchesForKey(mKey, rgb)
        end)
    end
    if Core.IsValidObj(editTex) then
        swBox, swBtn, swImg = CreateNativeIconButton(entry, pc, outer, editTex, curCol, 32.0, onEditClick, "bg_hover")
    end
    if not Core.IsValidObj(swBox) then
        local swFill
        swBox, swBtn, swFill = CreateOverlayButton(entry, pc, outer, nil, MakeLinearColor(curCol, 1.0), 22.0, 22.0, onEditClick)
        if Core.IsValidObj(swBox) then
            local s = rowHBox:AddChildToHorizontalBox(swBox)
            if Core.IsValidObj(s) then
                pcall(function() s:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }); s:SetVerticalAlignment(2) end)
            end
            EnhancedEntries[addr] = { SwatchBtn = swBtn, SwatchFill = swFill, Key = mKey }
        end
    else
        local s = rowHBox:AddChildToHorizontalBox(swBox)
        if Core.IsValidObj(s) then
            pcall(function() s:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }); s:SetVerticalAlignment(2) end)
        end
        EnhancedEntries[addr] = { SwatchBtn = swBtn, IconImg = swImg, Key = mKey }
    end
end

local HeaderGearInjected = {} -- poiAddr -> gearBtn
local HeaderGearChecked  = {} -- poiAddr -> true (avoid re-walking non-"Map Markers" POI lists)
local ActiveHeaderGearBtn = nil
local MapHooksRegistered  = false
local PendingPanelRefresh = {} -- panelAddr -> true (coalesces burst RefreshList calls on map open)

local function InjectMapMarkersGearButton(pc)
    -- O(1) fast path: if our gear button is already alive in the Map Markers header, skip FindAllOf completely!
    if Core.IsValidObj(ActiveHeaderGearBtn) then return end
    local gearTex = GetGearIconTexture()
    if not Core.IsValidObj(gearTex) then return end
    local okP, poiList = pcall(FindAllOf, "WBP_MapPOIList_C")
    if not (okP and poiList) then return end
    for _, poi in ipairs(poiList) do
        if Core.IsValidObj(poi) then
            local pAddr = poi:GetAddress()
            if not HeaderGearChecked[pAddr] and not (HeaderGearInjected[pAddr] and Core.IsValidObj(HeaderGearInjected[pAddr])) then
                HeaderGearChecked[pAddr] = true
                -- Locate the "Map Markers" title text inside WBP_MapPOIList_C to place the gear icon at the top-right of its orange header bar
                local titleWidget = nil
                local visited = {}
                local function findHeaderTitle(w, depth)
                    if titleWidget or depth > 10 or not Core.IsValidObj(w) then return end
                    local a = w:GetAddress()
                    if visited[a] then return end
                    visited[a] = true
                    local txt = ExtractTextFromWBPText(w)
                    if txt:lower() == "map markers" then
                        titleWidget = w
                        return
                    end
                    if Core.IsValidObj(w.WidgetTree) and Core.IsValidObj(w.WidgetTree.RootWidget) then
                        findHeaderTitle(w.WidgetTree.RootWidget, depth + 1)
                    end
                    if w.GetRootWidget then
                        local okR, rw = pcall(function() return w:GetRootWidget() end)
                        if okR and Core.IsValidObj(rw) then findHeaderTitle(rw, depth + 1) end
                    end
                    if w.GetChildrenCount and w.GetChildAt then
                        local okN, n = pcall(function() return tonumber(w:GetChildrenCount()) or 0 end)
                        if okN and n > 0 then
                            for i = 0, math.min(n, 32) - 1 do
                                local okC, child = pcall(function() return w:GetChildAt(i) end)
                                if okC and Core.IsValidObj(child) then findHeaderTitle(child, depth + 1) end
                            end
                        end
                    end
                end
                pcall(findHeaderTitle, poi, 0)

                if Core.IsValidObj(titleWidget) and titleWidget.GetParent then
                    pcall(function()
                        local parent = titleWidget:GetParent()
                        if not Core.IsValidObj(parent) then return end
                        local pCls = SafeStr(parent:GetClass():GetFName())
                        local outer = Core.GetWidgetOuter(poi)
                        local gearBox, gearBtn = CreateNativeIconButton(poi, pc, outer, gearTex, BORDER_WHITE, 30.0, function()
                            OpenMarkerSettingsDialog()
                        end, "header_hover")
                        if not Core.IsValidObj(gearBox) then return end

                        if pCls == "HorizontalBox" and parent.AddChildToHorizontalBox then
                            if Core.IsValidObj(titleWidget.Slot) and titleWidget.Slot.SetSize then
                                pcall(function() titleWidget.Slot:SetSize({ SizeRule = 1, Value = 1.0 }) end)
                            end
                            local gs = parent:AddChildToHorizontalBox(gearBox)
                            if Core.IsValidObj(gs) then
                                pcall(function() gs:SetVerticalAlignment(2); gs:SetPadding({ Left = 4.0, Top = 0.0, Right = 6.0, Bottom = 0.0 }) end)
                            end
                            HeaderGearInjected[pAddr] = gearBtn
                            ActiveHeaderGearBtn = gearBtn
                        elseif pCls == "Overlay" and parent.AddChildToOverlay then
                            local gs = parent:AddChildToOverlay(gearBox)
                            if Core.IsValidObj(gs) then
                                pcall(function() gs:SetHorizontalAlignment(3); gs:SetVerticalAlignment(2); gs:SetPadding({ Left = 0.0, Top = 0.0, Right = 6.0, Bottom = 0.0 }) end)
                            end
                            HeaderGearInjected[pAddr] = gearBtn
                            ActiveHeaderGearBtn = gearBtn
                        elseif pCls == "CanvasPanel" and parent.AddChildToCanvas then
                            local gs = parent:AddChildToCanvas(gearBox)
                            if Core.IsValidObj(gs) then
                                pcall(function()
                                    gs:SetAnchors({ Minimum = { X = 1.0, Y = 0.5 }, Maximum = { X = 1.0, Y = 0.5 } })
                                    gs:SetAlignment({ X = 1.0, Y = 0.5 })
                                    gs:SetPosition({ X = -6.0, Y = 0.0 })
                                    gs:SetAutoSize(true)
                                end)
                            end
                            HeaderGearInjected[pAddr] = gearBtn
                            ActiveHeaderGearBtn = gearBtn
                        elseif pCls == "Border" and parent.AddChild then
                            local hBox = Core.CreateRawWidget(PATHS.HorizontalBoxClass, outer)
                            if Core.IsValidObj(hBox) then
                                titleWidget:RemoveFromParent()
                                local ts = hBox:AddChildToHorizontalBox(titleWidget)
                                if Core.IsValidObj(ts) then pcall(function() ts:SetSize({ SizeRule = 1, Value = 1.0 }); ts:SetVerticalAlignment(2) end) end
                                local gs = hBox:AddChildToHorizontalBox(gearBox)
                                if Core.IsValidObj(gs) then pcall(function() gs:SetVerticalAlignment(2); gs:SetPadding({ Left = 4.0, Top = 0.0, Right = 4.0, Bottom = 0.0 }) end) end
                                parent:AddChild(hBox)
                                HeaderGearInjected[pAddr] = gearBtn
                                ActiveHeaderGearBtn = gearBtn
                            end
                        end
                    end)
                end
            end
        end
    end
end

local function CollectMapObjectEntries(root, outList, visited, depth)
    if depth > 6 or not Core.IsValidObj(root) then return end
    local a = root:GetAddress()
    if visited[a] then return end
    visited[a] = true
    local clsName = ""
    pcall(function() clsName = SafeStr(root:GetClass():GetFName()) end)
    if clsName == "WBP_MapObjectEntry_C" then
        outList[#outList + 1] = root
        return
    end
    pcall(function()
        if Core.IsValidObj(root.WidgetTree) and Core.IsValidObj(root.WidgetTree.RootWidget) then
            CollectMapObjectEntries(root.WidgetTree.RootWidget, outList, visited, depth + 1)
        end
        if root.GetChildrenCount and root.GetChildAt then
            local n = tonumber(root:GetChildrenCount()) or 0
            for i = 0, math.min(n, 256) - 1 do
                local ch = root:GetChildAt(i)
                if Core.IsValidObj(ch) then
                    CollectMapObjectEntries(ch, outList, visited, depth + 1)
                end
            end
        end
    end)
end

local function EnhanceMapMarkersPanel(panel)
    if not Core.IsValidObj(panel) then return end
    -- Ensure WBP_MapObjectEntry_C RowClick & Delete hooks are registered ONCE per map load (not on every RefreshList!)
    if not MapHooksRegistered then
        MapHooksRegistered = true
        if Feature and Feature.RegisterHooks then pcall(Feature.RegisterHooks) end
    end
    local pc = Core.GetLocalPlayerController()
    if not Core.IsValidObj(pc) then return end
    pcall(InjectMapMarkersGearButton, pc)
    local container = panel.Container
    if not Core.IsValidObj(container) then return end

    -- 1. Walk panel.Container directly (ZERO FindAllOf UObject scans!) to enhance every built-in WBP_MapObjectEntry_C row
    local activeKeys = {}
    local nativeRowCount = 0
    local entries = {}
    CollectMapObjectEntries(container, entries, {}, 0)
    if #entries > 0 then
        for _, node in ipairs(entries) do
            if Core.IsValidObj(node) then
                local eAddr = node:GetAddress()
                if not CustomWaypointEntries[eAddr] then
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
                    local tStr = ExtractTextFromWBPText(node.TitleText)
                    if tStr ~= "" then
                        nativeRowCount = nativeRowCount + 1
                        activeKeys[isPlayerRow and ("player:" .. tStr) or tStr] = true
                    end
                    pcall(EnhanceMapObjectEntry, node, pc, isPlayerRow)
                end
            end
        end
    end

    -- Prune orphaned temporary marker colors & rules (e.g. deleted Abandoned Docks / temporary User pins) so JSON never grows indefinitely!
    if nativeRowCount > 0 then
        local pruned = false
        for k in pairs(State.colors) do
            if not activeKeys[k] and k:sub(1, 7) ~= "player:" then
                State.colors[k] = nil
                pruned = true
            end
        end
        for k in pairs(State.markerRules) do
            if not activeKeys[k] and k:sub(1, 7) ~= "player:" then
                State.markerRules[k] = nil
                pruned = true
            end
        end
        if pruned then SaveStateToDisk() end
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
        if tracked and Core.IsValidObj(tracked.CustomBox) and tracked.WpVersion == State.wpVersion then
            -- Re-attach existing CustomBox WITHOUT clearing or recreating any children!
            pcall(function() container:AddChild(tracked.CustomBox) end)
            return
        end
        if tracked and tracked.Buttons then
            for _, b in ipairs(tracked.Buttons) do Core.UnregisterWBPButtonClick(b) end
        end
        local cBox = Core.CreateRawWidget(PATHS.VerticalBoxClass, outer)
        if Core.IsValidObj(cBox) then
            pcall(function() container:AddChild(cBox) end)
            tracked = { Panel = panel, CustomBox = cBox, Buttons = {}, WpVersion = -1 }
            TrackedMapPanels[pAddr] = tracked
        end
    end

    if tracked and Core.IsValidObj(tracked.CustomBox) then
        if tracked.WpVersion == State.wpVersion then
            return -- Waypoints unchanged: zero widget destruction/recreation!
        end
        tracked.WpVersion = State.wpVersion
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
                    -- Collapse native WBP_CheckBox on Custom Waypoints so clicking toggles our waypoint directly without rerendering!
                    if Core.IsValidObj(entry.WBP_CheckBox) then entry.WBP_CheckBox:SetVisibility(1) end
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
                    -- Match Vanilla User row order: [Checkbox] [Trash] [Edit] so colored Edit is ALWAYS the rightmost column!
                    local delBtn = entry.DeleteButton
                    local delMoved = false
                    if Core.IsValidObj(delBtn) and delBtn.RemoveFromParent then
                        pcall(function()
                            delBtn:RemoveFromParent()
                            delMoved = true
                        end)
                    end

                    -- 1. Pixel-identical native-textured checkbox button
                    local chkBox, chkBtn = CreateNativeCheckboxButton(entry, pc, eOuter,
                        function() return wp.enabled ~= false end,
                        function()
                            wp.enabled = not (wp.enabled ~= false)
                            SaveStateToDisk()
                            EnsureHudOverlay()
                        end
                    )
                    if Core.IsValidObj(chkBox) then
                        tracked.Buttons[#tracked.Buttons + 1] = chkBtn
                        local cs = rowHBox:AddChildToHorizontalBox(chkBox)
                        if Core.IsValidObj(cs) then
                            pcall(function() cs:SetPadding({ Left = 4.0, Top = 2.0, Right = 4.0, Bottom = 2.0 }); cs:SetVerticalAlignment(2) end)
                        end
                    end

                    -- 2. Native Delete (trash) button between Checkbox and Edit (matching Vanilla User rows!)
                    if delMoved and Core.IsValidObj(delBtn) then
                        local ds = rowHBox:AddChildToHorizontalBox(delBtn)
                        if Core.IsValidObj(ds) then
                            pcall(function() ds:SetPadding({ Left = 2.0, Top = 2.0, Right = 2.0, Bottom = 2.0 }); ds:SetVerticalAlignment(2) end)
                        end
                    end

                    -- 3. Borderless native Edit (pencil) icon button with orange hover highlight on the far right
                    local editTex = GetEditIconTexture()
                    local editBox, editBtn = nil, nil
                    local onEditClick = function() OpenWaypointDialog(wp) end
                    if Core.IsValidObj(editTex) then
                        editBox, editBtn = CreateNativeIconButton(entry, pc, eOuter, editTex, wp.color or DEFAULT_WP_COLOR, 32.0, onEditClick, "bg_hover")
                    end
                    if not Core.IsValidObj(editBox) then
                        editBox, editBtn = CreateOverlayButton(entry, pc, eOuter, "E", MakeLinearColor(wp.color or DEFAULT_WP_COLOR, 0.90), 24.0, 24.0, onEditClick)
                    end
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
            if Core.IsValidObj(ActiveSettingsWin) then
                ExecuteInGameThread(CloseMarkerSettingsDialog)
            elseif Core.IsValidObj(ActivePaletteWin) then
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
            if Core.IsValidObj(ActiveSettingsWin) and wAddr == ActiveSettingsWin:GetAddress() then
                ExecuteInGameThreadWithDelay(10, CloseMarkerSettingsDialog)
            elseif Core.IsValidObj(ActivePaletteWin) and wAddr == ActivePaletteWin:GetAddress() then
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

    -- 3. Native WBP_MapMarkers_C:RefreshList (debounced per panel to coalesce map-open bursts into one pass!)
    Core.TryRegisterHook(
        "BMM_MapMarkers_RefreshList",
        "/Game/Blueprints/Widgets/Display/WBP_MapMarkers.WBP_MapMarkers_C:RefreshList",
        function(Context)
            local panel = Context:get()
            if not Core.IsValidObj(panel) then return end
            local pAddr = panel:GetAddress()
            if PendingPanelRefresh[pAddr] then return end
            PendingPanelRefresh[pAddr] = true
            ExecuteInGameThreadWithDelay(60, function()
                PendingPanelRefresh[pAddr] = nil
                if Core.IsValidObj(panel) then
                    pcall(EnhanceMapMarkersPanel, panel)
                end
            end)
        end
    )

    -- 3c. Hook native WBP_MapObjectEntry_C delete and row-click delegates for Custom Waypoint rows
    -- (Checkboxes for Players & Custom Waypoints use CreateNativeCheckboxButton directly so they never trigger ToggleHUDMarker!)
    Core.TryRegisterHook(
        "BMM_MapObjectEntry_Delete",
        "/Game/Blueprints/Widgets/HUDs/Map/WBP_MapObjectEntry.WBP_MapObjectEntry_C:BndEvt__WBP_MapObjectEntry_DeleteButton_K2Node_ComponentBoundEvent_2_OnButtonPressedEvent__DelegateSignature",
        function(Context)
            local entry = Context:get()
            if not Core.IsValidObj(entry) then return end
            local wp = CustomWaypointEntries[entry:GetAddress()]
            if not wp then
                -- Native temporary marker deleted (e.g. Abandoned Dock under User): remove its saved color & rules immediately!
                local titleStr = ExtractTextFromWBPText(entry.TitleText)
                if titleStr ~= "" and (State.colors[titleStr] ~= nil or State.markerRules[titleStr] ~= nil) then
                    ExecuteInGameThreadWithDelay(10, function()
                        State.colors[titleStr] = nil
                        State.markerRules[titleStr] = nil
                        SaveStateToDisk()
                    end)
                end
                return
            end
            ExecuteInGameThreadWithDelay(10, function()
                for i = #State.waypoints, 1, -1 do
                    if State.waypoints[i].id == wp.id then
                        table.remove(State.waypoints, i)
                        break
                    end
                end
                SaveStateToDisk()
                if EnsureHudOverlay then pcall(EnsureHudOverlay) end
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

    -- 3d. Dynamically hook WBP_Button_C hover/unhover events; check IsHovered() 15ms AFTER Slate updates hover state!
    pcall(function()
        local btnCls = StaticFindObject(PATHS.WBPButtonClass)
        if Core.IsValidObj(btnCls) and btnCls.ForEachFunction then
            btnCls:ForEachFunction(function(fn)
                local fnName = SafeStr(fn:GetFName())
                local low = fnName:lower()
                if not low:find("ubergraph", 1, true) and low:find("hover", 1, true) then
                    Core.TryRegisterHook(
                        "BMM_WBPBtn_Hover_" .. fnName,
                        PATHS.WBPButtonClass .. ":" .. fnName,
                        function(Context)
                            local w = Context:get()
                            if not Core.IsValidObj(w) then return end
                            local addr = w:GetAddress()
                            if not HoverBorderByButton[addr] then return end
                            ExecuteInGameThreadWithDelay(15, function()
                                if not Core.IsValidObj(w) or not HoverBorderByButton[addr] then return end
                                local isHov = false
                                pcall(function()
                                    if w.IsHovered and w:IsHovered() then isHov = true
                                    elseif Core.IsValidObj(w.Button) and w.Button.IsHovered and w.Button:IsHovered() then isHov = true end
                                end)
                                ApplyBorderHoverState(addr, isHov)
                            end)
                        end
                    )
                end
            end)
        end
    end)

    -- 3e. Sync native HUD markers immediately after closing the World Map (in case HUDMarkerManager was hidden while Map was open)
    Core.TryRegisterHook(
        "BMM_MapPawn_CloseMap",
        "/Game/Blueprints/Player/Map/BP_MapPawn.BP_MapPawn_C:CloseMap",
        function()
            ExecuteInGameThreadWithDelay(150, function()
                pcall(EnsureHudOverlay)
                pcall(RefreshAllBuiltinHudMarkers)
            end)
        end
    )

    -- 3f. Observe BP_MapPawn:SnapViewToObject once to log exact UDMSMapView.ViewLocation after native station click!
    Core.TryRegisterHook(
        "BMM_MapPawn_SnapViewToObject",
        "/Game/Blueprints/Player/Map/BP_MapPawn.BP_MapPawn_C:SnapViewToObject",
        function(Context)
            local mp = Context:get()
            if not Core.IsValidObj(mp) then return end
            ExecuteInGameThreadWithDelay(80, function()
                if not Core.IsValidObj(mp) then return end
                pcall(function()
                    local loc = mp:K2_GetActorLocation()
                    local tcl = mp.TargetCameraLocation
                    local vlStr = "nil"
                    if Core.IsValidObj(mp.MapView) and mp.MapView.ViewLocation ~= nil then
                        local vx, vy, vz = Core.GetFPVector(mp.MapView.ViewLocation)
                        vlStr = string.format("(%.1f,%.1f,%.1f)", vx, vy, vz)
                    end
                    Core.Log(string.format("[BetterMapMarkers] SnapViewToObject diag: actor=(%.1f,%.1f,%.1f) target=(%.1f,%.1f,%.1f) vl=%s interp=%s",
                        loc and loc.X or 0, loc and loc.Y or 0, loc and loc.Z or 0,
                        tcl and tcl.X or 0, tcl and tcl.Y or 0, tcl and tcl.Z or 0,
                        vlStr, tostring(mp.UseCameraInterp)))
                end)
            end)
        end
    )

    -- 4. Native WBP_HUDMarker_C hooks (ZERO per-frame hooks -> flat 120 FPS!):
    --    CRITICAL: SetOnScreen runs EVERY FRAME in Tick (with an internal == guard)!
    --    Hook UpdateOnScreen (ONLY fires when a marker actually transitions on/off-screen!) + Construct (once on spawn).
    for _, spec in ipairs({
        { "BMM_HUDMarker_UpdateOnScreen", "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarker.WBP_HUDMarker_C:UpdateOnScreen" },
        { "BMM_HUDMarker_Construct",      "/Game/Blueprints/Widgets/HUDs/WBP_HUDMarker.WBP_HUDMarker_C:Construct" },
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
                State.defaultDistance = "any"
                State.defaultEnvironment = "everywhere"
                State.colors = {}
                State.markerRules = {}
                State.playerEnabled = {}
                State.waypoints = {}
                State.nextWpId = 1
            end)
        end
    )
end

function Feature.OnMapLoad()
    CloseMarkerSettingsDialog()
    ClosePalettePopup()
    CloseWaypointDialog()
    DestroyHudOverlay()
    TrackedMapPanels = {}
    EnhancedEntries = {}
    HeaderGearInjected = {}
    HeaderGearChecked = {}
    ActiveHeaderGearBtn = nil
    MapHooksRegistered = false
    PendingPanelRefresh = {}
    TrackedHudMarkers = {}
    TrackedDistanceTexts = {}
    HoverBorderByButton = {}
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
    for addr, info in pairs(HoverBorderByButton) do
        if not info or not Core.IsValidObj(info.Btn) then HoverBorderByButton[addr] = nil end
    end
end

return Feature
