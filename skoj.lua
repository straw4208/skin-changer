if getgenv().enableueskinchanger == nil then
    getgenv().enableueskinchanger = true
end
getgenv().cosmetic_silent_load = getgenv().cosmetic_silent_load or false

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")

local ReplicatedClass = require(ReplicatedStorage.Modules.ReplicatedClass)
local CosmeticLibrary = require(ReplicatedStorage.Modules.CosmeticLibrary)
local ItemLibrary = require(ReplicatedStorage.Modules.ItemLibrary)

local K_DATA  = ReplicatedClass:ToEnum("Data")
local K_SKIN  = ReplicatedClass:ToEnum("Skin")
local K_WRAP  = ReplicatedClass:ToEnum("Wrap")
local K_CHARM = ReplicatedClass:ToEnum("Charm")
local K_NAME  = ReplicatedClass:ToEnum("Name")

getgenv().CosmeticChanger = getgenv().CosmeticChanger or { Equipped = {}, FakeOwned = {}, FakeWeapons = {} }
local CosmeticState = getgenv().CosmeticChanger

local CONFIG_FOLDER = "Sleepless/Skinchanger"
local CONFIG_FILE = "Sleepless/Skinchanger/SleeplessaSkinchanger.json"

local function SaveConfig()
    if not writefile then return end
    pcall(function()
        if not isfolder or not isfolder(CONFIG_FOLDER) then makefolder(CONFIG_FOLDER) end
        local data = {
            Equipped = {},
            FakeOwned = CosmeticState.FakeOwned,
            FakeWeapons = CosmeticState.FakeWeapons,
            enableueskinchanger = getgenv().enableueskinchanger,
        }
        for weapon, cosmetics in pairs(CosmeticState.Equipped) do
            data.Equipped[weapon] = {}
            for cType, cData in pairs(cosmetics) do
                if cData and cData.Name then
                    data.Equipped[weapon][cType] = { Name = cData.Name, Seed = cData.Seed, Inverted = cData.Inverted }
                end
            end
        end
        writefile(CONFIG_FILE, HttpService:JSONEncode(data))
    end)
end

local function LoadConfig()
    if not readfile or not isfile or not isfile(CONFIG_FILE) then return end
    pcall(function()
        local data = HttpService:JSONDecode(readfile(CONFIG_FILE))
        if data.enableueskinchanger ~= nil then
            getgenv().enableueskinchanger = data.enableueskinchanger
        end
        if data.Equipped then
            for weapon, cosmetics in pairs(data.Equipped) do
                CosmeticState.Equipped[weapon] = {}
                for cType, cData in pairs(cosmetics) do
                    local base = CosmeticLibrary.Cosmetics[cData.Name]
                    if base then
                        local clone = table.clone(base)
                        clone.Name = cData.Name
                        clone.Seed = cData.Seed or math.random(1, 1000000)
                        clone.Inverted = cData.Inverted or false
                        CosmeticState.Equipped[weapon][cType] = clone
                    end
                end
            end
        end
        if data.FakeOwned then CosmeticState.FakeOwned = data.FakeOwned end
        if data.FakeWeapons then CosmeticState.FakeWeapons = data.FakeWeapons end
    end)
end

local function GetWeaponList()
    local list = {}
    for name, data in pairs(ItemLibrary.Items) do
        if data.Class == "Primary" or data.Class == "Secondary" or data.Class == "Melee" or data.Class == "Utility" then
            if not string.find(string.upper(name), "MISSING") then
                table.insert(list, name)
            end
        end
    end
    table.sort(list)
    return list
end

local function GetCosmeticList(category, weaponName, searchText)
    local list = { "None", "Random" }
    local filter = string.lower(searchText or "")
    for name, info in pairs(CosmeticLibrary.Cosmetics) do
        if info.Type == category then
            if category == "Skin" then
                if (info.ItemName == weaponName or info.ItemName == nil) and (filter == "" or string.find(string.lower(name), filter, 1, true)) then
                    table.insert(list, name)
                end
            elseif filter == "" or string.find(string.lower(name), filter, 1, true) then
                table.insert(list, name)
            end
        end
    end
    table.sort(list)
    return list
end

local function CloneCosmetic(name, cosmeticType)
    local base = CosmeticLibrary.Cosmetics[name]
    if not base then return nil end
    local clone = table.clone(base)
    clone.Name = name
    clone.Type = clone.Type or cosmeticType
    clone.Seed = clone.Seed or math.random(1, 1000000)
    if clone.Inverted == nil then clone.Inverted = false end
    return clone
end

local function BuildPayload(source)
    if not source then return nil end
    local payload = table.clone(source)
    payload.Name = source.Name or payload.Name
    payload.Seed = source.Seed or math.random(1, 1000000)
    if payload.Inverted == nil then payload.Inverted = false end
    payload.Type = payload.Type or "Skin"
    return payload
end

local function GetFighterController()
    local ok, fc = pcall(function()
        return require(LocalPlayer.PlayerScripts.Controllers.FighterController)
    end)
    return ok and fc or nil
end

local function GetLocalFighter()
    local fc = GetFighterController()
    if not fc then return nil, nil end
    local fighter = fc.LocalFighter
    if not fighter then
        local ok, f = pcall(function() return fc:GetFighter(LocalPlayer) end)
        if ok then fighter = f end
    end
    return fc, fighter
end

local function GetViewModelForItem(item)
    if not item then return nil end
    local vm = item.ViewModel
    if not vm then
        local ok, v = pcall(function()
            if type(item.Get) == "function" then
                local serial = item:Get("ViewModel")
                if serial and serial.Name then
                    return serial
                end
            end
        end)
        if ok then vm = v end
    end
    return vm
end

local function ApplyToEquipped(weaponName, cosmeticType)
    task.spawn(function()
        local fc, fighter = GetLocalFighter()
        if not fc or not fighter then return end
        local item = fighter.EquippedItem
        if not item or item.Name ~= weaponName then return end

        local cfg = CosmeticState.Equipped[weaponName]

        if item.Data then
            local itemData = item.Data
            if cfg and cfg.Skin and K_SKIN then
                local skinData = BuildPayload(cfg.Skin)
                itemData[K_SKIN] = skinData
                itemData[K_NAME] = skinData.Name
            elseif K_SKIN then
                itemData[K_SKIN] = nil
            end
            if cfg and cfg.Wrap and K_WRAP then
                itemData[K_WRAP] = BuildPayload(cfg.Wrap)
            elseif K_WRAP then
                itemData[K_WRAP] = nil
            end
            if cfg and cfg.Charm and K_CHARM then
                itemData[K_CHARM] = BuildPayload(cfg.Charm)
            elseif K_CHARM then
                itemData[K_CHARM] = nil
            end
        end

        local vm = GetViewModelForItem(item)
        if vm and type(vm) == "table" then
            if vm[K_DATA] then
                local data = vm[K_DATA]
                if cfg and cfg.Skin and K_SKIN then
                    local skinData = BuildPayload(cfg.Skin)
                    data[K_SKIN] = skinData
                    data[K_NAME] = skinData.Name
                elseif K_SKIN then
                    data[K_SKIN] = nil
                end
                if cfg and cfg.Wrap and K_WRAP then
                    data[K_WRAP] = BuildPayload(cfg.Wrap)
                elseif K_WRAP then
                    data[K_WRAP] = nil
                end
                if cfg and cfg.Charm and K_CHARM then
                    data[K_CHARM] = BuildPayload(cfg.Charm)
                elseif K_CHARM then
                    data[K_CHARM] = nil
                end
            end

            if type(vm._UpdateSkin) == "function" then
                pcall(function() vm:_UpdateSkin() end)
            end
            if type(vm._UpdateWrap) == "function" then
                pcall(function() vm:_UpdateWrap() end)
            end
            if type(vm._UpdateCharm) == "function" then
                pcall(function() vm:_UpdateCharm() end)
            end
            if type(vm._Rebuild) == "function" then
                pcall(function() vm:_Rebuild() end)
            end
        end

        if cfg and cfg.Skin and type(item.SetupItemVisual) == "function" then
            pcall(function() item:SetupItemVisual() end)
        end
        if cfg and cfg.Skin and type(item.UpdateViewModel) == "function" then
            pcall(function() item:UpdateViewModel() end)
        end
    end)
end

local function SetWeaponCosmetic(weaponName, cosmeticType, cosmeticName)
    if not CosmeticState.Equipped[weaponName] then CosmeticState.Equipped[weaponName] = {} end

    if cosmeticName == "None" or cosmeticName == "" then
        CosmeticState.Equipped[weaponName][cosmeticType] = nil
    elseif cosmeticName == "Random" then
        local list = GetCosmeticList(cosmeticType, weaponName, "")
        local pick = list[math.random(3, #list)]
        if pick then
            CosmeticState.Equipped[weaponName][cosmeticType] = CloneCosmetic(pick, cosmeticType)
        end
    else
        local cloned = CloneCosmetic(cosmeticName, cosmeticType)
        if cloned then CosmeticState.Equipped[weaponName][cosmeticType] = cloned end
    end

    SaveConfig()
    ApplyToEquipped(weaponName, cosmeticType)
end

local function ApplyToAll(cosmeticType, cosmeticName)
    local weapons = GetWeaponList()
    for _, weaponName in ipairs(weapons) do
        if not CosmeticState.Equipped[weaponName] then CosmeticState.Equipped[weaponName] = {} end

        if cosmeticName == "None" or cosmeticName == "" then
            CosmeticState.Equipped[weaponName][cosmeticType] = nil
        elseif cosmeticName == "Random" then
            local list = GetCosmeticList(cosmeticType, weaponName, "")
            local pick = list[math.random(3, #list)]
            if pick then
                CosmeticState.Equipped[weaponName][cosmeticType] = CloneCosmetic(pick, cosmeticType)
            end
        else
            local cloned = CloneCosmetic(cosmeticName, cosmeticType)
            if cloned then CosmeticState.Equipped[weaponName][cosmeticType] = cloned end
        end
    end
    SaveConfig()
    local fc, fighter = GetLocalFighter()
    if fc and fighter and fighter.EquippedItem then
        ApplyToEquipped(fighter.EquippedItem.Name, cosmeticType)
    end
    if getgenv().RefreshGrid then getgenv().RefreshGrid() end
end

pcall(function()
    local pdc = require(LocalPlayer.PlayerScripts.Controllers.PlayerDataController)

    local oldGet = pdc.Get
    pdc.Get = function(self, key, ...)
        local val = oldGet(self, key, ...)
        if key == "CosmeticInventory" then
            local prx = val or {}
            return setmetatable(prx, {
                __index = function(t, k)
                    if CosmeticState.FakeOwned[k] then return true end
                    return nil
                end
            })
        end
        if key == "WeaponInventory" or key == "FreeWeaponUnlockCheck" then
            local inv = val or {}
            if type(inv) ~= "table" then inv = {} end
            local newInv = table.clone(inv)
            for wName, isFake in pairs(CosmeticState.FakeWeapons) do
                if isFake then
                    local found = false
                    for _, w in ipairs(newInv) do
                        if w.Name == wName then found = true break end
                    end
                    if not found then
                        table.insert(newInv, { Name = wName, Level = 1, XP = 0, IsFavorited = false })
                    end
                end
            end
            return newInv
        end
        return val
    end

    local oldGetWeaponData = pdc.GetWeaponData
    pdc.GetWeaponData = function(self, weaponName, ...)
        local result = oldGetWeaponData(self, weaponName, ...)
        if not result then
            if CosmeticState.FakeWeapons[weaponName] then
                result = { Name = weaponName, Level = 1, XP = 0, IsFavorited = false }
            else
                return nil
            end
        end
        local cfg = CosmeticState.Equipped[weaponName]
        if cfg then
            local newResult = table.clone(result)
            newResult.Name = weaponName
            if cfg.Skin then
                newResult.Skin = BuildPayload(cfg.Skin)
            else
                newResult.Skin = result.Skin
            end
            newResult.Wrap = cfg.Wrap or result.Wrap
            newResult.Charm = cfg.Charm or result.Charm
            return newResult
        end
        return result
    end
end)

pcall(function()
    local ClientViewModel = require(LocalPlayer.PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel)
    local oldNew = ClientViewModel.new
    ClientViewModel.new = function(replicated, item)
        local owner = item.ClientFighter and item.ClientFighter.Player
        if owner == LocalPlayer and replicated and replicated[K_DATA] then
            local cfg = CosmeticState.Equipped[item.Name]
            if cfg then
                if cfg.Skin and K_SKIN then
                    local skin = BuildPayload(cfg.Skin)
                    replicated[K_DATA][K_SKIN] = skin
                    replicated[K_DATA][K_NAME] = skin.Name
                end
                if cfg.Wrap and K_WRAP then
                    replicated[K_DATA][K_WRAP] = BuildPayload(cfg.Wrap)
                end
                if cfg.Charm and K_CHARM then
                    replicated[K_DATA][K_CHARM] = BuildPayload(cfg.Charm)
                end
            end
        end
        return oldNew(replicated, item)
    end
end)

pcall(function()
    local origOwns = CosmeticLibrary.OwnsCosmetic
    CosmeticLibrary.OwnsCosmetic = function(self, inventory, name, weapon)
        if CosmeticState.FakeOwned[name] then return true end
        return origOwns(self, inventory, name, weapon)
    end
end)

local CosmeticViewportFrame
do
    local ok, mod = pcall(function()
        return require(LocalPlayer.PlayerScripts.Modules.CosmeticViewportFrame)
    end)
    if ok then CosmeticViewportFrame = mod end
end

local oldUi = CoreGui:FindFirstChild("CustomSkinchangerUI")
if oldUi then oldUi:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CustomSkinchangerUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = CoreGui
ScreenGui.Enabled = false

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 550, 0, 760)
MainFrame.Position = UDim2.new(0.5, -275, 0.5, -380)
MainFrame.BackgroundColor3 = Color3.fromRGB(18, 18, 20)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Parent = ScreenGui
Instance.new("UICorner", MainFrame).CornerRadius = UDim.new(0, 6)
local stroke = Instance.new("UIStroke", MainFrame)
stroke.Color = Color3.fromRGB(40, 40, 45)
stroke.Thickness = 1

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, 0, 0, 30)
Title.BackgroundTransparency = 1
Title.Text = "Insomnia Skin changer"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 15
Title.Parent = MainFrame

local UnlockTitle = Instance.new("TextLabel")
UnlockTitle.Size = UDim2.new(1, -20, 0, 20)
UnlockTitle.Position = UDim2.new(0, 10, 0, 35)
UnlockTitle.BackgroundTransparency = 1
UnlockTitle.Text = "Unlocker Options"
UnlockTitle.TextColor3 = Color3.fromRGB(200, 200, 200)
UnlockTitle.Font = Enum.Font.GothamBold
UnlockTitle.TextSize = 12
UnlockTitle.TextXAlignment = Enum.TextXAlignment.Left
UnlockTitle.Parent = MainFrame

local UnlockWeaponsBtn = Instance.new("TextButton")
UnlockWeaponsBtn.Size = UDim2.new(0.5, -8, 0, 30)
UnlockWeaponsBtn.Position = UDim2.new(0, 10, 0, 60)
UnlockWeaponsBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
UnlockWeaponsBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
UnlockWeaponsBtn.Font = Enum.Font.GothamBold
UnlockWeaponsBtn.TextSize = 13
UnlockWeaponsBtn.Text = "Unlock All Weapons"
UnlockWeaponsBtn.Parent = MainFrame
Instance.new("UICorner", UnlockWeaponsBtn).CornerRadius = UDim.new(0, 4)
UnlockWeaponsBtn.MouseButton1Click:Connect(function()
    for name, data in pairs(ItemLibrary.Items) do
        if not string.find(string.upper(name), "MISSING") then
            CosmeticState.FakeWeapons[name] = true
        end
    end
    SaveConfig()
end)

local LockAllBtn = Instance.new("TextButton")
LockAllBtn.Size = UDim2.new(0.5, -8, 0, 30)
LockAllBtn.Position = UDim2.new(0.5, -2, 0, 60)
LockAllBtn.BackgroundColor3 = Color3.fromRGB(50, 30, 30)
LockAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
LockAllBtn.Font = Enum.Font.GothamBold
LockAllBtn.TextSize = 13
LockAllBtn.Text = "Lock Everything"
LockAllBtn.Parent = MainFrame
Instance.new("UICorner", LockAllBtn).CornerRadius = UDim.new(0, 4)
LockAllBtn.MouseButton1Click:Connect(function()
    CosmeticState.FakeOwned = {}
    CosmeticState.FakeWeapons = {}
    SaveConfig()
end)

local ApplyAllBtn = Instance.new("TextButton")
ApplyAllBtn.Size = UDim2.new(1, -20, 0, 30)
ApplyAllBtn.Position = UDim2.new(0, 10, 0, 95)
ApplyAllBtn.BackgroundColor3 = Color3.fromRGB(30, 60, 30)
ApplyAllBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ApplyAllBtn.Font = Enum.Font.GothamBold
ApplyAllBtn.TextSize = 13
ApplyAllBtn.Text = "Apply Current Cosmetic To All Weapons"
ApplyAllBtn.Parent = MainFrame
Instance.new("UICorner", ApplyAllBtn).CornerRadius = UDim.new(0, 4)

local WeaponFilter = Instance.new("TextBox")
WeaponFilter.Size = UDim2.new(1, -20, 0, 30)
WeaponFilter.Position = UDim2.new(0, 10, 0, 140)
WeaponFilter.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
WeaponFilter.TextColor3 = Color3.fromRGB(255, 255, 255)
WeaponFilter.PlaceholderText = "weapon filter..."
WeaponFilter.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
WeaponFilter.Text = ""
WeaponFilter.Font = Enum.Font.Gotham
WeaponFilter.TextSize = 14
WeaponFilter.TextXAlignment = Enum.TextXAlignment.Left
WeaponFilter.Parent = MainFrame
Instance.new("UICorner", WeaponFilter).CornerRadius = UDim.new(0, 4)
Instance.new("UIPadding", WeaponFilter).PaddingLeft = UDim.new(0, 8)

local WeaponScroll = Instance.new("ScrollingFrame")
WeaponScroll.Size = UDim2.new(1, -20, 0, 165)
WeaponScroll.Position = UDim2.new(0, 10, 0, 175)
WeaponScroll.BackgroundTransparency = 1
WeaponScroll.BorderSizePixel = 0
WeaponScroll.ScrollBarThickness = 2
WeaponScroll.Parent = MainFrame

local WeaponLayout = Instance.new("UIGridLayout")
WeaponLayout.Parent = WeaponScroll
WeaponLayout.CellSize = UDim2.new(0, 100, 0, 100)
WeaponLayout.CellPadding = UDim2.new(0, 6, 0, 6)
WeaponLayout.SortOrder = Enum.SortOrder.LayoutOrder

local CosmeticFilter = Instance.new("TextBox")
CosmeticFilter.Size = UDim2.new(1, -20, 0, 30)
CosmeticFilter.Position = UDim2.new(0, 10, 0, 345)
CosmeticFilter.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
CosmeticFilter.TextColor3 = Color3.fromRGB(255, 255, 255)
CosmeticFilter.PlaceholderText = "cosmetic filter..."
CosmeticFilter.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
CosmeticFilter.Text = ""
CosmeticFilter.Font = Enum.Font.Gotham
CosmeticFilter.TextSize = 14
CosmeticFilter.TextXAlignment = Enum.TextXAlignment.Left
CosmeticFilter.Parent = MainFrame
Instance.new("UICorner", CosmeticFilter).CornerRadius = UDim.new(0, 4)
Instance.new("UIPadding", CosmeticFilter).PaddingLeft = UDim.new(0, 8)

local CosmeticScroll = Instance.new("ScrollingFrame")
CosmeticScroll.Size = UDim2.new(1, -20, 0, 225)
CosmeticScroll.Position = UDim2.new(0, 10, 0, 380)
CosmeticScroll.BackgroundTransparency = 1
CosmeticScroll.BorderSizePixel = 0
CosmeticScroll.ScrollBarThickness = 2
CosmeticScroll.Parent = MainFrame

local CosmeticLayout = Instance.new("UIGridLayout")
CosmeticLayout.Parent = CosmeticScroll
CosmeticLayout.CellSize = UDim2.new(0, 100, 0, 100)
CosmeticLayout.CellPadding = UDim2.new(0, 6, 0, 6)
CosmeticLayout.SortOrder = Enum.SortOrder.LayoutOrder

local TypeBtn = Instance.new("TextButton")
TypeBtn.Size = UDim2.new(1, -20, 0, 30)
TypeBtn.Position = UDim2.new(0, 10, 0, 615)
TypeBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
TypeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TypeBtn.Font = Enum.Font.GothamBold
TypeBtn.TextSize = 14
TypeBtn.Text = "Skins"
TypeBtn.TextXAlignment = Enum.TextXAlignment.Left
TypeBtn.Parent = MainFrame
Instance.new("UICorner", TypeBtn).CornerRadius = UDim.new(0, 4)
Instance.new("UIPadding", TypeBtn).PaddingLeft = UDim.new(0, 8)

local Arrow = Instance.new("TextLabel")
Arrow.Size = UDim2.new(0, 20, 1, 0)
Arrow.Position = UDim2.new(1, -25, 0, 0)
Arrow.BackgroundTransparency = 1
Arrow.Text = ">"
Arrow.TextColor3 = Color3.fromRGB(255, 255, 255)
Arrow.Font = Enum.Font.Gotham
Arrow.TextSize = 14
Arrow.Parent = TypeBtn

local ResetBtn = Instance.new("TextButton")
ResetBtn.Size = UDim2.new(1, -20, 0, 30)
ResetBtn.Position = UDim2.new(0, 10, 0, 655)
ResetBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
ResetBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ResetBtn.Font = Enum.Font.Gotham
ResetBtn.TextSize = 14
ResetBtn.Text = "reset to defaults"
ResetBtn.Parent = MainFrame
Instance.new("UICorner", ResetBtn).CornerRadius = UDim.new(0, 4)

local currentWeapon = "Assault Rifle"
local currentCategory = "Skin"
local selectedCosmetic = "None"

local weaponList = GetWeaponList()
local weaponButtons = {}
local cosmeticButtons = {}

local function MakeCard(parent, name, isWeapon, category)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 100, 0, 100)
    btn.BackgroundColor3 = Color3.fromRGB(25, 25, 28)
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.Name = name
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

    local previewHolder = Instance.new("Frame")
    previewHolder.Size = UDim2.new(1, -10, 0.75, 0)
    previewHolder.Position = UDim2.new(0, 5, 0, 5)
    previewHolder.BackgroundTransparency = 1
    previewHolder.ClipsDescendants = true
    previewHolder.Parent = btn

    local imageId = nil
    if category == "Skin" or isWeapon then
        local skinInfo = ItemLibrary.ViewModels and ItemLibrary.ViewModels[name]
        if skinInfo and (skinInfo.Image or skinInfo.ImageHighResolution) then
            imageId = skinInfo.Image or skinInfo.ImageHighResolution
        else
            local info = CosmeticLibrary.Cosmetics[name]
            if info then
                imageId = info.Image or info.Icon
            end
        end
    else
        local info = CosmeticLibrary.Cosmetics[name]
        if info then
            imageId = info.Image or info.Icon
        end
    end

    if imageId then
        local img = Instance.new("ImageLabel")
        img.Size = UDim2.fromScale(1.5, 1.5)
        img.AnchorPoint = Vector2.new(0.5, 0.5)
        img.Position = UDim2.fromScale(0.5, 0.5)
        img.BackgroundTransparency = 1
        img.ScaleType = Enum.ScaleType.Crop
        img.Image = imageId
        img.Parent = previewHolder
    elseif CosmeticViewportFrame then
        task.spawn(function()
            local ok, result = pcall(function()
                return CosmeticViewportFrame.new(name)
            end)
            if ok and result then
                local gui = result
                if typeof(result) == "table" and result.Frame then
                    gui = result.Frame
                end
                if typeof(gui) == "Instance" then
                    local clone = gui:Clone()
                    clone.Parent = previewHolder
                    clone.AnchorPoint = Vector2.new(0.5, 0.5)
                    clone.Position = UDim2.fromScale(0.5, 0.5)
                    clone.Size = UDim2.fromScale(1, 1)
                    clone.BackgroundTransparency = 1

                    local vp = clone:FindFirstChildWhichIsA("ViewportFrame", true)
                    if vp then
                        vp.Ambient = Color3.fromRGB(220, 220, 220)
                        vp.LightColor = Color3.fromRGB(255, 255, 255)
                        vp.LightDirection = Vector3.new(-0.5, -1, -0.5)
                    end
                end
            else
                local img = Instance.new("ImageLabel")
                img.Size = UDim2.fromScale(1, 1)
                img.AnchorPoint = Vector2.new(0.5, 0.5)
                img.Position = UDim2.fromScale(0.5, 0.5)
                img.BackgroundTransparency = 1
                img.ScaleType = Enum.ScaleType.Fit
                img.Image = "rbxassetid://6031090990"
                img.Parent = previewHolder
            end
        end)
    end

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -10, 0.25, 0)
    lbl.Position = UDim2.new(0, 5, 0.75, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = name
    lbl.TextScaled = false
    lbl.TextSize = 12
    lbl.TextWrapped = true
    lbl.TextColor3 = Color3.new(1, 1, 1)
    lbl.Font = Enum.Font.GothamBold
    lbl.Parent = btn

    local highlight = Instance.new("UIStroke")
    highlight.Color = Color3.fromRGB(100, 255, 100)
    highlight.Thickness = 2
    highlight.Enabled = false
    highlight.Parent = btn

    local equippedDot = Instance.new("Frame")
    equippedDot.Size = UDim2.new(0, 8, 0, 8)
    equippedDot.Position = UDim2.new(1, -12, 0, 4)
    equippedDot.BackgroundColor3 = Color3.fromRGB(100, 255, 100)
    equippedDot.BorderSizePixel = 0
    equippedDot.Visible = false
    equippedDot.Parent = btn
    Instance.new("UICorner", equippedDot).CornerRadius = UDim.new(1, 0)

    return { Button = btn, Stroke = highlight, Dot = equippedDot }
end

for _, weaponName in ipairs(weaponList) do
    local card = MakeCard(WeaponScroll, weaponName, true, "Skin")
    card.Button.MouseButton1Click:Connect(function()
        currentWeapon = weaponName
        getgenv().RefreshGrid()
    end)
    weaponButtons[weaponName] = card
end

for name, info in pairs(CosmeticLibrary.Cosmetics) do
    local card = MakeCard(CosmeticScroll, name, false, info.Type or "Skin")
    card.Button.MouseButton1Click:Connect(function()
        selectedCosmetic = name
        SetWeaponCosmetic(currentWeapon, currentCategory, name)
        getgenv().RefreshGrid()
    end)
    cosmeticButtons[name] = { Button = card.Button, Stroke = card.Stroke, Dot = card.Dot, Info = info }
end

local types = { "Skin", "Wrap", "Charm" }
TypeBtn.MouseButton1Click:Connect(function()
    local index = table.find(types, currentCategory) or 1
    index = index % #types + 1
    currentCategory = types[index]
    TypeBtn.Text = currentCategory .. "s"
    getgenv().RefreshGrid()
end)

ApplyAllBtn.MouseButton1Click:Connect(function()
    ApplyToAll(currentCategory, selectedCosmetic)
end)

ResetBtn.MouseButton1Click:Connect(function()
    for weapon in pairs(CosmeticState.Equipped) do
        CosmeticState.Equipped[weapon] = nil
    end
    SaveConfig()
    task.spawn(function()
        local fc, fighter = GetLocalFighter()
        if fc and fighter and fighter.EquippedItem then
            local slot = fighter.EquippedSlot
            pcall(function() fc:EquipItem(slot) end)
        end
    end)
    getgenv().RefreshGrid()
end)

getgenv().RefreshGrid = function()
    local cosmeticList = GetCosmeticList(currentCategory, currentWeapon, CosmeticFilter.Text)
    local lookup = {}
    for _, name in ipairs(cosmeticList) do lookup[name] = true end

    for wName, card in pairs(weaponButtons) do
        card.Stroke.Enabled = (wName == currentWeapon)
    end

    for name, entry in pairs(cosmeticButtons) do
        local visible = lookup[name] and entry.Info.Type == currentCategory
        if name == "None" or name == "Random" then visible = lookup[name] end
        entry.Button.Visible = visible
        entry.Button.LayoutOrder = table.find(cosmeticList, name) or 0

        if visible then
            local isEquipped = (CosmeticState.Equipped[currentWeapon]
                and CosmeticState.Equipped[currentWeapon][currentCategory]
                and CosmeticState.Equipped[currentWeapon][currentCategory].Name == name)

            entry.Stroke.Enabled = isEquipped
            entry.Dot.Visible = isEquipped
        end
    end

    local rows = math.ceil(#cosmeticList / 5)
    CosmeticScroll.CanvasSize = UDim2.new(0, 0, 0, rows * 106)
end

local weaponSearchDebounce
WeaponFilter:GetPropertyChangedSignal("Text"):Connect(function()
    if weaponSearchDebounce then task.cancel(weaponSearchDebounce) end
    weaponSearchDebounce = task.delay(0.2, function()
        local text = string.lower(WeaponFilter.Text)
        for wName, card in pairs(weaponButtons) do
            card.Button.Visible = (text == "" or string.find(string.lower(wName), text, 1, true))
        end
    end)
end)

local cosmeticSearchDebounce
CosmeticFilter:GetPropertyChangedSignal("Text"):Connect(function()
    if cosmeticSearchDebounce then task.cancel(cosmeticSearchDebounce) end
    cosmeticSearchDebounce = task.delay(0.15, function()
        if getgenv().RefreshGrid then getgenv().RefreshGrid() end
    end)
end)

local dragging, dragInput, dragStart, startPos
MainFrame.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = MainFrame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
MainFrame.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then dragInput = input end
end)
UserInputService.InputChanged:Connect(function(input)
    if input == dragInput and dragging then
        local delta = input.Position - dragStart
        MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

LoadConfig()
getgenv().RefreshGrid()

getgenv().RefreshSkinchangerVisibility = function()
    if not ScreenGui then return end
    local mainMenuVisible = true
    if Library then
        if Library.Unloaded ~= nil then
            mainMenuVisible = (Library.Unloaded == false)
        elseif Library.Window and Library.Window.Visible ~= nil then
            mainMenuVisible = Library.Window.Visible
        end
    end
    local toggleOn = (getgenv().enableueskinchanger == true)
    local silentBlocked = (getgenv().cosmetic_silent_load == true)
    ScreenGui.Enabled = (mainMenuVisible and toggleOn and not silentBlocked)
end

if getgenv().cosmetic_silent_load then
    getgenv().enableueskinchanger = false
end

getgenv().RefreshSkinchangerVisibility()

task.spawn(function()
    while true do
        task.wait(0.1)
        getgenv().RefreshSkinchangerVisibility()
    end
end)
