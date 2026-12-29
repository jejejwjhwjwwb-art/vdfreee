local __TIAN_SRC = [=[
local originalPrint = print
local function logQuiet(...) end
local CoreGui = game:GetService("CoreGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Lighting = game:GetService("Lighting")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = Players.LocalPlayer

local TianHubState = getgenv().TianHubState or {}
getgenv().TianHubState = TianHubState
TianHubState.AutoCrouch = TianHubState.AutoCrouch == true

_G.TianMotionUpdate = function(tr, pos, now, eng)
    local buf = tr.buf
    if not buf then buf = {}; tr.buf = buf end
    buf[#buf + 1] = { t = now, p = Vector3.new(pos.X, 0, pos.Z) }
    while #buf > 2 and now - buf[1].t > 0.4 do table.remove(buf, 1) end
    local n = #buf
    local newest = buf[n]
    local function sampleAt(age)
        local best = buf[1]
        for i = 1, n do
            if now - buf[i].t >= age then best = buf[i] else break end
        end
        return best
    end
    local function velOver(age)
        local sm = sampleAt(age)
        local dt = newest.t - sm.t
        if dt < 0.015 then return nil end
        return (newest.p - sm.p) / dt
    end

    local vRecent = velOver(0.06)
    local vMid = velOver(0.15)
    local sOld, sMid = sampleAt(0.20), sampleAt(0.06)
    local vPrev
    if sMid.t - sOld.t > 0.04 then vPrev = (sMid.p - sOld.p) / (sMid.t - sOld.t) end

    if (not vRecent or vRecent.Magnitude < 2) and eng and eng.Magnitude >= 4 then vRecent = eng end
    if not vRecent then return tr.ema or Vector3.zero, 0.5 end

    local oldest = buf[1]
    if newest.t - oldest.t > 0.25 and (newest.p - oldest.p).Magnitude < 1.2 then
        tr.moving = false
        tr.ema = Vector3.zero
        return Vector3.zero, 1
    end

    local spd = vRecent.Magnitude
    if tr.moving then
        if spd < 2 then tr.moving = false end
    elseif spd > 4 then
        tr.moving = true
    end
    if not tr.moving then
        tr.ema = Vector3.zero
        return Vector3.zero, 1
    end

    local target = vMid or vRecent
    if not tr.ema or tr.ema.Magnitude < 1 then tr.ema = target end
    local dtm = math.clamp(now - (tr.emaT or now), 0, 0.1)
    tr.emaT = now

    if vPrev and vPrev.Magnitude > 3 and vRecent.Magnitude > 3
            and vRecent.Unit:Dot(vPrev.Unit) < 0.75
            and now - (tr.changeAt or -10) > 0.5 then
        tr.changeAt = now
        tr.ema = vRecent
    else
        tr.ema = tr.ema:Lerp(target, 1 - math.exp(-dtm * 10))
    end

    local since = now - (tr.changeAt or -10)
    local conf = since < 0.3 and (0.4 + 0.6 * (since / 0.3)) or 1
    return tr.ema, conf
end

pcall(function() if cleardrawcache then cleardrawcache() end end)

pcall(function()
    if _G.TianConns then
        for _, c in pairs(_G.TianConns) do pcall(function() c:Disconnect() end) end
    end
    _G.TianConns = {}
end)
pcall(function()
    for _, plr in ipairs(game:GetService("Players"):GetPlayers()) do
        local ch = plr.Character
        if ch then
            for _, n in ipairs({ "TianHub_PlayerESP", "TianHub_PlayerTag", "TianHub_ItemESP" }) do
                local o = ch:FindFirstChild(n)
                if o then o:Destroy() end
            end
        end
    end
end)

if CoreGui:FindFirstChild("TianHubUI") then
    CoreGui.TianHubUI:Destroy()
end

local UI = {}
do
    local player = LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui")
    local ContentProvider = game:GetService("ContentProvider")
    local function getGuiParent()
        local ok, h = pcall(function() return gethui and gethui() end)
        if ok and h then return h end
        local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
        if ok2 and cg then
            local okT = pcall(function() local t = Instance.new("Folder"); t.Parent = cg; t:Destroy() end)
            if okT then return cg end
        end
        return playerGui
    end
    local GUI_PARENT = getGuiParent()

    for _, container in ipairs({GUI_PARENT, playerGui, CoreGui}) do
        for _, n in ipairs({"TianHub", "TianHubUI"}) do
            local old = container:FindFirstChild(n)
            if old then old:Destroy() end
        end
    end

    local C = {
        -- Unified black menu shell; purple is reserved for accent/active indicators.
        bg = Color3.fromRGB(9, 9, 11),             -- #09090F
        sidebar = Color3.fromRGB(9, 9, 11),         -- black sidebar base
        panel = Color3.fromRGB(5, 5, 5),            -- #050505 GroupBox/tab base
        panel2 = Color3.fromRGB(5, 5, 5),            -- keep secondary surfaces black
        hover = Color3.fromRGB(5, 5, 5),             -- no purple/gray tab fill on hover/active
        line = Color3.fromRGB(62, 64, 70),
        text = Color3.fromRGB(245, 243, 255),
        muted = Color3.fromRGB(160, 163, 170),
        sub = Color3.fromRGB(205, 208, 215),
        off = Color3.fromRGB(38, 40, 46),
        red = Color3.fromRGB(235, 80, 120),
    }
    local DEFAULT_ACCENT = Color3.fromRGB(255, 255, 255) -- TianHub white

    local HUB_NAME = "TianHub"
    local HUB_VERSION = "v2.0"

    -- ===== HOME TAB: isi sesuai kebutuhan (kosongkan link kalau belum ada) =====
    local HOME_CREATOR   = "TianHub"             -- nama pembuat script
    local HOME_GAME      = "Violence District"   -- game yang didukung
    local HOME_DISCORD   = ""                    -- link discord
    local HOME_WHATSAPP  = "https://chat.whatsapp.com/I6uh1tvS9VA6O6VmqY0x3o?s=cl&p=a&iam=2" -- link saluran WhatsApp
    local HOME_DISCORD_ICON = ""                 -- opsional: rbxassetid://ID gambar logo Discord (kosong = badge gambar otomatis)
    local HOME_WHATSAPP_ICON = ""                -- opsional: rbxassetid://ID gambar logo WhatsApp
    local HOME_LINK      = ""                    -- link lain (website / channel)

    -- Gambar untuk tombol menu GUI, banner menu GUI, dan semua tombol floating fitur.
    local TIANHUB_ASSET = "rbxassetid://87780910057088"
    local LOGO_ASSETS = {
        TIANHUB_ASSET,
    }

    -- Gambar background menu GUI.
    local BG_ASSET = "rbxassetid://114438604045565"
    local LOGO_BG = Color3.fromRGB(8, 8, 10)

    local LOGO_URL = ""
    local LOGO_BASE64 = ""

    local CONFIG_FOLDER = "TianHub"

    local TABS = {
        {Name = "Home",     Icon = "house",    Desc = "Welcome, about and session info"},
        {Name = "Main",     Icon = "layout-dashboard", Desc = "Movement, camera and utilities"},
        {Name = "Survivor", Icon = "user",     Desc = "Generator, parry and survivor abilities"},
        {Name = "Killer",   Icon = "swords",   Desc = "Combat, spear and killer abilities"},
        {Name = "Farm",     Icon = "bot",      Desc = "Auto farm survivor system"},
        {Name = "ESP",      Icon = "eye",      Desc = "Players, map, information and world effects"},
        {Name = "Settings", Icon = "settings", Desc = "Interface, configs and session info"},
    }

    local DESIGN_W, DESIGN_H = 900, 550
    local SIDE_X, SIDE_W = 8, 184
    -- Sidebar and content touch edge-to-edge so the menu reads as one unified surface.
    local CONTENT_X = SIDE_X + SIDE_W

    local animationsEnabled = true
    local keptConnections = {}
    local accent = DEFAULT_ACCENT
    local accentListeners = {}

    local function keep(conn)
        table.insert(keptConnections, conn)
        return conn
    end

    local function onAccent(fn)
        table.insert(accentListeners, fn)
        pcall(fn)
    end

    local function accentText()
        return accent:Lerp(C.text, 0.3)
    end

    local function setAccent(color)
        accent = color
        for _, fn in ipairs(accentListeners) do
            pcall(fn)
        end
    end

    local function create(className, props, parent)
        local obj = Instance.new(className)
        props = props or {}

        -- TIANHUB: samakan transparansi seluruh panel/menu GUI menjadi 20%.
        -- Hanya berlaku untuk GuiObject di dalam ScreenGui, tidak menyentuh ESP/world objects.
        local insideScreenGui = false
        local ancestor = parent
        while ancestor do
            if ancestor:IsA("ScreenGui") then
                insideScreenGui = true
                break
            end
            ancestor = ancestor.Parent
        end

        if insideScreenGui
                and obj:IsA("GuiObject")
                and props.BackgroundColor3 ~= nil
                and props.BackgroundTransparency == nil then
            -- Apply the menu's default glass tint only when a component has no
            -- explicit transparency. Intentional transparent feature rows stay clear.
            props.BackgroundTransparency = 0.20
        end

        for k, v in pairs(props) do
            obj[k] = v
        end
        obj.Parent = parent
        return obj
    end

    local function round(parent, radius)
        return create("UICorner", {CornerRadius = UDim.new(0, radius or 8)}, parent)
    end

    local function outline(parent, thickness, transparency, color)
        return create("UIStroke", {
            Color = color or C.line,
            Thickness = thickness or 1,
            Transparency = transparency or 0.85,
            ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        }, parent)
    end

    -- Palet shimmer GroupBox: satu sumber warna dipakai bersama oleh GroupBox,
    -- cincin menu utama, status FPS, dan sinkronisasi tema. Tanpa local baru
    -- supaya batas 200 local per fungsi tidak terlewati.
    -- Shimmer default = putih premium.
    UI.WhiteShimmer = true
    UI.ShimmerBase = function(color)
        if UI.WhiteShimmer then return Color3.fromRGB(255, 255, 255) end
        return color
    end
    UI.ShimmerBannerColors = function()
        if UI.WhiteShimmer then
            return ColorSequence.new(Color3.fromRGB(255, 255, 255))
        end
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, C.line),
            ColorSequenceKeypoint.new(0.50, accent),
            ColorSequenceKeypoint.new(1.00, C.text),
        })
    end

    UI.ShimmerEdgeColors = function()
        if UI.WhiteShimmer then
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Color3.fromRGB(92, 96, 106)),
                ColorSequenceKeypoint.new(0.18, Color3.fromRGB(232, 236, 244)),
                ColorSequenceKeypoint.new(0.31, Color3.fromRGB(255, 255, 255)),
                ColorSequenceKeypoint.new(0.43, Color3.fromRGB(232, 236, 244)),
                ColorSequenceKeypoint.new(0.68, Color3.fromRGB(92, 96, 106)),
                ColorSequenceKeypoint.new(1.00, Color3.fromRGB(92, 96, 106)),
            })
        end
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, C.line),
            ColorSequenceKeypoint.new(0.18, accent),
            ColorSequenceKeypoint.new(0.31, C.text),
            ColorSequenceKeypoint.new(0.43, accent),
            ColorSequenceKeypoint.new(0.68, C.line),
            ColorSequenceKeypoint.new(1.00, C.line),
        })
    end

    UI.ShimmerGlowColors = function()
        if UI.WhiteShimmer then
            return ColorSequence.new({
                ColorSequenceKeypoint.new(0.00, Color3.fromRGB(70, 73, 82)),
                ColorSequenceKeypoint.new(0.22, Color3.fromRGB(224, 229, 239)),
                ColorSequenceKeypoint.new(0.38, Color3.fromRGB(255, 255, 255)),
                ColorSequenceKeypoint.new(0.52, Color3.fromRGB(224, 229, 239)),
                ColorSequenceKeypoint.new(0.78, Color3.fromRGB(70, 73, 82)),
                ColorSequenceKeypoint.new(1.00, Color3.fromRGB(70, 73, 82)),
            })
        end
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, C.line),
            ColorSequenceKeypoint.new(0.22, accent),
            ColorSequenceKeypoint.new(0.38, C.text),
            ColorSequenceKeypoint.new(0.52, accent),
            ColorSequenceKeypoint.new(0.78, C.line),
            ColorSequenceKeypoint.new(1.00, C.line),
        })
    end

    -- Shimmer melingkar: warna, gradient, dan gerakan sama persis dengan outline GroupBox
    -- (garis tepi berputar + glow luar yang berputar berlawanan arah dan berdenyut).
    -- Dipakai di menu utama & status FPS. Warna otomatis ikut accent/tema.
    local function addShimmerRing(parent, ringThickness, glowThickness, period)
        ringThickness = ringThickness or 2.2
        glowThickness = glowThickness or 3.2
        period = period or 2.7

        local ring = Instance.new("UIStroke")
        ring.Name = "TianHubShimmerRingStroke"
        ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        ring.Color = UI.ShimmerBase(C.line)
        ring.Thickness = ringThickness
        ring.Transparency = 0.04
        ring.Parent = parent

        local ringGrad = Instance.new("UIGradient")
        ringGrad.Name = "TianHubShimmerRing"
        ringGrad.Color = UI.ShimmerEdgeColors()
        ringGrad.Parent = ring

        local glow = Instance.new("UIStroke")
        glow.Name = "TianHubShimmerGlowStroke"
        glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        glow.Color = UI.ShimmerBase(accent)
        glow.Thickness = glowThickness
        glow.Transparency = 0.56
        glow.Parent = parent

        local glowGrad = Instance.new("UIGradient")
        glowGrad.Name = "TianHubShimmerGlow"
        glowGrad.Color = UI.ShimmerGlowColors()
        glowGrad.Parent = glow

        onAccent(function()
            ring.Color = UI.ShimmerBase(C.line)
            glow.Color = UI.ShimmerBase(accent)
            ringGrad.Color = UI.ShimmerEdgeColors()
            glowGrad.Color = UI.ShimmerGlowColors()
        end)

        TweenService:Create(ringGrad,
            TweenInfo.new(period, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = 360 }):Play()
        TweenService:Create(glowGrad,
            TweenInfo.new(period * 1.4, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = -360 }):Play()
        TweenService:Create(glow,
            TweenInfo.new(1.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { Transparency = 0.34, Thickness = glowThickness * 1.25 }):Play()
        return ring, glow
    end

    local function tween(obj, duration, props)
        local d = animationsEnabled and (duration or 0.12) or 0
        local t = TweenService:Create(obj, TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
        t:Play()
        return t
    end

    local function canHover()
        return UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch
    end

    local function bar(parent, w, h, x, y, rot, color)
        local f = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(w, h),
            Position = UDim2.fromOffset(x, y),
            Rotation = rot or 0,
            BackgroundColor3 = color,
            BorderSizePixel = 0,
        }, parent)
        round(f, math.max(1, h / 2))
        return f
    end

    local function makeChevron(parent, color, position, anchor)
        local holder = create("Frame", {
            Size = UDim2.fromOffset(14, 14),
            Position = position,
            AnchorPoint = anchor or Vector2.new(0.5, 0.5),
            BackgroundTransparency = 1,
        }, parent)
        local a = bar(holder, 6.5, 2, 4.8, 6.2, 45, color)
        local b = bar(holder, 6.5, 2, 9.2, 6.2, -45, color)
        return {
            Holder = holder,
            SetColor = function(c)
                a.BackgroundColor3 = c
                b.BackgroundColor3 = c
            end,
        }
    end

    local function makeSearchIcon(parent, color, position)
        local holder = create("Frame", {
            Size = UDim2.fromOffset(16, 16),
            Position = position,
            AnchorPoint = Vector2.new(0, 0.5),
            BackgroundTransparency = 1,
        }, parent)
        local ring = create("Frame", {
            Size = UDim2.fromOffset(10, 10),
            Position = UDim2.fromOffset(1, 1),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
        }, holder)
        round(ring, 5)
        outline(ring, 1.6, 0, color)
        bar(holder, 5, 1.8, 12.4, 12.4, 45, color)
        return holder
    end

    local ICON_PROVIDER_URL = "https://raw.githubusercontent.com/deividcomsono/lucide-roblox-direct/refs/heads/main/source.lua"
    local IconProvider = nil
    local iconObjects = {}

    local function resolveIcon(name)
        if not IconProvider then return nil end
        local ok, asset = pcall(function()
            return IconProvider.GetAsset(name)
        end)
        if ok and type(asset) == "table" and asset.Url then
            return asset
        end
        return nil
    end

    local function makeIcon(parent, iconName, size, color, position, anchor, noLetter)
        local holder = create("Frame", {
            Size = UDim2.fromOffset(size, size),
            Position = position or UDim2.new(),
            AnchorPoint = anchor or Vector2.new(0, 0),
            BackgroundTransparency = 1,
        }, parent)

        local img = create("ImageLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            ImageColor3 = color,
            ScaleType = Enum.ScaleType.Fit,
            Image = "",
            Visible = false,
        }, holder)

        local letter = create("TextLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Text = "",
            TextColor3 = color,
            TextSize = math.max(8, math.floor(size * 0.7)),
            Font = Enum.Font.GothamBold,
            Visible = not noLetter,
        }, holder)

        local currentName = iconName
        local obj = {Holder = holder}
        local curColor = color
        local drawn = create("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
        }, holder)
        local parts = {}

        local function clearDrawn()
            for _, p in ipairs(parts) do pcall(function() p.inst:Destroy() end) end
            parts = {}
        end
        local function rect(w, h, cx, cy, rot, cr)
            local f = create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(cx, cy),
                Size = UDim2.fromOffset(math.max(1, w * size), math.max(1, h * size)),
                Rotation = rot or 0,
                BackgroundColor3 = curColor,
                BorderSizePixel = 0,
            }, drawn)
            create("UICorner", {CornerRadius = UDim.new(cr or 0, 0)}, f)
            if cr and cr > 0 and cr < 1 then
                f:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, math.max(1, cr * size))
            end
            parts[#parts + 1] = {inst = f, kind = "bg"}
            return f
        end
        local function disc(d, cx, cy)
            local f = rect(d, d, cx, cy, 0, 0)
            f:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
            return f
        end
        local function ring(d, cx, cy, th)
            local f = create("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(cx, cy),
                Size = UDim2.fromOffset(d * size, d * size),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
            }, drawn)
            create("UICorner", {CornerRadius = UDim.new(1, 0)}, f)
            local st = create("UIStroke", {Color = curColor, Thickness = th}, f)
            parts[#parts + 1] = {inst = st, kind = "stroke"}
            return f
        end

        function obj.Set(name)
            currentName = name
            -- Prefer remote image assets for every icon. Do not render icons
            -- from primitive Frames; keep the frame-based drawing only as unused
            -- legacy code so existing callers remain compatible.
            local info = resolveIcon(name)
            if info then
                clearDrawn()
                drawn.Visible = false
                letter.Visible = false
                img.Visible = true
                img.Image = info.Url
                img.ImageRectSize = info.ImageRectSize or Vector2.new(0, 0)
                img.ImageRectOffset = info.ImageRectOffset or Vector2.new(0, 0)
            else
                img.Visible = false
                drawn.Visible = false
                letter.Visible = not noLetter
                letter.Text = string.upper(string.sub(tostring(name), 1, 1))
            end
        end

        function obj.Refresh()
            if holder.Parent then
                obj.Set(currentName)
            end
        end

        function obj.SetColor(c, animated)
            if animated then
                tween(img, 0.1, {ImageColor3 = c})
                tween(letter, 0.1, {TextColor3 = c})
            else
                img.ImageColor3 = c
                letter.TextColor3 = c
            end
            curColor = c
            for _, p in ipairs(parts) do
                if p.kind == "bg" then
                    p.inst.BackgroundColor3 = c
                elseif p.kind == "stroke" then
                    p.inst.Color = c
                end
            end
        end

        table.insert(iconObjects, obj)
        obj.Set(iconName)
        return obj
    end

    local ICON_PROVIDER_URLS = {
        ICON_PROVIDER_URL,
        "https://raw.githubusercontent.com/deividcomsono/lucide-roblox-direct/main/source.lua",
        "https://cdn.jsdelivr.net/gh/deividcomsono/lucide-roblox-direct@main/source.lua",
    }
    local ICON_PROVIDER_CACHE = "TianHub_Lucide.lua"

    task.spawn(function()
        local function tryLoad(src)
            if type(src) ~= "string" or #src < 500 then return nil end
            local fn = loadstring(src)
            if type(fn) ~= "function" then return nil end
            local ok, lib = pcall(fn)
            if ok and type(lib) == "table" and lib.GetAsset then return lib end
            return nil
        end

        local lib
        -- 1) Cache lokal terlebih dahulu agar ikon tetap tersedia saat sumber remote tidak dapat diakses.
        if type(readfile) == "function" and type(isfile) == "function" then
            local okF, has = pcall(isfile, ICON_PROVIDER_CACHE)
            if okF and has then
                local okR, src = pcall(readfile, ICON_PROVIDER_CACHE)
                if okR then lib = tryLoad(src) end
            end
        end

        -- 2) Unduh dengan beberapa mirror dan ulangi sampai berhasil.
        local attempt = 0
        while not lib and attempt < 12 do
            attempt = attempt + 1
            for _, url in ipairs(ICON_PROVIDER_URLS) do
                local src
                local okGet = pcall(function() src = game:HttpGet(url) end)
                if not okGet or not src then pcall(function() src = game:HttpGetAsync(url) end) end
                lib = tryLoad(src)
                if lib then
                    if type(writefile) == "function" then pcall(writefile, ICON_PROVIDER_CACHE, src) end
                    break
                end
            end
            if not lib then task.wait(math.min(2 + attempt, 8)) end
        end

        if lib then
            IconProvider = lib
            for _ = 1, 3 do
                for _, o in ipairs(iconObjects) do pcall(o.Refresh) end
                task.wait(1) -- ikon yang dibuat belakangan ikut terpasang
            end
            logQuiet("[TianHub] aset ikon dimuat")
        else
            logQuiet("[TianHub] aset ikon gagal dimuat setelah beberapa percobaan")
        end
    end)

    local logoTargets = {}

    local function registerLogo(img, fallback)
        table.insert(logoTargets, {img = img, fallback = fallback})
        img.Image = LOGO_ASSETS[1]

        task.spawn(function()
            for _ = 1, 120 do
                if not img.Parent then return end
                if img.IsLoaded then
                    fallback.Visible = false
                    return
                end
                task.wait(0.25)
            end
        end)
    end

    local B64CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local function b64decode(data)
        data = string.gsub(data, "[^%w%+/=]", "")
        local out, buffer, bits = {}, 0, 0
        for i = 1, #data do
            local c = string.sub(data, i, i)
            if c == "=" then break end
            local v = string.find(B64CHARS, c, 1, true)
            if v then
                buffer = buffer * 64 + (v - 1)
                bits += 6
                if bits >= 8 then
                    bits -= 8
                    local div = 2 ^ bits
                    local byte = math.floor(buffer / div)
                    buffer = buffer - byte * div
                    table.insert(out, string.char(byte))
                end
            end
        end
        return table.concat(out)
    end

    local function prepareLocalLogo()
        if LOGO_URL == "" and LOGO_BASE64 == "" then return nil end
        if type(writefile) ~= "function" or type(getcustomasset) ~= "function" then
            logQuiet("[TianHub] executor tidak mendukung writefile/getcustomasset, logo lokal dilewati")
            return nil
        end
        local ok, result = pcall(function()
            local data
            if LOGO_BASE64 ~= "" then
                data = b64decode(LOGO_BASE64)
            else
                local okGet = pcall(function()
                    data = game:HttpGet(LOGO_URL)
                end)
                if not okGet or not data then
                    data = game:HttpGetAsync(LOGO_URL)
                end
            end
            if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(CONFIG_FOLDER) then
                makefolder(CONFIG_FOLDER)
            end
            local path = CONFIG_FOLDER .. "/logo.png"
            writefile(path, data)
            return getcustomasset(path)
        end)
        if ok and result then
            return result
        end
        logQuiet("[TianHub] logo lokal gagal dibuat: " .. tostring(result))
        return nil
    end

    local function startLogoResolver(parentGui)
        task.spawn(function()
            local localAsset = prepareLocalLogo()
            if localAsset then
                for _, t in ipairs(logoTargets) do
                    if t.img.Parent then
                        t.img.Image = localAsset
                        if t.img.Name == "FloatingLogoImage" then
                            t.img.ImageTransparency = 0
                        end

                        task.spawn(function()
                            for _ = 1, 40 do
                                if not t.img.Parent then return end
                                if t.img.IsLoaded then
                                    t.fallback.Visible = false
                                    return
                                end
                                task.wait(0.25)
                            end
                        end)
                    end
                end
                logQuiet("[TianHub] logo lokal dimuat")
                return
            end
            local function probeImage(content)
                local probe = create("ImageLabel", {
                    Size = UDim2.fromOffset(4, 4),
                    BackgroundTransparency = 1,
                    ImageTransparency = 0.98,
                    Image = content,
                }, parentGui)
                pcall(function()
                    ContentProvider:PreloadAsync({probe})
                end)
                local t0 = os.clock()
                while not probe.IsLoaded and os.clock() - t0 < 5 do
                    task.wait(0.2)
                end
                local good = probe.IsLoaded
                probe:Destroy()
                return good
            end

            local function applyLogo(content)
                for _, t in ipairs(logoTargets) do
                    if t.img.Parent then
                        t.img.Image = content
                        if t.img.Name == "FloatingLogoImage" then
                            t.img.ImageTransparency = 0
                        end
                    end
                end
            end

            local function decalToImage(content)
                local ok, objs = pcall(function()
                    return game:GetObjects(content)
                end)
                if not ok or type(objs) ~= "table" or not objs[1] then return nil end
                local obj = objs[1]
                local tex
                if obj:IsA("Decal") or obj:IsA("Texture") then
                    tex = obj.Texture
                else
                    local d = obj:FindFirstChildWhichIsA("Decal", true) or obj:FindFirstChildWhichIsA("Texture", true)
                    tex = d and d.Texture
                end
                pcall(function() obj:Destroy() end)
                if type(tex) == "string" and tex ~= "" then
                    return tex
                end
                return nil
            end

            for index, id in ipairs(LOGO_ASSETS) do
                if probeImage(id) then
                    if index ~= 1 then applyLogo(id) end
                    logQuiet("[TianHub] logo dimuat: " .. id)
                    return
                end
                local converted = decalToImage(id)
                if converted and probeImage(converted) then
                    applyLogo(converted)
                    logQuiet("[TianHub] logo dimuat (dari Decal): " .. converted)
                    return
                end
            end
            logQuiet("[TianHub] logo belum tersedia; mempertahankan gambar asset tanpa fallback teks")
        end)
    end

    local TianHubBackgroundSync
    local setTianHubBackgroundVisibility

    local gui = create("ScreenGui", {
        Name = "TianHub",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 100,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Enabled = false,
    }, GUI_PARENT)
    pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)

    keep(gui.Destroying:Connect(function()
        for _, c in ipairs(keptConnections) do
            c:Disconnect()
        end
    end))

    local isOpen = false
    local dragging = false
    local guiLocked = true

    local FLOAT_SIZE = 40
    local FLOAT_RADIUS = 20
    local openButton = create("TextButton", {
        Name = "FloatingOpen",
        Size = UDim2.fromOffset(FLOAT_SIZE, FLOAT_SIZE),
        Position = UDim2.new(0, 14, 0.42, 0),
        BackgroundColor3 = LOGO_BG,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 20,
    }, gui)
    round(openButton, FLOAT_RADIUS)
    local openStroke = outline(openButton, 1.5, 0.35)
    addShimmerRing(openButton, 1.8, 3.2, 2.7)

    local openFallback = create("TextLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = C.text,
        TextSize = 20,
        Font = Enum.Font.GothamBold,
        Visible = false,
        ZIndex = 21,
    }, openButton)
    local openImage = create("ImageLabel", {
        Name = "FloatingLogoImage",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        -- Fill the whole floating menu button with the TIANHUB artwork.
        ScaleType = Enum.ScaleType.Crop,
        -- Wait for the resolved banner texture so the floating button never shows
        -- the raw decal/placeholder while the banner already shows the final image.
        ImageTransparency = 1,
        ZIndex = 22,
    }, openButton)
    round(openImage, FLOAT_RADIUS)
    registerLogo(openImage, openFallback)

    openButton.MouseEnter:Connect(function()
        tween(openButton, 0.1, {BackgroundColor3 = C.panel2})
    end)
    openButton.MouseLeave:Connect(function()
        tween(openButton, 0.1, {BackgroundColor3 = LOGO_BG})
    end)

    local statusPill = create("Frame", {
        Name = "TianHubFloatingStatus",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -10),
        Size = UDim2.fromOffset(220, 30),
        BackgroundColor3 = Color3.fromRGB(8, 8, 8),
        BackgroundTransparency = 0.28,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 15,
    }, gui)
    round(statusPill, 15)
    create("UIScale", {Scale = 0.75}, statusPill)   -- ukuran status FPS/ping (1 = ukuran asli)
    outline(statusPill, 1, 0.48)
    addShimmerRing(statusPill, 1.6, 3, 2.7)

    local statusLogoFallback = create("TextLabel", {
        Name = "LogoFallback",
        Position = UDim2.fromOffset(6, 5),
        Size = UDim2.fromOffset(19, 19),
        BackgroundColor3 = Color3.fromRGB(38, 38, 38),
        BackgroundTransparency = 0.08,
        Text = "T",
        TextColor3 = Color3.fromRGB(255, 255, 255),
        TextSize = 14,
        Font = Enum.Font.GothamBold,
        ZIndex = 17,
    }, statusPill)
    round(statusLogoFallback, 12)

    local statusLogo = create("ImageLabel", {
        Name = "TianHubStatusLogo",
        Position = UDim2.fromOffset(6, 5),
        Size = UDim2.fromOffset(19, 19),
        BackgroundTransparency = 1,
        ScaleType = Enum.ScaleType.Crop,
        ZIndex = 18,
    }, statusPill)
    round(statusLogo, 12)
    registerLogo(statusLogo, statusLogoFallback)

    local function makeStatusText(name, text, x, width, font, color, textSize)
        return create("TextLabel", {
            Name = name,
            Position = UDim2.fromOffset(x, 0),
            Size = UDim2.fromOffset(width, 30),
            BackgroundTransparency = 1,
            Text = text,
            TextColor3 = color or C.text,
            TextSize = textSize or 11,
            Font = font or Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Center,
            ZIndex = 17,
        }, statusPill)
    end

    makeStatusText("BrandName", "TIAN", 28, 32, Enum.Font.GothamBold, Color3.fromRGB(255, 255, 255), 9)
    makeStatusText("DividerBrand", "│", 60, 7, Enum.Font.Gotham, Color3.fromRGB(105, 105, 105), 9)
    local statusClock = makeStatusText("Clock", "--:--:--", 67, 51, Enum.Font.Code, Color3.fromRGB(225, 225, 225), 8)
    makeStatusText("DividerClock", "│", 118, 7, Enum.Font.Gotham, Color3.fromRGB(105, 105, 105), 9)
    local statusFpsLabel = makeStatusText("FpsValue", "60 FPS", 125, 40, Enum.Font.GothamSemibold, Color3.fromRGB(255, 255, 255), 8)
    makeStatusText("DividerFps", "│", 165, 7, Enum.Font.Gotham, Color3.fromRGB(105, 105, 105), 9)
    local statusPingLabel = makeStatusText("PingValue", "0 ms", 173, 41, Enum.Font.GothamSemibold, Color3.fromRGB(255, 255, 255), 8)

    local currentFps, currentPing = 60, 0
    do
        local acc, frames = 0, 0
        local statusLastClock = ""
        keep(RunService.Heartbeat:Connect(function(dt)
            acc += dt
            frames += 1
            local clockNow = os.date("%H:%M:%S")
            if clockNow ~= statusLastClock then
                statusLastClock = clockNow
                statusClock.Text = clockNow
            end
            if acc >= 0.5 then
                currentFps = math.floor(frames / acc + 0.5)
                acc, frames = 0, 0
                local okp, ping = pcall(function()
                    return player:GetNetworkPing()
                end)
                currentPing = okp and math.floor(ping * 1000 + 0.5) or 0
                statusFpsLabel.Text = string.format("%d FPS", currentFps)
                statusPingLabel.Text = string.format("%d ms", currentPing)
            end
        end))
    end

    local shell = create("Frame", {
        Name = "Shell",
        Size = UDim2.fromOffset(DESIGN_W, DESIGN_H),
        Position = UDim2.fromScale(0.5, 0.5),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundTransparency = 1,
    }, gui)

    local scale = create("UIScale", {Scale = 1}, shell)
    local userScale = 1
    local popValue = create("NumberValue", {Value = 1}, gui)

    local MIN_W, MIN_H = 560, 350
    local curW, curH = DESIGN_W, DESIGN_H
    local baseScale = 1

    local function setSize(w, h)
        local gs = gui.AbsoluteSize
        local sc = math.max(baseScale, 0.05)
        local maxW = math.max(MIN_W, math.floor(gs.X * 0.98 / sc))
        local maxH = math.max(MIN_H, math.floor(gs.Y * 0.98 / sc))
        curW = math.clamp(w, MIN_W, maxW)
        curH = math.clamp(h, MIN_H, maxH)
        shell.Size = UDim2.fromOffset(curW, curH)
    end

    local function updateScale()
        local fit = 1
        local size = gui.AbsoluteSize
        if size.X > 0 and size.Y > 0 then
            fit = math.min((size.X * 0.94) / DESIGN_W, (size.Y * 0.94) / DESIGN_H)
        end
        fit = math.clamp(fit, 0.4, 1.4)
        local s = fit * math.min(userScale, 1)
        baseScale = s
        scale.Scale = math.max(s * popValue.Value, 0.05)
        setSize(curW, curH)
    end
    updateScale()
    popValue.Changed:Connect(updateScale)
    keep(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScale))

    local main = create("CanvasGroup", {
        Name = "Main",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1, -- let the artwork show through the whole menu shell
        BorderSizePixel = 0,
        GroupTransparency = 0,
    }, shell)
    round(main, 14)
    -- Static thin outline: decorative outer glow and animated edge are disabled.
    outline(main, 1, 0.35, C.line)
    -- Shimmer melingkar dipasang di overlay milik shell (bukan di CanvasGroup) supaya glow luar tidak terpotong.
    local shimmerOverlay = create("Frame", {
        Name = "TianHubShimmerOverlay",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ZIndex = 60,
    }, shell)
    round(shimmerOverlay, 14)
    addShimmerRing(shimmerOverlay, 2.4, 4.5, 2.7)

    local baseTransparency = 0

    local bgImage = create("ImageLabel", {
        Name = "Background",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = BG_ASSET,
        ImageTransparency = 0,
        ScaleType = Enum.ScaleType.Crop,
        ZIndex = 0,
    }, main)
    round(bgImage, 14)

    task.spawn(function()
        local ok, objs = pcall(function()
            return game:GetObjects(BG_ASSET)
        end)
        if not ok or type(objs) ~= "table" or not objs[1] then return end
        local obj = objs[1]
        local tex
        if obj:IsA("Decal") or obj:IsA("Texture") then
            tex = obj.Texture
        else
            local d = obj:FindFirstChildWhichIsA("Decal", true) or obj:FindFirstChildWhichIsA("Texture", true)
            tex = d and d.Texture
        end
        pcall(function() obj:Destroy() end)
        if type(tex) == "string" and tex ~= "" and bgImage.Parent then
            if TianHubBackgroundSync then TianHubBackgroundSync.MainOriginal = tex end
            bgImage.Image = tex
            logQuiet("[TianHub] background dimuat (dari Decal): " .. tex)
        end
    end)

    local sidebar = create("Frame", {
        Name = "Sidebar",
        Position = UDim2.fromOffset(SIDE_X, 8),
        Size = UDim2.new(0, SIDE_W, 1, -16),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.16,
        BorderSizePixel = 0,
    }, main)
    round(sidebar, 12)
    outline(sidebar, 1, 0.18, C.line)

    local brandCard = create("Frame", {
        Name = "BrandCard",
        Position = UDim2.fromOffset(8, 8),
        Size = UDim2.new(1, -16, 0, 68),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 1, -- match transparent navigation tabs
        BorderSizePixel = 0,
        ClipsDescendants = true,
    }, sidebar)
    round(brandCard, 10)

    -- Banner artwork tetap memakai asset identitas asli TianHub.
    -- Hanya layout yang dibuat full-cover seperti referensi; tanpa logo/teks overlay.
    local bannerImage = create("ImageLabel", {
        Name = "TianHubBannerImage",
        Position = UDim2.fromScale(0, 0),
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = TIANHUB_ASSET,
        ImageTransparency = 0,
        -- Crop fills the entire banner rectangle; no empty/black letterbox bars.
        ScaleType = Enum.ScaleType.Crop,
        BorderSizePixel = 0,
    }, brandCard)
    round(bannerImage, 10)

    TianHubBackgroundSync = {
        Main = bgImage,
        Banner = bannerImage,
        MainOriginal = bgImage.Image,
        BannerOriginal = bannerImage.Image,
        MiniBackground = nil,
        MiniOriginal = nil,
        MiniAlbumArt = nil,
        MiniAlbumArtOriginal = nil,
        Visibility = 500,
    }

    setTianHubBackgroundVisibility = function(value)
        local visibility = math.clamp(tonumber(value) or 500, 0, 500)
        TianHubBackgroundSync.Visibility = visibility
        local transparency = 1 - visibility / 500
        for _, image in ipairs({
            TianHubBackgroundSync.Main,
            TianHubBackgroundSync.Banner,
            TianHubBackgroundSync.MiniBackground,
        }) do
            if image and image.Parent then
                pcall(function() image.ImageTransparency = transparency end)
            end
        end
    end

    _G.TianHubBackgroundSync = TianHubBackgroundSync

    outline(brandCard, 1, 0.55)

    -- Lightweight banner shimmer: one UIGradient tween, no per-frame loop.
    -- The overlay is clipped to the banner and does not intercept input.
    local bannerShimmer = create("Frame", {
        Name = "TianHubBannerShimmer",
        Position = UDim2.fromScale(0, 0),
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(255, 255, 255),
        BackgroundTransparency = 0,
        BorderSizePixel = 0,
        ZIndex = bannerImage.ZIndex + 1,
        Active = false,
        Selectable = false,
    }, brandCard)
    round(bannerShimmer, 10)

    local shimmerGradient = Instance.new("UIGradient")
    shimmerGradient.Name = "TianHubShimmerGradient"
    shimmerGradient.Rotation = 18
    shimmerGradient.Color = UI.ShimmerBannerColors()
    shimmerGradient.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0.00, 1.00),
        NumberSequenceKeypoint.new(0.40, 1.00),
        NumberSequenceKeypoint.new(0.50, 0.48),
        NumberSequenceKeypoint.new(0.60, 1.00),
        NumberSequenceKeypoint.new(1.00, 1.00),
    })
    shimmerGradient.Offset = Vector2.new(-1.25, 0)
    shimmerGradient.Parent = bannerShimmer

    -- Slow sweep with a pause between passes keeps the effect subtle and cheap.
    local shimmerTween = TweenService:Create(
        shimmerGradient,
        TweenInfo.new(2.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 1.8),
        { Offset = Vector2.new(1.25, 0) }
    )
    shimmerTween:Play()

    -- Gambar tombol menu (FloatingLogoImage) mulai transparan dan baru ditampilkan setelah texture siap.
    -- Dulu cuma dicoba SEKALI (GetObjects tanpa retry + cek IsLoaded satu kali), jadi kalau saat itu
    -- gagal / belum selesai load, tombol tetap kosong selamanya -> kadang muncul kadang ngga.
    -- Sekarang: retry GetObjects, polling sampai gambar siap, dan failsafe terakhir selalu menampilkan gambar.
    local floatingLogoReady = false
    local function showFloatingLogo(image)
        if floatingLogoReady then return end
        if not (openImage and openImage.Parent) then return end
        if type(image) == "string" and image ~= "" then openImage.Image = image end
        openImage.ImageTransparency = 0
        floatingLogoReady = true
    end

    -- Resolve the original TianHub decal into its actual texture URL.
    -- ImageLabel.Image may show blank when given a Decal asset ID directly.
    task.spawn(function()
        for attempt = 1, 6 do
            if not bannerImage.Parent or floatingLogoReady then return end
            local ok, objs = pcall(function()
                return game:GetObjects(TIANHUB_ASSET)
            end)
            if ok and type(objs) == "table" and objs[1] then
                local obj = objs[1]
                local tex
                if obj:IsA("Decal") or obj:IsA("Texture") then
                    tex = obj.Texture
                else
                    local d = obj:FindFirstChildWhichIsA("Decal", true) or obj:FindFirstChildWhichIsA("Texture", true)
                    tex = d and d.Texture
                end
                pcall(function() obj:Destroy() end)
                if type(tex) == "string" and tex ~= "" and bannerImage.Parent then
                    TianHubBackgroundSync.BannerOriginal = tex
                    bannerImage.Image = tex
                    -- texture hasil resolve lebih akurat: boleh menimpa gambar sementara dari jalur fallback
                    if openImage and openImage.Parent then
                        openImage.Image = tex
                        openImage.ImageTransparency = 0
                        floatingLogoReady = true
                    end
                    logQuiet("[TianHub] banner/floating image dimuat dari texture yang sama")
                    return
                end
            end
            task.wait(1.5 * attempt)
        end
    end)

    -- Fallback: preload banner + tombol, tunggu sampai benar-benar loaded (polling), bukan cek sekali.
    task.spawn(function()
        pcall(function()
            ContentProvider:PreloadAsync({bannerImage, openImage})
        end)
        for _ = 1, 80 do -- maks ~20 detik
            if not (bannerImage.Parent and openImage and openImage.Parent) then return end
            if floatingLogoReady then return end
            if bannerImage.IsLoaded and bannerImage.Image ~= "" then
                showFloatingLogo(bannerImage.Image)
                return
            end
            task.wait(0.25)
        end
        -- failsafe: sampai sini gambar belum kebukti loaded, tetap tampilkan daripada tombol kosong
        showFloatingLogo(TianHubBackgroundSync.BannerOriginal or TIANHUB_ASSET)
    end)

    local searchWrap = create("Frame", {
        Position = UDim2.fromOffset(10, 84),
        Size = UDim2.new(1, -20, 0, 32),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
    }, sidebar)
    round(searchWrap, 8)
    local searchStroke = outline(searchWrap, 1, 0.2, C.line)
    makeSearchIcon(searchWrap, C.muted, UDim2.new(0, 10, 0.5, 0))
    local search = create("TextBox", {
        Name = "Search",
        Position = UDim2.fromOffset(32, 0),
        Size = UDim2.new(1, -40, 1, 0),
        BackgroundTransparency = 1,
        Text = "",
        PlaceholderText = "Search",
        PlaceholderColor3 = C.muted,
        TextColor3 = C.text,
        TextSize = 13,
        Font = Enum.Font.Gotham,
        ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, searchWrap)
    search.Focused:Connect(function()
        tween(searchStroke, 0.1, {Transparency = 0})
    end)
    search.FocusLost:Connect(function()
        tween(searchStroke, 0.1, {Transparency = 0.2})
    end)

    local navWrap = create("Frame", {
        Position = UDim2.fromOffset(8, 126),
        Size = UDim2.new(1, -16, 1, -184),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, sidebar)

    local navHolder = create("ScrollingFrame", {
        Name = "NavigationScroll",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
    }, navWrap)
    create("UIListLayout", {
        -- No gaps: all navigation items visually merge into the solid sidebar.
        Padding = UDim.new(0, 0),
        SortOrder = Enum.SortOrder.LayoutOrder,

        HorizontalAlignment = Enum.HorizontalAlignment.Left,
    }, navHolder)

    create("Frame", {
        Position = UDim2.new(0, 12, 1, -52),
        Size = UDim2.new(1, -24, 0, 1),
        BackgroundColor3 = C.line,
        BackgroundTransparency = 0.32,
        BorderSizePixel = 0,
    }, sidebar)

    local avatarBtn = create("ImageButton", {
        Position = UDim2.new(0, 10, 1, -44),
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = C.panel2,
        BackgroundTransparency = 0.12,
        AutoButtonColor = false,
        Image = "",
    }, sidebar)
    round(avatarBtn, 17)
    outline(avatarBtn, 1.2, 0.22, C.line)
    task.spawn(function()
        local ok, thumb = pcall(function()
            return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
        end)
        if ok and avatarBtn.Parent then
            avatarBtn.Image = thumb
        end
    end)

    local realName = player.Name
    local function maskName(n)
        local keepN = math.min(3, #n)
        return string.sub(n, 1, keepN) .. string.rep("*", math.clamp(#n - keepN, 3, 7))
    end
    local nameHidden = true

    local namePill = create("Frame", {
        Position = UDim2.new(0, 50, 1, -44),
        Size = UDim2.new(1, -60, 0, 34),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
    }, sidebar)
    round(namePill, 17)
    outline(namePill, 1, 0.24, C.line)

    local nameLabel = create("TextLabel", {
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -44, 1, 0),
        BackgroundTransparency = 1,
        Text = maskName(realName),
        TextColor3 = C.text,
        TextSize = 12,
        Font = Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, namePill)

    local eyeBtn = create("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -3, 0.5, 0),
        Size = UDim2.fromOffset(28, 28),
        BackgroundColor3 = C.hover,
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
    }, namePill)
    round(eyeBtn, 14)
    local eyeIcon = makeIcon(eyeBtn, "eye", 16, C.muted, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))

    local function refreshEye(hover)
        local color = hover and C.text or C.muted
        eyeIcon.Set(nameHidden and "eye-off" or "eye")
        eyeIcon.SetColor(color, false)
    end
    refreshEye(false)
    eyeBtn.MouseEnter:Connect(function()
        tween(eyeBtn, 0.1, {BackgroundTransparency = 0.3})
        refreshEye(true)
    end)
    eyeBtn.MouseLeave:Connect(function()
        tween(eyeBtn, 0.1, {BackgroundTransparency = 1})
        refreshEye(false)
    end)
    eyeBtn.Activated:Connect(function()
        nameHidden = not nameHidden
        nameLabel.Text = nameHidden and maskName(realName) or realName
        refreshEye(false)
    end)

    local content = create("Frame", {
        Name = "Content",
        Position = UDim2.new(0, CONTENT_X, 0, 0),
        Size = UDim2.new(1, -CONTENT_X, 1, 0),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1, -- match transparent navigation tabs
        BorderSizePixel = 0,
    }, main)

    local topbar = create("Frame", {
        Size = UDim2.new(1, 0, 0, 54),
        BackgroundColor3 = C.panel,
        BackgroundTransparency = 1, -- match transparent navigation tabs
        BorderSizePixel = 0,
    }, content)
    create("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, 0),
        Size = UDim2.new(1, -24, 0, 1),
        BackgroundColor3 = C.line,
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
    }, topbar)

    local titleIcon = makeIcon(topbar, TABS[1].Icon, 20, C.text, UDim2.new(0, 28, 0.5, 0), Vector2.new(0.5, 0.5))
    onAccent(function()
        titleIcon.SetColor(accent, false)
    end)
    local pageTitle = create("TextLabel", {
        Position = UDim2.fromOffset(50, 7),
        Size = UDim2.new(1, -140, 0, 22),
        BackgroundTransparency = 1,
        Text = TABS[1].Name,
        TextColor3 = C.text,
        TextSize = 18,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, topbar)
    local pageDesc = create("TextLabel", {
        Position = UDim2.fromOffset(50, 29),
        Size = UDim2.new(1, -140, 0, 16),
        BackgroundTransparency = 1,
        Text = TABS[1].Desc,
        TextColor3 = C.muted,
        TextSize = 11,
        Font = Enum.Font.Gotham,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, topbar)

    local function makeTopButton(posX, hoverColor, drawFn)
        local b = create("TextButton", {
            Size = UDim2.fromOffset(30, 30),
            Position = UDim2.new(1, posX, 0, 12),
            BackgroundColor3 = C.panel2,
            BackgroundTransparency = 1, -- match transparent navigation tabs
            Text = "",
            AutoButtonColor = false,
        }, topbar)
        round(b, 8)
        drawFn(b)
        b.MouseEnter:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = hoverColor})
        end)
        b.MouseLeave:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.panel2})
        end)
        return b
    end

    local minimize = makeTopButton(-76, C.hover, function(b)
        bar(b, 11, 2, 15, 15, 0, C.text)
    end)
    local close = makeTopButton(-40, C.red, function(b)
        bar(b, 13, 2, 15, 15, 45, C.text)
        bar(b, 13, 2, 15, 15, -45, C.text)
    end)
    -- Tombol minimize (-) dan close (x) disembunyikan (handler tetap ada supaya kode lain tidak error).
    minimize.Visible = false
    close.Visible = false

    -- Status script PREMIUM (di kiri tombol minimize/close): hanya tulisan besar tanpa box.
    -- Shimmer: gradient putih menyapu teks dengan rotasi/durasi/jeda yang sama seperti banner menu GUI.
    -- (UIGradient pada TextLabel mewarnai teks; TextLabel tanpa background jadi tidak ada kotak.)
    pcall(function() -- fungsi terpisah: tidak menambah jumlah local fungsi induk (batas 200)
        local premiumLabel = create("TextLabel", {
            Name = "TianHubPremiumBadge",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -18, 0, 8),
            Size = UDim2.fromOffset(150, 38),
            BackgroundTransparency = 1,
            Text = "PREMIUM",
            TextColor3 = Color3.fromRGB(255, 255, 255),
            TextSize = 26,
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, topbar)
        local base = Color3.fromRGB(150, 150, 158)
        local premiumGrad = Instance.new("UIGradient")
        premiumGrad.Name = "TianHubPremiumTextShimmer"
        premiumGrad.Rotation = 18
        premiumGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, base),
            ColorSequenceKeypoint.new(0.36, base),
            ColorSequenceKeypoint.new(0.50, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(0.64, base),
            ColorSequenceKeypoint.new(1.00, base),
        })
        premiumGrad.Offset = Vector2.new(-1.25, 0)
        premiumGrad.Parent = premiumLabel
        TweenService:Create(
            premiumGrad,
            TweenInfo.new(2.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 1.0),
            { Offset = Vector2.new(1.25, 0) }
        ):Play()

        -- beri ruang supaya judul/deskripsi halaman tidak menabrak tulisan
        pageTitle.Size = UDim2.new(1, -230, 0, 22)
        pageDesc.Size = UDim2.new(1, -230, 0, 16)
    end)

    local pageHolder = create("Frame", {
        Position = UDim2.new(0, 0, 0, 55),
        Size = UDim2.new(1, 0, 1, -55),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
    }, content)

    local navButtons = {}
    local pages = {}
    local scrollFrames = {}
    local selectedTab = nil

    local function setScrollLock(locked)
        for _, sf in ipairs(scrollFrames) do
            sf.ScrollingEnabled = not locked
        end
    end

    for index, tab in ipairs(TABS) do
        local b = create("TextButton", {
            Name = tab.Name .. "Nav",
            Size = UDim2.new(1, 0, 0, 38),
            BackgroundColor3 = C.panel,
            -- Clean navigation: tabs stay transparent; only the active indicator changes.
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = index,
        }, navHolder)

        local indicator = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.fromOffset(3, 18),
            BackgroundColor3 = accent,
            BorderSizePixel = 0,
            Visible = false,
            ZIndex = 4,
        }, b)
        round(indicator, 2)
        onAccent(function()
            indicator.BackgroundColor3 = accent
        end)

        local iconBadge = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0, 24, 0.5, 0),
            Size = UDim2.fromOffset(26, 26),
            BackgroundColor3 = C.panel2,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            ZIndex = 2,
        }, b)

        local navIcon = makeIcon(iconBadge, tab.Icon, 18, C.muted,
            UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))

        local label = create("TextLabel", {
            Position = UDim2.fromOffset(44, 0),
            Size = UDim2.new(1, -50, 1, 0),
            BackgroundTransparency = 1,
            Text = tab.Name,
            TextColor3 = C.muted,
            TextSize = 13,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 2,
        }, b)

        local data = {button = b, active = false}
        onAccent(function()
            if data.active then navIcon.SetColor(accent, false) end
        end)
        function data.setActive(active)
            data.active = active
            -- No per-tab cards or borders: blue-silver text and a slim active marker only.
            b.BackgroundTransparency = 1
            navIcon.SetColor(active and accent or C.muted, true)
            tween(label, 0.12, {TextColor3 = active and C.sub or C.muted})
            label.Font = active and Enum.Font.GothamBold or Enum.Font.GothamMedium
            indicator.Visible = active
            if active then
                indicator.Size = UDim2.fromOffset(3, 8)
                tween(indicator, 0.16, {Size = UDim2.fromOffset(3, 18)})
            end
        end

        b.MouseEnter:Connect(function()
            if data.active or not canHover() then return end
            -- Gentle electric-blue hover is applied to icon/text, not a boxed background.
            tween(label, 0.12, {TextColor3 = C.sub})
            navIcon.SetColor(C.sub, true)
        end)
        b.MouseLeave:Connect(function()
            if data.active then return end
            tween(label, 0.12, {TextColor3 = C.muted})
            navIcon.SetColor(C.muted, true)
        end)

        navButtons[tab.Name] = data

        local scroll = create("Frame", {
            Name = tab.Name .. "Page",
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Visible = false,
        }, pageHolder)

        local function makeColumn(order)
            local sf = create("ScrollingFrame", {
                Name = "Column" .. order,
                Position = UDim2.new((order - 1) * 0.5, order == 1 and 12 or 5, 0, 0),
                Size = UDim2.new(0.5, -17, 1, 0),
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                ScrollBarThickness = 2,
                ScrollBarImageColor3 = C.muted,
                ScrollBarImageTransparency = 0.25,
                CanvasSize = UDim2.new(),
                AutomaticCanvasSize = Enum.AutomaticSize.Y,
                ScrollingDirection = Enum.ScrollingDirection.Y,
            }, scroll)
            table.insert(scrollFrames, sf)
            create("UIPadding", {
                PaddingTop = UDim.new(0, 12),
                PaddingBottom = UDim.new(0, 40),
                PaddingLeft = UDim.new(0, 1),
                PaddingRight = UDim.new(0, 5),
            }, sf)
            create("UIListLayout", {
                Padding = UDim.new(0, 8),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }, sf)
            return sf
        end
        pages[tab.Name] = {scroll = scroll, columns = {makeColumn(1), makeColumn(2)}}
    end

    local tabInfo = {}
    for _, tab in ipairs(TABS) do
        tabInfo[tab.Name] = tab
    end

    local function setPage(name)
        if selectedTab == name then return end
        selectedTab = name
        local info = tabInfo[name]
        pageTitle.Text = name
        pageDesc.Text = info and info.Desc or ""
        if info then
            titleIcon.Set(info.Icon)
            titleIcon.SetColor(accent, false)
        end

        for navName, data in pairs(navButtons) do
            data.setActive(navName == name)
            if navName ~= name then
                -- Navigation remains visually open; no boxed inactive tab fill.
                data.button.BackgroundTransparency = 1
            end
        end

        for pageName, p in pairs(pages) do
            p.scroll.Visible = pageName == name
        end
    end

    for name, data in pairs(navButtons) do
        data.button.Activated:Connect(function()
            setPage(name)
        end)
    end
    setPage(TABS[1].Name)

    local controls = {}
    local compactMode = false
    local compactTargets = {}

    -- TianHub purple-glass GroupBox skin. Visual-only: feature controls and callbacks remain untouched.
    local function registerCardShine(card, stroke)
        if not card or not stroke then return end
        stroke.Color = UI.ShimmerBase(C.line)
        stroke.Thickness = 1.7
        stroke.Transparency = 0.14
    end

    local function makeCard(pageName, title, columnIndex)
        local cleanName = string.gsub(title, "%W", "")
        local card = create("Frame", {
            Name = cleanName .. "Card",
            Size = UDim2.new(1, -4, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundColor3 = C.panel,
            BackgroundTransparency = 0.40,
            BorderSizePixel = 0,
        }, pages[pageName].columns[columnIndex or 1])
        round(card, 15)

        local cardStroke = outline(card, 2.2, 0.06)
        registerCardShine(card, cardStroke)
        cardStroke.Thickness = 2.2
        cardStroke.Transparency = 0.04

        -- Two-layer perimeter treatment: a broad soft halo plus a sharp moving
        -- highlight. Both stay on the GroupBox outline; the card surface stays clear.
        local cardGlowStroke = Instance.new("UIStroke")
        cardGlowStroke.Name = "TianHubGroupBoxOuterGlow"
        cardGlowStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        -- Narrower outer shimmer footprint while keeping the glow bright and substantial.
        cardGlowStroke.Thickness = 3.2
        cardGlowStroke.Transparency = 0.56
        cardGlowStroke.Color = UI.ShimmerBase(accent)
        cardGlowStroke.Parent = card

        local glowGradient = Instance.new("UIGradient")
        glowGradient.Name = "TianHubGroupBoxOuterGlowGradient"
        glowGradient.Color = UI.ShimmerGlowColors()
        glowGradient.Parent = cardGlowStroke

        local cardEdgeGradient = Instance.new("UIGradient")
        cardEdgeGradient.Name = "TianHubGroupBoxEdgeGradient"
        cardEdgeGradient.Color = UI.ShimmerEdgeColors()
        cardEdgeGradient.Rotation = 0
        cardEdgeGradient.Parent = cardStroke

        TweenService:Create(
            cardEdgeGradient,
            TweenInfo.new(2.7, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = 360 }
        ):Play()
        TweenService:Create(
            glowGradient,
            TweenInfo.new(3.8, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
            { Rotation = -360 }
        ):Play()
        TweenService:Create(
            cardGlowStroke,
            TweenInfo.new(1.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { Transparency = 0.34, Thickness = 4.0 }
        ):Play()

        local header = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 48),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
        }, card)
        local titleLabel = create("TextLabel", {
            Position = UDim2.fromOffset(14, 0),
            Size = UDim2.new(1, -48, 1, 0),
            BackgroundTransparency = 1,
            Text = title,
            TextColor3 = C.text,
            TextSize = 15,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, header)
        local chevron = makeChevron(header, C.muted, UDim2.new(1, -22, 0.5, 0))

        header.MouseEnter:Connect(function()
            chevron.SetColor(accent)
            tween(cardStroke, 0.14, {Color = UI.ShimmerBase(accent), Transparency = 0.04, Thickness = 1.9})
        end)
        header.MouseLeave:Connect(function()
            chevron.SetColor(C.muted)
            tween(cardStroke, 0.16, {Color = UI.ShimmerBase(C.line), Transparency = 0.14, Thickness = 1.7})
        end)

        local line = create("Frame", {
            Position = UDim2.new(0, 14, 0, 48),
            Size = UDim2.new(1, -28, 0, 1),
            BackgroundColor3 = C.line,
            BackgroundTransparency = 0.58,
            BorderSizePixel = 0,
        }, card)

        local clip = create("Frame", {
            Position = UDim2.fromOffset(0, 49),
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
            ClipsDescendants = true,
        }, card)
        local body = create("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
        }, clip)
        local bodyLayout = create("UIListLayout", {
            Padding = UDim.new(0, 7),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, body)
        local bodyPad = create("UIPadding", {
            PaddingTop = UDim.new(0, 12),
            PaddingBottom = UDim.new(0, 12),
            PaddingLeft = UDim.new(0, 12),
            PaddingRight = UDim.new(0, 12),
        }, body)

        local opened = true
        local token = 0
        header.Activated:Connect(function()
            opened = not opened
            token += 1
            local myToken = token
            local s = math.max(scale.Scale, 0.05)
            local hh = compactMode and 40 or 48
            local cardH = card.AbsoluteSize.Y / s
            local currentH = clip.AbsoluteSize.Y / s
            local fullH = body.AbsoluteSize.Y / s

            card.AutomaticSize = Enum.AutomaticSize.None
            clip.AutomaticSize = Enum.AutomaticSize.None
            card.Size = UDim2.new(1, -4, 0, cardH)
            clip.Size = UDim2.new(1, 0, 0, currentH)
            local clipTarget = opened and fullH or 0
            local cardTarget = opened and (hh + 1 + fullH) or hh
            tween(chevron.Holder, 0.15, {Rotation = opened and 0 or -90})
            tween(line, 0.15, {BackgroundTransparency = opened and 0.58 or 1})
            tween(cardStroke, 0.15, {Transparency = opened and 0.14 or 0.22})
            tween(clip, 0.18, {Size = UDim2.new(1, 0, 0, clipTarget)})
            local t = tween(card, 0.18, {Size = UDim2.new(1, -4, 0, cardTarget)})
            t.Completed:Connect(function()
                if opened and myToken == token then
                    clip.AutomaticSize = Enum.AutomaticSize.Y
                    clip.Size = UDim2.new(1, 0, 0, 0)
                    card.AutomaticSize = Enum.AutomaticSize.Y
                    card.Size = UDim2.new(1, -4, 0, 0)
                end
            end)
        end)

        table.insert(compactTargets, {applyCompact = function(c)
            local hh = c and 40 or 48
            header.Size = UDim2.new(1, 0, 0, hh)
            titleLabel.TextSize = c and 13 or 15
            line.Position = UDim2.new(0, 14, 0, hh)
            clip.Position = UDim2.fromOffset(0, hh + 1)
            if not opened then card.Size = UDim2.new(1, -4, 0, hh) end
            bodyLayout.Padding = UDim.new(0, c and 5 or 7)
            bodyPad.PaddingTop = UDim.new(0, c and 7 or 10)
            bodyPad.PaddingBottom = UDim.new(0, c and 8 or 12)
        end})

        return body
    end

    local function makeToggle(parent, labelText, defaultValue, onChanged)
        local row = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 32),
            BackgroundColor3 = C.hover,
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
        }, parent)
        row.BackgroundTransparency = 1
        round(row, 6)

        local label = create("TextLabel", {
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(1, -42, 1, 0),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.text,
            TextSize = 13,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)

        table.insert(compactTargets, {applyCompact = function(c)
            row.Size = UDim2.new(1, 0, 0, c and 25 or 32)
            label.TextSize = c and 11 or 12
        end})

        local state = defaultValue == true
        local ON_BOX  = Color3.fromRGB(255, 255, 255) -- putih
        local ON_TEXT = Color3.fromRGB(255, 255, 255)
        local box = create("Frame", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(16, 16),
            BackgroundColor3 = state and ON_BOX or C.bg,
            BorderSizePixel = 0,
        }, row)
        round(box, 4)
        local stroke = outline(box, 1.2, state and 0.15 or 0.55, state and ON_BOX or C.muted)

        local checkIcon = makeIcon(box, "check", 12, C.bg,
            UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), true)
        checkIcon.Holder.Visible = state

        onAccent(function()
            checkIcon.SetColor(C.bg, false)
            if state then
                stroke.Color = ON_BOX
                box.BackgroundColor3 = ON_BOX
                label.TextColor3 = ON_TEXT
            end
        end)

        row.MouseEnter:Connect(function()
            tween(row, 0.1, {BackgroundTransparency = 0.72})
            tween(stroke, 0.1, {Transparency = 0.12})
        end)
        row.MouseLeave:Connect(function()
            tween(row, 0.1, {BackgroundTransparency = 1})
            tween(stroke, 0.1, {Transparency = state and 0.15 or 0.55})
        end)

        local function setState(value, silent)
            state = value == true
            checkIcon.Holder.Visible = state
            -- Toggle state changes are immediate; only the feature callback runs as before.
            box.BackgroundColor3 = state and ON_BOX or C.bg
            stroke.Transparency = state and 0.15 or 0.55
            stroke.Color = state and ON_BOX or C.muted
            label.TextColor3 = state and ON_TEXT or C.sub
            if onChanged and not silent then
                task.defer(pcall, onChanged, state)
            end
        end
        label.TextColor3 = state and ON_TEXT or C.sub
        row.Activated:Connect(function()
            setState(not state)
        end)
        return {
            Row = row,
            Get = function() return state end,
            Set = function(v, fire) setState(v, not fire) end,
            Reset = function() setState(defaultValue == true, false) end,
        }
    end

    local function makeSlider(parent, labelText, minValue, maxValue, defaultValue, onChanged, suffix, precision)
        suffix = suffix or ""
        local valueScale = 10 ^ (precision or 0)
        local holder = create("Frame", {
            Size = UDim2.new(1, 0, 0, 46),
            BackgroundTransparency = 1,
        }, parent)
        local nameLabel = create("TextLabel", {
            Position = UDim2.fromOffset(6, 1),
            Size = UDim2.new(1, -78, 0, 18),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.text,
            TextSize = 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, holder)
        local valueLabel = create("TextLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -8, 0, 2),
            Size = UDim2.fromOffset(64, 18),
            BackgroundTransparency = 1,
            Text = tostring(defaultValue) .. suffix,
            TextColor3 = accentText(),
            TextSize = 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Right,
        }, holder)

        local hit = create("TextButton", {
            Position = UDim2.fromOffset(6, 22),
            Size = UDim2.new(1, -12, 0, 22),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
        }, holder)
        table.insert(compactTargets, {applyCompact = function(c)
            holder.Size = UDim2.new(1, 0, 0, c and 38 or 46)
            nameLabel.Size = UDim2.new(1, -62, 0, c and 16 or 18)
            valueLabel.Size = UDim2.fromOffset(46, c and 16 or 18)
            hit.Position = UDim2.fromOffset(6, c and 17 or 22)
        end})

        local trackBar = create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 8, 0.5, 0),
            Size = UDim2.new(1, -16, 0, 4),
            BackgroundColor3 = C.off,
            BorderSizePixel = 0,
        }, hit)
        round(trackBar, 2)
        local isDragging = false
        local pct = math.clamp((defaultValue - minValue) / (maxValue - minValue), 0, 1)
        local fill = create("Frame", {
            Size = UDim2.new(pct, 0, 1, 0),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
        }, trackBar)
        round(fill, 2)
        local fillGrad = Instance.new("UIGradient")
        fillGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
        })
        fillGrad.Parent = fill
        local knob = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(12, 12),
            Position = UDim2.new(pct, 0, 0.5, 0),
            BackgroundColor3 = C.text,
            BorderSizePixel = 0,
            ZIndex = 2,
        }, trackBar)
        round(knob, 7)
        outline(knob, 2, 0, Color3.fromRGB(255, 255, 255))
        onAccent(function()
            if not isDragging then valueLabel.TextColor3 = accentText() end
        end)

        local value = defaultValue

        local function apply(v, fire)
            v = math.clamp(math.floor(v * valueScale + 0.5) / valueScale, minValue, maxValue)
            if fire and v == value then return end
            local ratio = (v - minValue) / (maxValue - minValue)
            value = v

            fill.Size = UDim2.new(ratio, 0, 1, 0)
            knob.Position = UDim2.new(ratio, 0, 0.5, 0)
            valueLabel.Text = tostring(v) .. suffix
            if onChanged and fire then
                task.defer(pcall, onChanged, v)
            end
        end
        local function setFromX(x)
            local width = math.max(trackBar.AbsoluteSize.X, 1)
            local ratio = math.clamp((x - trackBar.AbsolutePosition.X) / width, 0, 1)
            apply(minValue + (maxValue - minValue) * ratio, true)
        end

        local function setGrab(on)
            tween(knob, 0.08, {Size = on and UDim2.fromOffset(15, 15) or UDim2.fromOffset(12, 12)})
            tween(valueLabel, 0.08, {TextColor3 = on and C.text or accentText()})
        end

        hit.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                isDragging = true
                setScrollLock(true)
                setGrab(true)
                setFromX(input.Position.X)
            end
        end)
        keep(UserInputService.InputChanged:Connect(function(input)
            if isDragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                setFromX(input.Position.X)
            end
        end))
        keep(UserInputService.InputEnded:Connect(function(input)
            if isDragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                isDragging = false
                setScrollLock(false)
                setGrab(false)
            end
        end))

        return {
            Holder = holder,
            Get = function() return value end,
            Set = function(v, fire) apply(v, fire == true) end,
            Reset = function() apply(defaultValue, true) end,
        }
    end

    local function makeDropdown(parent, labelText, options, defaultValue, onChanged, optionImageResolver, enableSearch)
        local HAS_IMG = type(optionImageResolver) == "function"
        local ITEM_H = HAS_IMG and 96 or 34
        local BOX_H = HAS_IMG and 120 or 34
        local COMPACT_BOX_H = HAS_IMG and 100 or 28
        local listH = math.min(#options * ITEM_H + 6, 330)

        local holder = create("Frame", {
            Size = UDim2.new(1, 0, 0, BOX_H + 6),
            BackgroundTransparency = 1,
            ClipsDescendants = true,
        }, parent)

        local button = create("TextButton", {
            Position = UDim2.fromOffset(4, 3),
            Size = UDim2.new(1, -8, 0, BOX_H),
            BackgroundColor3 = C.bg,
            Text = "",
            AutoButtonColor = false,
        }, holder)
        round(button, 7)
        local btnStroke = outline(button, 1, 0.6)

        create("TextLabel", {
            Position = HAS_IMG and UDim2.new(0, 12, 0.5, -20) or UDim2.fromOffset(10, 0),
            Size = HAS_IMG and UDim2.new(1, -146, 0, 16) or UDim2.new(0.45, -10, 1, 0),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.sub,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, button)

        local selected = table.find(options, defaultValue) and defaultValue or options[1]
        local selectedAvatarImage, selectedSlot
        if HAS_IMG then
            -- Slot di kanan: thumbnail full body statis (fallback) + ViewportFrame yang muter 360 derajat.
            selectedSlot = create("Frame", {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -34, 0.5, 0),
                Size = UDim2.new(0, 92, 1, -14),
                BackgroundColor3 = C.hover,
                BackgroundTransparency = 0.6,
                ClipsDescendants = true,
            }, button)
            round(selectedSlot, 9)
            outline(selectedSlot, 1, 0.5, Color3.fromRGB(255, 255, 255))
            create("UIPadding", {
                PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3),
                PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 3),
            }, selectedSlot)
            selectedAvatarImage = create("ImageLabel", {
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                Image = "",
                ScaleType = Enum.ScaleType.Fit,
            }, selectedSlot)
        end
        local valueText = create("TextLabel", {
            Position = HAS_IMG and UDim2.new(0, 12, 0.5, -2) or UDim2.new(0.45, 0, 0, 0),
            Size = HAS_IMG and UDim2.new(1, -146, 0, 22) or UDim2.new(0.55, -30, 1, 0),
            BackgroundTransparency = 1,
            Text = selected,
            TextColor3 = accentText(),
            TextSize = HAS_IMG and 14 or 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = HAS_IMG and Enum.TextXAlignment.Left or Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, button)
        onAccent(function()
            valueText.TextColor3 = accentText()
        end)
        local chevron = makeChevron(button, C.muted, UDim2.new(1, -16, 0.5, 0))

        local list = create("ScrollingFrame", {
            Position = UDim2.fromOffset(4, BOX_H + 8),
            Size = UDim2.new(1, -8, 0, listH),
            BackgroundColor3 = C.bg,
            BorderSizePixel = 0,
            Visible = false,
            CanvasSize = UDim2.new(0, 0, 0, 0),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = C.muted,
            ClipsDescendants = true,
        }, holder)
        round(list, 7)
        outline(list, 1, 0.6)
        create("UIListLayout", {SortOrder = Enum.SortOrder.LayoutOrder}, list)
        create("UIPadding", {
            PaddingTop = UDim.new(0, 3),
            PaddingBottom = UDim.new(0, 3),
            PaddingLeft = UDim.new(0, 3),
            PaddingRight = UDim.new(0, 3),
        }, list)

        -- Optional lightweight search field for long dropdown libraries.
        local searchBox
        if enableSearch then
            searchBox = create("TextBox", {
                Name = "DropdownSearch",
                Size = UDim2.new(1, 0, 0, 30),
                BackgroundColor3 = C.panel2,
                BackgroundTransparency = 0.08,
                BorderSizePixel = 0,
                ClearTextOnFocus = false,
                PlaceholderText = "Cari lagu berdasarkan judul...",
                PlaceholderColor3 = C.muted,
                Text = "",
                TextColor3 = C.text,
                TextSize = 11,
                Font = Enum.Font.Gotham,
                TextXAlignment = Enum.TextXAlignment.Left,
                LayoutOrder = 0,
            }, list)
            round(searchBox, 6)
            create("UIPadding", {
                PaddingLeft = UDim.new(0, 9),
                PaddingRight = UDim.new(0, 6),
            }, searchBox)
        end

        local open = false
        local optionButtons = {}
        local optionImageCache = {}
        local optionImageLabels = {}
        local optionImageLoading = {}
        local optionImageQueue = {}
        local optionImageWorkerCount = 0
        local MAX_OPTION_IMAGE_WORKERS = 3
        local currentBoxH = BOX_H
        local optionUserIds = {}
        local rowSpinners = {}
        local selectedSpinner
        local selectedSpinToken = 0

        -- ===== Avatar full body muter 360 derajat (ViewportFrame) =====
        local PlayersSvc = game:GetService("Players")
        local RunSvc = game:GetService("RunService")
        local modelCache, modelWaiters = {}, {}
        local spinners = {}
        local spinConn

        local function getAvatarModel(userId, cb)
            local cached = modelCache[userId]
            if cached ~= nil then
                cb(cached or nil)
                return
            end
            if modelWaiters[userId] then
                table.insert(modelWaiters[userId], cb)
                return
            end
            modelWaiters[userId] = { cb }
            task.spawn(function()
                local model
                local ok = false
                -- pemain yang lagi ada di server: clone karakter aslinya biar proporsi kepala/rambut 100% pas
                pcall(function()
                    local live = PlayersSvc:GetPlayerByUserId(userId)
                    local char = live and live.Character
                    if char and char:FindFirstChild("Head") and (char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart) then
                        local arch = char.Archivable
                        char.Archivable = true
                        local okc, c = pcall(char.Clone, char)
                        char.Archivable = arch
                        if okc and c then model = c; ok = true end
                    end
                end)
                if not model then
                    ok = pcall(function()
                        local desc = PlayersSvc:GetHumanoidDescriptionFromUserId(userId)
                        model = PlayersSvc:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
                    end)
                end
                if ok and model then
                    for _, d in ipairs(model:GetDescendants()) do
                        if d:IsA("BasePart") then
                            d.Anchored = true
                            d.LocalTransparencyModifier = 0
                        elseif d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("ForceField") then
                            d:Destroy()
                        end
                    end
                    local hum = model:FindFirstChildOfClass("Humanoid")
                    if hum then hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
                    -- tunggu mesh/tekstur (termasuk kepala) selesai dimuat biar nggak ada bagian yang kosong
                    pcall(function()
                        game:GetService("ContentProvider"):PreloadAsync(model:GetDescendants())
                    end)
                    local head = model:FindFirstChild("Head")
                    if head and head:IsA("BasePart") then head.Transparency = 0 end
                    modelCache[userId] = model
                else
                    modelCache[userId] = false
                end
                local waiters = modelWaiters[userId]
                modelWaiters[userId] = nil
                for _, f in ipairs(waiters or {}) do
                    pcall(f, modelCache[userId] or nil)
                end
            end)
        end

        local function ensureSpinLoop()
            if spinConn then return end
            spinConn = RunSvc.RenderStepped:Connect(function(dt)
                local any = false
                for h in pairs(spinners) do
                    if h.alive and h.clone and h.vp and h.vp.Parent then
                        any = true
                        h.angle = (h.angle + dt * 0.7) % (math.pi * 2)
                        h.clone:PivotTo(CFrame.new(h.pos) * CFrame.Angles(0, h.angle, 0))
                        -- kepala (+ aksesori kepala) dikunci diem ngadep depan, cuma badan yang muter
                        if h.headParts then
                            for i, hp in ipairs(h.headParts) do
                                if hp.Parent then hp.CFrame = h.headCF[i] end
                            end
                        end
                    elseif not h.alive then
                        spinners[h] = nil
                    end
                end
                if not any and next(spinners) == nil and spinConn then
                    spinConn:Disconnect()
                    spinConn = nil
                end
            end)
        end

        -- container = Frame tempat viewport, staticImage = gambar statis yang disembunyikan saat viewport siap
        local function startSpinner(container, userId, staticImage)
            local handle = { alive = true, angle = 0 }
            if true then -- ganti ke false kalau mau badan muter 360 lagi
                -- thumbnail diem: pakai gambar statis aja, tanpa ViewportFrame
                function handle.Stop() handle.alive = false end
                if staticImage and staticImage.Parent then staticImage.Visible = true end
                return handle
            end
            function handle.Stop()
                handle.alive = false
                spinners[handle] = nil
                if handle.vp then pcall(function() handle.vp:Destroy() end) end
                handle.vp, handle.clone = nil, nil
                if staticImage and staticImage.Parent then staticImage.Visible = true end
            end
            getAvatarModel(userId, function(model)
                if not handle.alive or not model or not container.Parent then return end
                local clone = model:Clone()
                local root = clone:FindFirstChild("HumanoidRootPart") or clone.PrimaryPart
                local pos = root and root.Position or Vector3.new(0, 0, 0)
                local bbCf, size = clone:GetBoundingBox()
                local vp = Instance.new("ViewportFrame")
                vp.BackgroundTransparency = 1
                vp.BorderSizePixel = 0
                vp.Size = UDim2.fromScale(1, 1)
                vp.Ambient = Color3.fromRGB(190, 190, 190)
                vp.LightColor = Color3.fromRGB(255, 255, 255)
                vp.LightDirection = Vector3.new(-0.5, -0.6, -1)
                clone.Parent = vp
                local cam = Instance.new("Camera")
                cam.FieldOfView = 30
                -- fokus ke tengah badan (kepala sampai kaki), sedikit margin biar kepala nggak kepotong
                local focus = Vector3.new(pos.X, bbCf.Position.Y, pos.Z)
                local dist = (size.Y * 0.56) / math.tan(math.rad(15))
                cam.CFrame = CFrame.lookAt(focus + Vector3.new(0, 0, dist), focus)
                cam.Parent = vp
                vp.CurrentCamera = cam
                vp.Parent = container
                handle.vp, handle.clone, handle.pos = vp, clone, pos
                -- cari kepala + aksesori yang nempel di kepala (rambut, topi, wajah) biar nggak ikut muter
                do
                    local head = clone:FindFirstChild("Head")
                    local parts, cfs = {}, {}
                    local faceFront = CFrame.new(pos) * CFrame.Angles(0, math.pi, 0) * CFrame.new(-pos)
                    local function addHeadPart(part)
                        if part and part:IsA("BasePart") then
                            part.Transparency = part.Name == "Handle" and part.Transparency or 0
                            parts[#parts + 1] = part
                            cfs[#cfs + 1] = faceFront * part.CFrame
                        end
                    end
                    if head then
                        addHeadPart(head)
                        -- aksesori kepala: nempel lewat attachment yang namanya ada di Head, atau lewat weld ke Head
                        local function isHeadAccessory(acc)
                            for _, d in ipairs(acc:GetDescendants()) do
                                if d:IsA("Attachment") then
                                    local ha = head:FindFirstChild(d.Name)
                                    if ha and ha:IsA("Attachment") then return true end
                                    local n = string.lower(d.Name)
                                    if n:find("hair", 1, true) or n:find("hat", 1, true) or n:find("face", 1, true) then return true end
                                elseif d:IsA("Weld") or d:IsA("WeldConstraint") or d:IsA("Motor6D") then
                                    if d.Part0 == head or d.Part1 == head then return true end
                                end
                            end
                            return false
                        end
                        for _, acc in ipairs(clone:GetDescendants()) do
                            if acc:IsA("Accessory") and isHeadAccessory(acc) then
                                for _, d in ipairs(acc:GetDescendants()) do
                                    if d:IsA("BasePart") then addHeadPart(d) end
                                end
                            end
                        end
                        handle.headParts, handle.headCF = parts, cfs
                        for i, hp in ipairs(parts) do hp.CFrame = cfs[i] end
                    end
                end
                if staticImage then staticImage.Visible = false end
                spinners[handle] = true
                ensureSpinLoop()
            end)
            return handle
        end

        local function resolveUserId(opt, cb)
            if optionUserIds[opt] then cb(optionUserIds[opt]) return end
            task.spawn(function()
                local ok, userId = pcall(optionImageResolver, opt)
                if ok and tonumber(userId) then
                    optionUserIds[opt] = tonumber(userId)
                    cb(optionUserIds[opt])
                end
            end)
        end

        local function updateSelectedSpinner()
            if not HAS_IMG or not selectedSlot then return end
            selectedSpinToken = selectedSpinToken + 1
            local token = selectedSpinToken
            if selectedSpinner then selectedSpinner.Stop(); selectedSpinner = nil end
            local opt = selected
            resolveUserId(opt, function(userId)
                if token ~= selectedSpinToken then return end
                selectedSpinner = startSpinner(selectedSlot, userId, selectedAvatarImage)
            end)
        end

        local function stopRowSpin(opt)
            local h = rowSpinners[opt]
            if type(h) == "table" then h.Stop() end
            rowSpinners[opt] = nil
        end

        local function startRowSpin(opt, slot, img)
            if not HAS_IMG or rowSpinners[opt] then return end
            rowSpinners[opt] = true
            resolveUserId(opt, function(userId)
                if rowSpinners[opt] ~= true then return end
                rowSpinners[opt] = startSpinner(slot, userId, img)
            end)
        end

        local function refreshSize()
            local closedH = currentBoxH + 6
            holder.Size = UDim2.new(1, 0, 0, open and (closedH + listH + 4) or closedH)
            button.Size = UDim2.new(1, -8, 0, currentBoxH)
            list.Position = UDim2.fromOffset(4, closedH + 2)
            list.Visible = open
        end

        local function loadOptionImage(opt)
            if type(optionImageResolver) ~= "function" then return end
            if optionImageCache[opt] ~= nil or optionImageLoading[opt] then return end
            if not optionImageLabels[opt] then return end
            optionImageLoading[opt] = true
            table.insert(optionImageQueue, opt)
            if optionImageWorkerCount >= MAX_OPTION_IMAGE_WORKERS then return end
            optionImageWorkerCount = optionImageWorkerCount + 1
            task.spawn(function()
                while #optionImageQueue > 0 do
                    local current = table.remove(optionImageQueue, 1)
                    if current then
                        local ok, userId = pcall(optionImageResolver, current)
                        if ok and tonumber(userId) then
                            optionUserIds[current] = tonumber(userId)
                            local imageUrl = "rbxthumb://type=Avatar&id=" .. tostring(userId) .. "&w=150&h=150"
                            optionImageCache[current] = imageUrl
                            local imageLabel = optionImageLabels[current]
                            if imageLabel and imageLabel.Parent then imageLabel.Image = imageUrl end
                            if current == selected and selectedAvatarImage then selectedAvatarImage.Image = imageUrl end
                        else
                            optionImageCache[current] = false
                        end
                        optionImageLoading[current] = nil
                    end
                    task.wait(0.02)
                end
                optionImageWorkerCount = math.max(0, optionImageWorkerCount - 1)
            end)
        end

        local function loadVisibleOptionImages()
            if not open or type(optionImageResolver) ~= "function" then return end
            local top = list.AbsolutePosition.Y
            local bottom = top + list.AbsoluteSize.Y
            for opt, imageLabel in pairs(optionImageLabels) do
                local row = optionButtons[opt] and optionButtons[opt].row
                if row and row.AbsolutePosition.Y + row.AbsoluteSize.Y >= top
                        and row.AbsolutePosition.Y <= bottom then
                    loadOptionImage(opt)
                end
            end
        end

        local function setOpen(v)
            open = v
            refreshSize()
            if open then
                task.defer(loadVisibleOptionImages)
                local entry = optionButtons[selected]
                if entry and entry.slot then startRowSpin(selected, entry.slot, entry.img) end
            else
                for opt in pairs(optionButtons) do stopRowSpin(opt) end
            end
            tween(chevron.Holder, 0.15, {Rotation = open and 180 or 0})
            tween(btnStroke, 0.12, {Transparency = open and 0.2 or 0.6})
        end

        local function refreshChecks()
            for value, o in pairs(optionButtons) do
                local isSel = value == selected
                o.row.BackgroundTransparency = isSel and 0.85 or 1
                o.dot.Visible = isSel
                o.label.TextColor3 = isSel and C.text or C.sub
            end
        end

        local function select(v, silent)
            if not table.find(options, v) then return end
            selected = v
            valueText.Text = v
            if selectedAvatarImage then
                selectedAvatarImage.Image = (type(optionImageCache[v]) == "string" and optionImageCache[v]) or ""
                if optionImageCache[v] == nil then loadOptionImage(v) end
                updateSelectedSpinner()
            end
            refreshChecks()
            if onChanged and not silent then
                task.defer(pcall, onChanged, v)
            end
        end

        for i, opt in ipairs(options) do
            local ob = create("TextButton", {
                Size = UDim2.new(1, 0, 0, ITEM_H),
                BackgroundColor3 = C.hover,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = i,
            }, list)
            ob.BackgroundTransparency = 1
            round(ob, 5)
            local dot = create("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 2, 0.5, 0),
                Size = UDim2.fromOffset(4, 4),
                BackgroundColor3 = accent,
                BorderSizePixel = 0,
                Visible = false,
            }, ob)
            round(dot, 3)
            onAccent(function()
                dot.BackgroundColor3 = accent
            end)
            local optionAvatarImage, optionSlot
            if HAS_IMG then
                -- Kiri: nama. Kanan: thumbnail full body (muter 360 kalau dipilih / di-hover).
                optionSlot = create("Frame", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -8, 0.5, 0),
                    Size = UDim2.new(0, 72, 1, -12),
                    BackgroundColor3 = C.hover,
                    BackgroundTransparency = 0.6,
                    ClipsDescendants = true,
                }, ob)
                round(optionSlot, 8)
                outline(optionSlot, 1, 0.55, Color3.fromRGB(255, 255, 255))
                create("UIPadding", {
                    PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2),
                    PaddingLeft = UDim.new(0, 2), PaddingRight = UDim.new(0, 2),
                }, optionSlot)
                optionAvatarImage = create("ImageLabel", {
                    Size = UDim2.fromScale(1, 1),
                    BackgroundTransparency = 1,
                    Image = "",
                    ScaleType = Enum.ScaleType.Fit,
                }, optionSlot)
                optionImageLabels[opt] = optionAvatarImage
            end
            local l = create("TextLabel", {
                Position = UDim2.fromOffset(HAS_IMG and 14 or 22, 0),
                Size = UDim2.new(1, HAS_IMG and -100 or -28, 1, 0),
                BackgroundTransparency = 1,
                Text = opt,
                TextColor3 = C.sub,
                TextSize = HAS_IMG and 13 or 12,
                Font = Enum.Font.Gotham,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
            }, ob)
            ob.MouseEnter:Connect(function()
                if not canHover() then return end
                tween(ob, 0.1, {BackgroundTransparency = (selected == opt) and 0.75 or 0.6})
                if optionSlot then startRowSpin(opt, optionSlot, optionAvatarImage) end
            end)
            ob.MouseLeave:Connect(function()
                tween(ob, 0.1, {BackgroundTransparency = (selected == opt) and 0.85 or 1})
                if optionSlot and opt ~= selected then stopRowSpin(opt) end
            end)
            ob.Activated:Connect(function()
                select(opt)
                setOpen(false)
            end)
            optionButtons[opt] = {label = l, dot = dot, row = ob, slot = optionSlot, img = optionAvatarImage}
        end

        if searchBox then
            searchBox:GetPropertyChangedSignal("Text"):Connect(function()
                local query = string.lower((searchBox.Text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
                local visibleCount = 0
                for _, opt in ipairs(options) do
                    local entry = optionButtons[opt]
                    local show = query == "" or string.find(string.lower(opt), query, 1, true) ~= nil
                    entry.row.Visible = show
                    if show then
                        visibleCount = visibleCount + 1
                        entry.row.LayoutOrder = visibleCount
                    end
                end
                -- Keep the search field at the top of the scrolling list.
                searchBox.LayoutOrder = -1
                if visibleCount == 0 then
                    -- The empty state is conveyed by the empty filtered list; no extra
                    -- per-keystroke GUI objects are created.
                end
                list.CanvasPosition = Vector2.new(0, 0)
            end)
        end
        refreshChecks()
        if type(optionImageResolver) == "function" then
            list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
                task.defer(loadVisibleOptionImages)
            end)
            -- Warm the selected preview and first screen of preset thumbnails while the menu is idle.
            task.defer(function()
                updateSelectedSpinner()
                loadOptionImage(selected)
                for i, opt in ipairs(options) do
                    if i > 7 then break end
                    loadOptionImage(opt)
                end
            end)
        end

        button.Activated:Connect(function()
            setOpen(not open)
        end)

        table.insert(compactTargets, {
            applyCompact = function(isCompact)
                currentBoxH = isCompact and COMPACT_BOX_H or BOX_H
                refreshSize()
            end,
        })

        return {
            Holder = holder,
            Get = function() return selected end,
            Set = function(v, fire) select(v, not fire) end,
            Reset = function() select(defaultValue, false) end,
        }
    end

    local function makeButton(parent, text, onClick)
        local b = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 36),
            BackgroundColor3 = C.bg,
            Text = text,
            TextColor3 = C.text,
            TextSize = 13,
            Font = Enum.Font.GothamMedium,
            AutoButtonColor = false,
        }, parent)
        round(b, 8)
        local st = outline(b, 1, 0.4)
        b.MouseEnter:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.panel2})
            tween(st, 0.1, {Transparency = 0.05})
        end)
        b.MouseLeave:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.bg})
            tween(st, 0.1, {Transparency = 0.4})
        end)
        b.MouseButton1Down:Connect(function()
            tween(b, 0.06, {BackgroundColor3 = C.hover})
        end)
        b.Activated:Connect(function()
            tween(b, 0.1, {BackgroundColor3 = C.panel2})
            if onClick then onClick() end
        end)
        return b
    end

    local function makeNote(parent, text, height)
        return create("TextLabel", {
            Size = UDim2.new(1, 0, 0, height or 40),
            BackgroundTransparency = 1,
            Text = text,
            TextColor3 = C.muted,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
        }, parent)
    end

    local function makeInfoRow(parent, key, val)
        local row = create("Frame", {
            Size = UDim2.new(1, 0, 0, 26),
            BackgroundTransparency = 1,
        }, parent)
        create("TextLabel", {
            Position = UDim2.fromOffset(8, 0),
            Size = UDim2.new(0.5, -8, 1, 0),
            BackgroundTransparency = 1,
            Text = key,
            TextColor3 = C.sub,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, row)
        local valueLabel = create("TextLabel", {
            Position = UDim2.fromScale(0.5, 0),
            Size = UDim2.new(0.5, -8, 1, 0),
            BackgroundTransparency = 1,
            Text = tostring(val),
            TextColor3 = C.text,
            TextSize = 12,
            Font = Enum.Font.GothamMedium,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
        }, row)
        return {
            Row = row,
            Value = valueLabel,
            SetValue = function(v) valueLabel.Text = tostring(v) end,
        }
    end

    local ACCENTS = {
        {"TianHub White",  Color3.fromRGB(255, 255, 255)},
        {"TianHub Pink",   Color3.fromRGB(255, 65, 190)},
        {"TianHub Purple", Color3.fromRGB(170, 91, 255)},
        {"Platinum",       Color3.fromRGB(240, 242, 246)},
        {"Lavender",       Color3.fromRGB(220, 160, 255)},
    }

    local function makeAccentPicker(parent, labelText)
        local holder = create("Frame", {
            Size = UDim2.new(1, 0, 0, 58),
            BackgroundTransparency = 1,
        }, parent)
        create("TextLabel", {
            Position = UDim2.fromOffset(8, 3),
            Size = UDim2.new(1, -16, 0, 20),
            BackgroundTransparency = 1,
            Text = labelText,
            TextColor3 = C.text,
            TextSize = 13,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, holder)
        local row = create("Frame", {
            Position = UDim2.fromOffset(10, 28),
            Size = UDim2.new(1, -20, 0, 26),
            BackgroundTransparency = 1,
        }, holder)
        create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            Padding = UDim.new(0, 9),
            SortOrder = Enum.SortOrder.LayoutOrder,
            VerticalAlignment = Enum.VerticalAlignment.Center,
        }, row)

        local selected = ACCENTS[1][1]
        local swatches = {}

        local function refresh()
            for name, s in pairs(swatches) do
                s.Transparency = (name == selected) and 0 or 1
            end
        end
        local function select(name)
            for _, a in ipairs(ACCENTS) do
                if a[1] == name then
                    selected = name
                    refresh()
                    setAccent(a[2])
                    return
                end
            end
        end

        for i, a in ipairs(ACCENTS) do
            local sw = create("TextButton", {
                Size = UDim2.fromOffset(20, 20),
                BackgroundColor3 = a[2],
                Text = "",
                AutoButtonColor = false,
                LayoutOrder = i,
            }, row)
            round(sw, 10)
            swatches[a[1]] = outline(sw, 2, 1, C.text)
            sw.Activated:Connect(function()
                select(a[1])
            end)
        end
        refresh()

        return {
            Holder = holder,
            Get = function() return selected end,
            Set = function(v) select(v) end,
            Reset = function() select(ACCENTS[1][1]) end,
        }
    end

    local currentToast = nil
    local function toast(text)
        local n = controls["Notifications"]
        if n and not n.Get() then return end
        if currentToast and currentToast.Parent then currentToast:Destroy() end
        local t = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, -60),
            Size = UDim2.fromOffset(300, 42),
            BackgroundColor3 = C.panel2,
            BorderSizePixel = 0,
            ZIndex = 400,
        }, UI.gui)
        round(t, 12)
        outline(t, 1, 0.2)
        create("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 12, 0.5, 0),
            Size = UDim2.fromOffset(8, 8),
            BackgroundColor3 = C.text,
            BorderSizePixel = 0,
            ZIndex = 401,
        }, t)
        local dot = t:FindFirstChildOfClass("Frame")
        if dot then round(dot, 8) end
        create("TextLabel", {
            Position = UDim2.fromOffset(30, 0),
            Size = UDim2.new(1, -40, 1, 0),
            BackgroundTransparency = 1,
            Text = (UI.Tr and UI.Tr(text)) or text,
            TextColor3 = C.text,
            TextSize = 14,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 401,
        }, t)
        currentToast = t
        tween(t, 0.22, {Position = UDim2.new(0.5, 0, 0, 14)})
        task.delay(2.2, function()
            if t.Parent then
                local tw = tween(t, 0.2, {Position = UDim2.new(0.5, 0, 0, -60)})
                tw.Completed:Once(function()
                    if t.Parent then t:Destroy() end
                end)
            end
        end)
    end

    local hideToken = 0

    -- Animasi buka/tutup dikembalikan (sama dengan versi yang garis GroupBox-nya normal):
    -- tween GroupTransparency/popValue memaksa CanvasGroup "Main" ter-render ulang,
    -- sehingga stroke gradient GroupBox langsung tergambar (tanpa perlu pencet/scroll).
    local function openUI()
        isOpen = true
        hideToken += 1
        shell.Visible = true
        tween(openStroke, 0.12, {Transparency = 0})
        popValue.Value = 0.95
        main.GroupTransparency = 1
        tween(popValue, 0.15, {Value = 1})
        tween(main, 0.15, {GroupTransparency = baseTransparency})
    end

    local function hideUI(callback)
        isOpen = false
        hideToken += 1
        local myToken = hideToken
        tween(openStroke, 0.12, {Transparency = 0.45})
        tween(popValue, 0.12, {Value = 0.95})
        local t = tween(main, 0.12, {GroupTransparency = 1})
        t.Completed:Once(function()
            if not isOpen and myToken == hideToken then
                shell.Visible = false
                if callback then callback() end
            end
        end)
    end

    do
        local a = makeCard("Settings", "General", 1)
        controls["Show Status"] = makeToggle(a, "Show Status", true, function(v)
            statusPill.Visible = v
        end)
        controls["UI Animations"] = makeToggle(a, "UI Animations", true, function(v)
            animationsEnabled = v
        end)
        controls["Interface Scale"] = makeSlider(a, "Interface Scale", 50, 120, 95, function(v)
            userScale = v / 100
            updateScale()
        end, "%")
        controls["UI Opacity"] = makeSlider(a, "UI Opacity", 70, 200, 96, function(v)
            baseTransparency = 1 - v / 100
            if isOpen then main.GroupTransparency = baseTransparency end
        end, "%")
        setTianHubBackgroundVisibility(500)

        local b = makeCard("Settings", "Accent Color", 2)
        controls["Accent Color"] = makeAccentPicker(b, "Accent")

        local w = makeCard("Settings", "Window", 2)
        controls["Lock GUI"] = makeToggle(w, "Lock GUI", true, function(v)
            guiLocked = v == true
            toast(guiLocked and "GUI position locked" or "GUI position unlocked")
        end)
        makeButton(w, "Reset Position", function()
            shell.Position = UDim2.fromScale(0.5, 0.5)
            toast("Window position reset")
        end)

        -- Compact Mode moved into this script's Settings tab.
        local compactCard = makeCard("Settings", "Preferences", 2)
        controls["Compact Mode"] = makeToggle(compactCard, "Compact Mode", true, function(v)
            compactMode = v
            for _, item in ipairs(compactTargets) do
                if item.applyCompact then
                    item.applyCompact(v)
                elseif item.object and item.object.Parent then
                    local h = v and item.compact or item.normal
                    item.object.Size = UDim2.new(1, 0, 0, h)
                    if item.kind == "slider" then
                        local hit = item.object:FindFirstChildWhichIsA("TextButton")
                        if hit then hit.Position = UDim2.fromOffset(16, v and 21 or 26) end
                    end
                end
            end
        end)

        -- Defaults: status pill shown; main TianHub UI remains enabled.
        statusPill.Visible = true
        controls["Show Status"].Set(true, true)
        controls["Lock GUI"].Set(true, true)
        controls["Compact Mode"].Set(true, true)
    end

    do
        local execName = "Unknown"
        pcall(function()
            if identifyexecutor then
                local n, v = identifyexecutor()
                execName = tostring(n) .. (v and (" " .. tostring(v)) or "")
            end
        end)
        local ageDays = player.AccountAge
        local ageText = string.format("%dy %dm %dd", math.floor(ageDays / 365), math.floor((ageDays % 365) / 30), (ageDays % 365) % 30)
        local membership = (tostring(player.MembershipType):gsub("Enum.MembershipType.", ""))

        local a = makeCard("Settings", "Player", 1)
        local rowDN = makeInfoRow(a, "Display Name", player.DisplayName)
        local rowUN = makeInfoRow(a, "Username", "@" .. player.Name)
        local rowID = makeInfoRow(a, "User ID", player.UserId)
        UI.setStreamer = function(on)
            rowDN.SetValue(on and "Hidden" or player.DisplayName)
            rowUN.SetValue(on and "@hidden" or ("@" .. player.Name))
            rowID.SetValue(on and "Hidden" or player.UserId)
        end
        makeInfoRow(a, "Account Age", ageText)
        makeInfoRow(a, "Membership", membership)
        makeInfoRow(a, "Executor", execName)

        local s = makeCard("Settings", "Server", 2)
        makeInfoRow(s, "Place ID", game.PlaceId)
        makeInfoRow(s, "Job ID", string.sub(game.JobId, 1, 8) .. "...")

        local ab = makeCard("Settings", "About", 2)
        makeInfoRow(ab, "Name", HUB_NAME)
        makeInfoRow(ab, "Version", HUB_VERSION)
    end

    -- ===== HOME TAB =====
    xpcall(function() -- fungsi sendiri: menghindari batas 200 local di fungsi utama
        local startTime = os.clock()
        local gameName = "..."
        local function hasText(v) return type(v) == "string" and v ~= "" end
        local GOOD, WARN, BAD = Color3.fromRGB(110, 220, 140), Color3.fromRGB(240, 200, 90), Color3.fromRGB(240, 100, 100)

        -- lapisan gelap bergradasi di atas gambar supaya teks tetap terbaca
        local function addShade(parent, topT, bottomT)
            local shade = create("Frame", {
                Size = UDim2.fromScale(1, 1),
                BackgroundColor3 = Color3.new(0, 0, 0),
                BackgroundTransparency = 0,
                BorderSizePixel = 0,
            }, parent)
            round(shade, 10)
            create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(topT, bottomT) }, shade)
            return shade
        end

        local function label(parent, props)
            props.BackgroundTransparency = 1
            props.Font = props.Font or Enum.Font.Gotham
            props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
            props.TextTruncate = Enum.TextTruncate.AtEnd
            return create("TextLabel", props, parent)
        end

        -- ===== Profil (avatar asli kita) =====
        local profile = makeCard("Home", "Profil", 1)
        local prow = create("Frame", {
            Size = UDim2.new(1, 0, 0, 112),
            BackgroundTransparency = 1,
        }, profile)
        local avatarFrame = create("Frame", {
            Size = UDim2.fromOffset(104, 104),
            Position = UDim2.fromOffset(2, 4),
            BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, BorderSizePixel = 0,
            ClipsDescendants = true,
        }, prow)
        round(avatarFrame, 14)
        outline(avatarFrame, 1.5, 0.35, Color3.fromRGB(255, 255, 255))
        local avatarImg = create("ImageLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Image = string.format("rbxthumb://type=AvatarBust&id=%d&w=150&h=150", player.UserId),
            ScaleType = Enum.ScaleType.Crop,
        }, avatarFrame)
        round(avatarImg, 14)
        local function greeting(hidden)
            return "Halo, " .. (hidden and "Streamer" or player.DisplayName) .. "!"
        end
        local heroTitle = label(prow, {
            Position = UDim2.fromOffset(122, 8), Size = UDim2.new(1, -126, 0, 26),
            Text = greeting(false), TextColor3 = C.text, TextSize = 18, Font = Enum.Font.GothamBold,
        })
        local heroUser = label(prow, {
            Position = UDim2.fromOffset(122, 36), Size = UDim2.new(1, -126, 0, 16),
            Text = "@" .. player.Name, TextColor3 = C.muted, TextSize = 12,
        })
        local ageDays = player.AccountAge
        local ageText = string.format("%dy %dm", math.floor(ageDays / 365), math.floor((ageDays % 365) / 30))
        local membership = (tostring(player.MembershipType):gsub("Enum.MembershipType.", ""))
        label(prow, {
            Position = UDim2.fromOffset(122, 62), Size = UDim2.new(1, -126, 0, 16),
            Text = "Akun " .. ageText .. "  •  " .. membership, TextColor3 = C.sub, TextSize = 12,
        })
        label(prow, {
            Position = UDim2.fromOffset(122, 84), Size = UDim2.new(1, -126, 0, 16),
            Text = HUB_NAME .. " Premium  •  " .. HUB_VERSION, TextColor3 = C.muted, TextSize = 11,
            Font = Enum.Font.GothamMedium,
        })
        local prevStreamer = UI.setStreamer
        UI.setStreamer = function(on)
            if prevStreamer then prevStreamer(on) end
            heroTitle.Text = greeting(on)
            heroUser.Text = on and "@hidden" or ("@" .. player.Name)
            avatarImg.ImageTransparency = on and 1 or 0
        end

        -- ===== Bahasa (pilih Indonesia / English, pakai thumbnail bendera) =====
        do
            local LANG_FILE = "TianHub_language.txt"
            local langCode = "id"
            pcall(function()
                local loc = tostring(game:GetService("LocalizationService").RobloxLocaleId or ""):lower()
                if loc ~= "" and loc:sub(1, 2) ~= "id" then langCode = "en" end
            end)
            pcall(function()
                if type(isfile) == "function" and type(readfile) == "function" and isfile(LANG_FILE) then
                    local saved = tostring(readfile(LANG_FILE)):lower():gsub("%s+", "")
                    if saved == "es" then saved = "en" end
                    if saved == "en" or saved == "id" then langCode = saved end
                end
            end)

            -- Teks asli script ditulis Indonesia. "id" = tampil apa adanya, "en" = diterjemahkan.
            local EN_EXACT = {
                ["Belum diatur"] = "Not set",
                ["AKTIF"] = "ON",
                ["NONAKTIF"] = "OFF",
                ["Salin"] = "Copy",
                ["tidak terbaca"] = "unreadable",
                ["Controller belum ketemu, pakai fallback tombol"] = "Controller not found yet, using the button fallback",
                ["Killer pakai King's Scourge"] = "Killer is using King's Scourge",
                ["Killer tidak pakai King's Scourge"] = "Killer is not using King's Scourge",
                ["Memindai perk killer..."] = "Scanning killer perks...",
                ["Enabled — drop instan saat killer beneran masuk area pallet"] = "Enabled: instant drop when the killer actually enters the pallet area",
                ["Status: ga tersedia"] = "Status: unavailable",
                ["Status: siap"] = "Status: ready",
                ["Status: memuat..."] = "Status: loading...",
                ["ga tersedia"] = "unavailable",
                ["Snake Step: kecepatan crouch"] = "Snake Step: crouch speed",
                ["karakter belum siap"] = "character not ready",
                ["sedang digantung"] = "currently hooked",
                ["sedang melakukan aksi"] = "busy with another action",
                ["buka roda"] = "open wheel",
                ["Executor kamu tidak mensupport setfpscap!"] = "Your executor does not support setfpscap!",
                ["Killer: Tidak ada data"] = "Killer: no data",
                ["Karakter tidak ditemukan!"] = "Character not found!",
                ["Gagal memuat aset dari server!"] = "Failed to load assets from the server!",
                ["Morph berhasil diterapkan!"] = "Morph applied!",
                ["Preset berhasil diterapkan"] = "Preset applied",
                ["username (tanpa @)"] = "username (without @)",
                ["Masukkan username dulu!"] = "Enter a username first!",
                ["Avatar dikembalikan"] = "Avatar restored",
                ["Gagal mengembalikan avatar"] = "Failed to restore avatar",
                ["Character tidak ditemukan"] = "Character not found",
                ["Preset tidak valid"] = "Invalid preset",
                ["Head tidak ditemukan"] = "Head not found",
                ["Headless aktif!"] = "Headless on!",
                ["Headless dimatikan"] = "Headless off",
                ["Korblox Right Leg aktif!"] = "Korblox Right Leg on!",
                ["Korblox dimatikan"] = "Korblox off",
                ["Right Leg tidak ditemukan"] = "Right Leg not found",
                ["Cari lagu berdasarkan judul..."] = "Search songs by title...",
                ["Lepas"] = "Release",
                ["Ga ada survivor di depan"] = "No survivor in front",
                ["Cuma jalan pas jadi killer Hidden"] = "Only works as the Hidden killer",
                ["Tombol skill Hidden ga ketemu"] = "Hidden skill button not found",
                ["Ga didukung di executor ini"] = "Not supported on this executor",
                ["Tombol Combo Hidden"] = "Hidden Combo Button",
                ["Dongak Kamera Otomatis"] = "Auto Camera Look-Up",
                ["Tinggi Dongak Kamera"] = "Camera Look-Up Angle",
                ["Dongak Kamera Otomatis (Knock)"] = "Auto Camera Look-Up (Knock)",
                ["Tinggi Dongak Kamera (Knock)"] = "Camera Look-Up Angle (Knock)",
                ["Jeda Loncat > Dash"] = "Jump > Dash Delay",
                ["Kamu sudah menggendong"] = "You are already carrying someone",
                ["Ga ada survivor knocked di dekatmu"] = "No knocked survivor nearby",
                ["Remote gendong ga ketemu"] = "Carry remote not found",
                ["Tombol Dash Combo Knock"] = "Dash Combo Knock Button",
                ["Jarak Gendong"] = "Carry Range",
                ["Mencari server..."] = "Searching for a server...",
                ["Mencari server baru (sedikit pemain)..."] = "Searching for a new server (few players)...",
                ["Server lain tidak ditemukan"] = "No other server found",
                ["Isi nama config terlebih dahulu"] = "Enter a config name first",
                ["Executor tidak mendukung writefile"] = "Executor does not support writefile",
                ["Gagal membuat data config"] = "Failed to build config data",
                ["Gagal menyimpan config"] = "Failed to save config",
                ["Executor tidak mendukung readfile/isfile"] = "Executor does not support readfile/isfile",
                ["Gagal membaca config"] = "Failed to read config",
                ["Format config tidak valid"] = "Invalid config format",
                ["Masukkan nama config"] = "Enter a config name",
                ["CARA PAKAI CONFIG\n• Save: tulis nama config, klik Save\n• Load: pilih Saved Configs, klik Load\n• Load akan menerapkan kembali setting fitur yang tersimpan\n• Auto Load: config terakhir dapat dipulihkan saat script start\n• Delete: hapus config yang dipilih"] = "HOW TO USE CONFIGS\n• Save: type a config name, tap Save\n• Load: pick it in Saved Configs, tap Load\n• Load re-applies the saved feature settings\n• Auto Load: restores the last config when the script starts\n• Delete: removes the selected config",
                ["Bahasa"] = "Language",
                ["Profil"] = "Profile",
                ["Sesi"] = "Session",
                ["Pemain"] = "Players",
                ["Waktu main"] = "Play time",
                ["Pemain di Map"] = "Players in Map",
                ["Game Didukung"] = "Supported Game",
                ["Game didukung"] = "Supported game",
                ["Game saat ini"] = "Current game",
                ["Game ini belum didukung"] = "This game is not supported yet",
                ["Pembuat"] = "Creator",
                ["Versi"] = "Version",
                ["Memuat..."] = "Loading...",
                ["● Memuat"] = "● Loading",
                ["● Didukung"] = "● Supported",
                ["● Tidak dikenal"] = "● Unknown",
                ["Salin Discord"] = "Copy Discord",
                ["Salin Link"] = "Copy Link",
                ["Tidak pakai item"] = "No item",
                ["Folder Emotes game tidak ketemu"] = "Game Emotes folder not found",
                ["Pilih config terlebih dahulu"] = "Select a config first",
                ["Daftar config diperbarui"] = "Config list refreshed",
                ["Gagal menghapus config"] = "Failed to delete config",
                ["File config tidak ditemukan atau executor tidak mendukung delfile"] = "Config file not found or executor does not support delfile",
            }
            local EN_PATTERNS = {
                {"^Halo, (.+)!$", "Hello, %1!"},
                {"^Akun (.+)$", "Account %1"},
                {"^(.-) belum diatur$", "%1 is not set"},
                {"^(.-) disalin$", "%1 copied"},
                {"^Executor tidak mendukung salin: (.+)$", "Executor does not support copy: %1"},
                {"^Config dihapus: (.+)$", "Config deleted: %1"},
                {"^Config tersimpan: (.+)$", "Config saved: %1"},
                {"^Config dimuat: (.+)$", "Config loaded: %1"},
                {"^Config tidak ditemukan: (.+)$", "Config not found: %1"},
                {"^tidak bisa emote: (.+)$", "cannot emote: %1"},
                {"^Perk: (.*)tidak terbaca$", "Perk: %1unreadable"},
                {"^Item: (.+)$", "Item: %1"},
                {"^(.-) dtk$", "%1 s"},
                {"^Gagal memuat (.+)$", "Failed to load %1"},
                {"^Username tidak ditemukan: (.+)$", "Username not found: %1"},
                {"^Pindah server %((.+)$", "Switching server (%1"},
                {"^(.-): gagal dimuat$", "%1: failed to load"},
                {"^(.-): animasi tidak bisa dimainkan$", "%1: animation cannot be played"},
                {"^(.-) emote ditemukan %(tombol G / ikon di layar%)$", "%1 emotes found (G key / on-screen icon)"},
                {"^(.-)ga tersedia$", "%1unavailable"},
            }

            local TRANS = {
                en = {EN_EXACT, EN_PATTERNS},
            }

            local function translate(s)
                if type(s) ~= "string" or s == "" then return s end
                local tag, rest = s:match("^(%[%u+%] )(.*)$")
                if tag then return tag .. translate(rest) end
                local set = TRANS[langCode]
                if not set then return s end
                local hit = set[1][s]
                if hit then return hit end
                for _, p in ipairs(set[2]) do
                    local out, n = s:gsub(p[1], p[2])
                    if n > 0 then return out end
                end
                return s
            end
            UI.Tr = function(s)
                if langCode ~= "id" then return translate(s) end
                return s
            end

            -- Terjemahkan satu label. Teks asli disimpan di atribut supaya bisa dikembalikan ke Indonesia.
            local function applyLabel(o)
                if not (o:IsA("TextLabel") or o:IsA("TextButton")) then return end
                local cur = o.Text
                if cur == "" then return end
                local base = o:GetAttribute("TH_Orig")
                if base == nil or cur ~= o:GetAttribute("TH_Set") then base = cur end
                local want = (langCode ~= "id") and translate(base) or base
                if want ~= cur then
                    o:SetAttribute("TH_Orig", base)
                    o:SetAttribute("TH_Set", want)
                    o.Text = want
                end
            end
            local homeScroll = pages["Home"] and pages["Home"].scroll
            local function hookLabel(o)
                if not (o:IsA("TextLabel") or o:IsA("TextButton")) or o:GetAttribute("TH_Hook") then return end
                o:SetAttribute("TH_Hook", true)
                o:GetPropertyChangedSignal("Text"):Connect(function()
                    if langCode ~= "id" then applyLabel(o) end
                end)
            end
            local function applyBox(o)
                if not o:IsA("TextBox") then return end
                local base = o:GetAttribute("TH_Orig") or o.PlaceholderText
                o:SetAttribute("TH_Orig", base)
                o.PlaceholderText = (langCode ~= "id") and translate(base) or base
            end
            local function applyAll()
                local n = 0
                for _, o in ipairs(gui:GetDescendants()) do
                    pcall(hookLabel, o)
                    pcall(applyLabel, o)
                    pcall(applyBox, o)
                    n = n + 1
                    if n % 400 == 0 then task.wait() end
                end
            end
            -- label baru (tab lain, tombol floating) ikut dipantau dan diterjemahkan
            gui.DescendantAdded:Connect(function(o)
                task.defer(function()
                    pcall(hookLabel, o)
                    if langCode ~= "id" then pcall(applyLabel, o) pcall(applyBox, o) end
                end)
            end)

            -- ===== kartu pilih bahasa =====
            local langCard = makeCard("Home", "Bahasa", 1)
            local langRow = create("Frame", {
                Size = UDim2.new(1, 0, 0, 108),
                BackgroundTransparency = 1,
            }, langCard)

            local FLAG_RED, FLAG_NAVY = Color3.fromRGB(206, 17, 38), Color3.fromRGB(1, 33, 105)
            local function flagBar(parent, color, size, rot)
                return create("Frame", {
                    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
                    Size = size, Rotation = rot or 0,
                    BackgroundColor3 = color, BorderSizePixel = 0,
                }, parent)
            end
            local function drawIndonesia(f)
                create("Frame", {
                    Size = UDim2.fromScale(1, 0.5), BackgroundColor3 = FLAG_RED, BorderSizePixel = 0,
                }, f)
                create("Frame", {
                    Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromScale(1, 0.5),
                    BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
                }, f)
            end
            local function drawEnglish(f)
                f.BackgroundColor3 = FLAG_NAVY
                local white = Color3.new(1, 1, 1)
                flagBar(f, white, UDim2.fromScale(1.4, 0.2), 33)
                flagBar(f, white, UDim2.fromScale(1.4, 0.2), -33)
                flagBar(f, FLAG_RED, UDim2.fromScale(1.4, 0.07), 33)
                flagBar(f, FLAG_RED, UDim2.fromScale(1.4, 0.07), -33)
                flagBar(f, white, UDim2.fromScale(0.16, 1))
                flagBar(f, white, UDim2.fromScale(1, 0.3))
                flagBar(f, FLAG_RED, UDim2.fromScale(0.09, 1))
                flagBar(f, FLAG_RED, UDim2.fromScale(1, 0.17))
            end
            local tiles = {}
            local function refreshTiles()
                for code, t in pairs(tiles) do
                    local sel = (code == langCode)
                    tween(t.stroke, 0.15, {
                        Color = sel and accent or C.muted,
                        Thickness = sel and 2 or 1,
                        Transparency = sel and 0 or 0.6,
                    })
                    t.name.TextColor3 = sel and C.text or C.muted
                    t.dot.Visible = sel
                    t.dot.BackgroundColor3 = accent
                end
            end

            local function setLang(code, silent)
                if code ~= "id" and code ~= "en" then return end
                langCode = code
                refreshTiles()
                task.spawn(applyAll)
                pcall(function()
                    if type(writefile) == "function" then writefile(LANG_FILE, code) end
                end)
                if not silent then
                    toast(code == "en" and "Language: English" or "Bahasa: Indonesia")
                end
            end

            local function makeLangTile(code, nameText, index, drawFlag)
                local btn = create("TextButton", {
                    Position = UDim2.new(index / 2, index * 3, 0, 2),
                    Size = UDim2.new(1 / 2, -6, 1, -4),
                    BackgroundColor3 = C.bg, BackgroundTransparency = 0.35,
                    BorderSizePixel = 0, AutoButtonColor = false, Text = "",
                }, langRow)
                round(btn, 12)
                local stroke = outline(btn, 1, 0.6)
                local flag = create("Frame", {
                    Position = UDim2.fromOffset(6, 8), Size = UDim2.new(1, -12, 0, 60),
                    BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
                    ClipsDescendants = true,
                }, btn)
                round(flag, 8)
                drawFlag(flag)
                local nameLbl = label(btn, {
                    Position = UDim2.fromOffset(4, 74), Size = UDim2.new(1, -8, 0, 22),
                    Text = nameText, TextColor3 = C.muted, TextSize = 12,
                    Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center,
                })
                local dot = create("Frame", {
                    AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 14),
                    Size = UDim2.fromOffset(10, 10), BackgroundColor3 = accent,
                    BorderSizePixel = 0, Visible = false, ZIndex = 5,
                }, btn)
                round(dot, 10)
                outline(dot, 1.5, 0, Color3.new(1, 1, 1))
                tiles[code] = {stroke = stroke, name = nameLbl, dot = dot}
                btn.MouseButton1Click:Connect(function()
                    if langCode ~= code then setLang(code, false) end
                end)
            end
            makeLangTile("id", "Indonesia", 0, drawIndonesia)
            makeLangTile("en", "English", 1, drawEnglish)
            refreshTiles()
            onAccent(refreshTiles)
            task.delay(1, function() task.spawn(applyAll) end)
        end

        -- ===== Game didukung (thumbnail map asli) =====
        local about = makeCard("Home", "Game Didukung", 1)
        local thumb = create("Frame", {
            Size = UDim2.new(1, 0, 0, 140),
            BackgroundColor3 = C.bg,
            BackgroundTransparency = 0,
            BorderSizePixel = 0,
            ClipsDescendants = true,
        }, about)
        round(thumb, 10)
        outline(thumb, 1, 0.6)
        local mapImg = create("ImageLabel", {
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            -- sementara: ikon game; diganti thumbnail map asli begitu selesai diunduh
            Image = "rbxthumb://type=GameIcon&id=" .. tostring(game.PlaceId) .. "&w=256&h=256",
            ScaleType = Enum.ScaleType.Crop,
        }, thumb)
        round(mapImg, 10)
        addShade(thumb, 0.55, 0.02)
        local mapTitle = label(thumb, {
            Position = UDim2.new(0, 14, 1, -50), Size = UDim2.new(1, -28, 0, 24),
            Text = HOME_GAME, TextColor3 = C.text, TextSize = 17, Font = Enum.Font.GothamBold,
        })
        local mapSub = label(thumb, {
            Position = UDim2.new(0, 14, 1, -26), Size = UDim2.new(1, -28, 0, 16),
            Text = "Memuat...", TextColor3 = C.sub, TextSize = 11,
        })
        local badge = create("Frame", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -10, 0, 10),
            Size = UDim2.fromOffset(104, 22),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = 0.35,
            BorderSizePixel = 0,
        }, thumb)
        round(badge, 11)
        local badgeText = label(badge, {
            Size = UDim2.fromScale(1, 1), Text = "● Memuat", TextColor3 = C.muted, TextSize = 11,
            Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Center,
        })
        makeInfoRow(about, "Game didukung", HOME_GAME)
        local rowGame = makeInfoRow(about, "Game saat ini", gameName)
        makeInfoRow(about, "Pembuat", HOME_CREATOR)
        makeInfoRow(about, "Versi", HUB_VERSION)

        task.spawn(function()
            local ok, info = pcall(function()
                return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
            end)
            if ok and info and info.Name then gameName = tostring(info.Name) end
            rowGame.SetValue(gameName)
            local low = string.lower(gameName)
            local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
            -- nama game bisa diterjemahkan Roblox, jadi cek juga isi game-nya
            local supported = string.find(low, string.lower(HOME_GAME), 1, true) ~= nil
                or string.find(low, "distrik kekerasan", 1, true) ~= nil
                or (remotes ~= nil and remotes:FindFirstChild("KillerPerks") ~= nil)
            badgeText.Text = supported and "● Didukung" or "● Tidak dikenal"
            badgeText.TextColor3 = supported and GOOD or WARN
            mapTitle.Text = supported and HOME_GAME or gameName
            mapSub.Text = supported and "Game saat ini" or "Game ini belum didukung"
        end)

        -- Thumbnail map asli: ambil dari API thumbnail Roblox, simpan ke file lokal, lalu dipakai lewat getcustomasset.
        -- Kalau executor tidak mendukung / gagal, tetap pakai ikon game di atas.
        task.spawn(function()
            pcall(function()
                if type(writefile) ~= "function" or type(getcustomasset) ~= "function" then return end
                local uid = game.GameId
                if not uid or uid == 0 then return end
                if type(isfolder) == "function" and type(makefolder) == "function" and not isfolder(CONFIG_FOLDER) then
                    makefolder(CONFIG_FOLDER)
                end
                local path = CONFIG_FOLDER .. "/home_map_" .. tostring(uid) .. ".png"
                if not (type(isfile) == "function" and isfile(path)) then
                    local body = game:HttpGet("https://thumbnails.roblox.com/v1/games/multiget/thumbnails?universeIds="
                        .. tostring(uid) .. "&countPerUniverse=1&defaults=true&size=768x432&format=Png&isCircular=false")
                    local data = game:GetService("HttpService"):JSONDecode(body)
                    local th = data and data.data and data.data[1] and data.data[1].thumbnails and data.data[1].thumbnails[1]
                    if not (th and th.imageUrl and th.state == "Completed") then return end
                    writefile(path, game:HttpGet(th.imageUrl))
                end
                local asset = getcustomasset(path)
                if asset and mapImg.Parent then mapImg.Image = asset end
            end)
        end)

        -- ===== Sesi (kartu statistik) =====
        local sesi = makeCard("Home", "Sesi", 2)
        local grid = create("Frame", {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1,
        }, sesi)
        create("UIGridLayout", {
            CellSize = UDim2.new(0.5, -4, 0, 56),
            CellPadding = UDim2.fromOffset(8, 8),
            SortOrder = Enum.SortOrder.LayoutOrder,
        }, grid)
        local function statTile(title, order)
            local t = create("Frame", {
                BackgroundColor3 = C.bg, BackgroundTransparency = 0.35,
                BorderSizePixel = 0, LayoutOrder = order,
            }, grid)
            round(t, 10)
            outline(t, 1, 0.6)
            local v = label(t, {
                Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 26),
                Text = "--", TextColor3 = C.text, TextSize = 20, Font = Enum.Font.GothamBold,
            })
            label(t, {
                Position = UDim2.fromOffset(10, 33), Size = UDim2.new(1, -20, 0, 16),
                Text = title, TextColor3 = C.muted, TextSize = 11,
            })
            return v
        end
        local tFps, tPing = statTile("FPS", 1), statTile("Ping", 2)
        local tPlayers, tTime = statTile("Pemain", 3), statTile("Waktu main", 4)
        local rowRole = makeInfoRow(sesi, "Role", "-")
        task.spawn(function()
            while gui.Parent do
                tFps.Text = tostring(currentFps)
                tFps.TextColor3 = currentFps >= 50 and GOOD or (currentFps >= 30 and WARN or BAD)
                tPing.Text = currentPing .. " ms"
                tPing.TextColor3 = currentPing <= 80 and GOOD or (currentPing <= 150 and WARN or BAD)
                tPlayers.Text = #Players:GetPlayers() .. " / " .. Players.MaxPlayers
                rowRole.SetValue(player.Team and player.Team.Name or "-")
                local sec = math.floor(os.clock() - startTime)
                if sec >= 3600 then
                    tTime.Text = string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60)
                else
                    tTime.Text = string.format("%02d:%02d", math.floor(sec / 60), sec % 60)
                end
                task.wait(1)
            end
        end)

        -- ===== Pemain di Map =====
        do
            local card = makeCard("Home", "Pemain di Map", 2)
            local rows = {}
            local function itemImage(name)
                local items = game:GetService("ReplicatedStorage"):FindFirstChild("Items")
                local item = items and (items:FindFirstChild(name) or items:FindFirstChild(name, true))
                if not item then return "" end
                local raw
                pcall(function()
                    if item:IsA("Decal") or item:IsA("Texture") then
                        raw = item.Texture
                    else
                        local t = item:FindFirstChildWhichIsA("Decal", true) or item:FindFirstChildWhichIsA("Texture", true)
                        raw = t and t.Texture
                    end
                end)
                local id = raw and tostring(raw):match("(%d+)")
                return id and ("rbxthumb://type=Asset&id=" .. id .. "&w=150&h=150") or (raw or "")
            end
            local function newRow()
                local f = create("Frame", {
                    Size = UDim2.new(1, 0, 0, 82), BackgroundColor3 = C.bg,
                    BackgroundTransparency = 0.35, BorderSizePixel = 0,
                }, card)
                round(f, 10)
                local stroke = outline(f, 1.5, 0.45)
                local img = create("ImageLabel", {
                    AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0, 38, 0.5, 0),
                    Size = UDim2.fromOffset(52, 52), ScaleType = Enum.ScaleType.Fit,
                    BackgroundColor3 = C.bg, BackgroundTransparency = 0.4, BorderSizePixel = 0,
                }, f)
                round(img, 10)
                local function line(y, size, color, font)
                    return label(f, {
                        Position = UDim2.fromOffset(76, y), Size = UDim2.new(1, -82, 0, 16),
                        Text = "", TextSize = size, TextColor3 = color, Font = font,
                    })
                end
                local icon = create("ImageLabel", {
                    AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8),
                    Size = UDim2.fromOffset(34, 34), BackgroundTransparency = 1,
                }, f)
                return {
                    frame = f, img = img, icon = icon, stroke = stroke,
                    name = label(f, {
                        Position = UDim2.fromOffset(76, 6), Size = UDim2.new(1, -124, 0, 16),
                        Text = "", TextSize = 13, TextColor3 = C.text, Font = Enum.Font.GothamBold,
                    }),
                    info = line(24, 11, C.sub),
                    item = line(42, 11, C.muted),
                    perk = line(60, 11, C.muted),
                    stats = line(78, 11, C.text),
                }
            end
            local function update(plr, r)
                local hidden = UI.homeHidden
                local team = plr.Team and plr.Team.Name or "-"
                r.img.Image = hidden and "" or ("rbxthumb://type=AvatarHeadShot&id=" .. plr.UserId .. "&w=150&h=150")
                r.name.Text = hidden and "Pemain" or (plr.DisplayName .. "  @" .. plr.Name)
                r.info.Text = "Lv " .. tostring(plr:GetAttribute("Level") or "?") .. "  •  " .. team

                local use = plr:GetAttribute("EquippedItem")
                local t = string.lower(team)
                local color = C.muted
                if string.find(t, "killer", 1, true) then
                    color = Color3.fromRGB(240, 100, 100)
                elseif string.find(t, "surviv", 1, true) then
                    color = Color3.fromRGB(100, 200, 255)
                end
                r.stroke.Color = color
                r.info.TextColor3 = color
                local low0 = string.lower(tostring(use or ""))
                local empty = low0 == "" or low0 == "none" or low0 == "nil"
                r.item.TextColor3 = (empty and not string.find(t, "killer", 1, true)) and Color3.fromRGB(240, 200, 90) or C.text
                r.icon.Image = ""
                if string.find(string.lower(team), "killer", 1, true) then
                    local sel = plr:FindFirstChild("SelectedKiller")
                    use = plr:GetAttribute("SelectedKiller") or (sel and sel:IsA("ValueBase") and sel.Value)
                    r.item.Text = "Killer: " .. tostring(use or "?")
                else
                    local low = string.lower(tostring(use or ""))
                    local has = low ~= "" and low ~= "none" and low ~= "nil"
                    r.item.Text = has and ("Item: " .. tostring(use)) or "Tidak pakai item"
                    if has then r.icon.Image = itemImage(tostring(use)) end
                end

                local isKiller = string.find(t, "killer", 1, true) ~= nil
                r.perk.Visible = isKiller
                r.frame.Size = UDim2.new(1, 0, 0, isKiller and 100 or 82)
                -- KillerChance / Screws / Gears di baris paling bawah
                local ls = plr:FindFirstChild("leaderstats")
                local function stat(key)
                    local v = plr:GetAttribute(key)
                    local original = plr == player and TianHubState.FakeProfileOn and TianHubState.ProfileOriginal
                    if original and (key == "Screws" or key == "Gears") then v = original[key] end
                    if v == nil and ls then
                        local item = ls:FindFirstChild(key)
                        if item and item:IsA("ValueBase") then v = item.Value end
                    end
                    if type(v) == "number" then v = math.floor(v * 10 + 0.5) / 10 end
                    return v == nil and "-" or tostring(v)
                end
                r.stats.Position = UDim2.fromOffset(76, isKiller and 78 or 60)
                r.stats.Text = "KC " .. stat("KillerChance") .. "  •  Screws " .. stat("Screws") .. "  •  Gears " .. stat("Gears")
                r.img.Size = isKiller and UDim2.fromOffset(60, 60) or UDim2.fromOffset(52, 52)
                if isKiller then
                    local names = {}
                    local reader = TianHubState and TianHubState.ReadKillerPerks
                    if reader then
                        local ok, perks = pcall(reader, plr)
                        if ok and type(perks) == "table" then
                            for _, p in ipairs(perks) do
                                names[#names + 1] = p.Name .. (p.Level and (" " .. p.Level) or "")
                            end
                        end
                    end
                    r.perk.Text = "Perk: " .. (#names > 0 and table.concat(names, ", ") or "tidak terbaca")
                end
            end
            local prev = UI.setStreamer
            UI.setStreamer = function(on)
                if prev then prev(on) end
                UI.homeHidden = on
            end
            task.spawn(function()
                while gui.Parent do
                    local alive = {}
                    for _, plr in ipairs(Players:GetPlayers()) do
                        alive[plr] = true
                        rows[plr] = rows[plr] or newRow()
                        pcall(update, plr, rows[plr])
                    end
                    for plr, r in pairs(rows) do
                        if not alive[plr] then
                            r.frame:Destroy()
                            rows[plr] = nil
                        end
                    end
                    task.wait(3)
                end
            end)
        end

        -- ===== Links =====
        local links = makeCard("Home", "Links", 2)
        local setclip = setclipboard or toclipboard or (syn and syn.write_clipboard)
        local function copyLink(name, value)
            if not hasText(value) then toast(name .. " belum diatur"); return end
            if type(setclip) == "function" and pcall(setclip, value) then
                toast(name .. " disalin")
            else
                toast("Executor tidak mendukung salin: " .. value)
            end
        end
        do
            -- Kartu link: ikon aplikasi asli + judul + link + tombol salin.
            local function makeLinkCard(title, subtitle, brand, appId, glyph, customIcon, onClick)
                local row = create("TextButton", {
                    Size = UDim2.new(1, 0, 0, 68),
                    BackgroundColor3 = C.bg,
                    BackgroundTransparency = 0.35,
                    Text = "",
                    AutoButtonColor = false,
                }, links)
                round(row, 12)
                local rowStroke = outline(row, 1.5, 0.45, C.muted)

                -- thumbnail: ikon penuh; warna brand + huruf dipakai selama belum termuat
                local badge = create("Frame", {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 10, 0.5, 0),
                    Size = UDim2.fromOffset(48, 48),
                    BackgroundColor3 = brand,
                    BorderSizePixel = 0,
                    ZIndex = 3,
                }, row)
                round(badge, 12)
                local badgeLetter = create("TextLabel", {
                    Size = UDim2.fromScale(1, 1),
                    BackgroundTransparency = 1,
                    Text = glyph,
                    TextColor3 = Color3.fromRGB(255, 255, 255),
                    TextSize = 22,
                    Font = Enum.Font.GothamBlack,
                    ZIndex = 4,
                }, badge)
                local badgeImg = create("ImageLabel", {
                    Size = UDim2.fromScale(1, 1),
                    BackgroundTransparency = 1,
                    ScaleType = Enum.ScaleType.Fit,
                    Visible = false,
                    ZIndex = 5,
                }, badge)
                round(badgeImg, 12)

                local function showIcon(image)
                    badgeImg.Image = image
                    badgeImg.Visible = true
                    badgeLetter.Visible = false
                    badge.BackgroundTransparency = 1
                end

                if hasText(customIcon) then
                    showIcon(customIcon)
                else
                    task.spawn(function()
                        -- ikon resmi dari App Store: unduh sekali, simpan lokal
                        local ok, asset = pcall(function()
                            local path = "TianHub_appicon_" .. appId .. ".jpg"
                            if not (isfile and isfile(path)) then
                                local body = game:HttpGet("https://itunes.apple.com/lookup?id=" .. appId)
                                local info = game:GetService("HttpService"):JSONDecode(body)
                                writefile(path, game:HttpGet(info.results[1].artworkUrl512))
                            end
                            return getcustomasset(path)
                        end)
                        if ok and asset and badgeImg.Parent then showIcon(asset) end
                    end)
                end

                create("TextLabel", {
                    Position = UDim2.fromOffset(70, 16),
                    Size = UDim2.new(1, -140, 0, 18),
                    BackgroundTransparency = 1,
                    Text = title,
                    TextColor3 = C.text,
                    TextSize = 13,
                    Font = Enum.Font.GothamBold,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    ZIndex = 3,
                }, row)
                create("TextLabel", {
                    Position = UDim2.fromOffset(70, 36),
                    Size = UDim2.new(1, -140, 0, 16),
                    BackgroundTransparency = 1,
                    Text = subtitle,
                    TextColor3 = C.sub,
                    TextSize = 11,
                    Font = Enum.Font.Gotham,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    ZIndex = 3,
                }, row)

                -- pill "Salin"
                local pill = create("TextLabel", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.new(1, -10, 0.5, 0),
                    Size = UDim2.fromOffset(54, 26),
                    BackgroundColor3 = C.muted,
                    BackgroundTransparency = 0.78,
                    Text = "Salin",
                    TextColor3 = Color3.fromRGB(255, 255, 255),
                    TextSize = 12,
                    Font = Enum.Font.GothamBold,
                    ZIndex = 3,
                }, row)
                round(pill, 13)
                outline(pill, 1, 0.35, C.muted)

                row.MouseEnter:Connect(function()
                    tween(row, 0.12, {BackgroundTransparency = 0.05})
                    tween(rowStroke, 0.12, {Color = C.text, Transparency = 0.1})
                    tween(pill, 0.12, {BackgroundTransparency = 0.45})
                end)
                row.MouseLeave:Connect(function()
                    tween(row, 0.12, {BackgroundTransparency = 0.35})
                    tween(rowStroke, 0.12, {Color = C.muted, Transparency = 0.45})
                    tween(pill, 0.12, {BackgroundTransparency = 0.78})
                end)
                row.Activated:Connect(function()
                    tween(pill, 0.08, {BackgroundTransparency = 0.2})
                    task.delay(0.15, function()
                        if pill.Parent then tween(pill, 0.2, {BackgroundTransparency = 0.78}) end
                    end)
                    if onClick then onClick() end
                end)
                return row
            end

            -- tampilkan link pendek; yang disalin tetap link lengkap
            local function shortLink(url)
                if not hasText(url) then return "Belum diatur" end
                return (url:gsub("^https?://", ""):gsub("%?.*$", ""))
            end

            makeLinkCard(
                "Discord", shortLink(HOME_DISCORD),
                Color3.fromRGB(88, 101, 242), "985746746", "D", HOME_DISCORD_ICON,
                function() copyLink("Discord", HOME_DISCORD) end
            )
            makeLinkCard(
                "Saluran WhatsApp", shortLink(HOME_WHATSAPP),
                Color3.fromRGB(37, 211, 102), "310633997", "W", HOME_WHATSAPP_ICON,
                function() copyLink("WhatsApp", HOME_WHATSAPP) end
            )
        end
        if hasText(HOME_LINK) then
            makeButton(links, "Salin Link", function() copyLink("Link", HOME_LINK) end)
        end

    end, function(e) logQuiet("[TianHub] home tab error: " .. tostring(e)) end)

    search:GetPropertyChangedSignal("Text"):Connect(function()
        local query = string.lower(search.Text)
        local counts = {}
        for pageName, p in pairs(pages) do
            local visibleCount = 0
            for _, d in ipairs(p.scroll:GetDescendants()) do
                if d:IsA("Frame") and d.Name:match("Card$") then
                    local match = (query == "")
                    if not match then
                        for _, t in ipairs(d:GetDescendants()) do
                            if (t:IsA("TextLabel") or t:IsA("TextButton") or t:IsA("TextBox"))
                                    and t.Text ~= ""
                                    and string.find(string.lower(t.Text), query, 1, true) then
                                match = true
                                break
                            end
                        end
                    end
                    d.Visible = match
                    if match then visibleCount += 1 end
                end
            end
            counts[pageName] = visibleCount
        end

        if query ~= "" and selectedTab and (counts[selectedTab] or 0) == 0 then
            for _, tab in ipairs(TABS) do
                if (counts[tab.Name] or 0) > 0 then
                    setPage(tab.Name)
                    break
                end
            end
        end
    end)

    minimize.Activated:Connect(function()
        hideUI()
    end)
    local confirmOverlay = nil

    local function askClose()
        if confirmOverlay and confirmOverlay.Parent then return end

        local overlay = create("TextButton", {
            Name = "CloseConfirm",
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            ZIndex = 50,
        }, main)
        round(overlay, 14)
        confirmOverlay = overlay
        tween(overlay, 0.15, {BackgroundTransparency = 0.4})

        local dialog = create("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(290, 138),
            BackgroundColor3 = C.panel,
            BorderSizePixel = 0,
            ZIndex = 51,
        }, overlay)
        round(dialog, 12)
        outline(dialog, 1, 0.2)
        local dialogScale = create("UIScale", {Scale = 0.92}, dialog)
        tween(dialogScale, 0.15, {Scale = 1})

        create("TextLabel", {
            Position = UDim2.fromOffset(18, 14),
            Size = UDim2.new(1, -36, 0, 22),
            BackgroundTransparency = 1,
            Text = "Close TianHub?",
            TextColor3 = C.text,
            TextSize = 15,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left,
            ZIndex = 52,
        }, dialog)
        create("TextLabel", {
            Position = UDim2.fromOffset(18, 40),
            Size = UDim2.new(1, -36, 0, 34),
            BackgroundTransparency = 1,
            Text = "The window will be hidden. Tap the floating button to open it again.",
            TextColor3 = C.muted,
            TextSize = 12,
            Font = Enum.Font.Gotham,
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            ZIndex = 52,
        }, dialog)

        local function dialogButton(text, anchorX, posX, bgColor, hoverColor, onClick)
            local b = create("TextButton", {
                AnchorPoint = Vector2.new(anchorX, 0),
                Position = UDim2.new(anchorX, posX, 0, 92),
                Size = UDim2.new(0.5, -23, 0, 32),
                BackgroundColor3 = bgColor,
                Text = text,
                TextColor3 = C.text,
                TextSize = 13,
                Font = Enum.Font.GothamMedium,
                AutoButtonColor = false,
                ZIndex = 52,
            }, dialog)
            round(b, 8)
            b.MouseEnter:Connect(function()
                if canHover() then tween(b, 0.1, {BackgroundColor3 = hoverColor}) end
            end)
            b.MouseLeave:Connect(function()
                tween(b, 0.1, {BackgroundColor3 = bgColor})
            end)
            b.Activated:Connect(onClick)
            return b
        end

        local function dismiss()
            if confirmOverlay == overlay then confirmOverlay = nil end
            if overlay.Parent then overlay:Destroy() end
        end

        dialogButton("Cancel", 0, 18, C.panel2, C.hover, dismiss)
        dialogButton("Yes, close", 1, -18, C.red, Color3.fromRGB(240, 96, 108), function()
            dismiss()
            hideUI()
        end)
    end

    close.Activated:Connect(askClose)

    local btnDragging, btnMoved = false, false
    local btnStart, btnStartPos
    openButton.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            btnDragging = true
            btnMoved = false
            btnStart = input.Position
            btnStartPos = openButton.AbsolutePosition - gui.AbsolutePosition
        end
    end)
    keep(UserInputService.InputChanged:Connect(function(input)
        if btnDragging and btnStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - btnStart
            if not btnMoved and delta.Magnitude > 8 then
                btnMoved = true
            end
            if btnMoved then
                local g = gui.AbsoluteSize
                local sz = openButton.AbsoluteSize
                local x = math.clamp(btnStartPos.X + delta.X, 0, math.max(g.X - sz.X, 0))
                local y = math.clamp(btnStartPos.Y + delta.Y, 0, math.max(g.Y - sz.Y, 0))
                openButton.Position = UDim2.fromOffset(x, y)
            end
        end
    end))
    keep(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            btnDragging = false
        end
    end))
    openButton.Activated:Connect(function()
        if btnMoved or dragging then return end
        if isOpen then
            hideUI()
        else
            openUI()
        end
    end)

    local grip = create("TextButton", {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -8, 1, -8),
        Size = UDim2.fromOffset(24, 24),
        BackgroundColor3 = C.panel2,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 5,
    }, main)
    round(grip, 7)
    outline(grip, 1, 0.5)
    local gripBars = {
        bar(grip, 13, 1.6, 12, 12, -45, C.muted),
        bar(grip, 6, 1.6, 16, 16, -45, C.muted),
    }
    for _, g in ipairs(gripBars) do g.ZIndex = 6 end
    grip.MouseEnter:Connect(function()
        if not canHover() then return end
        for _, g in ipairs(gripBars) do tween(g, 0.1, {BackgroundColor3 = C.text}) end
    end)
    grip.MouseLeave:Connect(function()
        for _, g in ipairs(gripBars) do tween(g, 0.1, {BackgroundColor3 = C.muted}) end
    end)

    local resizing = false
    local rStart, rW, rH, rPos
    local lastGripTap = 0

    grip.InputBegan:Connect(function(input)
        if guiLocked then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            if os.clock() - lastGripTap < 0.35 then
                lastGripTap = 0
                setSize(DESIGN_W, DESIGN_H)
                shell.Position = UDim2.fromScale(0.5, 0.5)
                return
            end
            lastGripTap = os.clock()
            resizing = true
            rStart = input.Position
            rW, rH = curW, curH
            rPos = shell.Position
            setScrollLock(true)
        end
    end)

    keep(UserInputService.InputChanged:Connect(function(input)
        if resizing and rStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local k = math.max(scale.Scale, 0.01)
            local delta = (input.Position - rStart) / k
            setSize(rW + delta.X, rH + delta.Y)

            shell.Position = UDim2.new(
                rPos.X.Scale, rPos.X.Offset + (curW - rW) / 2,
                rPos.Y.Scale, rPos.Y.Offset + (curH - rH) / 2
            )
        end
    end))
    keep(UserInputService.InputEnded:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            resizing = false
            rStart = nil
            setScrollLock(false)
        end
    end))

    local dragStart, startPos
    local function bindDrag(handle)
        handle.InputBegan:Connect(function(input)
            if guiLocked then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = shell.Position
            end
        end)
    end
    bindDrag(topbar)
    bindDrag(sidebar)

    keep(UserInputService.InputChanged:Connect(function(input)
        if dragging and dragStart and startPos and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = (input.Position - dragStart) / math.max(scale.Scale, 0.01)
            shell.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + delta.X,
                startPos.Y.Scale, startPos.Y.Offset + delta.Y
            )
            local gp, gs = gui.AbsolutePosition, gui.AbsoluteSize
            local sp, ss = shell.AbsolutePosition, shell.AbsoluteSize
            local kk = math.max(scale.Scale, 0.01)
            local minX, maxX = gp.X - ss.X + 120, gp.X + gs.X - 120

            local minY, maxY = gp.Y - 34 * kk, gp.Y + gs.Y - 60
            local cx = math.clamp(sp.X, minX, maxX) - sp.X
            local cy = math.clamp(sp.Y, minY, maxY) - sp.Y
            if cx ~= 0 or cy ~= 0 then
                local k = math.max(scale.Scale, 0.01)
                shell.Position = shell.Position + UDim2.fromOffset(cx / k, cy / k)
            end
        end
    end))
    keep(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
            dragStart = nil
            startPos = nil
        end
    end))

    UI.gui, UI.main, UI.shell, UI.C, UI.controls, UI.pages = gui, main, shell, C, controls, pages
    UI.makeCard, UI.makeToggle, UI.makeSlider, UI.makeDropdown = makeCard, makeToggle, makeSlider, makeDropdown
    UI.resolveIcon = resolveIcon
    UI.logoAsset = LOGO_ASSETS[1]
    UI.makeButton, UI.makeNote, UI.makeInfoRow = makeButton, makeNote, makeInfoRow
    UI.toast, UI.openUI, UI.hideUI, UI.startLogoResolver, UI.setPage = toast, openUI, hideUI, startLogoResolver, setPage
end

local ScreenGui = UI.gui
local C = UI.C
C.Bg, C.Panel, C.Card, C.CardHover, C.Line = C.bg, C.panel, C.panel2, C.hover, C.line
C.Text, C.TextDim, C.TextSub = C.text, C.muted, Color3.fromRGB(115, 115, 125)
C.Active, C.ActiveTxt, C.Overlay, C.IconOff = Color3.fromRGB(255, 255, 255), Color3.fromRGB(0, 0, 0), C.bg, C.off

local RADIUS = 2

local function corner(parent, r)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, r or RADIUS)
    c.Parent = parent
    return c
end

-- Feature status toasts are intentionally muted; this does not alter feature callbacks.
local function ShowToast(title, message)
    return
end

local BodyInfo = setmetatable({}, { __mode = "k" })
local CardList = {}
local function ctlKey(parent, name)
    local bi = BodyInfo[parent]
    local title = bi and bi.title
    local k = (bi and (bi.tab .. "/" .. title .. "/") or "") .. name
    while UI.controls[k] do k = k .. "'" end
    return k
end

local function P(tab, card, list)
    local t = {}
    for _, n in ipairs(list) do t[n] = { tab, card } end
    return t
end
local PLACE = {}
local function addPlace(t) for k, v in pairs(t) do PLACE[k] = v end end

-- MAIN: feature sections are grouped by their existing tab, without moving controls.
addPlace(P("Main", "MOVEMENT", { "MOONWALK" }))
addPlace(P("Main", "CAMERA SETTINGS", { "FIELD OF VIEW", "CAMERA STRETCH", "KAMERA DBD" }))
addPlace(P("Main", "WEATHER & SKY", { "WEATHER & SKY", "DBD SKY" }))
addPlace(P("Main", "STREAMER MODE", { "STREAMER MODE" }))
addPlace(P("Main", "FAKE AVATAR", { "FAKE AVATAR" }))
addPlace(P("Main", "LIGHTING", { "LIGHTING" }))

-- SURVIVOR: separate the generator, movement and aim panels as requested.
addPlace(P("Survivor", "AUTO PARRY", { "AUTO PARRY", "PARRY RANGE", "SHOW PARRY CIRCLE", "WALL CHECK", "PARRY SIGIL STYLE", "PARRY SUCCESS SOUND", "PARRY SOUND VOLUME", "TEST PARRY SOUND" }))
addPlace(P("Survivor", "SURVIVAL", { "GOD MODE", "ANTI FALL DAMAGE", "AUTO DODGE CROUCH" }))
addPlace(P("Survivor", "AUTO SKILL CHECK", { "AUTO SKILL CHECK", "SKILLCHECK SOUND", "HIT SOUND", "TEST SOUND" }))
addPlace(P("Survivor", "AUTO SKILL CHECK TRAP", { "AUTO SKILL CHECK TRAP" }))
addPlace(P("Survivor", "ANTI SLOW VAULT", { "VAULT", "ANTI SLOW VAULT" }))
addPlace(P("Survivor", "FAKE PERKS", { "FLOWSTATE", "PERK COOLDOWN" }))
addPlace(P("Survivor", "FLOWSTATE", { "FLOWSTATE" }))
addPlace(P("Survivor", "FLASHLIGHT", { "SILENT FLASHLIGHT" }))
addPlace(P("Survivor", "SILENT FLASHLIGHT", { "SILENT FLASHLIGHT" }))

-- Killer controls are split between combat utilities and attack controls.
addPlace(P("Killer", "KILLER COMBAT", {
    "KILLER COMBAT", "ANTI BLIND", "ANTI STUN", "AUTO HOOK",
    "UNLOCK SKILL WHILE CARRYING", "AUTO PICKUP"
}))
addPlace(P("Killer", "KILLER ATTACK", {
    "KILLER ATTACK", "BREAK SPEED", "INFINITE LUNGE"
}))
addPlace(P("Killer", "AIMLOCK ATTACK", { "AIMLOCK ATTACK" }))
addPlace(P("Killer", "KILLER ATTACK", { "FAST VAULT" }))
-- Silent Aim TOF remains in Survivor.
addPlace(P("Survivor", "INSTANT CHARGE 90/10", { "INSTANT CHARGE 90/10" }))
addPlace(P("Survivor", "SILENT AIM TOF", { "SILENT AIM TOF" }))


-- ESP.
addPlace(P("ESP", "PLAYER ESP", { "PLAYER ESP" }))
addPlace(P("ESP", "OBJECT ESP", { "GENERATOR ESP" }))
addPlace(P("ESP", "OBJECT ESP", { "OBJECT ESP" }))
addPlace(P("ESP", "INFORMATION", { "KILLER CD HUD", "NEXT MAP", "NEXT KILLER", "KILLER PERKS", "SPECTATOR COUNTER" }))
addPlace(P("ESP", "INFORMATION", { "STUN INDICATOR" }))

local MergedBodies = {}
local GroupCount = {}
local PendingLabel = setmetatable({}, { __mode = "k" })

local function flushLabel(parent, controlName)
    -- Hide generated sub-group labels in every card; keep all controls and sections intact.
    PendingLabel[parent] = nil
end

local function newCard(tab, title)
    CardList[tab] = CardList[tab] or {}
    local idx = #CardList[tab] + 1
    local column = (idx % 2 == 1) and 1 or 2
    local body = UI.makeCard(tab, title, column)
    if title == "FAKE PERKS" then body.Parent.Parent.LayoutOrder = -100 end
    BodyInfo[body] = { tab = tab, title = title }
    CardList[tab][idx] = { title = title, card = body.Parent.Parent, idx = idx }
    return body
end

local function CreateSection(tab, title, open)
    local p = PLACE[title]
    local tabName = p and p[1] or tab
    local cardName = p and p[2] or title
    if not UI.pages[tabName] then tabName = "Main" end
    local key = tabName .. "/" .. cardName
    local body = MergedBodies[key]
    if not body then
        body = newCard(tabName, cardName)
        MergedBodies[key] = body
    end
    GroupCount[key] = (GroupCount[key] or 0) + 1
    if GroupCount[key] > 1 or title ~= cardName then
        PendingLabel[body] = title
    end
    return body
end

local ToggleRegistry = {}

local function CreateToggle(parent, name, defaultState, callback)
    flushLabel(parent, name)
    local toggled = defaultState or false
    local ctl
    local function run(state)
        toggled = state
        if callback then
            local ok, err = pcall(callback, state)
            if not ok then logQuiet("TianHub: " .. name .. " - " .. tostring(err)) end
        end
    end
    ctl = UI.makeToggle(parent, name, toggled, function(state)
        run(state)
    end)
    local id = name:gsub("%s+", "_"):lower()
    local reg = {
        name = name,
        getState = function() return toggled end,
        setState = function(v, silent)
            v = v and true or false
            ctl.Set(v, false)
            run(v)
        end,
    }
    ToggleRegistry[id] = reg
    UI.controls[ctlKey(parent, name)] = {
        Get = function() return toggled end,
        Set = function(v, fire)
            if fire then reg.setState(v, true) else ctl.Set(v, false); toggled = v and true or false end
        end,
        Reset = function() reg.setState(defaultState or false, true) end,
    }
    return ctl.Row
end


-- VIP LOCK: baris toggle terkunci + badge VIP (fiturnya sudah dihapus dari script ini,
-- toggle tetap tampil di menu). Dipasang sebagai field UI supaya tidak menambah local.
UI.CreateVip = function(parent, name)
    flushLabel(parent, name)
    local TS = game:GetService("TweenService")
    local row = Instance.new("TextButton")
    row.Name = "VipLockedRow"
    row.Size = UDim2.new(1, 0, 0, 32)
    row.BackgroundColor3 = C.hover
    row.BackgroundTransparency = 1
    row.Text = ""
    row.AutoButtonColor = false
    row.Parent = parent
    local rc = Instance.new("UICorner")
    rc.CornerRadius = UDim.new(0, 6)
    rc.Parent = row

    local label = Instance.new("TextLabel")
    label.Position = UDim2.fromOffset(8, 0)
    label.Size = UDim2.new(1, -62, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = name
    label.TextColor3 = C.muted
    label.TextSize = 13
    label.Font = Enum.Font.GothamMedium
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.TextTruncate = Enum.TextTruncate.AtEnd
    label.Parent = row

    local pill = Instance.new("Frame")
    pill.Name = "VipBadge"
    pill.AnchorPoint = Vector2.new(1, 0.5)
    pill.Position = UDim2.new(1, -10, 0.5, 0)
    pill.Size = UDim2.fromOffset(40, 18)
    pill.BackgroundColor3 = C.bg
    pill.BorderSizePixel = 0
    pill.Parent = row
    local pc = Instance.new("UICorner")
    pc.CornerRadius = UDim.new(0, 5)
    pc.Parent = pill
    local ps = Instance.new("UIStroke")
    ps.Color = Color3.fromRGB(255, 255, 255)
    ps.Thickness = 1.2
    ps.Transparency = 0.15
    ps.Parent = pill

    local tag = Instance.new("TextLabel")
    tag.Size = UDim2.fromScale(1, 1)
    tag.BackgroundTransparency = 1
    tag.Text = "VIP"
    tag.TextColor3 = Color3.fromRGB(255, 255, 255)
    tag.TextSize = 11
    tag.Font = Enum.Font.GothamBlack
    tag.Parent = pill
    -- shimmer putih, sama seperti badge PREMIUM di topbar
    local base = Color3.fromRGB(150, 150, 158)
    local grad = Instance.new("UIGradient")
    grad.Rotation = 18
    grad.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0.00, base),
        ColorSequenceKeypoint.new(0.36, base),
        ColorSequenceKeypoint.new(0.50, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(0.64, base),
        ColorSequenceKeypoint.new(1.00, base),
    })
    grad.Offset = Vector2.new(-1.25, 0)
    grad.Parent = tag
    pcall(function()
        TS:Create(grad, TweenInfo.new(2.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false, 1.0),
            { Offset = Vector2.new(1.25, 0) }):Play()
    end)

    row.MouseEnter:Connect(function()
        TS:Create(row, TweenInfo.new(0.1), { BackgroundTransparency = 0.72 }):Play()
    end)
    row.MouseLeave:Connect(function()
        TS:Create(row, TweenInfo.new(0.1), { BackgroundTransparency = 1 }):Play()
    end)
    row.Activated:Connect(function()
        ShowToast("VIP", name .. " khusus pengguna VIP")
    end)
    return row
end

local function CreateSlider(parent, name, minVal, maxVal, defaultVal, suffix, callback, precision)
    flushLabel(parent, name)
    local value = defaultVal
    local ctl
    ctl = UI.makeSlider(parent, name, minVal, maxVal, defaultVal, function(v)
        value = v
        if callback then
            local ok, err = pcall(callback, v)
            if not ok then logQuiet("TianHub: " .. name .. " - " .. tostring(err)) end
        end
    end, suffix, precision)
    UI.controls[ctlKey(parent, name)] = {
        Get = function() return value end,
        Set = function(v, fire) ctl.Set(v, fire); if not fire then value = v end end,
        Reset = function() ctl.Set(defaultVal, true) end,
    }
    return ctl.Holder
end

local function CreateButton(parent, name, callback, silent)
    flushLabel(parent, name)
    local btn = UI.makeButton(parent, name, function()
        if callback then
            local ok, err = pcall(callback)
            if not ok then ShowToast(name, "Error: " .. tostring(err)); return end
        end
    end)
    return btn
end

local function CreateColorPicker(parent, name, defaultColor, callback)
    flushLabel(parent, name)
    local color = defaultColor
    local h, sat, val = color:ToHSV()
    local row = Instance.new("Frame")
    row.Name = "ColorRow"
    row.Size = UDim2.new(1, 0, 0, 28)
    row.BackgroundColor3 = C.panel2
    row.BorderSizePixel = 0
    row.Parent = parent
    corner(row, 8)
    local rs = Instance.new("UIStroke", row)
    rs.Color = C.line
    rs.Thickness = 1
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Position = UDim2.fromOffset(12, 0)
    lbl.Size = UDim2.new(1, -70, 1, 0)
    lbl.Font = Enum.Font.GothamMedium
    lbl.Text = name
    lbl.TextSize = 12
    lbl.TextColor3 = C.text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Parent = row
    local sw = Instance.new("TextButton")
    sw.AnchorPoint = Vector2.new(1, 0.5)
    sw.Position = UDim2.new(1, -10, 0.5, 0)
    sw.Size = UDim2.fromOffset(30, 16)
    sw.Text = ""
    sw.AutoButtonColor = false
    sw.BackgroundColor3 = color
    sw.BorderSizePixel = 0
    sw.Parent = row
    corner(sw, 6)
    local ss = Instance.new("UIStroke", sw)
    ss.Color = Color3.fromRGB(255, 255, 255)
    ss.Transparency = 0.55
    ss.Thickness = 1

    local popup
    local conns = {}
    local function apply(fire)
        color = Color3.fromHSV(h, sat, val)
        sw.BackgroundColor3 = color
        if fire and callback then pcall(callback, color) end
    end
    local function closePopup()
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        conns = {}
        if popup then pcall(function() popup:Destroy() end) popup = nil end
    end
    local function openPopup()
        if popup then closePopup(); return end
        local W, H = 150, 112
        popup = Instance.new("Frame")
        popup.Name = "TianColorPopup"
        popup.Size = UDim2.fromOffset(W, H)
        popup.BackgroundColor3 = C.panel
        popup.BorderSizePixel = 0
        popup.ZIndex = 300
        popup.Active = true
        popup.Parent = ScreenGui
        corner(popup, 10)
        local ps = Instance.new("UIStroke", popup)
        ps.Color = C.line
        ps.Thickness = 1
        local scr = ScreenGui.AbsoluteSize
        local ap = sw.AbsolutePosition
        popup.Position = UDim2.fromOffset(math.clamp(ap.X - W + 40, 6, math.max(scr.X - W - 6, 6)), math.clamp(ap.Y + 26, 6, math.max(scr.Y - H - 6, 6)))

        local sv = Instance.new("Frame")
        sv.Position = UDim2.fromOffset(8, 8)
        sv.Size = UDim2.fromOffset(112, 72)
        sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        sv.BorderSizePixel = 0
        sv.ZIndex = 301
        sv.Parent = popup
        corner(sv, 6)
        local white = Instance.new("Frame")
        white.Size = UDim2.fromScale(1, 1)
        white.BackgroundColor3 = Color3.new(1, 1, 1)
        white.BorderSizePixel = 0
        white.ZIndex = 302
        white.Parent = sv
        corner(white, 6)
        local wg = Instance.new("UIGradient", white)
        wg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
        local black = Instance.new("Frame")
        black.Size = UDim2.fromScale(1, 1)
        black.BackgroundColor3 = Color3.new(0, 0, 0)
        black.BorderSizePixel = 0
        black.ZIndex = 303
        black.Parent = sv
        corner(black, 6)
        local bg = Instance.new("UIGradient", black)
        bg.Rotation = 90
        bg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
        local svKnob = Instance.new("Frame")
        svKnob.AnchorPoint = Vector2.new(0.5, 0.5)
        svKnob.Size = UDim2.fromOffset(10, 10)
        svKnob.BackgroundTransparency = 1
        svKnob.ZIndex = 305
        svKnob.Parent = sv
        corner(svKnob, 5)
        local sk = Instance.new("UIStroke", svKnob)
        sk.Color = Color3.new(1, 1, 1)
        sk.Thickness = 2

        local hue = Instance.new("Frame")
        hue.Position = UDim2.fromOffset(128, 8)
        hue.Size = UDim2.fromOffset(14, 72)
        hue.BackgroundColor3 = Color3.new(1, 1, 1)
        hue.BorderSizePixel = 0
        hue.ZIndex = 301
        hue.Parent = popup
        corner(hue, 6)
        local hg = Instance.new("UIGradient", hue)
        hg.Rotation = 90
        local kp = {}
        for i = 0, 6 do kp[#kp + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1)) end
        hg.Color = ColorSequence.new(kp)
        local hKnob = Instance.new("Frame")
        hKnob.AnchorPoint = Vector2.new(0.5, 0.5)
        hKnob.Size = UDim2.new(1, 4, 0, 6)
        hKnob.BackgroundTransparency = 1
        hKnob.ZIndex = 305
        hKnob.Parent = hue
        corner(hKnob, 3)
        local hk = Instance.new("UIStroke", hKnob)
        hk.Color = Color3.new(1, 1, 1)
        hk.Thickness = 2

        local prev = Instance.new("Frame")
        prev.Position = UDim2.fromOffset(8, 88)
        prev.Size = UDim2.fromOffset(22, 16)
        prev.BorderSizePixel = 0
        prev.ZIndex = 301
        prev.Parent = popup
        corner(prev, 5)
        local hex = Instance.new("TextLabel")
        hex.BackgroundTransparency = 1
        hex.Position = UDim2.fromOffset(36, 88)
        hex.Size = UDim2.fromOffset(108, 16)
        hex.Font = Enum.Font.GothamMedium
        hex.TextSize = 10
        hex.TextColor3 = C.muted
        hex.TextXAlignment = Enum.TextXAlignment.Left
        hex.ZIndex = 301
        hex.Parent = popup

        local function refresh()
            sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
            svKnob.Position = UDim2.fromScale(sat, 1 - val)
            hKnob.Position = UDim2.fromScale(0.5, h)
            local c = Color3.fromHSV(h, sat, val)
            prev.BackgroundColor3 = c
            hex.Text = string.format("RGB  %d, %d, %d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
        end
        refresh()

        local drag, dragInput
        local function update(pos)
            if drag == "sv" then
                sat = math.clamp((pos.X - sv.AbsolutePosition.X) / sv.AbsoluteSize.X, 0, 1)
                val = 1 - math.clamp((pos.Y - sv.AbsolutePosition.Y) / sv.AbsoluteSize.Y, 0, 1)
            elseif drag == "hue" then
                h = math.clamp((pos.Y - hue.AbsolutePosition.Y) / hue.AbsoluteSize.Y, 0, 0.999)
            end
            refresh()
            apply(true)
        end
        local function begin(kind, input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
            drag, dragInput = kind, input
            update(input.Position)
        end
        conns[#conns + 1] = sv.InputBegan:Connect(function(i) begin("sv", i) end)
        conns[#conns + 1] = hue.InputBegan:Connect(function(i) begin("hue", i) end)
        conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
            if not drag then return end
            local isMouse = dragInput.UserInputType == Enum.UserInputType.MouseButton1
            if input == dragInput or (isMouse and input.UserInputType == Enum.UserInputType.MouseMovement) then
                update(input.Position)
            end
        end)
        conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
            if drag and (input == dragInput or (dragInput.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1)) then
                drag, dragInput = nil, nil
            end
        end)

        conns[#conns + 1] = UserInputService.InputBegan:Connect(function(input)
            if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
            local p = input.Position
            local function inside(g)
                local a, z = g.AbsolutePosition, g.AbsoluteSize
                return p.X >= a.X and p.X <= a.X + z.X and p.Y >= a.Y and p.Y <= a.Y + z.Y
            end
            if popup and not inside(popup) and not inside(sw) then closePopup() end
        end)
    end
    sw.Activated:Connect(openPopup)

    UI.controls[ctlKey(parent, name)] = {
        Get = function() return { math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5) } end,
        Set = function(v, fire)
            if type(v) ~= "table" or #v < 3 then return end
            h, sat, val = Color3.fromRGB(v[1], v[2], v[3]):ToHSV()
            apply(fire)
        end,
        Reset = function()
            h, sat, val = defaultColor:ToHSV()
            apply(true)
        end,
    }
    return row
end

local function CreateTextBox(parent, name, placeholder, callback)
    flushLabel(parent, name)
    local row = Instance.new("Frame")
    row.Name = "TextRow"
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = C.panel2
    row.BorderSizePixel = 0
    row.Parent = parent
    corner(row, 8)
    local rs = Instance.new("UIStroke", row)
    rs.Color = C.line
    rs.Thickness = 1
    local box = Instance.new("TextBox")
    box.BackgroundTransparency = 1
    box.Position = UDim2.fromOffset(12, 0)
    box.Size = UDim2.new(1, -24, 1, 0)
    box.Font = Enum.Font.GothamMedium
    box.PlaceholderText = placeholder or name
    box.PlaceholderColor3 = C.muted
    box.Text = ""
    box.TextSize = 12
    box.TextColor3 = C.text
    box.TextXAlignment = Enum.TextXAlignment.Left
    box.ClearTextOnFocus = false
    box.Parent = row
    box.FocusLost:Connect(function() if callback then pcall(callback, box.Text) end end)
    box:GetPropertyChangedSignal("Text"):Connect(function() if callback then pcall(callback, box.Text) end end)
    return box
end

UI.disableAll = function()
    for _, t in pairs(ToggleRegistry) do
        if t.getState() then t.setState(false, true) end
    end
    for _, conn in pairs(_G.TianConns) do pcall(function() conn:Disconnect() end) end
    _G.TianConns = {}
    ShowToast("Reset Complete", "All features disabled")
end

_G.TianConns = _G.TianConns or {}
local function disconnect(name)
    if _G.TianConns[name] then
        pcall(function() _G.TianConns[name]:Disconnect() end)
        _G.TianConns[name] = nil
    end
end
local function setConn(name, conn)
    disconnect(name)
    _G.TianConns[name] = conn
end

local InfoTab, SurvTab, KillerTab, VisualTab, ConfigTab = "Settings", "Survivor", "Killer", "Visuals", "Settings"
-- TianHub initializes directly; no legacy TianHub splash screen.
task.wait()

local function TianHub_Notify(title, content, duration)
    -- Feature activation notifications are disabled.
end

-- TianHub Fake Perks backend; controls remain inside the TianHub UI.
-- Integrated Fake Perks backend (no secondary UI window).
do
    local Players = game:GetService("Players")
    local localPlayer = Players.LocalPlayer
    _G.Tian = _G.Tian or {}
    _G.Tian.FakePerks = {
        FlowstateEnabled = false,
        PerkCooldown = 10,
        boostActive = false,
        fsOnCooldown = false,
        lastQRTime = 0,
        lastPLTime = 0,
        lastFSTime = 0,
        qrConnection = nil,
        plConnection = nil,
        fsConnection = nil,
        fsAnimConnection = nil,
        lastARTime = 0,
    }

    local FakePerks = _G.Tian.FakePerks

    local function isSurvivor()
        local team = localPlayer.Team
        return team ~= nil and team.Name == "Survivors"
    end

    local function attachFlowstate(character)
        if FakePerks.fsConnection then
            FakePerks.fsConnection:Disconnect()
            FakePerks.fsConnection = nil
        end
        if FakePerks.fsAnimConnection then
            FakePerks.fsAnimConnection:Disconnect()
            FakePerks.fsAnimConnection = nil
        end
        if not character then return end

        local humanoid = character:WaitForChild("Humanoid", 3)
        if not humanoid then return end
        local animator = humanoid:WaitForChild("Animator", 3)
        if not animator then return end

        FakePerks.fsAnimConnection = animator.AnimationPlayed:Connect(function(track)
            if not track.Animation or track.Animation.AnimationId ~= "rbxassetid://136962284480779" then return end
            local stoppedConnection
            stoppedConnection = track.Stopped:Connect(function()
                if stoppedConnection then stoppedConnection:Disconnect() end
                FakePerks.lastFSTime = tick()
                FakePerks.fsOnCooldown = true
                if character and character.Parent then
                    character:SetAttribute("Flowstate", false)
                end
                task.delay(FakePerks.PerkCooldown, function()
                    FakePerks.fsOnCooldown = false
                    if FakePerks.FlowstateEnabled and character and character.Parent then
                        character:SetAttribute("Flowstate", true)
                    end
                end)
            end)
        end)

        FakePerks.fsConnection = character:GetAttributeChangedSignal("Flowstate"):Connect(function()
            if not FakePerks.FlowstateEnabled or not isSurvivor() then return end
            local value = character:GetAttribute("Flowstate")
            if value == true then
                if FakePerks.fsOnCooldown or tick() - FakePerks.lastFSTime < FakePerks.PerkCooldown then
                    character:SetAttribute("Flowstate", false)
                end
            elseif value == false and not FakePerks.fsOnCooldown then
                if FakePerks.PerkCooldown <= tick() - FakePerks.lastFSTime then
                    character:SetAttribute("Flowstate", true)
                end
            end
        end)

        task.wait(0.5)
        if FakePerks.FlowstateEnabled and character and character.Parent then
            character:SetAttribute("Flowstate", true)
        end
    end

    local function toggleFlowstate(enabled)
        FakePerks.FlowstateEnabled = enabled
        if enabled then
            if localPlayer.Character then attachFlowstate(localPlayer.Character) end
        else
            if FakePerks.fsConnection then
                FakePerks.fsConnection:Disconnect()
                FakePerks.fsConnection = nil
            end
            if FakePerks.fsAnimConnection then
                FakePerks.fsAnimConnection:Disconnect()
                FakePerks.fsAnimConnection = nil
            end
            if localPlayer.Character then
                localPlayer.Character:SetAttribute("Flowstate", false)
            end
        end
        TianHub_Notify("Fake Flowstate", enabled and "AKTIF" or "NONAKTIF", 2)
    end

    -- Restore listeners after respawn while each related toggle remains enabled.
    localPlayer.CharacterAdded:Connect(function(character)
        task.wait(0.5)
        if FakePerks.FlowstateEnabled then attachFlowstate(character) end
    end)

    _G.TianHub_FakePerks = {
        SetFlowstate = toggleFlowstate,
        SetCooldown = function(value) FakePerks.PerkCooldown = math.max(0, tonumber(value) or 10) end,
    }
end

for k, v in pairs({
    AutoParry = false,
    ShowFloatingButton = false,
}) do TianHubState[k] = v end

local function TianHub_IsKiller(plr)
    return plr and plr.Team and plr.Team.Name == "Killer"
end

TianHubState.LastVault = 0
pcall(function()
    local function watch(char)
        if not char then return end
        char:GetAttributeChangedSignal("__VaultFireCount"):Connect(function() TianHubState.LastVault = os.clock() end)
    end
    watch(LocalPlayer.Character)
    LocalPlayer.CharacterAdded:Connect(watch)
    local r = ReplicatedStorage:FindFirstChild("Remotes")
    local w = r and r:FindFirstChild("Window")
    local vb = w and w:FindFirstChild("Vaultbindable")
    if vb and vb:IsA("BindableEvent") then vb.Event:Connect(function() TianHubState.LastVault = os.clock() end) end
end)

TianHubState.CreateDropdown = function(parent, name, options, default, callback, optionImageResolver)
    flushLabel(parent, name)
    local ctl = UI.makeDropdown(parent, name, options, default, function(v)
        if callback then pcall(callback, v) end
    end, optionImageResolver)
    UI.controls[ctlKey(parent, name)] = ctl
    return {
        Button = ctl.Holder,
        Set = function(v) ctl.Set(v, false) end,
        Get = ctl.Get,
    }
end

-- Pasang aset ikon ke ImageLabel (dipakai billboard). Gunakan fallback jika provider ikon belum termuat.
TianHubState.ApplyIconAssets = function(img, name, fallbackAsset)
    local info = UI.resolveIcon and UI.resolveIcon(name)
    if info then
        img.Image = info.Url
        img.ImageRectSize = info.ImageRectSize or Vector2.new(0, 0)
        img.ImageRectOffset = info.ImageRectOffset or Vector2.new(0, 0)
        return true
    end
    if fallbackAsset then
        img.Image = fallbackAsset
        img.ImageRectSize = Vector2.new(0, 0)
        img.ImageRectOffset = Vector2.new(0, 0)
        return true
    end
    return false
end

-- ===== Dock floating button bersama (gaya Tian QuickMenu, versi TianHub) =====
-- Semua tombol floating (Parry, Moonwalk, AimLock, Invisible) masuk 1 panel kecil di kanan atas:
-- tersusun ke bawah (maks 5 per kolom, lalu kolom baru ke kiri), 1 grip untuk geser/sembunyikan semua, 1 kunci posisi.
local FLOAT_W, FLOAT_H, FLOAT_GAP, FLOAT_ROWS = 116, 28, 5, 5
local function TianHub_GetFloatDock()
    local dock = TianHubState.FloatDock
    if dock and dock.Root and dock.Root.Parent then return dock end
    dock = { Collapsed = false, Locked = false, Order = 0 }

    local root = Instance.new("Frame")
    root.Name = "TianFloatDock"
    root.Parent = ScreenGui
    root.AnchorPoint = Vector2.new(1, 0)
    root.Position = UDim2.new(1, -10, 0.14, 0)
    root.Size = UDim2.fromOffset(22, 48)
    root.BackgroundTransparency = 1
    root.ZIndex = 150
    root.Visible = false

    local btns = Instance.new("Frame")
    btns.Name = "Buttons"
    btns.Parent = root
    btns.AnchorPoint = Vector2.new(1, 0)
    btns.Position = UDim2.new(1, -28, 0, 0)
    btns.Size = UDim2.fromOffset(FLOAT_W, FLOAT_H)
    btns.BackgroundTransparency = 1
    btns.ZIndex = 150
    local grid = Instance.new("UIGridLayout")
    grid.CellSize = UDim2.fromOffset(FLOAT_W, FLOAT_H)
    grid.CellPadding = UDim2.fromOffset(FLOAT_GAP, FLOAT_GAP)
    grid.FillDirection = Enum.FillDirection.Vertical
    grid.FillDirectionMaxCells = FLOAT_ROWS
    grid.HorizontalAlignment = Enum.HorizontalAlignment.Right
    grid.VerticalAlignment = Enum.VerticalAlignment.Top
    grid.StartCorner = Enum.StartCorner.TopRight
    grid.SortOrder = Enum.SortOrder.LayoutOrder
    grid.Parent = btns

    local function sideButton(y)
        local b = Instance.new("TextButton")
        b.Parent = root
        b.AnchorPoint = Vector2.new(1, 0)
        b.Position = UDim2.new(1, 0, 0, y)
        b.Size = UDim2.fromOffset(22, 22)
        b.BackgroundColor3 = Color3.fromRGB(8, 14, 26)
        b.BackgroundTransparency = 0.1
        b.BorderSizePixel = 0
        b.AutoButtonColor = false
        b.Text = ""
        b.ZIndex = 155
        corner(b, 8)
        local stroke = Instance.new("UIStroke", b)
        stroke.Color = Color3.fromRGB(125, 155, 200)
        stroke.Thickness = 1
        stroke.Transparency = 0.2
        return b, stroke
    end

    local grip = sideButton(0)
    for i = 0, 2 do -- 3 garis kecil sebagai ikon grip
        local bar = Instance.new("Frame")
        bar.Parent = grip
        bar.AnchorPoint = Vector2.new(0.5, 0.5)
        bar.Position = UDim2.new(0.5, 0, 0.5, (i - 1) * 4)
        bar.Size = UDim2.fromOffset(10, 2)
        bar.BackgroundColor3 = Color3.fromRGB(235, 240, 250)
        bar.BorderSizePixel = 0
        bar.ZIndex = 156
        corner(bar, 2)
    end
    local lock, lockStroke = sideButton(26)
    local lockIcon = Instance.new("ImageLabel")
    lockIcon.Parent = lock
    lockIcon.AnchorPoint = Vector2.new(0.5, 0.5)
    lockIcon.Position = UDim2.fromScale(0.5, 0.5)
    lockIcon.Size = UDim2.fromOffset(13, 13)
    lockIcon.BackgroundTransparency = 1
    lockIcon.ImageColor3 = Color3.fromRGB(165, 175, 195)
    lockIcon.ZIndex = 156
    local lockText = Instance.new("TextLabel")
    lockText.Parent = lock
    lockText.BackgroundTransparency = 1
    lockText.Size = UDim2.fromScale(1, 1)
    lockText.Font = Enum.Font.GothamBold
    lockText.TextSize = 10
    lockText.TextColor3 = Color3.fromRGB(165, 175, 195)
    lockText.ZIndex = 156
    lockText.Visible = false

    local function paintLock()
        local name = dock.Locked and "lock" or "lock-open"
        local ok = TianHubState.ApplyIconAssets and TianHubState.ApplyIconAssets(lockIcon, name, nil)
        lockIcon.Visible = ok and true or false
        lockText.Visible = not ok
        lockText.Text = dock.Locked and "LK" or "UL"
        local col = dock.Locked and Color3.fromRGB(235, 65, 65) or Color3.fromRGB(165, 175, 195)
        lockIcon.ImageColor3 = col
        lockText.TextColor3 = col
        lockStroke.Color = dock.Locked and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(125, 155, 200)
    end
    paintLock()
    lock.MouseButton1Click:Connect(function()
        dock.Locked = not dock.Locked
        paintLock()
    end)

    function dock.Relayout()
        local n = 0
        for _, c in ipairs(btns:GetChildren()) do
            if c:IsA("Frame") then n = n + 1 end
        end
        root.Visible = n > 0
        local cols = math.max(1, math.ceil(n / FLOAT_ROWS))
        local rows = math.max(1, math.min(n, FLOAT_ROWS))
        local w = cols * FLOAT_W + (cols - 1) * FLOAT_GAP
        local h = rows * FLOAT_H + (rows - 1) * FLOAT_GAP
        btns.Size = UDim2.fromOffset(w, h)
        btns.Visible = not dock.Collapsed
        root.Size = UDim2.fromOffset(dock.Collapsed and 22 or (w + 28), math.max(h, 48))
    end

    -- grip: geser = pindah panel (kalau tidak terkunci), tap = sembunyikan / tampilkan semua tombol
    local active, moved, startPos, startMouse
    grip.InputBegan:Connect(function(input)
        if active then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            active, moved = input, false
            startPos, startMouse = root.Position, input.Position
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if not active then return end
        local mine = (input == active) or (active.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
        if not mine then return end
        local d = input.Position - startMouse
        if d.Magnitude > 8 then moved = true end
        if moved and not dock.Locked then
            root.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            -- jaga panel tetap di dalam layar
            local gp, gs = ScreenGui.AbsolutePosition, ScreenGui.AbsoluteSize
            local ap, as = root.AbsolutePosition, root.AbsoluteSize
            local cx = math.clamp(ap.X - gp.X, 0, math.max(0, gs.X - as.X))
            local cy = math.clamp(ap.Y - gp.Y, 0, math.max(0, gs.Y - as.Y))
            local px, py = root.Position.X, root.Position.Y
            root.Position = UDim2.new(px.Scale, px.Offset + (cx - (ap.X - gp.X)), py.Scale, py.Offset + (cy - (ap.Y - gp.Y)))
        end
    end)
    UserInputService.InputEnded:Connect(function(input)
        if not active then return end
        if input == active or (active.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseButton1) then
            local wasTap = not moved
            active = nil
            if wasTap then
                dock.Collapsed = not dock.Collapsed
                dock.Relayout()
            end
        end
    end)

    dock.Root, dock.Buttons = root, btns
    TianHubState.FloatDock = dock
    return dock
end

TianHubState.MakeFloat = function(name, label, pos, onTap, round, customSize, hubStyle)
    local dock = hubStyle and TianHub_GetFloatDock() or nil
    local old = (dock and dock.Buttons or ScreenGui):FindFirstChild(name)
    if old then pcall(function() old:Destroy() end) end
    local f = Instance.new("Frame")
    f.Name = name
    f.Parent = dock and dock.Buttons or ScreenGui
    if dock then dock.Order = dock.Order + 1; f.LayoutOrder = dock.Order end
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.Position = pos
    f.Size = dock and UDim2.fromOffset(FLOAT_W, FLOAT_H) or customSize or (hubStyle and UDim2.fromOffset(140, 34) or (round and UDim2.fromOffset(46, 46) or UDim2.fromOffset(104, 32)))
    f.BackgroundColor3 = hubStyle and Color3.fromRGB(8, 14, 26) or (round and Color3.fromRGB(24, 24, 27) or Color3.fromRGB(20, 20, 23))
    f.BackgroundTransparency = hubStyle and 0 or (round and 0.06 or 0.04)
    f.BorderSizePixel = 0
    f.ZIndex = 150
    f.Active = true
    if hubStyle then f.ClipsDescendants = true end
    corner(f, hubStyle and 999 or (round and 32 or 8))
    local st = Instance.new("UIStroke", f)
    st.Color = hubStyle and Color3.fromRGB(255, 255, 255) or (round and Color3.fromRGB(225, 225, 235) or Color3.fromRGB(105, 105, 115))
    st.Thickness = hubStyle and 1.3 or (round and 1.3 or 1.0)
    st.Transparency = hubStyle and 0 or (round and 0.18 or 0.12)

    -- HUB STYLE (gaya floating Moonwalk TianHub): pill + artwork TianHub ASLI (bukan custom background),
    -- tint tipis agar teks terbaca, outline gradient berputar.
    local hubBg, hubTint, hubGrad
    local HUB_ON  = ColorSequence.new({
        ColorSequenceKeypoint.new(0.0, Color3.fromRGB(205, 210, 220)),
        ColorSequenceKeypoint.new(0.45, Color3.fromRGB(240, 243, 250)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
        ColorSequenceKeypoint.new(0.55, Color3.fromRGB(240, 243, 250)),
        ColorSequenceKeypoint.new(1.0, Color3.fromRGB(205, 210, 220)),
    })
    local HUB_OFF = ColorSequence.new({
        ColorSequenceKeypoint.new(0.0, Color3.fromRGB(80, 84, 94)),
        ColorSequenceKeypoint.new(0.45, Color3.fromRGB(150, 154, 164)),
        ColorSequenceKeypoint.new(0.5, Color3.fromRGB(225, 228, 235)),
        ColorSequenceKeypoint.new(0.55, Color3.fromRGB(150, 154, 164)),
        ColorSequenceKeypoint.new(1.0, Color3.fromRGB(80, 84, 94)),
    })
    if hubStyle then
        local sync = rawget(_G, "TianHubBackgroundSync")
        hubBg = Instance.new("ImageLabel")
        hubBg.Name = "TianHubArtwork"
        hubBg.Parent = f
        hubBg.Size = UDim2.fromScale(1, 1)
        hubBg.BackgroundTransparency = 1
        hubBg.ScaleType = Enum.ScaleType.Crop
        hubBg.ZIndex = 151
        hubBg.Image = (sync and sync.BannerOriginal) or "rbxassetid://87780910057088"
        corner(hubBg, 999)
        -- Texture asli hasil resolve Decal bisa belum siap saat tombol dibuat -> tunggu lalu pasang.
        if not (sync and sync.BannerOriginal) then
            task.spawn(function()
                for _ = 1, 40 do
                    local sy = rawget(_G, "TianHubBackgroundSync")
                    if sy and sy.BannerOriginal then
                        if hubBg.Parent then hubBg.Image = sy.BannerOriginal end
                        return
                    end
                    task.wait(0.25)
                end
            end)
        end
        hubTint = Instance.new("Frame")
        hubTint.Name = "ReadabilityTint"
        hubTint.Parent = f
        hubTint.Size = UDim2.fromScale(1, 1)
        hubTint.BackgroundColor3 = Color3.fromRGB(8, 14, 26)
        hubTint.BackgroundTransparency = 0.45
        hubTint.BorderSizePixel = 0
        hubTint.ZIndex = 152
        corner(hubTint, 999)
        hubGrad = Instance.new("UIGradient")
        hubGrad.Color = HUB_OFF
        hubGrad.Parent = st
    end

    local text = Instance.new("TextLabel")
    text.Parent = f
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamBold
    text.TextColor3 = Color3.fromRGB(255, 255, 255)
    text.TextScaled = true
    text.TextWrapped = false
    text.ZIndex = hubStyle and 153 or 151
    local tc = Instance.new("UITextSizeConstraint", text)
    tc.MaxTextSize = hubStyle and (dock and 11 or 12) or (round and 15 or 13)
    tc.MinTextSize = 8
    if hubStyle then
        text.Position = UDim2.fromOffset(6, 0)
        text.Size = UDim2.new(1, -12, 1, 0)
        text.TextXAlignment = Enum.TextXAlignment.Center
        text.TextYAlignment = Enum.TextYAlignment.Center
        local ts = Instance.new("UIStroke", text)
        ts.Thickness = 1
        ts.Color = Color3.fromRGB(6, 10, 18)
    elseif round then
        text.Position = UDim2.fromOffset(4, 4)
        text.Size = UDim2.new(1, -8, 1, -8)
    else
        text.TextXAlignment = Enum.TextXAlignment.Left
        text.TextYAlignment = Enum.TextYAlignment.Center
    end

    local badge
    if not round and not hubStyle then
        badge = Instance.new("TextLabel")
        badge.Parent = f
        badge.BackgroundTransparency = 1
        badge.Font = Enum.Font.GothamBold
        badge.TextSize = 11
        badge.ZIndex = 151
        badge.AnchorPoint = Vector2.new(1, 0.5)
        badge.Position = UDim2.new(1, -9, 0.5, 0)
        badge.Size = UDim2.fromOffset(40, 20)
        badge.TextXAlignment = Enum.TextXAlignment.Right
    end

    local function titleCase(t)
        return (t:lower():gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end))
    end
    local function apply(t)
        local base, stt = t:match("^(.-)%s+(ON)$")
        if not base then base, stt = t:match("^(.-)%s+(OFF)$") end
        if hubStyle then
            -- Status ditampilkan dengan spasi sebelum tanda kurung siku: MOONWALK [OFF].
            text.Text = string.upper(base or t) .. (stt and (" [" .. stt .. "]") or "")
            text.TextColor3 = Color3.fromRGB(255, 255, 255)
            if stt then
                local on = stt == "ON"
                hubBg.ImageTransparency = on and 0.02 or 0.14
                hubTint.BackgroundColor3 = on and Color3.fromRGB(14, 62, 140) or Color3.fromRGB(8, 14, 26)
                hubTint.BackgroundTransparency = on and 0.5 or 0.45
                hubGrad.Color = on and HUB_ON or HUB_OFF
            end
        elseif round then
            text.Text = string.upper(base or t)
            if stt then
                local on = stt == "ON"
                st.Transparency = on and 0 or 0.6
                st.Thickness = on and 2.2 or 1.5
                text.TextColor3 = on and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(165, 165, 165)
            end
        else
            text.Text = titleCase(base or t)
            if stt then
                badge.Visible = true
                badge.Text = "[" .. stt .. "]"
                badge.TextColor3 = (stt == "ON") and Color3.fromRGB(245, 245, 245) or Color3.fromRGB(105, 105, 112)
                text.Position = UDim2.fromOffset(11, 0)
                text.Size = UDim2.new(1, -56, 1, 0)
            else
                badge.Visible = false
                text.Position = UDim2.fromOffset(11, 0)
                text.Size = UDim2.new(1, -22, 1, 0)
            end
        end
    end
    apply(label)

    local conns, active, moved, startPos, startMouse = {}, nil, false, nil, nil
    if hubGrad then
        conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
            if hubGrad.Parent then hubGrad.Rotation = (hubGrad.Rotation + (dt or 0.016) * 70) % 360 end
        end)
    end
    local function isMouse(i) return i.UserInputType == Enum.UserInputType.MouseButton1 end
    if dock then
        -- di dalam dock: tombol hanya tap (posisi diatur dock), tidak digeser sendiri-sendiri
        local hit = Instance.new("TextButton")
        hit.Name = "Hit"
        hit.Parent = f
        hit.BackgroundTransparency = 1
        hit.Text = ""
        hit.Size = UDim2.fromScale(1, 1)
        hit.ZIndex = 160
        conns[#conns + 1] = hit.Activated:Connect(function()
            if onTap then pcall(onTap) end
        end)
    else
    conns[#conns + 1] = f.InputBegan:Connect(function(input)
        if active then return end
        if isMouse(input) or input.UserInputType == Enum.UserInputType.Touch then
            active, moved = input, false
            startPos, startMouse = f.Position, input.Position
        end
    end)
    conns[#conns + 1] = UserInputService.InputChanged:Connect(function(input)
        if not active then return end
        local mine = (input == active) or (isMouse(active) and input.UserInputType == Enum.UserInputType.MouseMovement)
        if not mine then return end
        local d = input.Position - startMouse
        if d.Magnitude > (f:GetAttribute("DragThreshold") or 8) then moved = true end
        if moved then
            f.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
    conns[#conns + 1] = UserInputService.InputEnded:Connect(function(input)
        if not active then return end
        if input == active or (isMouse(active) and isMouse(input)) then
            active = nil
            if not moved and onTap then pcall(onTap) end
        end
    end)
    end

    if dock then dock.Relayout() end
    return {
        Destroy = function()
            for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
            pcall(function() f:Destroy() end)
            if dock then pcall(dock.Relayout) end
        end,
        SetText = function(t) apply(t) end,
        Frame = f,
    }
end

-- ============================================================
--  AUTO PARRY
-- ============================================================
local ToggleRegistry = ToggleRegistry or {}
local TianHubState = getgenv().TianHubState or {}
getgenv().TianHubState = TianHubState
TianHubState.AutoParry = false

-- ============================================================
--  AUTO PARRY (engine TianHub)
--  Dipindah dari TianHub: cached getgc ParryController + AnimationPlayed
--  + Heartbeat tap-hit scanner + ring visual. Engine lama sudah dihapus total.
-- ============================================================
do
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local LP = Players.LocalPlayer

    local genv = getgenv()
    -- kalau script dijalankan ulang, matikan instance lama dulu
    if genv.TianHub_AutoParry and type(genv.TianHub_AutoParry.Destroy) == "function" then
        pcall(genv.TianHub_AutoParry.Destroy)
    end

    local RING_ON_COLOR = Color3.fromRGB(0, 255, 0)

    local API = { Enabled = false, Range = 10, ShowCircle = false, Alive = true, Mode = "Animation" }
    local conns = {}
    local function track(c) conns[#conns + 1] = c; return c end

    -- ID animasi serangan killer (sama persis dengan TianHub)
    local KILLER_ATTACK_ANIMS = {
        SLASHER = { ["129626174716003"] = true, ["113691709436161"] = true },
        ABYS = { ["125430111937587"] = true, ["101636125032002"] = true },
        MYERS = { ["117042998468241"] = true, ["133963973694098"] = true },
        VEIL = { ["84926129581106"] = true, ["81963230963908"] = true },
        JEFF = {
            ["93902163029544"] = true, ["75618342544502"] = true,
            ["104540716539347"] = true, ["79310600168078"] = true,
        },
        BUTCHER = { ["127417297154354"] = true, ["83333467665074"] = true },
        MASKED = {
            ["105374834496520"] = true, ["111920872708571"] = true,
            ["106871536134254"] = true, ["138720291317243"] = true,
            ["115244153053858"] = true, ["130593238885843"] = true,
        },
        CURE = { ["135002183282873"] = true, ["121216847022485"] = true },
        HIDDEN = {
            ["113255068724446"] = true, ["74968262036854"] = true,
            ["98163597193511"] = true,
        },
    }
    local ALL_ATTACK_ANIMS = {}
    for _, pool in pairs(KILLER_ATTACK_ANIMS) do
        for id in pairs(pool) do ALL_ATTACK_ANIMS[id] = true end
    end

    -- ===== ENGINE TIANHUB =====
    -- Controller parry dicari lewat getgc (tabel dengan cooldownToken + isParryOnCooldown + Parry()).
    local cachedParryControllers = {}
    local function refreshParryControllers()
        if not getgc then return end
        local found = {}
        for _, obj in pairs(getgc(true)) do
            if type(obj) == "table" and rawget(obj, "cooldownToken") ~= nil
                and rawget(obj, "isParryOnCooldown") ~= nil and type(obj.Parry) == "function"
                or type(obj) == "table" and rawget(obj, "parryResult") ~= nil
                and typeof(rawget(obj, "parryEvent")) == "Instance" and type(obj.Parry) == "function" then
                table.insert(found, obj)
            end
        end
        if #found > 0 then cachedParryControllers = found end
    end

    task.spawn(function()
        while API.Alive do
            if API.Enabled then pcall(refreshParryControllers) end
            task.wait(2)
        end
    end)

    -- No Animation (dari SixSense): kirim remote parry langsung tanpa Parry() / animasi.
    local function fireNoAnimation(ctrl)
        local event = rawget(ctrl, "parryEvent")
        if typeof(event) ~= "Instance" or rawget(ctrl, "character") ~= LP.Character then return false end
        if ctrl.isParryResolving then return true end
        ctrl.isParryResolving = true
        pcall(function() ctrl:_refreshVisual() end)
        local sent = pcall(function() event:FireServer(ctrl.character) end)
        if not sent then
            ctrl.isParryResolving = false
            pcall(function() ctrl:_refreshVisual() end)
        end
        return sent
    end

    local lastParryAttempt = 0
    local function ExecuteLegitParry(killerChar)
        if not API.Enabled or not LP.Character then return end
        local now = os.clock()
        if (now - lastParryAttempt) < 0.18 then return end
        lastParryAttempt = now

        local dagger = LP.Character:FindFirstChild("Parrying Dagger") or LP.Backpack:FindFirstChild("Parrying Dagger")
        if not dagger then return end

        if dagger.Parent == LP.Backpack then
            local hum = LP.Character:FindFirstChildOfClass("Humanoid")
            if hum then
                hum:EquipTool(dagger)
                RunService.Heartbeat:Wait()
            end
        end

        if #cachedParryControllers == 0 then pcall(refreshParryControllers) end

        for _, ctrl in ipairs(cachedParryControllers) do
            pcall(function()
                if not ctrl.isParryOnCooldown and (type(ctrl.CanUse) ~= "function" or ctrl:CanUse()) then
                    if API.Mode == "No Animation" and fireNoAnimation(ctrl) then
                        API.LastParryAt = os.clock()
                        return
                    end
                    ctrl:Parry()
                    API.LastParryAt = os.clock()
                end
            end)
        end
    end

    -- jarak ke killer (dipakai engine + visual ring/sigil)
    local function killerDistance(myRoot, killerChar)
        local kr = killerChar and killerChar:FindFirstChild("HumanoidRootPart")
        if not (myRoot and kr) then return math.huge end
        return (myRoot.Position - kr.Position).Magnitude
    end
    local function effectiveRange() return API.Range end

    local trackedAnimators = setmetatable({}, { __mode = "k" })

    local function evaluateKillerTrack(track_, char)
        if not API.Enabled or not LP.Character or not track_ or not track_.Animation then return end
        local numericId = string.match(tostring(track_.Animation.AnimationId or ""), "%d+")
        if not numericId or not ALL_ATTACK_ANIMS[numericId] then return end
        local myRoot = LP.Character:FindFirstChild("HumanoidRootPart")
        if killerDistance(myRoot, char) <= API.Range then
            ExecuteLegitParry(char)
        end
    end

    local function WatchCharacter(char, player)
        local hum = char:WaitForChild("Humanoid", 5)
        local anim = hum and hum:WaitForChild("Animator", 5)
        if not anim then return end
        trackedAnimators[player] = { animator = anim, char = char }
        track(anim.AnimationPlayed:Connect(function(t)
            if not player.Team or player.Team.Name ~= "Killer" then return end
            evaluateKillerTrack(t, char)
        end))
    end

    -- Heartbeat scanner untuk serangan yang lolos dari event AnimationPlayed
    track(RunService.Heartbeat:Connect(function()
        if not API.Enabled or not LP.Character then return end
        local myRoot = LP.Character:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end
        for player, info in pairs(trackedAnimators) do
            if player and player.Parent and player.Team and player.Team.Name == "Killer" then
                local char, anim = info.char, info.animator
                if char and char.Parent and anim and anim.Parent
                    and killerDistance(myRoot, char) <= API.Range then
                    for _, t in ipairs(anim:GetPlayingAnimationTracks()) do
                        if t.IsPlaying then
                            local numericId = string.match(tostring((t.Animation and t.Animation.AnimationId) or ""), "%d+")
                            if numericId and ALL_ATTACK_ANIMS[numericId] then
                                ExecuteLegitParry(char)
                                break
                            end
                        end
                    end
                end
            end
        end
    end))

    local function CheckPlayerParry(p)
        if p == LP then return end
        if p.Character then task.spawn(WatchCharacter, p.Character, p) end
        track(p.CharacterAdded:Connect(function(char) WatchCharacter(char, p) end))
    end
    for _, p in ipairs(Players:GetPlayers()) do CheckPlayerParry(p) end
    track(Players.PlayerAdded:Connect(CheckPlayerParry))

    -- ring visual (lingkaran jarak parry) - Classic Ring
    -- Animasi: saat ON ring melebar dari tengah (sambil muter + flash fill tipis),
    -- saat OFF ring mengecil lalu hilang. Bentuk bulat halus (96 segmen, saling menyambung tanpa celah).
    -- Hemat FPS: kalau lagi OFF & animasi selesai, tidak ada kerja sama sekali.
    local RING_SEGMENTS = 96         -- makin banyak makin bulat (96 = tidak terlihat bersudut)
    local RING_EXPAND_TIME = 1.1     -- detik: ring mekar halus dari tengah
    local RING_SETTLE_TIME = 1.2     -- detik: ring tebal -> tipis, isi merah fade out
    local RING_COLLAPSE_TIME = 0.8   -- detik: waktu ring menciut pas OFF
    local RING_THICK = 0.6           -- tebal ring di awal animasi
    local RING_THIN = 0.28           -- tebal ring akhir
    local RING_FILL_START = 0.5      -- transparansi isi di awal (makin kecil makin pekat)
    local RING_COLOR = Color3.fromRGB(255, 25, 35) -- merah terang
    local ringStep = (math.pi * 2) / RING_SEGMENTS
    local ringCos, ringSin = table.create(RING_SEGMENTS + 1), table.create(RING_SEGMENTS + 1)
    for i = 0, RING_SEGMENTS do
        ringCos[i] = math.cos(i * ringStep)
        ringSin[i] = math.sin(i * ringStep)
    end
    local cam0 = workspace.CurrentCamera
    for _, holder in ipairs({ workspace, cam0 }) do
        if holder then
            local old = holder:FindFirstChild("TianParryRing")
            if old then old:Destroy() end
        end
    end
    local ringFolder, ringParts, ringFill
    local ringMoveParts, ringMoveCFs = {}, {}
    local lastRadius, lastThick, lastT, lastFillT, lastPos
    local function buildRing()
        if ringFolder then pcall(function() ringFolder:Destroy() end) end
        ringFolder = Instance.new("Folder")
        ringFolder.Name = "TianParryRing"
        ringParts = {}
        for i = 1, RING_SEGMENTS do
            local seg = Instance.new("Part")
            seg.Name = "RingSeg_" .. i
            seg.Anchored = true
            seg.CanCollide = false
            seg.CanQuery = false
            seg.CanTouch = false
            seg.CastShadow = false
            seg.Material = Enum.Material.Neon
            seg.Transparency = 1
            seg.Color = RING_COLOR
            seg.Size = Vector3.new(0.18, 0.08, 1.4)
            seg.Parent = ringFolder
            ringParts[i] = seg
        end
        -- disc isi (flash tipis saat animasi)
        ringFill = Instance.new("Part")
        ringFill.Name = "RingFill"
        ringFill.Shape = Enum.PartType.Cylinder
        ringFill.Anchored = true
        ringFill.CanCollide = false
        ringFill.CanQuery = false
        ringFill.CanTouch = false
        ringFill.CastShadow = false
        ringFill.Material = Enum.Material.SmoothPlastic
        ringFill.Transparency = 1
        ringFill.Color = RING_COLOR
        ringFill.Size = Vector3.new(0.04, 1, 1)
        ringFill.Parent = ringFolder
        ringMoveParts = {}
        for i = 1, RING_SEGMENTS do ringMoveParts[i] = ringParts[i] end
        ringMoveParts[RING_SEGMENTS + 1] = ringFill
        lastRadius, lastThick, lastT, lastFillT, lastPos = nil, nil, nil, nil, nil
        ringFolder.Parent = workspace.CurrentCamera or workspace
    end
    buildRing()

    local ringP, ringQ = 0, 0   -- P = ukuran/mekar (0..1), Q = settle tebal->tipis & fade isi (0..1)
    local ringHidden = true
    local FILL_ROT = CFrame.Angles(0, 0, math.rad(90))
    local function easeOutCubic(t) return 1 - (1 - t) ^ 3 end
    -- mekar dengan sedikit membal (lewat ~6% lalu balik pas ke ukuran range)
    local function easeOutBack(t) return 1 + 2.2 * (t - 1) ^ 3 + 1.2 * (t - 1) ^ 2 end
    local lastSweep = 0

    -- true kalau parry lagi cooldown (controller milik karakter lama diabaikan)
    function API.RingCooling()
        for _, ctrl in ipairs(cachedParryControllers) do
            local ok, busy = pcall(function()
                local owner = rawget(ctrl, "character")
                if owner ~= nil and owner ~= LP.Character then return false end
                return ctrl.isParryOnCooldown == true or ctrl.isParryResolving == true
            end)
            if ok and busy then return true end
        end
        return false
    end

    -- efek pecah: gelombang kejut + serpihan ring melesat keluar sambil memudar
    function API.RingBurst()
        local TweenService = game:GetService("TweenService")
        local folder = Instance.new("Folder")
        folder.Name = "TianParryBurst"
        folder.Parent = workspace.CurrentCamera or workspace
        local center = ringFill.Position
        local radius = ringFill.Size.Y * 0.5
        local quint = TweenInfo.new(0.7, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
        local function fly(part, goal)
            part.Parent = folder
            TweenService:Create(part, quint, goal):Play()
        end
        -- serpihan: tiap segmen ring terlempar, naik, dan berputar
        for i = 1, RING_SEGMENTS do
            local seg = ringParts[i]:Clone()
            seg.Transparency = 0
            seg.Color = Color3.new(1, 1, 1)
            local out = (seg.Position - center) * Vector3.new(1, 0, 1)
            if out.Magnitude < 0.01 then out = Vector3.xAxis end
            local lift = 1 + math.random() * 3
            fly(seg, {
                CFrame = (seg.CFrame + out.Unit * (radius * 0.45) + Vector3.new(0, lift, 0))
                    * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
                Size = Vector3.new(0.05, 0.05, 0.1),
                Color = RING_COLOR,
                Transparency = 1,
            })
        end
        -- dua gelombang kejut: isi merah dan kilat putih
        for i, color in ipairs({ RING_COLOR, Color3.new(1, 1, 1) }) do
            local wave = ringFill:Clone()
            wave.Material = Enum.Material.Neon
            wave.Color = color
            wave.Transparency = 0.45 + i * 0.1
            wave.Size = Vector3.new(0.04, radius * 2 / i, radius * 2 / i)
            fly(wave, { Size = Vector3.new(0.04, radius * (3.6 - i), radius * (3.6 - i)), Transparency = 1 })
        end
        game:GetService("Debris"):AddItem(folder, 0.8)
    end

    track(RunService.RenderStepped:Connect(function(dt)
        if not API.Alive then return end
        local char = LP.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local want = API.Enabled and API.ShowCircle and API.SigilStyle == "Classic Ring"
            and root ~= nil and hum ~= nil and hum.Health > 0

        -- ring cuma muncul saat parry siap; begitu masuk cooldown, pecah lalu hilang
        if want and API.RingCooling() then
            want = false
            if ringP > 0.3 and not ringHidden and ringFill and ringFill.Parent then
                pcall(API.RingBurst)
            end
            ringP, ringQ = 0, 0
        end

        if want then
            if ringP < 1 then ringP = math.min(1, ringP + dt / RING_EXPAND_TIME) end
            if ringQ < 1 then ringQ = math.min(1, ringQ + dt / RING_SETTLE_TIME) end
        else
            if ringP > 0 then ringP = math.max(0, ringP - dt / RING_COLLAPSE_TIME) end
            if ringQ > 0 then ringQ = math.max(0, ringQ - dt / RING_COLLAPSE_TIME) end
        end

        if ringP <= 0 then
            if not ringHidden then
                for i = 1, RING_SEGMENTS do ringParts[i].Transparency = 1 end
                if ringFill then ringFill.Transparency = 1 end
                lastT, lastFillT, lastPos = nil, nil, nil
                ringHidden = true
            end
            return
        end
        if not (root and hum) then return end

        -- Kamera sering diganti game (awal match / ganti map). Cek validitas, bangun ulang kalau perlu.
        local cam = workspace.CurrentCamera
        local broken = (not ringFolder) or (not ringFolder:IsDescendantOf(game))
            or (not ringParts[1].Parent) or (not ringParts[RING_SEGMENTS].Parent)
            or (not ringFill) or (not ringFill.Parent)
        if not broken and cam and ringFolder.Parent ~= cam then
            if not pcall(function() ringFolder.Parent = cam end) then broken = true end
        end
        if broken then buildRing() end
        ringHidden = false

        local radius = math.max(API.Range * easeOutBack(ringP), 0.05)
        local q = easeOutCubic(ringQ)
        local thick = RING_THICK + (RING_THIN - RING_THICK) * q
        -- fade halus; dibulatkan per 0.02 supaya properti tidak ditulis terus (hemat FPS)
        local fade = math.min(1, ringP * 1.6)
        fade = fade * fade * (3 - 2 * fade)
        local fillT = math.floor((1 - (1 - RING_FILL_START) * (1 - q) * fade) * 50 + 0.5) / 50

        -- dua kilau berekor muter di sepanjang ring (update 30x per detik)
        local now = os.clock()
        local spin = now * 0.25 + (1 - easeOutCubic(ringP)) * 0.8
        if now - lastSweep >= 0.033 then
            lastSweep = now
            local head = now * 2.2
            for i = 1, RING_SEGMENTS do
                local f = ((head - (i - 0.5) * ringStep - spin) % math.pi) / math.pi
                ringParts[i].Transparency = 1 - (1 - 0.3 * f ^ 0.6) * fade
            end
        end
        if fillT ~= lastFillT then ringFill.Transparency = fillT; lastFillT = fillT end

        local hipOffset = (hum.HipHeight > 0) and (hum.HipHeight + (root.Size.Y * 0.5)) or 2.8
        local rp = root.Position
        local cx, cy, cz = rp.X, rp.Y - (hipOffset - 0.08), rp.Z
        local sizeChanged = (lastRadius ~= radius) or (lastThick ~= thick)
        lastPos = rp
        local segSize
        if sizeChanged then
            -- panjang segmen = 108% busur supaya ujungnya saling menutup (tanpa celah putus-putus)
            segSize = Vector3.new(thick, 0.06, 2 * radius * math.sin(ringStep * 0.5) * 1.08)
        end
        local cfs = ringMoveCFs
        -- ring terus berputar pelan
        local ca, sa = math.cos(spin), math.sin(spin)
        local x1 = radius * (ringCos[0] * ca - ringSin[0] * sa)
        local z1 = radius * (ringSin[0] * ca + ringCos[0] * sa)
        for i = 1, RING_SEGMENTS do
            local x2 = radius * (ringCos[i] * ca - ringSin[i] * sa)
            local z2 = radius * (ringSin[i] * ca + ringCos[i] * sa)
            cfs[i] = CFrame.lookAt(
                Vector3.new(cx + (x1 + x2) * 0.5, cy, cz + (z1 + z2) * 0.5),
                Vector3.new(cx + x2, cy, cz + z2))
            if segSize then ringParts[i].Size = segSize end
            x1, z1 = x2, z2
        end
        cfs[RING_SEGMENTS + 1] = CFrame.new(cx, cy - 0.02, cz) * FILL_ROT
        if sizeChanged then
            ringFill.Size = Vector3.new(0.04, radius * 2, radius * 2)
            lastRadius, lastThick = radius, thick
        end
        if not pcall(workspace.BulkMoveTo, workspace, ringMoveParts, cfs, Enum.BulkMoveMode.FireCFrameChanged) then
            for i = 1, RING_SEGMENTS + 1 do ringMoveParts[i].CFrame = cfs[i] end
        end
    end))

    -- ===== UNDERFOOT SIGIL (visual "Show Parry Circle") =====
    -- Diambil dari TianHub. Radius sigil = Parry Range, warna hijau kalau ada killer di dalam range, merah kalau tidak.
    local SIGIL_STYLES = { "Classic Ring", "Reactive Circle" }
    API.SigilStyles = SIGIL_STYLES
    API.SigilStyle = "Classic Ring"

    -- ===== REACTIVE CIRCLE (diambil dari SukiHub) =====
    -- Aura ungu saat parry siap, merah saat ada killer di jangkauan, ledakan oranye tiap parry; hilang saat cooldown.
    -- Visual saja. Dibungkus fungsi sendiri supaya tidak menambah local di script utama (batas Luau 200).
    API.React = (function()
        local REACT_RADIUS = 8
        -- The model's purple gradients, recoloured per state: ring colours follow the
        -- killer's distance, the burst marks a parry.
        local REACT_BURST_COLOR = Color3.fromRGB(255, 135, 30)
        local function reactFade(light, main)
        	return ColorSequence.new({
        		ColorSequenceKeypoint.new(0, light),
        		ColorSequenceKeypoint.new(0.5, main),
        		ColorSequenceKeypoint.new(1, main:Lerp(Color3.new(), 0.7)),
        	})
        end
        local REACT_SAFE = reactFade(Color3.fromRGB(180, 96, 223), Color3.fromRGB(160, 0, 235))
        local REACT_DANGER = reactFade(Color3.fromRGB(223, 96, 96), Color3.fromRGB(235, 0, 0))

        local function reactCurve(points, scale)
        	local keys = {}
        	for _, point in ipairs(points) do
        		table.insert(keys, NumberSequenceKeypoint.new(point[1], point[2] * scale, (point[3] or 0) * scale))
        	end
        	return NumberSequence.new(keys)
        end


        local function buildReact(range)
        	local scale = range / REACT_RADIUS
        	local holder = Instance.new("Part")
        	holder.Name = "TianHubParryReact"
        	holder.Anchored = true
        	holder.CanCollide = false
        	holder.CanQuery = false
        	holder.CanTouch = false
        	holder.CastShadow = false
        	holder.Transparency = 1
        	holder.Size = Vector3.new(12 * scale, 1, 12 * scale)
        	local flat = Instance.new("Attachment")
        	flat.Parent = holder
        	local tilted = Instance.new("Attachment")
        	tilted.CFrame = CFrame.Angles(0, 0, math.pi / 2)
        	tilted.Parent = holder
        	local function emitter(parent, name, burst, speed, props)
        		local made = Instance.new("ParticleEmitter")
        		-- Prefix "TianHub" menandai emitter milik hub ini.
        		made.Name = "TianHub" .. name
        		made.Enabled = false
        		made.LightInfluence = 0
        		made.LockedToPart = true
        		made.SpreadAngle = Vector2.zero
        		made.Speed = NumberRange.new(speed[1] * scale, speed[2] * scale)
        		for key, value in pairs(props) do
        			made[key] = value
        		end
        		made:SetAttribute("Burst", burst)
        		made.Parent = parent
        	end
        	-- LockedToPart unlike the model: the swirl must not trail behind you.
        	emitter(flat, "Circle", 0, { 0.001, 0.001 }, {
        		Texture = "rbxassetid://18229833398",
        		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
        		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
        		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
        		Transparency = NumberSequence.new(0),
        		Size = reactCurve(
        			{
        				{ 0, 0 },
        				{ 0.081, 7 },
        				{ 0.202, 7.375 },
        				{ 0.329, 6.25 },
        				{ 0.424, 3.812 },
        				{ 0.546, 1.062 },
        				{ 0.712, 0.437 },
        				{ 1, 0.25 },
        			},
        			scale
        		),
        		Rate = 20,
        		Lifetime = NumberRange.new(0.35, 0.7),
        		RotSpeed = NumberRange.new(-500, 500),
        		LightEmission = 1,
        		Brightness = 5,
        		ZOffset = 0.35,
        	})
        	emitter(flat, "Ring", 0, { 0.01, 0.01 }, {
        		Texture = "rbxassetid://16951448885",
        		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
        		Transparency = reactCurve(
        			{ { 0, 1 }, { 0.108, 0.806 }, { 0.215, 0.544 }, { 0.336, 0.156 }, { 0.447, 0 }, { 0.74, 0 }, { 1, 1 } },
        			1
        		),
        		Size = NumberSequence.new(8 * scale),
        		Rate = 3,
        		Lifetime = NumberRange.new(1),
        		RotSpeed = NumberRange.new(-1250, 1255),
        		LightEmission = 0,
        		Brightness = 25,
        	})
        	emitter(tilted, "Wave", 40, { 100, 100 }, {
        		Texture = "rbxassetid://10180479311",
        		Color = ColorSequence.new(REACT_BURST_COLOR),
        		Transparency = reactCurve({ { 0, 1 }, { 0.111, 0.788, 0.08 }, { 1, 1 } }, 1),
        		Size = reactCurve(
        			{
        				{ 0, 0 },
        				{ 0.089, 2.155 },
        				{ 0.198, 4.586 },
        				{ 0.37, 7.017 },
        				{ 0.636, 8.84 },
        				{ 0.84, 9.392 },
        				{ 1, 9.558 },
        			},
        			scale
        		),
        		Lifetime = NumberRange.new(0.4, 1.2),
        		Rotation = NumberRange.new(-360, 360),
        		RotSpeed = NumberRange.new(-90, 90),
        		SpreadAngle = Vector2.new(360, 0),
        		LightEmission = 1,
        		ZOffset = -1,
        		Drag = 9,
        	})
        	local dots = {
        		Texture = "rbxassetid://16171528032",
        		Color = ColorSequence.new(REACT_BURST_COLOR),
        		Transparency = NumberSequence.new(0),
        		Size = reactCurve({ { 0, 0 }, { 0.197, 0.546, 0.11 }, { 1, 0 } }, scale),
        		Squash = NumberSequence.new(0.4),
        		Lifetime = NumberRange.new(0.6, 1.6),
        		Rotation = NumberRange.new(-360, 360),
        		RotSpeed = NumberRange.new(-150, 150),
        		LightEmission = 0.7,
        		Brightness = 10,
        		Drag = 3,
        	}
        	emitter(holder, "Dots", 5, { 3, 23 }, dots)
        	local chips = table.clone(dots)
        	chips.Texture = "rbxassetid://15841621175"
        	chips.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
        	chips.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
        	emitter(holder, "Chips", 5, { 3, 23 }, chips)
        	emitter(holder, "Shards", 7, { 5, 25 }, {
        		Texture = "rbxassetid://16171607099",
        		Orientation = Enum.ParticleOrientation.VelocityParallel,
        		Color = ColorSequence.new(REACT_BURST_COLOR),
        		Transparency = NumberSequence.new(0),
        		Size = reactCurve({ { 0, 0 }, { 0.2, 0.4, 0.2 }, { 1, 0 } }, scale),
        		Squash = reactCurve({ { 0, 0, 0.1 }, { 1, 0, 0.1 } }, 1),
        		Lifetime = NumberRange.new(0.4, 1.4),
        		Rotation = NumberRange.new(90),
        		LightEmission = 0.7,
        		Brightness = 10,
        		Drag = 4,
        	})
        	return holder
        end

        local React = { holder = nil, range = 0, age = math.huge, danger = nil }
        function React.Destroy()
            if React.holder then
                pcall(function() React.holder:Destroy() end)
                React.holder = nil
                React.danger = nil
            end
        end
        function React.Update(visible, range, ready, age, danger)
            local parried = age < React.age and age < 0.5
            React.age = age
            local char = LP.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not visible or not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
                React.Destroy()
                return
            end
            local holder = React.holder
            if holder == nil or holder.Parent == nil or React.range ~= range then
                React.Destroy()
                holder = buildReact(range)
                React.holder = holder
                React.range = range
            end
            local hipOffset = (hum.HipHeight > 0) and (hum.HipHeight + root.Size.Y * 0.5) or 2.8
            holder.CFrame = CFrame.new(root.Position - Vector3.new(0, hipOffset - 1.16, 0))
            if holder.Parent == nil then
                holder.Parent = workspace
            end
            local recolor = React.danger ~= danger
            React.danger = danger
            for _, item in ipairs(holder:GetDescendants()) do
                if item:IsA("ParticleEmitter") then
                    local burst = item:GetAttribute("Burst")
                    if burst == 0 then
                        item.Enabled = ready
                        if recolor then
                            item.Color = danger and REACT_DANGER or REACT_SAFE
                            item:Clear()
                            if ready then item:Emit(1) end
                        end
                    elseif parried then
                        item:Emit(burst)
                    end
                end
            end
        end
        return React
    end)()

    track(RunService.RenderStepped:Connect(function(dt)
        if not API.Alive then return end
        if API.SigilStyle ~= "Reactive Circle" then API.React.Destroy(); return end
        local char = LP.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        API._reactT = (API._reactT or 0) - dt
        if API._reactT <= 0 then
            API._reactT = 0.1
            local danger = false
            if root then
                -- +1 stud saat sudah di dalam supaya warna tidak berkedip di tepi jangkauan
                local reach = effectiveRange() + (API._reactDanger and 1 or 0)
                pcall(function()
                    for player, info in pairs(trackedAnimators) do
                        if player and player.Parent and player.Team and player.Team.Name == "Killer"
                                and info.char and info.char.Parent
                                and killerDistance(root, info.char) <= reach then
                            danger = true
                            break
                        end
                    end
                end)
            end
            API._reactDanger = danger
            local ready = false
            for _, ctrl in ipairs(cachedParryControllers) do
                local okC, onCd = pcall(function() return ctrl.isParryOnCooldown end)
                if okC and not onCd then ready = true; break end
            end
            API._reactReady = ready
        end
        API.React.Update(
            API.Enabled and API.ShowCircle,
            math.clamp(API.Range, 1, 30),
            API._reactReady == true,
            os.clock() - (API.LastParryAt or -math.huge),
            API._reactDanger == true
        )
    end))

    -- ===== API untuk UI TianHub =====
    function API.SetEnabled(v)
        v = (v == true)
        API.Enabled = v
        TianHubState.AutoParry = v
        -- Show Parry Circle ikut Auto Parry: ON -> ikut ON, OFF -> ikut OFF
        API.ShowCircle = v
        pcall(function()
            local reg = ToggleRegistry["show_parry_circle"]
            if reg and reg.getState() ~= v then reg.setState(v, true) end
        end)
        if v then task.spawn(refreshParryControllers, true) end
    end
    function API.SetRange(v)
        API.Range = math.clamp(tonumber(v) or API.Range, 1, 30)
    end
    function API.SetCircle(v)
        v = (v == true)
        API.ShowCircle = v
    end
    function API.SetMode(v)
        API.Mode = (v == "No Animation") and "No Animation" or "Animation"
    end
    function API.SetSigilStyle(v)
        for _, name in ipairs(SIGIL_STYLES) do
            if name == v then API.SigilStyle = v; return end
        end
    end
    function API.GetClientCount()
        return #cachedParryControllers
    end
    function API.Destroy()
        API.Alive = false
        API.Enabled = false
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        pcall(function() ringFolder:Destroy() end)
        pcall(API.React.Destroy)
    end

    TianHubState.TianAutoParryAPI = API
    genv.TianHub_AutoParry = API
end


local FloatingParryButton

local function TianHub_ParryLabel() return TianHubState.AutoParry and "AUTO PARRY ON" or "AUTO PARRY OFF" end

local function TianHub_SetFloatingButtonVisible(state)
    TianHubState.ShowFloatingButton = state
    if FloatingParryButton then
        FloatingParryButton.Destroy()
        FloatingParryButton = nil
    end
    if not state then return end
    FloatingParryButton = TianHubState.MakeFloat("TianFloatingAutoParry", TianHub_ParryLabel(), UDim2.new(0.5, 0, 0.82, 0), function()
        local reg = ToggleRegistry["enable_auto_parry"]
        if reg and reg.setState then
            reg.setState(not TianHubState.AutoParry, true)
        else
            TianHubState.TianAutoParryAPI.SetEnabled(not TianHubState.TianAutoParryAPI.Enabled)
        end
        if FloatingParryButton then FloatingParryButton.SetText(TianHub_ParryLabel()) end
    end, false, nil, true)
end

TianHubState.RefreshParryButton = function()
    if FloatingParryButton then FloatingParryButton.SetText(TianHub_ParryLabel()) end
end

local Plrs = game:GetService("Players")
local Rns  = game:GetService("RunService")
local VIM2 = game:GetService("VirtualInputManager")
local GS2  = game:GetService("GuiService")
local UIS2 = game:GetService("UserInputService")
local LP2  = Plrs.LocalPlayer
local PGui2 = LP2:WaitForChild("PlayerGui")
local isMob2 = UIS2.TouchEnabled and not UIS2.KeyboardEnabled

local AutoSkill = {
    Mode = "Normal", Active = false, HideUI = false, Speed = 1,
    SpeedCharacter = nil, SpeedOriginal = nil,
    LastGR = nil, HasClicked = false, LastLR = nil, LastTick = nil, WasActive = false,
    PerfLastGR = nil, PerfHasClicked = false, PerfLastLR = nil, PerfLastTick = nil, PerfWasActive = false,
}

local function AS_PressSkill()
    if isMob2 then
        local btn = PGui2:FindFirstChild("check", true)
        if not btn then
            local gui = PGui2:FindFirstChild("Survivor-mob") or PGui2:FindFirstChild("Survivor")
            local ctl = gui and gui:FindFirstChild("Controls")
            btn = ctl and ctl:FindFirstChild("action")
        end
        if btn and btn:IsA("GuiObject") and btn.Visible then
            local pos, size = btn.AbsolutePosition, btn.AbsoluteSize
            local ins = GS2:GetGuiInset()
            local x = pos.X + size.X/2 + ins.X
            local y = pos.Y + size.Y/2 + ins.Y
            pcall(function()
                VIM2:SendTouchEvent(8822, Enum.UserInputState.Begin.Value, x, y)
                task.wait(0.01)
                VIM2:SendTouchEvent(8822, Enum.UserInputState.End.Value, x, y)
            end)
            if firesignal and btn:IsA("GuiButton") then
                pcall(function() firesignal(btn.MouseButton1Click) end)
            end
            return true
        end
    end
    return pcall(function()
        VIM2:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
        task.wait(0.01)
        VIM2:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
    end)
end

local function AS_Delta(a, b)
    local d = b - a
    if d > 180 then d = d - 360 end
    if d < -180 then d = d + 360 end
    return d
end

local function AS_Crossed(prev, now, sp, ep)
    local function inside(r)
        if sp > ep then return r >= sp or r <= ep end
        return r >= sp and r <= ep
    end
    if inside(now) then return true end
    if prev == nil then return false end
    local d = AS_Delta(prev, now)
    local steps = math.abs(math.floor(d))
    if steps < 2 then return false end
    local step = d / steps
    for i = 1, steps do
        if inside((prev + step*i) % 360) then return true end
    end
    return false
end

local function AS_ApplySpeed(enabled)
    local char = LocalPlayer.Character
    if enabled and char then
        if AutoSkill.SpeedCharacter ~= char then
            -- Restore the previous character before caching a respawned character.
            if AutoSkill.SpeedCharacter and AutoSkill.SpeedOriginal then
                pcall(function()
                    AutoSkill.SpeedCharacter:SetAttribute("skillcheckspeed", AutoSkill.SpeedOriginal.lower)
                    AutoSkill.SpeedCharacter:SetAttribute("SkillCheckSpeed", AutoSkill.SpeedOriginal.upper)
                end)
            end
            AutoSkill.SpeedCharacter = char
            AutoSkill.SpeedOriginal = {
                lower = char:GetAttribute("skillcheckspeed"),
                upper = char:GetAttribute("SkillCheckSpeed"),
            }
        end
        local speed = math.clamp(tonumber(AutoSkill.Speed) or 1, 0.1, 3)
        if char:GetAttribute("skillcheckspeed") ~= speed then
            pcall(function() char:SetAttribute("skillcheckspeed", speed) end)
        end
        if char:GetAttribute("SkillCheckSpeed") ~= speed then
            pcall(function() char:SetAttribute("SkillCheckSpeed", speed) end)
        end
    elseif AutoSkill.SpeedCharacter then
        local oldChar, oldValues = AutoSkill.SpeedCharacter, AutoSkill.SpeedOriginal
        pcall(function()
            oldChar:SetAttribute("skillcheckspeed", oldValues and oldValues.lower)
            oldChar:SetAttribute("SkillCheckSpeed", oldValues and oldValues.upper)
        end)
        AutoSkill.SpeedCharacter, AutoSkill.SpeedOriginal = nil, nil
    end
end

local function AS_HideUI()
    local hidden = AutoSkill.HideUI
    for _, gn in ipairs({"SkillCheckPromptGui","SkillCheckPromptGui-con"}) do
        local root=PGui2:FindFirstChild(gn,true)
        if root then
            if root:IsA("ScreenGui") then
                root.Enabled = not hidden
            else
                for _, o in ipairs(root:GetDescendants()) do
                    if o:IsA("GuiObject") then o.Visible = not hidden end
                end
            end
        end
    end
end

setConn("TianHub_AutoSkill", Rns.RenderStepped:Connect(function()
    AS_ApplySpeed(AutoSkill.Active)
    AS_HideUI()
end))

-- language: Luau
-- Killer CD HUD: kartu kecil draggable (thumbnail killer, nama, ping) + baris skill dengan bar progress CD.
-- Tracker CD: dari animasi skill (Kentut/Slash/Leap/Mark/Rantai) dan atribut karakter (LakeMist/Kretek/Spear Pasif).
-- API tetap sama: State.KillerCD.SetEnabled / StopMonitoring / Destroy.

local Players            = game:GetService("Players")
local RunService         = game:GetService("RunService")
local UserInputService   = game:GetService("UserInputService")
local CollectionService  = game:GetService("CollectionService")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local LP                 = Players.LocalPlayer

local State = _G.TianHub_KillerCDState or {}
_G.TianHub_KillerCDState = State

State.KillerCD = (function()
    local K = { Enabled = false }
    local StatsService = game:GetService("Stats")

    -- Animasi skill killer -> {key, durasi CD}
    local SKILL_ANIMS = {
        -- Abysswalker (ID dari TianHub): Abyssal Wave 30s, Shadow Leap 6s
        ["86213737463907"]  = { "AbyssWave", 30 },
        ["100395868673407"] = { "ShadowLeap", 6 },
        -- Stalker (ID dari TianHub): Hunt Mode 30s, Evil Surge 40s
        ["85894094209457"]  = { "HuntMode", 30 },
        ["110045688062234"] = { "EvilSurge", 40 },
        -- The Cure (ID dari TianHub): Elucidation 15s, Gas Cloud 15s
        ["119792658841268"] = { "Elucidation", 15 },
        ["81019828986691"]  = { "GasCloud", 15 },
        -- Hidden (ID dari TianHub): Phantom Dash 20s, Leap Vault 20s
        ["129570234771869"] = { "PhantomDash", 20 },
        ["130915693370693"] = { "LeapVault", 20 },
        -- Butcher (ID dari TianHub): Chain Throw 15s
        ["121475438777829"] = { "Rantai", 15 },
        -- Jeff (ID dari TianHub): Frenzy Sprint 30s
        ["110441838520158"] = { "Frenzy", 30 },
        -- Nina (ID dari TianHub): Shadow Step 30s
        ["108114231850675"] = { "ShadowStep", 30 },
    }

    local H = {
        Gui = nil, Frame = nil, Label = nil,
        UIConns = {}, Conns = {}, KillerConns = {},
        Token = 0,
        KillerName = "-", KillerType = "-",
        TrackedUserId = nil, TrackedChar = nil,
        CooldownEnds = {}, ActiveStates = {},
    }

    local function clear(list)
        for _, conn in ipairs(list) do pcall(function() conn:Disconnect() end) end
        table.clear(list)
    end

    local function guiParent()
        local ok, hui = pcall(function() return gethui and gethui() end)
        if ok and typeof(hui) == "Instance" then return hui end
        local core = game:GetService("CoreGui")
        local okCore = pcall(function() local f = Instance.new("Folder"); f.Parent = core; f:Destroy() end)
        if okCore then return core end
        return LP:WaitForChild("PlayerGui")
    end

    -- ===== Deteksi tipe killer =====
    local validKillers = {}
    local function refreshValidKillers()
        local rsKillers = ReplicatedStorage:FindFirstChild("Killers")
        if not rsKillers then return end
        for _, v in pairs(rsKillers:GetChildren()) do
            if v:IsA("Folder") and not string.match(v.Name, "!") and v.Name ~= "Killer" then
                validKillers[v.Name] = true
            end
        end
    end

    local function detectKillerType(player)
        if not player then return "Unknown" end
        if next(validKillers) == nil then refreshValidKillers() end
        for _, val in pairs(player:GetAttributes()) do
            if type(val) == "string" and validKillers[val] then return val end
        end
        local char = player.Character or workspace:FindFirstChild(player.Name)
        if char then
            for _, val in pairs(char:GetAttributes()) do
                if type(val) == "string" and validKillers[val] then return val end
            end
            for _, child in ipairs(char:GetChildren()) do
                if child:IsA("StringValue") and validKillers[child.Value] then
                    return child.Value
                elseif child:IsA("ObjectValue") and child.Value and validKillers[child.Value.Name] then
                    return child.Value.Name
                end
            end
        end
        for _, child in ipairs(player:GetChildren()) do
            if child:IsA("StringValue") and validKillers[child.Value] then
                return child.Value
            elseif child:IsA("ObjectValue") and child.Value and validKillers[child.Value.Name] then
                return child.Value.Name
            end
        end
        return "Unknown"
    end

    -- ===== Tracker CD skill =====
    local function triggerSkillCD(skillKey, duration)
        H.ActiveStates[skillKey] = false
        H.CooldownEnds[skillKey] = os.clock() + duration
    end

    local function resetSkillTracker()
        clear(H.KillerConns)
        H.CooldownEnds = {}
        H.ActiveStates = {}
        H.TrackedChar = nil
        H.Forced = nil
    end

    local function normalizedKey(kType)
        local lower = string.lower(tostring(kType or ""))
        if string.find(lower, "abys") then return "ABYS"
        elseif string.find(lower, "hidden") then return "HIDDEN"
        elseif string.find(lower, "slasher") then return "SLASHER"
        elseif string.find(lower, "veil") then return "VEIL"
        elseif string.find(lower, "butcher") or string.find(lower, "bucther") then return "BUTCHER"
        elseif string.find(lower, "stalker") then return "STALKER"
        elseif string.find(lower, "cure") then return "CURE"
        elseif string.find(lower, "jeff") or string.find(lower, "masked") then return "JEFF"
        elseif string.find(lower, "nina") then return "NINA" end
        return nil
    end

    local RED, GREEN, AMBER = Color3.fromRGB(244, 63, 94), Color3.fromRGB(52, 230, 150), Color3.fromRGB(251, 191, 36)
    -- baris skill per killer: { key tracker, nama tampil, total CD detik }
    local SKILL_LAYOUT = {
        ABYS    = { title = "Abysswalker", color = Color3.fromRGB(168, 85, 247),
            { "AbyssWave", "Abyssal Wave", 30 }, { "ShadowLeap", "Shadow Leap", 6 } },
        STALKER = { title = "Stalker", color = Color3.fromRGB(148, 163, 184),
            { "HuntMode", "Hunt Mode", 30 }, { "EvilSurge", "Evil Surge", 40 } },
        CURE    = { title = "The Cure", color = Color3.fromRGB(34, 197, 94),
            { "Elucidation", "Elucidation", 15 }, { "GasCloud", "Gas Cloud", 15 } },
        HIDDEN  = { title = "Hidden", color = Color3.fromRGB(99, 102, 241),
            { "PhantomDash", "Phantom Dash", 20 }, { "LeapVault", "Leap Vault", 20 } },
        SLASHER = { title = "Slasher", color = Color3.fromRGB(249, 115, 22),
            { "LakeMist", "Lake of Mist", 30 }, { "Kretek", "Pursuit", 80 } },
        VEIL    = { title = "Veil", color = Color3.fromRGB(0, 150, 255),
            { "SpearPasif", "Spear Pasif", 45 } },
        JEFF    = { title = "Jeff", color = Color3.fromRGB(244, 63, 94),
            { "Frenzy", "Frenzy Sprint", 30 } },
        NINA    = { title = "Nina", color = Color3.fromRGB(217, 119, 6),
            { "ShadowStep", "Shadow Step", 30 } },
        BUTCHER = { title = "Butcher", color = Color3.fromRGB(239, 68, 68),
            { "Rantai", "Chain Throw", 15 } },
    }
    local DEFAULT_THUMB = "rbxassetid://10709798433"
    local DEFAULT_COLOR = Color3.fromRGB(120, 135, 165)

    local function serverPing()
        local ping = 0
        pcall(function()
            local net = StatsService:FindFirstChild("Network")
            local serverStats = net and net:FindFirstChild("ServerStatsItem")
            local dataPing = serverStats and serverStats:FindFirstChild("Data Ping")
            if dataPing then ping = math.floor(dataPing:GetValue()) end
        end)
        if ping <= 0 then
            pcall(function() ping = math.floor(LP:GetNetworkPing() * 1000) end)
        end
        return math.max(0, ping)
    end

    -- Pasang listener atribut + animasi pada karakter killer.
    local function bindKillerCharacter(char)
        if not char or H.TrackedChar == char then return end
        clear(H.KillerConns)
        H.TrackedChar = char
        local token = H.Token

        local lastLakeMist = char:GetAttribute("LakeMist")
        local lastPursuit = char:GetAttribute("PursuitStartup")
        local lastSpecial = char:GetAttribute("special")

        table.insert(H.KillerConns, char.AttributeChanged:Connect(function(attr)
            if attr == "LakeMist" then
                local val = char:GetAttribute("LakeMist")
                if val == true then
                    H.ActiveStates["LakeMist"] = true
                    H.CooldownEnds["LakeMist"] = 0
                elseif val == false and (lastLakeMist == true or H.ActiveStates["LakeMist"]) then
                    triggerSkillCD("LakeMist", 30)
                end
                lastLakeMist = val
            elseif attr == "PursuitStartup" then
                local val = char:GetAttribute("PursuitStartup")
                if val == true and lastPursuit ~= true then triggerSkillCD("Kretek", 80) end
                lastPursuit = val
            elseif attr == "special" then
                local val = char:GetAttribute("special")
                if val == false and lastSpecial ~= false then triggerSkillCD("SpearPasif", 45) end
                lastSpecial = val
            end
        end))

        task.spawn(function()
            local hum = char:WaitForChild("Humanoid", 5)
            local animator = hum and hum:WaitForChild("Animator", 5)
            if not animator or token ~= H.Token or H.TrackedChar ~= char then return end
            table.insert(H.KillerConns, animator.AnimationPlayed:Connect(function(track)
                local animId = tostring(track.Animation and track.Animation.AnimationId or "")
                local numericId = string.match(animId, "%d+")
                local skill = numericId and SKILL_ANIMS[numericId]
                if skill then
                    local who = (skill[1] == "Frenzy" and "Jeff") or (skill[1] == "ShadowStep" and "Nina")
                    if who then H.Forced, H.KillerType = who, who end
                    triggerSkillCD(skill[1], skill[2])
                end
            end))
        end)
    end

    local function findKillerPlayer()
        for _, player in ipairs(Players:GetPlayers()) do
            if (player.Team and player.Team.Name == "Killer") or player:FindFirstChild("IsKiller") then
                return player
            end
        end
        return nil
    end

    local function pollKiller()
        local killer = findKillerPlayer()
        if killer then
            if H.TrackedUserId ~= killer.UserId then
                resetSkillTracker()
                H.TrackedUserId = killer.UserId
            end
            H.KillerName = killer.Name or "-"
            H.KillerType = H.Forced or detectKillerType(killer)
            local kChar = killer.Character or workspace:FindFirstChild(killer.Name)
            if kChar then bindKillerCharacter(kChar) end
        else
            if H.TrackedUserId ~= nil then
                resetSkillTracker()
                H.TrackedUserId = nil
            end
            H.KillerName, H.KillerType = "-", "-"
        end
    end

    -- ===== UI =====
    local function makeDraggable(frame)
        frame.Active = true
        local activeInput, dragStart, startPos
        table.insert(H.UIConns, frame.InputBegan:Connect(function(input)
            if activeInput then return end
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                activeInput, dragStart, startPos = input, input.Position, frame.Position
            end
        end))
        table.insert(H.UIConns, UserInputService.InputChanged:Connect(function(input)
            if not activeInput or input ~= activeInput then return end
            if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
            local delta = input.Position - dragStart
            local x, y = startPos.X.Offset + delta.X, startPos.Y.Offset + delta.Y
            local cam = workspace.CurrentCamera
            if cam then
                local vp, size, anchor = cam.ViewportSize, frame.AbsoluteSize, frame.AnchorPoint
                local left = math.clamp(startPos.X.Scale * vp.X + x - anchor.X * size.X, 0, math.max(0, vp.X - size.X))
                local top = math.clamp(startPos.Y.Scale * vp.Y + y - anchor.Y * size.Y, 0, math.max(0, vp.Y - size.Y))
                x = left + anchor.X * size.X - startPos.X.Scale * vp.X
                y = top + anchor.Y * size.Y - startPos.Y.Scale * vp.Y
            end
            frame.Position = UDim2.new(startPos.X.Scale, x, startPos.Y.Scale, y)
        end))
        table.insert(H.UIConns, UserInputService.InputEnded:Connect(function(input)
            if activeInput and input == activeInput then
                activeInput, dragStart, startPos = nil, nil, nil
            end
        end))
    end

    local function mkLabel(parent, props)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Font = Enum.Font.GothamBold
        l.TextColor3 = Color3.fromRGB(235, 235, 245)
        l.TextSize = 10
        l.TextXAlignment = Enum.TextXAlignment.Left
        for k, v in pairs(props) do l[k] = v end
        l.Parent = parent
        return l
    end

    local function makeSkillRow(parent, order, label)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 20)
        row.BackgroundTransparency = 1
        row.LayoutOrder = order
        row.Parent = parent
        local name = mkLabel(row, { Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -56, 1, -3),
            Text = label, TextTruncate = Enum.TextTruncate.AtEnd })
        local tm = mkLabel(row, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 0),
            Size = UDim2.fromOffset(42, 17), Text = "Ready", TextColor3 = GREEN,
            TextXAlignment = Enum.TextXAlignment.Right })
        local bg = Instance.new("Frame")
        bg.Position = UDim2.new(0, 10, 1, -3)
        bg.Size = UDim2.new(1, -20, 0, 2)
        bg.BackgroundColor3 = Color3.fromRGB(45, 47, 60)
        bg.BorderSizePixel = 0
        bg.Parent = row
        local bar = Instance.new("Frame")
        bar.Size = UDim2.fromScale(1, 1)
        bar.BackgroundColor3 = GREEN
        bar.BorderSizePixel = 0
        bar.Parent = bg
        return { Row = row, Name = name, Time = tm, Bar = bar }
    end

    local function buildUI()
        if H.Gui and H.Gui.Parent then return end
        local gui = Instance.new("ScreenGui")
        gui.Name = "TianHubKillerCD"
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 997
        gui.Parent = guiParent()
        H.Gui = gui

        -- kartu kecil (lebar 150): thumbnail killer + nama + ping, lalu baris skill dengan bar progress
        local frame = Instance.new("Frame")
        frame.Name = "InfoFrame"
        frame.Position = UDim2.new(0, 4, 0, 4)
        frame.Size = UDim2.fromOffset(150, 0)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.BackgroundColor3 = Color3.fromRGB(22, 23, 31)
        frame.BackgroundTransparency = 0.2
        frame.BorderSizePixel = 0
        frame.Parent = gui
        H.Frame = frame
        local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0, 10); fc.Parent = frame
        local fs = Instance.new("UIStroke"); fs.Color = DEFAULT_COLOR; fs.Thickness = 1.2; fs.Transparency = 0.35; fs.Parent = frame
        H.Stroke = fs
        local list = Instance.new("UIListLayout"); list.SortOrder = Enum.SortOrder.LayoutOrder; list.Padding = UDim.new(0, 1); list.Parent = frame
        local pad = Instance.new("UIPadding"); pad.PaddingTop = UDim.new(0, 4); pad.PaddingBottom = UDim.new(0, 6); pad.Parent = frame

        local head = Instance.new("Frame")
        head.Size = UDim2.new(1, 0, 0, 30)
        head.BackgroundTransparency = 1
        head.LayoutOrder = 1
        head.Parent = frame
        local thumb = Instance.new("ImageLabel")
        thumb.Position = UDim2.fromOffset(8, 4)
        thumb.Size = UDim2.fromOffset(22, 22)
        thumb.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
        thumb.BorderSizePixel = 0
        thumb.Image = DEFAULT_THUMB
        thumb.ScaleType = Enum.ScaleType.Crop
        thumb.Parent = head
        local tc = Instance.new("UICorner"); tc.CornerRadius = UDim.new(0, 6); tc.Parent = thumb
        local ts = Instance.new("UIStroke"); ts.Color = DEFAULT_COLOR; ts.Thickness = 1.3; ts.Parent = thumb
        H.Thumb, H.ThumbStroke = thumb, ts
        H.TitleLbl = mkLabel(head, { Position = UDim2.fromOffset(36, 3), Size = UDim2.new(1, -86, 0, 14),
            Text = "Killer CD", TextSize = 11, TextTruncate = Enum.TextTruncate.AtEnd })
        H.NameLbl = mkLabel(head, { Position = UDim2.fromOffset(36, 16), Size = UDim2.new(1, -86, 0, 11),
            Text = "-", TextSize = 9, Font = Enum.Font.GothamMedium,
            TextColor3 = Color3.fromRGB(150, 154, 172), TextTruncate = Enum.TextTruncate.AtEnd })
        H.PingLbl = mkLabel(head, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -9, 0, 4),
            Size = UDim2.fromOffset(46, 14), Text = "0 ms", TextSize = 9, Font = Enum.Font.GothamMedium,
            TextColor3 = Color3.fromRGB(150, 154, 172), TextXAlignment = Enum.TextXAlignment.Right })

        local sep = Instance.new("Frame")
        sep.Size = UDim2.new(1, -16, 0, 1)
        sep.BackgroundColor3 = Color3.new(1, 1, 1)
        sep.BackgroundTransparency = 0.88
        sep.BorderSizePixel = 0
        sep.LayoutOrder = 2
        sep.Parent = frame

        H.Rows, H.RowKey, H.ThumbUid, H.PingT = {}, nil, nil, 0
        makeDraggable(frame)
    end

    -- Thumbnail killer: GetUserThumbnailAsync (menunggu sampai siap) + retry; fallback ke rbxthumb.
    local thumbCache = {}
    local function loadThumb(uid)
        if thumbCache[uid] then
            if H.Thumb then H.Thumb.Image = thumbCache[uid] end
            return
        end
        task.spawn(function()
            for _ = 1, 6 do
                if H.ThumbUid ~= uid or not H.Thumb or not H.Thumb.Parent then return end
                local ok, url, ready = pcall(function()
                    return Players:GetUserThumbnailAsync(uid, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
                end)
                if ok and url and url ~= "" and ready ~= false then
                    thumbCache[uid] = url
                    if H.ThumbUid == uid and H.Thumb and H.Thumb.Parent then H.Thumb.Image = url end
                    return
                end
                task.wait(1.5)
            end
            if H.ThumbUid == uid and H.Thumb and H.Thumb.Parent then
                H.Thumb.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", uid)
            end
        end)
    end

    local function updateCard()
        if not H.Gui or not H.Frame or not H.Frame.Parent then return end
        local kKey = normalizedKey(H.KillerType)
        local layout = kKey and SKILL_LAYOUT[kKey] or nil
        local rowKey = kKey or "-"
        if H.RowKey ~= rowKey then
            H.RowKey = rowKey
            for _, r in ipairs(H.Rows) do pcall(function() r.Row:Destroy() end) end
            H.Rows = {}
            if layout then
                for i, def in ipairs(layout) do
                    local r = makeSkillRow(H.Frame, 10 + i, def[2])
                    r.Key, r.Total = def[1], def[3]
                    H.Rows[i] = r
                end
            end
            local col = layout and layout.color or DEFAULT_COLOR
            H.Stroke.Color = col
            H.ThumbStroke.Color = col
        end
        H.TitleLbl.Text = layout and layout.title or ((H.KillerType ~= "-" and H.KillerType ~= "Unknown") and H.KillerType or "Killer CD")
        H.NameLbl.Text = H.KillerName

        -- thumbnail = headshot pemain killer (sama seperti TianHub)
        local uid = H.TrackedUserId
        if uid and H.ThumbUid ~= uid then
            H.ThumbUid = uid
            loadThumb(uid)
        elseif not uid and H.ThumbUid then
            H.ThumbUid = nil
            H.Thumb.Image = DEFAULT_THUMB
        end

        local now = os.clock()
        if now - H.PingT > 0.5 then
            H.PingT = now
            H.PingLbl.Text = string.format("%d ms", serverPing())
        end

        for _, r in ipairs(H.Rows) do
            if H.ActiveStates[r.Key] then
                r.Time.Text, r.Time.TextColor3 = "AKTIF", AMBER
                r.Bar.Size, r.Bar.BackgroundColor3 = UDim2.fromScale(1, 1), AMBER
            else
                local rem = (H.CooldownEnds[r.Key] or 0) - now
                if rem > 0 then
                    r.Time.Text, r.Time.TextColor3 = string.format("%ds", math.ceil(rem)), RED
                    r.Bar.Size = UDim2.fromScale(math.clamp(rem / r.Total, 0, 1), 1)
                    r.Bar.BackgroundColor3 = RED
                else
                    r.Time.Text, r.Time.TextColor3 = "Ready", GREEN
                    r.Bar.Size, r.Bar.BackgroundColor3 = UDim2.fromScale(1, 1), GREEN
                end
            end
        end
    end

    -- ===== API =====
    local function startLoop()
        H.Token = H.Token + 1
        local token = H.Token
        task.spawn(function()
            local n = 0
            while K.Enabled and H.Token == token do
                n += 1
                if n % 3 == 1 then pcall(pollKiller) end
                pcall(updateCard)
                task.wait(0.1)
            end
        end)
    end

    function K.SetEnabled(value, legacyValue)
        local on = (type(value) == "table" and value == K) and legacyValue or value
        K.Enabled = (on == true)
        if K.Enabled then
            buildUI()
            startLoop()
        else
            K.Destroy()
        end
    end

    function K.StopMonitoring()
        K.Enabled = false
        H.Token = H.Token + 1
        clear(H.Conns)
        resetSkillTracker()
        H.TrackedUserId = nil
    end

    function K.Destroy()
        K.StopMonitoring()
        clear(H.UIConns)
        if H.Gui then pcall(function() H.Gui:Destroy() end) end
        H.Gui, H.Frame, H.Label, H.Rows, H.RowKey, H.ThumbUid = nil, nil, nil, {}, nil, nil
    end

    return K
end)()

local K=State.KillerCD
-- HUD default OFF saat execute; nyalakan lewat toggle Survivor.
K.SetEnabled(false)

local KillerCDSection = CreateSection(SurvTab, "KILLER CD HUD", false)
CreateToggle(KillerCDSection, "Show CD Killer [Beta]", false, function(enabled)
    local stateStore = _G.TianHub_KillerCDState
    local api = stateStore and stateStore.KillerCD
    if api and api.SetEnabled then
        api.SetEnabled(enabled)
    end
end)

local AutoParrySection = CreateSection(SurvTab, "AUTO PARRY", false)
-- Auto Parry engine TianHub.
CreateToggle(AutoParrySection, "Enable Auto Parry", false, function(state)
    TianHubState.TianAutoParryAPI.SetEnabled(state)
    if TianHubState.RefreshParryButton then TianHubState.RefreshParryButton() end
    ShowToast("Auto Parry", state and "Enabled" or "Disabled")
    if state then
        task.delay(1.5, function()
            local api = TianHubState.TianAutoParryAPI
            if api and api.Enabled and api.GetClientCount() == 0 then
                ShowToast("Auto Parry", "Controller belum ketemu, pakai fallback tombol")
            end
        end)
    end
end)
CreateToggle(AutoParrySection, "Show Parry Button", false, function(v)
    TianHub_SetFloatingButtonVisible(v)
end)
CreateSlider(AutoParrySection, "Parry Range", 1, 30, 10, " studs", function(v)
    TianHubState.TianAutoParryAPI.SetRange(math.floor(v + 0.5))
end)
CreateToggle(AutoParrySection, "Show Parry Circle", false, function(v)
    TianHubState.TianAutoParryAPI.SetCircle(v)
end)
TianHubState.CreateDropdown(AutoParrySection, "Parry Mode", { "Animation", "No Animation" }, "Animation", function(v)
    TianHubState.TianAutoParryAPI.SetMode(v)
end)
TianHubState.CreateDropdown(AutoParrySection, "Parry Sigil Style", TianHubState.TianAutoParryAPI.SigilStyles, "Classic Ring", function(v)
    TianHubState.TianAutoParryAPI.SetSigilStyle(v)
end)

-- SOUND PARRY BERHASIL (diambil dari Suki Hub)
-- Bunyi saat atribut ParryLands di karakter naik; suara parry asli dagger di-mute.
;(function()
    local SOUND_ID = "rbxassetid://104344660007565"
    local SoundService = game:GetService("SoundService")
    local LP = game:GetService("Players").LocalPlayer
    local genv = getgenv()

    -- bersihkan instance lama kalau script di-execute ulang
    if genv.TianParrySound then pcall(genv.TianParrySound.Stop) end

    local on, volume, token = false, 0.5, 0
    local sound, conn, watchedChar
    local muted = {} -- [AudioPlayer] = volume asli

    local function play()
        if not (sound and sound.Parent) then
            sound = Instance.new("Sound")
            sound.Name = "TianParrySuccess"
            sound.SoundId = SOUND_ID
            sound.Parent = SoundService
        end
        sound.Volume = volume
        sound:Play()
    end

    local function unwatch()
        if conn then conn:Disconnect() end
        conn, watchedChar = nil, nil
    end

    local function sync()
        local char = LP.Character
        if char ~= watchedChar then
            unwatch()
            if char then
                watchedChar = char
                local lands = char:GetAttribute("ParryLands") or 0
                conn = char:GetAttributeChangedSignal("ParryLands"):Connect(function()
                    local now = char:GetAttribute("ParryLands") or 0
                    if on and now > lands then play() end
                    lands = now
                end)
            end
        end
        -- mute suara parry bawaan game (dagger baru tiap ronde)
        local dagger = char and char:FindFirstChild("Parrying Dagger")
        local sword = dagger and dagger:FindFirstChild("Sword")
        local emitter = sword and sword:FindFirstChild("Sound")
        local player = emitter and emitter:FindFirstChildOfClass("AudioPlayer")
        if player and muted[player] == nil then
            muted[player] = player.Volume
            player.Volume = 0
        end
    end

    local function stop()
        on = false
        token = token + 1
        unwatch()
        for player, old in pairs(muted) do
            pcall(function() player.Volume = old end)
        end
        muted = {}
        if sound then sound:Destroy() sound = nil end
    end

    local function start()
        if on then return end
        on = true
        token = token + 1
        local mine = token
        task.spawn(function()
            while on and token == mine do
                pcall(sync)
                task.wait(0.5)
            end
        end)
    end

    genv.TianParrySound = { Stop = stop }

    CreateToggle(AutoParrySection, "Parry Success Sound", false, function(state)
        if state then start() else stop() end
    end)
    CreateSlider(AutoParrySection, "Parry Sound Volume", 1, 30, 5, "", function(v)
        volume = v / 10
    end)
    CreateButton(AutoParrySection, "Test Parry Sound", function()
        play()
    end, true)
end)()

-- Killer FOV ditempatkan tepat di bawah pengaturan Auto Parry utama.
local KillerFOVSection = AutoParrySection

-- Create these panels here so their order is directly below Auto Parry.
local AutomationSection = CreateSection(SurvTab, "AUTO SKILL CHECK", false)
local TrapSkillSection = CreateSection(SurvTab, "AUTO SKILL CHECK TRAP", false)

-- FARM SHIELD (VIP): fitur dihapus, toggle tetap tampil dengan label VIP.
do
    local s = CreateSection(SurvTab, "FARM SHIELD", false)
    UI.CreateVip(s, "Farm Shield")
    UI.CreateVip(s, "Teleport Behind Killer")
end

-- AUTO SKILL CHECK (generator)
-- Legit = engine Tian. Instant = engine Tian (Instant) (sapuan jarum + handler tombol game).
do
    local GuiService = game:GetService("GuiService")
    local VIM = game:GetService("VirtualInputManager")
    local UIS = game:GetService("UserInputService")
    local RS = game:GetService("RunService")
    local genv = getgenv()
    local SC = { Enabled = false, Mode = "Legit", Busy = false, Connection = nil, PrevRot = nil }
    genv.TianSC_Active = SC
    local SC_TouchID = 8822
    local SC_CENTER = 113.00
    local SC_HALF = 7
    local SC_LEAD = 0

    local function SC_PressSpace()
        pcall(function()
            VIM:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
            task.wait()
            VIM:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
        end)
    end
    local function SC_GetActionTarget()
        local pGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not pGui then return nil end
        for _, guiName in ipairs({ "Survivor-mob", "Survivor" }) do
            local gui = pGui:FindFirstChild(guiName)
            local ctl = gui and gui:FindFirstChild("Controls")
            local action = ctl and ctl:FindFirstChild("action")
            if action then return action:FindFirstChild("check") or action end
        end
        return nil
    end
    local function SC_TriggerMobileButton()
        local b = SC_GetActionTarget()
        if b and b:IsA("GuiObject") then
            local p, sz = b.AbsolutePosition, b.AbsoluteSize
            local i = GuiService:GetGuiInset()
            local cx, cy = p.X + (sz.X / 2) + i.X, p.Y + (sz.Y / 2) + i.Y
            pcall(function()
                VIM:SendTouchEvent(SC_TouchID, 0, cx, cy)
                task.wait(0.01)
                VIM:SendTouchEvent(SC_TouchID, 2, cx, cy)
            end)
        end
    end
    local function SC_Click()
        if UIS.TouchEnabled then SC_TriggerMobileButton() else SC_PressSpace() end
    end

    -- ===== ENGINE INSTANT (dari Tian) =====
    -- Jarum disapu cepat ke target Perfect, lalu handler tombol skill check game dipanggil.
    -- Jeda menyesuaikan ping + balasan server (ditolak = jeda naik, 3x lolos = jeda turun).
    local IN = { srv = 800, srvMin = 740, srvMax = 1100, streak = 0, pings = {}, pingAt = 0, busy = false, bound = {} }
    local RunSvc = game:GetService("RunService")

    local function IN_Active()
        return SC.Enabled and SC.Mode == "Instant"
    end
    local function IN_SamplePing()
        local now = os.clock()
        if now - IN.pingAt < 0.4 then return end
        IN.pingAt = now
        local ok, v = pcall(function() return LocalPlayer:GetNetworkPing() end)
        if ok and type(v) == "number" then IN.pings[#IN.pings + 1] = { now, v * 1000 } end
    end
    local function IN_PingLow()
        local now, lo = os.clock(), nil
        for i = #IN.pings, 1, -1 do
            local e = IN.pings[i]
            if now - e[1] > 10 then table.remove(IN.pings, i)
            elseif not lo or e[2] < lo then lo = e[2] end
        end
        if lo then return lo end
        local ok, v = pcall(function() return LocalPlayer:GetNetworkPing() end)
        return (ok and type(v) == "number") and v * 1000 or 0
    end
    local function IN_Press(action)
        if getconnections then
            local fired = false
            for _, c in ipairs(getconnections(action.MouseButton1Down)) do
                local f = c.Function
                local ok, src = pcall(function() return getfenv(f).script end)
                if f and ok and src and src.Name:lower():find("skillcheck", 1, true) then
                    pcall(f); fired = true
                end
            end
            if fired then return end
        end
        if firesignal then firesignal(action.MouseButton1Down) end
    end
    local function IN_TrapVisible(check)
        local a, b = check:FindFirstChild("TrapPerfect"), check:FindFirstChild("TrapGoal")
        return (a and a.Visible) or (b and b.Visible) or false
    end
    local function IN_Arm()
        if IN.busy or not IN_Active() or not IN.check then return end
        IN.busy = true
        local C, L, G, A = IN.check, IN.line, IN.goal, IN.action
        task.spawn(function()
            task.wait()
            -- skill check bear trap ditangani card TRAP
            if IN_TrapVisible(C) then IN.busy = false return end
            local handled = G.Rotation
            if C.Visible and IN_Active() then
                local target = handled + 109 + math.random(-4, 4)
                local sinceEv = (IN.evT and os.clock() - IN.evT < 3) and (os.clock() - IN.evT) * 1000 or 520
                local ms = math.max(30, IN.srv - 2 * IN_PingLow() - sinceEv)
                local from, t0 = L.Rotation, os.clock()
                while IN_Active() and C.Visible and G.Rotation == handled do
                    local a = math.min((os.clock() - t0) * 1000 / ms, 1)
                    L.Rotation = from + (target - from) * a
                    if a >= 1 then break end
                    RunSvc.Heartbeat:Wait()
                end
                if C.Visible and IN_Active() and G.Rotation == handled then
                    L.Rotation = target
                    -- tekanan dari script ga kebaca hook suara: ganti suaranya SEBELUM tombol ditekan
                    if genv.TianSCSound and genv.TianSCSound.Instant then pcall(genv.TianSCSound.Instant) end
                    pcall(IN_Press, A)
                    local tk = os.clock()
                    IN.pressT, IN.pressInst = tk, true
                    task.delay(1, function()
                        if IN.pressInst and IN.pressT == tk then
                            IN.pressInst = false
                            IN.streak = IN.streak + 1
                            if IN.streak >= 3 then IN.streak, IN.srv = 0, math.max(IN.srvMin, IN.srv - 10) end
                        end
                    end)
                end
            end
            task.wait(0.12)
            IN.busy = false
            if IN_Active() and C.Visible and G.Rotation ~= handled then IN_Arm() end
        end)
    end
    local function IN_Unbind()
        for _, c in ipairs(IN.bound) do pcall(function() c:Disconnect() end) end
        table.clear(IN.bound)
        IN.check, IN.line, IN.goal, IN.action = nil, nil, nil, nil
        IN.busy, IN.pressInst = false, false
    end
    local function IN_Bind()
        local pGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        local g = pGui and pGui:FindFirstChild("SkillCheckPromptGui")
        local c = g and g:FindFirstChild("Check")
        local l = c and c:FindFirstChild("Line")
        local gl = c and c:FindFirstChild("Goal")
        local m = pGui and (pGui:FindFirstChild("Survivor-mob") or pGui:FindFirstChild("Survivor"))
        local ctl = m and m:FindFirstChild("Controls")
        local a = ctl and ctl:FindFirstChild("action")
        if not (c and l and gl and a) then return end
        if c == IN.check and a == IN.action then return end
        IN_Unbind()
        IN.check, IN.line, IN.goal, IN.action = c, l, gl, a
        IN.bound[1] = c:GetPropertyChangedSignal("Visible"):Connect(function() if c.Visible then IN_Arm() end end)
        IN.bound[2] = gl:GetPropertyChangedSignal("Rotation"):Connect(function() if c.Visible then IN_Arm() end end)
        if c.Visible then IN_Arm() end
    end

    -- waktu SkillCheckEvent (generator + heal) dan penolakan dari server
    task.spawn(function()
        local rem = game:GetService("ReplicatedStorage"):WaitForChild("Remotes", 20)
        for _, fn in ipairs({ "Generator", "Healing" }) do
            local f = rem and rem:WaitForChild(fn, 20)
            local r = f and f:WaitForChild("SkillCheckEvent", 20)
            if r then setConn("Tian_SC_Event" .. fn, r.OnClientEvent:Connect(function() IN.evT = os.clock() end)) end
        end
        local gf = rem and rem:FindFirstChild("Generator")
        local fr = gf and gf:WaitForChild("SkillCheckFailEvent", 20)
        if fr then
            setConn("Tian_SC_Fail", fr.OnClientEvent:Connect(function()
                if IN.pressInst and os.clock() - (IN.pressT or 0) < 0.8 then
                    IN.pressInst, IN.streak = false, 0
                    IN.srv = math.min(IN.srvMax, IN.srv + 50)
                end
            end))
        end
    end)

    local function SC_Start()
        if SC.Connection then SC.Connection:Disconnect(); SC.Connection = nil end
        SC.Connection = RS.RenderStepped:Connect(function(dt)
            if not SC.Enabled then return end
            if SC.Mode == "Instant" then
                IN_SamplePing()
                IN_Bind()
                return
            end
            local pGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
            local prompt = pGui and pGui:FindFirstChild("SkillCheckPromptGui")
            local check = prompt and prompt:FindFirstChild("Check")
            if not check or not check.Visible then
                SC.PrevRot = nil
                return
            end
            local tp0, tg0 = check:FindFirstChild("TrapPerfect"), check:FindFirstChild("TrapGoal")
            if (tp0 and tp0.Visible) or (tg0 and tg0.Visible) then return end -- skill check trap ditangani card TRAP
            local line = check:FindFirstChild("Line")
            local goal = check:FindFirstChild("Goal")
            if not line or not goal then return end
            local lr = line.Rotation % 360
            local gr = goal.Rotation % 360
            local prev = SC.PrevRot
            SC.PrevRot = lr
            if SC.Busy then return end
            local sR = (gr + SC_CENTER - SC_HALF) % 360
            local eR = (gr + SC_CENTER + SC_HALF) % 360
            local success = (sR > eR and (lr >= sR or lr <= eR)) or (lr >= sR and lr <= eR)
            if not success and prev and dt and dt > 0 then
                local step = ((lr - prev + 180) % 360) - 180
                if math.abs(step) < 120 then
                    local win = (gr + SC_CENTER) % 360
                    if SC_LEAD > 0 then
                        local ahead = lr + (step / dt) * SC_LEAD
                        success = math.abs(((ahead - win + 180) % 360) - 180) <= SC_HALF
                    end
                    if not success then
                        local d = ((win - prev + 180) % 360) - 180
                        if step >= 0 then success = d >= 0 and d <= step
                        else success = d <= 0 and d >= step end
                    end
                end
            end
            if success then
                SC.Busy = true
                task.spawn(function()
                    SC_Click()
                    task.wait(0.05); SC.Busy = false
                end)
            end
        end)
        setConn("Tian_SkillCheck", SC.Connection)
    end
    local function SC_Stop()
        if SC.Connection then SC.Connection:Disconnect(); SC.Connection = nil end
        SC.Busy = false; SC.PrevRot = nil
        IN_Unbind()
    end

    CreateToggle(AutomationSection, "Auto Skill Check", false, function(state)
        AutoSkill.Active = state
        SC.Enabled = state and true or false
        if SC.Enabled then SC_Start() else SC_Stop(); AS_ApplySpeed(false) end
    end)
    TianHubState.CreateDropdown(AutomationSection, "Skillcheck Method", {"Legit", "Instant"}, "Legit", function(v)
        local m = type(v) == "table" and v[1] or v
        SC.Mode = (m == "Instant") and "Instant" or "Legit"
        SC.Busy = false
        IN_Unbind()
    end)

    -- ===== DETEKTOR KING'S SCOURGE (otomatis, hanya saat di dalam match) =====
    local KS = { Enabled = true, EventSeen = false }
    genv.TianKS_Gen = (genv.TianKS_Gen or 0) + 1
    local myGen = genv.TianKS_Gen
    local Players_ = game:GetService("Players")
    local TweenService_ = game:GetService("TweenService")

    local function ksParent()
        local ok, h = pcall(function() return gethui and gethui() end)
        if ok and h then return h end
        return game:GetService("CoreGui")
    end
    pcall(function()
        for _, root in ipairs({ ksParent(), game:GetService("CoreGui") }) do
            local old = root:FindFirstChild("TianKSNotice")
            if old then old:Destroy() end
        end
    end)

    local ksGui = Instance.new("ScreenGui")
    ksGui.Name = "TianKSNotice"
    ksGui.ResetOnSpawn = false
    ksGui.IgnoreGuiInset = true
    ksGui.DisplayOrder = 60
    ksGui.Parent = ksParent()

    local ksFrame = Instance.new("Frame")
    ksFrame.AnchorPoint = Vector2.new(0.5, 0)
    ksFrame.Position = UDim2.new(0.5, 0, 0, 40)
    ksFrame.Size = UDim2.new(0, 0, 0, 28)
    ksFrame.AutomaticSize = Enum.AutomaticSize.X
    ksFrame.BackgroundColor3 = Color3.fromRGB(9, 9, 11)
    ksFrame.BackgroundTransparency = 1
    ksFrame.BorderSizePixel = 0
    ksFrame.Visible = false
    ksFrame.Parent = ksGui
    Instance.new("UICorner", ksFrame).CornerRadius = UDim.new(0, 8)
    local ksStroke = Instance.new("UIStroke", ksFrame)
    ksStroke.Thickness = 1.2
    ksStroke.Transparency = 1
    local ksPad = Instance.new("UIPadding", ksFrame)
    ksPad.PaddingLeft = UDim.new(0, 12); ksPad.PaddingRight = UDim.new(0, 12)
    local ksLabel = Instance.new("TextLabel")
    ksLabel.BackgroundTransparency = 1
    ksLabel.Size = UDim2.new(0, 0, 1, 0)
    ksLabel.AutomaticSize = Enum.AutomaticSize.X
    ksLabel.Font = Enum.Font.GothamBold
    ksLabel.TextSize = 12
    ksLabel.TextTransparency = 1
    ksLabel.Text = ""
    ksLabel.Parent = ksFrame

    local ksToken = 0
    local function ksHide()
        ksToken = ksToken + 1
        local mine = ksToken
        if not ksFrame.Visible then return end
        TweenService_:Create(ksFrame, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
        TweenService_:Create(ksStroke, TweenInfo.new(0.25), { Transparency = 1 }):Play()
        TweenService_:Create(ksLabel, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
        task.delay(0.28, function()
            if ksToken == mine then ksFrame.Visible = false end
        end)
    end
    -- autoHide = detik sebelum hilang; nil = tetap tampil
    local function ksShow(text, color, autoHide)
        ksToken = ksToken + 1
        local mine = ksToken
        ksLabel.Text = text
        ksLabel.TextColor3 = color
        ksStroke.Color = color
        ksFrame.Visible = true
        TweenService_:Create(ksFrame, TweenInfo.new(0.25), { BackgroundTransparency = 0.15 }):Play()
        TweenService_:Create(ksStroke, TweenInfo.new(0.25), { Transparency = 0.2 }):Play()
        TweenService_:Create(ksLabel, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
        if autoHide then
            task.delay(autoHide, function()
                if ksToken == mine then ksHide() end
            end)
        end
    end

    local function ksNorm(n)
        local s = tostring(n or ""):lower()
        s = s:gsub("%d+", ""):gsub("[^a-z]", "")
        return s
    end
    local function ksIsName(n)
        local k = ksNorm(n)
        return k:find("kingscourge", 1, true) ~= nil or k:find("kingsscourge", 1, true) ~= nil
    end
    local function ksScan(inst)
        if not inst then return false end
        for _, c in ipairs(inst:GetChildren()) do
            if ksIsName(c.Name) then return true end
        end
        for k, v in pairs(inst:GetAttributes()) do
            if ksIsName(k) or (type(v) == "string" and ksIsName(v)) then return true end
        end
        return false
    end
    -- sumber utama: pembaca perk yang sama dengan "Killer Perks Display" (ESP > Information)
    local function ksHasPerk(killer)
        local reader = TianHubState and TianHubState.ReadKillerPerks
        if reader then
            local okR, perks = pcall(reader, killer)
            if okR and type(perks) == "table" then
                for _, p in ipairs(perks) do
                    if ksIsName(p.Name) then return true end
                end
            end
        end
        return false
    end
    local function ksGetKiller()
        for _, p in ipairs(Players_:GetPlayers()) do
            local teamName = p.Team and p.Team.Name
            if (teamName and string.lower(teamName) == "killer") or p:FindFirstChild("IsKiller") then
                return p
            end
        end
        return nil
    end

    -- sinyal tambahan: event KingScourgeStart dari server berarti perk-nya jelas aktif
    task.spawn(function()
        pcall(function()
            local rem = game:GetService("ReplicatedStorage"):WaitForChild("Remotes", 5):WaitForChild("KillerPerks", 5)
            local ks = rem:WaitForChild("kingscourge", 5)
            local ev = ks:WaitForChild("KingScourgeStart", 5)
            ev.OnClientEvent:Connect(function() KS.EventSeen = true end)
        end)
    end)

    CreateToggle(AutomationSection, "King's Scourge Detector", true, function(v)
        KS.Enabled = v and true or false
        if not KS.Enabled then ksHide() end
    end)
    task.delay(3, function()
        local reg = ToggleRegistry and ToggleRegistry["king's_scourge_detector"]
        if reg and reg.setState and not reg.getState() then reg.setState(true, true) end
        KS.Enabled = true
    end)
    local function ksIsEnabled()
        -- ikut status toggle di UI (default ON), jadi langsung aktif tanpa harus on/off dulu
        local reg = ToggleRegistry and ToggleRegistry["king's_scourge_detector"]
        if reg and reg.getState then
            local okS, v = pcall(reg.getState)
            if okS then return v and true or false end
        end
        return KS.Enabled
    end

    task.spawn(function()
        local st = { killer = nil, map = nil, since = 0, shown = nil, scanning = false }
        local function reset()
            st.killer, st.map, st.shown, st.scanning, st.char, st.lastScan = nil, nil, nil, false, nil, 0
            KS.EventSeen = false
            SC.KSPerk = false
            ksHide()
        end
        while genv.TianKS_Gen == myGen do
            task.wait(0.5)
            local ok = pcall(function()
                local myTeamName = (LocalPlayer.Team and LocalPlayer.Team.Name or ""):lower()
                local killer = ksGetKiller()
                -- mati / spectator / lobby (belum ada killer) / kita sendiri killer -> bersihkan
                if not ksIsEnabled() or myTeamName:find("spect") or not killer or killer == LocalPlayer then
                    if st.killer or st.shown then reset() end
                    return
                end
                -- match baru: killer beda atau Map baru dibuat
                local map = workspace:FindFirstChild("Map")
                if st.killer ~= killer or (map and st.map and map ~= st.map) then
                    reset()
                    st.killer, st.since = killer, os.clock()
                end
                if map then st.map = map end

                -- karakter killer berganti (lobby -> match / respawn): perk baru muncul di karakter baru, scan ulang dari nol
                local kchar = killer.Character
                if st.char ~= kchar then
                    st.char = kchar
                    st.shown, st.scanning, st.since, st.lastScan = nil, false, os.clock(), 0
                    SC.KSPerk = false
                    ksHide()
                end

                -- sekali ketemu "yes" langsung dikunci sampai match/killer ganti; kalau masih "no" TETAP dicek ulang
                -- (dulu setelah 2.5 detik divonis "tidak pakai" dan tidak pernah dicek lagi -> kadang kebaca kadang tidak)
                local has = (st.shown == "yes") or KS.EventSeen
                if not has and (st.shown ~= "no" or (os.clock() - (st.lastScan or 0)) >= 1.5) then
                    st.lastScan = os.clock()
                    has = ksHasPerk(killer)
                end
                if has then
                    SC.KSPerk = true
                    if st.shown ~= "yes" then
                        st.shown = "yes"
                        ksShow("Killer pakai King's Scourge", Color3.fromRGB(235, 80, 120), 6) -- hilang 6 detik
                    end
                elseif st.shown == nil then
                    if (os.clock() - st.since) < 2.5 then
                        if not st.scanning then
                            st.scanning = true
                            ksShow("Memindai perk killer...", Color3.fromRGB(160, 163, 170), nil)
                        end
                    else
                        local char = killer.Character
                        if char and char:FindFirstChildOfClass("Humanoid") then
                            st.shown = "no"
                            ksShow("Killer tidak pakai King's Scourge", Color3.fromRGB(245, 243, 255), 6) -- hilang 6 detik
                        end
                    end
                end
            end)
            if not ok then task.wait(1) end
        end
        pcall(function() ksGui:Destroy() end)
    end)
end

-- Trap skill checks are handled separately from generator skill checks.
local TrapSkill = { Enabled = false, Mode = "Legit", Busy = false, LastLine = nil, LastPress = 0 }
-- Instant: panggil langsung handler tombol milik TrapClient di frame yang sama, biar posisi jarum ga keburu ketimpa tween
local function TrapInstantPress(line, angle)
    local mob = (PGui2:FindFirstChild("Survivor-mob") or PGui2:FindFirstChild("Survivor"))
    local ctl = mob and mob:FindFirstChild("Controls")
    local action = ctl and ctl:FindFirstChild("action")
    if not (getconnections and action) then return false end
    local fired = false
    pcall(function()
        for _, c in ipairs(getconnections(action.MouseButton1Down)) do
            local f = c.Function
            local ok, src = pcall(function() return getfenv(f).script end)
            if f and ok and typeof(src) == "Instance" and src.Name == "TrapClient" then
                line.Rotation = angle
                task.spawn(pcall, f)
                fired = true
            end
        end
    end)
    return fired
end
setConn("Tian_AutoTrapSkill", RunService.RenderStepped:Connect(function()
    if not TrapSkill.Enabled or TrapSkill.Busy then return end
    for _, guiName in ipairs({"SkillCheckPromptGui", "SkillCheckPromptGui-con"}) do
        local prompt = PGui2:FindFirstChild(guiName, true)
        if prompt and prompt.Enabled ~= false then
            local check = prompt:FindFirstChild("Check", true)
            if check and check.Visible then
                local line = check:FindFirstChild("Line", true)
                local target = check:FindFirstChild("TrapPerfect", true)
                if not (target and target.Visible) then target = check:FindFirstChild("TrapGoal", true) end
                if line and target and target.Visible then
                    local lr, tr = line.Rotation % 360, target.Rotation % 360
                    local shouldPress = false
                    if TrapSkill.Mode == "Instant" then
                        -- satu kali tekan per zona
                        shouldPress = TrapSkill.DoneZone ~= target.Rotation or os.clock() - TrapSkill.LastPress > 1.5
                    else
                        local startAngle, endAngle = (tr + 102) % 360, (tr + 116) % 360
                        shouldPress = AS_Crossed(TrapSkill.LastLine, lr, startAngle, endAngle)
                    end
                    TrapSkill.LastLine = lr
                    if shouldPress and os.clock() - TrapSkill.LastPress > 0.25 then
                        TrapSkill.Busy = true
                        TrapSkill.LastPress = os.clock()
                        local instant = TrapSkill.Mode == "Instant"
                        TrapSkill.DoneZone = instant and target.Rotation or nil
                        task.spawn(function()
                            if not (instant and TrapInstantPress(line, target.Rotation + 109)) then
                                if instant then line.Rotation = target.Rotation + 109 end
                                pcall(AS_PressSkill)
                            end
                            task.wait(TrapSkill.Mode == "Instant" and 0.35 or 0.08)
                            TrapSkill.Busy = false
                            TrapSkill.LastLine = nil
                        end)
                    end
                    return
                end
            end
        end
    end
    TrapSkill.LastLine = nil
end))
CreateToggle(TrapSkillSection, "Auto Skill Check Trap", false, function(v)
    TrapSkill.Enabled = v
    TrapSkill.LastLine = nil
    TrapSkill.Busy = false
end)
TianHubState.CreateDropdown(TrapSkillSection, "Trap Skillcheck Method", {"Legit", "Instant"}, TrapSkill.Mode, function(mode)
    TrapSkill.Mode = mode
    TrapSkill.LastLine = nil
end)

CreateSlider(AutomationSection, "Skill Check Speed", 0.1, 3, 1, "x", function(v)
    AutoSkill.Speed = v
end, 1)

CreateToggle(AutomationSection, "Hide Skill UI", false, function(state)
    AutoSkill.HideUI = state
    AS_HideUI()
end)

-- SOUND SKILLCHECK: DBD / Anime (dari TianHub, tanpa engine auto skill check-nya)
-- Tanpa loop per-frame: suara dipantau lewat event, jadi aman buat FPS.
;(function()
    local DBD_ID, ANIME_ID = "rbxassetid://131858408278304", "rbxassetid://128090092396552"
    local DBD_VOLUME, ANIME_VOLUME = 1, 3
    local GAME_ID = "87743901561619" -- suara skillcheck asli Violence District
    local SoundService = game:GetService("SoundService")
    local genv = getgenv()

    -- bersihkan instance lama kalau script di-execute ulang
    if genv.TianSCSound then pcall(genv.TianSCSound.Stop) end

    local on, choice = false, "DBD"
    local conns, watched = {}, setmetatable({}, { __mode = "k" })
    local muted = setmetatable({}, { __mode = "k" })   -- [sound] = volume asli
    local recent = setmetatable({}, { __mode = "k" })  -- [sound] = waktu mulai
    local blocked = { [GAME_ID] = true }
    local hitUntil, lastHit, lastPlay = 0, 0, 0

    for _, n in ipairs({ "TianSC_DBD", "TianSC_Anime" }) do
        local old = SoundService:FindFirstChild(n)
        if old then old:Destroy() end
    end
    local function newSound(name, id, volume)
        local s = Instance.new("Sound")
        s.Name, s.SoundId, s.Volume = name, id, volume
        s.Parent = SoundService
        return s
    end
    local dbd = newSound("TianSC_DBD", DBD_ID, DBD_VOLUME)
    local anime = newSound("TianSC_Anime", ANIME_ID, ANIME_VOLUME)

    local function soundId(s)
        local ok, res = pcall(function()
            if s.ClassName == "Sound" then return s.SoundId end
            return s.Asset
        end)
        return ok and tostring(res):match("%d+") or ""
    end
    local function isSkillObject(s)
        if s:FindFirstAncestor("SkillCheckPromptGui") then return true end
        local n = string.lower(s.Name)
        return (n:find("skill") or n:find("qte") or n:find("great") or n:find("perfect")) ~= nil
    end
    local function mute(s)
        if muted[s] == nil then muted[s] = s.Volume end
        pcall(function() s:Stop() end)
        pcall(function() s.Volume = 0 end)
    end
    local function onStart(s)
        if not on or s == dbd or s == anime then return end
        local id = soundId(s)
        if id == dbd.SoundId:match("%d+") then return end
        if muted[s] or blocked[id] then mute(s); return end
        if not isSkillObject(s) or (s.ClassName == "Sound" and s.Looped) then return end
        if os.clock() < hitUntil then
            if id ~= "" then blocked[id] = true end
            mute(s)
        else
            recent[s] = os.clock()
        end
    end

    local function playOne(s, volume)
        s:Stop()
        s.TimePosition = 0
        s.Volume = volume
        s:Play()
    end
    local function playHit()
        local now = os.clock()
        if now - lastPlay < 0.08 then return end
        lastPlay = now
        if choice == "Anime" then
            dbd:Stop()
            pcall(playOne, anime, ANIME_VOLUME)
        else
            anime:Stop()
            pcall(playOne, dbd, DBD_VOLUME)
        end
    end
    local function onHit(fromClient)
        if not on then return end
        local now = os.clock()
        if now - lastHit < (fromClient and 0.8 or 0.15) then return end
        lastHit, hitUntil = now, now + 0.3
        -- bunyi great asli yang keburu mulai sebelum sinyal tap
        for s, t in pairs(recent) do
            recent[s] = nil
            if now - t <= 0.35 then
                local id = soundId(s)
                if id ~= "" then blocked[id] = true end
                mute(s)
            end
        end
        playHit()
    end

    local function watch(s)
        if watched[s] or not s:IsA("Sound") or s == dbd or s == anime then return end
        if not (blocked[soundId(s)] or isSkillObject(s)) then return end
        watched[s] = true
        conns[#conns + 1] = s.Played:Connect(function() onStart(s) end)
    end

    local function stop()
        on = false
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        table.clear(conns)
        table.clear(watched)
        table.clear(recent)
        for s, volume in pairs(muted) do
            pcall(function() s.Volume = volume end)
            muted[s] = nil
        end
        dbd:Stop()
        anime:Stop()
    end

    local function start()
        if on then return end
        on = true
        for _, d in ipairs(game:GetDescendants()) do pcall(watch, d) end
        conns[#conns + 1] = game.DescendantAdded:Connect(function(d) pcall(watch, d) end)
        local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
        local gen = remotes and remotes:FindFirstChild("Generator")
        local result = gen and gen:FindFirstChild("SkillCheckResultEvent")
        if result then
            conns[#conns + 1] = result.OnClientEvent:Connect(function(ok)
                if ok ~= false then onHit(true) end
            end)
        end
    end

    -- mode Instant: bunyikan DBD / Anime, lalu matikan suara skillcheck asli yang masih bunyi
    local function sweep()
        if not on then return end
        for s in pairs(watched) do
            pcall(function()
                if s.IsPlaying and not s.Looped then
                    local id = soundId(s)
                    if id ~= "" then blocked[id] = true end
                    mute(s)
                end
            end)
        end
    end
    local function instantHit()
        if not on then return end
        onHit(true)
        task.defer(sweep)
        task.delay(0.1, sweep)
    end

    genv.TianSCSound = { Stop = stop, Play = onStart, Hit = onHit, Instant = instantHit, IsOn = function() return on end }

    -- hook dipasang sekali; kerjaannya di-defer supaya tidak mengganggu namecall asli
    if not genv.TianSCSound_Hooked and hookmetamethod and getnamecallmethod then
        genv.TianSCSound_Hooked = true
        local oldNamecall
        oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            local method = getnamecallmethod()
            if (method == "Play" or method == "FireServer") and not checkcaller() then
                local api = genv.TianSCSound
                if api and api.IsOn() and typeof(self) == "Instance" then
                    if method == "Play" then
                        local class = self.ClassName
                        if class == "Sound" or class == "AudioPlayer" then task.defer(api.Play, self) end
                    else
                        local name = self.Name
                        if name == "SkillCheckResultEvent" or name == "Skillcheckvalidated" or name == "KingScourgeHit" then
                            if (...) ~= false then task.defer(api.Hit, false) end
                        end
                    end
                end
            end
            return oldNamecall(self, ...)
        end)
    end

    CreateToggle(AutomationSection, "Skillcheck Sound", false, function(state)
        if state then start() else stop() end
    end)
    TianHubState.CreateDropdown(AutomationSection, "Hit Sound", { "DBD", "Anime" }, "DBD", function(v)
        local new = type(v) == "table" and v[1] or v
        choice = new == "Anime" and "Anime" or "DBD" -- pilih saja, tanpa suara
    end)
    CreateButton(AutomationSection, "Test Sound", function()
        lastPlay = 0
        playHit()
    end, true)
end)()

-- GOD MODE (dari TianHub)
do
    local GodSection = CreateSection(SurvTab, "GOD MODE", false)
    local GodModeEnabled = false
    local GodModeThread = nil
    local function StopGodMode()
        GodModeEnabled = false
        if GodModeThread then pcall(task.cancel, GodModeThread); GodModeThread = nil end
    end
    local function StartGodMode()
        if GodModeThread then pcall(task.cancel, GodModeThread) end
        GodModeThread = task.spawn(function()
            while GodModeEnabled do
                local char = LocalPlayer.Character
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if hum then
                    pcall(function()
                        if hum.Health < hum.MaxHealth and hum.Health > 0 then hum.Health = hum.MaxHealth end
                    end)
                end
                task.wait(0.1)
            end
            GodModeThread = nil
        end)
    end
    CreateToggle(GodSection, "God Mode", false, function(state)
        GodModeEnabled = state
        if state then StartGodMode() else StopGodMode() end
    end)
end

-- ANTI FALL DAMAGE / NO FALL DAMAGE (dari TianHub, hook remote Mechanics.Fall)
do
    local genv = getgenv()
    genv.TianNoFall = genv.TianNoFall or { On = false }
    local NF = genv.TianNoFall
    NF.On = false
    if not genv.TianNoFallHooked then
        genv.TianNoFallHooked = true
        task.spawn(function()
            pcall(function()
                local mt = getrawmetatable and getrawmetatable(game)
                if not mt then genv.TianNoFallHooked = false; return end
                local oldNamecall = mt.__namecall
                if setreadonly then setreadonly(mt, false) end
                mt.__namecall = newcclosure(function(self, ...)
                    if not checkcaller() and genv.TianNoFall and genv.TianNoFall.On then
                        if getnamecallmethod() == "FireServer" then
                            local ok, name = pcall(function() return self.Name end)
                            if ok and name == "Fall" then
                                local par = self.Parent
                                if par and par.Name == "Mechanics" then
                                    return nil
                                end
                            end
                        end
                    end
                    return oldNamecall(self, ...)
                end)
                if setreadonly then setreadonly(mt, true) end
            end)
        end)
    end
    local FallSection = CreateSection(SurvTab, "ANTI FALL DAMAGE", false)
    CreateToggle(FallSection, "Anti Fall Damage", false, function(v)
        NF.On = v and true or false
    end)
end

-- INSTANT CHARGE 90/10 + SILENT AIM TOF (VIP): fitur dihapus, toggle tetap tampil dengan label VIP.
do
    local ic = CreateSection(SurvTab, "INSTANT CHARGE 90/10", false)
    UI.CreateVip(ic, "Instant Charge 90/10")
    local tof = CreateSection(SurvTab, "SILENT AIM TOF", false)
    UI.CreateVip(tof, "Enable Silent Aim TOF")
    UI.CreateVip(tof, "Predict (Ping + Speed)")
    UI.CreateVip(tof, "Show Aim Laser")
    UI.CreateVip(tof, "ToF Hit Effect")
end

-- AUTO PALLET (tab Survivor): killer masuk area pallet -> pallet langsung di-drop (instan, tanpa delay).
-- Default OFF, nyalakan lewat toggle "Auto Pallet" di tab Survivor.
do
    local apOk, apErr = pcall(function()
        local CollectionService = game:GetService("CollectionService")
        local LP = LocalPlayer
        local g = getgenv()

        local CFG = {
            Distance  = 8,     -- area stun: jarak horizontal killer dari titik pallet
            Method    = "Remote",
            Reach     = 12,    -- jarak maksimal lo ke pallet
            Cooldown  = 0,     -- 0 = tanpa delay antar drop
            PerPallet = 1.4,   -- jeda retry pada pallet yang SAMA (drop pertama tetap instan)
            MaxTries  = 4,
            Lead       = 0.12, -- prediksi posisi killer (detik)
            Margin     = 2,    -- posisi asli boleh sedikit di luar area kalau prediksinya masuk
            BaitWindow = 0.3,  -- tahan drop kalau killer sempat mundur dalam X detik terakhir
            Retreat    = 0.6,  -- menjauh segini (studs) = dianggap mundur
        }

        local pallets, used, tries, prompts = {}, {}, {}, {}
        local lastFire = 0
        local active = false
        local conns = {}

        local function findPalletRoot(point)
            local anc = point.Parent
            while anc and anc ~= workspace do
                if anc:IsA("Model") or anc:IsA("Folder") then return anc end
                anc = anc.Parent
            end
            return point.Parent
        end

        local function addPallet(obj)
            if obj.Name == "PalletPoint" or obj.Name == "PalletPointSlide" then
                local root = findPalletRoot(obj)
                if root and not pallets[root] then pallets[root] = true end
            elseif (obj.Name == "Pallet" or obj.Name == "Palletwrong")
                and (obj:IsA("Model") or obj:IsA("Folder")) then
                if not pallets[obj] then pallets[obj] = true end
            end
        end

        local function scan()
            local map = workspace:FindFirstChild("Map") or workspace
            for _, obj in ipairs(map:GetDescendants()) do
                if not active then break end
                addPallet(obj)
            end
        end

        local function getPoint(pal)
            return pal:FindFirstChild("PalletPoint", true)
                or pal:FindFirstChild("PalletPointSlide", true)
                or pal:FindFirstChildWhichIsA("BasePart", true)
        end

        local function getSlidePoint(pal)
            return pal:FindFirstChild("PalletPointSlide", true)
                or pal:FindFirstChild("PalletPoint", true)
        end

        local function getPrompt(pal)
            if prompts[pal] and prompts[pal].Parent then return prompts[pal] end
            for _, obj in ipairs(pal:GetDescendants()) do
                if obj:IsA("ProximityPrompt") then prompts[pal] = obj; return obj end
            end
        end

        local HINTS = {
            "zombie", "slasher", "monster", "killer", "veil", "stalker",
            "masked", "abysswalker", "hunter", "butcher", "nina"
        }

        local function isKillerChar(char)
            if not char then return false end
            if not char:FindFirstChildOfClass("Humanoid") then return false end
            local ok1, role = pcall(function() return char:GetAttribute("Role") end)
            local ok2, isK = pcall(function() return char:GetAttribute("IsKiller") end)
            if (ok1 and role == "Killer") or (ok2 and isK == true) then return true end
            local okTag, tagged = pcall(CollectionService.HasTag, CollectionService, char, "Killer")
            if okTag and tagged then return true end
            local plr = Players:GetPlayerFromCharacter(char)
            if plr and plr.Team and string.lower(plr.Team.Name):find("killer", 1, true) then
                return true
            end
            local n = string.lower(char.Name)
            for _, kw in ipairs(HINTS) do
                if n:find(kw, 1, true) then return true end
            end
            return false
        end

        local killerCache, killerCacheAt = {}, 0
        local function getKillers()
            local now = os.clock()
            if (now - killerCacheAt) < 0.25 then return killerCache end
            killerCacheAt = now
            local list = {}
            local function push(model, hrp)
                if not hrp then return end
                for _, e in ipairs(list) do if e.hrp == hrp then return end end
                list[#list + 1] = { hrp = hrp, name = model.Name }
            end
            for _, player in ipairs(Players:GetPlayers()) do
                if player ~= LP and player.Character and isKillerChar(player.Character) then
                    push(player.Character, player.Character:FindFirstChild("HumanoidRootPart"))
                end
            end
            local K = workspace:FindFirstChild("Killers")
            if K then
                for _, d in ipairs(K:GetDescendants()) do
                    if d:IsA("Model") and isKillerChar(d) then
                        push(d, d:FindFirstChild("HumanoidRootPart"))
                    end
                end
            end
            for _, c in ipairs(workspace:GetChildren()) do
                if c:IsA("Model") and not Players:GetPlayerFromCharacter(c) and isKillerChar(c) then
                    push(c, c:FindFirstChild("HumanoidRootPart"))
                end
            end
            killerCache = list
            return list
        end

        -- riwayat posisi killer buat deteksi fake (maju-mundur)
        local hist = setmetatable({}, { __mode = "k" })

        local function recordKillers()
            local now = os.clock()
            for _, entry in ipairs(getKillers()) do
                local hrp = entry.hrp
                if hrp and hrp.Parent then
                    local h = hist[hrp]
                    if not h then h = {}; hist[hrp] = h end
                    h[#h + 1] = { t = now, pos = hrp.Position }
                    while #h > 1 and now - h[1].t > 0.6 do table.remove(h, 1) end
                end
            end
        end

        local function flatDist(a, b)
            local dx, dz = a.X - b.X, a.Z - b.Z
            return math.sqrt(dx * dx + dz * dz)
        end

        -- true hanya kalau killer diprediksi kena area pallet dan tidak sedang mundur / fake
        local function canStun(hrp, point)
            local h = hist[hrp]
            if not h or #h < 3 then return false end
            local pp = point.Position
            local newest = h[#h]
            if math.abs(newest.pos.Y - pp.Y) > 8 then return false end

            -- kecepatan dihitung dari riwayat posisi (sampel minimal 0.06 detik lalu)
            local past
            for i = #h - 1, 1, -1 do
                if newest.t - h[i].t >= 0.06 then past = h[i]; break end
            end
            if not past then return false end
            local vel = (newest.pos - past.pos) / (newest.t - past.t)
            vel = Vector3.new(vel.X, 0, vel.Z)

            local dNow = flatDist(newest.pos, pp)
            local dNext = flatDist(newest.pos + vel * CFG.Lead, pp)
            if dNow > CFG.Distance + CFG.Margin or dNext > CFG.Distance then return false end

            -- jalan mundur (arah gerak berlawanan dengan arah hadap)
            if vel.Magnitude > 2 then
                local look = hrp.CFrame.LookVector
                local flat = Vector3.new(look.X, 0, look.Z)
                if flat.Magnitude > 0.1 and vel.Unit:Dot(flat.Unit) < -0.5 then return false end
            end

            -- sempat menjauh dari pallet barusan = lagi mancing
            local closest = math.huge
            for i = 1, #h do
                if newest.t - h[i].t <= CFG.BaitWindow then
                    local d = flatDist(h[i].pos, pp)
                    if d - closest > CFG.Retreat then return false end
                    closest = math.min(closest, d)
                end
            end
            return true
        end

        local function killerEntering(point)
            for _, entry in ipairs(getKillers()) do
                local hrp = entry.hrp
                if hrp and hrp.Parent and canStun(hrp, point) then
                    return true
                end
            end
            return false
        end

        local function dropPallet(pal)
            local fired = false
            if CFG.Method ~= "Prompt" then
                local remotes = ReplicatedStorage:FindFirstChild("Remotes")
                local folder = remotes and remotes:FindFirstChild("Pallet")
                local event = folder and folder:FindFirstChild("PalletDropEvent")
                local target = getSlidePoint(pal)
                if event and target then
                    fired = pcall(function() event:FireServer(target) end)
                end
            end
            if CFG.Method ~= "Remote" then
                local prompt = getPrompt(pal)
                if prompt and typeof(fireproximityprompt) == "function" then
                    local ok = pcall(fireproximityprompt, prompt)
                    fired = fired or ok
                end
            end
            return fired
        end

        local function step()
            if not active or os.clock() - lastFire < CFG.Cooldown then return end

            -- kalau lo sendiri killer, jangan jalan
            local myTeam = LP.Team
            if myTeam and string.lower(myTeam.Name):find("killer", 1, true) then return end

            local char = LP.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            if not root or not hum or hum.Health <= 0 then return end
            if #getKillers() == 0 then return end
            recordKillers()

            local best, bestDist = nil, CFG.Reach
            for pal in pairs(pallets) do
                if not pal.Parent then
                    pallets[pal] = nil
                elseif not used[pal] or os.clock() - used[pal] >= CFG.PerPallet then
                    local point = getPoint(pal)
                    local destroyed = pal:GetAttribute("Destroyed") or pal:GetAttribute("Broken")
                    if point and not destroyed and (tries[pal] or 0) < CFG.MaxTries then
                        local playerDist = (root.Position - point.Position).Magnitude
                        if playerDist < bestDist then
                            if killerEntering(point) then
                                best, bestDist = pal, playerDist
                            end
                        end
                    end
                end
            end

            if best then
                lastFire = os.clock()
                used[best] = lastFire
                tries[best] = (tries[best] or 0) + 1
                dropPallet(best)
            end
        end

        local function stop()
            active = false
            for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
            conns = {}
            pallets, used, tries = {}, {}, {}
            hist = setmetatable({}, { __mode = "k" })
        end

        local function start()
            if active then return end
            active = true
            scan()
            conns[#conns + 1] = workspace.DescendantAdded:Connect(addPallet)
            conns[#conns + 1] = RunService.Heartbeat:Connect(function() pcall(step) end)
            conns[#conns + 1] = LP.CharacterAdded:Connect(function() used, tries = {}, {} end)
        end

        -- re-execute: matikan instance lama biar gak dobel
        if g.TianHub_AutoPalletStop then pcall(g.TianHub_AutoPalletStop) end
        g.TianHub_AutoPalletStop = stop

        -- Tombol floating (masuk dock bersama, sama seperti Moonwalk / AimLock)
        local APFloat
        local function apLabel() return active and "AUTO PALLET ON" or "AUTO PALLET OFF" end
        local function apRefreshFloat()
            if APFloat then pcall(APFloat.SetText, apLabel()) end
        end
        local function apToggleViaRegistry()
            local reg = ToggleRegistry["auto_pallet"]
            if reg and reg.setState then reg.setState(not active, true)
            elseif active then stop() else start() end
            apRefreshFloat()
        end
        local function apSetFloat(on)
            if APFloat then pcall(APFloat.Destroy); APFloat = nil end
            if on then
                APFloat = TianHubState.MakeFloat("TianAutoPalletButton", apLabel(),
                    UDim2.new(0.85, 0, 0.45, 0), apToggleViaRegistry, false, nil, true)
            end
        end

        local PalletSection = CreateSection(SurvTab, "AUTO PALLET", false)
        CreateToggle(PalletSection, "Auto Pallet", false, function(v)
            if v then start() else stop() end
            apRefreshFloat()
            ShowToast("Auto Pallet", v and "Enabled — drop instan saat killer beneran masuk area pallet" or "Disabled")
        end)
        CreateToggle(PalletSection, "Auto Pallet Floating Button", false, apSetFloat)
        CreateSlider(PalletSection, "Area Stun", 3, 15, CFG.Distance, " studs", function(v)
            CFG.Distance = math.clamp(tonumber(v) or 8, 3, 15)
        end, 1)

    end)
    if not apOk then logQuiet("[TianHub] auto pallet error: " .. tostring(apErr)) end
end




xpcall(function()
    local function setFlowstateAnim(v)
        local c = LocalPlayer.Character
        if c then c:SetAttribute("Flowstate", v and true or false) end
        if v then
            setConn("Tian_FlowstateAnim", RunService.Heartbeat:Connect(function()
                local ch = LocalPlayer.Character
                if ch and not TianHub_IsKiller(LocalPlayer) and ch:GetAttribute("Flowstate") ~= true then ch:SetAttribute("Flowstate", true) end
            end))
        else
            disconnect("Tian_FlowstateAnim")
        end
    end
    local FlowstateSection = CreateSection(SurvTab, "FAKE PERKS", false)
    CreateToggle(FlowstateSection, "Flowstate No CD", false, function(v) setFlowstateAnim(v) end)

end, function(e) logQuiet("[TianHub] feature block error: " .. tostring(e)) end)

xpcall(function()
    local CollectionService = game:GetService("CollectionService")
    local genv = (getgenv and getgenv()) or _G
    local SV = { UnlimitedVault = false, AutoDodge = false, FastGesture = false }
    genv.TianSV = SV

    local function remote(...)
        local node = ReplicatedStorage
        for _, name in ipairs({ ... }) do node = node and node:FindFirstChild(name) end
        return node
    end
    local function myRoot()
        local c = LocalPlayer.Character
        return c and c:FindFirstChild("HumanoidRootPart")
    end

    local function tagRemover(tagName, connName, enabledFn)
        local removed = setmetatable({}, { __mode = "k" })
        return function(on)
            if on then
                for _, v in ipairs(CollectionService:GetTagged(tagName)) do
                    removed[v] = true
                    CollectionService:RemoveTag(v, tagName)
                end
                setConn(connName, CollectionService:GetInstanceAddedSignal(tagName):Connect(function(inst)
                    if enabledFn() then removed[inst] = true; CollectionService:RemoveTag(inst, tagName) end
                end))
            else
                disconnect(connName)
                -- balikin tag yang tadi dihapus
                for inst in pairs(removed) do
                    if inst.Parent then pcall(function() CollectionService:AddTag(inst, tagName) end) end
                    removed[inst] = nil
                end
            end
        end
    end
    local setUnlimitedVault = tagRemover("Blocked", "Tian_UnlimitedVault", function() return SV.UnlimitedVault end)

    local function triggerCrouch()
        task.spawn(function()
            local c = LocalPlayer.Character
            if not c then return end
            local hum = c:FindFirstChildOfClass("Humanoid")
            local changeAttr = remote("Remotes", "Mechanics", "ChangeAttribute")
            local function pressCrouchBtn()
                pcall(function()
                    local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
                    local mob = pg and (pg:FindFirstChild("Survivor-mob") or pg:FindFirstChild("Survivor"))
                    local ctrl = mob and mob:FindFirstChild("Controls")
                    local btn = ctrl and ctrl:FindFirstChild("crouch")
                    if btn and firesignal then firesignal(btn.MouseButton1Click) end
                end)
            end
            pcall(function() c:SetAttribute("Crouching", true) end)
            if changeAttr then pcall(function() changeAttr:FireServer("Crouchingserver", true) end) end
            local run = remote("Remotes", "Chase", "Runevent")
            if run then pcall(function() run:FireServer(c, false) end) end
            if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Landed) end) end
            pressCrouchBtn()
            local t0 = tick()
            while tick() - t0 < 1.2 do
                if changeAttr then pcall(function() changeAttr:FireServer("Crouchingserver", true) end) end
                task.wait(0.1)
            end
            pcall(function() c:SetAttribute("Crouching", false) end)
            if changeAttr then pcall(function() changeAttr:FireServer("Crouchingserver", false) end) end
            if hum then pcall(function() hum:ChangeState(Enum.HumanoidStateType.Landed) end) end
            pressCrouchBtn()
        end)
    end

    -- TianHub Auto Crouch Dodge: listens for the trigger animation instead of polling tracks.
    local CROUCH_DODGE_ANIMATION_ID = "100014992013740"
    local watchedCharacters = setmetatable({}, { __mode = "k" })
    local watchedAnimators = setmetatable({}, { __mode = "k" })

    local function attachCrouchDodgeAnimator(killerCharacter, animator)
        if not animator or watchedAnimators[animator] then return end
        watchedAnimators[animator] = true
        animator.AnimationPlayed:Connect(function(track)
            if not TianHubState.AutoCrouch then return end
            local animation = track and track.Animation
            local animationId = animation and animation.AnimationId or ""
            if animationId:match("%d+") ~= CROUCH_DODGE_ANIMATION_ID then return end
            local myCharacter = LocalPlayer.Character
            if not myCharacter then return end
            local state = myCharacter:GetAttribute("State")
            if myCharacter:GetAttribute("Knocked") == true
                    or myCharacter:GetAttribute("IsHooked") == true
                    or state == "Downed" or state == "Dead" then return end
            local myRoot = myCharacter:FindFirstChild("HumanoidRootPart")
            local killerRoot = killerCharacter and killerCharacter:FindFirstChild("HumanoidRootPart")
            if myRoot and killerRoot and (myRoot.Position - killerRoot.Position).Magnitude <= 40 then
                triggerCrouch()
            end
        end)
    end

    local function attachCrouchDodgeCharacter(killerCharacter)
        if not killerCharacter or watchedCharacters[killerCharacter] then return end
        watchedCharacters[killerCharacter] = true
        local humanoid = killerCharacter:FindFirstChildOfClass("Humanoid")
            or killerCharacter:WaitForChild("Humanoid", 5)
        if not humanoid then return end
        local animator = humanoid:FindFirstChildOfClass("Animator")
            or humanoid:WaitForChild("Animator", 5)
        if animator then attachCrouchDodgeAnimator(killerCharacter, animator) end
        humanoid.ChildAdded:Connect(function(child)
            if child:IsA("Animator") then attachCrouchDodgeAnimator(killerCharacter, child) end
        end)
    end

    local function watchCrouchDodgePlayer(player)
        if player == LocalPlayer then return end
        local function tryAttach()
            if player.Team and player.Team.Name == "Killer" and player.Character then
                attachCrouchDodgeCharacter(player.Character)
            end
        end
        player.CharacterAdded:Connect(function()
            task.wait(0.2)
            tryAttach()
        end)
        player:GetPropertyChangedSignal("Team"):Connect(tryAttach)
        tryAttach()
    end

    for _, player in ipairs(Players:GetPlayers()) do watchCrouchDodgePlayer(player) end
    setConn("Tian_AutoCrouch_PlayerAdded", Players.PlayerAdded:Connect(watchCrouchDodgePlayer))

    local AntiSlowVaultSection = CreateSection(SurvTab, "ANTI SLOW VAULT", false)
    CreateToggle(AntiSlowVaultSection, "Unlimited Vault", false, function(v)
        SV.UnlimitedVault = v
        setUnlimitedVault(v)
    end)

    -- Fast Gesture dari Tian: rotasi karakter cepat mengikuti arah gerak.
    CreateToggle(AntiSlowVaultSection, "Fast Gesture", false, function(v)
        SV.FastGesture = v
        if v then
            setConn("Tian_FastGesture", RunService.RenderStepped:Connect(function()
                if not SV.FastGesture then return end
                local char = LocalPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                local hum = char and char:FindFirstChildOfClass("Humanoid")
                if not hrp or not hum or hum.Health <= 0 or hum.PlatformStand then return end
                local moveDir = hum.MoveDirection
                local flatDir = Vector3.new(moveDir.X, 0, moveDir.Z)
                if flatDir.Magnitude > 0.05 then
                    hum.AutoRotate = true
                    local targetCFrame = CFrame.lookAt(hrp.Position, hrp.Position + flatDir.Unit)
                    hrp.CFrame = hrp.CFrame:Lerp(targetCFrame, 0.85)
                end
            end))
        else
            disconnect("Tian_FastGesture")
        end
    end)

    local NS = { On = false, Conn = nil, Base = 17, Until = 0 }
    local genvA = (getgenv and getgenv()) or _G
    local AF = genvA.TianAntiFall or { On = false }
    genvA.TianAntiFall = AF
    AF.On = false
    local afConn

    local function afAttach(hum)
        if afConn then afConn:Disconnect(); afConn = nil end
        if not hum then return end
        local fallStart
        afConn = hum.StateChanged:Connect(function(_, new)
            if not AF.On then return end
            if new == Enum.HumanoidStateType.Freefall then
                fallStart = os.clock()
            elseif new == Enum.HumanoidStateType.Landed then
                local fell = fallStart and (os.clock() - fallStart) > 0.3
                fallStart = nil
                if not fell or TianHub_IsKiller(LocalPlayer) then return end

                task.spawn(function()
                    local t0 = os.clock()
                    while AF.On and hum.Parent and os.clock() - t0 < 1.2 do
                        local ch = LocalPlayer.Character
                        if ch and hum.Health > 0 and not (ch:GetAttribute("IsHooked") or ch:GetAttribute("IsCarried"))
                                and hum.WalkSpeed < NS.Base - 0.05 then
                            pcall(function() hum.WalkSpeed = NS.Base end)
                        end
                        RunService.Heartbeat:Wait()
                    end
                end)
            end
        end)
    end
    if hookmetamethod and not genvA.TianFallHooked then
        genvA.TianFallHooked = true
        task.spawn(function()
            local okF, fall = pcall(function()
                return ReplicatedStorage:WaitForChild("Remotes", 10):WaitForChild("Mechanics", 10):WaitForChild("Fall", 10)
            end)
            if not okF or not fall then genvA.TianFallHooked = false; return end
            local old
            old = hookmetamethod(game, "__namecall", function(self, ...)
                local cur = genvA.TianAntiFall
                if cur and cur.On and getnamecallmethod() == "FireServer" and rawequal(self, fall) then
                    return nil
                end
                return old(self, ...)
            end)
        end)
    end
    setConn("Tian_SlowCharAdded", LocalPlayer.CharacterAdded:Connect(function(ch)
        local hum = ch:WaitForChild("Humanoid", 5)
        if AF.On then afAttach(hum) end
    end))

    -- Vault controls: Always Fast Vault remains available.
    -- Keep all vault controls in the single ANTI SLOW VAULT groupbox.
    local VaultSection = AntiSlowVaultSection
    local AlwaysFastVaultState = genv.TianAlwaysFastVaultState or { Enabled = false, V2 = false }
    genv.TianAlwaysFastVaultState = AlwaysFastVaultState
    AlwaysFastVaultState.Enabled = false
    AlwaysFastVaultState.V2 = false
    -- ALWAYS FAST VAULT: kode dari TianHub (Force Fast Vault).
    -- Paksa tier "fast" (tier tercepat bawaan game, 3) di setiap vault lewat SurvivorVault.evaluate;
    -- saat toggle dimatikan, evaluate asli dikembalikan.
    local _svMod, _svOrig = nil, nil
    local function ForceFastVault_Apply(on)
        pcall(function()
            if not _svMod then
                local m = ReplicatedStorage:FindFirstChild("Modules")
                m = m and m:FindFirstChild("Survivors")
                m = m and m:FindFirstChild("SurvivorVault")
                if not m then return end
                _svMod = require(m)
                _svOrig = _svMod.evaluate
            end
            if on then
                _svMod.evaluate = function() return true, "ready", 3 end
            else
                _svMod.evaluate = _svOrig
            end
        end)
    end
    CreateToggle(VaultSection, "Always Fast Vault", false, function(v)
        AlwaysFastVaultState.Enabled = v and true or false
        ForceFastVault_Apply(AlwaysFastVaultState.Enabled)
    end)

    CreateToggle(AntiSlowVaultSection, "Anti Fall Slow", false, function(v)
        AF.On = v
        local ch = LocalPlayer.Character
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if v then
            afAttach(hum)
        else
            if afConn then afConn:Disconnect(); afConn = nil end
        end
    end)

    local DodgeSection = CreateSection(SurvTab, "AUTO DODGE CROUCH", false)
    CreateToggle(DodgeSection, "Auto Dodge Crouch", false, function(v)
        SV.AutoDodge = v
        TianHubState.AutoCrouch = v
    end)

end, function(e) logQuiet("[TianHub] survivor block error: " .. tostring(e)) end)

xpcall(function()

    -- TianHub Fake Perks implementation
    local FakePerksSection = CreateSection(SurvTab, "FAKE PERKS", false)
    CreateToggle(FakePerksSection, "Flowstate", false, function(v)
        if _G.TianHub_FakePerks then _G.TianHub_FakePerks.SetFlowstate(v) end
    end)
    CreateSlider(FakePerksSection, "Perk Cooldown", 0, 180, 10, "s", function(v)
        if _G.TianHub_FakePerks then _G.TianHub_FakePerks.SetCooldown(v) end
    end)

end, function(e) logQuiet("[TianHub] fake perks error: " .. tostring(e)) end)

xpcall(function()
    -- ===== Fake Perk: Quick Recovery (Vault Boost) + Perfect Landing (Fall Boost) =====
    -- Dari TianHub: begitu game mengirim remote VaultEvent / Fall, kecepatan jalan naik sebentar
    -- (Quick Recovery +30% selama 1,5 detik, Perfect Landing +20% selama 1,4 detik).
    -- Cooldown mengikuti slider "Perk Cooldown". Terisolasi, tidak mengubah fitur lain.
    local genv = getgenv()
    if genv.TianHub_FakePerkSpeed and genv.TianHub_FakePerkSpeed.cleanup then
        pcall(genv.TianHub_FakePerkSpeed.cleanup) -- script dijalankan ulang: lepas yang lama
    end

    local LP = game:GetService("Players").LocalPlayer
    local BIND = "TianHub_FakePerkSpeed"
    local VAULT_MULT, VAULT_TIME = 1.30, 1.5
    local FALL_MULT, FALL_TIME = 1.20, 1.4
    local DEFAULT_SPEED, MIN_STAND = 17, 10

    local FP = { vault = false, fall = false }
    local cleaned = false
    local boostUntil, boostMult = 0, 1
    local vaultReadyAt, fallReadyAt, fallLast = 0, 0, 0
    local baseSpeed = DEFAULT_SPEED
    local boosting = false
    local speedConn

    local function getHum()
        local ch = LP.Character
        local hum = ch and ch:FindFirstChildOfClass("Humanoid")
        if hum and hum.Health > 0 then return hum end
        return nil
    end
    local function cooldown()
        local fp = _G.Tian and _G.Tian.FakePerks
        return math.max(0, tonumber(fp and fp.PerkCooldown) or 10)
    end
    local function canUse()
        local ok, k = pcall(TianHub_IsKiller, LP)
        return not (ok and k)
    end

    local function endBoost()
        if not boosting then return end
        boosting = false
        pcall(function() RunService:UnbindFromRenderStep(BIND) end)
        local hum = getHum()
        if hum and hum.WalkSpeed ~= baseSpeed then hum.WalkSpeed = baseSpeed end
    end

    local function startBoost(mult, duration)
        local hum = getHum()
        if not hum then return end
        local now = os.clock()
        if not boosting and hum.WalkSpeed >= MIN_STAND then baseSpeed = hum.WalkSpeed end
        -- boost baru menimpa yang lama kalau lebih kuat; kalau sama/lebih lemah, cukup perpanjang
        if not boosting or mult >= boostMult then boostMult = mult end
        boostUntil = math.max(boostUntil, now + duration)
        if boosting then return end
        boosting = true
        pcall(function() RunService:UnbindFromRenderStep(BIND) end)
        RunService:BindToRenderStep(BIND, Enum.RenderPriority.Last.Value, function()
            if cleaned then return end
            local h = getHum()
            if not h or os.clock() >= boostUntil then
                endBoost()
                return
            end
            local want = baseSpeed * boostMult
            if h.WalkSpeed ~= want then h.WalkSpeed = want end
        end)
    end

    local function triggerVault()
        if cleaned or not FP.vault or not canUse() then return end
        local now = os.clock()
        if now < vaultReadyAt then return end
        vaultReadyAt = now + VAULT_TIME + cooldown()
        startBoost(VAULT_MULT, VAULT_TIME)
    end
    local function triggerFall()
        if cleaned or not FP.fall or not canUse() then return end
        local now = os.clock()
        if now - fallLast < 0.15 or now < fallReadyAt then return end
        fallLast = now
        fallReadyAt = now + FALL_TIME + cooldown()
        startBoost(FALL_MULT, FALL_TIME)
    end

    -- baca remote yang dikirim game sendiri (tanpa mengubah isi / mengirim ulang)
    local token = {}
    token.onFire = function(remote, ...)
        if cleaned or typeof(remote) ~= "Instance" then return end
        local name = remote.Name
        if name == "VaultEvent" and FP.vault then
            local args = { ... }
            local vt = string.lower(tostring(args[5] or ""))
            if (args[5] == nil and args[2] == true) or string.find(vt, "vault", 1, true) or vt == "fast" then
                task.defer(triggerVault)
            end
        elseif name == "Fall" and FP.fall then
            local par = remote.Parent
            if par and par.Name == "Mechanics" then task.defer(triggerFall) end
        end
    end
    token.cleanup = function()
        cleaned = true
        token.onFire = nil
        if speedConn then speedConn:Disconnect(); speedConn = nil end
        endBoost()
    end
    genv.TianHub_FakePerkSpeed = token

    if not genv.TianHub_FakePerkSpeedHooked and type(hookmetamethod) == "function" and type(getnamecallmethod) == "function" then
        genv.TianHub_FakePerkSpeedHooked = true
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            local m = getnamecallmethod()
            if m == "FireServer" or m == "fireServer" then
                local t = genv.TianHub_FakePerkSpeed
                local cb = t and t.onFire
                if cb then pcall(cb, self, ...) end
            end
            return old(self, ...)
        end)
    end

    -- catat kecepatan normal selagi tidak ada boost; reset saat respawn
    local function bindChar(ch)
        if speedConn then speedConn:Disconnect(); speedConn = nil end
        boosting = false
        pcall(function() RunService:UnbindFromRenderStep(BIND) end)
        local hum = ch and ch:WaitForChild("Humanoid", 5)
        if not hum then return end
        if hum.WalkSpeed >= MIN_STAND then baseSpeed = hum.WalkSpeed end
        speedConn = hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
            if not boosting and hum.WalkSpeed >= MIN_STAND then baseSpeed = hum.WalkSpeed end
        end)
    end
    if LP.Character then task.spawn(bindChar, LP.Character) end
    LP.CharacterAdded:Connect(function(ch) if not cleaned then task.spawn(bindChar, ch) end end)

    ------------------------------------------------------------------ UI
    local section = CreateSection(SurvTab, "FAKE PERKS", false)
    CreateToggle(section, "Quick Recovery (Vault Boost)", false, function(v)
        FP.vault = v == true
        if not FP.vault and not FP.fall then endBoost() end
    end)
    CreateToggle(section, "Perfect Landing (Fall Boost)", false, function(v)
        FP.fall = v == true
        if not FP.vault and not FP.fall then endBoost() end
    end)
end, function(e) logQuiet("[TianHub] fake perk speed error: " .. tostring(e)) end)

xpcall(function()
    -- ===== Fake Perk: Snake Step (dari Tian) =====
    -- Jongkok lebih cepat lewat hook _checkConditions di SurvivorAnimationsController, plus atribut speedboost saat jongkok.
    local genv = getgenv()
    if genv.TianHub_SnakeStep then pcall(genv.TianHub_SnakeStep) end -- script dijalankan ulang: lepas hook lama

    local LP = game:GetService("Players").LocalPlayer
    local rs = game:GetService("ReplicatedStorage")
    local alive = true
    local SN = { on = false, mult = 2.1, ctl = nil, mod = nil, orig = nil, wrap = nil }
    local SP = { pct = 38, boost = 0, ch = nil, srv = 1, written = nil, conns = {} }

    local function recheck()
        if SN.ctl then pcall(function() SN.ctl:_checkConditions() end) end
    end

    -- Satu-satunya penulis "speedboost" (Snake Step + Speed Boost, jadi tidak bentrok).
    -- Jongkok + Snake Step = angka Snake Step; selain itu = angka Speed Boost. Nilai server < 1 (slow) tidak ditutup.
    local function spApply(ch)
        if not (ch and (SN.on or SP.boost > 0)) then return end
        local cur = ch:GetAttribute("speedboost")
        if type(cur) ~= "number" then cur = 1 end
        local own = SP.written and math.abs(cur - SP.written) < 1e-6 -- nilai sekarang = tulisan kita sendiri
        if not own then SP.srv = cur end
        local pct
        if SN.on and ch:GetAttribute("Sprinting") ~= true and ch:GetAttribute("Crouching") == true then
            pct = SP.pct
        elseif SP.boost > 0 then
            pct = SP.boost
        end
        if SP.srv < 0.999 then pct = nil end
        if not pct then
            SP.written = nil
            if own then pcall(ch.SetAttribute, ch, "speedboost", SP.srv) end -- balikin ke nilai server
            recheck()
            return
        end
        local want = SP.srv * (1 + pct / 100)
        if own and math.abs(cur - want) < 1e-6 then return end
        SP.written = want
        pcall(ch.SetAttribute, ch, "speedboost", want)
        recheck()
    end
    local function spUnbind(restore)
        for _, c in ipairs(SP.conns) do pcall(function() c:Disconnect() end) end
        SP.conns = {}
        if restore and SP.ch and SP.written then pcall(SP.ch.SetAttribute, SP.ch, "speedboost", SP.srv) end
        SP.written = nil
    end
    local function spBind(ch)
        spUnbind(false)
        SP.ch = ch
        if not ch then return end
        for _, attr in ipairs({ "speedboost", "Sprinting", "Crouching" }) do
            SP.conns[#SP.conns + 1] = ch:GetAttributeChangedSignal(attr):Connect(function() spApply(ch) end)
        end
        spApply(ch)
    end
    -- pasang listener kalau salah satu fitur aktif; kalau dua-duanya mati, balikin nilai server
    local function spRefresh()
        if SN.on or SP.boost > 0 then
            if SP.ch ~= LP.Character or #SP.conns == 0 then spBind(LP.Character) else spApply(SP.ch) end
        else
            spUnbind(true)
        end
    end
    TianHubState.SetSpeedBoost = function(pct)
        SP.boost = pct
        spRefresh()
    end
    local function setSnake(v)
        SN.on = v == true
        if not SN.on and SN.ctl and type(SN.ctl.crouchSpeed) == "number" then SN.ctl.crouchSpeed = 6 end
        spRefresh()
        recheck()
    end
    local charConn = LP.CharacterAdded:Connect(function(ch)
        if SN.on or SP.boost > 0 then task.defer(spBind, ch) end
    end)

    task.spawn(function()
        local ok, mod = pcall(function()
            return require(rs:WaitForChild("Modules", 10):WaitForChild("Survivors", 10):WaitForChild("SurvivorAnimationsController", 10))
        end)
        if not alive then return end
        if not ok or type(mod) ~= "table" or type(mod._checkConditions) ~= "function" then
            SN.failed = true
            if SN.label then SN.label.Text = "Status: ga tersedia" end
            return
        end
        SN.mod, SN.orig = mod, mod._checkConditions
        SN.wrap = function(self, ...)
            SN.ctl = self
            if SN.on and not self.isSlowedFromFall and type(self.crouchSpeed) == "number" then
                self.crouchSpeed = 6 * SN.mult
            end
            return SN.orig(self, ...)
        end
        mod._checkConditions = SN.wrap
        if SN.label then SN.label.Text = "Status: siap" end
    end)

    genv.TianHub_SnakeStep = function()
        alive = false
        SP.boost = 0
        setSnake(false)
        charConn:Disconnect()
        if SN.mod and SN.wrap and SN.mod._checkConditions == SN.wrap then SN.mod._checkConditions = SN.orig end
    end

    local section = CreateSection(SurvTab, "FAKE PERKS", false)
    local status = Instance.new("TextLabel")
    status.Name = "SnakeStepStatus"
    status.BackgroundTransparency = 1
    status.Size = UDim2.new(1, 0, 0, 16)
    status.Font = Enum.Font.Gotham
    status.TextSize = 11
    status.TextXAlignment = Enum.TextXAlignment.Left
    status.TextColor3 = Color3.fromRGB(170, 175, 190)
    status.Text = "Status: " .. (SN.failed and "ga tersedia" or SN.mod and "siap" or "memuat...")
    status.Parent = section
    SN.label = status
    CreateToggle(section, "Snake Step + boost", false, function(v)
        setSnake(v)
    end)
end, function(e) logQuiet("[TianHub] snake step error: " .. tostring(e)) end)


-- ============================================================
--  SPEED BOOST (+2% / +3% / +4%) — lewat atribut "speedboost" (penulisnya ada di blok Snake Step)
--  Hanya satu varian aktif dalam satu waktu.
-- ============================================================
xpcall(function()
    local SpeedSection = CreateSection("Survivor", "SPEED BOOST", false)
    local SB = { Pct = 0 }
    local function applyBoost()
        if TianHubState.SetSpeedBoost then TianHubState.SetSpeedBoost(SB.Pct) end
    end

    local variants = { 2, 3, 4 }
    local function idOf(pct)
        return (("Speed Boost +" .. pct .. "%"):gsub("%s+", "_")):lower()
    end
    for _, pct in ipairs(variants) do
        CreateToggle(SpeedSection, "Speed Boost +" .. pct .. "%", false, function(v)
            if v then
                SB.Pct = pct
                -- matikan varian lain supaya tidak bertumpuk
                for _, other in ipairs(variants) do
                    if other ~= pct then
                        local reg = ToggleRegistry[idOf(other)]
                        if reg and reg.getState() then reg.setState(false, true) end
                    end
                end
            elseif SB.Pct == pct then
                SB.Pct = 0
            end
            applyBoost()
        end)
    end
end, function(e) logQuiet("[TianHub] speed boost error: " .. tostring(e)) end)

xpcall(function()
    local MoonwalkSection = CreateSection("Main", "MOONWALK", false)

    local MW = { latch = false, held = false, rot = false, yaw = nil, t = 0,
        swing = 28, freq = 8, smooth = 14, gui = nil, btn = nil, pos = nil }
    local drag = { input = nil, from = nil, start = nil }
    local touches = {} -- semua jari yang lagi nempel di layar

    local MW_SIZE = 60   -- ukuran tombol
    local MW_ZOOM = 4.2  -- gambar punya pinggiran kosong lebar; kalau gambarnya kegedean, kecilin (1 = tanpa zoom)

    local function otherFinger(main)
        for t in pairs(touches) do
            if t.UserInputState == Enum.UserInputState.End or t.UserInputState == Enum.UserInputState.Cancel then
                touches[t] = nil
            elseif t ~= main then
                return true
            end
        end
        return false
    end

    -- kunci posisi: batalkan geseran dan balikin tombol ke tempat semula
    local function lockDrag()
        drag.locked = true
        if drag.moving and MW.btn then
            MW.btn.Position = drag.origin
            MW.pos = drag.origin
        end
        drag.moving = false
    end

    local function sync()
        local b = MW.btn
        if not b then return end
        local on = MW.latch or MW.held
        local img = b:FindFirstChild("Icon")
        if img then img.ImageTransparency = on and 0 or 0.4 end -- terang = ON, redup = OFF
    end

    local function release()
        drag.input, MW.held = nil, false
        sync()
    end

    local function wrapPi(x) return (x + math.pi) % (2 * math.pi) - math.pi end

    setConn("Tian_Moonwalk", RunService.Heartbeat:Connect(function(dt)
        if MW.held and drag.input and drag.input.UserInputState == Enum.UserInputState.End then release() end
        local active = MW.latch or MW.held
        if not (active or MW.rot) then return end
        local c = LocalPlayer.Character
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        local hrp = c and c:FindFirstChild("HumanoidRootPart")
        if not hum or not hrp or hum.Health <= 0 then MW.yaw = nil return end
        local st = c:GetAttribute("State")
        if active and st ~= "Downed" and st ~= "Dead" then
            if hum.AutoRotate then hum.AutoRotate = false end
            MW.rot = true
            local lv = hrp.CFrame.LookVector
            if not MW.yaw then MW.yaw = math.atan2(-lv.X, -lv.Z) end
            local md = hum.MoveDirection
            if md.Magnitude > 0.1 and not hum.Sit then
                MW.t = MW.t + dt
                local target = math.atan2(md.X, md.Z) -- badan hadap kebalik arah jalan
                MW.yaw = MW.yaw + wrapPi(target - MW.yaw) * (1 - math.exp(-dt * MW.smooth))
                local wob = math.sin(MW.t * MW.freq * 2 * math.pi) * math.rad(MW.swing)
                hrp.CFrame = CFrame.new(hrp.Position) * CFrame.Angles(0, MW.yaw + wob, 0)
            end
        else
            MW.yaw = nil
            if MW.rot then
                MW.rot = false
                hum.AutoRotate = true
            end
        end
    end))

    local function setFloat(on)
        release()
        if MW.gui then MW.gui:Destroy() end
        MW.gui, MW.btn = nil, nil
        if not on then return end
        local parent
        pcall(function() parent = (gethui and gethui()) or game:GetService("CoreGui") end)
        parent = parent or LocalPlayer:WaitForChild("PlayerGui")
        local old = parent:FindFirstChild("TianMoonwalkGui")
        if old then old:Destroy() end
        local g = Instance.new("ScreenGui")
        g.Name, g.ResetOnSpawn, g.IgnoreGuiInset, g.DisplayOrder = "TianMoonwalkGui", false, true, 21
        g.Parent = parent
        local vp = workspace.CurrentCamera.ViewportSize
        local b = Instance.new("TextButton")
        b.Size = UDim2.fromOffset(MW_SIZE, MW_SIZE)
        b.Position = MW.pos or UDim2.fromOffset(math.max(0, vp.X - 104), math.floor(vp.Y * 0.5))
        b.AutoButtonColor, b.Active, b.BorderSizePixel = false, true, 0
        b.Text, b.BackgroundTransparency = "", 1
        local img = Instance.new("ImageLabel")
        img.Name = "Icon"
        img.BackgroundTransparency = 1
        img.AnchorPoint = Vector2.new(0.5, 0.5)
        img.Position = UDim2.fromScale(0.5, 0.5)
        img.Size = UDim2.fromScale(MW_ZOOM, MW_ZOOM)
        img.ScaleType = Enum.ScaleType.Fit
        img.Image = "rbxthumb://type=Asset&id=136104590702388&w=420&h=420"
        img.Parent = b
        b.Parent = g
        MW.gui, MW.btn = g, b
        sync()
        b.InputBegan:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
                if drag.input then return end -- jari kedua gak boleh ambil alih tombol
                drag.input, drag.from, drag.start = i, i.Position, b.AbsolutePosition
                drag.origin = b.Position
                drag.locked = i.UserInputType == Enum.UserInputType.Touch and otherFinger(i)
                drag.moving = false
                MW.held = true
                sync()
            end
        end)
    end

    setConn("Tian_MoonwalkTouches", UserInputService.InputBegan:Connect(function(i)
        if i.UserInputType ~= Enum.UserInputType.Touch then return end
        touches[i] = true
        if drag.input and i ~= drag.input then lockDrag() end
    end))

    setConn("Tian_MoonwalkDrag", UserInputService.InputChanged:Connect(function(i)
        local d = drag.input
        if not d or not MW.btn then return end
        local mouse = d.UserInputType == Enum.UserInputType.MouseButton1 and i.UserInputType == Enum.UserInputType.MouseMovement
        if not (mouse or i == d) then return end
        if drag.locked then return end
        if d.UserInputType == Enum.UserInputType.Touch and otherFinger(d) then lockDrag() return end
        local delta = i.Position - drag.from
        -- geser lebih dari 25px baru tombolnya ikut pindah, biar tahan biasa gak goyang
        if not drag.moving and Vector2.new(delta.X, delta.Y).Magnitude < 25 then return end
        drag.moving = true
        local vp = workspace.CurrentCamera.ViewportSize
        MW.btn.Position = UDim2.fromOffset(
            math.clamp(drag.start.X + delta.X, 0, math.max(0, vp.X - MW_SIZE)),
            math.clamp(drag.start.Y + delta.Y, 0, math.max(0, vp.Y - MW_SIZE)))
        MW.pos = MW.btn.Position
    end))
    setConn("Tian_MoonwalkRelease", UserInputService.InputEnded:Connect(function(i)
        touches[i] = nil
        local d = drag.input
        if d and (i == d or (d.UserInputType == Enum.UserInputType.MouseButton1 and i.UserInputType == Enum.UserInputType.MouseButton1)) then
            release()
        end
    end))

    local function setMoonwalk(v)
        MW.latch = v == true
        sync()
    end
    setConn("Tian_MoonwalkKey", UserInputService.InputBegan:Connect(function(input, gp)
        if gp or input.KeyCode ~= Enum.KeyCode.B then return end
        local reg = ToggleRegistry["moonwalk_v1"] or ToggleRegistry["moonwalk"]
        if reg and reg.setState then reg.setState(not MW.latch, true) else setMoonwalk(not MW.latch) end
    end))

    CreateToggle(MoonwalkSection, "Moonwalk", false, setMoonwalk)
    CreateToggle(MoonwalkSection, "Show Floating Button", false, setFloat)
end, function(e) logQuiet("[TianHub] moonwalk error: " .. tostring(e)) end)


xpcall(function()
    TianHubState.FLASH_SilentAim = TianHubState.FLASH_SilentAim or false
    TianHubState.FLASH_Laser = TianHubState.FLASH_Laser ~= false
    TianHubState.FLASH_TargetPart = TianHubState.FLASH_TargetPart or "Head"
    TianHubState.FLASH_Range = TianHubState.FLASH_Range or 120
    TianHubState.FLASH_Smooth = TianHubState.FLASH_Smooth or 0.35

    local FlashState = { Active = false, LaserBeam = nil, FlashlightPart = nil, Hooked = false }
    local function Flash_GetActivateRemote()
        local r = ReplicatedStorage:FindFirstChild("Remotes")
        local i = r and r:FindFirstChild("Items")
        local f = i and i:FindFirstChild("Flashlight")
        local a = f and f:FindFirstChild("Activate")
        if a and a:IsA("RemoteEvent") then return a end
    end
    local function Flash_GetTargetPart(char)
        if not char then return nil end
        local part = char:FindFirstChild(TianHubState.FLASH_TargetPart or "Head")
        if part and part:IsA("BasePart") then return part end
        return char:FindFirstChild("Head") or char:FindFirstChild("UpperTorso")
            or char:FindFirstChild("Torso") or char:FindFirstChild("HumanoidRootPart")
    end
    local function Flash_GetTarget()
        local myChar = LocalPlayer.Character
        local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
        if not myRoot then return nil end
        local best, bestD = nil, math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character and TianHub_IsKiller(plr) then
                local hum = plr.Character:FindFirstChildOfClass("Humanoid")
                local part = hum and hum.Health > 0 and Flash_GetTargetPart(plr.Character)
                if part then
                    local d = (myRoot.Position - part.Position).Magnitude
                    if d <= (tonumber(TianHubState.FLASH_Range) or 120) and d < bestD then
                        best, bestD = part, d
                    end
                end
            end
        end
        return best
    end
    local function Flash_ClearLaser()
        if FlashState.LaserBeam then
            pcall(function() FlashState.LaserBeam:Destroy() end)
            FlashState.LaserBeam = nil
        end
    end
    local function Flash_UpdateLaser(origin, target)
        if not FlashState.LaserBeam then
            local beam = Instance.new("Part")
            beam.Name = "TianSilentFlashlightLaser"
            beam.Anchored = true
            beam.CanCollide = false
            beam.CanTouch = false
            beam.CanQuery = false
            beam.CastShadow = false
            beam.Material = Enum.Material.Neon
            beam.Color = Color3.fromRGB(255, 255, 255)
            beam.Transparency = 0.35
            beam.Parent = workspace
            FlashState.LaserBeam = beam
        end
        local dist = (target - origin).Magnitude
        if dist < 0.1 then return end
        local beam = FlashState.LaserBeam
        beam.Size = Vector3.new(0.16, 0.16, dist)
        beam.CFrame = CFrame.new((origin + target) / 2, target)
        beam.Transparency = 0.35
    end
    local function Flash_GetOrigin(cam)
        local src = FlashState.FlashlightPart
        if typeof(src) == "Instance" then
            if src:IsA("BasePart") then return src.Position end
            local part = src:FindFirstChildWhichIsA("BasePart", true)
            if part then return part.Position end
        end
        local char = LocalPlayer.Character
        local hand = char and (char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
                or char:FindFirstChild("HumanoidRootPart"))
        if hand and hand:IsA("BasePart") then return hand.Position end
        return cam and cam.CFrame.Position
    end
    local function Flash_Step()
        if not (TianHubState.FLASH_SilentAim and FlashState.Active) then
            if FlashState.LaserBeam then FlashState.LaserBeam.Transparency = 1 end
            return
        end
        local cam = workspace.CurrentCamera
        local target = Flash_GetTarget()
        if not (cam and target) then
            if FlashState.LaserBeam then FlashState.LaserBeam.Transparency = 1 end
            return
        end
        local smooth = math.clamp(tonumber(TianHubState.FLASH_Smooth) or 0.35, 0.05, 1)
        local origin = Flash_GetOrigin(cam)
        if TianHubState.FLASH_Laser and origin then
            pcall(Flash_UpdateLaser, origin, target.Position)
        elseif FlashState.LaserBeam then
            FlashState.LaserBeam.Transparency = 1
        end
        pcall(function()
            cam.CFrame = cam.CFrame:Lerp(CFrame.new(cam.CFrame.Position, target.Position), smooth)
        end)
        pcall(function()
            local char = LocalPlayer.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                root.CFrame = CFrame.new(root.Position, Vector3.new(target.Position.X, root.Position.Y, target.Position.Z))
            end
        end)
    end
    local function Flash_SetActive(active, part)
        FlashState.Active = active and true or false
        FlashState.FlashlightPart = FlashState.Active and part or nil
        if not FlashState.Active and FlashState.LaserBeam then FlashState.LaserBeam.Transparency = 1 end
    end
    local function Flash_InstallHook()
        if FlashState.Hooked or type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then return end
        local remote = Flash_GetActivateRemote()
        if not remote then return end
        local oldNamecall
        oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
            if self == remote and getnamecallmethod() == "FireServer" then
                local args = {...}
                pcall(function() Flash_SetActive(args[2] == true, args[1]) end)
            end
            return oldNamecall(self, ...)
        end)
        FlashState.Hooked = true
    end

    local flashConn
    local function Flash_SetEnabled(v)
        TianHubState.FLASH_SilentAim = v and true or false
        if v then
            if not flashConn then flashConn = RunService.RenderStepped:Connect(function() pcall(Flash_Step) end) end
            task.spawn(function()
                for _ = 1, 20 do
                    pcall(Flash_InstallHook)
                    if FlashState.Hooked then break end
                    task.wait(0.25)
                end
            end)
        else
            if flashConn then flashConn:Disconnect(); flashConn = nil end
            FlashState.Active = false
            FlashState.FlashlightPart = nil
            Flash_ClearLaser()
        end
    end

    local FlashSection = CreateSection(SurvTab, "SILENT FLASHLIGHT", false)
    CreateToggle(FlashSection, "Enable Silent Flashlight", false, Flash_SetEnabled)
    TianHubState.CreateDropdown(FlashSection, "Target Part", {"Head", "UpperTorso", "Torso", "HumanoidRootPart"}, TianHubState.FLASH_TargetPart, function(v)
        TianHubState.FLASH_TargetPart = type(v) == "table" and v[1] or v or "Head"
    end)
    CreateSlider(FlashSection, "Max Range", 20, 250, TianHubState.FLASH_Range, " studs", function(v)
        TianHubState.FLASH_Range = tonumber(v) or 120
    end)
    CreateSlider(FlashSection, "Smoothness", 0.05, 1, TianHubState.FLASH_Smooth, "", function(v)
        TianHubState.FLASH_Smooth = tonumber(v) or 0.35
    end)
    CreateToggle(FlashSection, "Show Laser", TianHubState.FLASH_Laser, function(v)
        TianHubState.FLASH_Laser = v
        if not v then Flash_ClearLaser() end
    end)
end, function(e) logQuiet("[TianHub] silent flashlight error: " .. tostring(e)) end)


-- TianHub ESP UI: player/killer controls first, followed by the ordered object ESP panel.
local VisualESP = CreateSection(VisualTab, "PLAYER ESP", false)

xpcall(function()
    local TianHub_ESP = { Player = false, KillerEnabled = false, PlayerName = false, ShowName = true, ShowDistance = true, ShowHealth = true, Radius = 500,
        KillerColor = Color3.fromRGB(255, 0, 0), SurvivorColor = Color3.fromRGB(0, 255, 255),
        KillerOutline = nil, SurvivorOutline = nil,
        KillerName = false, SurvivorName = false, PlayerShowDistance = true,
        KillerOutlineOn = true, SurvivorOutlineOn = true,
        OutlineOnly = false, OutlineAll = false, SurvivorDistance = 500, FillTransparency = 0.7,
        Status = false, ItemIcon = false, PlatformIcon = false, KillerWarn = false, HookCount = false }

    local function TianHub_AllESPTargets()
        return Players:GetPlayers()
    end

    local function TianHub_ClearPlayerESP()
        for _, plr in ipairs(TianHub_AllESPTargets(true)) do
            local char = plr.Character
            if char then
                for _, objectName in ipairs({"TianHub_PlayerESP", "TianHub_PlayerTag", "TianHub_ItemESP", "PEH", "KEH", "PE_Text", "KE_Text", "KillerWarn"}) do
                    local object = char:FindFirstChild(objectName)
                    if object then object:Destroy() end
                end
            end
        end
    end

    local TianHub_ImageCache = {}
    local function TianHub_GetItemImage(itemName)
        if TianHub_ImageCache[itemName] ~= nil then return TianHub_ImageCache[itemName] or nil end
        local result = nil
        local items = ReplicatedStorage:FindFirstChild("Items")
        local item = items and (items:FindFirstChild(itemName) or items:FindFirstChild(itemName, true))
        if item then
            local rawImage
            pcall(function()
                if item:IsA("Decal") or item:IsA("Texture") then
                    rawImage = item.Texture
                else
                    rawImage = item.Texture or item.Image
                    if not rawImage or rawImage == "" then
                        local texture = item:FindFirstChildWhichIsA("Decal", true) or item:FindFirstChildWhichIsA("Texture", true)
                        if texture then rawImage = texture.Texture end
                    end
                end
            end)
            if rawImage and rawImage ~= "" then
                local assetId = tostring(rawImage):match("(%d+)")
                result = assetId and string.format("rbxthumb://type=Asset&id=%s&w=420&h=420", assetId) or tostring(rawImage)
            end
        end
        TianHub_ImageCache[itemName] = result or false
        return result
    end

    -- TianHub ESP implementation: modern player labels, survivor status, item icon, killer warning and hook count.
    -- TianHub's existing menu framework and unrelated features remain unchanged.

    -- ===== Billboard ESP gaya Tian (fn43): nama putih, [jarak m] / [progres %] berwarna, status, icon item, garis diagonal =====
    local function TianHub_Billboard(parent, name, arg)
        local lineScale = arg.lineScale or 1
        local gui = parent:FindFirstChild(name)
        if not gui then
            gui = Instance.new("BillboardGui")
            gui.Name = name
            gui.Parent = parent
            gui.AlwaysOnTop = true
            gui.Size = UDim2.new(0, 250, 0, 100)
            gui.StudsOffset = Vector3.new(0, arg.offsetY or 0, 0)

            local wrapper = Instance.new("Frame")
            wrapper.Name = "Wrapper"
            wrapper.AutomaticSize = Enum.AutomaticSize.XY
            wrapper.Size = UDim2.new(0, 0, 0, 0)
            wrapper.Position = UDim2.new(0.5, 25 * lineScale, 0.5, -25 * lineScale)
            wrapper.AnchorPoint = Vector2.new(0, 1)
            wrapper.BackgroundTransparency = 1
            wrapper.ZIndex = 2
            wrapper.Parent = gui
            local list = Instance.new("UIListLayout")
            list.FillDirection = Enum.FillDirection.Vertical
            list.VerticalAlignment = Enum.VerticalAlignment.Bottom
            list.HorizontalAlignment = Enum.HorizontalAlignment.Center
            list.Padding = UDim.new(0, 0)
            list.SortOrder = Enum.SortOrder.LayoutOrder
            list.Parent = wrapper

            local st = Instance.new("TextLabel")
            st.Name = "StatusText"
            st.AutomaticSize = Enum.AutomaticSize.X
            st.Size = UDim2.new(0, 0, 0, 10)
            st.BackgroundTransparency = 1
            st.Font = Enum.Font.GothamBold
            st.TextSize = 10
            st.TextColor3 = Color3.fromRGB(255, 255, 255)
            st.TextXAlignment = Enum.TextXAlignment.Center
            st.TextYAlignment = Enum.TextYAlignment.Bottom
            st.ZIndex = 3
            st.LayoutOrder = 1
            st.Parent = wrapper

            local box = Instance.new("Frame")
            box.Name = "Box"
            box.AutomaticSize = Enum.AutomaticSize.X
            box.Size = UDim2.new(0, 0, 0, 16)
            box.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
            box.BackgroundTransparency = 0
            box.BorderSizePixel = 0
            box.ZIndex = 2
            box.LayoutOrder = 2
            box.Parent = wrapper
            Instance.new("UICorner", box).CornerRadius = UDim.new(0, 3)
            local grad = Instance.new("UIGradient")
            grad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0.3),
                NumberSequenceKeypoint.new(0.5, 0.3), NumberSequenceKeypoint.new(0.85, 0.3),
                NumberSequenceKeypoint.new(1, 1),
            })
            grad.Parent = box
            local pad = Instance.new("UIPadding", box)
            pad.PaddingLeft = UDim.new(0, 8)
            pad.PaddingRight = UDim.new(0, 8)
            local row = Instance.new("UIListLayout", box)
            row.FillDirection = Enum.FillDirection.Horizontal
            row.VerticalAlignment = Enum.VerticalAlignment.Center
            row.HorizontalAlignment = Enum.HorizontalAlignment.Center
            row.Padding = UDim.new(0, 4)
            row.SortOrder = Enum.SortOrder.LayoutOrder

            local icon = Instance.new("ImageLabel", box)
            icon.Name = "Icon"
            icon.Size = UDim2.new(0, 12, 0, 12)
            icon.BackgroundTransparency = 1
            icon.ZIndex = 3
            icon.LayoutOrder = 1
            icon.Visible = false
            local txt = Instance.new("TextLabel", box)
            txt.Name = "Text"
            txt.AutomaticSize = Enum.AutomaticSize.X
            txt.Size = UDim2.new(0, 0, 1, 0)
            txt.BackgroundTransparency = 1
            txt.Font = Enum.Font.GothamMedium
            txt.TextSize = 11
            txt.ZIndex = 3
            txt.LayoutOrder = 2
            txt.RichText = true
            txt.TextXAlignment = Enum.TextXAlignment.Center
            txt.TextYAlignment = Enum.TextYAlignment.Center

            local line = Instance.new("Frame")
            line.Name = "Line"
            line.Size = UDim2.new(0, 1, 0, 36 * lineScale)
            line.Position = UDim2.new(0.5, 12 * lineScale, 0.5, -12 * lineScale)
            line.AnchorPoint = Vector2.new(0.5, 0.5)
            line.Rotation = 45
            line.BorderSizePixel = 0
            line.ZIndex = 1
            line.Parent = gui
            local lg = Instance.new("UIGradient")
            lg.Rotation = 90
            lg.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
            lg.Parent = line
        end

        if arg.adornee then
            gui.Adornee = arg.adornee
        elseif not gui.Adornee then
            if parent:IsA("Model") then
                gui.Adornee = parent:FindFirstChild("Head") or parent:FindFirstChild("HumanoidRootPart") or parent.PrimaryPart or parent:FindFirstChildWhichIsA("BasePart")
            else
                gui.Adornee = parent
            end
        end

        local wrapper = gui:FindFirstChild("Wrapper")
        if wrapper then wrapper.Position = UDim2.new(0.5, 25 * lineScale, 0.5, -25 * lineScale) end
        local line = gui:FindFirstChild("Line")
        if line then
            line.Size = UDim2.new(0, 1, 0, 36 * lineScale)
            line.Position = UDim2.new(0.5, 12 * lineScale, 0.5, -12 * lineScale)
            line.BackgroundColor3 = arg.color
        end

        local colorHex = string.format("#%02X%02X%02X", math.floor(arg.color.R * 255 + 0.5), math.floor(arg.color.G * 255 + 0.5), math.floor(arg.color.B * 255 + 0.5))
        local hookTxt = (arg.hookCount and arg.hookCount ~= "") and string.format(" <font color='#FF4444'>[%s]</font>", arg.hookCount) or ""
        local nameTxt = (arg.name and arg.name ~= "") and string.format("<font color='#FFFFFF'>%s</font>", arg.name) or ""
        local tail = ""
        if arg.distance then
            tail = string.format("<font color='%s'>[%dm]</font>", colorHex, arg.distance)
        elseif arg.subtext then
            tail = string.format("<font color='%s'>%s</font>", colorHex, arg.subtext)
        end
        local box = wrapper and wrapper:FindFirstChild("Box")
        if box then
            -- ikon PC / HP digambar sendiri, 12x12 seperti ikon item, tepat di sampingnya
            local pf = box:FindFirstChild("Platform")
            if pf and pf:GetAttribute("Kind") ~= arg.platform then pf:Destroy(); pf = nil end
            if arg.platform and not pf then
                pf = Instance.new("Frame")
                pf.Name = "Platform"
                pf:SetAttribute("Kind", arg.platform)
                pf.Size = UDim2.fromOffset(12, 12)
                pf.BackgroundTransparency = 1
                pf.LayoutOrder = 0
                pf.ZIndex = 3
                local function part(x, y, w, h, hollow)
                    local f = Instance.new("Frame", pf)
                    f.Position = UDim2.fromOffset(x, y)
                    f.Size = UDim2.fromOffset(w, h)
                    f.BorderSizePixel = 0
                    f.ZIndex = 3
                    f.BackgroundColor3 = Color3.new(1, 1, 1)
                    if hollow then
                        f.BackgroundTransparency = 1
                        local st = Instance.new("UIStroke", f)
                        st.Color = Color3.new(1, 1, 1)
                        st.Thickness = 1
                    end
                end
                if arg.platform == "Mobile" then
                    part(3, 1, 6, 10, true)
                    part(5, 9, 2, 1)
                else
                    part(1, 1, 10, 7, true)
                    part(5, 9, 2, 2)
                    part(3, 11, 6, 1)
                end
                pf.Parent = box
            end
            local text = nameTxt .. hookTxt
            if tail ~= "" then text = text .. ((text ~= "") and " " or "") .. tail end
            box.Text.Text = text
            if arg.icon and arg.icon ~= "" then
                box.Icon.Image = arg.icon
                box.Icon.Visible = true
            else
                box.Icon.Visible = false
            end
        end
        local st = wrapper and wrapper:FindFirstChild("StatusText")
        if st then
            if arg.status and arg.status ~= "" then
                st.Text = arg.status
                st.Visible = true
                if arg.status == "Hook" then st.TextColor3 = Color3.fromRGB(255, 50, 50)
                end
            else
                st.Visible = false
            end
        end
        return gui
    end
    _G.TianHub_Billboard = TianHub_Billboard

    -- Status survivor: Hook
    local function TianHub_ESPStatus(character)
        if not character then return nil end
        if character:GetAttribute("IsHooked") or character:GetAttribute("isHooked") or character:GetAttribute("Hooked") then return "Hook" end
        return nil
    end

    local function TianHub_ESPApplyESP(plr, camPos)
        if not plr or plr == LocalPlayer or not plr.Parent then return end
        local char = plr.Character
        local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso") or char:FindFirstChild("UpperTorso"))
        if not char or not root then return end
        local killer = TianHub_IsKiller(plr)
        local enabled = killer and TianHub_ESP.KillerEnabled or (not killer and (TianHub_ESP.Player or TianHub_ESP.HookCount))
        local tagName = killer and "KE_Text" or "PE_Text"
        local highlightName = killer and "KEH" or "PEH"
        -- Pisahkan ESP survivor & killer: buang sisa tag/highlight role lawan (mis. pemain ganti team)
        -- supaya nama tidak tampil dobel.
        for _, staleName in ipairs(killer and {"PE_Text", "PEH"} or {"KE_Text", "KEH"}) do
            local stale = char:FindFirstChild(staleName)
            if stale then stale:Destroy() end
        end
        local color = killer and TianHub_ESP.KillerColor or TianHub_ESP.SurvivorColor
        local distance = (camPos - root.Position).Magnitude
        local maxDistance = TianHub_ESP.SurvivorDistance
        if not enabled or distance > (tonumber(maxDistance) or 500) then
            for _, name in ipairs({tagName, highlightName}) do
                local old = char:FindFirstChild(name)
                if old then old:Destroy() end
            end
            return
        end

        local highlight = char:FindFirstChild(highlightName)
        if not highlight then
            highlight = Instance.new("Highlight")
            highlight.Name = highlightName
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.Parent = char
        end
        highlight.Adornee = char
        highlight.FillColor = color
        highlight.OutlineColor = color
        highlight.FillTransparency = TianHub_ESP.OutlineAll and 1 or (_G.TianHubESPTransparency or TianHub_ESP.FillTransparency)
        highlight.OutlineTransparency = 0.2

        distance = math.floor(distance)
        local status = (not killer and TianHub_ESP.Status) and TianHub_ESPStatus(char) or nil
        local hookCountValue = (not killer and TianHub_ESP.HookCount) and (tonumber(plr:GetAttribute("HookCount")) or 0) or nil
        local hookCount = hookCountValue and (hookCountValue == 1 and "I" or hookCountValue == 2 and "II" or hookCountValue >= 3 and "III" or nil) or nil
        local name = (killer and TianHub_ESP.KillerName or (not killer and TianHub_ESP.PlayerName)) and plr.Name or nil
        if killer and name then
            local selected = plr:GetAttribute("SelectedKiller")
            if not selected then
                local selectedValue = plr:FindFirstChild("SelectedKiller")
                if selectedValue then pcall(function() selected = selectedValue.Value end) end
            end
            if selected and tostring(selected) ~= "" then name = tostring(selected) end
        end
        local itemIcon
        if not killer and TianHub_ESP.ItemIcon then
            local item = plr:GetAttribute("EquippedItem")
            if item and item ~= "" then itemIcon = TianHub_GetItemImage(tostring(item)) end
        end
        local platform
        if TianHub_ESP.PlatformIcon then
            local value = plr:GetAttribute("platform")
            if value and value ~= "" then platform = tostring(value) end
        end
        local showDistance = TianHub_ESP.PlayerShowDistance and distance or nil
        if name or showDistance or hookCount or itemIcon or platform or status then
            TianHub_Billboard(char, tagName, {name=name, distance=showDistance, hookCount=hookCount, status=status, color=color, icon=itemIcon, platform=platform, lineScale = killer and 0.6 or 1})
        else
            local old = char:FindFirstChild(tagName)
            if old then old:Destroy() end
        end
    end

    local function TianHub_ESPKillerWarn()
        local character = LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if not root or not TianHub_ESP.KillerWarn or TianHub_IsKiller(LocalPlayer) then
            local old = root and root:FindFirstChild("KillerWarn")
            if old then old:Destroy() end
            return
        end
        local nearest = math.huge
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and TianHub_IsKiller(plr) and plr.Character then
                local killerRoot = plr.Character:FindFirstChild("HumanoidRootPart")
                if killerRoot then nearest = math.min(nearest, (killerRoot.Position - root.Position).Magnitude) end
            end
        end
        local warn = root:FindFirstChild("KillerWarn")
        if nearest <= 80 then
            if not warn then
                warn = Instance.new("BillboardGui")
                warn.Name = "KillerWarn"
                warn.Size = UDim2.fromOffset(30, 30)
                warn.AlwaysOnTop = true
                warn.StudsOffset = Vector3.new(0, 4, 0)
                warn.Parent = root
                local label = Instance.new("TextLabel")
                label.Name = "WarnText"
                label.Size = UDim2.fromScale(1, 1)
                label.BackgroundTransparency = 1
                label.TextScaled = true
                label.TextStrokeTransparency = 0
                label.Font = Enum.Font.GothamBlack
                label.Parent = warn
            end
            local label = warn:FindFirstChild("WarnText")
            if label then
                label.Text = nearest <= 40 and "!!" or "!"
                label.TextColor3 = nearest <= 40 and Color3.fromRGB(255, 0, 0) or Color3.fromRGB(255, 255, 0)
            end
        elseif warn then warn:Destroy() end
    end

    local function TianHub_RefreshPlayerESPConnection()
        if TianHub_ESP.Player or TianHub_ESP.KillerEnabled or TianHub_ESP.KillerWarn or TianHub_ESP.HookCount then
            if not _G.TianHub_PlayerESP_Running then
                _G.TianHub_PlayerESP_Running = true
                local last = 0
                setConn("TianHub_PlayerESP", RunService.Heartbeat:Connect(function()
                    local now = os.clock()
                    if now - last < 1.0 then return end
                    last = now
                    local camera = workspace.CurrentCamera
                    if not camera then return end
                    local pos = camera.CFrame.Position
                    for _, plr in ipairs(TianHub_AllESPTargets()) do pcall(TianHub_ESPApplyESP, plr, pos) end
                    pcall(TianHub_ESPKillerWarn)
                end))
            end
            -- Color-only FOV pass: update existing labels every rendered frame,
            -- independently of the slower 1-second ESP creation/refresh worker.
            if not _G.TianHub_PlayerESP_FOVColorRunning then
                _G.TianHub_PlayerESP_FOVColorRunning = true
                setConn("TianHub_PlayerESP_FOVColor", RunService.RenderStepped:Connect(function()
                    local target = rawget(_G, "TianHub_SilentVeilFOVTarget")
                    for _, plr in ipairs(TianHub_AllESPTargets()) do
                        if plr ~= LocalPlayer then
                            local char = plr.Character
                            if char then
                                local isKillerPlr = TianHub_IsKiller(plr)
                                local tagName = isKillerPlr and "KE_Text" or "PE_Text"
                                local gui = char:FindFirstChild(tagName)
                                local wrapper = gui and gui:FindFirstChild("Wrapper")
                                local box = wrapper and wrapper:FindFirstChild("Box")
                                local nameLabel = box and box:FindFirstChild("Name")
                                local infoLabel = box and box:FindFirstChild("Info")
                                local inside = target == char
                                if nameLabel then
                                    nameLabel.TextColor3 = inside and Color3.fromRGB(255, 48, 48) or Color3.fromRGB(255, 255, 255)
                                end
                                if infoLabel and infoLabel.RichText then
                                    local distanceColor = (inside or isKillerPlr) and "#FF3030" or "#00FF00"
                                    infoLabel.Text = infoLabel.Text:gsub('(<font color=")[^"]+("%>%[%d+s%]</font>)', '%1' .. distanceColor .. '%2')
                                end
                            end
                        end
                    end
                end))
            end
        else
            disconnect("TianHub_PlayerESP")
            disconnect("TianHub_PlayerESP_FOVColor")
            _G.TianHub_PlayerESP_Running = false
            _G.TianHub_PlayerESP_FOVColorRunning = false
            TianHub_ClearPlayerESP()
        end
    end

    CreateToggle(VisualESP, "Player ESP", true, function(state)
        TianHub_ESP.Player = state
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateToggle(VisualESP, "ESP Name", false, function(v) TianHub_ESP.PlayerName = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Distance", false, function(v) TianHub_ESP.PlayerShowDistance = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Status Survivor", false, function(v) TianHub_ESP.Status = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Item Icon", false, function(v) TianHub_ESP.ItemIcon = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP PC / HP", false, function(v) TianHub_ESP.PlatformIcon = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Hook Count", false, function(v) TianHub_ESP.HookCount = v; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "ESP Killer Warn", false, function(v)
        TianHub_ESP.KillerWarn = v
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateColorPicker(VisualESP, "Player ESP Color", TianHub_ESP.SurvivorColor, function(c) TianHub_ESP.SurvivorColor = c end)
    CreateSlider(VisualESP, "ESP Max Distance", 25, 600, 500, " studs", function(v) TianHub_ESP.SurvivorDistance = tonumber(v) or 500; TianHub_RefreshPlayerESPConnection() end)
    CreateToggle(VisualESP, "Killer ESP", true, function(v)
        TianHub_ESP.KillerEnabled = v
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateToggle(VisualESP, "Killer ESP Name", false, function(v) TianHub_ESP.KillerName = v; TianHub_RefreshPlayerESPConnection() end)
    CreateColorPicker(VisualESP, "Killer ESP Color", TianHub_ESP.KillerColor, function(c) TianHub_ESP.KillerColor = c end)
    -- Apply the requested default-on player and killer ESP immediately at execution.
    if ToggleRegistry["player_esp"] then ToggleRegistry["player_esp"].setState(true, true) end
    if ToggleRegistry["killer_esp"] then ToggleRegistry["killer_esp"].setState(true, true) end
    if ToggleRegistry["esp_distance"] then ToggleRegistry["esp_distance"].setState(false, true) end
    CreateToggle(VisualESP, "Mode Outline ESP", false, function(v)
        TianHub_ESP.OutlineAll = v
        _G.TianHubOutlineAll = v == true   -- berlaku juga untuk generator, hook, gate, pallet, window, SCP, trap
        pcall(function() if _G.TianHubApplyOutlineAll then _G.TianHubApplyOutlineAll() end end)
        TianHub_RefreshPlayerESPConnection()
    end)
    CreateButton(VisualESP, "Refresh All Player ESP", function()
        TianHub_ClearPlayerESP()
        for _, p in ipairs(TianHub_AllESPTargets()) do
            if p ~= LocalPlayer and p.Character then pcall(TianHub_ESPApplyESP, p, workspace.CurrentCamera.CFrame.Position) end
        end
    end)

end, function(e) logQuiet("[TianHub] ESP block error: " .. tostring(e)) end)

local TianHubObjectESPSection = CreateSection(VisualTab, "OBJECT ESP", false)
_G.TianHubESPTransparency = 0.7

-- TianHub Dynamic Map ESP: Generator and Hook scanner/renderer.
-- Only Generator and Hook are replaced here; Gate and all other TianHub ESP remain intact.
xpcall(function()
    local GeneratorESP = { Enabled = false }
    local MapObjectESP = {
        Hook = false, Gate = false, ShowProgress = false, Distance = math.huge,
        GeneratorColor = Color3.fromRGB(255, 255, 0),
        HookColor = Color3.fromRGB(255, 0, 0),
        GateColor = Color3.fromRGB(255, 255, 255),
    }

    local generators, gates = {}, {}
    local objectHighlights = setmetatable({}, { __mode = "k" })
    local generatorLabels = setmetatable({}, { __mode = "k" })
    local scanLast, scanBusy, updateLast = 0, false, 0
    local Bridge
    local SCAN_INTERVAL, UPDATE_INTERVAL = 6, 1.0 -- Lightweight cadence: map scan every 6s; ESP refresh every 1s

    local function valid(obj)
        return obj ~= nil and obj.Parent ~= nil
    end

    local function targetPart(obj)
        if not valid(obj) then return nil end
        if obj:IsA("BasePart") then return obj end
        if obj:IsA("Model") or obj:IsA("Folder") then
            return obj:FindFirstChild("HookPoint", true)
                or (obj:IsA("Model") and obj.PrimaryPart)
                or obj:FindFirstChild("Handle", true)
                or obj:FindFirstChildWhichIsA("BasePart", true)
        end
        return nil
    end

    local function clearHighlight(obj)
        local h = objectHighlights[obj]
        if h then pcall(function() h:Destroy() end) end
        objectHighlights[obj] = nil
        if valid(obj) then
            local old = obj:FindFirstChild("__TianHubObjectOutline")
            if old then pcall(function() old:Destroy() end) end
        end
    end

    -- TianHub highlight behavior, adapted to Outline-only and isolated ownership.
    local function applyOutline(obj, color, fillT, outlineT, holder)
        if not valid(obj) then return end
        local adornee = obj:IsA("Model") and obj or targetPart(obj)
        if not adornee then return end
        local h = objectHighlights[obj]
        if not h or not h.Parent then
            h = Instance.new("Highlight")
            h.Name = "__TianHubObjectOutline"
            h.Adornee = adornee
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            h.Parent = holder or obj
            objectHighlights[obj] = h
        end
        if h.Adornee ~= adornee then h.Adornee = adornee end
        h.Enabled = true
        h.FillColor = color
        h.OutlineColor = color
        h.FillTransparency = (_G.TianHubOutlineAll or MapObjectESP.ShowOutline) and 1 or (fillT or _G.TianHubESPTransparency or 0.7)
        h.OutlineTransparency = outlineT or 0.2
    end

    local function clearGeneratorLabel(obj)
        local gui = generatorLabels[obj]
        if gui then pcall(function() gui:Destroy() end) end
        generatorLabels[obj] = nil
    end

    local function generatorProgress(model)
        -- Prefer authoritative game attributes/values; otherwise count completed
        -- GeneratorPoint parts without inventing a percentage.
        local candidates = {"RepairProgress", "ProgressRepair", "Progress", "Repair"}
        for _, key in ipairs(candidates) do
            local value = model:GetAttribute(key)
            if typeof(value) == "number" then
                return math.clamp(math.floor(value), 0, 100)
            end
        end
        for _, key in ipairs(candidates) do
            local valueObj = model:FindFirstChild(key, true)
            if valueObj and (valueObj:IsA("NumberValue") or valueObj:IsA("IntValue")) then
                return math.clamp(math.floor(valueObj.Value), 0, 100)
            end
        end
        local points, completed = {}, 0
        for _, child in ipairs(model:GetDescendants()) do
            if child:IsA("BasePart") and child.Name:find("GeneratorPoint", 1, true) then
                points[#points + 1] = child
                local done = child:GetAttribute("Completed") == true
                    or child:GetAttribute("Repaired") == true
                local status = child:FindFirstChild("Completed")
                    or child:FindFirstChild("Repaired")
                if status and status:IsA("BoolValue") and status.Value then done = true end
                if done then completed = completed + 1 end
            end
        end
        if #points > 0 then return math.floor((completed / #points) * 100) end
        return 0
    end

    local function updateGeneratorLabel(model, index, progressColor)
        if not valid(model) then return end
        local part = targetPart(model)
        if not part then return end
        local progress = generatorProgress(model)
        local repairing = tonumber(model:GetAttribute("PlayersRepairingCount")) or 0
        local builder = rawget(_G, "TianHub_Billboard")
        if not builder then return end
        local ok, gui = pcall(builder, model, "__TianHubGeneratorProgress", {
            name = "G " .. index,
            subtext = repairing > 0 and string.format("[%d%%] (%d plyr)", progress, repairing) or string.format("[%d%%]", progress),
            color = progressColor or MapObjectESP.GeneratorColor,
            lineScale = 0.2,
            adornee = part,
        })
        if ok and gui then generatorLabels[model] = gui end
    end

    local function removeMissing(oldList, newList, clearLabel)
        local seen = {}
        for _, obj in ipairs(newList) do seen[obj] = true end
        for _, obj in ipairs(oldList) do
            if not seen[obj] then
                clearHighlight(obj)
                if clearLabel then clearGeneratorLabel(obj) end
            end
        end
    end

    local function scanMapObjects()
        if scanBusy then return end
        scanBusy = true
        task.spawn(function()
            local ok, err = pcall(function()
                local map = workspace:FindFirstChild("Map")
                local root = map or workspace
                local descendants = root:GetDescendants()
                local genList, gateList = {}, {}
                local seenGen, seenGate = {}, {}
                -- TianHub object-scanner-style batched scan; refreshes on map changes.
                for i, inst in ipairs(descendants) do
                    if i % 1200 == 0 then task.wait() end
                    local name = inst.Name
                    if name == "Generator" or name == "GeneratorPoint" then
                        -- Match Hook ESP detection: resolve GeneratorPoint parts
                        -- to their owning Generator model, with loose-object fallback.
                        local generatorObject = inst
                        if name == "GeneratorPoint" then
                            local parentModel = inst:FindFirstAncestorWhichIsA("Model")
                            if parentModel and parentModel.Name == "Generator" then
                                generatorObject = parentModel
                            end
                        end

                        local generatorPart = nil
                        if generatorObject:IsA("BasePart") then
                            generatorPart = generatorObject
                        elseif generatorObject:IsA("Model") or generatorObject:IsA("Folder") then
                            generatorPart = generatorObject:FindFirstChild("GeneratorPoint", true)
                                or (generatorObject:IsA("Model") and generatorObject.PrimaryPart)
                                or generatorObject:FindFirstChild("Handle", true)
                                or generatorObject:FindFirstChildWhichIsA("BasePart", true)
                        end

                        if generatorPart and not seenGen[generatorObject] then
                            seenGen[generatorObject] = true
                            genList[#genList + 1] = generatorObject
                        end
                    end
                    if map then
                        local lower = name:lower()
                        if not (lower:find("spot", 1, true) or lower:find("spawn", 1, true)
                                or lower:find("marker", 1, true) or lower:find("point", 1, true)) then
                            local lever = name == "ExitLever" and inst or inst:FindFirstChild("ExitLever", true)
                            if lever and not seenGate[lever] then
                                seenGate[lever] = true
                                gateList[#gateList + 1] = lever
                            end
                        end
                    end
                end

                removeMissing(generators, genList, true)
                removeMissing(gates, gateList, false)
                generators, gates = genList, gateList
                if Bridge then
                    Bridge.Generators, Bridge.Gates = generators, gates
                end
            end)
            if not ok then logQuiet("[TianHub] ESP scan: " .. tostring(err)) end
            scanBusy = false
        end)
    end

    local function clearList(list, clearLabel)
        for _, obj in ipairs(list) do
            clearHighlight(obj)
            if clearLabel then clearGeneratorLabel(obj) end
        end
    end

    -- ===== ESP HOOK (kode SukiHub) =====
    -- Model "Hook" -> Highlight AlwaysOnTop di mesh "Hook.001": isi 0.8, tanpa outline.
    local hookModels = {} -- [model Hook] = Highlight atau false
    do
        local camera = workspace.CurrentCamera or workspace
        local old = camera:FindFirstChild("TianHubHookESP")
        if old then old:Destroy() end
    end
    local function hookFolder()
        local camera = workspace.CurrentCamera or workspace
        local folder = camera:FindFirstChild("TianHubHookESP")
        if not folder then
            folder = Instance.new("Folder")
            folder.Name = "TianHubHookESP"
            folder.Parent = camera
        end
        return folder
    end
    local function removeHook(model)
        if hookModels[model] then hookModels[model]:Destroy() end
        hookModels[model] = nil
    end
    local function classifyHook(inst)
        if inst.Name == "Hook" and inst:IsA("Model") and hookModels[inst] == nil then
            hookModels[inst] = false
        end
    end
    local function styleHook(model)
        if not model:IsDescendantOf(workspace) then removeHook(model); return end
        local highlight = hookModels[model]
        local mesh = model:FindFirstChild("Hook.001", true)
        if not (MapObjectESP.Hook and mesh and mesh:IsA("BasePart")) then
            if highlight then highlight:Destroy(); hookModels[model] = false end
            return
        end
        local folder = hookFolder()
        if not highlight or highlight.Parent ~= folder then
            if highlight then highlight:Destroy() end
            highlight = Instance.new("Highlight")
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.OutlineTransparency = 1
            highlight.FillTransparency = 0.8
            highlight.Parent = folder
            hookModels[model] = highlight
        end
        highlight.Adornee = mesh
        highlight.FillColor = MapObjectESP.HookColor
    end
    setConn("TianHub_HookESP_Added", workspace.DescendantAdded:Connect(classifyHook))
    task.spawn(function()
        for index, inst in ipairs(workspace:GetDescendants()) do
            classifyHook(inst)
            if index % 350 == 0 then task.wait() end
        end
    end)
    local hookLast = 0
    setConn("TianHub_HookESP_Keep", RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if now - hookLast < 0.2 then return end
        hookLast = now
        for model in pairs(hookModels) do pcall(styleHook, model) end
    end))

    Bridge = {
        Generator = GeneratorESP, Map = MapObjectESP,
        ClearObject = function(obj) clearHighlight(obj); clearGeneratorLabel(obj) end,
        ClearHookObject = clearHighlight,
        ClearLabel = clearGeneratorLabel,
        Generators = generators, Hooks = {}, Gates = gates,
    }
    _G.TianHubObjectESPBridge = Bridge

    setConn("TianHub_GeneratorESP", RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if now - updateLast < UPDATE_INTERVAL then return end
        updateLast = now

        local genOn, gateOn = GeneratorESP.Enabled, MapObjectESP.Gate
        local progOn = MapObjectESP.ShowProgress == true -- progress label works even when ESP Generator is off
        if not (genOn or progOn or gateOn) then
            clearList(generators, true)
            clearList(gates, false)
            return
        end

        if now - scanLast >= SCAN_INTERVAL then
            scanLast = now
            scanMapObjects()
        end

        -- TianHub global ESP pass: every discovered object is rendered,
        -- independent of the local player's position or camera distance.
        local function inRange(obj)
            return valid(obj) and targetPart(obj) ~= nil
        end

        local genIndex = 0
        for _, obj in ipairs(generators) do
            if (genOn or progOn) and valid(obj) and inRange(obj) then
                genIndex = genIndex + 1
                local progress = generatorProgress(obj)
                local genColor = progress >= 100 and Color3.fromRGB(0, 255, 0) or MapObjectESP.GeneratorColor
                if genOn then
                    applyOutline(obj, genColor)
                else
                    clearHighlight(obj)
                end
                if progOn then
                    updateGeneratorLabel(obj, genIndex, genColor)
                else
                    clearGeneratorLabel(obj)
                end
            else
                clearHighlight(obj)
                clearGeneratorLabel(obj)
            end
        end

        -- ESP Gate sekarang dirender oleh blok "ESP GATE (Tian)" di bawah; outline gate lama dimatikan.
        for _, obj in ipairs(gates) do clearHighlight(obj) end
    end))

    setConn("TianHub_ESP_MapAdded", workspace.DescendantAdded:Connect(function(inst)
        local n = inst.Name:lower()
        if n == "generator" or n == "generatorpoint" or n == "exitlever" then
            scanLast = 0
        end
    end))
    setConn("TianHub_ESP_MapRemoved", workspace.DescendantRemoving:Connect(function(inst)
        if objectHighlights[inst] then clearHighlight(inst) end
        if generatorLabels[inst] then clearGeneratorLabel(inst) end
        scanLast = 0
    end))
end, function(e) logQuiet("[TianHub] object ESP error: " .. tostring(e)) end)

-- ESP GATE (gaya file jin): Highlight pada MODEL gate paling luar (exitlever / gate / exit / exitgate / escape),
-- isi 0.3 + outline pekat, AlwaysOnTop, tampil dalam 600 stud. Tanpa teks.
-- Dikendalikan toggle "ESP Gate" + "Gate ESP Color" yang sudah ada (Bridge.Map.Gate / GateColor).
xpcall(function()
    local Bridge = _G.TianHubObjectESPBridge
    if not (Bridge and Bridge.Map) then return end

    local GATE_MAX_DIST = 600
    local CachedGate = {}    -- [gate model] = true
    local MutedGameHl = {}   -- [Highlight bawaan game yang kita matikan] = true

    local function isGateInst(inst)
        local n = inst.Name:lower()
        local byName = n == "exitlever" or n == "gate" or n == "exit"
            or n:find("exitgate", 1, true) ~= nil
            or n:find("exit gate", 1, true) ~= nil
            or n:find("escape", 1, true) ~= nil
        if not byName then return false end
        return inst:IsA("Model") or n == "exitlever"
    end
    local function isTopmost(inst)
        local p = inst.Parent
        return not (p and p ~= workspace and isGateInst(p))
    end
    local function inCharacter(inst)
        local p = inst.Parent
        while p and p ~= workspace do
            if Players:GetPlayerFromCharacter(p) then return true end
            p = p.Parent
        end
        return false
    end
    local function cacheGate(inst)
        if CachedGate[inst] then return end
        if isGateInst(inst) and isTopmost(inst) and not inCharacter(inst) then
            CachedGate[inst] = true
        end
    end
    local function clearGate(inst)
        local hl = inst:FindFirstChild("GateHL")
        if hl then hl:Destroy() end
    end
    local function muteGameHighlights(container)
        for _, c in ipairs(container:GetChildren()) do
            if c:IsA("Highlight") and c.Name ~= "GateHL" and c.Enabled then
                MutedGameHl[c] = true
                c.Enabled = false
            end
        end
    end
    local function restoreGameHighlights()
        for hl in pairs(MutedGameHl) do
            if hl and hl.Parent then pcall(function() hl.Enabled = true end) end
            MutedGameHl[hl] = nil
        end
    end
    local function ensureHighlight(gate, color)
        local hl = gate:FindFirstChild("GateHL")
        if not hl then
            hl = Instance.new("Highlight")
            hl.Name = "GateHL"
            hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            hl.Adornee = gate
            hl.Parent = gate
        end
        local fillT = _G.TianHubOutlineAll and 1 or 0.3
        if hl.FillTransparency ~= fillT then hl.FillTransparency = fillT end
        if hl.OutlineTransparency ~= 0 then hl.OutlineTransparency = 0 end
        if hl.FillColor ~= color then hl.FillColor, hl.OutlineColor = color, color end
        return hl
    end

    task.spawn(function()
        local n = 0
        for _, obj in ipairs(workspace:GetDescendants()) do
            pcall(cacheGate, obj)
            n = n + 1
            if n % 400 == 0 then task.wait() end
        end
    end)
    setConn("TianHub_GateESP_Added", workspace.DescendantAdded:Connect(function(obj) pcall(cacheGate, obj) end))
    setConn("TianHub_GateESP_Removed", workspace.DescendantRemoving:Connect(function(obj)
        if CachedGate[obj] then
            pcall(clearGate, obj)
            CachedGate[obj] = nil
        end
    end))

    local last, wasOn = 0, false
    setConn("TianHub_GateESP_Loop", RunService.Heartbeat:Connect(function()
        local now = os.clock()
        if now - last < 0.5 then return end
        last = now
        if Bridge.Map.Gate ~= true then
            if wasOn then
                wasOn = false
                for gate in pairs(CachedGate) do pcall(clearGate, gate) end
                restoreGameHighlights()
            end
            return
        end
        wasOn = true
        local color = Bridge.Map.GateColor or Color3.fromRGB(255, 255, 0)
        local char = LocalPlayer.Character
        local myRoot = char and char:FindFirstChild("HumanoidRootPart")
        for gate in pairs(CachedGate) do
            if gate.Parent and gate:IsDescendantOf(workspace) then
                pcall(function()
                    if not isTopmost(gate) then
                        clearGate(gate)
                        CachedGate[gate] = nil
                        return
                    end
                    local near = true
                    if myRoot then
                        near = (gate:GetPivot().Position - myRoot.Position).Magnitude <= GATE_MAX_DIST
                    end
                    if not near then
                        local old = gate:FindFirstChild("GateHL")
                        if old and old.Enabled then old.Enabled = false end
                        return
                    end
                    muteGameHighlights(gate)
                    local mainPart = gate:FindFirstChild("Main")
                    if mainPart then muteGameHighlights(mainPart) end
                    local lever = gate:FindFirstChild("ExitLever")
                    if lever then
                        muteGameHighlights(lever)
                        local leverMain = lever:FindFirstChild("Main")
                        if leverMain then muteGameHighlights(leverMain) end
                    end
                    local hl = ensureHighlight(gate, color)
                    if not hl.Enabled then hl.Enabled = true end
                end)
            else
                CachedGate[gate] = nil
            end
        end
    end))
end, function(e) logQuiet("[TianHub] gate esp error: " .. tostring(e)) end)

-- TianHub Map Object ESP: Pallet, Window and SCP. Generator ESP remains separate.
xpcall(function()
    local OESP = { Pallet = false, Vault = false, Window = false, SCP = false, Distance = math.huge }
    local COLORS = {
        Pallet = Color3.fromRGB(255, 255, 255),  -- putih
        Window = Color3.fromRGB(0, 150, 255),  -- Tian
        SCP = Color3.fromRGB(150, 0, 255),
    }
    local ESPObjects, CachedSCP, CachedPallet, WindowObjects = {}, {}, {}, {}
    local ESPAnc = setmetatable({}, { __mode = "k" })
    local Workspace = workspace

    local function espFill() return _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7) end
    local function destroySafe(inst)
        if inst and inst.Parent then pcall(function() inst:Destroy() end) end
    end

    -- ===== ESP PALLET + WINDOW (kode TianHub) =====
    -- Pallet : objek bernama "Pallet" / "Palletwrong" di-cache, Highlight AlwaysOnTop dipasang di objek itu
    --          selama masih dalam Object ESP Radius (dicek tiap 0.75 dtk).
    -- Window : model yang punya "VaultTrigger" -> BoxHandleAdornment di part "Bottom" + Highlight di modelnya.
    local function CacheObject(obj)
        if not obj then return end
        local ln = string.lower(obj.Name)
        if string.find(ln, "scp", 1, true) then CachedSCP[obj] = true end
        if obj.Name == "Pallet" or obj.Name == "Palletwrong" then CachedPallet[obj] = true end
    end

    local function RemoveESP(obj)
        if not obj then return end
        local h = ESPObjects[obj]
        if h then
            destroySafe(h)
            ESPObjects[obj] = nil
        end
    end

    local function CreateESP(obj, color)
        if not obj or not obj.Parent then return end
        local h = ESPObjects[obj]
        if h and h.Parent then
            h.FillColor = color
            h.OutlineColor = color
            h.FillTransparency = espFill()
            return
        end
        local hl = Instance.new("Highlight")
        hl.Name = "__TianHubObjectESP__"
        hl.FillColor = color
        hl.OutlineColor = color
        hl.FillTransparency = espFill()
        hl.OutlineTransparency = 0.2
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = obj
        ESPObjects[obj] = hl
        if not ESPAnc[obj] then   -- satu koneksi per objek (bukan tiap kali ESP dibuat ulang)
            ESPAnc[obj] = obj.AncestryChanged:Connect(function(_, parent)
                if not parent then RemoveESP(obj) end
            end)
        end
    end

    local function GetObjectPosition(obj)
        if not obj then return nil end
        if obj:IsA("BasePart") then return obj.Position end
        if obj:IsA("Model") then
            local ok, pivot = pcall(function() return obj:GetPivot().Position end)
            if ok then return pivot end
            local part = obj:FindFirstChildWhichIsA("BasePart", true)
            return part and part.Position or nil
        end
        local part = obj:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position or nil
    end

    local function RemoveWindowESP(model)
        if not model then return end
        local data = WindowObjects[model]
        if data then
            destroySafe(data.highlight)
            destroySafe(data.box)
            if data.bottomPart and data.bottomPart.Parent then
                pcall(function()
                    local original = data.bottomPart:GetAttribute("ESP_OrigTrans")
                    if original ~= nil then
                        data.bottomPart.Transparency = original
                        data.bottomPart:SetAttribute("ESP_OrigTrans", nil)
                    end
                end)
            end
            WindowObjects[model] = nil
        end
    end

    local function HandleWindowObject(child)
        if not OESP.Vault or not child or child.Name ~= "VaultTrigger" then return end
        local model = child.Parent
        if not model or not model:IsA("Model") or WindowObjects[model] then return end

        local bottomPart = model:FindFirstChild("Bottom")
        if not bottomPart or not bottomPart:IsA("BasePart") then
            bottomPart = nil
            local bestSize = 0
            for _, part in ipairs(model:GetChildren()) do
                if part:IsA("BasePart") and part.Name ~= "VaultTrigger" and part.Name ~= "inviswall" and part.Size.Magnitude > bestSize then
                    bestSize = part.Size.Magnitude
                    bottomPart = part
                end
            end
        end
        if not bottomPart then return end

        if bottomPart:GetAttribute("ESP_OrigTrans") == nil then
            bottomPart:SetAttribute("ESP_OrigTrans", bottomPart.Transparency)
        end
        if bottomPart.Transparency > 0.5 then
            bottomPart.Transparency = 0.5
        end

        local box = Instance.new("BoxHandleAdornment")
        box.Name = "TianWindowBox"
        box.Adornee = bottomPart
        box.Size = bottomPart.Size
        box.Color3 = COLORS.Window
        box.Transparency = 0.7
        box.AlwaysOnTop = true
        box.ZIndex = 5
        box.Parent = bottomPart

        local hl = Instance.new("Highlight")
        hl.Name = "TianWindowHighlight"
        hl.Adornee = model
        hl.FillColor = COLORS.Window
        hl.FillTransparency = espFill()
        hl.OutlineColor = COLORS.Window
        hl.OutlineTransparency = 0.2
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.Parent = model

        WindowObjects[model] = { highlight = hl, box = box, bottomPart = bottomPart }
    end

    local windowScanBusy = false
    local function ScanAllWindows()
        if not OESP.Vault or windowScanBusy then return end
        local map = Workspace:FindFirstChild("Map")
        if not map then return end
        windowScanBusy = true
        local n = 0
        for _, obj in ipairs(map:GetDescendants()) do
            if not OESP.Vault then break end
            if obj.Name == "VaultTrigger" then pcall(HandleWindowObject, obj) end
            n = n + 1
            if n % 400 == 0 then task.wait() end   -- jangan bikin frame freeze di map besar
        end
        windowScanBusy = false
    end

    local function UpdateSCPEsp(root)
        if not OESP.SCP then return end
        for obj in pairs(CachedSCP) do
            if obj and obj.Parent then
                local pos = GetObjectPosition(obj)
                if pos and (pos - root.Position).Magnitude <= OESP.Distance then
                    CreateESP(obj, COLORS.SCP)
                else
                    RemoveESP(obj)
                end
            else
                CachedSCP[obj] = nil
                RemoveESP(obj)
            end
        end
    end

    local function UpdatePalletEsp(root)
        if not OESP.Pallet then return end
        for obj in pairs(CachedPallet) do
            if obj and obj.Parent then
                local pos = GetObjectPosition(obj)
                if pos and (pos - root.Position).Magnitude <= OESP.Distance then
                    CreateESP(obj, COLORS.Pallet)
                else
                    RemoveESP(obj)
                end
            else
                CachedPallet[obj] = nil
                RemoveESP(obj)
            end
        end
    end

    local objectCacheReady = false
    local function EnsureObjectCache()
        if objectCacheReady then return end
        objectCacheReady = true
        local descendants = Workspace:GetDescendants()
        for i = 1, #descendants do CacheObject(descendants[i]) end
    end
    Workspace.DescendantAdded:Connect(function(obj)
        if objectCacheReady or OESP.SCP or OESP.Pallet then CacheObject(obj) end
        if obj.Name == "VaultTrigger" and OESP.Vault then
            task.defer(function() HandleWindowObject(obj) end)
        end
    end)
    Workspace.DescendantRemoving:Connect(function(obj)
        CachedSCP[obj] = nil
        CachedPallet[obj] = nil
        RemoveESP(obj)
        if WindowObjects[obj] then RemoveWindowESP(obj) end
    end)

    local elapsed, lastScan = 0, 0
    setConn("TianHub_ObjectESP", RunService.Heartbeat:Connect(function(dt)
        elapsed = elapsed + dt
        if elapsed < 0.75 then return end
        elapsed = 0
        if not (OESP.SCP or OESP.Pallet or OESP.Vault) then return end
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not root then return end
        local now = os.clock()
        if OESP.SCP or OESP.Pallet then EnsureObjectCache() end
        if OESP.Vault and (now - lastScan) >= 10 then   -- window baru / map ganti: scan ulang tiap 10 dtk
            lastScan = now
            task.spawn(ScanAllWindows)
        end
        UpdateSCPEsp(root)
        UpdatePalletEsp(root)
    end))

    local ObjectESPSection = TianHubObjectESPSection
    local Bridge = _G.TianHubObjectESPBridge
    CreateToggle(ObjectESPSection, "ESP Generator", false, function(v)
        Bridge.Generator.Enabled = v
        if not v then
            -- Only the outline is removed; the progress label is controlled by "Show Progress Gen".
            for _, obj in ipairs(Bridge.Generators or {}) do Bridge.ClearHookObject(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "Show Progress Gen", false, function(v)
        Bridge.Map.ShowProgress = v
        if not v then
            -- Existing generator labels are refreshed by the renderer on its next heartbeat.
            for _, obj in ipairs(Bridge.Generators or {}) do Bridge.ClearLabel(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Pallet", false, function(v)
        OESP.Pallet = v
        if v then
            EnsureObjectCache()
        else
            for obj in pairs(CachedPallet) do RemoveESP(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Vault", false, function(v)
        -- Window ESP (kode TianHub).
        OESP.Vault = v
        if v then
            task.spawn(ScanAllWindows)
        else
            for model in pairs(WindowObjects) do RemoveWindowESP(model) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Hook", false, function(v)
        Bridge.Map.Hook = v
        if not v then
            for _, obj in ipairs(Bridge.Hooks or {}) do Bridge.ClearHookObject(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP Gate", false, function(v)
        Bridge.Map.Gate = v
        if not v then
            for _, obj in ipairs(Bridge.Gates or {}) do Bridge.ClearObject(obj) end
        end
    end)
    CreateToggle(ObjectESPSection, "ESP SCP", false, function(v)
        OESP.SCP = v
        if v then EnsureObjectCache() else for obj in pairs(CachedSCP) do RemoveESP(obj) end end
    end)

    -- Bear Trap ESP: independent lightweight scanner, rendered inside the Visual > Object ESP section.
    local BearTrapESP = {
        Enabled = false,
        Color = Color3.fromRGB(180, 120, 255),
        MaxDistance = 500,
        Highlights = setmetatable({}, { __mode = "k" }),
        Generation = 0,
    }

    local function IsBearTrapObject(obj)
        if not obj or not obj.Parent then return false end
        local name = string.lower(obj.Name or "")
        name = name:gsub("[%s_%-]", "")
        return name == "beartrap" or name == "beartrapmodel"
            or name:find("beartrap", 1, true) ~= nil
    end

    local function GetBearTrapAdornee(obj)
        if obj:IsA("BasePart") then return obj end
        if obj:IsA("Model") then
            return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        end
        return obj:FindFirstChildWhichIsA("BasePart", true)
    end

    local function ClearBearTrapESP()
        for obj, highlight in pairs(BearTrapESP.Highlights) do
            if highlight then pcall(function() highlight:Destroy() end) end
            if obj then
                local label = obj:FindFirstChild("__TianHubBearTrapLabel")
                if label then pcall(function() label:Destroy() end) end
            end
            BearTrapESP.Highlights[obj] = nil
        end
    end

    local function ApplyBearTrapESP(obj, root)
        if not IsBearTrapObject(obj) then return end
        local adornee = GetBearTrapAdornee(obj)
        if not adornee or not root then return end
        if (adornee.Position - root.Position).Magnitude > BearTrapESP.MaxDistance then return end
        local h = BearTrapESP.Highlights[obj]
        if not h or not h.Parent then
            h = Instance.new("Highlight")
            h.Name = "TianHub_BearTrap_ESP"
            h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            h.FillTransparency = _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7)
            h.OutlineTransparency = 0.2
            h.Parent = obj
            BearTrapESP.Highlights[obj] = h
        end
        h.Adornee = obj
        h.FillColor = BearTrapESP.Color
        h.OutlineColor = BearTrapESP.Color
        h.Enabled = true

        -- Name label removed by request; keep the Bear Trap Highlight ESP only.
        local label = obj:FindFirstChild("__TianHubBearTrapLabel")
        if label then pcall(function() label:Destroy() end) end
    end

    local function StartBearTrapESP()
        BearTrapESP.Generation += 1
        local generation = BearTrapESP.Generation
        task.spawn(function()
            while BearTrapESP.Enabled and generation == BearTrapESP.Generation do
                local char = LocalPlayer.Character
                local root = char and char:FindFirstChild("HumanoidRootPart")
                if root then
                    for _, obj in ipairs(workspace:GetDescendants()) do
                        if not BearTrapESP.Enabled or generation ~= BearTrapESP.Generation then break end
                        if IsBearTrapObject(obj) then
                            pcall(ApplyBearTrapESP, obj, root)
                        end
                    end
                end
                for obj, h in pairs(BearTrapESP.Highlights) do
                    if not obj or not obj.Parent or not h or not h.Parent then
                        if h then pcall(function() h:Destroy() end) end
                        if obj then
                            local label = obj:FindFirstChild("__TianHubBearTrapLabel")
                            if label then pcall(function() label:Destroy() end) end
                        end
                        BearTrapESP.Highlights[obj] = nil
                    end
                end
                task.wait(2.5)
            end
        end)
    end

    CreateToggle(ObjectESPSection, "ESP Bear Trap", true, function(v)
        BearTrapESP.Enabled = v == true
        if BearTrapESP.Enabled then
            StartBearTrapESP()
        else
            BearTrapESP.Generation += 1
            ClearBearTrapESP()
        end
    end)
    if ToggleRegistry["esp_bear_trap"] then ToggleRegistry["esp_bear_trap"].setState(true, true) end

    -- Gift ESP: highlight kado (objek bernama "Gift"). Toggle ada di OBJECT ESP.
    -- Matiin total dari luar: getgenv().HanxGiftStop()
    -- Roblox hanya merender sekitar 31 Highlight sekaligus, dibagi dengan ESP lain.
    do
        local genv = (type(getgenv) == "function" and getgenv()) or _G
        if genv.HanxGiftStop then pcall(genv.HanxGiftStop) end -- matiin instance lama kalau script di-execute ulang
    end
    local GiftESP = {
        Name = "Gift", Max = 30, Enabled = false,
        Color = Color3.fromRGB(255, 140, 30),
        Gifts = {}, Glows = {}, Labels = {}, Generation = 0, Holder = nil,
    }

    function GiftESP.Matches(obj)
        if obj.Name ~= GiftESP.Name or not (obj:IsA("Model") or obj:IsA("BasePart")) then return false end
        -- lewati bagian di dalam kado lain, dan kado yang sedang dipegang pemain
        local node = obj.Parent
        while node and node ~= workspace do
            if node.Name == GiftESP.Name or node:IsA("Tool") or node:FindFirstChildOfClass("Humanoid") then
                return false
            end
            node = node.Parent
        end
        return true
    end

    function GiftESP.GetHolder()
        if GiftESP.Holder and GiftESP.Holder.Parent then return GiftESP.Holder end
        local parent
        pcall(function() if type(gethui) == "function" then parent = gethui() end end)
        if not parent then pcall(function() parent = game:GetService("CoreGui") end) end
        local f = Instance.new("Folder")
        f.Name = "TianHub_GiftESP"
        if not pcall(function() f.Parent = parent or LocalPlayer:WaitForChild("PlayerGui") end) or not f.Parent then
            f.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end
        GiftESP.Holder = f
        return f
    end

    function GiftESP.PositionOf(obj)
        if obj:IsA("BasePart") then return obj.Position end
        local part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position
    end

    function GiftESP.RemoveGlow(obj)
        local h = GiftESP.Glows[obj]
        if h then
            pcall(function() h:Destroy() end)
            GiftESP.Glows[obj] = nil
        end
        local label = GiftESP.Labels[obj]
        if label then
            pcall(function() label:Destroy() end)
            GiftESP.Labels[obj] = nil
        end
    end

    -- tulisan "[kado]" ukuran 7 di atas kado
    function GiftESP.UpdateLabel(obj)
        local part = obj:IsA("BasePart") and obj or obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
        if not part then return end
        local gui = GiftESP.Labels[obj]
        if not gui or not gui.Parent then
            gui = Instance.new("BillboardGui")
            gui.Name = "TianHub_Gift_Label"
            gui.Size = UDim2.fromOffset(60, 14)
            gui.StudsOffsetWorldSpace = Vector3.new(0, 2, 0)
            gui.AlwaysOnTop = true
            local text = Instance.new("TextLabel")
            text.Name = "Text"
            text.Size = UDim2.fromScale(1, 1)
            text.BackgroundTransparency = 1
            text.Text = "[kado]"
            text.TextSize = 7
            text.Font = Enum.Font.GothamBold
            text.TextColor3 = GiftESP.Color
            text.TextStrokeTransparency = 0.3
            text.Parent = gui
            gui.Parent = GiftESP.GetHolder()
            GiftESP.Labels[obj] = gui
        end
        gui.Adornee = part
    end

    function GiftESP.Refresh()
        local char = LocalPlayer.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local list = {}
        for obj in pairs(GiftESP.Gifts) do
            if not obj.Parent or not GiftESP.Matches(obj) then
                GiftESP.Gifts[obj] = nil
                GiftESP.RemoveGlow(obj)
            else
                local pos = GiftESP.PositionOf(obj)
                if pos then
                    list[#list + 1] = { obj = obj, dist = root and (pos - root.Position).Magnitude or 0 }
                end
            end
        end
        table.sort(list, function(a, b) return a.dist < b.dist end)
        local fillT = _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7)
        for i, e in ipairs(list) do
            if GiftESP.Enabled and i <= GiftESP.Max then
                local h = GiftESP.Glows[e.obj]
                if not h or not h.Parent then
                    h = Instance.new("Highlight")
                    h.Name = "TianHub_Gift_ESP"
                    h.Adornee = e.obj
                    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    h.FillTransparency = fillT
                    h.OutlineTransparency = 0.2
                    h.FillColor = GiftESP.Color
                    h.OutlineColor = GiftESP.Color:Lerp(Color3.new(1, 1, 1), 0.5)
                    h.Parent = GiftESP.GetHolder()
                    GiftESP.Glows[e.obj] = h
                end
                GiftESP.UpdateLabel(e.obj)
            else
                GiftESP.RemoveGlow(e.obj)
            end
        end
    end

    function GiftESP.Scan(gen)
        local i = 0
        for _, d in ipairs(workspace:GetDescendants()) do
            i += 1
            if i % 4000 == 0 then
                task.wait()
                if gen ~= GiftESP.Generation then return end
            end
            if d.Name == GiftESP.Name and GiftESP.Matches(d) then GiftESP.Gifts[d] = true end
        end
    end

    function GiftESP.Stop()
        GiftESP.Generation += 1
        pcall(function() _G.TianConns["TianHub_GiftESP_Added"]:Disconnect() end)
        _G.TianConns["TianHub_GiftESP_Added"] = nil
        for obj in pairs(GiftESP.Glows) do GiftESP.RemoveGlow(obj) end
        table.clear(GiftESP.Gifts)
        if GiftESP.Holder then
            pcall(function() GiftESP.Holder:Destroy() end)
            GiftESP.Holder = nil
        end
    end

    function GiftESP.Start()
        GiftESP.Generation += 1
        local gen = GiftESP.Generation
        setConn("TianHub_GiftESP_Added", workspace.DescendantAdded:Connect(function(d)
            if GiftESP.Enabled and d.Name == GiftESP.Name and GiftESP.Matches(d) then GiftESP.Gifts[d] = true end
        end))
        task.spawn(function()
            local ticks = 20 -- langsung scan di awal
            while GiftESP.Enabled and gen == GiftESP.Generation do
                ticks += 1
                if ticks >= 20 then -- tiap 5 detik: tangkap yang terlewat
                    ticks = 0
                    pcall(GiftESP.Scan, gen)
                end
                pcall(GiftESP.Refresh)
                task.wait(0.25)
            end
        end)
    end

    do
        local genv = (type(getgenv) == "function" and getgenv()) or _G
        genv.HanxGiftStop = function()
            GiftESP.Enabled = false
            GiftESP.Stop()
            local reg = ToggleRegistry["esp_gift"]
            if reg then pcall(function() reg.setState(false, true) end) end
        end
    end

    CreateToggle(ObjectESPSection, "ESP Gift", false, function(v)
        GiftESP.Enabled = v == true
        if GiftESP.Enabled then GiftESP.Start() else GiftESP.Stop() end
    end)

    -- All object ESP color controls are placed together after the toggles.
    CreateColorPicker(ObjectESPSection, "Generator ESP Color", Bridge.Map.GeneratorColor, function(c)
        Bridge.Map.GeneratorColor = c
    end)
    CreateColorPicker(ObjectESPSection, "Pallet ESP Color", COLORS.Pallet, function(c)
        COLORS.Pallet = c
        for obj in pairs(CachedPallet) do
            local h = ESPObjects[obj]
            if h then h.FillColor = c; h.OutlineColor = c end
        end
    end)
    CreateColorPicker(ObjectESPSection, "Vault ESP Color", COLORS.Window, function(c)
        COLORS.Window = c
        for _, data in pairs(WindowObjects) do
            if data.highlight then data.highlight.FillColor = c; data.highlight.OutlineColor = c end
            if data.box then data.box.Color3 = c end
        end
    end)
    CreateColorPicker(ObjectESPSection, "Hook ESP Color", Bridge.Map.HookColor, function(c) Bridge.Map.HookColor = c end)
    CreateColorPicker(ObjectESPSection, "Gate ESP Color", Bridge.Map.GateColor, function(c) Bridge.Map.GateColor = c end)
    CreateColorPicker(ObjectESPSection, "SCP ESP Color", COLORS.SCP, function(c) COLORS.SCP = c end)
    CreateColorPicker(ObjectESPSection, "Bear Trap ESP Color", Color3.fromRGB(180, 120, 255), function(c)
        BearTrapESP.Color = c
        for _, h in pairs(BearTrapESP.Highlights) do
            if h then h.FillColor = c; h.OutlineColor = c end
        end
    end)
    CreateColorPicker(ObjectESPSection, "Gift ESP Color", GiftESP.Color, function(c)
        GiftESP.Color = c
        for _, h in pairs(GiftESP.Glows) do
            if h then
                h.FillColor = c
                h.OutlineColor = c:Lerp(Color3.new(1, 1, 1), 0.5)
            end
        end
        for _, gui in pairs(GiftESP.Labels) do
            local text = gui:FindFirstChild("Text")
            if text then text.TextColor3 = c end
        end
    end)
    CreateSlider(ObjectESPSection, "Object ESP Radius", 10, 1000, 500, " studs", function(v) OESP.Distance = tonumber(v) or 500; Bridge.Map.Distance = OESP.Distance end)
    CreateSlider(ObjectESPSection, "ESP Transparency", 0, 10, 7, " / 10", function(v)
        _G.TianHubESPTransparency = math.clamp((tonumber(v) or 7) / 10, 0, 1)
        Bridge.Map.ShowOutline = false
        local fillT = _G.TianHubOutlineAll and 1 or _G.TianHubESPTransparency
        for _, data in pairs(WindowObjects) do
            if data.highlight then data.highlight.FillTransparency = fillT end
        end
        for _, h in pairs(BearTrapESP.Highlights) do
            if h then h.FillTransparency = fillT end
        end
        for _, h in pairs(ESPObjects) do
            if h then h.FillTransparency = fillT end
        end
        for _, h in pairs(GiftESP.Glows) do
            if h then h.FillTransparency = fillT end
        end
        -- Apply the same Tian opacity to every active TianHub ESP highlight,
        -- including player, generator, gate, pallet, window, hook and traps.
        local ownedEspNames = {
            PEH = true, KEH = true, GEH = true, PalletEH = true,
            HookEH = true, GateHL = true, SCPEH = true,
            TianWindowHighlight = true, __TianHubObjectOutline = true,
            TianHub_BearTrap_ESP = true,
        }
        for _, descendant in ipairs(workspace:GetDescendants()) do
            if descendant:IsA("Highlight") and ownedEspNames[descendant.Name] then
                descendant.FillTransparency = fillT
            end
        end
        -- Player, generator, hook, and map ESP renderers reuse this shared opacity.
    end)

    -- Mode Outline ESP: terapkan ke SEMUA highlight ESP yang sudah ada (player, killer, generator, hook,
    -- gate, pallet, window, SCP, bear trap). Highlight baru otomatis ikut lewat _G.TianHubOutlineAll.
    _G.TianHubApplyOutlineAll = function()
        task.spawn(function()
            local fillT = _G.TianHubOutlineAll and 1 or (_G.TianHubESPTransparency or 0.7)
            for _, h in pairs(GiftESP.Glows) do
                if h then pcall(function() h.FillTransparency = fillT end) end
            end
            local names = {
                PEH = true, KEH = true, GEH = true, PalletEH = true, HookEH = true, GateHL = true,
                SCPEH = true, TianWindowHighlight = true, __TianHubObjectOutline = true,
                TianHub_BearTrap_ESP = true, __TianHubObjectESP__ = true,
            }
            local i = 0
            for _, d in ipairs(workspace:GetDescendants()) do
                i += 1
                if i % 4000 == 0 then task.wait() end
                if d:IsA("Highlight") and names[d.Name] then
                    pcall(function() d.FillTransparency = fillT end)
                end
            end
        end)
    end
end, function(e) logQuiet("[TianHub] object ESP error: " .. tostring(e)) end)

xpcall(function()
    -- TianHub Killer FOV: Line Always, Sensor Range, Always Length.
    -- Kept isolated from the other TianHub systems.
    local KillerFOV = {
        LineEnabled = false,
        SensorEnabled = false,
        AlwaysLength = 50,
        LineObjects = setmetatable({}, { __mode = "k" }),
        SensorObjects = setmetatable({}, { __mode = "k" }),
        Connection = nil,
    }

    local LINE_COLOR = Color3.fromRGB(248, 248, 255)
    local ATTACK_COLOR = Color3.fromRGB(199, 21, 133)
    local ATTACK_ANIMATIONS = {
        [75258958842388] = true,
        [96744338559260] = true,
        [137846825408335] = true,
        [139928639611415] = true,
        [92098503722633] = true,
        [84093948968516] = true,
        [138045669415653] = true,
        [137688077908355] = true,
        [117886494230451] = true,
    }

    local function isKillerCharacter(char)
        local plr = char and Players:GetPlayerFromCharacter(char)
        return plr ~= nil and plr ~= LocalPlayer and TianHub_IsKiller(plr)
    end

    local function getLineColor(char)
        local humanoid = char and char:FindFirstChildOfClass("Humanoid")
        local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
        if not animator then return LINE_COLOR end

        for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
            if track and track.IsPlaying then
                local animationId
                pcall(function()
                    local raw = track.Animation and track.Animation.AnimationId
                    animationId = tonumber(tostring(raw or ""):match("%d+"))
                end)
                if animationId and ATTACK_ANIMATIONS[animationId] then
                    return ATTACK_COLOR
                end
            end
        end
        return LINE_COLOR
    end

    local function destroyLine(char)
        local data = KillerFOV.LineObjects[char]
        if not data then return end
        for _, object in ipairs({
            data.Beam, data.Endpoint, data.EndpointAttachment, data.StartAttachment
        }) do
            if object then pcall(function() object:Destroy() end) end
        end
        KillerFOV.LineObjects[char] = nil
    end

    local function destroySensor(char)
        local parts = KillerFOV.SensorObjects[char]
        if parts then
            for _, part in ipairs(parts) do
                if part then pcall(function() part:Destroy() end) end
            end
        end
        KillerFOV.SensorObjects[char] = nil
    end

    local function cleanupCharacter(char)
        destroyLine(char)
        destroySensor(char)
    end

    local function createLine(char)
        if not char or not char.Parent then return nil end
        local head = char:FindFirstChild("Head")
        if not head then return nil end

        destroyLine(char)

        local endpoint = Instance.new("Part")
        endpoint.Name = "TianHub_KillerFOV_Endpoint"
        endpoint.Anchored = true
        endpoint.CanCollide = false
        endpoint.CanTouch = false
        endpoint.CanQuery = false
        endpoint.CastShadow = false
        endpoint.Shape = Enum.PartType.Ball
        endpoint.Material = Enum.Material.Neon
        endpoint.Color = LINE_COLOR
        endpoint.Transparency = 0.04
        endpoint.Size = Vector3.new(0.26, 0.26, 0.26)
        endpoint.CFrame = CFrame.new(head.Position)
        endpoint.Parent = workspace

        local startAttachment = Instance.new("Attachment")
        startAttachment.Name = "TianHub_KillerFOV_Start"
        startAttachment.Position = Vector3.zero
        startAttachment.Parent = head

        local endpointAttachment = Instance.new("Attachment")
        endpointAttachment.Name = "TianHub_KillerFOV_End"
        endpointAttachment.Position = Vector3.zero
        endpointAttachment.Parent = endpoint

        local beam = Instance.new("Beam")
        beam.Name = "TianHub_KillerFOV_LineAlways"
        beam.Attachment0 = startAttachment
        beam.Attachment1 = endpointAttachment
        beam.FaceCamera = true
        beam.LightEmission = 1
        beam.LightInfluence = 0
        beam.Segments = 1
        beam.Width0 = 0.12
        beam.Width1 = 0.12
        beam.Transparency = NumberSequence.new(0.45)
        beam.Color = ColorSequence.new(LINE_COLOR)
        beam.Parent = endpoint

        local rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.IgnoreWater = true
        local ignore = { char }
        if LocalPlayer.Character and LocalPlayer.Character ~= char then
            table.insert(ignore, LocalPlayer.Character)
        end
        rayParams.FilterDescendantsInstances = ignore

        local data = {
            Beam = beam,
            Endpoint = endpoint,
            StartAttachment = startAttachment,
            EndpointAttachment = endpointAttachment,
            RayParams = rayParams,
            LocalCharacter = LocalPlayer.Character,
            LastRaycast = 0,
            LastLength = nil,
            CurrentLength = KillerFOV.AlwaysLength,
            TargetLength = KillerFOV.AlwaysLength,
        }
        KillerFOV.LineObjects[char] = data
        return data
    end

    local function updateLine(char, dt)
        if not char or not char.Parent then
            destroyLine(char)
            return
        end

        local head = char:FindFirstChild("Head")
        local root = char:FindFirstChild("HumanoidRootPart")
        if not head or not root then
            destroyLine(char)
            return
        end

        local data = KillerFOV.LineObjects[char]
        if not data or not data.Endpoint or not data.Endpoint.Parent
                or not data.Beam or not data.Beam.Parent
                or not data.StartAttachment or not data.StartAttachment.Parent
                or not data.EndpointAttachment or not data.EndpointAttachment.Parent then
            data = createLine(char)
            if not data then return end
        end

        local look = root.CFrame.LookVector
        if look.Magnitude <= 0.001 then return end
        look = look.Unit

        local localCharacter = LocalPlayer.Character
        if data.LocalCharacter ~= localCharacter then
            data.LocalCharacter = localCharacter
            local ignore = { char }
            if localCharacter and localCharacter ~= char then
                table.insert(ignore, localCharacter)
            end
            data.RayParams.FilterDescendantsInstances = ignore
            data.LastRaycast = 0
        end

        local length = math.clamp(tonumber(KillerFOV.AlwaysLength) or 50, 10, 100)
        local targetLength = length
        local now = tick()
        if data.LastRaycast == 0 or now - data.LastRaycast >= 0.055
                or not data.LastLength or math.abs(data.LastLength - length) >= 0.05 then
            local hit = workspace:Raycast(head.Position, look * length, data.RayParams)
            if hit then
                targetLength = math.clamp(hit.Distance - data.Endpoint.Size.X * 0.5, 0.12, length)
            end
            data.LastRaycast = now
            data.LastLength = length
            data.TargetLength = targetLength
        else
            targetLength = data.TargetLength or length
        end

        local currentLength = tonumber(data.CurrentLength) or length
        if typeof(dt) == "number" and dt > 0 then
            local alpha = 1 - math.exp(-18 * math.clamp(dt, 0, 0.1))
            currentLength = currentLength + (targetLength - currentLength) * alpha
            if math.abs(targetLength - currentLength) < 0.015 then
                currentLength = targetLength
            end
        else
            currentLength = targetLength
        end
        data.CurrentLength = currentLength
        data.TargetLength = targetLength

        local color = getLineColor(char)
        data.Beam.Color = ColorSequence.new(color)
        data.Endpoint.Color = color
        data.Endpoint.CFrame = CFrame.new(head.Position + look * currentLength)
        data.StartAttachment.Position = Vector3.zero
        data.EndpointAttachment.Position = Vector3.zero
        data.Beam.Enabled = true
    end

    local function createSensorPart()
        local part = Instance.new("Part")
        part.Name = "TianHub_KillerFOV_SensorRange"
        part.Anchored = true
        part.CanCollide = false
        part.CanTouch = false
        part.CanQuery = false
        part.CastShadow = false
        part.Material = Enum.Material.Neon
        part.Color = LINE_COLOR
        part.Transparency = 0.02
        part.Size = Vector3.new(0.0825, 0.0825, 0.1)
        part.Parent = workspace
        return part
    end

    local function drawSensorSegment(part, fromPosition, toPosition)
        local delta = toPosition - fromPosition
        local length = delta.Magnitude
        if length <= 0.001 then
            part.Transparency = 1
            return
        end
        part.Transparency = 0.05
        part.Size = Vector3.new(0.0825, 0.0825, length)
        part.CFrame = CFrame.lookAt((fromPosition + toPosition) * 0.5, toPosition)
    end

    local function updateSensor(char)
        if not KillerFOV.SensorEnabled or not char or not char.Parent then
            destroySensor(char)
            return
        end

        local root = char:FindFirstChild("HumanoidRootPart")
        if not root then return end

        local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
        if look.Magnitude <= 0.01 then return end
        look = look.Unit
        local right = Vector3.new(-look.Z, 0, look.X)

        local y = root.Position.Y - 3
        local halfWidth, forwardLength, curveDepth = 7.85, 11.5, 3
        local startPoint = Vector3.new(
            root.Position.X + look.X * 0.8, y,
            root.Position.Z + look.Z * 0.8
        )
        local leftEnd = Vector3.new(
            root.Position.X + look.X * forwardLength - right.X * halfWidth, y,
            root.Position.Z + look.Z * forwardLength - right.Z * halfWidth
        )
        local rightEnd = Vector3.new(
            root.Position.X + look.X * forwardLength + right.X * halfWidth, y,
            root.Position.Z + look.Z * forwardLength + right.Z * halfWidth
        )

        local parts = KillerFOV.SensorObjects[char]
        if not parts or #parts ~= 9 then
            destroySensor(char)
            parts = {}
            for i = 1, 9 do parts[i] = createSensorPart() end
            KillerFOV.SensorObjects[char] = parts
        end

        drawSensorSegment(parts[1], startPoint, leftEnd)
        drawSensorSegment(parts[2], startPoint, rightEnd)

        local curvePoints = {}
        for i = 0, 7 do
            local t = i / 7
            local sideOffset = -halfWidth + 2 * halfWidth * t
            local forwardOffset = math.sin(math.pi * t) * curveDepth
            local point = root.Position + look * (forwardLength + forwardOffset) + right * sideOffset
            curvePoints[i + 1] = Vector3.new(point.X, y, point.Z)
        end
        for i = 1, 7 do
            drawSensorSegment(parts[i + 2], curvePoints[i], curvePoints[i + 1])
        end

        for _, part in ipairs(parts) do
            part.Color = LINE_COLOR
            part.Material = Enum.Material.Neon
            part.Transparency = 0.02
        end
    end

    local function refreshKillerObjects()
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                local char = plr.Character
                if TianHub_IsKiller(plr) then
                    if KillerFOV.LineEnabled then updateLine(char) end
                    if KillerFOV.SensorEnabled then updateSensor(char) end
                else
                    cleanupCharacter(char)
                end
            end
        end
        for char in pairs(KillerFOV.LineObjects) do
            if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.LineEnabled then
                destroyLine(char)
            end
        end
        for char in pairs(KillerFOV.SensorObjects) do
            if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.SensorEnabled then
                destroySensor(char)
            end
        end
    end

    local function ensureLoop()
        if KillerFOV.Connection then return end
        KillerFOV.Connection = RunService.RenderStepped:Connect(function(dt)
            if not KillerFOV.LineEnabled and not KillerFOV.SensorEnabled then
                return
            end
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr.Character then
                    local char = plr.Character
                    if TianHub_IsKiller(plr) then
                        if KillerFOV.LineEnabled then
                            pcall(updateLine, char, dt)
                        else
                            destroyLine(char)
                        end
                        if KillerFOV.SensorEnabled then
                            pcall(updateSensor, char)
                        else
                            destroySensor(char)
                        end
                    else
                        cleanupCharacter(char)
                    end
                end
            end
            for char in pairs(KillerFOV.LineObjects) do
                if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.LineEnabled then
                    destroyLine(char)
                end
            end
            for char in pairs(KillerFOV.SensorObjects) do
                if not char or not char.Parent or not isKillerCharacter(char) or not KillerFOV.SensorEnabled then
                    destroySensor(char)
                end
            end
        end)
    end

    local function stopLoopIfIdle()
        if not KillerFOV.LineEnabled and not KillerFOV.SensorEnabled then
            if KillerFOV.Connection then
                KillerFOV.Connection:Disconnect()
                KillerFOV.Connection = nil
            end
            for char in pairs(KillerFOV.LineObjects) do destroyLine(char) end
            for char in pairs(KillerFOV.SensorObjects) do destroySensor(char) end
        end
    end

    local function setLineAlways(enabled)
        KillerFOV.LineEnabled = enabled == true
        if KillerFOV.LineEnabled then
            ensureLoop()
            refreshKillerObjects()
        else
            for char in pairs(KillerFOV.LineObjects) do destroyLine(char) end
            stopLoopIfIdle()
        end
    end

    local function setSensorRange(enabled)
        KillerFOV.SensorEnabled = enabled == true
        if KillerFOV.SensorEnabled then
            ensureLoop()
            refreshKillerObjects()
        else
            for char in pairs(KillerFOV.SensorObjects) do destroySensor(char) end
            stopLoopIfIdle()
        end
    end

    local function setAlwaysLength(value)
        KillerFOV.AlwaysLength = math.clamp(tonumber(value) or 50, 10, 100)
        for char, data in pairs(KillerFOV.LineObjects) do
            if data then
                data.LastRaycast = 0
                data.LastLength = nil
                data.TargetLength = KillerFOV.AlwaysLength
            end
            if char and char.Parent and KillerFOV.LineEnabled then
                pcall(updateLine, char)
            end
        end
    end

    setConn("Tian_KillerFOV_PlayerRemoving", Players.PlayerRemoving:Connect(function(plr)
        if plr.Character then cleanupCharacter(plr.Character) end
        disconnect("Tian_KillerFOV_Char_" .. tostring(plr.UserId))
    end))
    setConn("Tian_KillerFOV_PlayerAdded", Players.PlayerAdded:Connect(function(plr)
        if plr ~= LocalPlayer then
            setConn("Tian_KillerFOV_Char_" .. tostring(plr.UserId), plr.CharacterRemoving:Connect(function(char)
                cleanupCharacter(char)
            end))
        end
    end))
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            setConn("Tian_KillerFOV_Char_" .. tostring(plr.UserId), plr.CharacterRemoving:Connect(function(char)
                cleanupCharacter(char)
            end))
        end
    end

    -- Kontrol Killer FOV mengisi section yang sudah dibuat tepat di bawah Auto Parry.
    CreateToggle(KillerFOVSection, "Killer Tracking", false, setLineAlways)
    CreateToggle(KillerFOVSection, "Threat Detection", false, setSensorRange)
    CreateSlider(KillerFOVSection, "Tracking Distance", 10, 100, 50, " studs", setAlwaysLength)
end, function(e) logQuiet("[TianHub] Killer FOV error: " .. tostring(e)) end)


-- Dua modul visual trajectory yang diminta telah dihapus.

xpcall(function()
    -- Camera Stretch: layar tampak melebar (efek stretched resolution) dengan menskalakan sumbu Y kamera.
    local ST = { On = false, Amount = 0.67 }
    pcall(function() RunService:UnbindFromRenderStep("Tian_CameraStretch") end)
    RunService:BindToRenderStep("Tian_CameraStretch", Enum.RenderPriority.Last.Value + 1, function()
        if not ST.On then return end
        local cam = workspace.CurrentCamera
        if not cam then return end
        cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, 1, 0, 0, 0, ST.Amount, 0, 0, 0, 1)
    end)
    local StretchSection = CreateSection(VisualTab, "CAMERA STRETCH", false)
    CreateToggle(StretchSection, "Camera Stretch", false, function(v) ST.On = v end)
    CreateSlider(StretchSection, "Stretch", 40, 100, 67, " %", function(v) ST.Amount = (tonumber(v) or 67) / 100 end)
end, function(e) logQuiet("[TianHub] camera stretch error: " .. tostring(e)) end)

xpcall(function()
    -- Streamer Mode: sembunyikan nama pemain (nama di atas kepala, leaderboard, chat, ESP, dan info akun di hub).
    local StarterGui = game:GetService("StarterGui")
    TianHubState.Streamer = false
    TianHubState.PlrName = function(p)
        if TianHubState.Streamer then return TianHub_IsKiller(p) and "Killer" or "TIANHUB" end
        return (p.DisplayName ~= "" and p.DisplayName) or p.Name
    end

    local SM = { Hum = {}, Conns = {}, Core = {}, HudConns = {}, Gen = 0 }
    local LOGO = UI.logoAsset or "rbxassetid://134541569123256"

    local function escapePat(str) return (string.gsub(str, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end

    -- Teks yang memuat nama / display name pemain diganti "TIANHUB"; gambar yang memuat UserId pemain
    -- (foto profil) diganti logo Tian. Berjalan lewat event sehingga langsung ikut saat game memperbaruinya.
    local function hookInst(inst)
        if UI.gui and inst:IsDescendantOf(UI.gui) then return end
        if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
            local function apply()
                if not TianHubState.Streamer then return end
                local text = inst.Text
                if text == "" then return end
                local new = text
                for _, pl in ipairs(Players:GetPlayers()) do
                    for _, nm in ipairs({ pl.Name, pl.DisplayName }) do
                        if #nm >= 3 and string.find(new, nm, 1, true) then
                            if inst:GetAttribute("TianOrigText") == nil then inst:SetAttribute("TianOrigText", text) end
                            new = string.gsub(new, escapePat(nm), "TIANHUB")
                        end
                    end
                end
                if new ~= text then inst.Text = new end
            end
            apply()
            SM.HudConns[#SM.HudConns + 1] = inst:GetPropertyChangedSignal("Text"):Connect(apply)
        elseif inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
            local function apply()
                if not TianHubState.Streamer then return end
                local img = inst.Image
                if img == "" or img == LOGO then return end
                local low = string.lower(img)
                local hit = string.find(low, "headshot", 1, true) or string.find(low, "type=avatar", 1, true)
                if not hit then
                    for _, pl in ipairs(Players:GetPlayers()) do
                        if string.find(img, tostring(pl.UserId), 1, true) then hit = true; break end
                    end
                end
                if hit then
                    if inst:GetAttribute("TianOrigImage") == nil then
                        inst:SetAttribute("TianOrigImage", img)
                    end
                    inst.Image = LOGO
                    inst.ImageRectSize = Vector2.new(0, 0)
                    inst.ImageRectOffset = Vector2.new(0, 0)
                end
            end
            apply()
            SM.HudConns[#SM.HudConns + 1] = inst:GetPropertyChangedSignal("Image"):Connect(apply)
        end
    end

    local function startHud(myGen)
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not pg then return end
        SM.HudConns[#SM.HudConns + 1] = pg.DescendantAdded:Connect(function(inst)
            task.defer(function() if TianHubState.Streamer then pcall(hookInst, inst) end end)
        end)
        local list = pg:GetDescendants()
        for i, inst in ipairs(list) do
            if not TianHubState.Streamer or SM.Gen ~= myGen then return end
            pcall(hookInst, inst)
            if i % 200 == 0 then task.wait() end
        end
    end

    local function stopHud()
        for _, c in ipairs(SM.HudConns) do pcall(function() c:Disconnect() end) end
        SM.HudConns = {}
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not pg then return end
        for _, inst in ipairs(pg:GetDescendants()) do
            pcall(function()
                local ot = inst:GetAttribute("TianOrigText")
                if ot ~= nil then inst.Text = ot; inst:SetAttribute("TianOrigText", nil) end
                local oi = inst:GetAttribute("TianOrigImage")
                if oi ~= nil then inst.Image = oi; inst:SetAttribute("TianOrigImage", nil) end
            end)
        end
    end

    local CORE = { Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.Chat }

    local function hideOverhead(char)
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        if SM.Hum[hum] == nil then SM.Hum[hum] = hum.DisplayDistanceType end
        hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    end
    local function hookPlayer(plr)
        if plr.Character then pcall(hideOverhead, plr.Character) end
        SM.Conns[#SM.Conns + 1] = plr.CharacterAdded:Connect(function(c)
            task.wait(0.3)
            if TianHubState.Streamer then pcall(hideOverhead, c) end
        end)
    end

    local function setOn(v)
        TianHubState.Streamer = v
        SM.Gen = SM.Gen + 1
        if v then
            task.spawn(startHud, SM.Gen)
            for _, t in ipairs(CORE) do
                local ok, cur = pcall(function() return StarterGui:GetCoreGuiEnabled(t) end)
                if ok and SM.Core[t] == nil then SM.Core[t] = cur end
                pcall(function() StarterGui:SetCoreGuiEnabled(t, false) end)
            end
            for _, plr in ipairs(Players:GetPlayers()) do hookPlayer(plr) end
            SM.Conns[#SM.Conns + 1] = Players.PlayerAdded:Connect(hookPlayer)
        else
            for _, c in ipairs(SM.Conns) do pcall(function() c:Disconnect() end) end
            SM.Conns = {}
            for hum, orig in pairs(SM.Hum) do pcall(function() hum.DisplayDistanceType = orig end) end
            SM.Hum = {}
            for t, orig in pairs(SM.Core) do pcall(function() StarterGui:SetCoreGuiEnabled(t, orig) end) end
            SM.Core = {}
            stopHud()
        end
        if UI.setStreamer then pcall(UI.setStreamer, v) end
    end

    local StreamSection = CreateSection(VisualTab, "STREAMER MODE", false)
    CreateToggle(StreamSection, "Streamer Mode", false, function(v) setOn(v) end)
end, function(e) logQuiet("[TianHub] streamer mode error: " .. tostring(e)) end)

-- ===== GRAPHICS (dari Tian: Smooth HDR Graphics) =====
xpcall(function()
    local GraphicsSection = CreateSection(VisualTab, "GRAPHICS", false)
    local WorkspaceSvc = game:GetService("Workspace")
    local saved = nil
    local LIGHT_PROPS = {
        "GlobalShadows", "ClockTime", "Brightness", "ExposureCompensation", "OutdoorAmbient", "Ambient",
        "ColorShift_Top", "ColorShift_Bottom", "EnvironmentDiffuseScale", "EnvironmentSpecularScale",
        "FogStart", "FogEnd", "FogColor",
    }
    local function clearHDR()
        for _, n in ipairs({ "HDR_Color", "Estetik_Bloom", "Estetik_SunRays", "Estetik_Atmosphere" }) do
            local o = Lighting:FindFirstChild(n)
            if o then pcall(function() o:Destroy() end) end
        end
    end
    local function setSmoothHDR(on)
        if on then
            if not saved then
                saved = { props = {}, effects = {} }
                for _, p in ipairs(LIGHT_PROPS) do saved.props[p] = Lighting[p] end
                for _, child in ipairs(Lighting:GetChildren()) do
                    if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("SunRaysEffect") then
                        table.insert(saved.effects, child:Clone())
                    end
                end
            end
            Lighting.GlobalShadows = true
            Lighting.ClockTime = 12
            Lighting.Brightness = 3.2
            Lighting.ExposureCompensation = 0.1
            Lighting.OutdoorAmbient = Color3.fromRGB(230, 230, 230)
            Lighting.Ambient = Color3.fromRGB(210, 210, 210)
            Lighting.ColorShift_Top = Color3.fromRGB(255, 255, 255)
            Lighting.ColorShift_Bottom = Color3.fromRGB(255, 255, 255)
            Lighting.EnvironmentDiffuseScale = 1
            Lighting.EnvironmentSpecularScale = 1
            Lighting.FogStart = 50
            Lighting.FogEnd = 500
            Lighting.FogColor = Color3.fromRGB(210, 210, 210)

            for _, child in ipairs(Lighting:GetChildren()) do
                if child:IsA("Atmosphere") or child:IsA("BloomEffect") or child:IsA("SunRaysEffect") then
                    child:Destroy()
                end
            end
            clearHDR()

            local bloom = Instance.new("BloomEffect")
            bloom.Name = "Estetik_Bloom"
            bloom.Intensity = 0.05
            bloom.Size = 24
            bloom.Threshold = 2
            bloom.Parent = Lighting
            local rays = Instance.new("SunRaysEffect")
            rays.Name = "Estetik_SunRays"
            rays.Intensity = 0.04
            rays.Spread = 0.1
            rays.Parent = Lighting
            local atmo = Instance.new("Atmosphere")
            atmo.Name = "Estetik_Atmosphere"
            atmo.Density = 0.45
            atmo.Offset = 0.25
            atmo.Color = Color3.fromRGB(210, 210, 210)
            atmo.Decay = Color3.fromRGB(150, 150, 150)
            atmo.Glare = 0.2
            atmo.Haze = 2.5
            atmo.Parent = Lighting

            for _, d in ipairs(WorkspaceSvc:GetDescendants()) do
                if d:IsA("BasePart") then
                    d.Material = Enum.Material.SmoothPlastic
                    d.Reflectance = 0
                end
            end

            local cc = Instance.new("ColorCorrectionEffect")
            cc.Name = "HDR_Color"
            cc.Saturation = 0.45
            cc.Contrast = 0.15
            cc.Brightness = 0.03
            cc.TintColor = Color3.fromRGB(255, 255, 255)
            cc.Parent = Lighting
        else
            clearHDR()
            if saved then
                for p, v in pairs(saved.props) do pcall(function() Lighting[p] = v end) end
                for _, e in ipairs(saved.effects) do pcall(function() e.Parent = Lighting end) end
                saved = nil
            else
                Lighting.FogEnd = 100000
            end
        end
    end
    CreateToggle(GraphicsSection, "Smooth HDR Graphics", false, function(state)
        pcall(setSmoothHDR, state)
    end)

    -- Unlock FPS (dari Tian)
    local fpsUnlocked = false
    local fpsTarget = "120"
    local function applyFpsCap()
        if not setfpscap then
            ShowToast("Graphics", "Executor kamu tidak mensupport setfpscap!")
            return
        end
        if fpsUnlocked then
            setfpscap(fpsTarget == "Max" and 9999 or (tonumber(fpsTarget) or 120))
        else
            setfpscap(60)
        end
    end
    CreateToggle(GraphicsSection, "Unlock FPS", false, function(state)
        fpsUnlocked = state
        pcall(applyFpsCap)
    end)
    TianHubState.CreateDropdown(GraphicsSection, "Target FPS", { "60", "90", "120", "Max" }, "120", function(v)
        fpsTarget = tostring(type(v) == "table" and v[1] or v)
        if fpsUnlocked then pcall(applyFpsCap) end
    end)
end, function(e) logQuiet("[TianHub] smooth hdr error: " .. tostring(e)) end)

local VisualLighting = CreateSection(VisualTab, "LIGHTING", false)
-- Remove stale post-processing instances left by older TianHub RTX/Graphics builds.
for _, oldEffectName in ipairs({
    "TianHub_RTX_Color", "TianHub_RTX_Bloom", "TianHub_RTX_SunRays", "TianHub_RTX_Atmosphere",
    "TianHub_GraphicsColor", "TianHub_GraphicsBloom", "TianHub_GraphicsSunRays", "TianHub_GraphicsSoftFocus",
}) do
    local oldEffect = Lighting:FindFirstChild(oldEffectName)
    if oldEffect then pcall(function() oldEffect:Destroy() end) end
end
local TianHub_Visual = { Fullbright = false,
    WhiteAmbient = false, AmbientColor = Color3.fromRGB(255, 255, 255), Brightness = 2, Exposure = 0 }
CreateSlider(VisualLighting, "Fullbright Brightness", 0, 10, 2, "", function(value)
    TianHub_Visual.Brightness = math.clamp(tonumber(value) or 2, 0, 10)
end, 1)
local originalLighting = {
    Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime,
    FogStart = Lighting.FogStart, FogEnd = Lighting.FogEnd,
    GlobalShadows = Lighting.GlobalShadows,
    OutdoorAmbient = Lighting.OutdoorAmbient, Ambient = Lighting.Ambient,
    ExposureCompensation = Lighting.ExposureCompensation,
    ColorShift_Top = Lighting.ColorShift_Top, ColorShift_Bottom = Lighting.ColorShift_Bottom,
    FogColor = Lighting.FogColor,
    EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
    EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
}

CreateToggle(VisualLighting, "Fullbright", false, function(state) TianHub_Visual.Fullbright = state end)

-- NO FOG (pola Potato_LowLighting): hanya mengatur Density dan Haze Atmosphere.
do
    local noFogEnabled = false
    local noFogOriginals = setmetatable({}, { __mode = "k" })
    local noFogConnection

    local function noFogSet(instance, property, value)
        local saved = noFogOriginals[instance]
        if not saved then
            saved = {}
            noFogOriginals[instance] = saved
        end
        if saved[property] == nil then
            local ok, original = pcall(function() return instance[property] end)
            if not ok then return end
            saved[property] = original
        end
        pcall(function() instance[property] = value end)
    end

    local function noFogApply(instance)
        if noFogEnabled and instance and instance:IsA("Atmosphere") then
            noFogSet(instance, "Density", 0)
            noFogSet(instance, "Haze", 0)
        end
    end

    local function noFogRestore()
        for instance, properties in pairs(noFogOriginals) do
            for property, original in pairs(properties) do
                pcall(function() instance[property] = original end)
            end
            noFogOriginals[instance] = nil
        end
    end

    local function setNoFog(enabled)
        noFogEnabled = enabled == true
        if noFogConnection then
            noFogConnection:Disconnect()
            noFogConnection = nil
        end
        if not noFogEnabled then
            noFogRestore()
            return
        end
        for _, instance in ipairs(Lighting:GetChildren()) do noFogApply(instance) end
        noFogConnection = Lighting.DescendantAdded:Connect(function(instance)
            if noFogEnabled then task.defer(noFogApply, instance) end
        end)
    end

    CreateToggle(VisualLighting, "No Fog", false, setNoFog)
end


-- POTATO MODE: client-side map optimization with reversible property snapshots.
do
    local potatoEnabled = false
    local potatoOriginals = setmetatable({}, { __mode = "k" })
    local potatoConnections = {}
    local potatoGeneration = 0
    local terrainOriginals = nil

    local function potatoSaveAndSet(instance, property, value)
        local saved = potatoOriginals[instance]
        if not saved then
            saved = {}
            potatoOriginals[instance] = saved
        end
        if saved[property] == nil then
            local ok, original = pcall(function() return instance[property] end)
            if not ok then return end
            saved[property] = original
        end
        pcall(function() instance[property] = value end)
    end

    local function potatoIsCharacterPart(instance)
        local ancestor = instance
        while ancestor and ancestor ~= workspace do
            if ancestor:IsA("Model") and ancestor:FindFirstChildOfClass("Humanoid") then
                return true
            end
            ancestor = ancestor.Parent
        end
        return false
    end

    local function potatoApply(instance)
        if not potatoEnabled or not instance then return end
        if potatoIsCharacterPart(instance) then return end

        -- Reduce expensive map materials, reflections, shadows and texture rendering.
        if instance:IsA("BasePart") then
            potatoSaveAndSet(instance, "Material", Enum.Material.Plastic)
            potatoSaveAndSet(instance, "Reflectance", 0)
            potatoSaveAndSet(instance, "CastShadow", false)
            if instance:IsA("MeshPart") then
                potatoSaveAndSet(instance, "TextureID", "")
            end
        elseif instance:IsA("Decal") or instance:IsA("Texture") then
            potatoSaveAndSet(instance, "Transparency", 1)
        elseif instance:IsA("SpecialMesh") then
            potatoSaveAndSet(instance, "TextureId", "")
        elseif instance:IsA("SurfaceAppearance") then
            potatoSaveAndSet(instance, "ColorMap", "")
            potatoSaveAndSet(instance, "MetalnessMap", "")
            potatoSaveAndSet(instance, "NormalMap", "")
            potatoSaveAndSet(instance, "RoughnessMap", "")
        elseif instance:IsA("ParticleEmitter") or instance:IsA("Trail") or instance:IsA("Beam")
            or instance:IsA("Fire") or instance:IsA("Smoke") or instance:IsA("Sparkles")
            or instance:IsA("Highlight") then
            potatoSaveAndSet(instance, "Enabled", false)
        elseif instance:IsA("PointLight") or instance:IsA("SpotLight") or instance:IsA("SurfaceLight") then
            potatoSaveAndSet(instance, "Shadows", false)
        elseif instance:IsA("PostEffect") then
            potatoSaveAndSet(instance, "Enabled", false)
        elseif instance:IsA("Atmosphere") then
            potatoSaveAndSet(instance, "Density", 0)
            potatoSaveAndSet(instance, "Haze", 0)
            potatoSaveAndSet(instance, "Glare", 0)
        elseif instance:IsA("Clouds") then
            potatoSaveAndSet(instance, "Cover", 0)
            potatoSaveAndSet(instance, "Density", 0)
        end
    end

    local function potatoDisconnectListeners()
        for _, connection in ipairs(potatoConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(potatoConnections)
    end

    local function potatoRestore()
        potatoDisconnectListeners()
        -- Restore even if an instance is temporarily unparented; property writes are protected.
        for instance, properties in pairs(potatoOriginals) do
            for property, original in pairs(properties) do
                pcall(function() instance[property] = original end)
            end
            potatoOriginals[instance] = nil
        end
        if terrainOriginals then
            local terrain = terrainOriginals.Instance
            if terrain then
                pcall(function() terrain.Decoration = terrainOriginals.Decoration end)
                pcall(function() terrain.WaterWaveSize = terrainOriginals.WaterWaveSize end)
                pcall(function() terrain.WaterWaveSpeed = terrainOriginals.WaterWaveSpeed end)
            end
            terrainOriginals = nil
        end
    end

    local function potatoScan(container, generation)
        task.spawn(function()
            local descendants = container:GetDescendants()
            for index, instance in ipairs(descendants) do
                if not potatoEnabled or generation ~= potatoGeneration then return end
                potatoApply(instance)
                -- Spread work over frames to avoid a large one-frame hitch on big maps.
                if index % 220 == 0 then task.wait() end
            end
        end)
    end

    local function setPotatoMode(enabled)
        enabled = enabled == true
        if potatoEnabled == enabled then return end
        potatoEnabled = enabled
        potatoGeneration = potatoGeneration + 1
        local generation = potatoGeneration

        -- Always clear old listeners before starting another pass (including repeated ON).
        potatoDisconnectListeners()
        if not potatoEnabled then
            potatoRestore()
            return
        end

        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            local okDecoration, decoration = pcall(function() return terrain.Decoration end)
            local okWaveSize, waveSize = pcall(function() return terrain.WaterWaveSize end)
            local okWaveSpeed, waveSpeed = pcall(function() return terrain.WaterWaveSpeed end)
            terrainOriginals = {
                Instance = terrain,
                Decoration = okDecoration and decoration or nil,
                WaterWaveSize = okWaveSize and waveSize or nil,
                WaterWaveSpeed = okWaveSpeed and waveSpeed or nil,
            }
            pcall(function() terrain.Decoration = false end)
            pcall(function() terrain.WaterWaveSize = 0 end)
            pcall(function() terrain.WaterWaveSpeed = 0 end)
        end

        -- Watch both world and Lighting so streamed-in/newly-created map content is optimized too.
        table.insert(potatoConnections, workspace.DescendantAdded:Connect(function(instance)
            if potatoEnabled then task.defer(potatoApply, instance) end
        end))
        table.insert(potatoConnections, Lighting.DescendantAdded:Connect(function(instance)
            if potatoEnabled then task.defer(potatoApply, instance) end
        end))

        potatoScan(workspace, generation)
        potatoScan(Lighting, generation)
    end

    CreateToggle(VisualLighting, "Potato Mode", false, setPotatoMode)
end

-- REMOVE EFEK CUACA / GENERATOR + OPTIMASI HP
-- Cuma nyentuh efek (partikel, trail, post effect, rumput terrain). Part map, warna,
-- material, tekstur, ESP/Chams (Highlight, Billboard) dan karakter ga diubah.
-- Tanpa loop: scan sekali pas toggle berubah, sisanya dari DescendantAdded.
;(function()
    local Lighting = game:GetService("Lighting")
    local opt = { snow = false, rain = false, leaf = false, gen = false, color = false, reduce = false, mobile = false }
    local originals = setmetatable({}, { __mode = "k" })
    local colorConns = setmetatable({}, { __mode = "k" })
    local generation = 0
    local terrainSaved

    local function save(obj, prop, value)
        local saved = originals[obj]
        if not saved then saved = {}; originals[obj] = saved end
        if saved[prop] == nil then
            local ok, old = pcall(function() return obj[prop] end)
            if not ok then return end
            saved[prop] = old
        end
        pcall(function() obj[prop] = value end)
    end

    -- cek nama objek + 4 induknya, dipecah per kata ("SnowFX" -> "snow fx")
    local function classify(obj)
        local snow, rain, leaf, gen, mine = false, false, false, false, false
        local node, depth = obj, 0
        while node and node ~= workspace and node ~= game and depth < 5 do
            local raw = node.Name
            if raw:sub(1, 4):lower() == "tian" then mine = true end
            local words = raw:gsub("(%l)(%u)", "%1 %2"):lower()
            for w in words:gmatch("%a+") do
                if w:sub(1, 4) == "snow" then snow = true end
                if w:sub(1, 4) == "rain" and w:sub(1, 7) ~= "rainbow" then rain = true end
                if w:sub(1, 4) == "leaf" or w:sub(1, 6) == "leaves" then leaf = true end
                if w:sub(1, 9) == "generator" or w == "gen" then gen = true end
            end
            node, depth = node.Parent, depth + 1
        end
        return snow, rain, leaf, gen, mine
    end

    local function inCharacter(obj)
        local node = obj.Parent
        while node and node ~= workspace do
            if node:IsA("Model") and node:FindFirstChildOfClass("Humanoid") then return true end
            node = node.Parent
        end
        return false
    end

    local function keepColor(cc)
        local function fix()
            if opt.color and cc.Saturation < 0 then save(cc, "Saturation", 0) end
        end
        fix()
        if not colorConns[cc] then
            colorConns[cc] = cc:GetPropertyChangedSignal("Saturation"):Connect(fix)
        end
    end

    local function apply(obj)
        if obj:IsA("ColorCorrectionEffect") then
            if opt.color then keepColor(obj) end
            return
        end
        if obj:IsA("BloomEffect") or obj:IsA("SunRaysEffect") or obj:IsA("DepthOfFieldEffect") then
            if opt.mobile then save(obj, "Enabled", false) end
            return
        end
        if obj:IsA("Explosion") then
            if opt.gen then save(obj, "Visible", false) end
            return
        end
        local particle = obj:IsA("ParticleEmitter")
        if not (particle or obj:IsA("Trail") or obj:IsA("Smoke") or obj:IsA("Fire")
            or obj:IsA("Sparkles") or obj:IsA("Beam")) then
            return
        end
        local snow, rain, leaf, gen, mine = classify(obj)
        if mine then return end -- efek buatan TianHub dibiarin
        local hit = (opt.snow and snow) or (opt.rain and rain) or (opt.leaf and leaf) or (opt.gen and gen)
        if not hit and (opt.reduce or opt.mobile) and not obj:IsA("Beam") then
            hit = not inCharacter(obj)
        end
        if hit then
            save(obj, "Enabled", false)
            -- Lifetime 0 = partikel yang dipanggil lewat :Emit() juga ga muncul
            if particle then save(obj, "Lifetime", NumberRange.new(0)) end
        end
    end

    local function restore()
        for cc, conn in pairs(colorConns) do
            conn:Disconnect()
            colorConns[cc] = nil
        end
        for obj, props in pairs(originals) do
            for prop, old in pairs(props) do
                pcall(function() obj[prop] = old end)
            end
            originals[obj] = nil
        end
        if terrainSaved then
            local t = terrainSaved
            pcall(function() t.obj.Decoration = t.deco end)
            pcall(function() t.obj.WaterWaveSize = t.size end)
            pcall(function() t.obj.WaterWaveSpeed = t.speed end)
            terrainSaved = nil
        end
    end

    local function refresh()
        generation = generation + 1
        local gen = generation
        restore()
        local any = false
        for _, on in pairs(opt) do any = any or on end

        local function watch(obj)
            task.defer(function()
                if gen == generation then pcall(apply, obj) end
            end)
        end
        setConn("Tian_FxWorld", any and workspace.DescendantAdded:Connect(watch) or nil)
        setConn("Tian_FxLighting", any and Lighting.DescendantAdded:Connect(watch) or nil)
        if not any then return end

        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if opt.mobile and terrain then
            local t = { obj = terrain }
            pcall(function() t.deco = terrain.Decoration end)
            pcall(function() t.size = terrain.WaterWaveSize end)
            pcall(function() t.speed = terrain.WaterWaveSpeed end)
            terrainSaved = t
            pcall(function() terrain.Decoration = false end)
            pcall(function() terrain.WaterWaveSize = 0 end)
            pcall(function() terrain.WaterWaveSpeed = 0 end)
        end

        task.spawn(function()
            for _, container in ipairs({ Lighting, workspace }) do
                for i, obj in ipairs(container:GetDescendants()) do
                    if gen ~= generation then return end
                    pcall(apply, obj)
                    if i % 300 == 0 then task.wait() end -- dicicil biar ga nge-freeze
                end
            end
        end)
    end

    CreateToggle(VisualLighting, "Remove Effects (FPS Boost)", false, function(v)
        local on = v == true
        if opt.mobile == on then return end
        for key in pairs(opt) do opt[key] = on end
        refresh()
    end)
end)()

-- HD MODE v3: tampilan HD sama seperti v2, tapi FPS jauh lebih ringan.
--  * Tetap: tekstur High, detail mesh Level04, Material 2022, blur/DOF mati, haze/glare/kabut dihapus, shadow aktif, efek penajam
--  * Beda dari v2: RenderFidelity Precise + LOD Disabled HANYA untuk objek DEKAT kamera (HD_NEAR stud).
--    Objek jauh balik ke setting asli game (jauh = kecil di layar, jadi tidak kelihatan bedanya, tapi jauh lebih ringan).
--  * QualityLevel tidak dipaksa ke maksimum (Level21 yang bikin FPS jatuh), pakai HD_QUALITY.
--  * Tidak ada lagi task.defer per part baru; part baru masuk antrian dan diproses bertahap dengan batas waktu per frame.
-- Semua nilai asli disimpan dan dipulihkan saat dimatikan.
do
    -- Atur di sini kalau mau: makin besar angka = makin HD tapi makin berat.
    local HD_NEAR = 90                           -- objek dalam jarak ini dapat detail penuh
    local HD_FAR = 120                           -- objek di luar jarak ini balik normal (selisih = anti kedip)
    local HD_QUALITY = Enum.QualityLevel.Level10 -- naikkan ke Level21 kalau FPS kuat, turunkan kalau masih berat
    local HD_BUDGET = 0.001                      -- detik maks per frame untuk update jarak

    local hdEnabled = false
    local hdGeneration = 0
    local hdSaved = setmetatable({}, { __mode = "k" })
    local hdGuarded = setmetatable({}, { __mode = "k" })
    local hdConns = {}
    local hdRenderOriginal = nil
    local hdSharpen = nil
    local hdTracked = {}
    local hdTrackedSet = setmetatable({}, { __mode = "k" })
    local hdNear = setmetatable({}, { __mode = "k" })

    local function hdSet(instance, property, value)
        local okCurrent, current = pcall(function() return instance[property] end)
        if not okCurrent or current == value then return end
        local saved = hdSaved[instance]
        if not saved then saved = {}; hdSaved[instance] = saved end
        if saved[property] == nil then saved[property] = current end
        pcall(function() instance[property] = value end)
    end

    -- Jaga properti supaya script game tidak mengembalikan blur / DOF (cuma sekali per properti).
    local function hdGuard(instance, property, value)
        local guarded = hdGuarded[instance]
        if not guarded then guarded = {}; hdGuarded[instance] = guarded end
        if guarded[property] then return end
        guarded[property] = true
        table.insert(hdConns, instance:GetPropertyChangedSignal(property):Connect(function()
            if not hdEnabled then return end
            local ok, current = pcall(function() return instance[property] end)
            if ok and current ~= value then pcall(function() instance[property] = value end) end
        end))
    end

    local function hdApplyEffect(instance)
        if not hdEnabled then return end
        if instance:IsA("BlurEffect") then
            hdSet(instance, "Enabled", false)
            hdSet(instance, "Size", 0)
            hdGuard(instance, "Enabled", false)
            hdGuard(instance, "Size", 0)
        elseif instance:IsA("DepthOfFieldEffect") then
            hdSet(instance, "Enabled", false)
            hdGuard(instance, "Enabled", false)
        elseif instance:IsA("Atmosphere") then
            hdSet(instance, "Haze", 0)
            hdSet(instance, "Glare", 0)
            local ok, density = pcall(function() return instance.Density end)
            if ok and type(density) == "number" and density > 0.12 then hdSet(instance, "Density", 0.12) end
        end
    end

    -- Daftarkan MeshPart / Model ke antrian (murah, tanpa task.defer).
    local function hdTrack(instance)
        if hdTrackedSet[instance] then return end
        if instance:IsA("MeshPart") or instance:IsA("Model") then
            hdTrackedSet[instance] = true
            hdTracked[#hdTracked + 1] = instance
        end
    end

    local function hdSetNear(instance, isNear)
        local property, nearValue
        if instance:IsA("MeshPart") then
            property, nearValue = "RenderFidelity", Enum.RenderFidelity.Precise
        else
            property, nearValue = "LevelOfDetail", Enum.ModelLevelOfDetail.Disabled
        end
        if isNear then
            hdSet(instance, property, nearValue)
        else
            local saved = hdSaved[instance]
            local original = saved and saved[property]
            if original ~= nil then
                pcall(function() instance[property] = original end)
                saved[property] = nil
            end
        end
    end

    -- Loop ringan: cek jarak bertahap dengan batas waktu per frame.
    local function hdLoop(generation)
        task.spawn(function()
            local index = 1
            while hdEnabled and generation == hdGeneration do
                local camera = workspace.CurrentCamera
                local finishedPass = false
                if camera then
                    local camPos = camera.CFrame.Position
                    local startedAt = os.clock()
                    while os.clock() - startedAt < HD_BUDGET do
                        local count = #hdTracked
                        if count == 0 then finishedPass = true; break end
                        if index > count then index = 1; finishedPass = true; break end
                        local instance = hdTracked[index]
                        if not instance or not instance:IsDescendantOf(workspace) then
                            hdTrackedSet[instance] = nil
                            hdNear[instance] = nil
                            hdTracked[index] = hdTracked[count]
                            hdTracked[count] = nil
                        else
                            local pos
                            if instance:IsA("MeshPart") then
                                pos = instance.Position
                            else
                                local okPivot, pivot = pcall(function() return instance:GetPivot() end)
                                if okPivot then pos = pivot.Position end
                            end
                            if pos then
                                local dist = (pos - camPos).Magnitude
                                local wasNear = hdNear[instance]
                                if dist <= HD_NEAR then
                                    if not wasNear then hdNear[instance] = true; hdSetNear(instance, true) end
                                elseif dist >= HD_FAR then
                                    if wasNear then hdNear[instance] = nil; hdSetNear(instance, false) end
                                end
                            end
                            index = index + 1
                        end
                    end
                end
                if finishedPass then task.wait(0.15) else task.wait() end
            end
        end)
    end

    local function hdRestore()
        hdGeneration = hdGeneration + 1
        for _, connection in ipairs(hdConns) do pcall(function() connection:Disconnect() end) end
        hdConns = {}
        hdGuarded = setmetatable({}, { __mode = "k" })
        hdTracked = {}
        hdTrackedSet = setmetatable({}, { __mode = "k" })
        hdNear = setmetatable({}, { __mode = "k" })
        if hdSharpen then pcall(function() hdSharpen:Destroy() end); hdSharpen = nil end
        for instance, properties in pairs(hdSaved) do
            for property, original in pairs(properties) do
                pcall(function() instance[property] = original end)
            end
            hdSaved[instance] = nil
        end
        if hdRenderOriginal then
            local ok, rendering = pcall(function() return settings().Rendering end)
            if ok and rendering then
                if hdRenderOriginal.Quality ~= nil then pcall(function() rendering.QualityLevel = hdRenderOriginal.Quality end) end
                if hdRenderOriginal.Mesh ~= nil then pcall(function() rendering.MeshPartDetailLevel = hdRenderOriginal.Mesh end) end
                if hdRenderOriginal.Texture ~= nil then pcall(function() rendering.TextureQuality = hdRenderOriginal.Texture end) end
            end
            hdRenderOriginal = nil
        end
    end

    local function setHDMode(enabled)
        enabled = enabled == true
        if hdEnabled == enabled then return end
        hdEnabled = enabled
        if not enabled then
            hdRestore()
            return
        end
        hdGeneration = hdGeneration + 1
        local generation = hdGeneration

        -- 1) Setting render client: tekstur + mesh tetap tinggi, QualityLevel tidak dipaksa maksimum
        local okRendering, rendering = pcall(function() return settings().Rendering end)
        if okRendering and rendering then
            hdRenderOriginal = {}
            pcall(function() hdRenderOriginal.Quality = rendering.QualityLevel end)
            pcall(function() hdRenderOriginal.Mesh = rendering.MeshPartDetailLevel end)
            pcall(function() hdRenderOriginal.Texture = rendering.TextureQuality end)
            pcall(function()
                -- Jangan pernah menurunkan kualitas yang sudah lebih tinggi dari HD_QUALITY.
                if rendering.QualityLevel.Value < HD_QUALITY.Value then rendering.QualityLevel = HD_QUALITY end
            end)
            pcall(function() rendering.MeshPartDetailLevel = Enum.MeshPartDetailLevel.Level04 end)
            pcall(function() rendering.TextureQuality = Enum.TextureQuality.High end)
        end

        -- 2) Lighting: bersihkan blur / DOF / haze, matikan kabut, aktifkan shadow
        for _, root in ipairs({ Lighting, workspace.CurrentCamera }) do
            if root then
                for _, instance in ipairs(root:GetDescendants()) do hdApplyEffect(instance) end
                table.insert(hdConns, root.DescendantAdded:Connect(function(instance)
                    if hdEnabled then task.defer(hdApplyEffect, instance) end
                end))
            end
        end
        hdSet(Lighting, "GlobalShadows", true)
        local okFog, fogEnd = pcall(function() return Lighting.FogEnd end)
        if okFog and type(fogEnd) == "number" and fogEnd < 100000 then hdSet(Lighting, "FogEnd", 100000) end

        -- 3) Efek penajam ringan
        pcall(function()
            local sharpen = Instance.new("ColorCorrectionEffect")
            sharpen.Name = "TianHub_HDSharpen"
            sharpen.Contrast = 0.1
            sharpen.Saturation = 0.08
            sharpen.Brightness = 0
            sharpen.Parent = Lighting
            hdSharpen = sharpen
        end)

        -- 4) Material 2022 (tekstur tembok / tanah lebih detail), kalau didukung executor
        pcall(function()
            hdSet(game:GetService("MaterialService"), "Use2022Materials", true)
        end)

        -- 5) Map + karakter + aksesoris: scan bertahap lalu loop jarak (HD cuma untuk yang dekat)
        task.spawn(function()
            local okList, list = pcall(function() return workspace:GetDescendants() end)
            if not okList then return end
            for i, instance in ipairs(list) do
                if not hdEnabled or generation ~= hdGeneration then return end
                hdTrack(instance)
                if i % 500 == 0 then task.wait() end
            end
        end)
        table.insert(hdConns, workspace.DescendantAdded:Connect(function(instance)
            if hdEnabled then hdTrack(instance) end
        end))
        hdLoop(generation)
    end

    CreateToggle(VisualLighting, "HD Mode", false, setHDMode)
end

local cleanSkyPrevious = nil
CreateToggle(VisualLighting, "Clean Sky", false, function(state)
    if state then
        cleanSkyPrevious = {
            Fullbright = TianHub_Visual.Fullbright,
        }
        TianHub_Visual.Fullbright = true
    else
        if cleanSkyPrevious then
            TianHub_Visual.Fullbright = cleanSkyPrevious.Fullbright
            cleanSkyPrevious = nil
        else
            TianHub_Visual.Fullbright = false
        end
    end
end)

-- DESTROY KILLER SKIN (kode dari Tian): hilangkan baju / aksesoris / senjata / efek karakter killer (hanya di layar kamu).
-- Paling bawah grup LIGHTING / Fullbright. Mematikan toggle mengembalikan semuanya.
do
    local env = (getgenv and getgenv()) or _G
    if env.TianKillerSkinStop then pcall(env.TianKillerSkinStop) end

    local saved, conns = {}, {}
    local procChars = setmetatable({}, { __mode = "k" })
    local enabled, gen = false, 0

    local function isWeaponModel(ch)
        return ch:IsA("Model") and not ch:FindFirstChildOfClass("Humanoid")
    end

    local function strip(o)
        if saved[o] then return end
        if o:IsA("Accessory") or o:IsA("Tool") or o:IsA("Shirt") or o:IsA("Pants")
                or o:IsA("ShirtGraphic") or o:IsA("CharacterMesh") or o:IsA("SurfaceAppearance") then
            saved[o] = { par = o.Parent }
            o.Parent = nil
        elseif o:IsA("ParticleEmitter") then
            saved[o] = { en = o.Enabled, lt = o.Lifetime }
            o.Enabled = false
            o.Lifetime = NumberRange.new(0)
        elseif o:IsA("Trail") or o:IsA("Beam") or o:IsA("Fire") or o:IsA("Smoke")
                or o:IsA("Sparkles") or o:IsA("PointLight") or o:IsA("SpotLight") or o:IsA("SurfaceLight") then
            saved[o] = { en = o.Enabled }
            o.Enabled = false
        elseif o:IsA("Decal") or o:IsA("Texture") then
            saved[o] = { tr = o.Transparency }
            o.Transparency = 1
        elseif o:IsA("BasePart") then
            local rec = { cs = o.CastShadow }
            o.CastShadow = false
            if o:IsA("MeshPart") then
                rec.rf = o.RenderFidelity
                rec.tid = o.TextureID
                pcall(function() o.RenderFidelity = Enum.RenderFidelity.Performance end)
                pcall(function() o.TextureID = "" end)
            end
            saved[o] = rec
        end
    end

    local function stripChild(char, ch)
        if isWeaponModel(ch) and not saved[ch] then
            saved[ch] = { par = char }
            ch.Parent = nil
        end
    end

    local function processChar(char)
        if not enabled or procChars[char] then return end
        procChars[char] = true
        local my = gen
        task.spawn(function()
            for _, ch in ipairs(char:GetChildren()) do pcall(stripChild, char, ch) end
            local n = 0
            for _, d in ipairs(char:GetDescendants()) do
                if my ~= gen or not enabled then return end
                pcall(strip, d)
                n = n + 1
                if n % 150 == 0 then task.wait() end
            end
        end)
        conns[#conns + 1] = char.DescendantAdded:Connect(function(d)
            if enabled and my == gen then task.defer(function() pcall(strip, d) end) end
        end)
        conns[#conns + 1] = char.ChildAdded:Connect(function(ch)
            if enabled and my == gen then task.defer(function() pcall(stripChild, char, ch) end) end
        end)
    end

    local function restoreAll()
        for o, v in pairs(saved) do
            pcall(function()
                if v.par ~= nil then
                    if v.par.Parent then o.Parent = v.par end
                else
                    if v.en ~= nil then o.Enabled = v.en end
                    if v.lt ~= nil then o.Lifetime = v.lt end
                    if v.tr ~= nil then o.Transparency = v.tr end
                    if v.cs ~= nil then o.CastShadow = v.cs end
                    if v.rf ~= nil then o.RenderFidelity = v.rf end
                    if v.tid ~= nil then o.TextureID = v.tid end
                end
            end)
        end
        saved = {}
    end

    local function stop()
        enabled = false
        gen = gen + 1
        for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
        conns = {}
        restoreAll()
        procChars = setmetatable({}, { __mode = "k" })
    end

    local function start()
        stop()
        enabled = true
        local my = gen
        task.spawn(function()
            while enabled and my == gen do
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer and p.Character and TianHub_IsKiller(p) then
                        processChar(p.Character)
                    end
                end
                for o, v in pairs(saved) do
                    local gone
                    if v.par ~= nil then gone = not v.par:IsDescendantOf(workspace)
                    else gone = not o:IsDescendantOf(workspace) end
                    if gone then saved[o] = nil end
                end
                task.wait(0.5)
            end
        end)
    end

    env.TianKillerSkinStop = stop

    CreateToggle(VisualLighting, "Destroy Killer Skin", false, function(v)
        if v then start() else stop() end
    end)
end


do
    local G = (getgenv and getgenv()) or _G

    -- Matikan sisa Always Clear Cache dari eksekusi versi lama.
    pcall(function() disconnect("TianHub_ClearCacheLoop") end)
    if type(G.TianCacheCleaner) == "table" then
        G.TianCacheCleaner.On = false
        if G.TianCacheCleaner.CharConn then
            pcall(function() G.TianCacheCleaner.CharConn:Disconnect() end)
            G.TianCacheCleaner.CharConn = nil
        end
    end
end

do
    local TianHub_VisOrig = setmetatable({}, { __mode = "k" })
    local TianHub_VisSig = ""
    local function TianHub_VisSaveEffect(v)
        if TianHub_VisOrig[v] then return end
        local o = {}
        if v:IsA("Atmosphere") then
            o = { Density = v.Density, Offset = v.Offset, Glare = v.Glare, Haze = v.Haze }
        elseif v:IsA("BlurEffect") then
            o = { Size = v.Size, Enabled = v.Enabled }
        elseif v:IsA("ColorCorrectionEffect") or v:IsA("SunRaysEffect") or v:IsA("BloomEffect")
                or v:IsA("DepthOfFieldEffect") then
            o = { Enabled = v.Enabled }
        elseif v:IsA("Clouds") then
            o = { Cover = v.Cover, Density = v.Density, Color = v.Color }
        end
        TianHub_VisOrig[v] = o
    end
    local fbSaved = nil
    local function TianHub_VisRestore()
        for k, v in pairs(fbSaved or originalLighting) do pcall(function() Lighting[k] = v end) end
        fbSaved = nil
        for obj, o in pairs(TianHub_VisOrig) do
            if obj.Parent then
                pcall(function() for k, v in pairs(o) do obj[k] = v end end)
            end
        end
    end
    local visScan = 0

    setConn("TianHub_VisualLoop", RunService.Heartbeat:Connect(function()
        local active = TianHub_Visual.Fullbright
        local sig = TianHub_Visual.Fullbright and "F" or "-"
        if sig ~= TianHub_VisSig then
            TianHub_VisSig = sig
            if active then
                -- Simpan kondisi Lighting MAP YANG SEDANG AKTIF (bukan map lobby saat script dimuat)
                fbSaved = {}
                for k in pairs(originalLighting) do
                    pcall(function() fbSaved[k] = Lighting[k] end)
                end
                visScan = 0
            else
                TianHub_VisRestore()
            end
        end
        if not active then return end

        -- Dipaksa tiap frame supaya script map tidak bisa menggelapkan lagi.
        Lighting.Brightness = math.clamp(tonumber(TianHub_Visual.Brightness) or 2, 0, 10)
        Lighting.ClockTime = 14
        Lighting.GlobalShadows = false
        Lighting.OutdoorAmbient = Color3.new(1, 1, 1)
        Lighting.Ambient = Color3.new(1, 1, 1)
        Lighting.ColorShift_Top = Color3.new(0, 0, 0)
        Lighting.ColorShift_Bottom = Color3.new(0, 0, 0)
        Lighting.ExposureCompensation = 0
        Lighting.FogStart = 1e8
        Lighting.FogEnd = 1e9
        pcall(function()
            Lighting.EnvironmentDiffuseScale = 1
            Lighting.EnvironmentSpecularScale = 1
        end)
        -- Pemindaian efek cukup 4x per detik (hemat FPS).
        local nowV = os.clock()
        if nowV - visScan < 0.25 then return end
        visScan = nowV

        local fxList = Lighting:GetChildren()
        local cam = workspace.CurrentCamera
        if cam then
            for _, c in ipairs(cam:GetChildren()) do fxList[#fxList + 1] = c end
        end
        for _, v in ipairs(fxList) do
            if v:IsA("Atmosphere") or v:IsA("BlurEffect") or v:IsA("ColorCorrectionEffect")
                    or v:IsA("SunRaysEffect") or v:IsA("BloomEffect") or v:IsA("DepthOfFieldEffect") then
                TianHub_VisSaveEffect(v)
                if TianHub_Visual.Fullbright then
                    if v:IsA("Atmosphere") then
                        if not TianHub_Visual.CustomAtmo then
                            v.Density = 0; v.Offset = 0; v.Glare = 0; v.Haze = 0
                        end
                    elseif v:IsA("BlurEffect") then v.Size = 0
                    elseif v:IsA("ColorCorrectionEffect") or v:IsA("SunRaysEffect")
                            or v:IsA("DepthOfFieldEffect") then v.Enabled = false end
                end
            end
        end

        -- Clouds live under Workspace.Terrain, not Lighting.
        local terrain = workspace:FindFirstChildOfClass("Terrain")
        if terrain then
            for _, cloud in ipairs(terrain:GetChildren()) do
                if cloud:IsA("Clouds") then
                    TianHub_VisSaveEffect(cloud)
                    if TianHub_Visual.Fullbright then
                        cloud.Cover = 0
                        cloud.Density = 0
                    end
                end
            end
        end
    end))
end


xpcall(function()
    local function guiParent()
        local parent = CoreGui
        if gethui then
            local ok, hui = pcall(gethui)
            if ok and hui then parent = hui end
        end
        return parent
    end

    for _, name in ipairs({ "TianMapPredict", "TianNextKiller", "TianKillerPerks", "MapPredictUI", "NextKillerIndicator" }) do
        local old = guiParent():FindFirstChild(name)
        if old then pcall(function() old:Destroy() end) end
    end

    -- Tian Next Map Prediction: detect map from Workspace.Map and show draggable status GUI.
    local Workspace = game:GetService("Workspace")
    local MapState = {
        Gui = nil,
        Thread = nil,
        Enabled = false,
        InputConnections = {},
    }

    local function detectTianMapName(map)
        if not map then return nil end
        if map:FindFirstChild("random shakes") or map:FindFirstChild("SCP-173 Room") or map:FindFirstChild("SCP-205 Room") then
            return "Site 68"
        elseif map:FindFirstChild("HooksMeat") then
            return "BLOODBATH! Club"
        elseif map:FindFirstChild("Gate") and map.Gate:FindFirstChild("vfx") then
            return "Firelink Shrine"
        elseif map:FindFirstChild("Bldg_Addon_RooftopUnit_A") or map:FindFirstChild("Rooftop") then
            return "Mercy Hospital Rooftop"
        elseif map:FindFirstChild("White Armored Car") then
            return "Mount Massive Asylum"
        elseif map:FindFirstChild("Dumbster") then
            return "The Bay Harbor"
        elseif map:FindFirstChild("water pump") then
            return "Valdelobos Village"
        elseif map:FindFirstChild("LargeBoulder01") then
            return "Woodview Cabin"
        end
        return nil
    end

    local function clearMapPredict()
        if MapState.Thread then
            pcall(function() task.cancel(MapState.Thread) end)
            MapState.Thread = nil
        end
        for _, connection in ipairs(MapState.InputConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(MapState.InputConnections)
        if MapState.Gui then
            pcall(function() MapState.Gui:Destroy() end)
            MapState.Gui = nil
        end
    end

    local function stopMapPredict()
        MapState.Enabled = false
        clearMapPredict()
    end

    local function buildTianMapGui()
        if MapState.Gui then pcall(function() MapState.Gui:Destroy() end) end

        local parent = guiParent()
        if not parent then return nil end

        local gui = Instance.new("ScreenGui")
        gui.Name = "TianMapPredict"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 50
        gui.Parent = parent

        local frame = Instance.new("Frame")
        frame.Name = "MainFrame"
        frame.AnchorPoint = Vector2.new(0.5, 0)
        frame.Size = UDim2.new(0, 170, 0, 42)
        frame.Position = UDim2.new(0.5, -89, 0, 110)
        frame.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
        frame.BackgroundTransparency = 0.2
        frame.BorderSizePixel = 0
        frame.Active = true
        frame.Parent = gui
        Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 6)

        local stroke = Instance.new("UIStroke", frame)
        stroke.Color = Color3.fromRGB(115, 155, 220)
        stroke.Thickness = 1
        stroke.Transparency = 0.35

        local title = Instance.new("TextLabel")
        title.Size = UDim2.new(1, -10, 0, 11)
        title.Position = UDim2.new(0, 5, 0, 3)
        title.BackgroundTransparency = 1
        title.Text = "NEXT MAP"
        title.TextColor3 = Color3.fromRGB(175, 195, 225)
        title.Font = Enum.Font.GothamMedium
        title.TextSize = 9
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.Parent = frame

        local mapName = Instance.new("TextLabel")
        mapName.Name = "MapName"
        mapName.Size = UDim2.new(1, -10, 0, 14)
        mapName.Position = UDim2.new(0, 5, 0, 14)
        mapName.BackgroundTransparency = 1
        mapName.Text = "Scanning..."
        mapName.TextColor3 = Color3.fromRGB(255, 255, 255)
        mapName.Font = Enum.Font.GothamBold
        mapName.TextSize = 11
        mapName.TextXAlignment = Enum.TextXAlignment.Left
        mapName.TextTruncate = Enum.TextTruncate.AtEnd
        mapName.Parent = frame

        local status = Instance.new("TextLabel")
        status.Name = "StatusLabel"
        status.Size = UDim2.new(1, -10, 0, 10)
        status.Position = UDim2.new(0, 5, 0, 29)
        status.BackgroundTransparency = 1
        status.Text = "Waiting"
        status.TextColor3 = Color3.fromRGB(155, 155, 165)
        status.Font = Enum.Font.Gotham
        status.TextSize = 8
        status.TextXAlignment = Enum.TextXAlignment.Left
        status.Parent = frame

        local dragging, dragStart, startPos = false, nil, nil
        table.insert(MapState.InputConnections, frame.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = frame.Position
            end
        end))
        table.insert(MapState.InputConnections, UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - dragStart
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end))
        table.insert(MapState.InputConnections, UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end))

        MapState.Gui = gui
        return gui
    end

    local function startMapPredict()
        if MapState.Enabled then return end
        MapState.Enabled = true
        local gui = buildTianMapGui()
        if not gui then
            MapState.Enabled = false
            logQuiet("[TianHub] Gagal membuat GUI Next Map Prediction")
            return
        end

        MapState.Thread = task.spawn(function()
            local lastDetected, lastExisted = nil, false
            while MapState.Enabled and MapState.Gui == gui do
                local map = Workspace:FindFirstChild("Map")
                local mapExists = map ~= nil
                local detected = mapExists and detectTianMapName(map) or nil
                local frame = gui:FindFirstChild("MainFrame")
                local nameLabel = frame and frame:FindFirstChild("MapName")
                local statusLabel = frame and frame:FindFirstChild("StatusLabel")

                if nameLabel and statusLabel then
                    if lastExisted and not mapExists then
                        nameLabel.Text = lastDetected or "Unknown"
                        statusLabel.Text = "Status: Loading next map..."
                        statusLabel.TextColor3 = Color3.fromRGB(255, 200, 50)
                    elseif mapExists then
                        lastDetected = detected or "Unknown"
                        nameLabel.Text = detected or "Unknown"
                        statusLabel.Text = "Status: In-Game"
                        statusLabel.TextColor3 = Color3.fromRGB(120, 255, 120)
                    else
                        nameLabel.Text = "Waiting..."
                        statusLabel.Text = "Status: Lobby"
                        statusLabel.TextColor3 = Color3.fromRGB(150, 150, 160)
                    end
                end

                lastExisted = mapExists
                task.wait(0.5)
            end
        end)
    end

    local function setMapPredictEnabled(value)
        if value then
            startMapPredict()
        else
            stopMapPredict()
        end
    end

    -- Tian Next Killer Display: prefer eligible players, then highest KillerChance.
    local KillerNextState = { Gui = nil, Thread = nil, Enabled = false, InputConnections = {} }

    local function stopNextKiller()
        KillerNextState.Enabled = false
        if KillerNextState.Thread then
            pcall(function() task.cancel(KillerNextState.Thread) end)
            KillerNextState.Thread = nil
        end
        for _, connection in ipairs(KillerNextState.InputConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(KillerNextState.InputConnections)
        if KillerNextState.Gui then
            pcall(function() KillerNextState.Gui:Destroy() end)
            KillerNextState.Gui = nil
        end
    end

    local function startNextKiller()
        if KillerNextState.Enabled then return end
        KillerNextState.Enabled = true

        local screen = Instance.new("ScreenGui")
        screen.Name = "TianNextKiller"
        screen.ResetOnSpawn = false
        screen.IgnoreGuiInset = true
        screen.DisplayOrder = 50
        screen.Enabled = false
        screen.Parent = guiParent()
        KillerNextState.Gui = screen

        -- Tampilan Tian (pill gradient 1 baris), warna disesuaikan UI Tian (hitam + putih)
        local card = Instance.new("Frame")
        card.Name = "NextKillerBox"
        card.AnchorPoint = Vector2.new(0.5, 0)
        card.Position = UDim2.new(0.5, 0, 0, 50)
        card.Size = UDim2.new(0, 0, 0, 20)
        card.AutomaticSize = Enum.AutomaticSize.X
        card.BackgroundColor3 = Color3.fromRGB(9, 9, 11)
        card.BackgroundTransparency = 0.2
        card.BorderSizePixel = 0
        card.Active = true
        card.Parent = screen
        Instance.new("UICorner", card).CornerRadius = UDim.new(0, 6)
        local cardPad = Instance.new("UIPadding", card)
        cardPad.PaddingLeft = UDim.new(0, 16); cardPad.PaddingRight = UDim.new(0, 16)

        local grad = Instance.new("UIGradient")
        grad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.2, 0.3),
            NumberSequenceKeypoint.new(0.8, 0.3),
            NumberSequenceKeypoint.new(1, 1),
        })
        grad.Parent = card

        local label = Instance.new("TextLabel")
        label.Name = "NextKillerDisplay"
        label.BackgroundTransparency = 1
        label.Size = UDim2.new(0, 0, 1, 0)
        label.AutomaticSize = Enum.AutomaticSize.X
        label.Font = Enum.Font.GothamMedium
        label.TextSize = 12
        label.TextColor3 = Color3.fromRGB(245, 243, 255)
        label.TextXAlignment = Enum.TextXAlignment.Center
        label.RichText = false
        label.Text = "Next Killer: ..."
        label.Parent = card

        local dragging, dragStart, startPos = false, nil, nil
        table.insert(KillerNextState.InputConnections, card.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = card.Position
            end
        end))
        table.insert(KillerNextState.InputConnections, UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local delta = input.Position - dragStart
                card.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
            end
        end))
        table.insert(KillerNextState.InputConnections, UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end))

        KillerNextState.Thread = task.spawn(function()
            while KillerNextState.Enabled and KillerNextState.Gui == screen do
                local isSpectator = LocalPlayer.Team and LocalPlayer.Team.Name == "Spectator"
                screen.Enabled = isSpectator and true or false

                if isSpectator then
                    local bestChance = -1
                    local nextPlayer = nil

                    for _, player in ipairs(Players:GetPlayers()) do
                        local allowKiller = player:GetAttribute("AllowKiller")
                        local killerChance = player:GetAttribute("KillerChance")

                        if allowKiller == true and type(killerChance) == "number"
                                and killerChance > bestChance then
                            bestChance = killerChance
                            nextPlayer = player
                        end
                    end

                    if not nextPlayer then
                        bestChance = -1
                        for _, player in ipairs(Players:GetPlayers()) do
                            local killerChance = player:GetAttribute("KillerChance")
                            if type(killerChance) == "number" and killerChance > bestChance then
                                bestChance = killerChance
                                nextPlayer = player
                            end
                        end
                    end

                    if nextPlayer then
                        local selectedKiller = nextPlayer:FindFirstChild("SelectedKiller")
                        local killerName = selectedKiller and selectedKiller.Value
                            or nextPlayer:GetAttribute("SelectedKiller")
                            or "Unknown"
                        label.Text = string.format(
                            "Killer: %s (%s)",
                            nextPlayer.Name,
                            tostring(killerName)
                        )
                    else
                        label.Text = "Killer: Tidak ada data"
                    end
                end

                task.wait(1)
            end
        end)
    end

    local SpectatorState = { Enabled = false, Gui = nil, Label = nil, Thread = nil }

    local function createSpectatorCounter()
        if SpectatorState.Gui then
            SpectatorState.Gui:Destroy()
            SpectatorState.Gui = nil
        end

        local screen = Instance.new("ScreenGui")
        screen.Name = "SpectatorCounter"
        screen.ResetOnSpawn = false
        screen.Parent = LocalPlayer:WaitForChild("PlayerGui")
        SpectatorState.Gui = screen

        local frame = Instance.new("Frame")
        frame.Name = "MainBox"
        frame.AnchorPoint = Vector2.new(0.5, 0)
        frame.Position = UDim2.new(0.5, 0, 0, 8)
        frame.Size = UDim2.new(0, 68, 0, 22)
        frame.BackgroundColor3 = Color3.fromRGB(20, 20, 25)
        frame.BackgroundTransparency = 0.25
        frame.BorderSizePixel = 0
        frame.Parent = screen
        Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)

        local gradient = Instance.new("UIGradient")
        gradient.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.3, 0.4),
            NumberSequenceKeypoint.new(1, 1),
        })
        gradient.Parent = frame

        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Horizontal
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
        layout.VerticalAlignment = Enum.VerticalAlignment.Center
        layout.Padding = UDim.new(0, 6)
        layout.Parent = frame

        local icon = Instance.new("ImageLabel")
        icon.Size = UDim2.new(0, 15, 0, 15)
        icon.BackgroundTransparency = 1
        icon.Image = "rbxassetid://13321848320"
        icon.ImageColor3 = Color3.fromRGB(180, 180, 255)
        icon.Parent = frame

        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.GothamMedium
        label.Text = "0"
        label.TextColor3 = Color3.fromRGB(240, 240, 240)
        label.TextSize = 13
        label.AutomaticSize = Enum.AutomaticSize.X
        label.Parent = frame
        SpectatorState.Label = label
    end

    local function updateSpectatorCount()
        if not SpectatorState.Enabled or not SpectatorState.Label then return end
        local count = 0
        for _, player in ipairs(Players:GetPlayers()) do
            if player.Team and player.Team.Name == "Spectator" then
                count = count + 1
            end
        end
        SpectatorState.Label.Text = tostring(count)
        local frame = SpectatorState.Gui and SpectatorState.Gui:FindFirstChild("MainBox")
        if frame then
            frame.Size = UDim2.new(0, 55 + (count >= 10 and 8 or 0) + (count >= 100 and 8 or 0), 0, 22)
        end
    end

    local function stopSpectatorCounter()
        SpectatorState.Enabled = false
        if SpectatorState.Thread then
            pcall(function() task.cancel(SpectatorState.Thread) end)
            SpectatorState.Thread = nil
        end
        if SpectatorState.Gui then
            SpectatorState.Gui:Destroy()
            SpectatorState.Gui = nil
        end
        SpectatorState.Label = nil
    end

    local function startSpectatorCounter()
        if SpectatorState.Enabled then return end
        SpectatorState.Enabled = true
        createSpectatorCounter()
        updateSpectatorCount()
        SpectatorState.Thread = task.spawn(function()
            while SpectatorState.Enabled do
                updateSpectatorCount()
                task.wait(1.5)
            end
        end)
    end

    local PerkState = { Gui = nil, Thread = nil, Enabled = false, Minimized = false, Conns = {} }

    local PerkNames = {
        KystInLine = "Kyst in Line", ["Kyst in Line"] = "Kyst in Line",
        EchoLocation = "Echo Location", ["Echo Location"] = "Echo Location",
        KingsScourge = "King's Scourge", KingScourge = "King's Scourge", ["King's Scourge"] = "King's Scourge",
    }

    local function formatPerkName(name)
        name = tostring(name or "")
        if PerkNames[name] then return PerkNames[name] end
        local clean = name:gsub("_", " "):gsub("-", " ")
        clean = clean:gsub("(%l)(%u)", "%1 %2")
        clean = clean:gsub("(%a)(%d)", "%1 %2")
        clean = clean:gsub("(%d)(%a)", "%1 %2")
        clean = clean:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        return clean ~= "" and clean or "Unknown Perk"
    end

    -- Killer detection + perk reader mengikuti metode Tian:
    -- killer dikenali dari Team "Killer" atau marker IsKiller,
    -- perk dibaca dari nama Script pada Character (bukan parser attribute/container Tian lama).
    local IGNORED_KILLER_SCRIPTS = {
        health = true, healt = true, materialsounds = true, materialsound = true,
        sound = true, sounds = true, animate = true, lookscriptkiller = true,
        carriedtransparency = true, lookscript = true, firstperson = true,
        vmscript = true, camshake = true, killerost = true, r6ragdollclient = true,
        ["highlight-new"] = true, animations = true, checkinterractable = true,
        cutscene = true, instinct = true, ["camera resetter"] = true, ragdolltrigger = true
    }

    local function getKillerCharacter(plr)
        if not plr then return nil end
        return plr.Character or workspace:FindFirstChild(plr.Name)
    end

    local function isKillerPlayer(plr)
        if not plr then return false end
        local teamName = plr.Team and plr.Team.Name
        return (teamName and string.lower(teamName) == "killer")
            or plr:FindFirstChild("IsKiller") ~= nil
    end

    local function readPerks(plr)
        if not plr then return {} end
        local char = getKillerCharacter(plr)
        if not char then return {} end

        local result, seen = {}, {}
        for _, child in ipairs(char:GetChildren()) do
            if child.ClassName == "Script" then
                local trimmed = string.match(child.Name, "^%s*(.-)%s*$")
                if trimmed and trimmed ~= "" then
                    local lowerFull = string.lower(trimmed)
                    local baseName = string.gsub(trimmed, "%s+%d+$", "")
                    local baseKey = string.lower(baseName)
                    if not IGNORED_KILLER_SCRIPTS[lowerFull]
                        and not IGNORED_KILLER_SCRIPTS[baseKey]
                        and not seen[baseKey] then
                        seen[baseKey] = true
                        local perkName, level = trimmed:match("^(.-)%s+(%d+)$")
                        if not perkName or perkName == "" then
                            perkName, level = trimmed, nil
                        end
                        result[#result + 1] = {
                            Name = formatPerkName(perkName),
                            Level = level
                        }
                    end
                end
            end
        end
        table.sort(result, function(a, b) return a.Name < b.Name end)
        return result
    end

    local function getKillerPlayer()
        for _, p in ipairs(Players:GetPlayers()) do
            if isKillerPlayer(p) then return p end
        end
        return nil
    end

    -- dipakai juga oleh detektor King's Scourge (Auto Skill Check)
    local function isKSPerkName(n)
        local k = tostring(n or ""):lower():gsub("%d+", ""):gsub("[^a-z]", "")
        return k:find("kingscourge", 1, true) ~= nil or k:find("kingsscourge", 1, true) ~= nil
    end
    TianHubState.IsKSPerkName = isKSPerkName
    TianHubState.ReadKillerPerks = readPerks
    TianHubState.GetKillerPlayer = getKillerPlayer

    local perkCache = { t = 0, v = false, n = "" }
    TianHubState.KillerHasPerk = function(perkName)
        local now = os.clock()
        if perkCache.n == perkName and now - perkCache.t < 2 then return perkCache.v end
        local has = false
        local killer = getKillerPlayer()
        if killer then
            for _, p in ipairs(readPerks(killer)) do
                if p.Name == perkName then has = true; break end
            end
        end
        perkCache.t, perkCache.v, perkCache.n = now, has, perkName
        return has
    end

    local function stopPerks()
        PerkState.Enabled = false
        if PerkState.Thread then pcall(function() task.cancel(PerkState.Thread) end); PerkState.Thread = nil end
        for _, c in ipairs(PerkState.Conns) do pcall(function() c:Disconnect() end) end
        PerkState.Conns = {}
        if PerkState.Gui then pcall(function() PerkState.Gui:Destroy() end); PerkState.Gui = nil end
    end

    local function startPerks()
        if PerkState.Enabled then return end
        PerkState.Enabled = true

        local PW = 200
        local gui = Instance.new("ScreenGui")
        gui.Name = "TianKillerPerks"
        gui.ResetOnSpawn = false
        gui.IgnoreGuiInset = true
        gui.DisplayOrder = 50
        gui.Parent = guiParent()
        PerkState.Gui = gui

        local frame = Instance.new("Frame")
        frame.Name = "MainFrame"
        frame.Size = UDim2.new(0, PW, 0, 0)
        frame.AutomaticSize = Enum.AutomaticSize.Y
        frame.Position = UDim2.new(1, -PW - 16, 0, 130)
        frame.BackgroundColor3 = Color3.fromRGB(9, 9, 11)
        frame.BackgroundTransparency = 0.08
        frame.BorderSizePixel = 0
        frame.Parent = gui
        Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
        local stroke = Instance.new("UIStroke", frame)
        stroke.Color = Color3.fromRGB(62, 64, 70)
        stroke.Thickness = 1
        local frameList = Instance.new("UIListLayout", frame)
        frameList.SortOrder = Enum.SortOrder.LayoutOrder

        local header = Instance.new("Frame")
        header.Name = "Header"
        header.Size = UDim2.new(1, 0, 0, 28)
        header.BackgroundTransparency = 1
        header.LayoutOrder = 1
        header.Active = true
        header.Parent = frame

        local killerName = Instance.new("TextLabel")
        killerName.BackgroundTransparency = 1
        killerName.Position = UDim2.fromOffset(10, 0)
        killerName.Size = UDim2.new(1, -56, 1, 0)
        killerName.Font = Enum.Font.GothamBold
        killerName.Text = "Searching..."
        killerName.TextColor3 = Color3.fromRGB(245, 243, 255)
        killerName.TextSize = 12
        killerName.TextXAlignment = Enum.TextXAlignment.Left
        killerName.TextTruncate = Enum.TextTruncate.AtEnd
        killerName.Parent = header

        local function makeHeaderBtn(xOff, text)
            local b = Instance.new("TextButton")
            b.AnchorPoint = Vector2.new(1, 0.5)
            b.Position = UDim2.new(1, xOff, 0.5, 0)
            b.Size = UDim2.fromOffset(20, 20)
            b.BackgroundTransparency = 1
            b.AutoButtonColor = false
            b.Font = Enum.Font.GothamBold
            b.Text = text
            b.TextColor3 = Color3.fromRGB(170, 170, 176)
            b.TextSize = 14
            b.Parent = header
            return b
        end
        local closeBtn = makeHeaderBtn(-6, "x")
        local minBtn = makeHeaderBtn(-28, "-")

        local divider = Instance.new("Frame")
        divider.Size = UDim2.new(1, -16, 0, 1)
        divider.BackgroundColor3 = Color3.fromRGB(62, 64, 70)
        divider.BorderSizePixel = 0
        divider.LayoutOrder = 2
        divider.Parent = frame

        local body = Instance.new("Frame")
        body.Name = "Body"
        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.BackgroundTransparency = 1
        body.LayoutOrder = 3
        body.Parent = frame
        local bodyPad = Instance.new("UIPadding", body)
        bodyPad.PaddingTop, bodyPad.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
        bodyPad.PaddingLeft, bodyPad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
        local bodyList = Instance.new("UIListLayout", body)
        bodyList.SortOrder = Enum.SortOrder.LayoutOrder
        bodyList.Padding = UDim.new(0, 4)

        local function applyState()
            body.Visible = not PerkState.Minimized
            divider.Visible = not PerkState.Minimized
            minBtn.Text = PerkState.Minimized and "+" or "-"
        end
        applyState()
        minBtn.MouseButton1Click:Connect(function()
            PerkState.Minimized = not PerkState.Minimized
            applyState()
        end)
        closeBtn.MouseButton1Click:Connect(function()
            local okR, reg = pcall(function() return ToggleRegistry["killer_perks_display"] end)
            if okR and reg and reg.setState then
                reg.setState(false, true)
            else
                stopPerks()
            end
        end)

        local dragging, dragStart, startPos = false, nil, nil
        PerkState.Conns[#PerkState.Conns + 1] = header.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging, dragStart, startPos = true, input.Position, frame.Position
            end
        end)
        PerkState.Conns[#PerkState.Conns + 1] = UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                local d = input.Position - dragStart
                frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end)
        PerkState.Conns[#PerkState.Conns + 1] = UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)

        local function addRow(text, level, order, dim)
            local isKS = (not dim) and TianHubState.IsKSPerkName and TianHubState.IsKSPerkName(text)
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, 0, 0, dim and 20 or 26)
            row.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
            row.BackgroundTransparency = dim and 1 or 0.1
            row.BorderSizePixel = 0
            row.LayoutOrder = order
            row.Parent = body
            Instance.new("UICorner", row).CornerRadius = UDim.new(0, 7)

            if not dim then
                local bar = Instance.new("Frame")
                bar.Size = UDim2.new(0, 3, 1, -10)
                bar.Position = UDim2.new(0, 5, 0, 5)
                bar.BackgroundColor3 = isKS and Color3.fromRGB(235, 80, 120) or Color3.fromRGB(245, 243, 255)
                bar.BorderSizePixel = 0
                bar.Parent = row
                Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
            end

            local name = Instance.new("TextLabel")
            name.BackgroundTransparency = 1
            name.Position = UDim2.fromOffset(dim and 4 or 16, 0)
            name.Size = UDim2.new(1, (dim and -4 or -16) - (level and 44 or 6), 1, 0)
            name.Font = Enum.Font.GothamMedium
            name.Text = text
            name.TextColor3 = dim and Color3.fromRGB(160, 163, 170)
                or (isKS and Color3.fromRGB(235, 80, 120) or Color3.fromRGB(245, 243, 255))
            name.TextSize = 12
            name.TextXAlignment = Enum.TextXAlignment.Left
            name.TextTruncate = Enum.TextTruncate.AtEnd
            name.Parent = row

            if level then
                local chip = Instance.new("TextLabel")
                chip.AnchorPoint = Vector2.new(1, 0.5)
                chip.Position = UDim2.new(1, -5, 0.5, 0)
                chip.Size = UDim2.fromOffset(34, 16)
                chip.BackgroundColor3 = Color3.fromRGB(38, 40, 46)
                chip.BorderSizePixel = 0
                chip.Font = Enum.Font.GothamBold
                chip.Text = "Lv " .. level
                chip.TextColor3 = Color3.fromRGB(205, 208, 215)
                chip.TextSize = 10
                chip.Parent = row
                Instance.new("UICorner", chip).CornerRadius = UDim.new(0, 5)
            end
        end

        local lastSig
        local function refresh()
            local killer = getKillerPlayer()
            local perks = readPerks(killer)
            if #perks == 0 then
                for _, p in ipairs(Players:GetPlayers()) do
                    local cand = readPerks(p)
                    if #cand > 0 then killer, perks = p, cand; break end
                end
            end

            killerName.Text = killer and (TianHubState.PlrName and TianHubState.PlrName(killer) or (killer.DisplayName ~= "" and killer.DisplayName or killer.Name)) or "No killer found"

            local parts = { killer and (TianHubState.Streamer and "Killer" or killer.Name) or "-" }
            for _, p in ipairs(perks) do parts[#parts + 1] = p.Name .. (p.Level or "") end
            local sig = table.concat(parts, "|")
            if sig == lastSig then return end
            lastSig = sig

            for _, ch in ipairs(body:GetChildren()) do
                if ch:IsA("Frame") then ch:Destroy() end
            end
            if #perks == 0 then
                addRow(killer and "Waiting for perk data..." or "No killer in match", nil, 1, true)
                return
            end
            for i = 1, math.min(#perks, 6) do
                addRow(perks[i].Name, perks[i].Level, i, false)
            end
        end

        PerkState.Thread = task.spawn(function()
            while PerkState.Enabled do
                pcall(refresh)
                task.wait(1)
            end
        end)
    end

    local VisualInfo = CreateSection(VisualTab, "NEXT MAP", false)
    CreateToggle(VisualInfo, "Next Map Prediction", false, function(v)
        setMapPredictEnabled(v)
    end)
    CreateToggle(VisualInfo, "Enable Spectator Counter", false, function(v)
        if v then startSpectatorCounter() else stopSpectatorCounter() end
    end)
    CreateButton(VisualInfo, "Refresh Count", function()
        if SpectatorState.Enabled then updateSpectatorCount() end
    end)
    VisualInfo = CreateSection(VisualTab, "NEXT KILLER", false)
    CreateToggle(VisualInfo, "Next Killer Display", true, function(v)
        if v then startNextKiller() else stopNextKiller() end
    end)
    startNextKiller() -- auto ON (guard di dalam fungsi mencegah dobel)
    VisualInfo = CreateSection(VisualTab, "KILLER PERKS", false)
    CreateToggle(VisualInfo, "Killer Perks Display", false, function(v)
        if v then startPerks() else stopPerks() end
    end)
end, function(e) logQuiet("[TianHub] feature block error: " .. tostring(e)) end)

xpcall(function()
    local CS = { On = false, Level = 3, Focus = nil }
    pcall(function() RunService:UnbindFromRenderStep("Tian_CameraStiffness") end)

    local function step(dt)
        if not CS.On then CS.Focus = nil; return end
        local cam = workspace.CurrentCamera
        if not cam then return end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not hum or not root or hum.Health <= 0 then CS.Focus = nil; return end

        local focus = root.Position
        if not CS.Focus or (CS.Focus - focus).Magnitude > 20 then CS.Focus = focus; return end

        local tau = 0.04 + (CS.Level ^ 1.6) * 0.03
        local alpha = 1 - math.exp(-dt / tau)
        local smooth = CS.Focus:Lerp(focus, alpha)
        local lag = focus - smooth
        if lag.Magnitude > 10 then smooth = focus - lag.Unit * 10 end
        CS.Focus = smooth

        local c = cam.CFrame
        local offset = c.Position - focus
        cam.CFrame = CFrame.new(smooth + offset) * (c - c.Position)
    end
    RunService:BindToRenderStep("Tian_CameraStiffness", Enum.RenderPriority.Last.Value, step)

    local CamStiffSection = CreateSection(VisualTab, "KAMERA DBD", false)
    CreateToggle(CamStiffSection, "Kamera DBD", false, function(v)
        CS.On = v
        CS.Focus = nil
    end)
    CreateSlider(CamStiffSection, "Stiffness", 1, 10, 3, "", function(v) CS.Level = tonumber(v) or 3 end)
end, function(e) logQuiet("[TianHub] camera stiffness error: " .. tostring(e)) end)

xpcall(function()
    local Lighting = game:GetService("Lighting")
    local genv = (getgenv and getgenv()) or _G
    local ORIGINAL = {
        Brightness = Lighting.Brightness, ClockTime = Lighting.ClockTime, FogEnd = Lighting.FogEnd,
        FogStart = Lighting.FogStart, FogColor = Lighting.FogColor, OutdoorAmbient = Lighting.OutdoorAmbient,
        Ambient = Lighting.Ambient, ExposureCompensation = Lighting.ExposureCompensation,
        ColorShift_Top = Lighting.ColorShift_Top, ColorShift_Bottom = Lighting.ColorShift_Bottom,
        EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale, EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
        GlobalShadows = Lighting.GlobalShadows,
    }
    local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
    local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

    local PRESETS = {
        ["Default"] = {},
        ["Christmas (Snow)"] = {
            Lighting = { FogColor = Color3.fromRGB(150, 180, 220), FogEnd = 200, ClockTime = 8, OutdoorAmbient = Color3.fromRGB(100, 120, 150) },
            Atmosphere = { Density = 0.5, Color = Color3.fromRGB(180, 200, 220), Decay = Color3.fromRGB(150, 180, 220), Haze = 5, Glare = 0 },
            Particle = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255)), Size = NumberSequence.new(1.5), Rate = 150, Speed = NumberRange.new(15, 25), Lifetime = NumberRange.new(4, 6), EmissionDirection = Enum.NormalId.Bottom, RotSpeed = NumberRange.new(-45, 45) },
        },
        ["Heavy Rain (Storm)"] = {
            Lighting = { FogColor = Color3.fromRGB(50, 50, 60), FogEnd = 150, OutdoorAmbient = Color3.fromRGB(40, 40, 50), Brightness = 0.2, ClockTime = 12 },
            CC = { TintColor = Color3.fromRGB(150, 150, 180), Saturation = -0.5 },
            Particle = { Texture = SPARK, AnchorSize = Vector3.new(260, 1, 260), CameraOffset = Vector3.new(0, 38, -18), Squash = NumberSequence.new(16), Color = ColorSequence.new(Color3.fromRGB(235, 245, 255)), Size = NumberSequence.new(1.25), Rate = 2600, Speed = NumberRange.new(110, 145), Lifetime = NumberRange.new(0.85, 1.25), EmissionDirection = Enum.NormalId.Bottom, Transparency = NumberSequence.new(0), Acceleration = Vector3.new(-18, -75, 0), SpreadAngle = Vector2.new(3, 3), LightEmission = 1 },
        },
        ["Autumn (Musim Gugur)"] = {
            Lighting = { FogColor = Color3.fromRGB(200, 150, 80), FogEnd = 500, OutdoorAmbient = Color3.fromRGB(180, 140, 70), ClockTime = 16.5 },
            CC = { TintColor = Color3.fromRGB(255, 220, 180), Saturation = 0.2 },
            Particle = { Texture = SPARK, AnchorSize = Vector3.new(210, 1, 210), CameraOffset = Vector3.new(0, 28, -16), Squash = NumberSequence.new(3.2), Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 190, 45)), ColorSequenceKeypoint.new(0.45, Color3.fromRGB(235, 95, 20)), ColorSequenceKeypoint.new(1, Color3.fromRGB(135, 45, 10)) }), Size = NumberSequence.new(2.05), Rate = 360, Speed = NumberRange.new(8, 15), Lifetime = NumberRange.new(6, 10), EmissionDirection = Enum.NormalId.Bottom, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-220, 220), Transparency = NumberSequence.new(0), Acceleration = Vector3.new(18, -8, 6), SpreadAngle = Vector2.new(38, 38), LightEmission = 0.6 },
        },
        ["Cherry Blossom (Sakura)"] = {
            Lighting = { FogColor = Color3.fromRGB(255, 200, 220), FogEnd = 600, OutdoorAmbient = Color3.fromRGB(255, 180, 200), ClockTime = 9 },
            CC = { TintColor = Color3.fromRGB(255, 230, 240), Saturation = 0.3 },
            Particle = { Texture = SPARK, AnchorSize = Vector3.new(160, 1, 160), CameraOffset = Vector3.new(0, 25, -18), Squash = NumberSequence.new(1.2), Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 220, 235)), ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 165, 205)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 120, 180)) }), Size = NumberSequence.new(1.25), Rate = 190, Speed = NumberRange.new(5, 10), Lifetime = NumberRange.new(7, 10), EmissionDirection = Enum.NormalId.Bottom, Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-170, 170), Transparency = NumberSequence.new(0), Acceleration = Vector3.new(14, -5, 5), SpreadAngle = Vector2.new(32, 32), LightEmission = 0.55 },
        },
        ["Sunset (Golden Hour)"] = {
            Lighting = { FogColor = Color3.fromRGB(255, 120, 50), FogEnd = 1200, OutdoorAmbient = Color3.fromRGB(200, 100, 50), ClockTime = 17.5, Brightness = 1.5 },
            CC = { TintColor = Color3.fromRGB(255, 200, 150), Saturation = 0.4 },
        },
        ["Blood Moon (Spooky)"] = {
            Lighting = { FogColor = Color3.fromRGB(150, 10, 10), FogEnd = 500, OutdoorAmbient = Color3.fromRGB(80, 0, 0), ClockTime = 0, Brightness = 0.3 },
            CC = { TintColor = Color3.fromRGB(255, 50, 50), Saturation = 0.5 },
            Atmosphere = { Density = 0.35, Color = Color3.fromRGB(125, 125, 125), Decay = Color3.fromRGB(100, 0, 0), Haze = 5, Glare = 0 },
        },
        ["Toxic Wasteland"] = {
            Lighting = { FogColor = Color3.fromRGB(80, 150, 50), FogEnd = 250, OutdoorAmbient = Color3.fromRGB(50, 120, 40), ClockTime = 12, Brightness = 1 },
            CC = { TintColor = Color3.fromRGB(150, 255, 150), Saturation = 0.3 },
            Particle = { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(100, 255, 50)), Size = NumberSequence.new(0.8), Rate = 200, Speed = NumberRange.new(50, 60), Lifetime = NumberRange.new(2, 3), EmissionDirection = Enum.NormalId.Bottom, Transparency = NumberSequence.new(0.5) },
        },
        ["Vaporwave (Synthwave)"] = {
            Lighting = { FogColor = Color3.fromRGB(200, 50, 255), FogEnd = 500, OutdoorAmbient = Color3.fromRGB(150, 0, 200), ClockTime = 20, Brightness = 1 },
            CC = { TintColor = Color3.fromRGB(255, 100, 255), Saturation = 0.5 },
        },
        ["Midnight (Pitch Black)"] = {
            Lighting = { FogColor = Color3.fromRGB(0, 0, 0), FogEnd = 100, OutdoorAmbient = Color3.fromRGB(0, 0, 0), Brightness = 0, ClockTime = 0 },
            CC = { TintColor = Color3.fromRGB(50, 50, 50), Saturation = -0.8 },
        },

        ["DBD (Misty Night)"] = {
            Lighting = {
                FogColor = Color3.fromRGB(70, 82, 100), FogStart = 5, FogEnd = 190,
                OutdoorAmbient = Color3.fromRGB(80, 92, 112), Ambient = Color3.fromRGB(62, 72, 90),
                Brightness = 0.95, ClockTime = 3.5, ExposureCompensation = 0.05,
                ColorShift_Top = Color3.fromRGB(70, 95, 140), ColorShift_Bottom = Color3.fromRGB(25, 32, 46),
                EnvironmentDiffuseScale = 0.5, EnvironmentSpecularScale = 0.3, GlobalShadows = true,
            },
            Atmosphere = { Density = 0.66, Offset = 0.2, Color = Color3.fromRGB(100, 114, 135), Decay = Color3.fromRGB(50, 60, 80), Haze = 6.5, Glare = 0 },
            CC = { TintColor = Color3.fromRGB(215, 225, 240), Saturation = -0.2, Brightness = 0.03 },
            Bloom = { Intensity = 0.3, Size = 24, Threshold = 1.1 },
            DOF = { FarIntensity = 0.2, FocusDistance = 55, InFocusRadius = 45, NearIntensity = 0 },
            Particle = { Texture = SMOKE, AnchorSize = Vector3.new(260, 1, 260), CameraOffset = Vector3.new(0, 9, -6), Color = ColorSequence.new(Color3.fromRGB(170, 185, 205)), Size = NumberSequence.new(20), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.74), NumberSequenceKeypoint.new(0.75, 0.78), NumberSequenceKeypoint.new(1, 1) }), Rate = 60, Speed = NumberRange.new(2, 5), Lifetime = NumberRange.new(10, 14), EmissionDirection = Enum.NormalId.Front, Acceleration = Vector3.new(3, 0, 1), SpreadAngle = Vector2.new(180, 180), RotSpeed = NumberRange.new(-8, 8), LightEmission = 0 },
            Extra = {
                { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(190, 205, 225)), Size = NumberSequence.new(0.2), Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.5), NumberSequenceKeypoint.new(0.8, 0.6), NumberSequenceKeypoint.new(1, 1) }), Rate = 28, Speed = NumberRange.new(1, 3), Lifetime = NumberRange.new(6, 10), EmissionDirection = Enum.NormalId.Front, Acceleration = Vector3.new(1.5, 0.6, 1), SpreadAngle = Vector2.new(180, 180), LightEmission = 0.4 },
            },
        },
    }
    local ORDER = {
        "Default", "Christmas (Snow)", "Heavy Rain (Storm)", "Autumn (Musim Gugur)", "Cherry Blossom (Sakura)",
        "Sunset (Golden Hour)", "Blood Moon (Spooky)", "Toxic Wasteland", "Vaporwave (Synthwave)",
        "Midnight (Pitch Black)", "DBD (Misty Night)",
    }

    local function addEmitter(anchor, name, props)
        local pe = Instance.new("ParticleEmitter")
        pe.Name = name
        pe.Enabled = true
        pe.EmissionDirection = Enum.NormalId.Bottom
        pe.LockedToPart = false
        pe.ZOffset = 2
        pe.LightEmission = 0.25
        pe.SpreadAngle = Vector2.new(10, 10)
        pcall(function() pe.Shape = Enum.ParticleEmitterShape.Box end)
        pcall(function() pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume end)
        for k, v in pairs(props) do
            if k ~= "AnchorSize" and k ~= "CameraOffset" then pcall(function() pe[k] = v end) end
        end
        pe.Parent = anchor
        return pe
    end

    local function clearWeather()
        for _, nm in ipairs({ "TianWeatherCC", "TianWeatherAtmosphere", "TianWeatherBloom", "TianWeatherDOF" }) do
            local o = Lighting:FindFirstChild(nm)
            if o then o:Destroy() end
        end
        local a = genv.TianWeatherAnchor
        if a and a.Parent then a:Destroy() end
        genv.TianWeatherAnchor = nil
    end

    local function applyWeather(themeName)
        clearWeather()
        local theme = PRESETS[themeName] or PRESETS["Default"]
        if theme.Atmosphere then
            local atm = Instance.new("Atmosphere")
            atm.Name = "TianWeatherAtmosphere"
            for k, v in pairs(theme.Atmosphere) do pcall(function() atm[k] = v end) end
            atm.Parent = Lighting
        end
        if theme.CC then
            local cc = Instance.new("ColorCorrectionEffect")
            cc.Name = "TianWeatherCC"
            for k, v in pairs(theme.CC) do pcall(function() cc[k] = v end) end
            cc.Parent = Lighting
        end
        if theme.Bloom then
            local bl = Instance.new("BloomEffect")
            bl.Name = "TianWeatherBloom"
            for k, v in pairs(theme.Bloom) do pcall(function() bl[k] = v end) end
            bl.Parent = Lighting
        end
        if theme.DOF then
            local df = Instance.new("DepthOfFieldEffect")
            df.Name = "TianWeatherDOF"
            for k, v in pairs(theme.DOF) do pcall(function() df[k] = v end) end
            df.Parent = Lighting
        end
        if theme.Lighting then
            for k, v in pairs(ORIGINAL) do pcall(function() Lighting[k] = v end) end
            for k, v in pairs(theme.Lighting) do pcall(function() Lighting[k] = v end) end
        else
            for k, v in pairs(ORIGINAL) do pcall(function() Lighting[k] = v end) end
        end
        if theme.Particle then
            local P = theme.Particle
            local anchor = Instance.new("Part")
            anchor.Name = "TianWeatherAnchor"
            anchor.Transparency = 1
            anchor.CanCollide = false
            anchor.CanQuery = false
            anchor.CanTouch = false
            anchor.Anchored = true
            anchor.Size = P.AnchorSize or Vector3.new(120, 1, 120)
            anchor:SetAttribute("OffX", P.CameraOffset and P.CameraOffset.X or 0)
            anchor:SetAttribute("OffY", P.CameraOffset and P.CameraOffset.Y or 30)
            anchor:SetAttribute("OffZ", P.CameraOffset and P.CameraOffset.Z or 0)
            addEmitter(anchor, "TianWeatherEmitter", P)
            if theme.Extra then
                for i, ex in ipairs(theme.Extra) do addEmitter(anchor, "TianExtra" .. i, ex) end
            end
            if themeName == "Heavy Rain (Storm)" then
                addEmitter(anchor, "TianRainNear", { Texture = SPARK, Color = ColorSequence.new(Color3.fromRGB(230, 240, 255)), Transparency = NumberSequence.new(0), Size = NumberSequence.new(1.65), Squash = NumberSequence.new(20), Rate = 1800, Speed = NumberRange.new(70, 95), Lifetime = NumberRange.new(0.75, 1.05), Acceleration = Vector3.new(-24, -90, 0), SpreadAngle = Vector2.new(2, 2), ZOffset = 6, LightEmission = 1 })
                addEmitter(anchor, "TianRainSheet", { Texture = SMOKE, Color = ColorSequence.new(Color3.fromRGB(170, 195, 225)), Transparency = NumberSequence.new(0.45), Size = NumberSequence.new(3.2), Squash = NumberSequence.new(7), Rate = 650, Speed = NumberRange.new(45, 65), Lifetime = NumberRange.new(1.0, 1.5), Acceleration = Vector3.new(-14, -55, 0), SpreadAngle = Vector2.new(8, 8), ZOffset = 3, LightEmission = 0.35 })
            elseif themeName == "Autumn (Musim Gugur)" then
                addEmitter(anchor, "TianBigLeaves", { Texture = SPARK, Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 205, 55)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(230, 95, 25)), ColorSequenceKeypoint.new(0.7, Color3.fromRGB(165, 65, 20)), ColorSequenceKeypoint.new(1, Color3.fromRGB(110, 40, 8)) }), Transparency = NumberSequence.new(0), Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.4), NumberSequenceKeypoint.new(0.5, 3.1), NumberSequenceKeypoint.new(1, 1.8) }), Squash = NumberSequence.new(4.5), Rate = 150, Speed = NumberRange.new(5, 10), Lifetime = NumberRange.new(8, 12), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-280, 280), Acceleration = Vector3.new(24, -5, 10), SpreadAngle = Vector2.new(45, 45), ZOffset = 5, LightEmission = 0.65 })
            end
            anchor.Parent = workspace
            genv.TianWeatherAnchor = anchor
        end
    end

    setConn("Tian_WeatherAnchor", RunService.RenderStepped:Connect(function()
        local anchor = genv.TianWeatherAnchor
        local cam = workspace.CurrentCamera
        if not anchor or not anchor.Parent or not cam then return end
        local off = Vector3.new(anchor:GetAttribute("OffX") or 0, anchor:GetAttribute("OffY") or 30, anchor:GetAttribute("OffZ") or 0)
        anchor.CFrame = CFrame.new(cam.CFrame.Position + cam.CFrame.RightVector * off.X + Vector3.new(0, off.Y, 0) + cam.CFrame.LookVector * math.abs(off.Z))
    end))

    local selected = "Default"
    local WeatherSection = CreateSection(VisualTab, "WEATHER & SKY", false)
    TianHubState.CreateDropdown(WeatherSection, "Theme", ORDER, "Default", function(v)
        selected = v
        applyWeather(v)
    end)

    local DbdSection = CreateSection(VisualTab, "DBD SKY", false)
    CreateToggle(DbdSection, "DBD Sky Effect", false, function(v)
        if v then
            applyWeather("DBD (Misty Night)")
        else
            applyWeather(selected == "DBD (Misty Night)" and "Default" or selected)
        end
    end)
end, function(e) logQuiet("[TianHub] weather error: " .. tostring(e)) end)



xpcall(function()
    -- TIANHUB FAKE AVATAR — includes 15 avatar presets.
    local FakeAvatarSection = CreateSection(VisualTab, "FAKE AVATAR", false)
    local FakeAvatarEnabled = false
    local SelectedFakeAva = LocalPlayer.UserId
    local UsernameInput = ""
    local FakeAvatarPresets = {
        "Self Avatar", "xn1vyu", "nurblomst2013", "kino_yk", "nvratee",
        "Sakaryle", "Grouchy1400", "Kill_xsu", "Jahxure", "IIIlIIllIlIIIlII",
        "LordTherion", "xKami3D", "116vv", "444jamesss", "kiicaine",
        "fluvvvvy", "laikaa116", "d4vourz", "penyihirkoji", "itzSannz",
        "cinhsi", "ausenndipity", "GatoVeZ77", "y0urchocoo", "REZZ_MODEO",
        "Rev_Z6p", "4Dliii", "EDENinabobo", "farrooy", "judann_7",
        "ottawa4321", "kazeewww", "erxzha", "lakotree_Doang", "ybvarrr",
        "ba1mmms", "Anett_oooo",
    }
    local FakeAvatarUserIdCache = { ["Self Avatar"] = LocalPlayer.UserId }
    local function GetFakeAvatarUserId(name)
        if name == "Self Avatar" then return LocalPlayer.UserId end
        local cached = FakeAvatarUserIdCache[name]
        if cached then return cached end
        local userId = Players:GetUserIdFromNameAsync(name)
        FakeAvatarUserIdCache[name] = userId
        return userId
    end

    -- ===== ENGINE MORPH (kode Tian) =====
    local function ApplyMorph(targetId)
        local character = LocalPlayer.Character
        local head = character and character:FindFirstChild("Head")
        if not character then return false, "Karakter tidak ditemukan!" end

        local success, appearance = pcall(function() return Players:GetCharacterAppearanceAsync(targetId) end)
        if not success or not appearance then return false, "Gagal memuat aset dari server!" end

        local successDesc, desc = pcall(function() return Players:GetHumanoidDescriptionFromUserId(targetId) end)

        for _, v in pairs(character:GetChildren()) do
            if v:IsA("Accessory") or v:IsA("CharacterMesh") or v:IsA("ShirtGraphic") then
                v:Destroy()
            end
        end

        if successDesc and desc then
            local bc = character:FindFirstChildOfClass("BodyColors")
            if not bc then
                bc = Instance.new("BodyColors", character)
            end
            bc.HeadColor3 = desc.HeadColor
            bc.LeftArmColor3 = desc.LeftArmColor
            bc.RightArmColor3 = desc.RightArmColor
            bc.LeftLegColor3 = desc.LeftLegColor
            bc.RightLegColor3 = desc.RightLegColor
            bc.TorsoColor3 = desc.TorsoColor
        else
            local targetBc = appearance:FindFirstChildOfClass("BodyColors")
            if targetBc then
                local currentBc = character:FindFirstChildOfClass("BodyColors")
                if currentBc then currentBc:Destroy() end
                targetBc:Clone().Parent = character
            end
        end

        local rightLeg = character:FindFirstChild("Right Leg")
        if rightLeg then
            rightLeg.Transparency = 0
            for _, v in pairs(rightLeg:GetChildren()) do
                if v:IsA("SpecialMesh") or v:IsA("BlockMesh") or v:IsA("CylinderMesh") then v:Destroy() end
            end
        end

        local targetShirt, targetPants, targetGraphic
        for _, v in pairs(appearance:GetDescendants()) do
            if v:IsA("Shirt") then targetShirt = v end
            if v:IsA("Pants") then targetPants = v end
            if v:IsA("ShirtGraphic") then targetGraphic = v end
        end

        local myShirt = character:FindFirstChildOfClass("Shirt")
        if targetShirt then
            if not myShirt then myShirt = Instance.new("Shirt", character) end
            myShirt.ShirtTemplate = targetShirt.ShirtTemplate
        elseif myShirt then myShirt:Destroy() end

        local myPants = character:FindFirstChildOfClass("Pants")
        if targetPants then
            if not myPants then myPants = Instance.new("Pants", character) end
            myPants.PantsTemplate = targetPants.PantsTemplate
        elseif myPants then myPants:Destroy() end

        local myGraphic = character:FindFirstChildOfClass("ShirtGraphic")
        if targetGraphic then
            if not myGraphic then myGraphic = Instance.new("ShirtGraphic", character) end
            myGraphic.Graphic = targetGraphic.Graphic
        elseif myGraphic then myGraphic:Destroy() end

        if head then
            head.Transparency = 0
            for _, v in pairs(head:GetChildren()) do
                if v:IsA("SpecialMesh") or v:IsA("BlockMesh") or v:IsA("CylinderMesh") or v:IsA("Decal") then v:Destroy() end
            end
            local targetFace, targetHeadMesh
            for _, v in pairs(appearance:GetDescendants()) do
                if v:IsA("Decal") and v.Name:lower() == "face" then targetFace = v
                elseif (v:IsA("SpecialMesh") or v:IsA("BlockMesh") or v:IsA("CylinderMesh")) and not v:FindFirstAncestorOfClass("Accessory") then targetHeadMesh = v end
            end

            if targetFace then targetFace:Clone().Parent = head
            else Instance.new("Decal", head).Texture = "rbxasset://textures/face.png" end

            if targetHeadMesh then targetHeadMesh:Clone().Parent = head
            else
                local dm = Instance.new("SpecialMesh", head)
                dm.MeshType = Enum.MeshType.Head; dm.Scale = Vector3.new(1.25, 1.25, 1.25)
            end
        end

        for _, item in pairs(appearance:GetDescendants()) do
            if item:IsA("CharacterMesh") then
                item:Clone().Parent = character
            elseif item:IsA("Accessory") then
                local isLayeredClothing = false
                for _, v in pairs(item:GetDescendants()) do
                    if v:IsA("WrapLayer") or v:IsA("WrapTarget") then
                        isLayeredClothing = true
                        break
                    end
                end

                if not isLayeredClothing then
                    local clone = item:Clone()
                    local handle = clone:FindFirstChild("Handle")
                    if handle then
                        -- aksesoris cuma hiasan: jangan punya tabrakan/berat, biar gak nyangkut
                        for _, part in pairs(clone:GetDescendants()) do
                            if part:IsA("BasePart") then
                                part.Anchored = false
                                part.CanCollide = false
                                part.CanTouch = false
                                part.CanQuery = false
                                part.Massless = true
                            end
                        end
                        for _, w in pairs(handle:GetChildren()) do
                            if w:IsA("Weld") or w:IsA("WeldConstraint") or w:IsA("Motor6D") then w:Destroy() end
                        end

                        local accAtt = handle:FindFirstChildOfClass("Attachment")
                        local charAtt = accAtt and character:FindFirstChild(accAtt.Name, true)

                        local weld = Instance.new("Weld")
                        weld.Name = "AccessoryWeld"
                        if charAtt then
                            weld.Part0 = charAtt.Parent; weld.Part1 = handle; weld.C0 = charAtt.CFrame; weld.C1 = accAtt.CFrame
                        elseif head then
                            weld.Part0 = head; weld.Part1 = handle; weld.C0 = CFrame.new(0, 0.5, 0); weld.C1 = clone.AttachmentPoint or CFrame.new()
                        end
                        weld.Parent = handle
                        clone.Parent = character -- dipasang setelah weld siap
                    end
                end
            end
        end

        return true, "Morph berhasil diterapkan!"
    end

    local MorphApplied = false -- true kalau karakter sedang pakai avatar orang lain

    local function ApplyFakeAvatar()
        if not LocalPlayer.Character or not SelectedFakeAva then return end
        local requestedUserId = SelectedFakeAva
        -- "Self Avatar" tanpa morph sebelumnya: karakter jangan diutak-atik
        if requestedUserId == LocalPlayer.UserId and not MorphApplied then return end
        task.spawn(function()
            local ok, success, msg = pcall(ApplyMorph, requestedUserId)
            if not ok then
                ShowToast("Fake Avatar", "Error: " .. tostring(success))
            elseif not success then
                ShowToast("Fake Avatar", tostring(msg))
            else
                MorphApplied = requestedUserId ~= LocalPlayer.UserId
                ShowToast("Fake Avatar", "Preset berhasil diterapkan")
            end
        end)
    end


    local function resolveFakeAvatarName(name)
        if name == "Self Avatar" then
            SelectedFakeAva = LocalPlayer.UserId
            if FakeAvatarEnabled then ApplyFakeAvatar() end
            return
        end
        task.spawn(function()
            local ok, userId = pcall(function() return GetFakeAvatarUserId(name) end)
            if not ok or not userId then
                ShowToast("Fake Avatar", "Username tidak ditemukan: " .. tostring(name))
                return
            end
            SelectedFakeAva = userId
            if FakeAvatarEnabled then ApplyFakeAvatar() end
        end)
    end

    TianHubState.CreateDropdown(FakeAvatarSection, "Fake Avatar Preset", FakeAvatarPresets, "Self Avatar", function(option)
        local name = type(option) == "table" and option[1] or option
        if name then resolveFakeAvatarName(name) end
    end, function(name)
            return GetFakeAvatarUserId(name)
    end)
    CreateToggle(FakeAvatarSection, "Enable Fake Avatar", false, function(state)
        FakeAvatarEnabled = state
        if state then
            ApplyFakeAvatar()
        else
            -- matiin fake avatar = balikin avatar asli (sama kayak Restore di Tian)
            -- belum pernah morph (mis. load config dengan toggle OFF): jangan lakukan apa-apa
            if not MorphApplied then return end
            MorphApplied = false
            task.spawn(function()
                local ok, success = pcall(ApplyMorph, LocalPlayer.UserId)
                ShowToast("Fake Avatar", (ok and success) and "Avatar dikembalikan" or "Gagal mengembalikan avatar")
            end)
        end
    end)
    CreateTextBox(FakeAvatarSection, "Fake Avatar Via Username", "username (tanpa @)", function(value)
        UsernameInput = tostring(value or ""):gsub("^@", "")
    end)
    CreateButton(FakeAvatarSection, "Apply From Username", function()
        if UsernameInput == "" then
            ShowToast("Fake Avatar", "Masukkan username dulu!")
            return
        end
        task.spawn(function()
            local ok, userId = pcall(function() return GetFakeAvatarUserId(UsernameInput) end)
            if not ok or not userId then
                ShowToast("Fake Avatar", "Username tidak ditemukan: " .. UsernameInput)
                return
            end
            SelectedFakeAva = userId
            -- nyalakan toggle "Enable Fake Avatar" juga (biar tampilannya ON, bukan cuma flag internal)
            local reg = ToggleRegistry["enable_fake_avatar"]
            if reg and reg.setState then
                reg.setState(true) -- callback toggle yang menerapkan morph
            else
                FakeAvatarEnabled = true
                ApplyFakeAvatar()
            end
            ShowToast("Fake Avatar", "Applied: @" .. UsernameInput)
        end)
    end, true)
    LocalPlayer.CharacterAdded:Connect(function()
        MorphApplied = false -- karakter baru masih asli
        if FakeAvatarEnabled then task.wait(1); ApplyFakeAvatar() end
    end)

    -- Aksesoris hasil morph (rambut, topeng, dll) dan Dragon Wings disembunyikan dari KAMERA SENDIRI saat
    -- kamera ada di dalam kepala (first person), supaya layar tidak ketutup. Hanya lokal: pemain lain tetap melihatnya.
    do
        local FP_DIST = 1.2
        -- Rambut/aksesoris TIDAK PERNAH disembunyikan (ubah ke true kalau mau disembunyikan di first person).
        local HideFP = false
        local parts, nextScan, wasHidden = {}, 0, false
        local function rescan(char)
            parts = {}
            for _, d in ipairs(char:GetDescendants()) do
                if d:IsA("BasePart") and d:FindFirstAncestorOfClass("Accessory") then parts[#parts + 1] = d end
            end
            local wings = workspace:FindFirstChild("TianDragonWings")
            if wings then
                for _, d in ipairs(wings:GetDescendants()) do
                    if d:IsA("BasePart") then parts[#parts + 1] = d end
                end
            end
        end
        local function setHidden(on)
            for _, part in ipairs(parts) do
                if part.Parent then part.LocalTransparencyModifier = on and 1 or 0 end
            end
        end
        pcall(function() RunService:UnbindFromRenderStep("TianFPHide") end)
        RunService:BindToRenderStep("TianFPHide", Enum.RenderPriority.Camera.Value + 2, function()
            local char = LocalPlayer.Character
            local head = char and char:FindFirstChild("Head")
            local cam = workspace.CurrentCamera
            if not (head and cam) then return end
            if os.clock() >= nextScan then nextScan = os.clock() + 0.5; rescan(char) end
            local zoom = (cam.CFrame.Position - cam.Focus.Position).Magnitude
            if HideFP and (zoom < 1.0 or (cam.CFrame.Position - head.Position).Magnitude < FP_DIST) then
                setHidden(true); wasHidden = true
            elseif wasHidden then
                setHidden(false); wasHidden = false
            end
        end)
        setConn("Tian_FPHide", { Disconnect = function()
            pcall(function() RunService:UnbindFromRenderStep("TianFPHide") end)
        end })
    end

end, function(e) logQuiet("[TianHub] avatar copy error: " .. tostring(e)) end)

-- ===== PRESET AKSESORIS & BODY (dari TianHub) =====
xpcall(function()
    local PresetSection = CreateSection(VisualTab, "PRESET AKSESORIS & BODY", false)
    local InsertServiceSvc = game:GetService("InsertService")
    local PRESET_ACCESSORIES = {
        DelinquentDemon = { name = "Delinquent Demon", id = 14228725502 },
        RoyalCrown8Bit  = { name = "Royal Crown 8-Bit", id = 10159600649 },
    }
    local KORBLOX_MESH_ID = "rbxassetid://101851696"
    local KORBLOX_TEXTURE_ID = "rbxassetid://101851254"
    local active = {
        DelinquentDemon = false, RoyalCrown8Bit = false,
        Headless = false, Korblox = false,
    }

    local function findBodyAttachment(char, attName, ignoreAcc)
        for _, desc in ipairs(char:GetDescendants()) do
            if desc:IsA("Attachment") and desc.Name == attName and not desc:IsDescendantOf(ignoreAcc) then
                if desc.Parent and desc.Parent:IsA("BasePart") then return desc end
            end
        end
        return nil
    end

    local function attachAccessoryClient(char, accClone)
        local handle = accClone:FindFirstChild("Handle")
        if not handle or not handle:IsA("BasePart") then accClone:Destroy() return end
        handle.Anchored = false
        handle.CanCollide = false
        handle.Massless = true
        for _, child in ipairs(handle:GetChildren()) do
            if child:IsA("Weld") or child:IsA("WeldConstraint") or child:IsA("Motor6D") then child:Destroy() end
        end
        accClone.Parent = char
        for _, child in ipairs(handle:GetChildren()) do
            if child:IsA("Attachment") then
                local bodyAtt = findBodyAttachment(char, child.Name, accClone)
                if bodyAtt then
                    handle.CFrame = bodyAtt.WorldCFrame * child.CFrame:Inverse()
                    local weld = Instance.new("Weld")
                    weld.Name = "AccessoryWeld"
                    weld.Part0 = handle
                    weld.Part1 = bodyAtt.Parent
                    weld.C0 = child.CFrame
                    weld.C1 = bodyAtt.CFrame
                    weld.Parent = handle
                    break
                end
            end
        end
    end

    local function loadAccessoryByAssetId(assetId)
        local ok, objects = pcall(function() return game:GetObjects("rbxassetid://" .. tostring(assetId)) end)
        if ok and objects and objects[1] then
            local obj = objects[1]
            if obj:IsA("Accessory") then return obj end
            local nested = obj:FindFirstChildWhichIsA("Accessory", true)
            if nested then
                local cloned = nested:Clone()
                obj:Destroy()
                return cloned
            end
            obj:Destroy()
        end
        local okInsert, model = pcall(function() return InsertServiceSvc:LoadAsset(assetId) end)
        if okInsert and model then
            local acc = model:FindFirstChildWhichIsA("Accessory", true)
            if acc then
                local cloned = acc:Clone()
                model:Destroy()
                return cloned
            end
            model:Destroy()
        end
        return nil
    end

    local function applyPresetAccessory(key, enabled)
        local char = LocalPlayer.Character
        if not char then return false, "Character tidak ditemukan" end
        local info = PRESET_ACCESSORIES[key]
        if not info then return false, "Preset tidak valid" end
        for _, child in ipairs(char:GetChildren()) do
            if child:IsA("Accessory") and child:GetAttribute("PresetTag") == key then child:Destroy() end
        end
        if not enabled then return true, info.name .. " dilepas" end
        local acc = loadAccessoryByAssetId(info.id)
        if not acc then return false, "Gagal memuat " .. info.name end
        acc:SetAttribute("PresetTag", key)
        attachAccessoryClient(char, acc)
        return true, info.name .. " dipasang!"
    end

    local function applyHeadless(enabled)
        local char = LocalPlayer.Character
        if not char then return false, "Character tidak ditemukan" end
        local head = char:FindFirstChild("Head")
        if not head or not head:IsA("BasePart") then return false, "Head tidak ditemukan" end
        if enabled then
            if head:GetAttribute("OrigTransparency") == nil then
                head:SetAttribute("OrigTransparency", head.Transparency)
            end
            head.Transparency = 1
            for _, child in ipairs(head:GetChildren()) do
                if child:IsA("Decal") then
                    if child:GetAttribute("OrigTransparency") == nil then
                        child:SetAttribute("OrigTransparency", child.Transparency)
                    end
                    child.Transparency = 1
                elseif child:IsA("SurfaceAppearance") then
                    child:Destroy()
                end
            end
            if not head:IsA("MeshPart") then
                local sm = head:FindFirstChildOfClass("SpecialMesh")
                if sm then
                    if sm:GetAttribute("OrigScale") == nil then sm:SetAttribute("OrigScale", tostring(sm.Scale)) end
                    sm.Scale = Vector3.new(0.001, 0.001, 0.001)
                end
            end
            return true, "Headless aktif!"
        end
        local origTrans = head:GetAttribute("OrigTransparency")
        head.Transparency = (origTrans ~= nil) and origTrans or 0
        head:SetAttribute("OrigTransparency", nil)
        for _, child in ipairs(head:GetChildren()) do
            if child:IsA("Decal") then
                local d = child:GetAttribute("OrigTransparency")
                child.Transparency = (d ~= nil) and d or 0
                child:SetAttribute("OrigTransparency", nil)
            end
        end
        if not head:IsA("MeshPart") then
            local sm = head:FindFirstChildOfClass("SpecialMesh")
            if sm then
                local s = sm:GetAttribute("OrigScale")
                if s then
                    local x, y, z = s:match("([^,]+),%s*([^,]+),%s*([^,]+)")
                    if x and y and z then sm.Scale = Vector3.new(tonumber(x), tonumber(y), tonumber(z)) end
                    sm:SetAttribute("OrigScale", nil)
                end
            end
        end
        return true, "Headless dimatikan"
    end

    local function applyKorblox(enabled)
        local char = LocalPlayer.Character
        if not char then return false, "Character tidak ditemukan" end
        local old = char:FindFirstChild("KorbloxRightLegPart")
        if old then old:Destroy() end
        local hum = char:FindFirstChildOfClass("Humanoid")
        local r15Parts = { "RightUpperLeg", "RightLowerLeg", "RightFoot" }
        local rUpper = char:FindFirstChild("RightUpperLeg")
        local r6Leg = char:FindFirstChild("Right Leg")
        if enabled then
            if rUpper and rUpper:IsA("BasePart") then
                for _, partName in ipairs(r15Parts) do
                    local part = char:FindFirstChild(partName)
                    if part and part:IsA("BasePart") then
                        if part:GetAttribute("OrigTransparency") == nil then
                            part:SetAttribute("OrigTransparency", part.Transparency)
                        end
                        part.Transparency = 1
                        for _, child in ipairs(part:GetChildren()) do
                            if child:IsA("SurfaceAppearance") or child:IsA("Decal") then child:Destroy() end
                        end
                    end
                end
                local hs = (hum and hum:FindFirstChild("BodyHeightScale")) and hum.BodyHeightScale.Value or 1
                local ws = (hum and hum:FindFirstChild("BodyWidthScale")) and hum.BodyWidthScale.Value or 1
                local ds = (hum and hum:FindFirstChild("BodyDepthScale")) and hum.BodyDepthScale.Value or 1
                local kPart = Instance.new("Part")
                kPart.Name = "KorbloxRightLegPart"
                kPart.Size = Vector3.new(1, 2, 1)
                kPart.Color = Color3.fromRGB(255, 255, 255)
                kPart.Material = Enum.Material.SmoothPlastic
                kPart.CanCollide = false
                kPart.CanQuery = false
                kPart.CanTouch = false
                kPart.Massless = true
                local kMesh = Instance.new("SpecialMesh")
                kMesh.Name = "KorbloxMesh"
                kMesh.MeshType = Enum.MeshType.FileMesh
                kMesh.MeshId = KORBLOX_MESH_ID
                kMesh.TextureId = KORBLOX_TEXTURE_ID
                kMesh.VertexColor = Vector3.new(1, 1, 1)
                kMesh.Scale = Vector3.new(ws, hs, ds)
                kMesh.Parent = kPart
                local hipAtt = rUpper:FindFirstChild("RightHipRigAttachment")
                local offsetY = hipAtt and (hipAtt.Position.Y - (0.92 * hs)) or (-0.5 * hs)
                kPart.CFrame = rUpper.CFrame * CFrame.new(0, offsetY, 0)
                kPart.Parent = char
                local kWeld = Instance.new("Weld")
                kWeld.Name = "KorbloxWeld"
                kWeld.Part0 = rUpper
                kWeld.Part1 = kPart
                kWeld.C0 = CFrame.new(0, offsetY, 0)
                kWeld.C1 = CFrame.new(0, 0, 0)
                kWeld.Parent = kPart
                return true, "Korblox Right Leg aktif!"
            elseif r6Leg and r6Leg:IsA("BasePart") then
                for _, item in ipairs(char:GetChildren()) do
                    if item:IsA("CharacterMesh") and item.BodyPart == Enum.BodyPart.RightLeg then item:Destroy() end
                end
                if r6Leg:GetAttribute("OrigColor") == nil then r6Leg:SetAttribute("OrigColor", r6Leg.Color:ToHex()) end
                r6Leg.Color = Color3.fromRGB(255, 255, 255)
                local ex = r6Leg:FindFirstChild("KorbloxMesh")
                if ex then ex:Destroy() end
                local kMesh = Instance.new("SpecialMesh")
                kMesh.Name = "KorbloxMesh"
                kMesh.MeshType = Enum.MeshType.FileMesh
                kMesh.MeshId = KORBLOX_MESH_ID
                kMesh.TextureId = KORBLOX_TEXTURE_ID
                kMesh.VertexColor = Vector3.new(1, 1, 1)
                kMesh.Parent = r6Leg
                return true, "Korblox Right Leg aktif!"
            end
            return false, "Right Leg tidak ditemukan"
        end
        for _, partName in ipairs(r15Parts) do
            local part = char:FindFirstChild(partName)
            if part and part:IsA("BasePart") then
                local o = part:GetAttribute("OrigTransparency")
                part.Transparency = (o ~= nil) and o or 0
                part:SetAttribute("OrigTransparency", nil)
            end
        end
        if r6Leg and r6Leg:IsA("BasePart") then
            local km = r6Leg:FindFirstChild("KorbloxMesh")
            if km then km:Destroy() end
            local hex = r6Leg:GetAttribute("OrigColor")
            if hex then
                r6Leg.Color = Color3.fromHex(hex)
                r6Leg:SetAttribute("OrigColor", nil)
            end
        end
        return true, "Korblox dimatikan"
    end

    local function registerPreset(key, label)
        CreateToggle(PresetSection, label, false, function(state)
            if active[key] == state then return end
            active[key] = state
            task.spawn(function()
                local ok, msg
                if key == "Headless" then ok, msg = applyHeadless(state)
                elseif key == "Korblox" then ok, msg = applyKorblox(state)
                else ok, msg = applyPresetAccessory(key, state) end
                ShowToast("Preset", tostring(msg))
            end)
        end)
    end
    registerPreset("DelinquentDemon", "Delinquent Demon")
    registerPreset("RoyalCrown8Bit", "Royal Crown 8-Bit")
    registerPreset("Headless", "Headless")
    registerPreset("Korblox", "Korblox Right Leg")

    -- ===== DRAGON WINGS (dari TianHub) =====
    do
        local RunServiceSvc = game:GetService("RunService")
        local V3, W = Vector3.new, Color3.fromRGB
        local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
        local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
        local DW = { on = false, color = W(150, 110, 255), size = 90, folder = nil, conn = nil, extra = {}, token = 0 }

        local function fxPart(p)
            local x = Instance.new("Part")
            x.Anchored = false; x.CanCollide = false; x.CanQuery = false; x.CanTouch = false
            x.Massless = true; x.CastShadow = false
            x.Material = Enum.Material.Neon
            x.TopSurface = Enum.SurfaceType.Smooth; x.BottomSurface = Enum.SurfaceType.Smooth
            x.Size = V3(0.2, 0.2, 0.2)
            for k, v in pairs(p) do x[k] = v end
            return x
        end
        local function fxWedge(color, mat, tr)
            local x = Instance.new("WedgePart")
            x.Anchored = false; x.CanCollide = false; x.CanQuery = false; x.CanTouch = false
            x.Massless = true; x.CastShadow = false
            x.Material = mat or Enum.Material.Neon
            x.Color = color; x.Transparency = tr or 0
            x.TopSurface = Enum.SurfaceType.Smooth; x.BottomSurface = Enum.SurfaceType.Smooth
            return x
        end
        local function newRig(anchor, c0)
            local r = fxPart({ Name = "r", Transparency = 1, Material = Enum.Material.SmoothPlastic })
            r.CFrame = anchor.CFrame * c0
            r.Parent = DW.folder
            local w = Instance.new("Weld")
            w.Part0 = anchor; w.Part1 = r; w.C0 = c0; w.Parent = r
            return r, w
        end
        local function attach(root, p)
            p.Parent = root
            local wc = Instance.new("WeldConstraint")
            wc.Part0 = root; wc.Part1 = p; wc.Parent = p
            return p
        end
        local function tri(root, a, b, c, color, mat, tr, th)
            local cf = root.CFrame
            a, b, c = cf:PointToWorldSpace(a), cf:PointToWorldSpace(b), cf:PointToWorldSpace(c)
            local ab, ac, bc = b - a, c - a, c - b
            local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
            if abd > acd and abd > bcd then c, a = a, c
            elseif acd > bcd and acd > abd then a, b = b, a end
            ab, ac, bc = b - a, c - a, c - b
            local cr = ac:Cross(ab)
            if cr.Magnitude < 1e-4 or bc.Magnitude < 1e-4 then return end
            local right = cr.Unit
            local up = bc:Cross(right).Unit
            local back = bc.Unit
            local height = math.abs(ab:Dot(up))
            th = th or 0.04
            local w1 = fxWedge(color, mat, tr)
            w1.Size = V3(th, math.max(height, 0.01), math.max(math.abs(ab:Dot(back)), 0.01))
            w1.CFrame = CFrame.fromMatrix((a + b) / 2, right, up, back)
            attach(root, w1)
            local w2 = fxWedge(color, mat, tr)
            w2.Size = V3(th, math.max(height, 0.01), math.max(math.abs(ac:Dot(back)), 0.01))
            w2.CFrame = CFrame.fromMatrix((a + c) / 2, -right, up, -back)
            attach(root, w2)
        end
        local function emitter(parent, p)
            local e = Instance.new("ParticleEmitter")
            e.Texture = p.tex or SPARK
            e.Rate = p.rate or 10
            e.Lifetime = NumberRange.new(p.life1 or 1, p.life2 or p.life1 or 1)
            e.Speed = NumberRange.new(p.s1 or 1, p.s2 or p.s1 or 1)
            e.Size = NumberSequence.new(p.size or 0.4, p.size2 or 0)
            e.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, p.t0 or 0.2),
                NumberSequenceKeypoint.new(0.7, p.t1 or 0.5),
                NumberSequenceKeypoint.new(1, 1),
            })
            e.LightEmission = p.glow or 0.8
            e.Color = ColorSequence.new(p.color)
            e.Rotation = NumberRange.new(0, 360)
            local rs = p.rot or 60
            e.RotSpeed = NumberRange.new(-rs, rs)
            local sp = p.spread or 180
            e.SpreadAngle = Vector2.new(sp, sp)
            e.Parent = parent
            return e
        end

        local function buildMembrane(root, side, k, acc, stars)
            local SX, SY = 0.8, 0.85
            -- titik 3D: z naik ke arah ujung sayap supaya lengkung ke belakang (bukan datar)
            local function P(x, y, zz) return V3(x * side * k * SX, y * k * SY, (zz or 0) * k) end
            local Sh = P(0.1, 0, 0)
            local Wr = P(2.1, 1.1, 0.35)
            local Cn = P(4.2, 0.9, 0.7)
            local T = { P(0.2, -0.9, 0.1), P(1.3, -1.9, 0.3), P(2.7, -2.4, 0.5), P(4.1, -2.2, 0.7), P(5.2, -1.4, 0.85) }
            local boneCol, edge = W(20, 12, 36), W(245, 238, 255)
            local h, sat = acc:ToHSV()
            local light = Color3.fromHSV(h, math.clamp(sat - 0.05, 0, 1), 1)
            local dark  = Color3.fromHSV(h, math.clamp(sat + 0.2, 0, 1), 0.72)
            local memMat, memTr, memTh = Enum.Material.SmoothPlastic, 0.1, 0.07 * k

            local function ball(p, d, col, mat)
                local b = fxPart({ Shape = Enum.PartType.Ball, Size = V3(d, d, d), Color = col, Material = mat })
                b.CFrame = root.CFrame * CFrame.new(p)
                attach(root, b)
            end
            -- batang silinder 3D, ujungnya ditutup bola biar sambungan mulus
            local function bar(a, b, col, th, mat, caps)
                local d = b - a
                if d.Magnitude < 1e-3 then return end
                local pt = fxPart({ Shape = Enum.PartType.Cylinder, Size = V3(d.Magnitude, th, th), Color = col,
                    Material = mat, Transparency = 0 })
                pt.CFrame = root.CFrame * CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.pi / 2, 0)
                attach(root, pt)
                if caps then ball(a, th * 1.08, col, mat); ball(b, th * 1.08, col, mat) end
            end

            -- tulang utama (tebal, 3D)
            local spike = Wr + V3(0.1 * side * k, 0.95 * k, 0.15 * k)
            bar(Sh, Wr, boneCol, 0.2 * k, Enum.Material.Metal, true)
            bar(Wr, spike, boneCol, 0.13 * k, Enum.Material.Metal, true)
            bar(Wr, Cn, boneCol, 0.15 * k, Enum.Material.Metal, true)
            bar(Cn, T[5], boneCol, 0.1 * k, Enum.Material.Metal, true)

            local function Vt(i)
                local m = (T[i] + T[i + 1]) / 2
                return m + (Wr - m).Unit * 0.8 * k
            end

            -- membran: warna naik pelan dari gelap (pangkal) ke terang (ujung), bukan belang-belang
            local function panel(a, b, c, u)
                tri(root, a, b, c, dark:Lerp(light, u), memMat, memTr, memTh)
            end
            panel(Sh, T[1], Wr, 0.15)
            for i = 1, 4 do
                local v = Vt(i)
                local u = 0.25 + 0.18 * i
                panel(Wr, T[i], v, u)
                panel(Wr, v, T[i + 1], u)
            end
            panel(Wr, T[5], Cn, 0.9)

            -- jari-jari tulang ke tiap ujung
            for _, t in ipairs(T) do bar(Wr, t, boneCol, 0.09 * k, Enum.Material.Metal, true) end
            -- tepi bergerigi (garis putih tipis, rapi)
            for i = 1, 4 do
                local v = Vt(i)
                bar(T[i], v, edge, 0.05 * k, Enum.Material.Neon, false)
                bar(v, T[i + 1], edge, 0.05 * k, Enum.Material.Neon, false)
            end

            local rnd = Random.new(7 + side)
            for _ = 1, 22 do
                local i = rnd:NextInteger(1, 4)
                local a, b = rnd:NextNumber(), rnd:NextNumber()
                if a + b > 1 then a, b = 1 - a, 1 - b end
                local pos = Wr + (T[i] - Wr) * a + (T[i + 1] - Wr) * b
                local sz = rnd:NextNumber(0.04, 0.08) * k
                local st = fxPart({ Shape = Enum.PartType.Ball, Size = V3(sz, sz, sz), Color = Color3.new(1, 1, 1), Transparency = 0.3 })
                st.CFrame = root.CFrame * CFrame.new(pos + V3(0, 0, 0.06 * k))
                attach(root, st)
                stars[#stars + 1] = st
            end

            local box = fxPart({ Size = V3(6 * k, 4.5 * k, 1.2), Transparency = 1, Material = Enum.Material.SmoothPlastic })
            box.CFrame = root.CFrame * CFrame.new(side * 2.4 * k, -0.6 * k, 0.4 * k)
            attach(root, box)
            local lightAcc = acc:Lerp(Color3.new(1, 1, 1), 0.45)
            emitter(box, { color = lightAcc, rate = 9, life1 = 3, life2 = 5, s1 = 0.1, s2 = 0.4, size = 0.1, size2 = 0.1, t0 = 0.25, t1 = 0.45, glow = 1, rot = 20 })
            emitter(box, { color = W(255, 255, 255), rate = 5, life1 = 3, life2 = 5, s1 = 0.05, s2 = 0.3, size = 0.07, size2 = 0.07, t0 = 0.3, t1 = 0.5, glow = 1, rot = 0 })
            emitter(box, { color = acc, tex = SMOKE, rate = 1.5, life1 = 3, life2 = 4.5, s1 = 0.1, s2 = 0.3, size = 3, size2 = 5, t0 = 0.88, t1 = 0.95, glow = 0.3, rot = 10 })
        end

        local function destroyWings()
            if DW.conn then DW.conn:Disconnect(); DW.conn = nil end
            if DW.folder then pcall(function() DW.folder:Destroy() end); DW.folder = nil end
            for _, o in ipairs(DW.extra) do pcall(function() o:Destroy() end) end
            DW.extra = {}
        end

        local function buildWings()
            destroyWings()
            if not DW.on then return end
            local char = LocalPlayer.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local hrp = char and char:FindFirstChild("HumanoidRootPart")
            if not (char and hum and hrp) then return end
            local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or hrp
            DW.folder = Instance.new("Folder")
            DW.folder.Name = "TianDragonWings"
            DW.folder.Parent = workspace
            local k = DW.size / 100
            local tz = torso.Size.Z / 2 + 0.06
            local rigs, stars = {}, {}
            for _, side in ipairs({ 1, -1 }) do
                local base = CFrame.new(side * 0.3, 0.45, tz)
                local root, w = newRig(torso, base)
                buildMembrane(root, side, k, DW.color, stars)
                rigs[#rigs + 1] = { w = w, side = side, base = base }
            end
            local light = Instance.new("PointLight")
            light.Color = DW.color; light.Range = 14; light.Brightness = 1.2; light.Shadows = false
            light.Parent = torso
            DW.extra[#DW.extra + 1] = light

            local speed, amp, sweep, flapAmt = 0.62, 0.10, 0.12, 0.62
            local ph = 0
            local function wave(p) return math.sin(p) + 0.16 * math.sin(2 * p + 0.8) end
            local t0 = os.clock()
            DW.conn = RunServiceSvc.RenderStepped:Connect(function(dt)
                dt = math.min(dt or 0.016, 0.05)
                local t = os.clock() - t0
                for i, st in ipairs(stars) do
                    if st.Parent then st.Transparency = 0.1 + 0.6 * (0.5 + 0.5 * math.sin(t * 3 + i * 1.7)) end
                end
                ph = ph + dt * speed * 2 * math.pi
                local breathe = math.sin(t * 1.3) * 0.014 + math.sin(t * 0.7) * 0.01
                local a = sweep + wave(ph) * amp + breathe
                local al = 1 - math.exp(-dt * 24)
                for _, r in ipairs(rigs) do
                    local goal = r.base * CFrame.Angles(0, -r.side * a, r.side * wave(ph) * flapAmt * 0.5)
                    r.cur = r.cur and r.cur:Lerp(goal, al) or goal
                    if r.w.Parent then r.w.C0 = r.cur end
                end
            end)
        end

        local function rebuildSoon()
            DW.token = DW.token + 1
            local my = DW.token
            task.delay(0.15, function()
                if DW.token == my then pcall(buildWings) end
            end)
        end

        CreateToggle(PresetSection, "Dragon Wings", false, function(state)
            DW.on = state
            if state then rebuildSoon() else DW.token = DW.token + 1; destroyWings() end
        end)
        CreateColorPicker(PresetSection, "Dragon Wings Color", DW.color, function(c)
            DW.color = c
            if DW.on then rebuildSoon() end
        end)

        LocalPlayer.CharacterAdded:Connect(function()
            destroyWings()
            if DW.on then task.wait(1.8); rebuildSoon() end
        end)
    end

    -- Pasang ulang preset yang aktif setelah respawn.
    LocalPlayer.CharacterAdded:Connect(function()
        task.wait(1.5)
        for key in pairs(PRESET_ACCESSORIES) do
            if active[key] then pcall(applyPresetAccessory, key, true) end
        end
        if active.Headless then pcall(applyHeadless, true) end
        if active.Korblox then pcall(applyKorblox, true) end
    end)
end, function(e) logQuiet("[TianHub] preset avatar error: " .. tostring(e)) end)


local VisualCamera = CreateSection(VisualTab, "FIELD OF VIEW", false)

-- Custom FOV otomatis mengunci FOV pada nilai slider.
local cameraFovState = {
    CustomEnabled = false,
    CustomValue = 90,
    OriginalByCamera = setmetatable({}, { __mode = "k" }),
}

CreateToggle(VisualCamera, "Custom FOV", false, function(enabled)
    cameraFovState.CustomEnabled = enabled and true or false
end)
CreateSlider(VisualCamera, "FOV", 40, 120, 90, " deg", function(v)
    cameraFovState.CustomValue = math.clamp(tonumber(v) or 90, 40, 120)
end)

-- Re-apply camera settings each frame because some games overwrite them.
pcall(function() RunService:UnbindFromRenderStep("Tian_CameraControls") end)
RunService:BindToRenderStep("Tian_CameraControls", Enum.RenderPriority.Last.Value + 2, function()
    local cam = workspace.CurrentCamera
    if not cam then return end

    local targetFov
    if cameraFovState.CustomEnabled then
        targetFov = cameraFovState.CustomValue
    end

    if targetFov then
        if cameraFovState.OriginalByCamera[cam] == nil then
            cameraFovState.OriginalByCamera[cam] = cam.FieldOfView
        end
        if math.abs(cam.FieldOfView - targetFov) > 0.05 then
            cam.FieldOfView = targetFov
        end
    elseif next(cameraFovState.OriginalByCamera) ~= nil then
        for savedCamera, originalFov in pairs(cameraFovState.OriginalByCamera) do
            if savedCamera then
                pcall(function() savedCamera.FieldOfView = originalFov end)
            end
            cameraFovState.OriginalByCamera[savedCamera] = nil
        end
    end
end)

-- Crosshair overlay with compact controls, styled to match TianHub.
xpcall(function()
    local Crosshair = { Enabled = false, Style = "Dot", Size = 8, Thickness = 2, OffsetX = 0, OffsetY = 0, Color = Color3.fromRGB(255, 255, 255), Gui = nil, Parts = {} }
    local function clearCrosshair()
        if Crosshair.Gui then pcall(function() Crosshair.Gui:Destroy() end) end
        Crosshair.Gui = nil
        Crosshair.Parts = {}
    end
    local function makeCrosshair()
        clearCrosshair()
        if not Crosshair.Enabled then return end
        local gui = Instance.new("ScreenGui")
        gui.Name = "TianCrosshairUI"
        gui.IgnoreGuiInset = true
        gui.ResetOnSpawn = false
        gui.DisplayOrder = 999
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.Parent = CoreGui
        Crosshair.Gui = gui
        local function frame(size, position)
            local f = Instance.new("Frame")
            f.BorderSizePixel = 0
            f.BackgroundColor3 = Crosshair.Color
            f.AnchorPoint = Vector2.new(0.5, 0.5)
            f.Size = size
            f.Position = position
            f.ZIndex = 999
            f.Parent = gui
            table.insert(Crosshair.Parts, f)
            return f
        end
        local center = UDim2.new(0.5, Crosshair.OffsetX, 0.5, Crosshair.OffsetY)
        if Crosshair.Style == "Plus" then
            frame(UDim2.fromOffset(Crosshair.Size * 2, Crosshair.Thickness), center)
            frame(UDim2.fromOffset(Crosshair.Thickness, Crosshair.Size * 2), center)
        elseif Crosshair.Style == "Circle" then
            local f = frame(UDim2.fromOffset(Crosshair.Size * 2, Crosshair.Size * 2), center)
            f.BackgroundTransparency = 1
            local stroke = Instance.new("UIStroke")
            stroke.Color = Crosshair.Color
            stroke.Thickness = Crosshair.Thickness
            stroke.Parent = f
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = f
        else
            local f = frame(UDim2.fromOffset(Crosshair.Size, Crosshair.Size), center)
            local corner = Instance.new("UICorner")
            corner.CornerRadius = UDim.new(1, 0)
            corner.Parent = f
        end
    end
    local function refreshCrosshair()
        if not Crosshair.Enabled then clearCrosshair(); return end
        makeCrosshair()
    end
    local CrosshairSection = CreateSection(VisualTab, "CROSSHAIR", false)
    CreateToggle(CrosshairSection, "Enable Crosshair", false, function(v)
        Crosshair.Enabled = v
        refreshCrosshair()
    end)
    setConn("Tian_CrosshairCleanup", LocalPlayer.CharacterAdded:Connect(function()
        task.delay(0.5, function() if Crosshair.Enabled then refreshCrosshair() end end)
    end))
end, function(e) logQuiet("[TianHub] crosshair error: " .. tostring(e)) end)

-- ============================================================
-- TIANHUB KILLER INTEGRATION - STAGE 1: INFINITE LUNGE + AIM LOCK
-- Native TianHub controls for the Killer backend.
-- ============================================================
do
    local KillerCombatState = getgenv().TianHub_KillerCombat or {}
    getgenv().TianHub_KillerCombat = KillerCombatState
    KillerCombatState.InfiniteLunge = KillerCombatState.InfiniteLunge == true

    local lungeOriginal = nil
    local lungeCharacter = nil

    local function isTianHubKiller()
        return LocalPlayer and LocalPlayer.Team and string.lower(LocalPlayer.Team.Name) == "killer"
    end

    local function restoreLunge()
        if lungeCharacter and lungeCharacter.Parent and lungeOriginal ~= nil then
            pcall(function() lungeCharacter:SetAttribute("lungeboost", lungeOriginal) end)
        end
        lungeOriginal = nil
        lungeCharacter = nil
    end

    local function updateInfiniteLunge()
        local character = LocalPlayer.Character
        if not character then restoreLunge(); return end
        if not isTianHubKiller() or not KillerCombatState.InfiniteLunge then
            restoreLunge()
            return
        end
        if lungeCharacter ~= character then
            restoreLunge()
            lungeCharacter = character
            lungeOriginal = character:GetAttribute("lungeboost")
            if lungeOriginal == nil then lungeOriginal = 1 end
        end
        if character:GetAttribute("lungeboost") ~= 999999 then
            pcall(function() character:SetAttribute("lungeboost", 999999) end)
        end
    end

    CreateSection(KillerTab, "KILLER COMBAT", false) -- tetap dibuat agar urutan GroupBox tidak berubah
    local killerAttackSection = CreateSection(KillerTab, "KILLER ATTACK", false)
    CreateToggle(killerAttackSection, "Infinite Lunge (Basic Attack)", KillerCombatState.InfiniteLunge, function(value)
        KillerCombatState.InfiniteLunge = value == true
        if not value then restoreLunge() end
    end)

    setConn("TianHub_KillerCombatStage1", RunService.Heartbeat:Connect(function()
        local ok, err = pcall(function()
            updateInfiniteLunge()
        end)
        if not ok then logQuiet("[TianHub Killer Stage 1] " .. tostring(err)) end
    end))
    setConn("TianHub_KillerCombatCharacter", LocalPlayer.CharacterRemoving:Connect(function(character)
        if lungeCharacter == character then restoreLunge() end
    end))
end

-- ============================================================
-- TIANHUB KILLER INTEGRATION - STAGE 3
-- Ported Killer modules from the integrated source.
-- Stage 1 Infinite Lunge
-- remains single-instance and is intentionally not recreated here.
-- ============================================================
do
    local State = getgenv().TianHub_KillerStage3 or {}
    getgenv().TianHub_KillerStage3 = State
    State.AntiBlind = State.AntiBlind == true
    State.UnlockCarry = State.UnlockCarry == true
    State.AutoStalk = State.AutoStalk == true
    State.AutoHook = State.AutoHook == true
    State.AutoStalkRange = math.clamp(tonumber(State.AutoStalkRange) or 150, 20, 500)
    State.MaskedPower = State.MaskedPower or "Cobra"

    local function isKiller()
        return TianHub_IsKiller(LocalPlayer)
    end
    local function notify(title, message)
        pcall(function() TianHub_Notify(title, message, 2) end)
    end
    local function findRemote(...)
        local node = ReplicatedStorage:FindFirstChild("Remotes")
        for _, name in ipairs({...}) do
            node = node and node:FindFirstChild(name)
        end
        return node
    end

    -- Anti Blind: preserve the existing GotBlinded remote interception behavior.
    local function setupAntiBlind()
        if State.AntiBlindHooked or type(getrawmetatable) ~= "function"
                or type(newcclosure) ~= "function" or type(getnamecallmethod) ~= "function"
                or type(checkcaller) ~= "function" then return end
        local gotBlinded = findRemote("Items", "Flashlight", "GotBlinded")
        if not gotBlinded then return end
        local ok, mt = pcall(getrawmetatable, game)
        if not ok or not mt then return end
        pcall(function()
            if setreadonly then setreadonly(mt, false) end
            local old = mt.__namecall
            mt.__namecall = newcclosure(function(self, ...)
                if State.AntiBlind and not checkcaller() and self == gotBlinded
                        and getnamecallmethod() == "FireServer" and isKiller() then
                    return nil
                end
                return old(self, ...)
            end)
            if setreadonly then setreadonly(mt, true) end
            State.AntiBlindHooked = true
        end)
    end

    -- Unlock skill while carrying: original IsCarrying attribute override.
    local function setupCarryHook()
        if State.CarryHooked or type(getrawmetatable) ~= "function"
                or type(newcclosure) ~= "function" or type(getnamecallmethod) ~= "function"
                or type(checkcaller) ~= "function" then return end
        local ok, mt = pcall(getrawmetatable, game)
        if not ok or not mt then return end
        pcall(function()
            if setreadonly then setreadonly(mt, false) end
            local old = mt.__namecall
            mt.__namecall = newcclosure(function(self, ...)
                local method = getnamecallmethod()
                local args = {...}
                if State.UnlockCarry and not checkcaller() and method == "GetAttribute"
                        and args[1] == "IsCarrying" then return false end
                return old(self, ...)
            end)
            if setreadonly then setreadonly(mt, true) end
            State.CarryHooked = true
        end)
    end

    -- Masked Power selector and actions use the existing game remote names.
    local maskedPowers = {"Cobra", "Richter", "Brandon", "Rabbit", "Alex", "Tony"}
    local function maskedAction(action)
        local event = findRemote("Killers", "Masked", action)
        if not event then notify("Select Masked Power", action .. " remote not found"); return end
        pcall(function()
            if action == "Activatepower" then event:FireServer(State.MaskedPower)
            else event:FireServer() end
        end)
        notify("Select Masked Power", action == "Activatepower" and ("Activated: " .. State.MaskedPower) or "Deactivated")
    end

    -- ===== KILLER ABILITIES: kode asli TianHub (KA_*) =====
    local function KA_IsSurvivor(plr)
        if not plr or not plr.Team or not plr.Team.Name then return false end
        return string.find(string.lower(plr.Team.Name), "survivor", 1, true) ~= nil
    end
    local function KA_GetClosestSurvivor(range, minHealth)
        local root = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
        if not root then return nil end
        local closest, shortest = nil, (range or math.huge)
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character and KA_IsSurvivor(plr) then
                local hum = plr.Character:FindFirstChildOfClass("Humanoid")
                local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
                if hum and hrp and hum.Health > (minHealth or 30) then
                    local d = (hrp.Position - root.Position).Magnitude
                    if d <= shortest then shortest = d; closest = plr end
                end
            end
        end
        return closest
    end

    local stalkConnection
    local function setAutoStalk(enabled)
        State.AutoStalk = enabled == true
        if stalkConnection then pcall(function() stalkConnection:Disconnect() end); stalkConnection = nil end
        if not State.AutoStalk then return end
        stalkConnection = RunService.Heartbeat:Connect(function()
            if not State.AutoStalk then return end
            if not isKiller() then return end
            local target = KA_GetClosestSurvivor(State.AutoStalkRange, 30)
            if not target or not target.Character then return end
            local stalkEvent = ReplicatedStorage:FindFirstChild("Remotes", true)
                and ReplicatedStorage.Remotes:FindFirstChild("Killers", true)
                and ReplicatedStorage.Remotes.Killers:FindFirstChild("Stalker", true)
                and ReplicatedStorage.Remotes.Killers.Stalker:FindFirstChild("StartStalking")
            if stalkEvent then pcall(function() stalkEvent:FireServer(target) end) end
        end)
    end

    -- Auto Hook (carry mode): knock a survivor yourself, carry them, and the hook
    -- fires automatically the moment you are within Hook Range of any hook.
    -- No teleporting. Auto Pickup (if on) handles picking the survivor up.
    local autoHookBusy = false
    local hookCache = { list = {}, at = 0 }
    local function refreshHookCache()
        local now = os.clock()
        if now - hookCache.at < 5 then return end
        hookCache.at = now
        local list = {}
        local map = workspace:FindFirstChild("Map")
        if map then
            for _, obj in ipairs(map:GetDescendants()) do
                if obj:IsA("Model") and obj.Name == "Hook" then
                    local part = obj:FindFirstChild("HookPoint") or obj:FindFirstChild("HookHitbox") or obj:FindFirstChildWhichIsA("BasePart", true)
                    if part then list[#list + 1] = { model = obj, part = part } end
                end
            end
        end
        hookCache.list = list
    end
    local function isCarryingSurvivor(char, myRoot)
        if char:GetAttribute("IsCarrying") or char:GetAttribute("isCarrying") then return true end
        for _, player in ipairs(Players:GetPlayers()) do
            local c = player ~= LocalPlayer and player.Character
            if c and c:GetAttribute("IsCarried") == true then
                local r = c:FindFirstChild("HumanoidRootPart")
                if r and (r.Position - myRoot.Position).Magnitude < 12 then return true end
            end
        end
        return false
    end
    local function doAutoHook()
        if not State.AutoHook or not isKiller() or autoHookBusy then return end
        local char = LocalPlayer.Character
        local myRoot = char and char:FindFirstChild("HumanoidRootPart")
        if not myRoot or not isCarryingSurvivor(char, myRoot) then return end
        refreshHookCache()
        local range = tonumber(State.HookRange) or 8
        local best, bestDist
        for _, hook in ipairs(hookCache.list) do
            if hook.part and hook.part.Parent then
                local d = (hook.part.Position - myRoot.Position).Magnitude
                if d <= range and (not bestDist or d < bestDist) then best, bestDist = hook, d end
            end
        end
        if not best then return end
        autoHookBusy = true
        task.spawn(function()
            local carry = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Carry")
            local hookEvent = carry and carry:FindFirstChild("HookEvent")
            local hookCommit = carry and carry:FindFirstChild("HookCommit")
            local point = best.model:FindFirstChild("HookPoint") or best.model:FindFirstChild("HookHitbox") or best.part
            pcall(function()
                if hookEvent then hookEvent:FireServer(point) end
                if hookCommit then hookCommit:FireServer(point) end
            end)
            task.wait(0.4)
            autoHookBusy = false
        end)
    end

    local antiBlindSection = CreateSection(KillerTab, "ANTI BLIND", false)
    CreateToggle(antiBlindSection, "Anti Blind (Flashlight)", State.AntiBlind, function(value)
        State.AntiBlind = value == true
        if State.AntiBlind then setupAntiBlind(); notify("Anti Blind", "Enabled") end
    end)

    local maskedSection = CreateSection(KillerTab, "SELECT MASKED POWER", false)
    TianHubState.CreateDropdown(maskedSection, "Masked Power", maskedPowers, State.MaskedPower, function(value)
        State.MaskedPower = type(value) == "table" and value[1] or value
    end)
    CreateButton(maskedSection, "Activate Power", function() maskedAction("Activatepower") end)
    CreateButton(maskedSection, "Deactivate Power", function() maskedAction("Deactivatepower") end)

    local carrySection = CreateSection(KillerTab, "UNLOCK SKILL WHILE CARRYING", false)
    CreateToggle(carrySection, "Unlock Skill While Carrying", State.UnlockCarry, function(value)
        State.UnlockCarry = value == true
        if State.UnlockCarry then setupCarryHook() end
        notify("Unlock Skill While Carrying", State.UnlockCarry and "Enabled" or "Disabled")
    end)

    local abilitySection = CreateSection(KillerTab, "KILLER ABILITIES", false)
    CreateToggle(abilitySection, "Auto Stalk", State.AutoStalk, function(value)
        setAutoStalk(value)
        notify("Auto Stalk", value and "Enabled" or "Disabled")
    end)
    CreateSlider(abilitySection, "Stalk Range", 20, 500, State.AutoStalkRange, "", function(value)
        State.AutoStalkRange = math.clamp(tonumber(value) or 150, 20, 500)
    end, 0)
    local hookSection = CreateSection(KillerTab, "AUTO HOOK", false)
    CreateToggle(hookSection, "Auto Hook", State.AutoHook, function(value)
        State.AutoHook = value == true
        notify("Auto Hook", State.AutoHook and "Enabled" or "Disabled")
    end)
    State.HookRange = State.HookRange or 8
    CreateSlider(hookSection, "Hook Range", 3, 15, 8, "", function(value)
        State.HookRange = math.clamp(tonumber(value) or 8, 3, 15)
    end, 0)


    -- ============================================================
    -- AUTO PICKUP (killer)
    -- ============================================================
    State.AutoPickup = false
    State.PickupRange = 10

    local mapCache = { hooks = {}, at = 0 }
    local function refreshMapCache()
        local now = os.clock()
        if now - mapCache.at < 5 then return end
        mapCache.at = now
        local map = workspace:FindFirstChild("Map")
        if not map then mapCache.hooks = {}; return end
        local hooks = {}
        for _, obj in ipairs(map:GetDescendants()) do
            if obj:IsA("Model") and obj.Name == "Hook" then hooks[#hooks + 1] = obj end
        end
        mapCache.hooks = hooks
    end

    local pickupBusy = false
    local function doAutoPickup()
        if not State.AutoPickup or pickupBusy or autoHookBusy then return end
        if not isKiller() then return end
        local char = LocalPlayer.Character
        local myRoot = char and char:FindFirstChild("HumanoidRootPart")
        if not myRoot then return end
        if char:GetAttribute("IsCarrying") or char:GetAttribute("isCarrying") then return end
        if char:GetAttribute("IsStunned") or char:GetAttribute("isStunned") then return end
        refreshMapCache()
        local range = tonumber(State.PickupRange) or 10
        local targetRoot, targetChar, targetDist
        local pool = {}
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Team
                    and string.find(string.lower(player.Team.Name), "survivor", 1, true) and player.Character then
                pool[#pool + 1] = player.Character
            end
        end
        for _, c in ipairs(pool) do
                local root = c:FindFirstChild("HumanoidRootPart")
                local hum = c:FindFirstChildOfClass("Humanoid")
                if root and hum and hum.Health > 0 and c:GetAttribute("IsCarried") ~= true then
                    local pct = hum.MaxHealth > 0 and hum.Health / hum.MaxHealth or 1
                    local knocked = c:GetAttribute("IsKnocked") == true or c:GetAttribute("Knocked") == true
                        or c:GetAttribute("Downed") == true or c:GetAttribute("State") == "Downed" or pct <= 0.25
                    if knocked then
                        local onHook = false
                        for _, h in ipairs(mapCache.hooks) do
                            local hp = h:FindFirstChild("HookPoint") or h:FindFirstChild("HookHitbox")
                                or h:FindFirstChildWhichIsA("BasePart", true)
                            if hp and (hp.Position - root.Position).Magnitude < 6 then onHook = true; break end
                        end
                        local d = (root.Position - myRoot.Position).Magnitude
                        if not onHook and d <= range and (not targetDist or d < targetDist) then
                            targetRoot, targetChar, targetDist = root, c, d
                        end
                    end
                end
        end
        if not targetRoot then return end
        pickupBusy = true
        task.spawn(function()
            local carry = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("Carry")
            local carryEvent = carry and carry:FindFirstChild("CarrySurvivorEvent")
            if targetDist > 8 then
                pcall(function() myRoot.CFrame = CFrame.new(targetRoot.Position + Vector3.new(0, 3, 0), targetRoot.Position) end)
            end
            -- instant: fire right away, retry fast until the carry actually registers
            for _ = 1, 5 do
                pcall(function() if carryEvent then carryEvent:FireServer(targetChar) end end)
                task.wait(0.08)
                if char:GetAttribute("IsCarrying") or char:GetAttribute("isCarrying") or targetChar:GetAttribute("IsCarried") == true then break end
            end
            pickupBusy = false
        end)
    end

    local pickupSection = CreateSection(KillerTab, "AUTO PICKUP", false)
    CreateToggle(pickupSection, "Auto Pickup", false, function(value)
        State.AutoPickup = value == true
        notify("Auto Pickup", State.AutoPickup and "Enabled" or "Disabled")
    end)
    CreateSlider(pickupSection, "Pickup Range", 1, 10, 10, "", function(value)
        State.PickupRange = math.clamp(tonumber(value) or 10, 1, 10)
    end, 0)

    setConn("TianHub_KillerGenPickupWorker", RunService.Heartbeat:Connect(function()
        if not State.AutoPickup then return end
        local now = os.clock()
        if State.LastGP and now - State.LastGP < 0.05 then return end
        State.LastGP = now
        pcall(doAutoPickup)
    end))

    -- One shared worker for Stage 3 toggles; no extra per-feature infinite loops.
    setConn("TianHub_KillerStage3Worker", RunService.Heartbeat:Connect(function()
        if not isKiller() then return end
        if State.AutoHook then
            local now = os.clock()
            if not State.LastHook or now - State.LastHook >= 0.1 then
                State.LastHook = now
                pcall(doAutoHook)
            end
        end
    end))
end

-- ============================================================
-- TIANHUB KILLER STAGE 4 - REMAINING TIANHUB MODULES
-- Stage 1/2/3 systems above remain the only instances of existing features.
-- New modules below are sourced from the supplied source script.
-- ============================================================
local Stage4IntegrationOK, Stage4IntegrationError = xpcall(function()
    local W = getgenv()
    local VD = W.TianHubKillerState or {}
    W.TianHubKillerState = VD
    local Workspace = workspace
    local Players = game:GetService("Players")
    local RunService = game:GetService("RunService")
    local UserInputService = game:GetService("UserInputService")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local LocalPlayer = Players.LocalPlayer
    local function TeamIs(plr, role)
        local name = plr and plr.Team and string.lower(plr.Team.Name or "") or ""
        return string.find(name, string.lower(role), 1, true) ~= nil
    end



    -- DASH LOCK (HIDDEN): kode Tian Dash Lock (dipasang apa adanya).
    do
        if type(_G.TianDashLockUnload) == "function" then
            pcall(_G.TianDashLockUnload)
        end

        local Players = game:GetService("Players")
        local RunService = game:GetService("RunService")
        local LP = Players.LocalPlayer

        local DASH_ANIM = "rbxassetid://98163597193511"
        local enabled = false -- default OFF; dinyalakan lewat toggle di tab Killer
        local dashActive = false
        local dashTarget
        local renderConn, charConn, animConn
        local unloaded = false
        local RADIUS_DEFAULT = 50

        local function isKiller()
            local char = LP.Character
            local teamName = LP.Team and string.lower(LP.Team.Name) or ""
            return (char and char:GetAttribute("IsKiller") == true)
                or (teamName:find("killer", 1, true) ~= nil
                    and not teamName:find("survivor", 1, true))
        end

        local function isSurvivor(p)
            local t = p and p.Team and p.Team.Name
            return t ~= nil and string.find(string.lower(t), "survivor", 1, true) ~= nil
        end

        local function myRoot()
            local c = LP.Character
            return c and c:FindFirstChild("HumanoidRootPart")
        end

        local function hooked(ch)
            return ch:GetAttribute("IsHooked") == true or ch:GetAttribute("State") == "Hooked"
        end

        local function closestWithin(radius)
            local root = myRoot()
            if not root then return nil end
            local best, bestDist = nil, radius
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LP and isSurvivor(plr) and plr.Character then
                    local hum = plr.Character:FindFirstChildOfClass("Humanoid")
                    local hrp = plr.Character:FindFirstChild("HumanoidRootPart")
                    if hum and hrp and hum.Health > 30 and not hooked(plr.Character)
                        and plr.Character:GetAttribute("IsCarried") ~= true
                        and plr.Character:GetAttribute("Knocked") ~= true then
                        local d = (hrp.Position - root.Position).Magnitude
                        if d <= bestDist then
                            best, bestDist = hrp, d
                        end
                    end
                end
            end
            return best
        end

        local function targetValid(part, radius)
            if not part or not part.Parent then return false end
            local ch = part.Parent
            local hum = ch:FindFirstChildOfClass("Humanoid")
            local root = myRoot()
            if not hum or not root or hum.Health <= 30 or hooked(ch) then return false end
            if ch:GetAttribute("IsCarried") == true or ch:GetAttribute("Knocked") == true then
                return false
            end
            return (part.Position - root.Position).Magnitude <= radius
        end

        local function isBreaking(inst)
            if not inst then return false end
            local ok, attrs = pcall(function() return inst:GetAttributes() end)
            if not ok or type(attrs) ~= "table" then return false end
            for k, v in pairs(attrs) do
                local n = string.lower(tostring(k))
                if (n == "isbreak" or n == "isbreaking") and v then return true end
            end
            return false
        end

        local ACTION_ATTR = {
            "vault", "mantle", "window", "pallet", "break", "kick", "hook",
            "carry", "pickup", "grab", "drop", "generator", "damage",
            "sabotage", "interact", "stun", "wipe", "slide", "busy"
        }

        local function killerBusyAttr(char)
            local okA, attrs = pcall(function() return char:GetAttributes() end)
            if not okA or type(attrs) ~= "table" then return false end
            for name, value in pairs(attrs) do
                local active = value == true
                    or (type(value) == "string" and value ~= ""
                        and value ~= "None" and value ~= "none")
                if active then
                    local n = string.lower(tostring(name))
                    if not (n:find("^can") or n:find("^has")
                        or n:find("^allow") or n:find("^is.*able$")) then
                        for _, w in ipairs(ACTION_ATTR) do
                            if n:find(w, 1, true) then return true end
                        end
                    end
                end
            end
            return false
        end

        local function lockBlocked(cam)
            if cam.CameraType ~= Enum.CameraType.Custom then return true end
            local mc = LP.Character
            local root = mc and mc:FindFirstChild("HumanoidRootPart")
            local hum = mc and mc:FindFirstChildOfClass("Humanoid")
            if not root or not hum or hum.Health <= 0 then return true end
            if mc:GetAttribute("IsCarrying") == true or mc:GetAttribute("Carrying") == true then
                return true
            end
            if isBreaking(mc) or isBreaking(LP) then return true end
            if killerBusyAttr(mc) then return true end
            for _, plr in ipairs(Players:GetPlayers()) do
                local ch = plr ~= LP and plr.Character
                if ch and ch:GetAttribute("IsCarried") == true then
                    local hrp = ch:FindFirstChild("HumanoidRootPart")
                    if hrp and (hrp.Position - root.Position).Magnitude <= 25 then
                        return true
                    end
                end
            end
            return false
        end

        local function hookDashChar(char)
            task.spawn(function()
                local hum = char:WaitForChild("Humanoid", 5)
                local animator = hum and hum:WaitForChild("Animator", 5)
                if not animator or unloaded then return end
                if animConn then animConn:Disconnect() end
                animConn = animator.AnimationPlayed:Connect(function(track)
                    local id = track.Animation and track.Animation.AnimationId
                    if id == DASH_ANIM and enabled then
                        dashActive = true
                        track.Stopped:Connect(function() dashActive = false end)
                        task.delay(1.5, function() dashActive = false end)
                    end
                end)
            end)
        end

        local function step()
            if unloaded or not enabled then return end
            local cam = workspace.CurrentCamera
            if not cam then return end

            local blocked = lockBlocked(cam)
            if dashActive and not blocked and isKiller() then
                local radius = tonumber(_G.TianDashLockRadius) or RADIUS_DEFAULT
                if not targetValid(dashTarget, radius * 1.3) then
                    dashTarget = closestWithin(radius)
                end
                if dashTarget then
                    cam.CFrame = CFrame.new(cam.CFrame.Position, dashTarget.Position)
                end
            else
                dashTarget = nil
            end
        end

        renderConn = RunService.RenderStepped:Connect(function()
            pcall(step)
        end)

        if LP.Character then hookDashChar(LP.Character) end
        charConn = LP.CharacterAdded:Connect(hookDashChar)

        _G.TianDashLockSet = function(value)
            enabled = value == true
            if not enabled then
                dashActive = false
                dashTarget = nil
            end
        end

        _G.TianDashLockUnload = function()
            unloaded = true
            enabled = false
            dashActive = false
            dashTarget = nil
            for _, c in ipairs({renderConn, charConn, animConn}) do
                if c then pcall(function() c:Disconnect() end) end
            end
            renderConn, charConn, animConn = nil, nil, nil
            _G.TianDashLockSet = nil
            _G.TianDashLockUnload = nil
        end

        -- UI: toggle ON/OFF + slider radius Dash Lock (Hidden) di tab Killer
        _G.TianDashLockRadius = tonumber(_G.TianDashLockRadius) or RADIUS_DEFAULT
        local dashLockSection = CreateSection(KillerTab, "DASH LOCK (HIDDEN)", false)
        CreateToggle(dashLockSection, "Dash Lock (Hidden)", false, function(value)
            if _G.TianDashLockSet then _G.TianDashLockSet(value == true) end
        end)
        CreateSlider(dashLockSection, "Dash Lock Radius", 10, 150, _G.TianDashLockRadius, " studs", function(value)
            _G.TianDashLockRadius = tonumber(value) or RADIUS_DEFAULT
        end)
    end

    -- SILENT VEIL SPEAR AIM (VIP): fitur dihapus, toggle tetap tampil dengan label VIP.
    local veilSection = CreateSection(KillerTab, "SILENT VEIL SPEAR AIM", false)
    UI.CreateVip(veilSection, "Enable Veil")
    UI.CreateVip(veilSection, "FOV Check")
    UI.CreateVip(veilSection, "Show FOV")
    UI.CreateVip(veilSection, "Aim Prediction")


    -- SILENT AIM BUTCHER (VIP): fitur dihapus, toggle tetap tampil dengan label VIP.
    local butcherSection = CreateSection(KillerTab, "SILENT AIM BUTCHER", false)
    UI.CreateVip(butcherSection, "Silent Chain")

    -- Veil Target Priority is intentionally hidden; it is fixed to Nearest.

end, function(err)
        return tostring(err)
end)
if not Stage4IntegrationOK then
    pcall(function() warn("[TianHub Stage 4 integration] " .. tostring(Stage4IntegrationError)) end)
end

-- Auto Run: PC keeps LeftShift held; mobile toggles the in-game sprint button while moving.
do
    local MovementSection = CreateSection("Main", "MOVEMENT", false)
    local AutoRunPCEnabled, AutoRunMobileEnabled = false, false
    local AutoRunPCThread, AutoRunMobileThread
    local AutoRunVIM = game:GetService("VirtualInputManager")
    local AutoRunGuiService = game:GetService("GuiService")

    local function AutoRunPCStart()
        if AutoRunPCThread then return end
        AutoRunPCThread = task.spawn(function()
            while AutoRunPCEnabled do
                pcall(function()
                    AutoRunVIM:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, LocalPlayer:GetMouse())
                end)
                task.wait(0.1)
            end
            pcall(function()
                AutoRunVIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, LocalPlayer:GetMouse())
            end)
            AutoRunPCThread = nil
        end)
    end
    local function AutoRunPCStop()
        AutoRunPCEnabled = false
        if AutoRunPCThread then task.cancel(AutoRunPCThread); AutoRunPCThread = nil end
        pcall(function() AutoRunVIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, LocalPlayer:GetMouse()) end)
    end
    local function AutoRunMobilePress()
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        local sprint
        for _, guiName in ipairs({ "Survivor-mob", "Survivor" }) do
            local gui = pg and pg:FindFirstChild(guiName)
            local controls = gui and gui:FindFirstChild("Controls")
            sprint = sprint or (controls and controls:FindFirstChild("sprint"))
        end
        if not sprint then return false end
        local btn = sprint:IsA("GuiButton") and sprint or sprint:FindFirstChildWhichIsA("GuiButton", true)
        if not btn then return false end
        pcall(function()
            if type(firesignal) == "function" then
                firesignal(btn.MouseButton1Click)
                firesignal(btn.MouseButton1Down)
                task.wait(0.04)
                firesignal(btn.MouseButton1Up)
            else
                local pos, size = btn.AbsolutePosition, btn.AbsoluteSize
                local inset = AutoRunGuiService:GetGuiInset()
                local id = 9901
                AutoRunVIM:SendTouchEvent(id, 0, pos.X + size.X/2 + inset.X, pos.Y + size.Y/2 + inset.Y)
                task.wait(0.04)
                AutoRunVIM:SendTouchEvent(id, 2, pos.X + size.X/2 + inset.X, pos.Y + size.Y/2 + inset.Y)
            end
        end)
        return true
    end
    local lastPress = 0
    local function AutoRunMobileStep()
        if os.clock() - lastPress < 1 then return end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        local root = char:FindFirstChild("HumanoidRootPart")
        local moving = hum.MoveDirection.Magnitude > 0.12
        if root then
            local velocity = root.AssemblyLinearVelocity
            moving = moving or Vector3.new(velocity.X, 0, velocity.Z).Magnitude > 1.5
        end
        local crouching = char:GetAttribute("Crouching") == true or char:GetAttribute("Crouchingserver") == true
        local sprinting = char:GetAttribute("Sprinting") == true or char:GetAttribute("IsRunning") == true
        local farm = getgenv and getgenv().TianAutoFarm
        -- invisible mengirim status jongkok; selama auto farm diabaikan biar tetap lari
        local gfarm = getgenv and getgenv().TianGiftFarm
        if (farm and farm.On) or (gfarm and gfarm.On) then crouching = char:GetAttribute("Crouching") == true end
        if (crouching and sprinting) or (not crouching and moving ~= sprinting) then
            lastPress = os.clock()
            AutoRunMobilePress()
        end
    end
    local function AutoRunMobileStart()
        if AutoRunMobileThread then return end
        AutoRunMobileThread = task.spawn(function()
            while AutoRunMobileEnabled do
                pcall(AutoRunMobileStep)
                task.wait(0.12)
            end
            AutoRunMobileThread = nil
        end)
    end

    CreateToggle(MovementSection, "Auto Run [PC]", false, function(v)
        AutoRunPCEnabled = v
        if v then AutoRunPCStart() else AutoRunPCStop() end
    end)
    CreateToggle(MovementSection, "Auto Run [Mobile]", false, function(v)
        AutoRunMobileEnabled = v
        if v then AutoRunMobileStart() end
    end)

    setConn("Tian_AutoRun_Respawn", LocalPlayer.CharacterAdded:Connect(function()
        task.wait(1)
        if AutoRunPCEnabled then AutoRunPCStart() end
        if AutoRunMobileEnabled then AutoRunMobileThread = nil; AutoRunMobileStart() end
    end))
end

-- TIANHUB: Killer Break Speed, Third Person Camera and Profile Spoofer.
do
    CreateSection("Main", "CAMERA SETTINGS", false)
    local FakeAvatarProfileSection = CreateSection("Main", "FAKE AVATAR", false)
    local KillerCombatSection = CreateSection("Killer", "KILLER COMBAT", false)
    local KillerAttackSection = CreateSection("Killer", "KILLER ATTACK", false)

    -- Profile spoofing: restore original text and attributes when the toggles are disabled.
    local TH_FakeNameEnabled = false
    local TH_FakeProfileEnabled = false
    local TH_FakeDisplayName = "TianHub"
    local TH_FakeLevel = tonumber(LocalPlayer:GetAttribute("Level")) or 1
    local TH_FakeGears = tonumber(LocalPlayer:GetAttribute("Gears")) or 0
    local TH_FakeScrews = tonumber(LocalPlayer:GetAttribute("Screws")) or 0
    local TH_ProfileOriginal = {
        Level = LocalPlayer:GetAttribute("Level"),
        Gears = LocalPlayer:GetAttribute("Gears"),
        Screws = LocalPlayer:GetAttribute("Screws"),
    }
    local TH_ProfileHasOriginal = {
        Level = TH_ProfileOriginal.Level ~= nil,
        Gears = TH_ProfileOriginal.Gears ~= nil,
        Screws = TH_ProfileOriginal.Screws ~= nil,
    }
    local TH_FakeNameConnections = {}
    local function TH_DisconnectFakeName()
        for _, connection in ipairs(TH_FakeNameConnections) do
            pcall(function() connection:Disconnect() end)
        end
        table.clear(TH_FakeNameConnections)
    end
    local function TH_RestoreFakeNameText(root)
        if not root then return end
        for _, obj in ipairs(root:GetDescendants()) do
            if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
                local original = obj:GetAttribute("TianHubOriginalText")
                if original ~= nil then
                    pcall(function()
                        obj.Text = tostring(original)
                        obj:SetAttribute("TianHubOriginalText", nil)
                    end)
                end
            end
        end
    end
    local function TH_ApplyFakeNameToObject(obj)
        if not TH_FakeNameEnabled or not obj then return end
        if obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox") then
            local textNow = obj.Text
            if obj:GetAttribute("TianHubOriginalText") == nil then
                obj:SetAttribute("TianHubOriginalText", textNow)
            end
            local changed = textNow
            local matched = false
            for _, player in ipairs(Players:GetPlayers()) do
                if player.Name ~= "" and string.find(changed, player.Name, 1, true) then
                    changed = string.gsub(changed, player.Name, TH_FakeDisplayName)
                    matched = true
                end
                if player.DisplayName ~= "" and string.find(changed, player.DisplayName, 1, true) then
                    changed = string.gsub(changed, player.DisplayName, TH_FakeDisplayName)
                    matched = true
                end
            end
            if matched and changed ~= textNow then
                pcall(function() obj.Text = changed end)
            end
            local conn = obj:GetPropertyChangedSignal("Text"):Connect(function()
                if TH_FakeNameEnabled then
                    task.defer(function()
                        if TH_FakeNameEnabled and obj.Parent then
                            local latest = obj.Text
                            local replaced = latest
                            local didMatch = false
                            for _, player in ipairs(Players:GetPlayers()) do
                                if player.Name ~= "" and string.find(replaced, player.Name, 1, true) then
                                    replaced = string.gsub(replaced, player.Name, TH_FakeDisplayName)
                                    didMatch = true
                                end
                                if player.DisplayName ~= "" and string.find(replaced, player.DisplayName, 1, true) then
                                    replaced = string.gsub(replaced, player.DisplayName, TH_FakeDisplayName)
                                    didMatch = true
                                end
                            end
                            if didMatch and replaced ~= latest then pcall(function() obj.Text = replaced end) end
                        end
                    end)
                end
            end)
            table.insert(TH_FakeNameConnections, conn)
        end
    end
    local function TH_SetFakeName(enabled)
        TH_FakeNameEnabled = enabled == true
        TH_DisconnectFakeName()
        local playerGui = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if not playerGui then return end
        if TH_FakeNameEnabled then
            for _, obj in ipairs(playerGui:GetDescendants()) do
                TH_ApplyFakeNameToObject(obj)
            end
            table.insert(TH_FakeNameConnections, playerGui.DescendantAdded:Connect(function(obj)
                task.defer(function()
                    if TH_FakeNameEnabled then TH_ApplyFakeNameToObject(obj) end
                end)
            end))
        else
            TH_RestoreFakeNameText(playerGui)
        end
    end
    local function TH_SetFakeProfile(enabled)
        TH_FakeProfileEnabled = enabled == true
        TianHubState.ProfileOriginal = TH_ProfileOriginal
        TianHubState.FakeProfileOn = TH_FakeProfileEnabled
        if TH_FakeProfileEnabled then
            pcall(function() LocalPlayer:SetAttribute("Level", TH_FakeLevel) end)
            pcall(function() LocalPlayer:SetAttribute("Gears", TH_FakeGears) end)
            pcall(function() LocalPlayer:SetAttribute("Screws", TH_FakeScrews) end)
        else
            for _, key in ipairs({"Level", "Gears", "Screws"}) do
                pcall(function()
                    if TH_ProfileHasOriginal[key] then
                        LocalPlayer:SetAttribute(key, TH_ProfileOriginal[key])
                    else
                        LocalPlayer:SetAttribute(key, nil)
                    end
                end)
            end
        end
    end
    CreateToggle(FakeAvatarProfileSection, "TianHub Fake Name", false, TH_SetFakeName)
    CreateToggle(FakeAvatarProfileSection, "TianHub Fake Profile", false, TH_SetFakeProfile)
    CreateTextBox(FakeAvatarProfileSection, "Profile Display Name", "TianHub", function(value)
        local cleaned = tostring(value or ""):sub(1, 32)
        if cleaned ~= "" then
            TH_FakeDisplayName = cleaned
            if TH_FakeNameEnabled then TH_SetFakeName(true) end
        end
    end)
    CreateTextBox(FakeAvatarProfileSection, "Profile Level", tostring(TH_FakeLevel), function(value)
        local n = tonumber(value)
        if n then TH_FakeLevel = math.clamp(math.floor(n), 0, 1000000000); if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end end
    end)
    CreateTextBox(FakeAvatarProfileSection, "Profile Gears", tostring(TH_FakeGears), function(value)
        local n = tonumber(value)
        if n then TH_FakeGears = math.clamp(math.floor(n), 0, 1000000000); if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end end
    end)
    CreateTextBox(FakeAvatarProfileSection, "Profile Screws", tostring(TH_FakeScrews), function(value)
        local n = tonumber(value)
        if n then TH_FakeScrews = math.clamp(math.floor(n), 0, 1000000000); if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end end
    end)

    -- Killer-only role check follows the game's Team/Role attributes.
    local function TH_IsLocalKiller()
        local char = LocalPlayer.Character
        local function roleIsKiller(inst)
            if not inst then return false end
            local role = tostring(inst:GetAttribute("Role") or ""):lower()
            return role == "killer" or inst:GetAttribute("IsKiller") == true
        end
        if roleIsKiller(LocalPlayer) or roleIsKiller(char) then return true end
        local teamName = LocalPlayer.Team and tostring(LocalPlayer.Team.Name):lower() or ""
        return teamName:find("killer", 1, true) ~= nil
    end

    local TH_BreakSpeed = 1
    CreateSlider(KillerAttackSection, "Break Speed", 1, 10, 1, "x", function(value)
        TH_BreakSpeed = math.clamp(math.floor(tonumber(value) or 1), 1, 10)
    end, 0)
    -- ===== KILLER 3RD PERSON (diambil dari Tian) =====
    local TH_ThirdPersonEnabled = false
    local TH_WasThirdPersonActive = false
    local TH_ThirdPersonConn = nil
    local function TH_ThirdPersonTick()
        pcall(function()
            local cam = workspace.CurrentCamera
            if not cam or cam.CameraType == Enum.CameraType.Scriptable then return end
            local rs = game:GetService("ReplicatedStorage")
            if rs:GetAttribute("RankedState") == "Intro" or rs:GetAttribute("Darkness2Covered") == true then return end
            if TH_IsLocalKiller() then
                if TH_ThirdPersonEnabled then
                    LocalPlayer.CameraMode = Enum.CameraMode.Classic
                    LocalPlayer.CameraMinZoomDistance = 10
                    LocalPlayer.CameraMaxZoomDistance = 12
                    TH_WasThirdPersonActive = true
                elseif TH_WasThirdPersonActive then
                    LocalPlayer.CameraMinZoomDistance = 0.5
                    LocalPlayer.CameraMaxZoomDistance = 0.5
                    LocalPlayer.CameraMode = Enum.CameraMode.Classic
                    TH_WasThirdPersonActive = false
                elseif LocalPlayer.CameraMode == Enum.CameraMode.LockFirstPerson then
                    LocalPlayer.CameraMode = Enum.CameraMode.Classic
                end
            elseif TH_WasThirdPersonActive then
                LocalPlayer.CameraMode = Enum.CameraMode.Classic
                TH_WasThirdPersonActive = false
            end
        end)
    end
    if TH_ThirdPersonConn then TH_ThirdPersonConn:Disconnect() end
    TH_ThirdPersonConn = RunService.RenderStepped:Connect(TH_ThirdPersonTick)
    CreateToggle(KillerCombatSection, "3rd Person Camera", false, function(v)
        TH_ThirdPersonEnabled = v == true
        TH_ThirdPersonTick()
    end)
    local TH_BreakSpeedConn = RunService.Heartbeat:Connect(function()
        if TH_IsLocalKiller() then
            local character = LocalPlayer.Character
            if character and character:GetAttribute("breakspeed") ~= TH_BreakSpeed then
                pcall(function() character:SetAttribute("breakspeed", TH_BreakSpeed) end)
            end
        end
    end)

    -- Keep the camera modes and profile values clean on script teardown/re-execution.
    table.insert(TianHubState.Connections or {}, TH_BreakSpeedConn)
    table.insert(TianHubState.Connections or {}, TH_ThirdPersonConn)
    LocalPlayer.CharacterAdded:Connect(function()
        task.wait(0.5)
        if TH_FakeProfileEnabled then TH_SetFakeProfile(true) end
        if TH_FakeNameEnabled then TH_SetFakeName(true) end
    end)
end

-- INVISIBLE (ANTI HIT) (VIP): fitur dihapus, toggle tetap tampil dengan label VIP.
do
    local s = CreateSection("Survivor", "INVISIBLE (ANTI HIT)", false)
    UI.CreateVip(s, "Invisible")
    UI.CreateVip(s, "Ghost Clone")
    UI.CreateVip(s, "Show Invisible Floating Button")
end

-- ============================================================
--  COMBO HIDDEN + DASH COMBO KNOCK (VIP): fitur combo dihapus, toggle tetap tampil dengan label VIP.
--  NO SLOWDOWN KILLER tetap berfungsi seperti biasa.
-- ============================================================
;(function()
    local lp = LocalPlayer
    local genv = getgenv()
    if genv.TianHidden_Stop then pcall(genv.TianHidden_Stop) end

    local function isKiller(plr)
        return plr.Team ~= nil and plr.Team.Name == "Killer"
    end

    local comboSection = CreateSection(KillerTab, "COMBO HIDDEN", false)
    UI.CreateVip(comboSection, "Tombol Combo Hidden")
    local knockSection = CreateSection(KillerTab, "DASH COMBO KNOCK", false)
    UI.CreateVip(knockSection, "Tombol Dash Combo Knock")
    UI.CreateVip(knockSection, "Dongak Kamera Otomatis (Knock)")

    local noSlow, alive = false, true
    local nsdSection = CreateSection(KillerTab, "NO SLOWDOWN KILLER", false)
    CreateToggle(nsdSection, "No Slowdown Killer", false, function(v)
        noSlow = v == true
    end)
    task.spawn(function()
        while alive do
            task.wait(0.2)
            if noSlow and isKiller(lp) and lp.Character then
                local hum = lp.Character:FindFirstChildOfClass("Humanoid")
                if hum and hum.WalkSpeed < 16 then hum.WalkSpeed = 16 end
            end
        end
    end)

    genv.TianHidden_Stop = function()
        alive, noSlow = false, false
    end
end)()

-- ============================================================
-- UTILITY (tab Home): Anti AFK, Auto Rejoin, Rejoin, Server Hop
-- ============================================================
xpcall(function()
    local TeleportService = game:GetService("TeleportService")
    local HttpService = game:GetService("HttpService")
    local GuiService = game:GetService("GuiService")
    local VirtualUser = game:GetService("VirtualUser")
    local placeId, jobId = game.PlaceId, game.JobId
    local say = function(text) pcall(function() UI.toast(text) end) end

    local UtilitySection = CreateSection("Home", "UTILITY", true)

    -- Anti AFK: tiap kali Roblox mengirim sinyal idle, kirim input palsu supaya tidak di-kick.
    CreateToggle(UtilitySection, "Anti AFK", true, function(v)
        if v then
            setConn("Tian_AntiAFK", LocalPlayer.Idled:Connect(function()
                pcall(function()
                    VirtualUser:CaptureController()
                    VirtualUser:ClickButton2(Vector2.new())
                end)
            end))
        else
            disconnect("Tian_AntiAFK")
        end
    end)

    -- Auto Rejoin: kalau muncul pesan error / kick / disconnect, masuk lagi ke game yang sama.
    local rejoining = false
    local function rejoin()
        if rejoining then return end
        rejoining = true
        say("Rejoin...")
        pcall(function()
            if #Players:GetPlayers() <= 1 then
                TeleportService:Teleport(placeId, LocalPlayer)
            else
                TeleportService:TeleportToPlaceInstance(placeId, jobId, LocalPlayer)
            end
        end)
        task.delay(8, function() rejoining = false end)
    end
    CreateToggle(UtilitySection, "Auto Rejoin", false, function(v)
        if v then
            setConn("Tian_AutoRejoin", GuiService.ErrorMessageChanged:Connect(function()
                task.wait(1.5)
                rejoin()
            end))
        else
            disconnect("Tian_AutoRejoin")
        end
    end)
    CreateButton(UtilitySection, "Rejoin Server", rejoin)

    -- Server Hop: ambil daftar server publik lewat API Roblox, pilih yang belum penuh.
    local hopping = false
    local function httpGet(url)
        local ok, body = pcall(function() return game:HttpGet(url) end)
        if ok and type(body) == "string" and body ~= "" then return body end
        local req = (syn and syn.request) or http_request or request or (fluxus and fluxus.request)
        if req then
            local ok2, res = pcall(req, { Url = url, Method = "GET" })
            if ok2 and res and res.Body then return res.Body end
        end
        return nil
    end
    local function serverHop(fewPlayers)
        if hopping then return end
        hopping = true
        say(fewPlayers and "Mencari server baru (sedikit pemain)..." or "Mencari server...")
        task.spawn(function()
            local target
            local cursor = ""
            for _ = 1, 3 do
                local url = string.format(
                    "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=%s&excludeFullGames=true&limit=100%s",
                    placeId, fewPlayers and "Asc" or "Desc", cursor ~= "" and ("&cursor=" .. cursor) or "")
                local body = httpGet(url)
                local okJ, data = pcall(function() return body and HttpService:JSONDecode(body) end)
                if okJ and data and data.data then
                    local pool = {}
                    for _, srv in ipairs(data.data) do
                        if srv.id ~= jobId and (srv.playing or 0) < (srv.maxPlayers or 0) then
                            pool[#pool + 1] = srv
                        end
                    end
                    if #pool > 0 then
                        target = fewPlayers and pool[1] or pool[math.random(1, #pool)]
                        break
                    end
                    cursor = data.nextPageCursor or ""
                    if cursor == "" then break end
                else
                    break
                end
            end
            if target then
                say("Pindah server (" .. tostring(target.playing) .. "/" .. tostring(target.maxPlayers) .. ")")
                pcall(function() TeleportService:TeleportToPlaceInstance(placeId, target.id, LocalPlayer) end)
            else
                say("Server lain tidak ditemukan")
            end
            task.delay(6, function() hopping = false end)
        end)
    end
    CreateButton(UtilitySection, "Server Hop", function() serverHop(false) end)
    CreateButton(UtilitySection, "Server Hop (Server Baru / Sepi)", function() serverHop(true) end)

    -- Anti AFK menyala sejak awal.
    if ToggleRegistry["anti_afk"] then ToggleRegistry["anti_afk"].setState(true, true) end
end, function(e) logQuiet("[TianHub] utility error: " .. tostring(e)) end)

-- AUTO HIT (VIP): fitur dihapus, toggle tetap tampil dengan label VIP.
do
    local s = CreateSection(KillerTab, "AUTO HIT", false)
    UI.CreateVip(s, "Auto Hit")
    UI.CreateVip(s, "Auto Hit Face Target")
    UI.CreateVip(s, "Auto Hit Camera Lock")
    UI.CreateVip(s, "Auto Hit Wall Check")
    UI.CreateVip(s, "Auto Hit Skip Knocked")
end

-- ============================================================
-- AIMLOCK ATTACK (Killer)
--  * Tekan tombol Attack -> kamera mengunci ke survivor paling depan, lalu lepas otomatis
--  * Modul terisolasi (closure), tanpa local baru di level file, tidak mengubah fitur lain
--  * Default OFF. Tombol attack dicari otomatis (PlayerGui > Controls > Attack) + klik kiri / keybind di PC
-- ============================================================
;(function()
    local AL = getgenv().TianHub_AimLockAttack or {}
    getgenv().TianHub_AimLockAttack = AL
    AL.enabled = AL.enabled == true
    AL.range = math.clamp(tonumber(AL.range) or 100, 20, 200)
    AL.smooth = math.clamp(tonumber(AL.smooth) or 0.2, 0.05, 1)
    AL.duration = math.clamp(tonumber(AL.duration) or 3, 0.5, 10)
    AL.angle = math.clamp(tonumber(AL.angle) or 60, 30, 90)
    AL.face = AL.face == true
    AL.skipDown = AL.skipDown ~= false
    AL.runId = (AL.runId or 0) + 1
    local runId = AL.runId
    local function alive() return AL.runId == runId end

    local LP, UIS = LocalPlayer, UserInputService
    local CS = game:GetService("CollectionService")
    local BIND = "TianHub_AimLockAttack"
    local target, lockUntil, savedRotate = nil, 0, nil
    local btn, btnScan = nil, 0

    local function isKillerNow()
        local ok, r = pcall(TianHub_IsKiller, LP)
        return ok and r == true
    end
    local function isSurvivor(p)
        local n = p.Team and string.lower(p.Team.Name) or ""
        if string.find(n, "surviv", 1, true) then return true end
        if string.find(n, "killer", 1, true) or string.find(n, "spect", 1, true) then return false end
        local ok, k = pcall(TianHub_IsKiller, p)
        return not (ok and k)
    end
    local function parts(c)
        local hum = c and c:FindFirstChildOfClass("Humanoid")
        local root = c and (c:FindFirstChild("HumanoidRootPart") or c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso"))
        if hum and root and hum.Health > 0 then return hum, root end
        return nil
    end
    local function targetOk(c)
        if not (c and c.Parent) then return false end
        local hum, root = parts(c)
        if not hum then return false end
        if c:GetAttribute("IsHooked") or c:GetAttribute("IsCarried") then return false end
        if AL.skipDown and (c:GetAttribute("Knocked") or CS:HasTag(c, "Knocked")) then return false end
        return true
    end

    local function findTarget()
        local cam = workspace.CurrentCamera
        if not cam then return nil end
        local camPos, look = cam.CFrame.Position, cam.CFrame.LookVector
        local minDot = math.cos(math.rad(AL.angle))
        local best, bestScore = nil, -math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LP and isSurvivor(p) and targetOk(p.Character) then
                local _, root = parts(p.Character)
                local to = root.Position - camPos
                local dist = to.Magnitude
                if dist > 1 and dist <= AL.range then
                    local dot = look:Dot(to.Unit) -- 1 = tepat di depan kamera
                    if dot > minDot then
                        local score = dot * 2 - dist / AL.range
                        if score > bestScore then best, bestScore = p.Character, score end
                    end
                end
            end
        end
        return best
    end

    local function restoreRotate()
        if savedRotate ~= nil then
            local hum = LP.Character and LP.Character:FindFirstChildOfClass("Humanoid")
            if hum then pcall(function() hum.AutoRotate = savedRotate end) end
            savedRotate = nil
        end
    end
    local function unlock()
        target = nil
        restoreRotate()
    end

    -- dipanggil tiap kali Attack ditekan
    local function onAttack()
        if not alive() or not AL.enabled or not isKillerNow() then return end
        if target and targetOk(target) then
            lockUntil = os.clock() + AL.duration -- spam attack = perpanjang lock, bukan lepas
            return
        end
        local t = findTarget()
        if t then
            target = t
            lockUntil = os.clock() + AL.duration
        end
    end

    pcall(function() RunService:UnbindFromRenderStep(BIND) end)
    RunService:BindToRenderStep(BIND, Enum.RenderPriority.Last.Value + 2, function(dt)
        if not alive() then return end
        if not target then return end
        local myHum, myRoot = parts(LP.Character)
        if not AL.enabled or not myHum or not isKillerNow() or os.clock() > lockUntil or not targetOk(target) then
            unlock()
            return
        end
        local _, root = parts(target)
        local head = target:FindFirstChild("Head")
        local aimPos = (head and head.Position) or (root.Position + Vector3.new(0, 1.5, 0))
        local cam = workspace.CurrentCamera
        if cam then
            local desired = CFrame.lookAt(cam.CFrame.Position, aimPos)
            local a = AL.smooth >= 1 and 1 or (1 - (1 - AL.smooth) ^ (math.clamp(dt, 0, 0.1) * 60))
            cam.CFrame = cam.CFrame:Lerp(desired, a)
        end
        if AL.face then
            if savedRotate == nil then savedRotate = myHum.AutoRotate end
            myHum.AutoRotate = false
            local flat = Vector3.new(root.Position.X, myRoot.Position.Y, root.Position.Z)
            if (flat - myRoot.Position).Magnitude > 0.1 then
                myRoot.CFrame = CFrame.lookAt(myRoot.Position, flat)
            end
        end
    end)

    -- cari tombol Attack milik game (UI dibuat ulang tiap respawn, jadi dicek berkala)
    local function hookButton()
        if btn and btn.Parent then return end
        local now = os.clock()
        if now - btnScan < 2 then return end
        btnScan = now
        local pg = LP:FindFirstChildOfClass("PlayerGui")
        if not pg then return end
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("GuiButton") and string.lower(d.Name) == "attack" and d.Parent and d.Parent.Name == "Controls" then
                btn = d
                setConn("TianHub_AimLockAtk_Btn", d.MouseButton1Down:Connect(onAttack))
                return
            end
        end
    end
    local last = 0
    setConn("TianHub_AimLockAtk_Poll", RunService.Heartbeat:Connect(function()
        if not alive() then return end
        local now = os.clock()
        if now - last < 0.5 then return end
        last = now
        if AL.enabled then
            if isKillerNow() then pcall(hookButton) end
        elseif target then
            unlock()
        end
    end))

    -- PC: klik kiri atau keybind attack dari game
    setConn("TianHub_AimLockAtk_Input", UIS.InputBegan:Connect(function(input, processed)
        if not alive() or not AL.enabled or UIS:GetFocusedTextBox() then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            if not processed then onAttack() end
        elseif input.UserInputType == Enum.UserInputType.Keyboard then
            local ok, attrs = pcall(function() return LP:GetAttributes() end)
            if ok and type(attrs) == "table" then
                for k, v in pairs(attrs) do
                    local l = string.lower(tostring(k))
                    if string.sub(l, 1, 2) == "kb" and string.find(l, "attack", 1, true) and v == input.KeyCode.Name then
                        onAttack()
                        break
                    end
                end
            end
        end
    end))
    setConn("TianHub_AimLockAtk_Char", LP.CharacterRemoving:Connect(function() unlock(); btn = nil end))

    ------------------------------------------------------------------ UI
    local section = CreateSection(KillerTab, "AIMLOCK ATTACK", false)
    CreateToggle(section, "Aimlock Attack", AL.enabled, function(v)
        AL.enabled = v == true
        if not AL.enabled then unlock() end
    end)
    CreateSlider(section, "Aimlock Range", 20, 200, AL.range, " studs", function(v)
        AL.range = math.clamp(tonumber(v) or 100, 20, 200)
    end, 0)
    CreateSlider(section, "Aimlock Angle", 30, 90, AL.angle, "°", function(v)
        AL.angle = math.clamp(tonumber(v) or 60, 30, 90)
    end, 0)
    CreateSlider(section, "Aimlock Smoothness", 0.05, 1, AL.smooth, "", function(v)
        AL.smooth = math.clamp(tonumber(v) or 0.2, 0.05, 1)
    end, 2)
    CreateSlider(section, "Aimlock Duration", 0.5, 10, AL.duration, "s", function(v)
        AL.duration = math.clamp(tonumber(v) or 3, 0.5, 10)
    end, 1)
    CreateToggle(section, "Aimlock Face Body", AL.face, function(v)
        AL.face = v == true
        if not AL.face then restoreRotate() end
    end)
    CreateToggle(section, "Aimlock Skip Knocked", AL.skipDown, function(v)
        AL.skipDown = v == true
    end)
end)()

-- ============================================================
-- ANTI STUN (Killer) - diport dari Killer Toolkit Tian, versi aman:
--  * modul terisolasi (closure), tanpa local baru di level file
--  * TIDAK mematikan handler bawaan game (tanpa getconnections)
--  * TIDAK menyentuh vaultspeedboost / breakspeed (itu urusan BREAK SPEED)
--  * cuma jalan kalau kamu killer DAN lagi IsStunned, default OFF
-- ============================================================
;(function()
    local AS = getgenv().TianHub_AntiStun or {}
    getgenv().TianHub_AntiStun = AS
    AS.enabled = false
    AS.runId = (AS.runId or 0) + 1
    local runId = AS.runId
    local function alive() return AS.runId == runId end

    local LP = LocalPlayer
    local stunR, stunOverR, hooked = nil, nil, false
    local lastOver, lastResolve = 0, 0

    local connId = 0
    local function keep(c)
        connId = connId + 1
        setConn("TianHub_AntiStun_" .. connId, c)
        return c
    end

    local function isKiller(ch)
        if LP.Team and LP.Team.Name == "Killer" then return true end
        return ch:GetAttribute("breakspeed") ~= nil or ch:GetAttribute("swift") ~= nil
    end

    local function clearStun(ch)
        ch = ch or LP.Character
        if not ch or not ch.Parent then return end
        local now = os.clock()
        if stunOverR and now - lastOver >= 0.15 then
            lastOver = now
            pcall(function() stunOverR:FireServer(ch) end)
        end
        if ch:GetAttribute("IsStunned") then ch:SetAttribute("IsStunned", false) end
        if ch:GetAttribute("Immobile") then ch:SetAttribute("Immobile", false) end
        local hum = ch:FindFirstChildOfClass("Humanoid")
        if hum then
            if not ch:GetAttribute("IsCarrying") then
                local spd = (tonumber(ch:GetAttribute("Speed")) or 16) * (tonumber(ch:GetAttribute("speedboost")) or 1)
                if hum.WalkSpeed < spd - 0.01 then hum.WalkSpeed = spd end
            end
            hum.AutoRotate = true
            local animator = hum:FindFirstChildOfClass("Animator")
            if animator then
                for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
                    if string.find(string.lower(tostring(t.Name or "")), "stun", 1, true) then
                        pcall(function() t:Stop(0) end)
                    end
                end
            end
        end
    end

    -- remote stun cuma ada di map tertentu -> dicari pelan-pelan tanpa yield
    local function resolveRemotes()
        local r = ReplicatedStorage:FindFirstChild("Remotes")
        local pallet = r and r:FindFirstChild("Pallet")
        local jason = pallet and pallet:FindFirstChild("Jason")
        if not jason then return end
        stunR = stunR or jason:FindFirstChild("Stun")
        stunOverR = stunOverR or jason:FindFirstChild("Stunover")
        if stunR and not hooked and stunR:IsA("RemoteEvent") then
            hooked = true
            -- handler tambahan, handler bawaan game dibiarkan
            keep(stunR.OnClientEvent:Connect(function()
                if alive() and AS.enabled then task.defer(clearStun) end
            end))
        end
    end

    keep(RunService.Heartbeat:Connect(function()
        if not alive() or not AS.enabled then return end
        local ch = LP.Character
        if not ch or not ch.Parent then return end
        local now = os.clock()
        if (not stunR or not stunOverR) and now - lastResolve > 3 then
            lastResolve = now
            pcall(resolveRemotes)
        end
        if not isKiller(ch) then return end
        if ch:GetAttribute("IsStunned") then pcall(clearStun, ch) end
    end))

    local section = CreateSection(KillerTab, "ANTI STUN", false)
    CreateToggle(section, "Anti Stun (Pallet)", false, function(v)
        AS.enabled = v == true
        if AS.enabled then
            pcall(resolveRemotes)
            TianHub_Notify("Anti Stun", "Enabled", 2)
        end
    end)
end)()

-- ============================================================
-- FAST VAULT (Killer) - diport dari Killer Toolkit Tian:
--  * caranya sama persis dengan aslinya: atribut karakter "vaultspeedboost" diisi pengali (1.5x - 5x)
--  * modul terisolasi (closure), tanpa local baru di level file, default OFF
--  * cuma jalan di karakter killer (punya atribut breakspeed / swift, atau Team Killer); survivor ga disentuh
--  * OFF / ganti karakter / re-execute: nilai atribut dikembalikan ke nilai asalnya
-- ============================================================
;(function()
    local FV = getgenv().TianHub_FastVault or {}
    getgenv().TianHub_FastVault = FV
    FV.enabled = false
    FV.mul = 2.5
    FV.runId = (FV.runId or 0) + 1
    local runId = FV.runId
    local function alive() return FV.runId == runId end

    local LP = LocalPlayer
    local connId = 0
    local function keep(c)
        connId = connId + 1
        setConn("TianHub_FastVault_" .. connId, c)
        return c
    end

    local function isKiller(ch)
        if LP.Team and LP.Team.Name == "Killer" then return true end
        return ch:GetAttribute("breakspeed") ~= nil or ch:GetAttribute("swift") ~= nil
    end

    -- kembalikan atribut ke nilai asli (FV.applied / FV.orig disimpan di getgenv, jadi re-execute juga ikut bersih)
    local function restore()
        local ch = FV.applied
        FV.applied = nil
        if ch and ch.Parent then
            pcall(function() ch:SetAttribute("vaultspeedboost", FV.orig) end)
        end
        FV.orig = nil
    end
    restore() -- sisa dari eksekusi sebelumnya

    keep(RunService.Heartbeat:Connect(function()
        if not alive() then return end
        local ch = LP.Character
        if not ch or not ch.Parent then return end
        if FV.applied and FV.applied ~= ch then restore() end -- karakter diganti (respawn / ronde baru)
        if not FV.enabled or not isKiller(ch) then
            if FV.applied then restore() end
            return
        end
        if not FV.applied then
            FV.applied, FV.orig = ch, ch:GetAttribute("vaultspeedboost")
        end
        if ch:GetAttribute("vaultspeedboost") ~= FV.mul then
            pcall(function() ch:SetAttribute("vaultspeedboost", FV.mul) end)
        end
    end))

    local section = CreateSection(KillerTab, "FAST VAULT", false)
    CreateToggle(section, "Fast Vault Killer", false, function(v)
        FV.enabled = v == true
        if not FV.enabled then restore() end
    end)
    CreateSlider(section, "Vault Speed", 1.5, 5, 2.5, "x", function(v)
        FV.mul = math.clamp(tonumber(v) or 2.5, 1.5, 5)
    end, 1)
end)()


-- AUTO FARM SURVIVOR (generator) + AUTO FARM GIFT (VIP): fitur dihapus, toggle tetap tampil dengan label VIP.
do
    local farm = CreateSection("Farm", "AUTO FARM", false)
    UI.CreateVip(farm, "Auto Farm Survivor")
    local gift = CreateSection("Farm", "AUTO FARM GIFT", false)
    UI.CreateVip(gift, "Auto Farm Gift")
    UI.CreateVip(gift, "Gift Farm Invisible")
end

-- TianHub UI is finalized without a legacy loading renderer.
task.wait()
xpcall(function()
    local function arrange(tab, left, right)
        local entries = CardList[tab] or {}
        local byTitle = {}
        for _, entry in ipairs(entries) do byTitle[entry.title] = entry end
        local used = {}
        local function place(column, titles)
            for order, title in ipairs(titles) do
                local entry = byTitle[title]
                if entry then
                    entry.card.Parent = UI.pages[tab].columns[column]
                    entry.card.LayoutOrder = order
                    used[title] = true
                end
            end
        end
        place(1, left)
        place(2, right)
        -- Preserve any unlisted existing sections instead of dropping them.
        local leftOrder, rightOrder = #left + 1, #right + 1
        for _, entry in ipairs(entries) do
            if not used[entry.title] then
                local column = (#UI.pages[tab].columns[1]:GetChildren() <= #UI.pages[tab].columns[2]:GetChildren()) and 1 or 2
                entry.card.Parent = UI.pages[tab].columns[column]
                if column == 1 then
                    entry.card.LayoutOrder = leftOrder
                    leftOrder += 1
                else
                    entry.card.LayoutOrder = rightOrder
                    rightOrder += 1
                end
            end
        end
    end

    -- TIANHUB STUN INDICATOR (isolated module)
    -- Its controls are merged into the existing ESP > INFORMATION GroupBox.
    do
        local THS = {
            Enabled = false,
            Range = 500,
            SoundEnabled = true,
            SoundVolume = 5,
            SelectedSound = "Default",
            Cache = {},
            Conn = nil,
            Sounds = {
                ["an anime"]="128090092396552",
                ["Default"]="18843924331",
                ["Clash Royale"]="114072050006157",
                ["Blash"]="89068385567682",
                ["antek asing"]="129760109847577",
                ["hidup Jokowi"]="116121992738402",
                ["Kururin Kuru"]="119896940405402",
                ["Spongebob"]="6835794541",
                ["Fahhhh"]="123562480982353",
                ["Aughhh"]="9095205664",
                ["iPhone"]="4203251375",
                ["Siren"]="130677853589923",
            },
        }

        local function THS_IsKiller(player, character)
            if not player or player == LocalPlayer or not character then return false end
            local function hasRole(inst)
                if not inst then return false end
                local role = tostring(inst:GetAttribute("Role") or ""):lower()
                return role == "killer" or inst:GetAttribute("IsKiller") == true
            end
            if hasRole(player) or hasRole(character) then return true end
            if player.Team then
                local teamName = player.Team.Name:lower()
                if teamName:find("killer") or teamName:find("slasher")
                        or teamName:find("hunter") or teamName:find("monster") then
                    return true
                end
            end
            local killersFolder = workspace:FindFirstChild("Killers")
            if killersFolder and character:IsDescendantOf(killersFolder) then return true end
            return false
        end

        local function THS_IsStunned(character)
            if not character then return false end
            for _, attribute in ipairs({"IsStunned", "isStunned", "Stunned", "stunned", "IsStun", "Stun"}) do
                if character:GetAttribute(attribute) == true then return true end
            end
            local check = character:FindFirstChild("CheckInterractable")
            if check and (check:GetAttribute("isStunned") == true or check:GetAttribute("Stunned") == true) then
                return true
            end
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            local stunValue = humanoid and humanoid:FindFirstChild("StunValue")
            return stunValue ~= nil and tonumber(stunValue.Value) ~= nil and stunValue.Value > 0
        end

        local function THS_Remove(character, instant)
            local data = THS.Cache[character]
            if not data then return end
            THS.Cache[character] = nil
            if data.Stop then data.Stop() end
            if data.Gui then
                if instant then
                    pcall(function() data.Gui:Destroy() end)
                else
                    task.delay(0.22, function()
                        pcall(function() if data.Gui then data.Gui:Destroy() end end)
                    end)
                end
            end
        end

        local function THS_PlaySound(character)
            if not THS.SoundEnabled then return end
            local head = character and (character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart"))
            if not head then return end
            pcall(function()
                local sound = Instance.new("Sound")
                sound.Name = "TianHubStunAlert"
                sound.SoundId = "rbxassetid://" .. tostring(THS.Sounds[THS.SelectedSound] or THS.Sounds.Default)
                sound.Volume = THS.SoundVolume
                sound.RollOffMaxDistance = 500
                sound.RollOffMinDistance = 10
                sound.RollOffMode = Enum.RollOffMode.InverseTapered
                sound.Parent = head
                sound:Play()
                sound.Ended:Connect(function() pcall(function() sound:Destroy() end) end)
                task.delay(6, function() pcall(function() if sound.Parent then sound:Destroy() end end) end)
            end)
        end

        local function THS_CreateIndicator(character)
            if THS.Cache[character] then return end
            local head = character and character:FindFirstChild("Head")
            if not head then return end

            local billboard = Instance.new("BillboardGui")
            billboard.Name = "TianHubStunIndicator"
            billboard.Size = UDim2.fromOffset(136, 40)
            billboard.StudsOffset = Vector3.new(0, 3, 0)
            billboard.AlwaysOnTop = true
            billboard.LightInfluence = 0
            billboard.MaxDistance = 2000
            billboard.Adornee = head
            billboard.Parent = character

            -- Reuse the exact artwork ID used by TianHub's floating menu button.
            local background = Instance.new("ImageLabel")
            background.Name = "TianHubMenuBackground"
            background.Size = UDim2.fromScale(1, 1)
            background.Position = UDim2.fromScale(0, 0)
            background.BackgroundColor3 = Color3.fromRGB(17, 10, 32)
            background.BackgroundTransparency = 0
            background.BorderSizePixel = 0
            background.ClipsDescendants = true
            background.Image = "rbxassetid://134541569123256"
            background.ImageColor3 = Color3.fromRGB(190, 190, 190)
            background.ImageTransparency = 0.12
            background.ScaleType = Enum.ScaleType.Crop
            background.Parent = billboard
            Instance.new("UICorner", background).CornerRadius = UDim.new(0, 9)

            local shade = Instance.new("Frame")
            shade.Name = "ReadabilityOverlay"
            shade.Size = UDim2.fromScale(1, 1)
            shade.BackgroundColor3 = Color3.fromRGB(5, 5, 10)
            shade.BackgroundTransparency = 0.38
            shade.BorderSizePixel = 0
            shade.Parent = background
            Instance.new("UICorner", shade).CornerRadius = UDim.new(0, 9)

            local stroke = Instance.new("UIStroke")
            stroke.Color = Color3.fromRGB(255, 255, 255)
            stroke.Thickness = 1
            stroke.Transparency = 0.28
            stroke.Parent = background

            local title = Instance.new("TextLabel")
            title.Name = "StunText"
            title.BackgroundTransparency = 1
            title.Size = UDim2.fromScale(1, 1)
            title.Position = UDim2.fromScale(0, 0)
            title.Font = Enum.Font.GothamBlack
            title.Text = "STUNNED!"
            title.TextColor3 = Color3.new(1, 1, 1)
            title.TextSize = 15
            title.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
            title.TextStrokeTransparency = 0.55
            title.TextXAlignment = Enum.TextXAlignment.Center
            title.TextYAlignment = Enum.TextYAlignment.Center
            title.Parent = background

            background.Size = UDim2.fromOffset(0, 0)
            TweenService:Create(background, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
                Size = UDim2.fromScale(1, 1)
            }):Play()

            THS.Cache[character] = {
                Gui = billboard,
                Stop = function() end,
            }
            return THS.Cache[character]
        end

        local function THS_SetEnabled(value)
            THS.Enabled = value == true
            if THS.Conn then
                THS.Conn:Disconnect()
                THS.Conn = nil
            end
            if not THS.Enabled then
                for character in pairs(THS.Cache) do THS_Remove(character, true) end
                return
            end

            THS.Conn = RunService.Heartbeat:Connect(function()
                local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
                if not myRoot then return end
                local seen = {}
                for _, player in ipairs(Players:GetPlayers()) do
                    local character = player.Character
                    if character and THS_IsKiller(player, character) then
                        local root = character:FindFirstChild("HumanoidRootPart")
                        if root then
                            local distance = (root.Position - myRoot.Position).Magnitude
                            local stunned = distance <= THS.Range and THS_IsStunned(character)
                            seen[character] = true
                            local existing = THS.Cache[character]
                            if stunned and not existing then
                                local created = THS_CreateIndicator(character)
                                if created then THS_PlaySound(character) end
                            elseif not stunned and existing then
                                THS_Remove(character, false)
                            end
                        end
                    end
                end
                for character in pairs(THS.Cache) do
                    if not seen[character] or not character.Parent then
                        THS_Remove(character, true)
                    end
                end
            end)
        end

        -- Audio-only Tian stun alert. No BillboardGui, text, Highlight, or ESP is created.
        local DBDStunPistol = { Enabled = false, Seen = {}, Conn = nil, LastScan = 0 }
        local DBDStunLast = setmetatable({}, { __mode = "k" })
        local function DBDStunPistol_Play(character)
            local root = character and character:FindFirstChild("HumanoidRootPart")
            if not root then return end
            if os.clock() - (DBDStunLast[character] or -10) < 2.5 then return end -- anti suara dobel
            DBDStunLast[character] = os.clock()
            pcall(function()
                local sound = Instance.new("Sound")
                sound.Name = "DBDStunPistolSound"
                sound.Volume = 5
                sound.SoundId = "rbxassetid://140209514807090"
                sound.Parent = root
                sound:Play()
                sound.Ended:Connect(function() pcall(function() sound:Destroy() end) end)
                task.delay(6, function()
                    pcall(function() if sound.Parent then sound:Destroy() end end)
                end)
            end)
        end

        local function DBDStunPistol_SetEnabled(value)
            DBDStunPistol.Enabled = value == true
            if DBDStunPistol.Conn then
                DBDStunPistol.Conn:Disconnect()
                DBDStunPistol.Conn = nil
            end
            table.clear(DBDStunPistol.Seen)
            if not DBDStunPistol.Enabled then return end

            DBDStunPistol.Conn = RunService.Heartbeat:Connect(function()
                if os.clock() - DBDStunPistol.LastScan < 0.12 then return end
                DBDStunPistol.LastScan = os.clock()
                local active = {}
                for _, player in ipairs(Players:GetPlayers()) do
                    local character = player.Character
                    if character and THS_IsKiller(player, character) then
                        local stunned = THS_IsStunned(character)
                        if stunned then
                            active[character] = true
                            if not DBDStunPistol.Seen[character] then
                                DBDStunPistol_Play(character)
                            end
                        end
                    end
                end
                for character in pairs(DBDStunPistol.Seen) do
                    if not active[character] then
                        DBDStunPistol.Seen[character] = nil
                    end
                end
                for character in pairs(active) do
                    DBDStunPistol.Seen[character] = true
                end
            end)
        end

        getgenv().TianDBDStunSound = function(character)
            if DBDStunPistol.Enabled then DBDStunPistol_Play(character) end
        end

        CreateToggle(ToFSection, "DBD Stun Pistol", false, DBDStunPistol_SetEnabled)

        local stunSection = CreateSection(VisualTab, "STUN INDICATOR")
        CreateToggle(stunSection, "Enable Stun Indicator", false, THS_SetEnabled)
        TianHubState.CreateDropdown(stunSection, "Stun Sound", {
            "an anime", "Default", "Clash Royale", "Blash", "antek asing", "hidup Jokowi",
            "Kururin Kuru", "Spongebob", "Fahhhh", "Aughhh", "iPhone", "Siren"
        }, "Default", function(value)
                THS.SelectedSound = value
        end)
        CreateToggle(stunSection, "Stun Sound Alert", true, function(value)
            THS.SoundEnabled = value == true
        end)
        CreateButton(stunSection, "Preview Sound", function()
            pcall(function()
                local sound = Instance.new("Sound")
                sound.SoundId = "rbxassetid://" .. tostring(THS.Sounds[THS.SelectedSound] or THS.Sounds.Default)
                sound.Volume = THS.SoundVolume
                sound.Parent = LocalPlayer:FindFirstChildOfClass("PlayerGui") or workspace
                sound:Play()
                sound.Ended:Connect(function() pcall(function() sound:Destroy() end) end)
                task.delay(6, function() pcall(function() if sound.Parent then sound:Destroy() end end) end)
            end)
        end)
    end

    arrange("Main",
        { "MOVEMENT", "CAMERA SETTINGS", "CROSSHAIR", "STREAMER MODE" },
        { "GRAPHICS", "LIGHTING", "WEATHER & SKY", "FAKE AVATAR", "PRESET AKSESORIS & BODY" }
    )
    arrange("ESP",
        { "PLAYER ESP", "OBJECT ESP" },
        { "INFORMATION" }
    )
    arrange("Survivor",
        { "AUTO PARRY", "AUTO SKILL CHECK", "AUTO SKILL CHECK TRAP", "INVISIBLE (ANTI HIT)", "AUTO PALLET", "SURVIVAL" },
        { "INSTANT CHARGE 90/10", "SILENT AIM TOF", "SILENT FLASHLIGHT", "SPEED BOOST", "FLOWSTATE", "FAKE PERKS", "ANTI SLOW VAULT", "FARM SHIELD" }
    )
    arrange("Killer",
        { "SILENT VEIL SPEAR AIM", "SILENT AIM BUTCHER", "KILLER COMBAT", "KILLER ATTACK", "AUTO HIT" },
        { "COMBO HIDDEN", "DASH COMBO KNOCK", "DASH LOCK (HIDDEN)", "SELECT MASKED POWER", "KILLER ABILITIES", "NO SLOWDOWN KILLER" }
    )

    -- Settings cards are created directly by the UI builder, so order them here.
    -- Slots 1-2 of the right column are reserved for CONFIG MANAGER / INFO CONFIG (created after this block).
    local settingsLeft = { "GeneralCard", "AccentColorCard", "WindowCard", "PreferencesCard", "PlayerCard" }
    local settingsRight = { "CONFIGMANAGERCard", "INFOCONFIGCard", "ServerCard", "AboutCard" }
    local settingsCols = UI.pages.Settings.columns
    for column, names in ipairs({ settingsLeft, settingsRight }) do
        for order, name in ipairs(names) do
            local card = settingsCols[1]:FindFirstChild(name, true) or settingsCols[2]:FindFirstChild(name, true)
            if card then
                card.Parent = settingsCols[column]
                card.LayoutOrder = order
            end
        end
    end
end, function(e) logQuiet("[TianHub] arrange error: " .. tostring(e)) end)

--====================================================--
-- TIANHUB CONFIG MANAGER (ported from supplied TianHub)
-- Native TianHub Settings card; keeps existing feature code untouched.
--====================================================--
do
    local ConfigSection = CreateSection("Settings", "CONFIG MANAGER", false)
    pcall(function()
        local card = ConfigSection.Parent.Parent
        card.Parent = UI.pages.Settings.columns[2]
        card.LayoutOrder = 1
    end)
    local ConfigDir = "TianHub/Configs"
    local configName = ""
    local selectedConfig = nil
    local configDropdown = nil
    local autoLoadEnabled = false
    local autoLoadPath = ConfigDir .. "/_autoload.json"

    local function configNotify(message)
        pcall(function()
            if UI.toast then UI.toast("[CONFIG] " .. tostring(message)) end
        end)
    end

    local function ensureConfigDir()
        if type(isfolder) == "function" and type(makefolder) == "function" then
            pcall(function() if not isfolder("TianHub") then makefolder("TianHub") end end)
            pcall(function() if not isfolder(ConfigDir) then makefolder(ConfigDir) end end)
        end
    end

    local function getConfigFiles()
        local names = {}
        ensureConfigDir()
        if type(listfiles) == "function" then
            local ok, files = pcall(listfiles, ConfigDir)
            if ok and type(files) == "table" then
                for _, filePath in ipairs(files) do
                    local name = tostring(filePath):match("([^/\\]+)%.json$")
                    if name and name ~= "_autoload" then
                        table.insert(names, name)
                    end
                end
            end
        end
        table.sort(names)
        return names
    end

    local function refreshConfigDropdown()
        local names = getConfigFiles()
        if configDropdown and configDropdown.Holder then
            pcall(function() configDropdown.Holder:Destroy() end)
        end
        if #names == 0 then names = {"No saved configs"} end
        if not table.find(names, selectedConfig) then selectedConfig = nil end
        configDropdown = UI.makeDropdown(ConfigSection, "SAVED CONFIGS", names,
            selectedConfig or names[1], function(value)
                selectedConfig = value ~= "No saved configs" and value or nil
        end)
        return names
    end

    local function buildConfigSnapshot()
        local snapshot = {
            _version = 1,
            _timestamp = os.time(),
            _name = configName,
            _controls = {},
        }
        local keys = {}
        for key, control in pairs(UI.controls) do
            if type(control) == "table" and type(control.Get) == "function" and type(control.Set) == "function" then
                table.insert(keys, key)
            end
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local control = UI.controls[key]
            local ok, value = pcall(control.Get)
            if ok and (type(value) == "boolean" or type(value) == "number"
                    or type(value) == "string" or type(value) == "table") then
                local encodedOK = pcall(function() HttpService:JSONEncode(value) end)
                if encodedOK then snapshot._controls[key] = value end
            end
        end
        return snapshot
    end

    local function saveConfig(name)
        name = tostring(name or ""):gsub("[\\/:*?\"<>|]", "_"):gsub("^%s+", ""):gsub("%s+$", "")
        if name == "" then return false, "Isi nama config terlebih dahulu" end
        if type(writefile) ~= "function" then return false, "Executor tidak mendukung writefile" end
        ensureConfigDir()
        local snapshot = buildConfigSnapshot()
        snapshot._name = name
        local okEncode, encoded = pcall(function() return HttpService:JSONEncode(snapshot) end)
        if not okEncode then return false, "Gagal membuat data config" end
        local path = ConfigDir .. "/" .. name .. ".json"
        local okWrite = pcall(writefile, path, encoded)
        if not okWrite then return false, "Gagal menyimpan config" end
        configName, selectedConfig = name, name
        refreshConfigDropdown()
        return true, "Config tersimpan: " .. name
    end

    local function loadConfig(name, quiet)
        name = tostring(name or "")
        if name == "" or name == "No saved configs" then return false, "Pilih config terlebih dahulu" end
        if type(readfile) ~= "function" or type(isfile) ~= "function" then
            return false, "Executor tidak mendukung readfile/isfile"
        end
        local path = ConfigDir .. "/" .. name .. ".json"
        if not isfile(path) then return false, "Config tidak ditemukan: " .. name end
        local okRead, raw = pcall(readfile, path)
        if not okRead or type(raw) ~= "string" then return false, "Gagal membaca config" end
        local okDecode, snapshot = pcall(function() return HttpService:JSONDecode(raw) end)
        if not okDecode or type(snapshot) ~= "table" or type(snapshot._controls) ~= "table" then
            return false, "Format config tidak valid"
        end

        local applied, failed = 0, 0
        for key, value in pairs(snapshot._controls) do
            local control = UI.controls[key]
            if control and type(control.Set) == "function" then
                local okSet = pcall(function() control.Set(value, true) end)
                if okSet then applied = applied + 1 else failed = failed + 1 end
            else
                failed = failed + 1
            end
        end
        configName, selectedConfig = name, name
        if not quiet then
            configNotify("Loaded " .. name .. " • " .. applied .. " setting" .. (failed > 0 and (" • " .. failed .. " gagal") or ""))
        end
        return true, "Config dimuat: " .. name
    end

    CreateTextBox(ConfigSection, "CONFIG NAME", "Masukkan nama config", function(value)
        configName = value
    end)

    CreateButton(ConfigSection, "SAVE CONFIG", function()
        local ok, message = saveConfig(configName)
        configNotify(message)
    end)

    refreshConfigDropdown()

    CreateButton(ConfigSection, "LOAD CONFIG", function()
        local ok, message = loadConfig(selectedConfig or configName, false)
        if not ok then configNotify(message) end
    end)

    CreateButton(ConfigSection, "DELETE CONFIG", function()
        local name = selectedConfig
        if not name then configNotify("Pilih config terlebih dahulu"); return end
        local path = ConfigDir .. "/" .. name .. ".json"
        if type(isfile) == "function" and type(delfile) == "function" and isfile(path) then
            local ok = pcall(delfile, path)
            if ok then
                selectedConfig = nil
                refreshConfigDropdown()
                configNotify("Config dihapus: " .. name)
            else
                configNotify("Gagal menghapus config")
            end
        else
            configNotify("File config tidak ditemukan atau executor tidak mendukung delfile")
        end
    end)

    CreateButton(ConfigSection, "REFRESH CONFIG LIST", function()
        refreshConfigDropdown()
        configNotify("Daftar config diperbarui")
    end)

    CreateToggle(ConfigSection, "AUTO LOAD LAST CONFIG", false, function(enabled)
        autoLoadEnabled = enabled == true
        ensureConfigDir()
        if type(writefile) == "function" then
            local ok, encoded = pcall(function()
                return HttpService:JSONEncode({Enabled = autoLoadEnabled, Name = selectedConfig or configName})
            end)
            if ok then pcall(writefile, autoLoadPath, encoded) end
        end
    end)

    -- Restore the auto-load preference and last selected config after controls exist.
    task.defer(function()
        ensureConfigDir()
        if type(readfile) == "function" and type(isfile) == "function" and isfile(autoLoadPath) then
            local ok, raw = pcall(readfile, autoLoadPath)
            if ok and type(raw) == "string" then
                local decodedOK, data = pcall(function() return HttpService:JSONDecode(raw) end)
                if decodedOK and type(data) == "table" then
                    autoLoadEnabled = data.Enabled == true
                    local rememberedName = tostring(data.Name or "")
                    if autoLoadEnabled and rememberedName ~= "" then
                        task.wait(0.35)
                        local loaded, err = loadConfig(rememberedName, true)
                        if loaded then
                            configNotify("Auto loaded: " .. rememberedName)
                        else
                            warn("[TianHub Config] Auto load failed: " .. tostring(err))
                        end
                    end
                end
            end
        end
    end)
end

-- INFO CONFIG: adapted from the Config Info paragraph in the supplied TianHub.
do
    local InfoConfigSection = CreateSection("Settings", "INFO CONFIG", false)
    pcall(function()
        local card = InfoConfigSection.Parent.Parent
        card.Parent = UI.pages.Settings.columns[2]
        card.LayoutOrder = 2
    end)
    local info = Instance.new("TextLabel")
    info.Name = "ConfigUsageInfo"
    info.BackgroundTransparency = 1
    info.BorderSizePixel = 0
    info.Size = UDim2.new(1, -8, 0, 0)
    info.AutomaticSize = Enum.AutomaticSize.Y
    info.Font = Enum.Font.Gotham
    info.TextSize = 12
    info.TextColor3 = C.muted
    info.TextXAlignment = Enum.TextXAlignment.Left
    info.TextYAlignment = Enum.TextYAlignment.Top
    info.TextWrapped = true
    info.RichText = false
    info.Text = "CARA PAKAI CONFIG\n• Save: tulis nama config, klik Save\n• Load: pilih Saved Configs, klik Load\n• Load akan menerapkan kembali setting fitur yang tersimpan\n• Auto Load: config terakhir dapat dipulihkan saat script start\n• Delete: hapus config yang dipilih"
    info.Parent = InfoConfigSection
end

-- Show the TianHub interface even if an optional Killer integration fails.
-- Keep logo resolution isolated so it cannot prevent the menu from opening.
UI.gui.Enabled = true
pcall(function() UI.startLogoResolver(UI.gui) end)
pcall(function() UI.openUI() end)
originalPrint("TianHub loaded")
]=]
-- ============================================================
--  Script utama langsung dijalankan (tanpa key system)
-- ============================================================
do
    local f, err = loadstring(__TIAN_SRC)
    if f then
        f()
    else
        error("[TianHub] script utama gagal dimuat: " .. tostring(err))
    end
end
