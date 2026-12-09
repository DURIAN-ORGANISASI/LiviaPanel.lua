--[[
    Livia Panel v3.6
    Speed | Jump | Fly | Fullbright | Flashlight | No Clip
    Touch-first utility panel.
]]

-- Wait until the Roblox client is ready before touching PlayerGui/camera.
if not game:IsLoaded() then
    game.Loaded:Wait()
end
task.wait(1)

local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
-- Wait for the local player so PlayerGui is available on slower mobile loads.
local LP = Players.LocalPlayer or Players.PlayerAdded:Wait()

if _G.LiviaCleanup then pcall(_G.LiviaCleanup) end

-- Delta on mobile is generally most reliable when the ScreenGui is
-- parented to the local PlayerGui. Keep executor GUI containers as fallbacks.
local guiParents = {}
local function addGuiParent(parent)
    if parent then
        for _, existing in ipairs(guiParents) do
            if existing == parent then return end
        end
        guiParents[#guiParents + 1] = parent
    end
end

local playerGui = LP:FindFirstChildOfClass("PlayerGui")
if not playerGui then
    local ok, result = pcall(function()
        return LP:WaitForChild("PlayerGui", 15)
    end)
    if ok then playerGui = result end
end
addGuiParent(playerGui)

if type(gethui) == "function" then
    local ok, hiddenGui = pcall(gethui)
    if ok then addGuiParent(hiddenGui) end
end
addGuiParent(CoreGui)

for _, parent in ipairs(guiParents) do
    pcall(function()
        local oldGui = parent:FindFirstChild("LiviaPanel")
        if oldGui then oldGui:Destroy() end
    end)
end

-- ==========================================
-- STATE
-- ==========================================
local S = {
    Speed = false, Jump = false, Fly = false,
    Fullbright = false, Flashlight = false, NoClip = false,
}
local V = {
    Speed = 20, Jump = 100, Fly = 20,
    Fullbright = 5,
    FlashlightBrightness = 5,
}

local T = {
    BG = Color3.fromRGB(13, 16, 27),
    Panel = Color3.fromRGB(21, 25, 40),
    Card = Color3.fromRGB(27, 33, 51),
    Input = Color3.fromRGB(35, 43, 65),
    Stroke = Color3.fromRGB(48, 59, 84),
    Accent = Color3.fromRGB(111, 116, 255),
    Text = Color3.fromRGB(243, 245, 255),
    Muted = Color3.fromRGB(155, 164, 189),
    Off = Color3.fromRGB(55, 64, 86),
    On = Color3.fromRGB(46, 204, 133),
    Red = Color3.fromRGB(244, 87, 109),
}

local function corner(o, r) local c = Instance.new("UICorner", o) c.CornerRadius = UDim.new(0, r or 10) return c end
local function stroke(o) local s = Instance.new("UIStroke", o) s.Color = T.Stroke s.Thickness = 1 return s end

-- ==========================================
-- FEATURE LOGIC
-- ==========================================
local conns = {}
local bv, bg
local noclipCache = setmetatable({}, {__mode = "k"})
local movementOriginals = setmetatable({}, {__mode = "k"})
local flashlight
local flashlightPart
local flashlightUpdateConn
local fullbrightOriginal
local function getChar()
    local char = LP.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    return char, hum, hrp
end

local function stopFly()
    if bv then bv:Destroy() bv = nil end
    if bg then bg:Destroy() bg = nil end
    local _, hum = getChar()
    if hum then hum.PlatformStand = false end
end

local function restoreNoClip()
    for part, original in pairs(noclipCache) do
        if part and part.Parent then part.CanCollide = original end
    end
    noclipCache = setmetatable({}, {__mode = "k"})
end

-- Change only the local character and restore its actual previous values.
-- Game/server movement limits remain authoritative.
local function applyMovement(key, state)
    local _, hum = getChar()
    if not hum then return end

    local saved = movementOriginals[hum]
    if not saved then
        saved = {}
        movementOriginals[hum] = saved
    end

    if key == "Speed" then
        if state then
            if saved.WalkSpeed == nil then
                saved.WalkSpeed = hum.WalkSpeed
            end
            hum.WalkSpeed = V.Speed
        elseif saved.WalkSpeed ~= nil then
            hum.WalkSpeed = saved.WalkSpeed
            saved.WalkSpeed = nil
        end
    elseif key == "Jump" then
        if state then
            if saved.UseJumpPower == nil then
                saved.UseJumpPower = hum.UseJumpPower
                saved.JumpPower = hum.JumpPower
                saved.JumpHeight = hum.JumpHeight
            end
            hum.UseJumpPower = true
            hum.JumpPower = V.Jump
        elseif saved.UseJumpPower ~= nil then
            hum.UseJumpPower = saved.UseJumpPower
            hum.JumpPower = saved.JumpPower
            hum.JumpHeight = saved.JumpHeight
            saved.UseJumpPower = nil
            saved.JumpPower = nil
            saved.JumpHeight = nil
        end
    end

    if next(saved) == nil then
        movementOriginals[hum] = nil
    end
end

local flashlightTween
local flashlightTweenVersion = 0

local function cancelFlashlightTween()
    flashlightTweenVersion += 1
    if flashlightTween then
        local previousTween = flashlightTween
        flashlightTween = nil
        previousTween:Cancel()
    end
    return flashlightTweenVersion
end

local function setFlashlight(state)
    local tweenVersion = cancelFlashlightTween()

    if not state then
        local oldLight = flashlight
        if not oldLight then
            if flashlightUpdateConn then
                flashlightUpdateConn:Disconnect()
                flashlightUpdateConn = nil
            end
            if flashlightPart then
                flashlightPart:Destroy()
                flashlightPart = nil
            end
            return
        end

        local fadeOut = TweenService:Create(
            oldLight,
            TweenInfo.new(0.28, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
            {Brightness = 0}
        )
        flashlightTween = fadeOut
        fadeOut.Completed:Connect(function(playbackState)
            if tweenVersion ~= flashlightTweenVersion then return end
            flashlightTween = nil

            if playbackState == Enum.PlaybackState.Completed
                and flashlight == oldLight and not S.Flashlight then
                oldLight:Destroy()
                flashlight = nil

                if flashlightUpdateConn then
                    flashlightUpdateConn:Disconnect()
                    flashlightUpdateConn = nil
                end
                if flashlightPart then
                    flashlightPart:Destroy()
                    flashlightPart = nil
                end
            end
        end)
        fadeOut:Play()
        return
    end

    local camera = workspace.CurrentCamera
    if not camera then return end

    if not flashlight or not flashlight.Parent
        or not flashlightPart or not flashlightPart.Parent then
        if flashlightUpdateConn then
            flashlightUpdateConn:Disconnect()
            flashlightUpdateConn = nil
        end
        if flashlightPart then
            flashlightPart:Destroy()
            flashlightPart = nil
        end
        if flashlight then
            flashlight:Destroy()
            flashlight = nil
        end

        -- The hidden local anchor follows the camera at render rate.
        -- This avoids jerky beam rotation from the character's root part.
        flashlightPart = Instance.new("Part")
        flashlightPart.Name = "LiviaFlashlightAnchor"
        flashlightPart.Size = Vector3.new(0.15, 0.15, 0.15)
        flashlightPart.Transparency = 1
        flashlightPart.Anchored = true
        flashlightPart.CanCollide = false
        flashlightPart.CanTouch = false
        flashlightPart.CanQuery = false
        flashlightPart.CastShadow = false
        flashlightPart.CFrame = camera.CFrame
        flashlightPart.Parent = workspace

        flashlight = Instance.new("SpotLight")
        flashlight.Name = "LiviaFlashlight"
        flashlight.Color = Color3.fromRGB(255, 244, 220)
        flashlight.Shadows = false
        flashlight.Face = Enum.NormalId.Front
        flashlight.Brightness = 0
        flashlight.Range = 52
        flashlight.Angle = 80
        flashlight.Parent = flashlightPart

        flashlightUpdateConn = RunService.RenderStepped:Connect(function()
            local currentCamera = workspace.CurrentCamera
            local anchor = flashlightPart
            if currentCamera and anchor and anchor.Parent then
                anchor.CFrame = currentCamera.CFrame
            end
        end)
    end

    local fadeIn = TweenService:Create(
        flashlight,
        TweenInfo.new(0.28, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
        {
            Brightness = math.clamp(V.FlashlightBrightness, 1, 10),
            Range = 52,
            Angle = 80,
        }
    )
    flashlightTween = fadeIn
    fadeIn.Completed:Connect(function()
        if tweenVersion == flashlightTweenVersion then
            flashlightTween = nil
        end
    end)
    fadeIn:Play()
end

local function setFullbright(state)
    if not state then
        if fullbrightOriginal then
            for property, value in pairs(fullbrightOriginal) do
                Lighting[property] = value
            end
            fullbrightOriginal = nil
        end
        return
    end

    if not fullbrightOriginal then
        fullbrightOriginal = {
            Brightness = Lighting.Brightness,
            Ambient = Lighting.Ambient,
            OutdoorAmbient = Lighting.OutdoorAmbient,
            GlobalShadows = Lighting.GlobalShadows,
            ExposureCompensation = Lighting.ExposureCompensation,
            FogStart = Lighting.FogStart,
            FogEnd = Lighting.FogEnd,
        }
    end

    local level = math.clamp(V.Fullbright, 1, 10)
    local intensity = 1 + (level - 1) * 0.8
    local ambient = math.clamp(0.25 + level / 13, 0.35, 1)
    Lighting.Brightness = intensity
    Lighting.Ambient = Color3.new(ambient, ambient, ambient)
    Lighting.OutdoorAmbient = Color3.new(ambient, ambient, ambient)
    Lighting.GlobalShadows = false
    Lighting.ExposureCompensation = math.clamp((level - 3) * 0.12, 0, 1)
    Lighting.FogStart = 0
    Lighting.FogEnd = 100000
end

local function updateFlashlight()
    if S.Flashlight then setFlashlight(true) end
end

local function applyChange(key, state)
    if key == "Speed" or key == "Jump" then
        applyMovement(key, state)
    elseif key == "Fly" and not state then
        stopFly()
    elseif key == "NoClip" and not state then
        restoreNoClip()
    elseif key == "Fullbright" then
        setFullbright(state)
    elseif key == "Flashlight" then
        setFlashlight(state)
    end
end

local function getFlyInput(hum, camera)
    -- Humanoid.MoveDirection supports the default mobile thumbstick.
    local move = hum.MoveDirection
    if move.Magnitude < 0.05 then
        -- PlatformStand can suppress normal humanoid movement on some games.
        -- Read keyboard input directly as a fallback for desktop controls.
        local look = camera.CFrame.LookVector
        local right = camera.CFrame.RightVector
        local forwardFlat = Vector3.new(look.X, 0, look.Z)
        local rightFlat = Vector3.new(right.X, 0, right.Z)
        if forwardFlat.Magnitude > 0 then forwardFlat = forwardFlat.Unit end
        if rightFlat.Magnitude > 0 then rightFlat = rightFlat.Unit end

        local keyboard = Vector3.zero
        if UIS:IsKeyDown(Enum.KeyCode.W) or UIS:IsKeyDown(Enum.KeyCode.Up) then keyboard += forwardFlat end
        if UIS:IsKeyDown(Enum.KeyCode.S) or UIS:IsKeyDown(Enum.KeyCode.Down) then keyboard -= forwardFlat end
        if UIS:IsKeyDown(Enum.KeyCode.D) or UIS:IsKeyDown(Enum.KeyCode.Right) then keyboard += rightFlat end
        if UIS:IsKeyDown(Enum.KeyCode.A) or UIS:IsKeyDown(Enum.KeyCode.Left) then keyboard -= rightFlat end
        if keyboard.Magnitude > 0 then move = keyboard.Unit end
    end

    local vertical = 0
    if UIS:IsKeyDown(Enum.KeyCode.Space) or hum.Jump then vertical += 1 end
    if UIS:IsKeyDown(Enum.KeyCode.LeftControl) or UIS:IsKeyDown(Enum.KeyCode.C) then vertical -= 1 end
    return move, math.clamp(vertical, -1, 1)
end

conns[#conns + 1] = RunService.Heartbeat:Connect(function()
    local _, hum, hrp = getChar()
    if not hum or not hrp then return end

    -- Keep enabled movement values applied while the game changes character properties.
    -- Saved originals are captured only on the first enable and remain intact until disable.
    if S.Speed then applyMovement("Speed", true) end
    if S.Jump then applyMovement("Jump", true) end

    if S.Fly then
        local cam = workspace.CurrentCamera
        if not bv or bv.Parent ~= hrp then
            stopFly()
            bv = Instance.new("BodyVelocity")
            bv.MaxForce = Vector3.new(9e9, 9e9, 9e9)
            bv.Velocity = Vector3.zero
            bv.Parent = hrp
            bg = Instance.new("BodyGyro")
            bg.MaxTorque = Vector3.new(9e9, 9e9, 9e9)
            bg.P = 9e4
            bg.Parent = hrp
        end
        hum.PlatformStand = true
        local look = cam.CFrame.LookVector
        local flat = Vector3.new(look.X, 0, look.Z)
        if flat.Magnitude > 0 then
            flat = flat.Unit
            bg.CFrame = CFrame.lookAt(hrp.Position, hrp.Position + flat)
        end
        local moveDir, vertical = getFlyInput(hum, cam)
        bv.Velocity = moveDir * V.Fly + Vector3.new(0, vertical * V.Fly, 0)
    end

end)

conns[#conns + 1] = RunService.Stepped:Connect(function()
    if not S.NoClip then return end
    local char = LP.Character
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if noclipCache[part] == nil then noclipCache[part] = part.CanCollide end
            part.CanCollide = false
        end
    end
end)

conns[#conns + 1] = LP.CharacterAdded:Connect(function()
    noclipCache = setmetatable({}, {__mode = "k"})
    task.defer(function()
        local char = LP.Character
        local hum = char and char:WaitForChild("Humanoid", 5)
        if not hum then return end
        if S.Speed then applyMovement("Speed", true) end
        if S.Jump then applyMovement("Jump", true) end
    end)
end)

-- ==========================================
-- TAP vs DRAG SYSTEM
-- Geser > 10 px = memindahkan panel (tombol TIDAK aktif)
-- Sentuh singkat  = dianggap tap (tombol aktif)
-- ==========================================
local DRAG_THRESHOLD = 10
local drag = {active = false}

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end

local function bindDrag(obj, target, onTap)
    obj.InputBegan:Connect(function(i)
        if not isPress(i) then return end
        if drag.active then
            if drag.input == i and onTap and not drag.onTap then drag.onTap = onTap end
            return
        end
        drag = {
            active = true, input = i, startPos = i.Position,
            target = target, origin = target.Position,
            moved = false, onTap = onTap,
        }
    end)
end

conns[#conns + 1] = UIS.InputChanged:Connect(function(i)
    if not drag.active then return end
    local valid = (i == drag.input) or (i.UserInputType == Enum.UserInputType.MouseMovement and drag.input.UserInputType == Enum.UserInputType.MouseButton1)
    if not valid then return end
    local d = i.Position - drag.startPos
    if not drag.moved and Vector2.new(d.X, d.Y).Magnitude > DRAG_THRESHOLD then drag.moved = true end
    if drag.moved then
        local o = drag.origin
        drag.target.Position = UDim2.new(o.X.Scale, o.X.Offset + d.X, o.Y.Scale, o.Y.Offset + d.Y)
    end
end)

conns[#conns + 1] = UIS.InputEnded:Connect(function(i)
    if not drag.active then return end
    if i == drag.input then
        local tap = (not drag.moved) and drag.onTap
        drag = {active = false}
        if tap then tap() end
    end
end)

-- ==========================================
-- UI
-- ==========================================
local cleanup

local sg = Instance.new("ScreenGui")
sg.Name = "LiviaPanel"
sg.ResetOnSpawn = false
sg.Enabled = true
sg.IgnoreGuiInset = true
sg.DisplayOrder = 999999
sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local guiAttached = false
for _, parent in ipairs(guiParents) do
    local ok = pcall(function() sg.Parent = parent end)
    if ok and sg.Parent == parent then
        guiAttached = true
        break
    end
end

if not guiAttached then
    sg:Destroy()
    warn("[LiviaPanel] Tidak bisa memasang ScreenGui ke gethui, PlayerGui, atau CoreGui.")
    return
end

local Main = Instance.new("Frame", sg)
local initialViewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
local panelWidth = math.clamp(initialViewport.X * 0.40, 210, 290)
local panelHeight = math.clamp(initialViewport.Y * 0.58, 230, 370)
Main.Size = UDim2.fromOffset(panelWidth, panelHeight)
Main.AnchorPoint = Vector2.new(0.5, 0.5)
Main.Position = UDim2.fromScale(0.5, 0.5)
Main.BackgroundColor3 = T.BG
Main.BorderSizePixel = 0
Main.ClipsDescendants = true
corner(Main, 12)
stroke(Main)

local Header = Instance.new("Frame", Main)
Header.Size = UDim2.new(1, 0, 0, 46)
Header.BackgroundColor3 = T.Panel
Header.BorderSizePixel = 0
corner(Header, 12)
bindDrag(Header, Main)

local headerGradient = Instance.new("UIGradient")
headerGradient.Color = ColorSequence.new({
    ColorSequenceKeypoint.new(0, T.Panel),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 32, 58)),
})
headerGradient.Parent = Header

local hc = Instance.new("Frame", Header)
hc.Size = UDim2.new(1, 0, 0, 14)
hc.Position = UDim2.new(0, 0, 1, -14)
hc.BackgroundColor3 = T.Panel
hc.BorderSizePixel = 0

local line = Instance.new("Frame", Header)
line.Size = UDim2.new(1, 0, 0, 2)
line.Position = UDim2.new(0, 0, 1, -2)
line.BackgroundColor3 = T.Accent
line.BorderSizePixel = 0

local Logo = Instance.new("Frame", Header)
Logo.Size = UDim2.new(0, 30, 0, 30)
Logo.Position = UDim2.new(0, 9, 0, 8)
Logo.BackgroundColor3 = T.Accent
Logo.BorderSizePixel = 0
corner(Logo, 11)
local logoGradient = Instance.new("UIGradient")
logoGradient.Color = ColorSequence.new(T.Accent, Color3.fromRGB(65, 198, 255))
logoGradient.Rotation = 35
logoGradient.Parent = Logo
local LogoText = Instance.new("TextLabel", Logo)
LogoText.Size = UDim2.new(1, 0, 1, 0)
LogoText.BackgroundTransparency = 1
LogoText.Text = "L"
LogoText.Font = Enum.Font.GothamBlack
LogoText.TextSize = 18
LogoText.TextColor3 = T.Text

local Title = Instance.new("TextLabel", Header)
Title.Size = UDim2.new(1, -112, 0, 20)
Title.Position = UDim2.new(0, 46, 0, 5)
Title.BackgroundTransparency = 1
Title.Text = "LIVIA PANEL"
Title.Font = Enum.Font.GothamBold
Title.TextSize = 12
Title.TextColor3 = T.Text
Title.TextXAlignment = Enum.TextXAlignment.Left

local Subtitle = Instance.new("TextLabel", Header)
Subtitle.Size = UDim2.new(1, -112, 0, 12)
Subtitle.Position = UDim2.new(0, 46, 0, 26)
Subtitle.BackgroundTransparency = 1
Subtitle.Text = "MOVEMENT & VISUAL CONTROLS  •  V3.6"
Subtitle.Font = Enum.Font.GothamMedium
Subtitle.TextSize = 7
Subtitle.TextColor3 = T.Muted
Subtitle.TextXAlignment = Enum.TextXAlignment.Left

local function headBtn(x, txt, col)
    local b = Instance.new("TextButton", Header)
    b.Size = UDim2.new(0, 24, 0, 24)
    b.Position = UDim2.new(1, x + 1, 0.5, -12)
    b.BackgroundColor3 = col
    b.Text = txt
    b.Font = Enum.Font.GothamBold
    b.TextSize = 16
    b.TextColor3 = T.Text
    b.AutoButtonColor = false
    corner(b, 8)
    return b
end
local CloseBtn = headBtn(-32, "×", T.Red)
local MinBtn = headBtn(-62, "−", T.Input)

local OpenBtn = Instance.new("TextButton", sg)
OpenBtn.Size = UDim2.new(0, 34, 0, 34)
OpenBtn.AnchorPoint = Vector2.new(0.5, 0)\nOpenBtn.Position = UDim2.new(0.5, 0, 0, 10)
OpenBtn.BackgroundColor3 = T.Accent
OpenBtn.Text = "L"
OpenBtn.Font = Enum.Font.GothamBold
OpenBtn.TextSize = 17
OpenBtn.TextColor3 = T.Text
OpenBtn.AutoButtonColor = false
OpenBtn.Visible = false
corner(OpenBtn, 22)

bindDrag(MinBtn, Main, function() Main.Visible = false OpenBtn.Visible = true end)
bindDrag(OpenBtn, OpenBtn, function() Main.Visible = true OpenBtn.Visible = false end)
bindDrag(CloseBtn, Main, function() cleanup() end)

local Body = Instance.new("ScrollingFrame", Main)
Body.Size = UDim2.new(1, 0, 1, -46)
Body.Position = UDim2.new(0, 0, 0, 46)
Body.BackgroundTransparency = 1
Body.BorderSizePixel = 0
Body.CanvasSize = UDim2.new(0, 0, 0, 0)
Body.AutomaticCanvasSize = Enum.AutomaticSize.Y
Body.ScrollingDirection = Enum.ScrollingDirection.Y
Body.ScrollBarThickness = 2
Body.ScrollBarImageColor3 = T.Accent
Body.Active = true
local pad = Instance.new("UIPadding", Body)
pad.PaddingTop = UDim.new(0, 8)
pad.PaddingBottom = UDim.new(0, 8)
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingRight = UDim.new(0, 8)
local list = Instance.new("UIListLayout", Body)
list.Padding = UDim.new(0, 6)
list.SortOrder = Enum.SortOrder.LayoutOrder

local function createRow(label, key, hasValue)
    local row = Instance.new("Frame", Body)
    row.Size = UDim2.new(1, 0, 0, 38)
    row.BackgroundColor3 = T.Card
    row.ClipsDescendants = true
    corner(row, 10)
    stroke(row)

    local lb = Instance.new("TextLabel", row)
    lb.Size = UDim2.new(1, hasValue and -112 or -68, 1, 0)
    lb.Position = UDim2.new(0, 12, 0, 0)
    lb.BackgroundTransparency = 1
    lb.Text = label
    lb.Font = Enum.Font.GothamBold
    lb.TextSize = 11
    lb.TextColor3 = T.Text
    lb.TextXAlignment = Enum.TextXAlignment.Left
    lb.TextYAlignment = Enum.TextYAlignment.Center

    if hasValue then
        local box = Instance.new("TextBox", row)
        box.Size = UDim2.new(0, 42, 0, 26)
        box.Position = UDim2.new(1, -104, 0.5, -13)
        box.BackgroundColor3 = T.Input
        local valueKey = key == "Flashlight" and "FlashlightBrightness" or key
        box.Text = tostring(V[valueKey])
        box.Font = Enum.Font.GothamBold
        box.TextSize = 11
        box.TextColor3 = T.Text
        box.ClearTextOnFocus = false
        corner(box, 9)
        stroke(box)
        box.FocusLost:Connect(function()
            local n = tonumber(box.Text)
            local isFlashlight = key == "Flashlight"
            local limited = key == "Fullbright" or isFlashlight
            local valueKey = isFlashlight and "FlashlightBrightness" or key
            local minValue = limited and 1 or 0
            local maxValue = limited and 10 or math.huge
            if n and n >= minValue and n <= maxValue then
                V[valueKey] = key == "Fullbright" and math.floor(n) or n
                if key == "Fullbright" and S.Fullbright then setFullbright(true) end
                if isFlashlight then updateFlashlight() end
                box.Text = tostring(V[valueKey])
            else
                box.Text = tostring(V[valueKey])
            end
        end)
    end

    local btn = Instance.new("TextButton", row)
    btn.Size = UDim2.new(0, 50, 0, 26)
    btn.Position = UDim2.new(1, -58, 0.5, -13)
    btn.BackgroundColor3 = T.Off
    btn.Text = "OFF"
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 9
    btn.TextColor3 = T.Text
    btn.AutoButtonColor = false
    corner(btn, 9)

    bindDrag(btn, Main, function()
        S[key] = not S[key]
        btn.Text = S[key] and "ON" or "OFF"
        TweenService:Create(btn, TweenInfo.new(0.15), {BackgroundColor3 = S[key] and T.On or T.Off}):Play()
        applyChange(key, S[key])
    end)
end

createRow("SPEED", "Speed", true)
createRow("JUMP", "Jump", true)
createRow("FLY", "Fly", true)
createRow("FULLBRIGHT", "Fullbright", true)
createRow("FLASHLIGHT", "Flashlight", true)
createRow("NO CLIP", "NoClip", false)

-- ==========================================
-- CLEANUP
-- ==========================================
cleanup = function()
    for k in pairs(S) do
        if S[k] then S[k] = false applyChange(k, false) end
    end
    for _, c in ipairs(conns) do c:Disconnect() end
    conns = {}
    if sg then sg:Destroy() end
end
_G.LiviaCleanup = cleanup
