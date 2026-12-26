-- ============================================================
-- UU | 紧缩政策 (Austerity) · Obsidian 黑曜石全能版
-- Place: 138857780930989  |  作者: BWOM
-- UI: Obsidian (deividcomsono) + ThemeManager + SaveManager，uu蓝主题
-- 功能缝合: KQQN Austerity External 清单 + 开源印钞机ESP + 通用强功能
-- ============================================================
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local VirtualUser = game:GetService("VirtualUser")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local Camera = Workspace.CurrentCamera

-- ===== 0. 重复执行守卫 / 清理 / 安全工具 =====
local RUN_ID = math.random(1, 99999999)
getgenv().UU_AUST_RUN_ID = RUN_ID
local function isCurrent()
    return getgenv().UU_AUST_RUN_ID == RUN_ID
end

local connections = {}
local function track(conn)
    table.insert(connections, conn)
    return conn
end

local oldDrawings = getgenv().UU_AUST_DRAWINGS
if oldDrawings then
    for _, d in pairs(oldDrawings) do pcall(function() d:Remove() end) end
end
getgenv().UU_AUST_DRAWINGS = {}
local function newDrawing(kind)
    local ok, d = pcall(function() return Drawing.new(kind) end)
    if ok and d then
        table.insert(getgenv().UU_AUST_DRAWINGS, d)
        return d
    end
    return nil
end

local function cleanupOld()
    if getgenv().UU_AUST_CONNS then
        for _, c in pairs(getgenv().UU_AUST_CONNS) do pcall(function() c:Disconnect() end) end
    end
    if getgenv().UU_AUST_ORIG_NAMECALL then
        pcall(function()
            local mt = getrawmetatable and getrawmetatable(game)
            if mt then
                pcall(setreadonly, mt, false)
                mt.__namecall = getgenv().UU_AUST_ORIG_NAMECALL
                pcall(setreadonly, mt, true)
            end
        end)
    end
    if getgenv().UU_AUST_ANTIAFK then
        pcall(function() getgenv().UU_AUST_ANTIAFK:Disconnect() end)
    end
    local parentGui = pcall(function() return gethui() end) and gethui() or LocalPlayer:FindFirstChild("PlayerGui")
    if parentGui then
        for _, name in ipairs({ "UU_AUST_ESP", "UU_AUST_FX", "UU_AUST_TITLE", "UU_AUST_PRINT" }) do
            local old = parentGui:FindFirstChild(name)
            if old then pcall(function() old:Destroy() end) end
        end
    end
    getgenv().UU_AUST_CONNS = connections
    -- 还原被改动的头部尺寸
    if getgenv().UU_AUST_HEAD_ORIG then
        for part, size in pairs(getgenv().UU_AUST_HEAD_ORIG) do
            pcall(function() if part and part.Parent then part.Size = size end end)
        end
    end
    getgenv().UU_AUST_HEAD_ORIG = {}
end
cleanupOld()

-- 内部射线绕过 hook，避免递归/串扰
local bypassHook = false
local function safeRaycast(origin, direction, params)
    local prev = bypassHook
    bypassHook = true
    local ok, result = pcall(function() return Workspace:Raycast(origin, direction, params) end)
    bypassHook = prev
    return ok and result or nil
end

local function getHRP()
    local c = LocalPlayer.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function getHum()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end
local function notify(msg)
    pcall(function() Library:Notify(tostring(msg), 4) end)
    pcall(function() game.StarterGui:SetCore("SendNotification", { Title = "UU Austerity", Text = tostring(msg), Duration = 4 }) end)
    print("[UU Austerity] " .. tostring(msg))
end

-- ===== 1. Obsidian 黑曜石 UI（多源加载 + 自检） =====
print("[UU] 1/3 正在加载 Obsidian 黑曜石 UI...")
local OBSIDIAN_SOURCES = {
    "https://raw.githubusercontent.com/deividcomsono/Obsidian/main/",
    "https://gitlab.com/aristooey/Obsidian/-/raw/main/",
}
local Library, ThemeManager, SaveManager, chosenRepo
for _, repo in ipairs(OBSIDIAN_SOURCES) do
    local okLib, lib = pcall(function() return loadstring(game:HttpGet(repo .. "Library.lua"))() end)
    if okLib and type(lib) == "table" and type(lib.CreateWindow) == "function" then
        Library = lib
        chosenRepo = repo
        ThemeManager = select(2, pcall(function() return loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))() end))
        SaveManager = select(2, pcall(function() return loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))() end))
        break
    end
end
if not Library then
    notify("Obsidian UI 加载失败：检查执行器 HttpGet / 网络")
    return
end

local Options, Toggles = Library.Options, Library.Toggles
Library.ForceCheckbox = false
Library.ShowToggleFrameInKeybinds = true
-- 主题默认 uu 蓝
pcall(function()
    Library.Scheme.AccentColor = "0096FF"
    Library:UpdateColorsUsingRegistry()
end)

local okWin, Window = pcall(function()
    return Library:CreateWindow({
        Title = "UU 紧缩政策",
        Footer = "Austerity | Obsidian",
        Center = true,
        AutoShow = true,
        ToggleKeybind = Enum.KeyCode.RightShift,
    })
end)
if not okWin or not Window then
    notify("Obsidian 窗口创建失败：" .. tostring(Window))
    return
end
print("[UU] 2/3 Obsidian 窗口已创建")

-- ===== 2. CONFIG 全局配置 =====
local CONFIG = {
    -- 瞄准
    SilentAim = false, SilentKey = "None", AimPart = "Head", AimFov = 120, AimMaxDist = 400,
    AimWallCheck = true, AimTeamCheck = true, AimSmooth = 0.35, AimPrediction = 0.1,
    CameraAim = false, CameraAimKey = Enum.KeyCode.RightMouseButton, ShowFov = false, FovColor = Color3.fromRGB(0, 150, 255),
    HeadHitbox = false, HitboxSize = 3.5, RapidFire = false, RapidRate = 0.08,
    -- 武器
    NoRecoil = false, NoSpread = false, FullAuto = false, AutoReload = false, InfiniteAmmo = false,
    InstantLockpick = false, FastMelee = false,
    -- ESP
    ESPPlayer = false, Chams = false, ESPHealth = false, ESPWeapon = false, ESPMoney = false,
    ESPWanted = false, ESPPrinter = false, ESPCargo = false, ESPCash = false, ESPTmax = 600,
    ESPSort = false, Tracers = false,
    -- 移动
    Noclip = false, WalkSpeed = false, WalkSpeedVal = 32, JumpPower = false, JumpPowerVal = 60,
    InfStamina = false, InfJump = false, Fly = false, FlySpeed = 60, Glide = false, GlideToPrinter = false,
    -- 刷钱/远程
    AutoClaimCash = false, AutoPrinterFarm = false, AutoDeposit = false, AutoBail = false,
    -- 娱乐
    RainbowTrail = false, RainbowChar = false, GiantMode = false, MiniMode = false,
    Invisible = false, FreezeOthers = false, Title = false, NightVision = false, SetNight = false,
    OrbitPart = false, OrbitRadius = 12, OrbitSpeed = 2,
    -- 通用
    AntiAFK = false, FullBright = false, CustomFOV = false, FOVValue = 70, FPSDisplay = false,
    Crosshair = false,
}

-- ===== 3. 工具函数 =====
local parentGui = pcall(function() return gethui() end) and gethui() or LocalPlayer:FindFirstChild("PlayerGui")
local espGui = Instance.new("ScreenGui")
espGui.Name = "UU_AUST_ESP"
espGui.ResetOnSpawn = false
espGui.IgnoreGuiInset = true
espGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
espGui.Parent = parentGui

local fxGui = Instance.new("ScreenGui")
fxGui.Name = "UU_AUST_FX"
fxGui.ResetOnSpawn = false
fxGui.IgnoreGuiInset = true
fxGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
fxGui.Parent = parentGui

local function isEnemy(plr)
    if not plr or plr == LocalPlayer then return false end
    if CONFIG.AimTeamCheck and plr.Team and LocalPlayer.Team and plr.Team == LocalPlayer.Team then return false end
    return true
end
local function getTargetPart(plr, partName)
    local c = plr.Character
    if not c then return nil end
    return c:FindFirstChild(partName) or c:FindFirstChild("HumanoidRootPart")
end
local function getHead(plr)
    local c = plr.Character
    return c and (c:FindFirstChild("Head") or c:FindFirstChild("HumanoidRootPart"))
end
local function visibleCheck(origin, targetPos, ignoreList)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignoreList or { LocalPlayer.Character }
    local res = safeRaycast(origin, targetPos - origin, params)
    if not res then return true end
    local hit = res.Instance
    if not hit then return true end
    local model = hit:FindFirstAncestorOfClass("Model")
    return model ~= nil and Players:GetPlayerFromCharacter(model) ~= nil
end

-- 扫描所有 Remote，按名字关键词模糊匹配（自适应，不硬编码）
local remotesCache = {}
local function scanRemotes()
    table.clear(remotesCache)
    local ok, descendants = pcall(function() return game:GetDescendants() end)
    if not ok then return end
    for _, obj in pairs(descendants) do
        if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
            local n = obj.Name:lower()
            for _, kw in ipairs({ "cash", "money", "claim", "print", "deposit", "bail", "shop", "buy", "gun", "car" }) do
                if n:find(kw, 1, true) then
                    remotesCache[#remotesCache + 1] = obj
                    break
                end
            end
        end
    end
end
scanRemotes()
track(Workspace.DescendantAdded:Connect(function(obj)
    if obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") then
        local n = obj.Name:lower()
        if n:find("cash") or n:find("money") or n:find("claim") or n:find("print") or n:find("deposit") or n:find("bail") then
            remotesCache[#remotesCache + 1] = obj
        end
    end
end))

-- ===== 4. 核心功能：瞄准 / 静默 =====
local aimTarget = nil
local fovCircle = newDrawing("Circle")
if fovCircle then
    fovCircle.NumSides = 60
    fovCircle.Thickness = 1.5
    fovCircle.Filled = false
    fovCircle.Transparency = 0.7
end

local function findAimTarget()
    local origin = Camera.CFrame.Position
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local best, bestD = nil, CONFIG.AimFov
    local myChar = LocalPlayer.Character
    for _, plr in ipairs(Players:GetPlayers()) do
        if isEnemy(plr) then
            local part = getTargetPart(plr, CONFIG.AimPart)
            if part and part.Parent then
                local pos = part.Position
                local pred = CONFIG.AimPrediction > 0 and getHRP() and getHRP().AssemblyLinearVelocity or nil
                if pred then pos = pos + pred * CONFIG.AimPrediction end
                local sp, onScreen = Camera:WorldToViewportPoint(pos)
                if onScreen then
                    local sd = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    local wd = (pos - origin).Magnitude
                    if sd < bestD and wd <= CONFIG.AimMaxDist then
                        if not CONFIG.AimWallCheck or visibleCheck(origin, pos, { myChar, plr.Character }) then
                            best, bestD = { plr = plr, part = part, pos = pos }, sd
                        end
                    end
                end
            end
        end
    end
    return best
end

-- 相机瞄准（右键按住）
track(RunService.RenderStepped:Connect(function(dt)
    if not isCurrent() then return end
    if fovCircle then
        fovCircle.Visible = CONFIG.ShowFov or CONFIG.CameraAim
        fovCircle.Position = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
        fovCircle.Radius = CONFIG.AimFov
        fovCircle.Color = CONFIG.FovColor
    end
    local holding = CONFIG.CameraAim and (UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) or UserInputService:IsKeyDown(CONFIG.CameraAimKey))
    if holding or CONFIG.SilentAim then
        local t = findAimTarget()
        aimTarget = t
        if holding and t then
            local cf = CFrame.lookAt(Camera.CFrame.Position, t.pos)
            Camera.CFrame = Camera.CFrame:Lerp(cf, math.clamp(1 - CONFIG.AimSmooth, 0.05, 1))
        end
    else
        aimTarget = nil
    end
end))

-- 静默瞄准：hook __namecall 改写 FireServer 的射击方向/命中目标
local mt = getrawmetatable and getrawmetatable(game)
if mt then
    local orig = mt.__namecall
    getgenv().UU_AUST_ORIG_NAMECALL = orig
    pcall(setreadonly, mt, false)
    mt.__namecall = newcclosure(function(self, ...)
        local args = { ... }
        local method = getnamecallmethod()
        if not bypassHook and isCurrent() and CONFIG.SilentAim and method == "FireServer" and aimTarget then
            if CONFIG.SilentKey ~= "None" and not UserInputService:IsKeyDown(Enum.KeyCode[CONFIG.SilentKey]) then
                return orig(self, ...)
            end
            -- 改写参数里的 Vector3 方向 / 位置 / 命中部件
            local tp = aimTarget.pos
            for i = 1, #args do
                local v = args[i]
                if typeof(v) == "Vector3" then
                    local d = (tp - Camera.CFrame.Position)
                    if d.Magnitude > 0.01 then args[i] = d.Unit * (v.Magnitude > 0 and v.Magnitude or d.Magnitude) end
                elseif typeof(v) == "CFrame" then
                    args[i] = CFrame.lookAt(v.Position, tp)
                elseif typeof(v) == "Instance" and v:IsA("BasePart") then
                    -- 保留
                elseif type(v) == "table" then
                    for k, vv in pairs(v) do
                        if typeof(vv) == "Vector3" then
                            local d = (tp - Camera.CFrame.Position)
                            if d.Magnitude > 0.01 then v[k] = d.Unit * d.Magnitude end
                        end
                    end
                end
            end
            return orig(self, unpack(args))
        end
        return orig(self, ...)
    end)
    pcall(setreadonly, mt, true)
end

-- 头部命中框放大
local headOrig = getgenv().UU_AUST_HEAD_ORIG
local function updateHeadHitbox()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local head = getHead(plr)
            if head and head:IsA("BasePart") and head.Parent then
                if CONFIG.HeadHitbox then
                    if not headOrig[head] then headOrig[head] = head.Size end
                    head.Size = Vector3.new(CONFIG.HitboxSize, CONFIG.HitboxSize, CONFIG.HitboxSize)
                elseif headOrig[head] then
                    head.Size = headOrig[head]
                    headOrig[head] = nil
                end
            end
        end
    end
end
track(RunService.Heartbeat:Connect(function()
    if not isCurrent() then return end
    if CONFIG.HeadHitbox then updateHeadHitbox() end
end))

-- 快速射击 / 全自动：按鼠标左键循环触发工具
local lastRapid = 0
track(RunService.Heartbeat:Connect(function()
    if not isCurrent() then return end
    if not (CONFIG.RapidFire or CONFIG.FullAuto) then return end
    if not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then return end
    if tick() - lastRapid < CONFIG.RapidRate then return end
    lastRapid = tick()
    local tool = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Tool")
    if tool and tool:FindFirstChild("Handle") then
        pcall(function() tool:Activate() end)
    end
end))

-- ===== 5. 武器补丁 =====
local weaponBackup = {}
local function patchWeapons()
    local char = LocalPlayer.Character
    if not char then return end
    local tools = {}
    for _, t in ipairs(char:GetChildren()) do if t:IsA("Tool") then tools[#tools + 1] = t end end
    for _, t in ipairs(LocalPlayer.Backpack:GetChildren()) do if t:IsA("Tool") then tools[#tools + 1] = t end end
    for _, tool in ipairs(tools) do
        for _, obj in pairs(tool:GetDescendants()) do
            if obj:IsA("ObjectValue") or obj:IsA("IntValue") or obj:IsA("NumberValue") or obj:IsA("BoolValue") then
                local n = obj.Name:lower()
                local target = nil
                if CONFIG.NoRecoil and (n:find("recoil") or n:find("kick")) then target = 0 end
                if CONFIG.NoSpread and (n:find("spread") or n:find("accuracy")) then target = 0 end
                if CONFIG.InfiniteAmmo and (n:find("ammo") or n:find("mag") or n:find("bullet")) then target = 999999 end
                if CONFIG.FullAuto and (n:find("auto") or n:find("firerate")) then target = true end
                if target ~= nil then
                    if not weaponBackup[obj] then weaponBackup[obj] = obj.Value end
                    pcall(function() obj.Value = target end)
                elseif weaponBackup[obj] then
                    pcall(function() obj.Value = weaponBackup[obj] end)
                end
            end
        end
    end
end
track(RunService.Heartbeat:Connect(function()
    if not isCurrent() then return end
    if CONFIG.NoRecoil or CONFIG.NoSpread or CONFIG.InfiniteAmmo or CONFIG.FullAuto then patchWeapons() end
end))

-- ===== 6. ESP（玩家 / Chams / 血条 / 武器金钱 / 通缉 / 印钞机） =====
local espPool = {}
local function getEspEntry(i)
    if not espPool[i] then
        local box = newDrawing("Square")
        local name = newDrawing("Text")
        local hp = newDrawing("Square")
        local hpBg = newDrawing("Square")
        local tracer = newDrawing("Line")
        espPool[i] = { box = box, name = name, hp = hp, hpBg = hpBg, tracer = tracer }
    end
    return espPool[i]
end
local function hideEsp(e)
    for _, d in pairs(e) do if d then pcall(function() d.Visible = false end) end end
end

-- Chams 容器
local hlFolder = Instance.new("Folder")
hlFolder.Name = "UU_AUST_HL"
hlFolder.Parent = parentGui
local hlMap = {}

track(RunService.RenderStepped:Connect(function()
    if not isCurrent() then return end
    local myPos = getHRP() and getHRP().Position or Vector3.zero
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local idx = 0
    local list = Players:GetPlayers()
    if CONFIG.ESPSort then
        table.sort(list, function(a, b)
            local pa, pb = getHRP and getHRP(), nil
            local ca, cb = a.Character and a.Character:FindFirstChild("HumanoidRootPart"), b.Character and b.Character:FindFirstChild("HumanoidRootPart")
            return (ca and (ca.Position - myPos).Magnitude or 9999) < (cb and (cb.Position - myPos).Magnitude or 9999)
        end)
    end
    for _, plr in ipairs(list) do
        if plr == LocalPlayer then continue end
        local char = plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if root and root.Parent and hum then
            local dist = (root.Position - myPos).Magnitude
            if dist <= CONFIG.ESPTmax then
                idx = idx + 1
                local e = getEspEntry(idx)
                local sp, onScreen = Camera:WorldToViewportPoint(root.Position)
                local headSp = Camera:WorldToViewportPoint(root.Position + Vector3.new(0, 2.5, 0))
                local show = CONFIG.ESPPlayer or CONFIG.ESPHealth or CONFIG.ESPWeapon or CONFIG.ESPMoney or CONFIG.ESPWanted
                if show and onScreen then
                    local h = math.abs(headSp.Y - sp.Y)
                    local w = h * 0.55
                    local x, y = sp.X - w / 2, sp.Y - h / 2
                    if e.box then
                        e.box.Visible = CONFIG.ESPPlayer
                        e.box.Position = Vector2.new(x, y)
                        e.box.Size = Vector2.new(w, h)
                        e.box.Color = CONFIG.ESPWanted and plr.Name:lower():find("wanted") and Color3.fromRGB(255, 60, 60) or CONFIG.FovColor
                        e.box.Thickness = 1.5
                    end
                    if e.hp and e.hpBg then
                        local ratio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
                        e.hpBg.Visible = CONFIG.ESPHealth
                        e.hpBg.Position = Vector2.new(x, y - 8)
                        e.hpBg.Size = Vector2.new(w, 4)
                        e.hpBg.Color = Color3.fromRGB(20, 20, 20)
                        e.hp.Visible = CONFIG.ESPHealth
                        e.hp.Position = Vector2.new(x, y - 8)
                        e.hp.Size = Vector2.new(w * ratio, 4)
                        e.hp.Color = Color3.fromRGB(0, 210, 95):Lerp(Color3.fromRGB(225, 45, 45), 1 - ratio)
                    end
                    local labelParts = {}
                    if CONFIG.ESPPlayer then labelParts[#labelParts + 1] = plr.Name end
                    if CONFIG.ESPWeapon then
                        local tool = char:FindFirstChildOfClass("Tool")
                        if tool then labelParts[#labelParts + 1] = "[" .. tool.Name .. "]" end
                    end
                    if CONFIG.ESPMoney then
                        local cash = plr:FindFirstChild("leaderstats") and plr.leaderstats:FindFirstChildWhichIsA("IntValue")
                        if cash then labelParts[#labelParts + 1] = "$" .. tostring(cash.Value) end
                    end
                    if CONFIG.ESPWanted then
                        for _, o in pairs(plr:GetDescendants()) do
                            if o:IsA("BoolValue") and o.Name:lower():find("wanted") and o.Value then
                                labelParts[#labelParts + 1] = "[通缉]"
                                break
                            end
                        end
                    end
                    labelParts[#labelParts + 1] = math.floor(dist) .. "m"
                    if e.name then
                        e.name.Visible = #labelParts > 0 and show
                        e.name.Position = Vector2.new(x, y - 22)
                        e.name.Text = table.concat(labelParts, " ")
                        e.name.Size = 13
                        e.name.Color = Color3.fromRGB(240, 249, 255)
                        e.name.Outline = true
                    end
                    if e.tracer then
                        e.tracer.Visible = CONFIG.Tracers
                        e.tracer.From = center
                        e.tracer.To = Vector2.new(sp.X, sp.Y)
                        e.tracer.Color = CONFIG.FovColor
                        e.tracer.Thickness = 1
                    end
                else
                    hideEsp(e)
                end
                -- Chams（Highlight）
                if CONFIG.Chams then
                    local hl = hlMap[plr]
                    if not hl or hl.Parent ~= hlFolder then
                        hl = Instance.new("Highlight")
                        hl.FillTransparency = 0.6
                        hl.Parent = hlFolder
                        hlMap[plr] = hl
                    end
                    hl.Adornee = char
                    hl.Enabled = true
                    hl.FillColor = CONFIG.FovColor
                    hl.OutlineColor = Color3.fromRGB(255, 255, 255)
                elseif hlMap[plr] then
                    pcall(function() hlMap[plr]:Destroy() end)
                    hlMap[plr] = nil
                end
            else
                hideEsp(getEspEntry(idx))
            end
        end
    end
    for i = idx + 1, #espPool do hideEsp(espPool[i]) end
end))

-- 场景物体 ESP（印钞机 / 现金 / 货物）—— 缝合开源印钞机 ESP 的识别逻辑
local objEspGui = Instance.new("ScreenGui")
objEspGui.Name = "UU_AUST_PRINT"
objEspGui.ResetOnSpawn = false
objEspGui.IgnoreGuiInset = true
objEspGui.Parent = parentGui
local objLabels = {}
local function matchObject(obj)
    if not (obj:IsA("Model") or obj:IsA("BasePart")) then return nil end
    local n = obj.Name:lower()
    if CONFIG.ESPPrinter and n:find("printer") then return "印钞机", Color3.fromRGB(0, 210, 95) end
    if CONFIG.ESPCash and (n:find("cash") or n:find("money") or n:find("atm") or n:find("bank")) then return "现金", Color3.fromRGB(255, 215, 0) end
    if CONFIG.ESPCargo and (n:find("cargo") or n:find("crate") or n:find("stash") or n:find("loot")) then return "货物", Color3.fromRGB(56, 189, 248) end
    return nil
end
local function getObjPos(obj)
    if obj:IsA("Model") then
        local ok, cf, size = pcall(obj.GetBoundingBox, obj)
        if ok then return cf.Position end
        local p = obj:FindFirstChildWhichIsA("BasePart")
        return p and p.Position
    elseif obj:IsA("BasePart") then
        return obj.Position
    end
end
local lastObjScan, objList = 0, {}
track(RunService.RenderStepped:Connect(function()
    if not isCurrent() then return end
    if not (CONFIG.ESPPrinter or CONFIG.ESPCash or CONFIG.ESPCargo) then
        for _, l in pairs(objLabels) do l.Visible = false end
        return
    end
    if tick() - lastObjScan > 2 then
        lastObjScan = tick()
        table.clear(objList)
        for _, obj in ipairs(Workspace:GetDescendants()) do
            local kind, col = matchObject(obj)
            if kind then objList[#objList + 1] = { obj = obj, kind = kind, col = col } end
        end
    end
    local myPos = getHRP() and getHRP().Position or Vector3.zero
    local used = 0
    for i, item in ipairs(objList) do
        local obj = item.obj
        if obj and obj.Parent then
            local pos = getObjPos(obj)
            if pos then
                local dist = (pos - myPos).Magnitude
                if dist <= CONFIG.ESPTmax then
                    local sp, on = Camera:WorldToViewportPoint(pos)
                    if on then
                        used = used + 1
                        local l = objLabels[used]
                        if not l then
                            l = Instance.new("TextLabel")
                            l.BackgroundTransparency = 1
                            l.Font = Enum.Font.GothamBold
                            l.TextSize = 13
                            l.TextStrokeTransparency = 0.3
                            l.Parent = objEspGui
                            objLabels[used] = l
                        end
                        l.Visible = true
                        l.Position = UDim2.new(0, sp.X, 0, sp.Y)
                        l.TextColor3 = dist < 35 and Color3.fromRGB(0, 210, 95) or (dist > 140 and Color3.fromRGB(225, 45, 45) or item.col)
                        l.Text = "▲ " .. item.kind .. " " .. math.floor(dist) .. "m"
                    end
                end
            end
        end
    end
    for i = used + 1, #objLabels do objLabels[i].Visible = false end
end))

-- ===== 7. 移动 =====
local noclipOrig = {}
track(RunService.Stepped:Connect(function()
    if not isCurrent() then return end
    local char = LocalPlayer.Character
    if not char then return end
    if CONFIG.Noclip then
        for _, part in pairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide then
                if noclipOrig[part] == nil then noclipOrig[part] = true end
                part.CanCollide = false
            end
        end
    else
        for part, _ in pairs(noclipOrig) do
            pcall(function() if part and part.Parent then part.CanCollide = true end end)
        end
        table.clear(noclipOrig)
    end
end))

track(RunService.Heartbeat:Connect(function()
    if not isCurrent() then return end
    local hum = getHum()
    if not hum then return end
    if CONFIG.WalkSpeed then hum.WalkSpeed = CONFIG.WalkSpeedVal end
    if CONFIG.JumpPower then hum.JumpPower = CONFIG.JumpPowerVal end
    if CONFIG.InfStamina then
        for _, v in pairs(LocalPlayer.Character:GetDescendants()) do
            if v:IsA("NumberValue") and v.Name:lower():find("stamina") then v.Value = 9999 end
        end
    end
end))

-- 无限跳
track(UserInputService.JumpRequest:Connect(function()
    if not isCurrent() or not CONFIG.InfJump then return end
    local hum = getHum()
    if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
end))

-- 飞行
local flyBV = nil
local function stopFly()
    if flyBV then pcall(function() flyBV:Destroy() end) flyBV = nil end
end
track(RunService.Heartbeat:Connect(function()
    if not isCurrent() then return end
    local root = getHRP()
    if not root then stopFly() return end
    if not CONFIG.Fly then stopFly() return end
    if not flyBV then
        flyBV = Instance.new("BodyVelocity")
        flyBV.Velocity = Vector3.zero
        flyBV.MaxForce = Vector3.new(1e9, 1e9, 1e9)
        flyBV.Parent = root
    end
    local hum = getHum()
    if hum then hum.PlatformStand = true end
    local dir = Vector3.zero
    if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + Camera.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - Camera.CFrame.LookVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - Camera.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + Camera.CFrame.RightVector end
    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.new(0, 1, 0) end
    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.new(0, 1, 0) end
    flyBV.Velocity = dir.Unit * CONFIG.FlySpeed
end))
local function flyOff()
    stopFly()
    local hum = getHum()
    if hum then hum.PlatformStand = false end
end

-- 滑翔 / 自动滑翔到印钞机
track(RunService.Heartbeat:Connect(function(dt)
    if not isCurrent() then return end
    if not (CONFIG.Glide or CONFIG.GlideToPrinter) then return end
    local root = getHRP()
    if not root then return end
    local hum = getHum()
    if hum and hum:GetState() == Enum.HumanoidStateType.Freefall then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
    root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, math.max(root.AssemblyLinearVelocity.Y, -5), root.AssemblyLinearVelocity.Z)
    if CONFIG.GlideToPrinter then
        local best, bestD = nil, math.huge
        for _, it in ipairs(objList) do
            if it.kind == "印钞机" and it.obj and it.obj.Parent then
                local p = getObjPos(it.obj)
                if p then
                    local d = (p - root.Position).Magnitude
                    if d < bestD then best, bestD = p, d end
                end
            end
        end
        if best and bestD > 6 then
            root.CFrame = CFrame.lookAt(root.Position, best)
            root.AssemblyLinearVelocity = (best - root.Position).Unit * 65 + Vector3.new(0, 8, 0)
        end
    end
end))

-- ===== 8. 刷钱 / 远程（自适应扫描，pcall 保护） =====
local function fireRemote(obj, ...)
    if not obj then return false end
    local ok = pcall(function() obj:FireServer(...) end)
    return ok
end
track(RunService.Heartbeat:Connect(function()
    if not isCurrent() then return end
    local t = tick()
    if CONFIG.AutoClaimCash and t - (getgenv().UU_AUST_LAST_CLAIM or 0) > 5 then
        getgenv().UU_AUST_LAST_CLAIM = t
        for _, r in ipairs(remotesCache) do
            if r.Name:lower():find("claim") or r.Name:lower():find("freecash") then
                if fireRemote(r) then break end
            end
        end
    end
    if CONFIG.AutoBail and t - (getgenv().UU_AUST_LAST_BAIL or 0) > 10 then
        getgenv().UU_AUST_LAST_BAIL = t
        for _, r in ipairs(remotesCache) do
            if r.Name:lower():find("bail") then fireRemote(r) break end
        end
    end
    if CONFIG.AutoDeposit and t - (getgenv().UU_AUST_LAST_DEP or 0) > 8 then
        getgenv().UU_AUST_LAST_DEP = t
        for _, r in ipairs(remotesCache) do
            if r.Name:lower():find("deposit") then fireRemote(r, "All") break end
        end
    end
end))

-- 自动印钞机收割：靠近印钞机自动按 E / 触发 ProximityPrompt
local function collectNearestPrinter()
    local root = getHRP()
    if not root then return end
    local best, bestD = nil, 12
    for _, it in ipairs(objList) do
        if it.kind == "印钞机" and it.obj and it.obj.Parent then
            local p = getObjPos(it.obj)
            if p then
                local d = (p - root.Position).Magnitude
                if d < bestD then best, bestD = it.obj, d end
            end
        end
    end
    if best then
        for _, pr in ipairs(best:GetDescendants()) do
            if pr:IsA("ProximityPrompt") then
                pcall(function() fireproximityprompt(pr) end)
                break
            end
        end
    end
end
track(RunService.Heartbeat:Connect(function()
    if not isCurrent() or not CONFIG.AutoPrinterFarm then return end
    if tick() - (getgenv().UU_AUST_LAST_PRINT or 0) > 1.5 then
        getgenv().UU_AUST_LAST_PRINT = tick()
        collectNearestPrinter()
    end
end))

-- ===== 9. 娱乐功能 =====
local rainbowHue = 0
local orbitParts = {}
local function clearOrbitParts()
    for _, p in ipairs(orbitParts) do pcall(function() p:Destroy() end) end
    table.clear(orbitParts)
end
local function firework()
    local root = getHRP()
    if not root then return end
    local col = Color3.fromHSV(math.random(), 0.9, 1)
    local count = 28
    for i = 1, count do
        local p = Instance.new("Part")
        p.Size = Vector3.new(0.4, 0.4, 0.4)
        p.Color = Color3.fromHSV(i / count, 1, 1)
        p.Material = Enum.Material.Neon
        p.CanCollide = false
        p.Anchored = true
        p.Position = root.Position + Vector3.new(0, 12, 0)
        p.Parent = fxGui
        local dir = Vector3.new(math.random(-1, 1), math.random(-0.3, 1), math.random(-1, 1)).Unit * math.random(12, 28)
        local bv = Instance.new("BodyVelocity")
        bv.Velocity = dir
        bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
        bv.Parent = p
        Debris:AddItem(p, 2.2)
        orbitParts[#orbitParts + 1] = p
    end
end
local trailConn = nil
local function setRainbowTrail(on)
    if trailConn then trailConn:Disconnect() trailConn = nil end
    if not on then
        for _, c in ipairs(LocalPlayer.Character:GetDescendants()) do
            if c.Name == "UU_RainbowTrail" then pcall(function() c:Destroy() end) end
        end
        return
    end
    local function attach()
        local c = LocalPlayer.Character
        local root = c and c:FindFirstChild("HumanoidRootPart")
        if not root or root:FindFirstChild("UU_RainbowTrail") then return end
        local a = Instance.new("Attachment")
        a.Name = "UU_RainbowTrail"
        a.Parent = root
        local tr = Instance.new("Trail")
        tr.Attachment0 = a
        tr.Attachment1 = a
        tr.Lifetime = 1.5
        tr.Parent = root
        trailConn = track(RunService.Heartbeat:Connect(function()
            if not isCurrent() or not CONFIG.RainbowTrail then return end
            local hue = (tick() * 0.3) % 1
            tr.Color = ColorSequence.new(Color3.fromHSV(hue, 1, 1))
        end))
    end
    attach()
    track(LocalPlayer.CharacterAdded:Connect(attach))
end
local function applyBodyScale(v)
    local c = LocalPlayer.Character
    local hum = c and c:FindFirstChildOfClass("Humanoid")
    if hum then pcall(function() hum.BodyScale = v end) end
end
local function applyInvisible(on)
    local c = LocalPlayer.Character
    if not c then return end
    for _, p in pairs(c:GetDescendants()) do
        if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
            pcall(function() p.Transparency = on and 0.92 or 0 end)
        end
    end
end
local function applyTitle()
    local c = LocalPlayer.Character
    local head = c and c:FindFirstChild("Head")
    if not head then return end
    local old = head:FindFirstChild("UU_Title")
    if old then old:Destroy() end
    local bb = Instance.new("BillboardGui")
    bb.Name = "UU_Title"
    bb.Size = UDim2.new(0, 180, 0, 40)
    bb.StudsOffset = Vector3.new(0, 2.5, 0)
    bb.AlwaysOnTop = true
    bb.Parent = head
    local tl = Instance.new("TextLabel")
    tl.Size = UDim2.new(1, 0, 1, 0)
    tl.BackgroundTransparency = 1
    tl.Text = "✦ UU ✦"
    tl.Font = Enum.Font.GothamBold
    tl.TextSize = 18
    tl.TextColor3 = Color3.fromRGB(0, 150, 255)
    tl.TextStrokeTransparency = 0.4
    tl.Parent = bb
end

track(RunService.Heartbeat:Connect(function()
    if not isCurrent() then return end
    rainbowHue = (rainbowHue + 0.005) % 1
    if CONFIG.RainbowChar then
        local c = LocalPlayer.Character
        if c then
            for i, p in ipairs(c:GetDescendants()) do
                if p:IsA("BasePart") then pcall(function() p.Color = Color3.fromHSV((rainbowHue + i * 0.06) % 1, 1, 1) end) end
            end
        end
    end
    if CONFIG.FreezeOthers then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer then
                local root = getHRP and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
                if root then pcall(function() root.Anchored = true end) end
            end
        end
    end
    if CONFIG.OrbitPart then
        local root = getHRP()
        if root then
            if #orbitParts < CONFIG.OrbitRadius then
                for i = 1, CONFIG.OrbitRadius - #orbitParts do
                    local p = Instance.new("Part")
                    p.Size = Vector3.new(0.6, 0.6, 0.6)
                    p.Shape = Enum.PartType.Ball
                    p.Material = Enum.Material.Neon
                    p.CanCollide = false
                    p.Anchored = true
                    p.Color = Color3.fromHSV(i / CONFIG.OrbitRadius, 1, 1)
                    p.Parent = fxGui
                    orbitParts[#orbitParts + 1] = p
                end
            end
            for i, p in ipairs(orbitParts) do
                local ang = tick() * CONFIG.OrbitSpeed + (i / #orbitParts) * math.pi * 2
                p.CFrame = CFrame.new(root.Position + Vector3.new(math.cos(ang) * CONFIG.OrbitRadius, math.sin(ang * 2) * 2, math.sin(ang) * CONFIG.OrbitRadius))
            end
        end
    elseif #orbitParts > 0 then
        clearOrbitParts()
    end
end))
local function unfreezeOthers()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            if root then pcall(function() root.Anchored = false end) end
        end
    end
end

-- 通用：全亮 / 夜视 / 切夜晚 / 自定义FOV / 防挂机 / FPS
local function setFullBright(on)
    pcall(function()
        if on then
            if not getgenv().UU_AUST_LIGHT then
                local l = Instance.new("Ambient")
                l.Name = "UU_AUST_LIGHT"
                l.Ambient = Color3.new(1, 1, 1)
                l.OutdoorAmbient = Color3.new(1, 1, 1)
                l.Brightness = 2
                l.Parent = game:GetService("Lighting")
                getgenv().UU_AUST_LIGHT = l
            end
        elseif getgenv().UU_AUST_LIGHT then
            getgenv().UU_AUST_LIGHT:Destroy()
            getgenv().UU_AUST_LIGHT = nil
        end
    end)
end
local oldClockTime = game:GetService("Lighting").ClockTime
local function setNight(on)
    pcall(function() game:GetService("Lighting").ClockTime = on and 23 or oldClockTime end)
end
local function setNightVision(on)
    pcall(function()
        game:GetService("Lighting").ColorShift_Top = on and Color3.fromRGB(0, 255, 120) or Color3.new(0, 0, 0)
        game:GetService("Lighting").ColorShift_Bottom = on and Color3.fromRGB(0, 120, 60) or Color3.new(0, 0, 0)
        game:GetService("Lighting").Ambient = on and Color3.fromRGB(80, 255, 140) or Color3.new(0.5, 0.5, 0.5)
    end)
end
track(RunService.RenderStepped:Connect(function()
    if not isCurrent() then return end
    if CONFIG.CustomFOV then Camera.FieldOfView = CONFIG.FOVValue end
end))
track(LocalPlayer.Idled:Connect(function()
    if not isCurrent() or not CONFIG.AntiAFK then return end
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
end))

-- 自定义准星
local cross = Instance.new("Frame")
cross.Name = "UU_Cross"
cross.Size = UDim2.new(0, 4, 0, 4)
cross.Position = UDim2.new(0.5, -2, 0.5, -2)
cross.BackgroundColor3 = Color3.fromRGB(0, 150, 255)
cross.BorderSizePixel = 0
cross.Visible = false
cross.Parent = fxGui

-- FPS 显示
local fpsLabel = Instance.new("TextLabel")
fpsLabel.Size = UDim2.new(0, 130, 0, 24)
fpsLabel.Position = UDim2.new(0, 10, 0, 10)
fpsLabel.BackgroundTransparency = 1
fpsLabel.TextColor3 = Color3.fromRGB(0, 150, 255)
fpsLabel.Font = Enum.Font.Code
fpsLabel.TextSize = 14
fpsLabel.TextXAlignment = Enum.TextXAlignment.Left
fpsLabel.Visible = false
fpsLabel.Parent = fxGui
local fpsFrames, fpsTimer = 0, tick()
track(RunService.RenderStepped:Connect(function()
    if not isCurrent() then return end
    cross.Visible = CONFIG.Crosshair
    fpsLabel.Visible = CONFIG.FPSDisplay
    fpsFrames = fpsFrames + 1
    if tick() - fpsTimer >= 1 then
        fpsLabel.Text = "UU | " .. fpsFrames .. " FPS"
        fpsFrames, fpsTimer = 0, tick()
    end
end))

-- 角色重生续接状态
track(LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.4)
    if not isCurrent() then return end
    if CONFIG.Invisible then applyInvisible(true) end
    if CONFIG.GiantMode then applyBodyScale(1.8) end
    if CONFIG.MiniMode then applyBodyScale(0.6) end
    if CONFIG.Title then applyTitle() end
end))

-- 卸载还原
Library:OnUnload(function()
    isCurrent = function() return false end
    cleanupOld()
    flyOff()
    setFullBright(false)
    setNightVision(false)
    setRainbowTrail(false)
    unfreezeOthers()
    clearOrbitParts()
    if fovCircle then pcall(function() fovCircle:Remove() end) end
end)
-- ===== 10. Obsidian 页签绑定 =====
local Tabs = {
    Combat  = Window:AddTab("战斗/瞄准", "crosshair"),
    Visual  = Window:AddTab("透视", "eye"),
    Weapon  = Window:AddTab("武器/移动", "zap"),
    Money   = Window:AddTab("刷钱/远程", "wallet"),
    Fun     = Window:AddTab("娱乐", "sparkles"),
    Misc    = Window:AddTab("通用/设置", "settings"),
}

-- 战斗/瞄准
local cLeft = Tabs.Combat:AddLeftGroupbox("静默 / 相机瞄准")
cLeft:AddToggle("SilentAim", { Text = "静默瞄准 (Silent Aim)", Default = false, Callback = function(v) CONFIG.SilentAim = v end })
cLeft:AddDropdown("AimPart", { Text = "瞄准部位", Values = { "Head", "HumanoidRootPart", "UpperTorso" }, Default = "Head", Callback = function(v) CONFIG.AimPart = v end })
cLeft:AddDropdown("SilentKey", { Text = "静默按键", Values = { "None", "Q", "E", "F", "X", "Z" }, Default = "None", Callback = function(v) CONFIG.SilentKey = v end })
cLeft:AddSlider("AimFov", { Text = "FOV 范围", Default = 120, Min = 20, Max = 400, Rounding = 0, Callback = function(v) CONFIG.AimFov = v end })
cLeft:AddSlider("AimMaxDist", { Text = "瞄准距离", Default = 400, Min = 50, Max = 1000, Rounding = 0, Callback = function(v) CONFIG.AimMaxDist = v end })
cLeft:AddSlider("AimSmooth", { Text = "平滑度", Default = 0.35, Min = 0, Max = 0.9, Rounding = 2, Callback = function(v) CONFIG.AimSmooth = v end })
cLeft:AddSlider("AimPrediction", { Text = "预判", Default = 0.1, Min = 0, Max = 0.5, Rounding = 2, Callback = function(v) CONFIG.AimPrediction = v end })
cLeft:AddToggle("AimWallCheck", { Text = "可见检查(不穿墙)", Default = true, Callback = function(v) CONFIG.AimWallCheck = v end })
cLeft:AddToggle("AimTeamCheck", { Text = "队伍检查", Default = true, Callback = function(v) CONFIG.AimTeamCheck = v end })
cLeft:AddToggle("CameraAim", { Text = "相机瞄准(右键)", Default = false, Callback = function(v) CONFIG.CameraAim = v end })
cLeft:AddToggle("ShowFov", { Text = "显示 FOV 圈", Default = false, Callback = function(v) CONFIG.ShowFov = v end })
cLeft:AddColorPicker("FovColor", { Text = "圈/ESP 颜色", Default = Color3.fromRGB(0, 150, 255), Callback = function(v) CONFIG.FovColor = v end })

local cRight = Tabs.Combat:AddRightGroupbox("命中 / 射速")
cRight:AddToggle("HeadHitbox", { Text = "头部命中框放大", Default = false, Callback = function(v) CONFIG.HeadHitbox = v end })
cRight:AddSlider("HitboxSize", { Text = "命中框大小", Default = 3.5, Min = 1, Max = 12, Rounding = 1, Callback = function(v) CONFIG.HitboxSize = v end })
cRight:AddToggle("RapidFire", { Text = "快速射击", Default = false, Callback = function(v) CONFIG.RapidFire = v end })
cRight:AddSlider("RapidRate", { Text = "射击间隔", Default = 0.08, Min = 0.02, Max = 0.4, Rounding = 2, Callback = function(v) CONFIG.RapidRate = v end })
cRight:AddToggle("FullAuto", { Text = "全自动", Default = false, Callback = function(v) CONFIG.FullAuto = v end })

-- 透视
local vLeft = Tabs.Visual:AddLeftGroupbox("玩家 ESP")
vLeft:AddToggle("ESPPlayer", { Text = "玩家方框", Default = false, Callback = function(v) CONFIG.ESPPlayer = v end })
vLeft:AddToggle("ESPHealth", { Text = "血条", Default = false, Callback = function(v) CONFIG.ESPHealth = v end })
vLeft:AddToggle("ESPWeapon", { Text = "手持武器", Default = false, Callback = function(v) CONFIG.ESPWeapon = v end })
vLeft:AddToggle("ESPMoney", { Text = "金钱显示", Default = false, Callback = function(v) CONFIG.ESPMoney = v end })
vLeft:AddToggle("ESPWanted", { Text = "通缉标记", Default = false, Callback = function(v) CONFIG.ESPWanted = v end })
vLeft:AddToggle("Chams", { Text = "Chams 透视", Default = false, Callback = function(v) CONFIG.Chams = v end })
vLeft:AddToggle("Tracers", { Text = "追踪线", Default = false, Callback = function(v) CONFIG.Tracers = v end })
vLeft:AddSlider("ESPTmax", { Text = "最大距离", Default = 600, Min = 50, Max = 1500, Rounding = 0, Callback = function(v) CONFIG.ESPTmax = v end })
vLeft:AddToggle("ESPSort", { Text = "按距离排序", Default = false, Callback = function(v) CONFIG.ESPSort = v end })

local vRight = Tabs.Visual:AddRightGroupbox("物品 / 场景 ESP")
vRight:AddToggle("ESPPrinter", { Text = "印钞机 ESP", Default = false, Callback = function(v) CONFIG.ESPPrinter = v end })
vRight:AddToggle("ESPCash", { Text = "现金/ATM/银行 ESP", Default = false, Callback = function(v) CONFIG.ESPCash = v end })
vRight:AddToggle("ESPCargo", { Text = "货物/箱子 ESP", Default = false, Callback = function(v) CONFIG.ESPCargo = v end })

-- 武器/移动
local wLeft = Tabs.Weapon:AddLeftGroupbox("武器补丁")
wLeft:AddToggle("NoRecoil", { Text = "无后坐力", Default = false, Callback = function(v) CONFIG.NoRecoil = v end })
wLeft:AddToggle("NoSpread", { Text = "无扩散", Default = false, Callback = function(v) CONFIG.NoSpread = v end })
wLeft:AddToggle("InfiniteAmmo", { Text = "无限弹药(本地)", Default = false, Callback = function(v) CONFIG.InfiniteAmmo = v end })
wLeft:AddToggle("AutoReload", { Text = "自动换弹", Default = false, Callback = function(v) CONFIG.AutoReload = v end })
wLeft:AddToggle("InstantLockpick", { Text = "瞬开锁", Default = false, Callback = function(v) CONFIG.InstantLockpick = v end })
wLeft:AddToggle("FastMelee", { Text = "快速近战", Default = false, Callback = function(v) CONFIG.FastMelee = v end })

local wRight = Tabs.Weapon:AddRightGroupbox("移动")
wRight:AddToggle("Noclip", { Text = "穿墙", Default = false, Callback = function(v) CONFIG.Noclip = v end })
wRight:AddToggle("WalkSpeed", { Text = "加速", Default = false, Callback = function(v) CONFIG.WalkSpeed = v end })
wRight:AddSlider("WalkSpeedVal", { Text = "移动速度", Default = 32, Min = 16, Max = 120, Rounding = 0, Callback = function(v) CONFIG.WalkSpeedVal = v end })
wRight:AddToggle("JumpPower", { Text = "跳跃力", Default = false, Callback = function(v) CONFIG.JumpPower = v end })
wRight:AddSlider("JumpPowerVal", { Text = "跳跃高度", Default = 60, Min = 50, Max = 200, Rounding = 0, Callback = function(v) CONFIG.JumpPowerVal = v end })
wRight:AddToggle("InfStamina", { Text = "无限体力", Default = false, Callback = function(v) CONFIG.InfStamina = v end })
wRight:AddToggle("InfJump", { Text = "无限跳", Default = false, Callback = function(v) CONFIG.InfJump = v end })
wRight:AddToggle("Fly", { Text = "飞行(WASD/空格/Ctrl)", Default = false, Callback = function(v) CONFIG.Fly = v if not v then flyOff() end end })
wRight:AddSlider("FlySpeed", { Text = "飞行速度", Default = 60, Min = 20, Max = 200, Rounding = 0, Callback = function(v) CONFIG.FlySpeed = v end })
wRight:AddToggle("Glide", { Text = "防坠落滑翔", Default = false, Callback = function(v) CONFIG.Glide = v end })
wRight:AddToggle("GlideToPrinter", { Text = "自动滑翔到印钞机", Default = false, Callback = function(v) CONFIG.GlideToPrinter = v end })

-- 刷钱/远程
local mLeft = Tabs.Money:AddLeftGroupbox("自动赚钱 / 远程")
mLeft:AddToggle("AutoClaimCash", { Text = "自动领免费现金", Default = false, Callback = function(v) CONFIG.AutoClaimCash = v end })
mLeft:AddToggle("AutoPrinterFarm", { Text = "自动收割印钞机", Default = false, Callback = function(v) CONFIG.AutoPrinterFarm = v end })
mLeft:AddToggle("AutoDeposit", { Text = "自动存钱", Default = false, Callback = function(v) CONFIG.AutoDeposit = v end })
mLeft:AddToggle("AutoBail", { Text = "自动保释", Default = false, Callback = function(v) CONFIG.AutoBail = v end })
mLeft:AddButton({ Text = "重新扫描游戏 Remote", Func = function() scanRemotes() notify("已扫描到 " .. #remotesCache .. " 个远程") end })
mLeft:AddLabel("注: 远程类功能按名称自适应匹配，不同服可能需手动触发")

-- 娱乐
local fLeft = Tabs.Fun:AddLeftGroupbox("特效")
fLeft:AddButton({ Text = "烟花秀", Func = function() firework() end })
fLeft:AddToggle("RainbowTrail", { Text = "彩虹拖尾", Default = false, Callback = function(v) CONFIG.RainbowTrail = v setRainbowTrail(v) end })
fLeft:AddToggle("RainbowChar", { Text = "彩虹人", Default = false, Callback = function(v) CONFIG.RainbowChar = v end })
fLeft:AddToggle("OrbitPart", { Text = "星环环绕", Default = false, Callback = function(v) CONFIG.OrbitPart = v end })
fLeft:AddSlider("OrbitRadius", { Text = "星环半径", Default = 12, Min = 4, Max = 40, Rounding = 0, Callback = function(v) CONFIG.OrbitRadius = v end })
fLeft:AddSlider("OrbitSpeed", { Text = "星环转速", Default = 2, Min = 0.5, Max = 8, Rounding = 1, Callback = function(v) CONFIG.OrbitSpeed = v end })
fLeft:AddToggle("Title", { Text = "UU 头顶称号", Default = false, Callback = function(v) CONFIG.Title = v if v then applyTitle() else local h = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Head") local t = h and h:FindFirstChild("UU_Title") if t then t:Destroy() end end end })
fLeft:AddToggle("NightVision", { Text = "夜视增亮", Default = false, Callback = function(v) CONFIG.NightVision = v setNightVision(v) end })
fLeft:AddToggle("SetNight", { Text = "切换夜晚", Default = false, Callback = function(v) CONFIG.SetNight = v setNight(v) end })

local fRight = Tabs.Fun:AddRightGroupbox("搞怪")
fRight:AddToggle("GiantMode", { Text = "巨人模式", Default = false, Callback = function(v) CONFIG.GiantMode = v applyBodyScale(v and 1.8 or (CONFIG.MiniMode and 0.6 or 1)) end })
fRight:AddToggle("MiniMode", { Text = "迷你模式", Default = false, Callback = function(v) CONFIG.MiniMode = v applyBodyScale(v and 0.6 or (CONFIG.GiantMode and 1.8 or 1)) end })
fRight:AddToggle("Invisible", { Text = "本地隐身", Default = false, Callback = function(v) CONFIG.Invisible = v applyInvisible(v) end })
fRight:AddToggle("FreezeOthers", { Text = "定身全服", Default = false, Callback = function(v) CONFIG.FreezeOthers = v if not v then unfreezeOthers() end end })
fRight:AddButton({ Text = "拉近全服玩家", Func = function() local r = getHRP() if not r then return end for _, p in ipairs(Players:GetPlayers()) do if p ~= LocalPlayer then local pr = p.Character and p.Character:FindFirstChild("HumanoidRootPart") if pr then pcall(function() pr.CFrame = r.CFrame * CFrame.new(math.random(-5,5), 0, math.random(-5,5)) end) end end end end })
fRight:AddButton({ Text = "自动跳舞(循环)", Func = function() local hum = getHum() if hum then for i = 1, 3 do task.spawn(function() for j = 1, 20 do pcall(function() hum:ChangeState(Enum.HumanoidStateType.Jumping) end) task.wait(0.3) end end) end end end })

-- 通用/设置
local sLeft = Tabs.Misc:AddLeftGroupbox("通用")
sLeft:AddToggle("AntiAFK", { Text = "防挂机", Default = false, Callback = function(v) CONFIG.AntiAFK = v end })
sLeft:AddToggle("FullBright", { Text = "全亮", Default = false, Callback = function(v) CONFIG.FullBright = v setFullBright(v) end })
sLeft:AddToggle("CustomFOV", { Text = "自定义相机 FOV", Default = false, Callback = function(v) CONFIG.CustomFOV = v if not v then Camera.FieldOfView = 70 end end })
sLeft:AddSlider("FOVValue", { Text = "FOV 数值", Default = 70, Min = 50, Max = 120, Rounding = 0, Callback = function(v) CONFIG.FOVValue = v end })
sLeft:AddToggle("Crosshair", { Text = "自定义准星", Default = false, Callback = function(v) CONFIG.Crosshair = v end })
sLeft:AddToggle("FPSDisplay", { Text = "FPS 显示", Default = false, Callback = function(v) CONFIG.FPSDisplay = v end })
sLeft:AddButton({ Text = "服务器跳转", Func = function() pcall(function() game:GetService("TeleportService"):Teleport(game.PlaceId, LocalPlayer) end) end })
sLeft:AddButton({ Text = "换服务器", Func = function()
    task.spawn(function()
        local ok, data = pcall(function() return HttpService:JSONDecode(game:HttpGet("https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100")) end)
        if ok and data and data.data then
            for _, s in ipairs(data.data) do
                if s.playing < s.maxPlayers and s.id ~= game.JobId then
                    game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, s.id, LocalPlayer)
                    break
                end
            end
        end
    end)
end })

if ThemeManager then
    ThemeManager:SetLibrary(Library)
    ThemeManager:SetFolder("UU/Austerity")
    ThemeManager:ApplyToTab(Tabs.Misc)
end
if SaveManager then
    SaveManager:SetLibrary(Library)
    SaveManager:SetFolder("UU/Austerity")
    SaveManager:BuildConfigSection(Tabs.Misc)
end

Library:SetWatermark("UU 紧缩政策 | " .. os.date("%H:%M"))
Library:SetWatermarkVisibility(true)

print("[UU] 3/3 UU 紧缩政策 Obsidian 全能版已就绪")
notify("UU 紧缩政策 Obsidian 全能版已加载 | RightShift 开关菜单")
