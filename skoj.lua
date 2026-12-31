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

local ClientViewModel = nil
pcall(function()
    ClientViewModel = require(PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel)
end)

local ClientItem = nil
pcall(function()
    ClientItem = require(PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem)
end)

local CosmeticViewportFrame = nil
pcall(function()
    local ok, mod = pcall(require, PlayerScripts.Modules.CosmeticViewportFrame)
    if ok then CosmeticViewportFrame = mod end
end)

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
State.OrigPayloads = State.OrigPayloads or setmetatable({}, { __mode = "k" })
State.PendingSkins = State.PendingSkins or setmetatable({}, { __mode = "k" })

local CONFIG_FOLDER = "Sleepless/Skinchanger"
local CONFIG_FILE = CONFIG_FOLDER .. "/SleeplessSkinchanger.json"

local templateCache = {}
local AssetsFolder = PlayerScripts:FindFirstChild("Assets")

local function findTemplate(name)
    if type(name) ~= "string" or name == "" then return nil end
    local cached = templateCache[name]
    if cached ~= nil then return cached or nil end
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
    for name, data in pairs(ItemLibrary.Items) do
        local class = data and data.Class
        if class == "Primary" or class == "Secondary" or class == "Melee" or class == "Utility" then
            if not string.find(string.upper(name), "MISSING", 1, true) then
                table.insert(list, name)
            end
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
            if category == "Skin" then
                if info.ItemName ~= nil and info.ItemName ~= weaponName then valid = false end
                if valid and not isValidSkinName(name) then valid = false end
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

local function skinSupportedForWeapon(weaponName, skinName)
    if isNone(skinName) or isRandom(skinName) then return true end
    local info = CosmeticLibrary.Cosmetics[skinName]
    if not info then return isValidSkinName(skinName) end
    if info.ItemName == nil then return isValidSkinName(skinName) end
    return info.ItemName == weaponName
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
    if kind == "Skin" and not skinSupportedForWeapon(weaponName, entry.Name) then
        return nil
    end
    if kind == "Skin" and not isValidSkinName(entry.Name) then return nil end
    return entry
end

local function viewPayload(weaponName, payload)
    local cfg = State.Equipped[weaponName]
    if not cfg or type(payload) ~= "table" then return payload end
    local data, dataKey, useEnum = getDataTable(payload)
    if type(data) ~= "table" then return payload end

    local newData = nil
    for _, kind in ipairs({ "Skin", "Wrap", "Charm" }) do
        if cfg[kind] then
            local resolved = resolveCosmetic(weaponName, kind)
            local enumKey = useEnum and toEnum(kind) or kind
            local cur = enumKey and data[enumKey]
            if resolved ~= nil and enumKey and not sameCosmetic(cur, resolved) then
                newData = newData or table.clone(data)
                newData[enumKey] = resolved
                if kind == "Skin" then
                    local nameKey = useEnum and toEnum("Name") or "Name"
                    local name = resolved.Name or weaponName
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

local function replicate(key)
    if not PlayerDataController then return end
    local currentData = PlayerDataController.CurrentData
    if currentData and type(currentData.Replicate) == "function" then
        pcall(function() currentData:Replicate(key) end)
    end
end

local function captureOriginalPayload(item, payload)
    if State.OrigPayloads[item] then return end
    if type(payload) ~= "table" then return end
    local copy = table.clone(payload)
    local data, dataKey = getDataTable(payload)
    if type(data) == "table" and dataKey then
        copy[dataKey] = table.clone(data)
    end
    State.OrigPayloads[item] = copy
end

local function getOriginalPayload(item)
    local orig = State.OrigPayloads[item]
    if orig then return orig end
    local vm = item and item.ViewModel
    if vm and type(vm.Data) == "table" then
        local copy = table.clone(vm.Data)
        State.OrigPayloads[item] = copy
        return copy
    end
    return nil
end

local function getItemPayloadForRebuild(item)
    local orig = getOriginalPayload(item)
    if not orig then return nil end
    local weaponName = item.Name
    local data, dataKey, useEnum = getDataTable(orig)
    if type(data) ~= "table" then
        return viewPayload(weaponName, { Data = orig })
    end
    return viewPayload(weaponName, orig)
end

local function rebuildFromPayload(item, payload)
    if not item or not payload then return false end
    local vm = item.ViewModel
    if not vm or vm._destroyed then return false end
    local data, dataKey = getDataTable(payload)
    if type(data) ~= "table" or not dataKey then return false end
    local newData = table.clone(data)
    for _, kind in ipairs({ "Skin", "Wrap", "Charm" }) do
        local resolved = resolveCosmetic(item.Name, kind)
        if resolved ~= nil then
            local key = toEnum(kind) or kind
            newData[key] = resolved
            if kind == "Skin" then
                local nameKey = toEnum("Name") or "Name"
                newData[nameKey] = resolved.Name or item.Name
            end
        end
    end
    local newPayload = table.clone(payload)
    newPayload[dataKey] = newData

    local newVM
    local ok, res = pcall(function()
        if type(vm._Reconstruct) == "function" then
            return vm:_Reconstruct(newPayload)
        end
        return nil
    end)
    if ok and res then newVM = res end
    if not newVM and ClientViewModel and type(ClientViewModel.new) == "function" then
        local ok2, res2 = pcall(ClientViewModel.new, newPayload, item)
        if ok2 and res2 then newVM = res2 end
    end
    if not newVM then return false end
    item.ViewModel = newVM
    return true
end

local function refreshItem(item, weaponName)
    if not item then return end
    local payload = getItemPayloadForRebuild(item)
    if payload then
        rebuildFromPayload(item, payload)
    end
end

local function refreshViewModels(weaponFilter, kind)
    if kind == "Finisher" then return end
    local fighter
    if FighterController then
        fighter = FighterController.LocalFighter
        if not fighter then
            local ok, f = pcall(function() return FighterController:GetFighter(LocalPlayer) end)
            if ok then fighter = f end
        end
    end
    if not fighter or type(fighter.Items) ~= "table" then return end
    for _, item in pairs(fighter.Items) do
        if item.Name and (not weaponFilter or item.Name == weaponFilter) then
            pcall(refreshItem, item, item.Name)
        end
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
        local allowed = true
        if kind == "Skin" then
            if not skinSupportedForWeapon(weaponName, pick) then
                allowed = false
            end
        end
        if allowed then
            if not State.Equipped[weaponName] then
                State.Equipped[weaponName] = {}
            end
            State.Resolved[weaponName] = nil
            local cloned = cloneCosmetic(pick, kind)
            if cloned then
                State.Equipped[weaponName][kind] = cloned
            end
        end
    end
    if pick and not isNone(pick) and not isRandom(pick) then
        State.FakeOwned[pick] = true
    end
    SaveConfig()
    refreshViewModels(nil, kind)
    replicate("WeaponInventory")
end

local function mergeWeaponData(res, weaponName)
    if type(res) ~= "table" then return res end
    local cfg = State.Equipped[weaponName]
    if not cfg then return res end

    local SkinKey  = toEnum("Skin")
    local WrapKey  = toEnum("Wrap")
    local CharmKey = toEnum("Charm")
    local NameKey  = toEnum("Name")

    local origSkin  = SkinKey  and res[SkinKey]  or nil
    local origWrap  = WrapKey  and res[WrapKey]  or nil
    local origCharm = CharmKey and res[CharmKey] or nil

    local newSkin
    if cfg.Skin then
        newSkin = resolveCosmetic(weaponName, "Skin")
    end
    if newSkin == nil then newSkin = origSkin end
    local newWrap
    if cfg.Wrap then
        newWrap = resolveCosmetic(weaponName, "Wrap")
    end
    if newWrap == nil then newWrap = origWrap end
    local newCharm
    if cfg.Charm then
        newCharm = resolveCosmetic(weaponName, "Charm")
    end
    if newCharm == nil then newCharm = origCharm end

    local changed = false
    if SkinKey  and not sameCosmetic(newSkin, origSkin) then changed = true end
    if WrapKey  and not sameCosmetic(newWrap, origWrap) then changed = true end
    if CharmKey and not sameCosmetic(newCharm, origCharm) then changed = true end
    if not changed then return res end

    local out = table.clone(res)
    if SkinKey  then out[SkinKey]  = newSkin  end
    if WrapKey  then out[WrapKey]  = newWrap  end
    if CharmKey then out[CharmKey] = newCharm end
    if NameKey and newSkin and type(newSkin) == "table" and newSkin.Name then
        out[NameKey] = newSkin.Name
    end
    return out
end

pcall(function()
    if not PlayerDataController then return end
    if PlayerDataController._sleeplessGetPatch then return end
    PlayerDataController._sleeplessGetPatch = true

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
                    local merged = mergeWeaponData(w, w.Name)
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
                        local fake = mergeWeaponData({ Name = wName, Level = 1, XP = 0, IsFavorited = false }, wName)
                        table.insert(out, fake)
                    end
                end
            end
            if changed then return out end
        end
        return val
    end
end)

pcall(function()
    if not PlayerDataController then return end
    if type(PlayerDataController.GetWeaponData) ~= "function" then return end
    if PlayerDataController._sleeplessGwdPatch then return end
    PlayerDataController._sleeplessGwdPatch = true

    local oldGWD = PlayerDataController.GetWeaponData
    PlayerDataController.GetWeaponData = function(self, weaponName, ...)
        local res = oldGWD(self, weaponName, ...)
        if not res and State.FakeWeapons[weaponName] then
            res = { Name = weaponName, Level = 1, XP = 0, IsFavorited = false }
        end
        if type(res) ~= "table" then return res end
        return mergeWeaponData(res, weaponName)
    end
end)

pcall(function()
    if not PlayerDataController then return end
    if PlayerDataController._sleeplessCurrentDataPatch then return end
    PlayerDataController._sleeplessCurrentDataPatch = true

    local function patchCurrentData(dataInstance)
        if not dataInstance or type(dataInstance.Get) ~= "function" then return end
        if dataInstance._sleeplessPatched then return end
        dataInstance._sleeplessPatched = true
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
            if key == "WeaponInventory" and type(val) == "table" then
                local changed = false
                local out = val
                for i, w in ipairs(val) do
                    if type(w) == "table" and type(w.Name) == "string" then
                        local merged = mergeWeaponData(w, w.Name)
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
                            local fake = mergeWeaponData({ Name = wName, Level = 1, XP = 0, IsFavorited = false }, wName)
                            table.insert(out, fake)
                        end
                    end
                end
                if changed then return out end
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
    if CosmeticLibrary._sleeplessOwnsPatch then return end
    CosmeticLibrary._sleeplessOwnsPatch = true
    local oldOwns = CosmeticLibrary.OwnsCosmetic
    CosmeticLibrary.OwnsCosmetic = function(self, inventory, name, weapon)
        if State.FakeOwned[name] then return true end
        return oldOwns(self, inventory, name, weapon)
    end
end)

pcall(function()
    if not ClientViewModel or type(ClientViewModel.new) ~= "function" then return end
    if ClientViewModel._sleeplessNewPatch then return end
    ClientViewModel._sleeplessNewPatch = true

    local oldNew = ClientViewModel.new
    ClientViewModel.new = function(a, b)
        local replicated, item = a, b
        if a and type(a) == "table" and a.ClientFighter then
            replicated, item = b, a
        end
        local owner = item and item.ClientFighter and item.ClientFighter.Player
        local isLocal = owner == LocalPlayer
        local weaponName = item and item.Name

        local patchedReplicated = replicated
        if isLocal and type(replicated) == "table" and weaponName then
            captureOriginalPayload(item, replicated)
            local cfg = State.Equipped[weaponName]
            if cfg and cfg.Skin and not skinSupportedForWeapon(weaponName, cfg.Skin.Name) then
                cfg = nil
            end
            if cfg then
                patchedReplicated = viewPayload(weaponName, replicated)
            end
        end

        local ok, vm = pcall(oldNew, patchedReplicated, item)
        if (not ok or not vm) and patchedReplicated ~= replicated then
            ok, vm = pcall(oldNew, replicated, item)
        end
        if not ok or not vm then
            return vm
        end

        if isLocal and weaponName then
            local cfg = State.Equipped[weaponName]
            if cfg and cfg.Skin then
                local res = resolveCosmetic(weaponName, "Skin")
                if res and res.Name and isValidSkinName(res.Name) then
                    pcall(function()
                        vm.Name = res.Name
                        vm._sleeplessAppliedName = res.Name
                    end)
                end
            end
        end
        return vm
    end
end)

pcall(function()
    if not ClientItem then return end
    if type(ClientItem._CreateViewModel) ~= "function" then return end
    if ClientItem._sleeplessCreatePatch then return end
    ClientItem._sleeplessCreatePatch = true

    local oldCreate = ClientItem._CreateViewModel
    ClientItem._CreateViewModel = function(self, ...)
        local item = self
        local owner = item and item.ClientFighter and item.ClientFighter.Player
        local isLocal = owner == LocalPlayer
        local weaponName = item and item.Name

        if isLocal and weaponName and type(item.ViewModel) == "table"
           and type(item.ViewModel.Data) == "table" then
            captureOriginalPayload(item, item.ViewModel.Data)
            local cfg = State.Equipped[weaponName]
            if cfg and cfg.Skin and not skinSupportedForWeapon(weaponName, cfg.Skin.Name) then
                cfg = nil
            end
            if cfg then
                local patched = viewPayload(weaponName, item.ViewModel.Data)
                if patched ~= item.ViewModel.Data then
                    item.ViewModel.Data = patched
                end
            end
        end

        return oldCreate(self, ...)
    end
end)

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
Title.Text = "Sleepless Skinchanger"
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
    btn.AutoButtonColor = false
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
            if info then imageId = info.Image or info.Icon end
        end
    else
        local info = CosmeticLibrary.Cosmetics[name]
        if info then imageId = info.Image or info.Icon end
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
            local ok, result = pcall(CosmeticViewportFrame.new, name)
            if ok and result then
                local gui = result
                if typeof(result) == "table" and result.Frame then gui = result.Frame end
                if typeof(gui) == "Instance" then
                    local clone = gui:Clone()
                    clone.Parent = previewHolder
                    clone.AnchorPoint = Vector2.new(0.5, 0.5)
                    clone.Position = UDim2.fromScale(0.5, 0.5)
                    clone.Size = UDim2.fromScale(1, 1)
                    clone.BackgroundTransparency = 1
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
    if info.Type ~= "Skin" or isValidSkinName(name) then
        local card = MakeCard(CosmeticScroll, name, false, info.Type or "Skin")
        card.Button.MouseButton1Click:Connect(function()
            selectedCosmetic = name
            SetWeaponCosmetic(currentWeapon, currentCategory, name)
            getgenv().RefreshGrid()
        end)
        cosmeticButtons[name] = { Button = card.Button, Stroke = card.Stroke, Dot = card.Dot, Info = info }
    end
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
    if not selectedCosmetic or selectedCosmetic == "None" then return end
    ApplyAllWeapons(currentCategory, selectedCosmetic)
    getgenv().RefreshGrid()
end)

ResetBtn.MouseButton1Click:Connect(function()
    local touched = {}
    for weapon, cfg in pairs(State.Equipped) do
        if cfg and (cfg.Skin or cfg.Wrap or cfg.Charm) then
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
    getgenv().RefreshGrid()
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
        local infoType = entry.Info.Type or "Skin"
        local validWeapon = true
        if currentCategory == "Skin" then
            if entry.Info.ItemName ~= nil and entry.Info.ItemName ~= currentWeapon then
                validWeapon = false
            end
            if not isValidSkinName(name) then
                validWeapon = false
            end
        end
        local visible = infoType == currentCategory and validWeapon and lookup[name] == true
        entry.Button.Visible = visible
        entry.Button.LayoutOrder = table.find(cosmeticList, name) or 0
        if visible then
            local isEquipped = State.Equipped[currentWeapon]
                and State.Equipped[currentWeapon][currentCategory]
                and State.Equipped[currentWeapon][currentCategory].Name == name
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
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)
MainFrame.InputChanged:Connect(function(input)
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
        genv.RefreshSkinchangerVisibility()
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
