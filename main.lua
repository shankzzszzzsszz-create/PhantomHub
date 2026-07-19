local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Rayfield = loadstring(game:HttpGet('https://sirius.menu/rayfield'))()

local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- ─────────────────────────────────────────
-- Color Save/Load Helpers
-- ─────────────────────────────────────────

local ColorSaveFolder = "GameHub"
local ColorSaveFile   = "GameHub/ESPColors.json"

local function EnsureFolder()
    if not isfolder(ColorSaveFolder) then
        makefolder(ColorSaveFolder)
    end
end

local function SaveColors()
    EnsureFolder()
    local data = {
        BoxColor      = { Settings.BoxColor.R,    Settings.BoxColor.G,    Settings.BoxColor.B    },
        TracerColor   = { Settings.TracerColor.R, Settings.TracerColor.G, Settings.TracerColor.B },
        NameColor     = { Settings.NameColor.R,   Settings.NameColor.G,   Settings.NameColor.B   },
        HealthColor   = Settings.HealthColor and {
            Settings.HealthColor.R, Settings.HealthColor.G, Settings.HealthColor.B
        } or nil,
        BoxOpacity    = Settings.BoxOpacity,
        TracerOpacity = Settings.TracerOpacity,
    }
    writefile(ColorSaveFile, game:GetService("HttpService"):JSONEncode(data))
end

local function LoadColors()
    EnsureFolder()
    if not isfile(ColorSaveFile) then return end
    local ok, data = pcall(function()
        return game:GetService("HttpService"):JSONDecode(readfile(ColorSaveFile))
    end)
    if not ok or not data then return end
    if data.BoxColor      then Settings.BoxColor    = Color3.new(data.BoxColor[1],    data.BoxColor[2],    data.BoxColor[3])    end
    if data.TracerColor   then Settings.TracerColor = Color3.new(data.TracerColor[1], data.TracerColor[2], data.TracerColor[3]) end
    if data.NameColor     then Settings.NameColor   = Color3.new(data.NameColor[1],   data.NameColor[2],   data.NameColor[3])   end
    if data.HealthColor   then Settings.HealthColor = Color3.new(data.HealthColor[1], data.HealthColor[2], data.HealthColor[3]) end
    if data.BoxOpacity    then Settings.BoxOpacity    = data.BoxOpacity    end
    if data.TracerOpacity then Settings.TracerOpacity = data.TracerOpacity end
end

-- ─────────────────────────────────────────
-- Settings
-- ─────────────────────────────────────────

Settings = {
    Enabled      = false,
    Boxes        = true,
    Tracers      = true,
    Names        = true,
    Distance     = true,
    HealthBars   = true,
    HideTeam     = false,
    MaxDistance  = 1000,
    Thickness    = 2,
    TracerOrigin = "Bottom",
    BoxColor     = Color3.fromRGB(0, 170, 255),
    TracerColor  = Color3.fromRGB(255, 255, 255),
    NameColor    = Color3.fromRGB(255, 255, 255),
    HealthColor  = nil,
    BoxOpacity    = 1.0,
    TracerOpacity = 1.0,

    -- Aim Assist
    AimAssist           = false,
    AimStrength         = 1.0,
    AimFOV              = 150,
    AimPart             = "HumanoidRootPart",
    AimHoldOnly         = true,
    PrioritizeAttacker  = false,
    ShowFOVCircle       = true,
    FOVColor            = Color3.fromRGB(255, 255, 255),
    AutoShoot           = false,
    ShootCooldown       = 0.05,
    ShootThreshold      = 20,
}

LoadColors()

local HP_BAR_WIDTH  = 4
local HP_BAR_OFFSET = 4

-- ─────────────────────────────────────────
-- Drawing Management
-- ─────────────────────────────────────────

local ESP = {}

local function NewDrawing(kind, props)
    local d = Drawing.new(kind)
    for k, v in pairs(props) do d[k] = v end
    return d
end

local function CreateESP(player)
    if player == LocalPlayer then return end
    ESP[player] = {
        Box    = NewDrawing("Square", { Visible = false, Filled = false, Color = Settings.BoxColor,    Thickness = Settings.Thickness, Transparency = Settings.BoxOpacity }),
        Tracer = NewDrawing("Line",   { Visible = false,                 Color = Settings.TracerColor, Thickness = Settings.Thickness, Transparency = Settings.TracerOpacity }),
        Name   = NewDrawing("Text",   { Visible = false, Center = true,  Outline = true, Size = 14, Color = Settings.NameColor }),
        Dist   = NewDrawing("Text",   { Visible = false, Center = true,  Outline = true, Size = 12, Color = Color3.fromRGB(200, 200, 200) }),
        HpBg   = NewDrawing("Square", { Visible = false, Filled = true,  Color = Color3.fromRGB(0, 0, 0), Transparency = 0.5, Thickness = 1 }),
        HpBar  = NewDrawing("Square", { Visible = false, Filled = true,  Thickness = 1 }),
    }
end

local function RemoveESP(player)
    if not ESP[player] then return end
    for _, d in pairs(ESP[player]) do d:Remove() end
    ESP[player] = nil
end

local function HideESP(d)
    d.Box.Visible    = false
    d.Tracer.Visible = false
    d.Name.Visible   = false
    d.Dist.Visible   = false
    d.HpBg.Visible   = false
    d.HpBar.Visible  = false
end

for _, p in ipairs(Players:GetPlayers()) do CreateESP(p) end
Players.PlayerAdded:Connect(CreateESP)
Players.PlayerRemoving:Connect(RemoveESP)

-- ─────────────────────────────────────────
-- FOV Circle
-- ─────────────────────────────────────────

local FOVCircle = Drawing.new("Circle")
FOVCircle.Visible      = false
FOVCircle.Filled       = false
FOVCircle.Color        = Settings.FOVColor
FOVCircle.Thickness    = 1
FOVCircle.Transparency = 1
FOVCircle.NumSides     = 64
FOVCircle.Radius       = Settings.AimFOV

-- ─────────────────────────────────────────
-- Helpers
-- ─────────────────────────────────────────

local function IsEnemy(player)
    if not LocalPlayer.Team or not player.Team then return true end
    return player.Team ~= LocalPlayer.Team
end

local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude

local function HasLineOfSight(targetPart)
    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return false end
    losParams.FilterDescendantsInstances = { myChar }
    local dir    = targetPart.Position - myRoot.Position
    local result = workspace:Raycast(myRoot.Position, dir, losParams)
    if not result then return true end
    return result.Instance:IsDescendantOf(targetPart.Parent)
end

local function IsTargetAlive(part)
    if not part or not part.Parent then return false end
    local hum = part.Parent:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0
end

local function IsTargetOnScreen(part)
    if not part then return false end
    local _, onScreen = Camera:WorldToViewportPoint(part.Position)
    return onScreen
end

-- ─────────────────────────────────────────
-- Lock-On System
-- ─────────────────────────────────────────

local lockedTarget   = nil
local lastAttacker   = nil
local lastAttackTime = 0
local ATTACKER_TIMEOUT = 6

local function SetupDamageDetection()
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not hum then return end

    local prevHp = hum.Health

    hum:GetPropertyChangedSignal("Health"):Connect(function()
        local newHp = hum.Health
        if newHp >= prevHp then prevHp = newHp return end
        prevHp = newHp

        local myRoot = char:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end

        local best, bestDist = nil, math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p == LocalPlayer then continue end
            if not IsEnemy(p) then continue end
            local pChar = p.Character
            if not pChar then continue end
            local pRoot = pChar:FindFirstChild("HumanoidRootPart")
            local pHum  = pChar:FindFirstChildOfClass("Humanoid")
            if not pRoot or not pHum or pHum.Health <= 0 then continue end
            local d = (myRoot.Position - pRoot.Position).Magnitude
            if d < bestDist then
                best     = p
                bestDist = d
            end
        end

        if best then
            lastAttacker   = best
            lastAttackTime = tick()
            if Settings.PrioritizeAttacker then
                local aPart = best.Character and (
                    best.Character:FindFirstChild(Settings.AimPart)
                    or best.Character:FindFirstChild("HumanoidRootPart")
                )
                if aPart then lockedTarget = aPart end
            end
        end
    end)
end

LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.5)
    SetupDamageDetection()
    lockedTarget = nil
    lastAttacker = nil
end)

if LocalPlayer.Character then
    task.wait(0.5)
    SetupDamageDetection()
end

local function GetTarget()
    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    if not myRoot then return nil end

    if Settings.PrioritizeAttacker and lastAttacker and (tick() - lastAttackTime) < ATTACKER_TIMEOUT then
        local aChar = lastAttacker.Character
        if aChar then
            local aPart = aChar:FindFirstChild(Settings.AimPart) or aChar:FindFirstChild("HumanoidRootPart")
            if aPart and IsTargetAlive(aPart) and IsTargetOnScreen(aPart) and HasLineOfSight(aPart) then
                lockedTarget = aPart
                return lockedTarget
            end
        end
        lastAttacker = nil
    end

    if lockedTarget then
        if IsTargetAlive(lockedTarget) and IsTargetOnScreen(lockedTarget) and HasLineOfSight(lockedTarget) then
            return lockedTarget
        end
        lockedTarget = nil
    end

    local best, bestDist = nil, math.huge
    for _, player in ipairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        if not IsEnemy(player) then continue end
        local char = player.Character
        if not char then continue end
        local part = char:FindFirstChild(Settings.AimPart) or char:FindFirstChild("HumanoidRootPart")
        local hum  = char:FindFirstChildOfClass("Humanoid")
        if not part or not hum or hum.Health <= 0 then continue end
        if not IsTargetOnScreen(part) then continue end
        if not HasLineOfSight(part) then continue end
        local dist = (myRoot.Position - part.Position).Magnitude
        if dist < bestDist then
            best     = part
            bestDist = dist
        end
    end

    lockedTarget = best
    return lockedTarget
end

-- ─────────────────────────────────────────
-- Rayfield UI
-- ─────────────────────────────────────────

local Window = Rayfield:CreateWindow({
    Name            = "Phantom Hub",
    LoadingTitle    = "Phantom Hub",
    LoadingSubtitle = "by Jck",
    Theme           = "Default",
    ConfigurationSaving = {
        Enabled    = true,
        FolderName = "GameHub",
        FileName   = "Config"
    },
    KeySystem = false,
})

local VisualsTab  = Window:CreateTab("Visuals",    4483362458)
local AimTab      = Window:CreateTab("Aim Assist", 4483362458)
local ColorsTab   = Window:CreateTab("Colors",     4483362458)
local OpacityTab  = Window:CreateTab("Opacity",    4483362458)
local SettingsTab = Window:CreateTab("Settings",   4483362458)

-- ── ESP Toggles ──────────────────────────
VisualsTab:CreateSection("Toggles")

local toggles = {
    { "Enable ESP",     "Enabled",    "ESPEnabled"  },
    { "Boxes",          "Boxes",      "ESPBoxes"    },
    { "Tracers",        "Tracers",    "ESPTracers"  },
    { "Names",          "Names",      "ESPNames"    },
    { "Distance",       "Distance",   "ESPDistance" },
    { "Health Bars",    "HealthBars", "ESPHealth"   },
    { "Hide Teammates", "HideTeam",   "ESPHideTeam" },
}

for _, t in ipairs(toggles) do
    local label, key, flag = t[1], t[2], t[3]
    VisualsTab:CreateToggle({
        Name         = label,
        CurrentValue = key ~= "Enabled" and key ~= "HideTeam",
        Flag         = flag,
        Callback     = function(v)
            Settings[key] = v
            if key == "Enabled" and not v then
                for _, d in pairs(ESP) do HideESP(d) end
            end
        end,
    })
end

VisualsTab:CreateSection("Settings")

VisualsTab:CreateSlider({
    Name = "Max Distance", Range = {50, 2000}, Increment = 50,
    Suffix = " studs", CurrentValue = 1000, Flag = "ESPMaxDist",
    Callback = function(v) Settings.MaxDistance = v end,
})

VisualsTab:CreateSlider({
    Name = "Line Thickness", Range = {1, 5}, Increment = 1,
    CurrentValue = 2, Flag = "ESPThickness",
    Callback = function(v)
        Settings.Thickness = v
        for _, d in pairs(ESP) do
            d.Box.Thickness    = v
            d.Tracer.Thickness = v
        end
    end,
})

VisualsTab:CreateDropdown({
    Name          = "Tracer Origin",
    Options       = {"Bottom", "Center", "Mouse"},
    CurrentOption = {"Bottom"},
    Flag          = "TracerOrigin",
    Callback      = function(v)
        Settings.TracerOrigin = type(v) == "table" and v[1] or v
    end,
})

-- ── Colors Tab ───────────────────────────
ColorsTab:CreateSection("ESP Colors")

local colorMap = {
    { "Box Color",        "BoxColor",    Settings.BoxColor    },
    { "Tracer Color",     "TracerColor", Settings.TracerColor },
    { "Name Color",       "NameColor",   Settings.NameColor   },
    { "Health Bar Color", "HealthColor", Settings.HealthColor or Color3.fromRGB(50, 255, 50) },
}

for _, c in ipairs(colorMap) do
    local label, key, default = c[1], c[2], c[3]
    ColorsTab:CreateColorPicker({
        Name     = label,
        Color    = default,
        Flag     = key,
        Callback = function(v)
            Settings[key] = v
            SaveColors()
            if key == "BoxColor" then
                for _, d in pairs(ESP) do d.Box.Color = v end
            elseif key == "TracerColor" then
                for _, d in pairs(ESP) do d.Tracer.Color = v end
            elseif key == "NameColor" then
                for _, d in pairs(ESP) do d.Name.Color = v end
            end
        end,
    })
end

-- ── Opacity Tab ──────────────────────────
OpacityTab:CreateSection("ESP Opacity")

OpacityTab:CreateSlider({
    Name         = "Box Opacity",
    Range        = {0, 100},
    Increment    = 1,
    Suffix       = "%",
    CurrentValue = 100,
    Flag         = "BoxOpacity",
    Callback     = function(v)
        Settings.BoxOpacity = v / 100
        for _, d in pairs(ESP) do
            d.Box.Transparency = Settings.BoxOpacity
        end
        SaveColors()
    end,
})

OpacityTab:CreateSection("Tracer Opacity")

OpacityTab:CreateSlider({
    Name         = "Tracer Opacity",
    Range        = {0, 100},
    Increment    = 1,
    Suffix       = "%",
    CurrentValue = 100,
    Flag         = "TracerOpacity",
    Callback     = function(v)
        Settings.TracerOpacity = v / 100
        for _, d in pairs(ESP) do
            d.Tracer.Transparency = Settings.TracerOpacity
        end
        SaveColors()
    end,
})

-- ── Aim Assist Tab ───────────────────────
AimTab:CreateSection("Aim Assist")

AimTab:CreateToggle({
    Name         = "Enable Aim Assist",
    CurrentValue = false,
    Flag         = "AimAssistEnabled",
    Callback     = function(v)
        Settings.AimAssist = v
        if not v then
            FOVCircle.Visible = false
            lockedTarget      = nil
        end
    end,
})

AimTab:CreateToggle({
    Name         = "Hold Right Click Only",
    CurrentValue = true,
    Flag         = "AimHoldOnly",
    Callback     = function(v)
        Settings.AimHoldOnly = v
    end,
})

AimTab:CreateToggle({
    Name         = "Prioritize Who's Shooting You",
    CurrentValue = false,
    Flag         = "PrioritizeAttacker",
    Callback     = function(v)
        Settings.PrioritizeAttacker = v
        lastAttacker = nil
    end,
})

AimTab:CreateToggle({
    Name         = "Show FOV Circle",
    CurrentValue = true,
    Flag         = "ShowFOVCircle",
    Callback     = function(v)
        Settings.ShowFOVCircle = v
        if not v then FOVCircle.Visible = false end
    end,
})

AimTab:CreateToggle({
    Name         = "Auto Shoot",
    CurrentValue = false,
    Flag         = "AutoShoot",
    Callback     = function(v)
        Settings.AutoShoot = v
    end,
})

AimTab:CreateSection("Strength & FOV")

AimTab:CreateSlider({
    Name         = "Aim Strength",
    Range        = {1, 100},
    Increment    = 1,
    Suffix       = "%",
    CurrentValue = 100,
    Flag         = "AimStrength",
    Callback     = function(v)
        Settings.AimStrength = v / 100
    end,
})

AimTab:CreateSlider({
    Name         = "FOV Radius",
    Range        = {25, 500},
    Increment    = 25,
    Suffix       = " px",
    CurrentValue = 150,
    Flag         = "AimFOV",
    Callback     = function(v)
        Settings.AimFOV  = v
        FOVCircle.Radius = v
    end,
})

AimTab:CreateSlider({
    Name         = "Shoot Speed",
    Range        = {1, 20},
    Increment    = 1,
    Suffix       = "x",
    CurrentValue = 20,
    Flag         = "ShootSpeed",
    Callback     = function(v)
        Settings.ShootCooldown = 0.1 / v
    end,
})

AimTab:CreateSlider({
    Name         = "Shoot Threshold",
    Range        = {1, 50},
    Increment    = 1,
    Suffix       = " px",
    CurrentValue = 20,
    Flag         = "ShootThreshold",
    Callback     = function(v)
        Settings.ShootThreshold = v
    end,
})

AimTab:CreateSection("Target Part")

AimTab:CreateDropdown({
    Name          = "Aim Target Part",
    Options       = {"HumanoidRootPart", "Head", "UpperTorso", "LowerTorso"},
    CurrentOption = {"HumanoidRootPart"},
    Flag          = "AimPart",
    Callback      = function(v)
        Settings.AimPart = type(v) == "table" and v[1] or v
        lockedTarget = nil
    end,
})

AimTab:CreateSection("FOV Color")

AimTab:CreateColorPicker({
    Name     = "FOV Circle Color",
    Color    = Color3.fromRGB(255, 255, 255),
    Flag     = "FOVColor",
    Callback = function(v)
        Settings.FOVColor = v
        FOVCircle.Color   = v
    end,
})

-- ── Settings Tab ─────────────────────────
SettingsTab:CreateSection("Configuration")

SettingsTab:CreateButton({
    Name     = "Reset to Defaults",
    Callback = function()
        Settings.Enabled            = false
        Settings.Boxes              = true
        Settings.Tracers            = true
        Settings.Names              = true
        Settings.Distance           = true
        Settings.HealthBars         = true
        Settings.HideTeam           = false
        Settings.MaxDistance        = 1000
        Settings.Thickness          = 2
        Settings.TracerOrigin       = "Bottom"
        Settings.BoxColor           = Color3.fromRGB(0, 170, 255)
        Settings.TracerColor        = Color3.fromRGB(255, 255, 255)
        Settings.NameColor          = Color3.fromRGB(255, 255, 255)
        Settings.HealthColor        = nil
        Settings.BoxOpacity         = 1.0
        Settings.TracerOpacity      = 1.0
        Settings.AimAssist          = false
        Settings.AimStrength        = 1.0
        Settings.AimFOV             = 150
        Settings.AimPart            = "HumanoidRootPart"
        Settings.AimHoldOnly        = true
        Settings.PrioritizeAttacker = false
        Settings.ShowFOVCircle      = true
        Settings.FOVColor           = Color3.fromRGB(255, 255, 255)
        Settings.AutoShoot          = false
        Settings.ShootCooldown      = 0.05
        Settings.ShootThreshold     = 20

        for _, d in pairs(ESP) do
            d.Box.Transparency    = 1.0
            d.Tracer.Transparency = 1.0
        end

        lockedTarget = nil
        lastAttacker = nil
        FOVCircle.Visible = false

        if isfile(ColorSaveFile) then
            writefile(ColorSaveFile, "{}")
        end

        for _, d in pairs(ESP) do HideESP(d) end

        Rayfield:Notify({
            Title    = "Settings Reset",
            Content  = "All settings reset to defaults.",
            Duration = 3,
            Image    = 4483362458,
        })
    end,
})

-- ─────────────────────────────────────────
-- Render Loop
-- ─────────────────────────────────────────

local lastShootTime = 0

RunService.RenderStepped:Connect(function()
    local vpSize   = Camera.ViewportSize
    local mousePos = UserInputService:GetMouseLocation()
    local now      = tick()

    -- ── FOV Circle ──
    if Settings.AimAssist and Settings.ShowFOVCircle then
        FOVCircle.Visible  = true
        FOVCircle.Position = mousePos
        FOVCircle.Radius   = Settings.AimFOV
        FOVCircle.Color    = Settings.FOVColor
    else
        FOVCircle.Visible = false
    end

    -- ── Aim Assist + Auto Shoot ──
    if Settings.AimAssist then
        local shouldAim = not Settings.AimHoldOnly
            or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)

        if shouldAim then
            local target = GetTarget()
            if target then
                local screenPos, onScreen = Camera:WorldToViewportPoint(target.Position)
                if onScreen then
                    local targetVec  = Vector2.new(screenPos.X, screenPos.Y)
                    local currentPos = UserInputService:GetMouseLocation()
                    local delta      = targetVec - currentPos

                    -- Move cursor fully to target every single frame
                    -- Run twice per frame to fully overcome any input lag
                    mousemoverel(delta.X, delta.Y)
                    local delta2 = Vector2.new(screenPos.X, screenPos.Y) - UserInputService:GetMouseLocation()
                    mousemoverel(delta2.X, delta2.Y)

                    local distToTarget = (UserInputService:GetMouseLocation() - targetVec).Magnitude
                    if Settings.AutoShoot
                        and distToTarget <= Settings.ShootThreshold
                        and (now - lastShootTime) >= Settings.ShootCooldown
                    then
                        mouse1press()
                        mouse1release()
                        lastShootTime = now
                    end
                end
            end
        end
    end

    -- ── ESP ──
    if not Settings.Enabled then return end

    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")

    local tracerOrigin = Vector2.new(vpSize.X / 2, vpSize.Y)
    if Settings.TracerOrigin == "Center" then
        tracerOrigin = Vector2.new(vpSize.X / 2, vpSize.Y / 2)
    elseif Settings.TracerOrigin == "Mouse" then
        tracerOrigin = mousePos
    end

    for player, d in pairs(ESP) do
        local char = player.Character
        if not char or not myRoot then HideESP(d) continue end

        local hrp = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChild("Humanoid")
        if not hrp or not hum or hum.Health <= 0 then HideESP(d) continue end

        if Settings.HideTeam and player.Team and LocalPlayer.Team and player.Team == LocalPlayer.Team then
            HideESP(d) continue
        end

        local dist = (myRoot.Position - hrp.Position).Magnitude
        if dist > Settings.MaxDistance then HideESP(d) continue end

        local pos, onScreen = Camera:WorldToViewportPoint(hrp.Position)
        if not onScreen then HideESP(d) continue end

        local topY    = Camera:WorldToViewportPoint(hrp.Position + Vector3.new(0, 3.2, 0)).Y
        local bottomY = Camera:WorldToViewportPoint(hrp.Position - Vector3.new(0, 3.2, 0)).Y
        local height  = math.abs(topY - bottomY)
        local width   = height * 0.55
        local boxX    = pos.X - width / 2

        d.Box.Visible = Settings.Boxes
        if Settings.Boxes then
            d.Box.Size         = Vector2.new(width, height)
            d.Box.Position     = Vector2.new(boxX, topY)
            d.Box.Color        = Settings.BoxColor
            d.Box.Transparency = Settings.BoxOpacity
        end

        d.Tracer.Visible = Settings.Tracers
        if Settings.Tracers then
            d.Tracer.From         = tracerOrigin
            d.Tracer.To           = Vector2.new(pos.X, pos.Y)
            d.Tracer.Color        = Settings.TracerColor
            d.Tracer.Transparency = Settings.TracerOpacity
        end

        d.Name.Visible = Settings.Names
        if Settings.Names then
            d.Name.Text     = player.Name
            d.Name.Position = Vector2.new(pos.X, topY - 16)
            d.Name.Color    = Settings.NameColor
        end

        d.Dist.Visible = Settings.Distance
        if Settings.Distance then
            d.Dist.Text     = math.floor(dist) .. " studs"
            d.Dist.Position = Vector2.new(pos.X, topY + height + 2)
        end

        local showHp = Settings.HealthBars
        d.HpBg.Visible  = showHp
        d.HpBar.Visible = showHp
        if showHp then
            local hpPct = math.clamp(hum.Health / hum.MaxHealth, 0, 1)
            local barX  = boxX - HP_BAR_WIDTH - HP_BAR_OFFSET
            local barH  = height * hpPct

            d.HpBg.Size     = Vector2.new(HP_BAR_WIDTH, height)
            d.HpBg.Position = Vector2.new(barX, topY)

            d.HpBar.Size     = Vector2.new(HP_BAR_WIDTH, barH)
            d.HpBar.Position = Vector2.new(barX, topY + (height - barH))
            d.HpBar.Color    = Settings.HealthColor
                or Color3.fromRGB(math.floor(255 * (1 - hpPct)), math.floor(255 * hpPct), 0)
        end
    end
end)

Rayfield:LoadConfiguration()
