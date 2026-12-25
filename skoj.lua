-- skinchanger
local genv = getgenv()
if genv.enableueskinchanger == nil then
    genv.enableueskinchanger = true
end
genv.cosmetic_silent_load = genv.cosmetic_silent_load or false

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local LocalPlayer = Players.LocalPlayer

local ReplicatedClass = require(ReplicatedStorage.Modules.ReplicatedClass)
local CosmeticLibrary = require(ReplicatedStorage.Modules.CosmeticLibrary)
local ItemLibrary = require(ReplicatedStorage.Modules.ItemLibrary)
local EnumLibrary = require(ReplicatedStorage.Modules.EnumLibrary)

local PlayerScripts = LocalPlayer:WaitForChild("PlayerScripts")
local Controllers = PlayerScripts:WaitForChild("Controllers")

local function safeRequire(parent, name)
    local ok, mod = pcall(function()
        local m = parent:WaitForChild(name, 5)
        if not m then return nil end
        return require(m)
    end)
    return ok and mod or nil
end

local PlayerDataController = safeRequire(Controllers, "PlayerDataController")
local FighterController = safeRequire(Controllers, "FighterController")
local WrapController = safeRequire(Controllers, "WrapController")

local function toEnum(name)
    if name == nil then return nil end
    local map = rawget(EnumLibrary, "_to_enum")
    if type(map) == "table" and map[name] ~= nil then return map[name] end
    local ok, res = pcall(EnumLibrary.ToEnum, EnumLibrary, name, true)
    if ok and res ~= nil then return res end
    local ok2, res2 = pcall(function() return ReplicatedClass:ToEnum(name) end)
    if ok2 and res2 ~= nil then return res2 end
    return name
end

local function fromEnum(value)
    if value == nil then return nil end
    local map = rawget(EnumLibrary, "_from_enum")
    if type(map) == "table" and map[value] ~= nil then return map[value] end
    local ok, res = pcall(EnumLibrary.FromEnum, EnumLibrary, value, true)
    if ok and res ~= nil then return res end
    return nil
end

local function getDataTable(payload)
    if type(payload) ~= "table" then return nil, nil, false end
    local dataKey = toEnum("Data")
    if dataKey and type(payload[dataKey]) == "table" then
        return payload[dataKey], dataKey, true
    end
    if type(payload.Data) == "table" then
        return payload.Data, "Data", false
    end
    return nil, nil, false
end

local function getField(data, key)
    if type(data) ~= "table" then return nil end
    local enumKey = toEnum(key)
    if enumKey ~= nil and data[enumKey] ~= nil then return data[enumKey] end
    return data[key]
end

local function sameCosmetic(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a.Name == b.Name
        and a.Inverted == b.Inverted
        and a.Metadata == b.Metadata
        and a.Seed == b.Seed
end

local function isNone(name)
    return name == nil or name == "" or name == "None" or name == "NONE_COSMETIC"
end

local function isRandom(name)
    return name == "Random" or name == "RANDOM_COSMETIC"
end

local State = genv.CosmeticChanger or {}
genv.CosmeticChanger = State
State.Equipped = State.Equipped or {}
State.FakeOwned = State.FakeOwned or {}
State.FakeWeapons = State.FakeWeapons or {}
State.Resolved = State.Resolved or {}
State.ViewModels = State.ViewModels or setmetatable({}, { __mode = "k" })
State.ViewModelData = State.ViewModelData or setmetatable({}, { __mode = "k" })
State.Refreshing = State.Refreshing or setmetatable({}, { __mode = "k" })
State.LastUsedWeapon = State.LastUsedWeapon or nil

local CONFIG_FOLDER = "Sleepless/Skinchanger"
local CONFIG_FILE = CONFIG_FOLDER .. "/SleeplessSkinchanger.json"

local templateCache = {}
local AssetsFolder = PlayerScripts:FindFirstChild("Assets")

local function findTemplate(name)
    if type(name) ~= "string" or name == "" then return nil end
    local cached = templateCache[name]
    if cached ~= nil then
        return cached or nil
    end
    local vmAssets = AssetsFolder and AssetsFolder:FindFirstChild("ViewModels")
    if not vmAssets then return nil end
    local tmpl
    pcall(function()
        local Utility = require(ReplicatedStorage.Modules.Utility)
        tmpl = Utility:LookThrough(vmAssets, name)
    end)
    templateCache[name] = tmpl or false
    return tmpl
end

local function isValidSkinName(name)
    if isNone(name) or isRandom(name) then return true end
    if type(name) ~= "string" or name == "" then return false end
    if ItemLibrary.ViewModels and ItemLibrary.ViewModels[name] then return true end
    return findTemplate(name) ~= nil
end

local function resolvesskinObj(skinObj)
    if type(skinObj) ~= "table" then return false end
    return isValidSkinName(skinObj.Name)
end

local function SaveConfig()
    if not writefile then return end
    pcall(function()
        if not isfolder or not isfolder(CONFIG_FOLDER) then
            if makefolder then makefolder(CONFIG_FOLDER) end
        end
        local data = {
            Equipped = {},
            FakeOwned = State.FakeOwned,
            FakeWeapons = State.FakeWeapons,
            enableueskinchanger = genv.enableueskinchanger,
        }
        for weapon, cosmetics in pairs(State.Equipped) do
            data.Equipped[weapon] = {}
            for cType, cData in pairs(cosmetics) do
                if cData and cData.Name then
                    data.Equipped[weapon][cType] = {
                        Name = cData.Name,
                        Seed = cData.Seed,
                        Inverted = cData.Inverted,
                    }
                end
            end
        end
        writefile(CONFIG_FILE, HttpService:JSONEncode(data))
    end)
end

local function cloneCosmetic(name, cosmeticType, opts)
    if isNone(name) then
        return { Name = "NONE_COSMETIC", Type = cosmeticType }
    end
    if isRandom(name) then
        return {
            Name = "RANDOM_COSMETIC",
            Type = cosmeticType,
            Seed = (opts and opts.Seed) or math.random(1, 1000000),
            Inverted = (opts and opts.Inverted) or false,
        }
    end
    local base = CosmeticLibrary.Cosmetics[name]
    if not base then
        if cosmeticType == "Skin" and isValidSkinName(name) then
            base = { Name = name, Type = "Skin" }
        else
            return nil
        end
    end
    if cosmeticType == "Skin" and not isValidSkinName(name) then return nil end
    local clone = table.clone(base)
    clone.Name = name
    clone.Type = clone.Type or cosmeticType
    clone.Seed = (opts and opts.Seed) or math.random(1, 1000000)
    if opts and opts.Inverted ~= nil then
        clone.Inverted = opts.Inverted
    else
        clone.Inverted = clone.Inverted or false
    end
    local enumVal = toEnum(name)
    if enumVal ~= nil then
        clone.Enum = enumVal
        clone.ObjectID = enumVal
    end
    return clone
end

local function LoadConfig()
    if not readfile or not isfile or not isfile(CONFIG_FILE) then return end
    pcall(function()
        local data = HttpService:JSONDecode(readfile(CONFIG_FILE))
        if data.enableueskinchanger ~= nil then
            genv.enableueskinchanger = data.enableueskinchanger
        end
        if data.Equipped then
            for weapon, cosmetics in pairs(data.Equipped) do
                State.Equipped[weapon] = {}
                for cType, cData in pairs(cosmetics) do
                    if cData and cData.Name then
                        local cloned = cloneCosmetic(cData.Name, cType, {
                            Seed = cData.Seed,
                            Inverted = cData.Inverted,
                        })
                        if cloned then
                            State.Equipped[weapon][cType] = cloned
                        end
                    end
                end
            end
        end
        if data.FakeOwned then State.FakeOwned = data.FakeOwned end
        if data.FakeWeapons then State.FakeWeapons = data.FakeWeapons end
        State.Resolved = {}
    end)
end

local function GetWeaponList()
    local list = {}
    local seen = {}
    for name, data in pairs(ItemLibrary.Items) do
        if not string.find(string.upper(name), "MISSING", 1, true) then
            local class = data and data.Class
            if class == "Primary" or class == "Secondary" or class == "Melee" or class == "Utility" then
                seen[name] = true
                table.insert(list, name)
            end
        end
    end
    for name in pairs(ItemLibrary.ViewModels or {}) do
        if not seen[name] and not string.find(string.upper(name), "MISSING", 1, true) then
            seen[name] = true
            table.insert(list, name)
        end
    end
    table.sort(list)
    return list
end

local function GetCosmeticList(category, weaponName, searchText)
    local own, other = {}, {}
    local filter = string.lower(searchText or "")
    for name, info in pairs(CosmeticLibrary.Cosmetics) do
        if info.Type == category then
            local valid = true
            if category == "Skin" and not isValidSkinName(name) then
                valid = false
            end
            if valid and (filter == "" or string.find(string.lower(name), filter, 1, true)) then
                if category == "Skin" and info.ItemName == weaponName then
                    table.insert(own, name)
                else
                    table.insert(other, name)
                end
            end
        end
    end
    table.sort(own)
    table.sort(other)
    local out = { "Random", "None" }
    for _, n in ipairs(own) do table.insert(out, n) end
    for _, n in ipairs(other) do table.insert(out, n) end
    return out
end

local function getSkinPool(weaponName)
    local own, other = {}, {}
    for name, info in pairs(CosmeticLibrary.Cosmetics) do
        if info.Type == "Skin" and isValidSkinName(name) then
            if info.ItemName == weaponName then
                table.insert(own, name)
            else
                table.insert(other, name)
            end
        end
    end
    return #own > 0 and own or other
end

local function resolveCosmetic(weaponName, kind)
    local cfg = State.Equipped[weaponName]
    if not cfg then return nil end
    local entry = cfg[kind]
    if not entry then return nil end
    if isNone(entry.Name) then return nil end
    if isRandom(entry.Name) then
        local resolvedMap = State.Resolved[weaponName]
        if not resolvedMap then
            resolvedMap = {}
            State.Resolved[weaponName] = resolvedMap
        end
        local cached = resolvedMap[kind]
        if cached and cached.source == entry then
            return cached.value
        end
        local pool
        if kind == "Skin" then
            pool = getSkinPool(weaponName)
        else
            local list = GetCosmeticList(kind, weaponName, "")
            pool = {}
            for _, v in ipairs(list) do
                if not isNone(v) and not isRandom(v) then
                    table.insert(pool, v)
                end
            end
        end
        if #pool == 0 then return nil end
        local pick = pool[math.random(1, #pool)]
        local cloned = cloneCosmetic(pick, kind, {
            Seed = math.random(1, 1000000),
            Inverted = entry.Inverted,
        })
        resolvedMap[kind] = { source = entry, value = cloned }
        return cloned
    end
    if kind == "Skin" and not isValidSkinName(entry.Name) then return nil end
    return entry
end

local function mergeEquipped(weaponTable, weaponName)
    local cfg = State.Equipped[weaponName]
    if not cfg or type(weaponTable) ~= "table" then return weaponTable end
    local nw = nil
    for kind, entry in pairs(cfg) do
        if type(entry) == "table" then
            local resolved = resolveCosmetic(weaponName, kind)
            if weaponTable[kind] ~= resolved then
                nw = nw or table.clone(weaponTable)
                nw[kind] = resolved
            end
        end
    end
    return nw or weaponTable
end

local function viewPayload(weaponName, payload)
    local cfg = State.Equipped[weaponName]
    if not cfg or type(payload) ~= "table" then return payload end
    local data, dataKey, useEnum = getDataTable(payload)
    if type(data) ~= "table" then return payload end

    local skin = cfg.Skin and resolveCosmetic(weaponName, "Skin")
    local skinValid = skin == nil or resolvesskinObj(skin)

    local newData = nil
    for _, kind in ipairs({ "Skin", "Wrap", "Charm" }) do
        if cfg[kind] and (kind ~= "Skin" or skinValid) then
            local resolved = resolveCosmetic(weaponName, kind)
            local enumKey = useEnum and toEnum(kind) or kind
            local cur = enumKey and data[enumKey]
            if enumKey and not sameCosmetic(cur, resolved) then
                newData = newData or table.clone(data)
                newData[enumKey] = resolved
                if kind == "Skin" then
                    local nameKey = useEnum and toEnum("Name") or "Name"
                    local name = (resolved and resolved.Name) or weaponName
                    if nameKey and newData[nameKey] ~= name then
                        newData[nameKey] = name
                    end
                end
            end
        end
    end

    if not newData then return payload end
    local out = table.clone(payload)
    out[dataKey] = newData
    return out
end

local function GetLocalFighter()
    if not FighterController then return nil, nil end
    local fighter = FighterController.LocalFighter
    if not fighter then
        local ok, f = pcall(function() return FighterController:GetFighter(LocalPlayer) end)
        if ok then fighter = f end
    end
    return FighterController, fighter
end

local function replicate(key)
    if not PlayerDataController then return end
    local currentData = PlayerDataController.CurrentData
    if currentData and type(currentData.Replicate) == "function" then
        pcall(function() currentData:Replicate(key) end)
    end
end

local function rebuildstowed(item)
    if type(item) ~= "table" or item._shield_attached == nil then return end
    if type(item._Setup) ~= "function" then return end
    local uneq = item.UnequippedViewModel
    if uneq and type(uneq.Destroy) == "function" then
        pcall(uneq.Destroy, uneq)
    end
    item.UnequippedViewModel = nil
    item._shield_attached = false
    if not pcall(item._Setup, item) then
        item.UnequippedViewModel = uneq
        return
    end
    if type(item._AttachUneqippedViewModel) == "function" then
        pcall(item._AttachUneqippedViewModel, item)
    end
end

local function syncFirstPersonBody()
    local char = LocalPlayer.Character
    local cam = workspace.CurrentCamera
    if not char or not cam then return end
    local root = char:FindFirstChild("HumanoidRootPart")
    local hum = char:FindFirstChildOfClass("Humanoid")
    if not root or not hum then return end
    local firstPerson = cam.CameraSubject == hum and cam.CameraType == Enum.CameraType.Custom
        and (cam.CFrame.Position - root.Position).Magnitude < 3
    for _, obj in ipairs(char:GetDescendants()) do
        if obj:IsA("BasePart") and obj.Name ~= "CustomMesh" and not obj:FindFirstAncestor("CustomMesh") then
            obj.LocalTransparencyModifier = firstPerson and 1 or 0
        elseif (obj:IsA("Decal") or obj:IsA("Texture")) and not obj:FindFirstAncestor("CustomMesh") then
            obj.Transparency = firstPerson and 1 or 0
        end
    end
end

local function hardApplySkin(viewModel, skinName)
    if not viewModel or viewModel._destroyed or not viewModel.Model then return false end
    if type(skinName) ~= "string" or skinName == "" then return false end
    local template = findTemplate(skinName)
    if not template then return false end
    local ok = pcall(function()
        local model = viewModel.Model
        if type(viewModel._arm_submodels) == "table" then
            for child in pairs(viewModel._arm_submodels) do
                pcall(function()
                    if child and child.Parent then child:Destroy() end
                end)
            end
        end
        viewModel._arm_submodels = {}
        local prim = model.PrimaryPart
        if prim then
            for _, ch in ipairs(prim:GetChildren()) do
                if ch:IsA("Motor6D") and ch.Name:find("ItemVisual", 1, true) then
                    ch:Destroy()
                end
            end
        end
        local old = model:FindFirstChild("ItemVisual") or viewModel.ItemModel
        local newIv = template:Clone()
        newIv.Name = "ItemVisual"
        for _, d in ipairs(newIv:GetDescendants()) do
            if d:IsA("BasePart") then
                d.Anchored = true
                d.CanCollide = false
                d.Massless = true
            end
        end
        if old and old ~= newIv then old:Destroy() end
        newIv.Parent = model
        viewModel.ItemModel = newIv
        viewModel.Name = skinName
        viewModel._scAppliedName = skinName
        local info = ItemLibrary.ViewModels[skinName]
        if info then viewModel.Info = info end
        if type(viewModel._Setup) == "function" then
            viewModel:_Setup()
        end
        for _, d in ipairs(newIv:GetDescendants()) do
            if d:IsA("BasePart") then
                d.Anchored = false
                d.CanCollide = false
                d.CanTouch = false
                d.CanQuery = false
                d.Massless = true
                d.LocalTransparencyModifier = 0
            end
        end
        if newIv.Parent == nil then newIv.Parent = model end
        if viewModel.ItemModel and not viewModel.ItemModel.Parent then
            viewModel.ItemModel.Parent = model
        end
        if type(viewModel._UpdateSubModelVisibility) == "function" then
            pcall(function() viewModel:_UpdateSubModelVisibility() end)
        end
        if type(viewModel._UpdateLocalTransparencyModifiers) == "function" then
            pcall(function() viewModel:_UpdateLocalTransparencyModifiers() end)
        end
        if type(viewModel._UpdateWrap) == "function" then
            pcall(function() viewModel:_UpdateWrap() end)
        end
        if type(viewModel._UpdateCharm) == "function" then
            pcall(function() viewModel:_UpdateCharm() end)
        end
    end)
    return ok
end

local function rebuildViewModel(item, viewModel, payload)
    local method = item._CreateViewModel or item.CreateViewModel
    if type(method) ~= "function" or type(viewModel.Destroy) ~= "function" then return nil end
    State.Refreshing[item] = true
    local ok, newVM = pcall(method, item, payload)
    if not ok or not newVM then
        ok, newVM = pcall(method, payload, item)
    end
    State.Refreshing[item] = nil
    if not ok or not newVM then
        item.ViewModel = viewModel
        return nil
    end
    State.ViewModels[viewModel] = nil
    State.ViewModels[newVM] = true
    pcall(viewModel.Destroy, viewModel)
    item.ViewModel = newVM

    local fighter = item.ClientFighter
    if fighter and type(fighter.GetArmsData) == "function" and type(newVM.SetArmsData) == "function" then
        pcall(function() newVM:SetArmsData(fighter:GetArmsData()) end)
    end
    if fighter and fighter.EquippedItem == item and type(newVM.Equip) == "function" then
        pcall(function() newVM:Equip(true) end)
    end
    rebuildstowed(item)
    return newVM
end

local function refreshViewModel(viewModel, kind)
    if not viewModel or viewModel._destroyed then return end
    local item = viewModel.ClientItem
    if not item then return end
    local fighter = item.ClientFighter
    if not fighter or fighter.Player ~= LocalPlayer then return end
    if State.Refreshing[item] then return end

    local orig = State.ViewModelData[item]
    if not orig then return end

    local cfg = State.Equipped[item.Name]
    local skin = cfg and cfg.Skin and resolveCosmetic(item.Name, "Skin") or nil
    local wantName = (skin and skin.Name) or item.Name

    local currentName = viewModel._scAppliedName or viewModel.Name
    if currentName ~= wantName then
        if not hardApplySkin(viewModel, wantName) then
            local newPayload = viewPayload(item.Name, orig)
            local newVM = rebuildViewModel(item, viewModel, newPayload)
            if newVM and skin then
                newVM.Name = wantName
                newVM._scAppliedName = wantName
            end
        end
        return
    end

    local newPayload = viewPayload(item.Name, orig)
    local newData = getDataTable(newPayload)
    if type(newData) ~= "table" then return end
    local newWrap = getField(newData, "Wrap")
    local newCharm = getField(newData, "Charm")

    local curData = viewModel.Data
    local curWrap = curData and getField(curData, "Wrap")
    local curCharm = curData and getField(curData, "Charm")

    local needUpdate = false
    if not sameCosmetic(curWrap, newWrap) then needUpdate = true end
    if not sameCosmetic(curCharm, newCharm) then needUpdate = true end
    if needUpdate and curData then
        local cloned = table.clone(curData)
        if not sameCosmetic(curWrap, newWrap) then
            cloned[toEnum("Wrap") or "Wrap"] = newWrap
        end
        if not sameCosmetic(curCharm, newCharm) then
            cloned[toEnum("Charm") or "Charm"] = newCharm
        end
        viewModel.Data = cloned
        if type(viewModel._UpdateWrap) == "function" then pcall(function() viewModel:_UpdateWrap() end) end
        if type(viewModel._UpdateCharm) == "function" then pcall(function() viewModel:_UpdateCharm() end) end
    end
end

local function captureViewModels()
    local fc, fighter = GetLocalFighter()
    if not fighter or type(fighter.Items) ~= "table" then return end
    local DataKey = toEnum("Data")
    if not DataKey then return end
    for _, item in pairs(fighter.Items) do
        local vm = item.ViewModel
        if vm and not vm._destroyed then
            State.ViewModels[vm] = true
            if not State.ViewModelData[item] and type(vm.Data) == "table" then
                local d = {}
                for k, v in pairs(vm.Data) do
                    d[toEnum(k) or k] = v
                end
                State.ViewModelData[item] = { [DataKey] = d }
            end
        end
    end
end

local function refreshViewModels(weaponFilter, kind)
    captureViewModels()
    local vms = {}
    for vm in pairs(State.ViewModels) do
        local item = vm.ClientItem
        if not vm._destroyed and item and (not weaponFilter or item.Name == weaponFilter) then
            table.insert(vms, vm)
        end
    end
    if #vms == 0 then return end
    for _, vm in ipairs(vms) do
        pcall(refreshViewModel, vm, kind)
    end
end

local function SetWeaponCosmetic(weaponName, kind, pick)
    if not State.Equipped[weaponName] then
        State.Equipped[weaponName] = {}
    end
    State.Resolved[weaponName] = nil
    local cloned = cloneCosmetic(pick, kind)
    if cloned then
        State.Equipped[weaponName][kind] = cloned
        if cloned.Name and not isNone(cloned.Name) and not isRandom(cloned.Name) then
            State.FakeOwned[cloned.Name] = true
        end
    end
    SaveConfig()
    refreshViewModels(weaponName, kind)
    replicate("WeaponInventory")
end

local function ApplyAllWeapons(kind, pick)
    for _, weaponName in ipairs(GetWeaponList()) do
        if not State.Equipped[weaponName] then
            State.Equipped[weaponName] = {}
        end
        State.Resolved[weaponName] = nil
        local cloned = cloneCosmetic(pick, kind)
        if cloned then
            State.Equipped[weaponName][kind] = cloned
        end
    end
    if pick and not isNone(pick) and not isRandom(pick) then
        State.FakeOwned[pick] = true
    end
    SaveConfig()
    refreshViewModels(nil, kind)
    replicate("WeaponInventory")
end

pcall(function()
    if not PlayerDataController then return end
    local oldGet = PlayerDataController.Get
    PlayerDataController.Get = function(self, key, ...)
        local val = oldGet(self, key, ...)
        if key == "CosmeticInventory" then
            local anyFake = next(State.FakeOwned) ~= nil
            if anyFake then
                local out = type(val) == "table" and table.clone(val) or {}
                for k, v in pairs(State.FakeOwned) do
                    if v then out[k] = true end
                end
                return out
            end
        end
        if (key == "WeaponInventory" or key == "FreeWeaponUnlockCheck") and type(val) == "table" then
            local changed = false
            local out = val
            for i, w in ipairs(val) do
                if type(w) == "table" and type(w.Name) == "string" then
                    local merged = mergeEquipped(w, w.Name)
                    if merged ~= w then
                        if not changed then out = table.clone(val) changed = true end
                        out[i] = merged
                    end
                end
            end
            for wName, isFake in pairs(State.FakeWeapons) do
                if isFake then
                    local found = false
                    for _, w in ipairs(out) do
                        if type(w) == "table" and w.Name == wName then found = true break end
                    end
                    if not found then
                        if not changed then out = table.clone(val) changed = true end
                        table.insert(out, mergeEquipped({ Name = wName, Level = 1, XP = 0, IsFavorited = false }, wName))
                    end
                end
            end
            if changed then return out end
        end
        return val
    end
    if type(PlayerDataController.GetWeaponData) == "function" then
        local oldGWD = PlayerDataController.GetWeaponData
        PlayerDataController.GetWeaponData = function(self, weaponName, ...)
            local res = oldGWD(self, weaponName, ...)
            if not res and State.FakeWeapons[weaponName] then
                res = { Name = weaponName, Level = 1, XP = 0, IsFavorited = false }
            end
            if res then return mergeEquipped(res, weaponName) end
            return res
        end
    end
end)

pcall(function()
    if not PlayerDataController then return end
    local function patchCurrentData(dataInstance)
        if not dataInstance or type(dataInstance.Get) ~= "function" then return end
        local oldGet = dataInstance.Get
        dataInstance.Get = function(self, key, ...)
            local val = oldGet(self, key, ...)
            if key == "CosmeticInventory" and next(State.FakeOwned) then
                local out = table.clone(val or {})
                for k, v in pairs(State.FakeOwned) do
                    if v then out[k] = true end
                end
                return out
            end
            return val
        end
    end
    local cd = PlayerDataController.CurrentData
    if cd then patchCurrentData(cd) end
    if type(PlayerDataController.CurrentDataChanged) == "RBXScriptSignal" then
        PlayerDataController.CurrentDataChanged:Connect(function(newData)
            patchCurrentData(newData)
        end)
    end
end)

pcall(function()
    if not CosmeticLibrary.OwnsCosmetic then return end
    if CosmeticLibrary._standaloneScOwns then return end
    CosmeticLibrary._standaloneScOwns = true
    local oldOwns = CosmeticLibrary.OwnsCosmetic
    CosmeticLibrary.OwnsCosmetic = function(self, inventory, name, weapon)
        if State.FakeOwned[name] then return true end
        return oldOwns(self, inventory, name, weapon)
    end
end)

local function patchClientItem(item, weaponName)
    if not item or item._scPatched then return end
    item._scPatched = true
    item._scWeaponName = weaponName
    if type(item.Get) ~= "function" then return end
    local oldGet = item.Get
    item.Get = function(self, key, ...)
        local keyName = fromEnum(key) or key
        if keyName == "Finisher" then
            local cfg = State.Equipped[self._scWeaponName or weaponName]
            if cfg and cfg.Finisher and not isNone(cfg.Finisher.Name) then
                return { Name = cfg.Finisher.Name }
            end
        end
        return oldGet(self, key, ...)
    end
end

pcall(function()
    if not FighterController or type(FighterController.EquipItem) ~= "function" then return end
    if FighterController._standaloneScEquip then return end
    FighterController._standaloneScEquip = true
    local oldEquip = FighterController.EquipItem
    FighterController.EquipItem = function(self, slot, ...)
        local res = oldEquip(self, slot, ...)
        task.defer(function()
            local lf = self.LocalFighter
            if not lf then return end
            local item = nil
            if type(slot) == "table" then
                item = slot
            elseif lf.Items then
                item = lf.Items[slot]
            end
            if item and item.Name and item.ViewModel then
                patchClientItem(item, item.Name)
                if State.Equipped[item.Name] then
                    pcall(refreshViewModel, item.ViewModel, "Skin")
                end
            end
        end)
        return res
    end
end)

pcall(function()
    local ClientViewModel = require(PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel)
    if type(ClientViewModel.new) == "function" and not ClientViewModel._standaloneScNew then
        ClientViewModel._standaloneScNew = true
        local oldNew = ClientViewModel.new
        ClientViewModel.new = function(a, b)
            local replicated, item = a, b
            if a and type(a) == "table" and a.ClientFighter then
                replicated, item = b, a
            end
            local owner = item and item.ClientFighter and item.ClientFighter.Player
            if owner == LocalPlayer and type(replicated) == "table" then
                local orig = State.ViewModelData[item]
                if not orig then
                    local copy = table.clone(replicated)
                    local data, dataKey = getDataTable(replicated)
                    if type(data) == "table" then
                        copy[dataKey] = table.clone(data)
                    end
                    State.ViewModelData[item] = copy
                end
                replicated = viewPayload(item.Name, replicated)
            end
            local ok, vm = pcall(oldNew, replicated, item)
            if not ok or not vm then
                local orig = State.ViewModelData[item]
                if orig and orig ~= replicated then
                    ok, vm = pcall(oldNew, orig, item)
                end
            end
            if ok and vm and owner == LocalPlayer then
                State.ViewModels[vm] = true
                local cfg = State.Equipped[item.Name]
                if cfg and cfg.Skin then
                    local res = resolveCosmetic(item.Name, "Skin")
                    if res and res.Name and resolvesskinObj(res) then
                        pcall(function()
                            vm.Name = res.Name
                            vm._scAppliedName = res.Name
                        end)
                    end
                end
                task.spawn(function()
                    if vm._destroyed then return end
                    if type(vm._UpdateWrap) == "function" then
                        pcall(function() vm:_UpdateWrap() end)
                    end
                    if type(vm._UpdateCharm) == "function" then
                        pcall(function() vm:_UpdateCharm() end)
                    end
                end)
            end
            if ok then return vm end
            return nil
        end
    end
    if type(ClientViewModel.GetWrap) == "function" and not ClientViewModel._standaloneScWrap then
        ClientViewModel._standaloneScWrap = true
        local oldWrap = ClientViewModel.GetWrap
        ClientViewModel.GetWrap = function(self, ...)
            local item = self and self.ClientItem
            local name = item and item.Name
            local owner = item and item.ClientFighter and item.ClientFighter.Player
            if owner == LocalPlayer and name and State.Equipped[name] and State.Equipped[name].Wrap then
                local resolved = resolveCosmetic(name, "Wrap")
                if resolved then return resolved end
            end
            return oldWrap(self, ...)
        end
    end
end)

pcall(function()
    local StaticViewModel = require(PlayerScripts.Modules.StaticModel.StaticViewModel)
    if StaticViewModel and type(StaticViewModel.GetWrap) == "function" and not StaticViewModel._standaloneScWrap then
        StaticViewModel._standaloneScWrap = true
        local oldWrap = StaticViewModel.GetWrap
        StaticViewModel.GetWrap = function(self, ...)
            local item = self and self.ClientItem
            local name = item and item.Name
            local owner = item and item.ClientFighter and item.ClientFighter.Player
            if owner == LocalPlayer and name and State.Equipped[name] and State.Equipped[name].Wrap then
                local resolved = resolveCosmetic(name, "Wrap")
                if resolved then return resolved end
            end
            return oldWrap(self, ...)
        end
    end
end)

-- UI
local CosmeticViewportFrame
do
    local ok, mod = pcall(require, PlayerScripts.Modules.CosmeticViewportFrame)
    if ok then CosmeticViewportFrame = mod end
end

local oldUi = CoreGui:FindFirstChild("CustomSkinchangerUI")
if oldUi then oldUi:Destroy() end

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "CustomSkinchangerUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.IgnoreGuiInset = true
ScreenGui.DisplayOrder = 999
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
Title.Size = UDim2.new(1, -40, 0, 30)
Title.BackgroundTransparency = 1
Title.Text = "Sleepless Skinchanger"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 15
Title.TextXAlignment = Enum.TextXAlignment.Left
Title.Position = UDim2.new(0, 10, 0, 0)
Title.Parent = MainFrame

local CloseBtn = Instance.new("TextButton")
CloseBtn.Size = UDim2.new(0, 30, 0, 30)
CloseBtn.Position = UDim2.new(1, -30, 0, 0)
CloseBtn.BackgroundTransparency = 1
CloseBtn.Text = "X"
CloseBtn.TextColor3 = Color3.fromRGB(220, 220, 220)
CloseBtn.Font = Enum.Font.GothamBold
CloseBtn.TextSize = 14
CloseBtn.Parent = MainFrame
CloseBtn.MouseButton1Click:Connect(function()
    genv.enableueskinchanger = false
    ScreenGui.Enabled = false
end)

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
    for name in pairs(ItemLibrary.Items) do
        if not string.find(string.upper(name), "MISSING", 1, true) then
            State.FakeWeapons[name] = true
        end
    end
    for name in pairs(CosmeticLibrary.Cosmetics) do
        if not isNone(name) and not isRandom(name) then
            State.FakeOwned[name] = true
        end
    end
    SaveConfig()
    replicate("WeaponInventory")
    replicate("CosmeticInventory")
    if getgenv().RefreshGrid then getgenv().RefreshGrid() end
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
    State.FakeOwned = {}
    State.FakeWeapons = {}
    SaveConfig()
    replicate("WeaponInventory")
    replicate("CosmeticInventory")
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
WeaponFilter.ClearTextOnFocus = false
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
WeaponScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
WeaponScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
WeaponScroll.Parent = MainFrame

local WeaponLayout = Instance.new("UIGridLayout")
WeaponLayout.Parent = WeaponScroll
WeaponLayout.CellSize = UDim2.new(0, 100, 0, 100)
WeaponLayout.CellPadding = UDim2.new(0, 6, 0, 6)
WeaponLayout.SortOrder = Enum.SortOrder.LayoutOrder

local CategoryRow = Instance.new("Frame")
CategoryRow.Size = UDim2.new(1, -20, 0, 30)
CategoryRow.Position = UDim2.new(0, 10, 0, 345)
CategoryRow.BackgroundTransparency = 1
CategoryRow.Parent = MainFrame

local TypeBtn = Instance.new("TextButton")
TypeBtn.Size = UDim2.new(0.5, -4, 1, 0)
TypeBtn.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
TypeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
TypeBtn.Font = Enum.Font.GothamBold
TypeBtn.TextSize = 13
TypeBtn.Text = "Skins"
TypeBtn.TextXAlignment = Enum.TextXAlignment.Left
TypeBtn.Parent = CategoryRow
Instance.new("UICorner", TypeBtn).CornerRadius = UDim.new(0, 4)
Instance.new("UIPadding", TypeBtn).PaddingLeft = UDim.new(0, 8)

local RandomizeBtn = Instance.new("TextButton")
RandomizeBtn.Size = UDim2.new(0.25, -4, 1, 0)
RandomizeBtn.Position = UDim2.new(0.5, 4, 0, 0)
RandomizeBtn.BackgroundColor3 = Color3.fromRGB(30, 45, 30)
RandomizeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
RandomizeBtn.Font = Enum.Font.GothamBold
RandomizeBtn.TextSize = 12
RandomizeBtn.Text = "Random"
RandomizeBtn.Parent = CategoryRow
Instance.new("UICorner", RandomizeBtn).CornerRadius = UDim.new(0, 4)

local ClearBtn = Instance.new("TextButton")
ClearBtn.Size = UDim2.new(0.25, -4, 1, 0)
ClearBtn.Position = UDim2.new(0.75, 8, 0, 0)
ClearBtn.BackgroundColor3 = Color3.fromRGB(45, 30, 30)
ClearBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ClearBtn.Font = Enum.Font.GothamBold
ClearBtn.TextSize = 12
ClearBtn.Text = "Clear"
ClearBtn.Parent = CategoryRow
Instance.new("UICorner", ClearBtn).CornerRadius = UDim.new(0, 4)

local CosmeticFilter = Instance.new("TextBox")
CosmeticFilter.Size = UDim2.new(1, -20, 0, 30)
CosmeticFilter.Position = UDim2.new(0, 10, 0, 380)
CosmeticFilter.BackgroundColor3 = Color3.fromRGB(22, 22, 25)
CosmeticFilter.TextColor3 = Color3.fromRGB(255, 255, 255)
CosmeticFilter.PlaceholderText = "cosmetic filter..."
CosmeticFilter.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
CosmeticFilter.Text = ""
CosmeticFilter.ClearTextOnFocus = false
CosmeticFilter.Font = Enum.Font.Gotham
CosmeticFilter.TextSize = 14
CosmeticFilter.TextXAlignment = Enum.TextXAlignment.Left
CosmeticFilter.Parent = MainFrame
Instance.new("UICorner", CosmeticFilter).CornerRadius = UDim.new(0, 4)
Instance.new("UIPadding", CosmeticFilter).PaddingLeft = UDim.new(0, 8)

local CosmeticScroll = Instance.new("ScrollingFrame")
CosmeticScroll.Size = UDim2.new(1, -20, 0, 245)
CosmeticScroll.Position = UDim2.new(0, 10, 0, 415)
CosmeticScroll.BackgroundTransparency = 1
CosmeticScroll.BorderSizePixel = 0
CosmeticScroll.ScrollBarThickness = 2
CosmeticScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
CosmeticScroll.Parent = MainFrame

local CosmeticLayout = Instance.new("UIGridLayout")
CosmeticLayout.Parent = CosmeticScroll
CosmeticLayout.CellSize = UDim2.new(0, 100, 0, 100)
CosmeticLayout.CellPadding = UDim2.new(0, 6, 0, 6)
CosmeticLayout.SortOrder = Enum.SortOrder.LayoutOrder

local Footer = Instance.new("TextLabel")
Footer.Size = UDim2.new(1, -20, 0, 16)
Footer.Position = UDim2.new(0, 10, 1, -52)
Footer.BackgroundTransparency = 1
Footer.Text = "skins from other weapons are listed after yours"
Footer.TextColor3 = Color3.fromRGB(130, 130, 140)
Footer.Font = Enum.Font.Gotham
Footer.TextSize = 11
Footer.TextXAlignment = Enum.TextXAlignment.Left
Footer.Parent = MainFrame

local ResetBtn = Instance.new("TextButton")
ResetBtn.Size = UDim2.new(1, -20, 0, 28)
ResetBtn.Position = UDim2.new(0, 10, 1, -32)
ResetBtn.BackgroundColor3 = Color3.fromRGB(30, 30, 35)
ResetBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
ResetBtn.Font = Enum.Font.Gotham
ResetBtn.TextSize = 13
ResetBtn.Text = "reset to defaults"
ResetBtn.Parent = MainFrame
Instance.new("UICorner", ResetBtn).CornerRadius = UDim.new(0, 4)

local CATEGORIES = { "Skin", "Wrap", "Charm", "Finisher" }
local currentWeapon = State.LastUsedWeapon or GetWeaponList()[1] or "Assault Rifle"
local currentCategory = "Skin"

local weaponList = GetWeaponList()
local weaponButtons = {}
local cosmeticButtons = {}

local function previewFor(name, category, isWeapon)
    if category == "Skin" or isWeapon then
        local skinInfo = ItemLibrary.ViewModels and ItemLibrary.ViewModels[name]
        if skinInfo and (skinInfo.Image or skinInfo.ImageHighResolution) then
            return skinInfo.Image or skinInfo.ImageHighResolution
        end
    end
    local info = CosmeticLibrary.Cosmetics[name]
    if info then return info.Image or info.Icon end
    return nil
end

local function MakeCard(parent, name, isWeapon, category)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 100, 0, 100)
    btn.BackgroundColor3 = Color3.fromRGB(25, 25, 28)
    btn.BorderSizePixel = 0
    btn.Text = ""
    btn.Name = name
    btn.AutoButtonColor = false
    btn.Parent = parent
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

    local previewHolder = Instance.new("Frame")
    previewHolder.Size = UDim2.new(1, -10, 0.75, 0)
    previewHolder.Position = UDim2.new(0, 5, 0, 5)
    previewHolder.BackgroundTransparency = 1
    previewHolder.ClipsDescendants = true
    previewHolder.Parent = btn

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -10, 0.25, 0)
    lbl.Position = UDim2.new(0, 5, 0.75, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = name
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

    return {
        Button = btn,
        Stroke = highlight,
        Dot = equippedDot,
        Holder = previewHolder,
        ImageLoaded = false,
        Name = name,
        Category = category,
        IsWeapon = isWeapon,
    }
end

local function loadPreview(entry)
    if entry.ImageLoaded then return end
    entry.ImageLoaded = true
    local name = entry.Name

    if name == "None" or name == "Random" then
        local lbl = Instance.new("TextLabel")
        lbl.Size = UDim2.fromScale(1, 1)
        lbl.BackgroundTransparency = 1
        lbl.Text = name == "None" and "NONE" or "?"
        lbl.TextColor3 = Color3.fromRGB(150, 150, 160)
        lbl.Font = Enum.Font.GothamBlack
        lbl.TextSize = 22
        lbl.Parent = entry.Holder
        return
    end

    local imageId = previewFor(name, entry.Category, entry.IsWeapon)
    if imageId then
        local img = Instance.new("ImageLabel")
        img.Size = UDim2.fromScale(1.5, 1.5)
        img.AnchorPoint = Vector2.new(0.5, 0.5)
        img.Position = UDim2.fromScale(0.5, 0.5)
        img.BackgroundTransparency = 1
        img.ScaleType = Enum.ScaleType.Crop
        img.Image = imageId
        img.Parent = entry.Holder
        return
    end

    if CosmeticViewportFrame then
        task.spawn(function()
            local ok, result = pcall(CosmeticViewportFrame.new, name)
            if ok and result then
                local gui = result
                if typeof(result) == "table" and result.Frame then gui = result.Frame end
                if typeof(gui) == "Instance" then
                    local clone = gui:Clone()
                    clone.Parent = entry.Holder
                    clone.AnchorPoint = Vector2.new(0.5, 0.5)
                    clone.Position = UDim2.fromScale(0.5, 0.5)
                    clone.Size = UDim2.fromScale(1, 1)
                    clone.BackgroundTransparency = 1
                    return
                end
            end
            local img = Instance.new("ImageLabel")
            img.Size = UDim2.fromScale(1, 1)
            img.AnchorPoint = Vector2.new(0.5, 0.5)
            img.Position = UDim2.fromScale(0.5, 0.5)
            img.BackgroundTransparency = 1
            img.ScaleType = Enum.ScaleType.Fit
            img.Image = "rbxassetid://6031090990"
            img.Parent = entry.Holder
        end)
    end
end

for _, weaponName in ipairs(weaponList) do
    local card = MakeCard(WeaponScroll, weaponName, true, "Skin")
    card.Button.MouseButton1Click:Connect(function()
        currentWeapon = weaponName
        State.LastUsedWeapon = weaponName
        if getgenv().RefreshGrid then getgenv().RefreshGrid() end
    end)
    weaponButtons[weaponName] = card
end

local function rebuildCosmeticCards()
    for name, entry in pairs(cosmeticButtons) do
        entry.Button:Destroy()
        cosmeticButtons[name] = nil
    end
    for name, info in pairs(CosmeticLibrary.Cosmetics) do
        if info.Type ~= "Skin" or isValidSkinName(name) then
            local card = MakeCard(CosmeticScroll, name, false, info.Type or "Skin")
            card.Button.MouseButton1Click:Connect(function()
                SetWeaponCosmetic(currentWeapon, currentCategory, name)
                if getgenv().RefreshGrid then getgenv().RefreshGrid() end
            end)
            cosmeticButtons[name] = card
        end
    end
end

rebuildCosmeticCards()

TypeBtn.MouseButton1Click:Connect(function()
    local index = table.find(CATEGORIES, currentCategory) or 1
    index = index % #CATEGORIES + 1
    currentCategory = CATEGORIES[index]
    TypeBtn.Text = currentCategory .. "s"
    if getgenv().RefreshGrid then getgenv().RefreshGrid() end
end)

RandomizeBtn.MouseButton1Click:Connect(function()
    for _, kind in ipairs(CATEGORIES) do
        SetWeaponCosmetic(currentWeapon, kind, "Random")
    end
    if getgenv().RefreshGrid then getgenv().RefreshGrid() end
end)

ClearBtn.MouseButton1Click:Connect(function()
    for _, kind in ipairs(CATEGORIES) do
        SetWeaponCosmetic(currentWeapon, kind, "None")
    end
    if getgenv().RefreshGrid then getgenv().RefreshGrid() end
end)

ApplyAllBtn.MouseButton1Click:Connect(function()
    local cfg = State.Equipped[currentWeapon]
    if not cfg then return end
    for _, kind in ipairs(CATEGORIES) do
        local entry = cfg[kind]
        if entry and entry.Name and not isNone(entry.Name) then
            ApplyAllWeapons(kind, entry.Name)
        end
    end
    if getgenv().RefreshGrid then getgenv().RefreshGrid() end
end)

ResetBtn.MouseButton1Click:Connect(function()
    local touched = {}
    for weapon, cfg in pairs(State.Equipped) do
        if cfg and (cfg.Skin or cfg.Wrap or cfg.Charm or cfg.Finisher) then
            touched[weapon] = true
        end
    end
    for weapon in pairs(State.Equipped) do
        State.Equipped[weapon] = nil
    end
    State.Resolved = {}
    SaveConfig()
    for weapon in pairs(touched) do
        refreshViewModels(weapon, "Skin")
    end
    replicate("WeaponInventory")
    if getgenv().RefreshGrid then getgenv().RefreshGrid() end
end)

getgenv().RefreshGrid = function()
    local cosmeticList = GetCosmeticList(currentCategory, currentWeapon, CosmeticFilter.Text)
    local lookup = {}
    for _, name in ipairs(cosmeticList) do
        lookup[name] = true
    end

    for wName, card in pairs(weaponButtons) do
        card.Stroke.Enabled = (wName == currentWeapon)
    end

    for name, entry in pairs(cosmeticButtons) do
        local infoType = entry.Category or "Skin"
        local valid = infoType == currentCategory and lookup[name] == true
        if valid and currentCategory == "Skin" and not isValidSkinName(name) then
            valid = false
        end
        entry.Button.Visible = valid
        entry.Button.LayoutOrder = table.find(cosmeticList, name) or 0
        if valid then
            loadPreview(entry)
            local equipped = State.Equipped[currentWeapon]
                and State.Equipped[currentWeapon][currentCategory]
                and State.Equipped[currentWeapon][currentCategory].Name == name
            entry.Stroke.Enabled = equipped
            entry.Dot.Visible = equipped
        end
    end

    local rows = math.ceil(#cosmeticList / 5)
    CosmeticScroll.CanvasSize = UDim2.new(0, 0, 0, math.max(rows * 106, 1))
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
Title.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = MainFrame.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)
Title.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if input == dragInput and dragging then
        local delta = input.Position - dragStart
        MainFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == Enum.KeyCode.RightShift then
        genv.enableueskinchanger = not genv.enableueskinchanger
        ScreenGui.Enabled = genv.enableueskinchanger and not genv.cosmetic_silent_load
        SaveConfig()
    end
end)

task.spawn(function()
    while task.wait(1) do
        local ok, wn = pcall(function()
            local _, fighter = GetLocalFighter()
            local item = fighter and fighter.EquippedItem
            return item and item.Name
        end)
        if ok and wn and wn ~= currentWeapon and weaponButtons[wn] then
            currentWeapon = wn
            State.LastUsedWeapon = wn
            if getgenv().RefreshGrid then getgenv().RefreshGrid() end
        end
    end
end)

LoadConfig()
getgenv().RefreshGrid()
refreshViewModels()
replicate("WeaponInventory")

genv.RefreshSkinchangerVisibility = function()
    if not ScreenGui then return end
    local toggleOn = (genv.enableueskinchanger == true)
    local silentBlocked = (genv.cosmetic_silent_load == true)
    ScreenGui.Enabled = toggleOn and not silentBlocked
end

if genv.cosmetic_silent_load then
    genv.enableueskinchanger = false
end

genv.RefreshSkinchangerVisibility()

task.spawn(function()
    while true do
        task.wait(0.1)
        pcall(syncFirstPersonBody)
    end
end)

genv.StandaloneSkinchanger = {
    SetVisible = function(visible)
        genv.enableueskinchanger = visible == true
        genv.RefreshSkinchangerVisibility()
    end,
    Refresh = function()
        getgenv().RefreshGrid()
    end,
    State = State,
}
