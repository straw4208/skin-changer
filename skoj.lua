--skin changer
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
local EnumLibrary = require(ReplicatedStorage.Modules.EnumLibrary)

local function toEnum(name)
    if name == nil then return nil end
    local map = rawget(EnumLibrary, "_to_enum")
    if type(map) == "table" and map[name] ~= nil then
        return map[name]
    end
    local ok, res = pcall(EnumLibrary.ToEnum, EnumLibrary, name, true)
    if ok and res ~= nil then
        return res
    end
    local ok2, res2 = pcall(function()
        return ReplicatedClass:ToEnum(name)
    end)
    if ok2 and res2 ~= nil then
        return res2
    end
    return name
end

getgenv().CosmeticChanger = getgenv().CosmeticChanger or { Equipped = {}, FakeOwned = {}, FakeWeapons = {}, Resolved = {} }
local CosmeticState = getgenv().CosmeticChanger
CosmeticState.Equipped = CosmeticState.Equipped or {}
CosmeticState.FakeOwned = CosmeticState.FakeOwned or {}
CosmeticState.FakeWeapons = CosmeticState.FakeWeapons or {}
CosmeticState.Resolved = CosmeticState.Resolved or {}

getgenv()._vmOriginalPayload = getgenv()._vmOriginalPayload or setmetatable({}, { __mode = "k" })
getgenv()._refreshingItem = getgenv()._refreshingItem or setmetatable({}, { __mode = "k" })

local CONFIG_FOLDER = "Sleepless/Skinchanger"
local CONFIG_FILE = "Sleepless/Skinchanger/SleeplessSkinchanger.json"

local function isNone(name)
    return name == nil or name == "" or name == "None" or name == "NONE_COSMETIC"
end

local function isRandom(name)
    return name == "Random" or name == "RANDOM_COSMETIC"
end

local function isValidSkinName(name)
    if isNone(name) or isRandom(name) then return true end
    if type(name) ~= "string" or name == "" then return false end
    if not ItemLibrary.ViewModels then return false end
    return ItemLibrary.ViewModels[name] ~= nil
end

local function resolvesskinObj(skinObj)
    if type(skinObj) ~= "table" then return false end
    local name = skinObj.Name
    if type(name) ~= "string" or name == "" then return false end
    if not ItemLibrary.ViewModels then return false end
    return ItemLibrary.ViewModels[name] ~= nil
end

local function SaveConfig()
    if not writefile then return end
    pcall(function()
        if not isfolder or not isfolder(CONFIG_FOLDER) then
            if makefolder then makefolder(CONFIG_FOLDER) end
        end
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
    if not base then return nil end
    if cosmeticType == "Skin" and not isValidSkinName(name) then
        return nil
    end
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
            getgenv().enableueskinchanger = data.enableueskinchanger
        end
        if data.Equipped then
            for weapon, cosmetics in pairs(data.Equipped) do
                CosmeticState.Equipped[weapon] = {}
                for cType, cData in pairs(cosmetics) do
                    if cData and cData.Name then
                        local cloned = cloneCosmetic(cData.Name, cType, {
                            Seed = cData.Seed,
                            Inverted = cData.Inverted,
                        })
                        if cloned then
                            CosmeticState.Equipped[weapon][cType] = cloned
                        end
                    end
                end
            end
        end
        if data.FakeOwned then CosmeticState.FakeOwned = data.FakeOwned end
        if data.FakeWeapons then CosmeticState.FakeWeapons = data.FakeWeapons end
        CosmeticState.Resolved = {}
    end)
end

local function GetWeaponList()
    local list = {}
    for name, data in pairs(ItemLibrary.Items) do
        if data.Class == "Primary" or data.Class == "Secondary" or data.Class == "Melee" or data.Class == "Utility" then
            if not string.find(string.upper(name), "MISSING", 1, true) then
                table.insert(list, name)
            end
        end
    end
    table.sort(list)
    return list
end

local function GetCosmeticList(category, weaponName, searchText)
    local list = {}
    local filter = string.lower(searchText or "")
    for name, info in pairs(CosmeticLibrary.Cosmetics) do
        if info.Type == category then
            local valid = true
            if category == "Skin" then
                if info.ItemName ~= nil and info.ItemName ~= weaponName then
                    valid = false
                end
                if valid and not isValidSkinName(name) then
                    valid = false
                end
            end
            if valid and (filter == "" or string.find(string.lower(name), filter, 1, true)) then
                table.insert(list, name)
            end
        end
    end
    table.sort(list)
    table.insert(list, 1, "None")
    table.insert(list, 1, "Random")
    return list
end

local function resolveCosmetic(weaponName, kind)
    local cfg = CosmeticState.Equipped[weaponName]
    if not cfg then return nil end
    local entry = cfg[kind]
    if not entry then return nil end
    if isNone(entry.Name) then return nil end
    if isRandom(entry.Name) then
        local resolvedMap = CosmeticState.Resolved[weaponName]
        if not resolvedMap then
            resolvedMap = {}
            CosmeticState.Resolved[weaponName] = resolvedMap
        end
        local cached = resolvedMap[kind]
        if cached and cached.source == entry then
            return cached.value
        end
        local list = GetCosmeticList(kind, weaponName, "")
        local pool = {}
        for _, v in ipairs(list) do
            if not isNone(v) and not isRandom(v) then
                if kind ~= "Skin" or isValidSkinName(v) then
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
    if kind == "Skin" and not isValidSkinName(entry.Name) then
        return nil
    end
    return entry
end

local function getDataTable(payload)
    if type(payload) ~= "table" then return nil, nil end
    local dataKey = toEnum("Data")
    if dataKey and type(payload[dataKey]) == "table" then
        return payload[dataKey], dataKey
    end
    if type(payload.Data) == "table" then
        return payload.Data, "Data"
    end
    return nil, nil
end

local function getField(data, key)
    if type(data) ~= "table" then return nil end
    local enumKey = toEnum(key)
    if enumKey ~= nil and data[enumKey] ~= nil then
        return data[enumKey]
    end
    return data[key]
end

local function sameCosmeticTable(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a.Name == b.Name and a.Seed == b.Seed and a.Inverted == b.Inverted
end

local function mergeEquippedWeapon(w)
    if type(w) ~= "table" or type(w.Name) ~= "string" then return w end
    local cfg = CosmeticState.Equipped[w.Name]
    if not cfg then return w end
    local nw = nil
    if cfg.Skin then
        local resolved = resolveCosmetic(w.Name, "Skin")
        if resolved and resolvesskinObj(resolved) then
            if not sameCosmeticTable(w.Skin, resolved) then
                nw = nw or table.clone(w)
                nw.Skin = resolved
            end
        end
    end
    if cfg.Wrap then
        local resolved = resolveCosmetic(w.Name, "Wrap")
        if resolved then
            if not sameCosmeticTable(w.Wrap, resolved) then
                nw = nw or table.clone(w)
                nw.Wrap = resolved
            end
        end
    end
    if cfg.Charm then
        local resolved = resolveCosmetic(w.Name, "Charm")
        if resolved then
            if not sameCosmeticTable(w.Charm, resolved) then
                nw = nw or table.clone(w)
                nw.Charm = resolved
            end
        end
    end
    return nw or w
end

local function resolveSkinViewModelName(weaponName, resolved)
    if type(resolved) ~= "table" then return weaponName end
    if type(resolved.ViewModelName) == "string" and resolved.ViewModelName ~= "" then
        return resolved.ViewModelName
    end
    if type(resolved.Name) == "string" and resolved.Name ~= "" then
        return resolved.Name
    end
    return weaponName
end

local function applyPayload(weaponName, payload, forceBaseOnly)
    if type(payload) ~= "table" then return payload end
    local data, dataKey = getDataTable(payload)
    if type(data) ~= "table" then return payload end

    local cfg = CosmeticState.Equipped[weaponName]
    local newData = nil
    local function ensureClone()
        if newData == nil then newData = table.clone(data) end
        return newData
    end

    local nameEnumKey = toEnum("Name") or "Name"
    local targetName = weaponName
    local haveSkin = false

    if cfg and not forceBaseOnly then
        for _, kind in ipairs({ "Skin", "Wrap", "Charm" }) do
            local entry = cfg[kind]
            local enumKey = toEnum(kind) or kind
            if entry then
                local resolved = resolveCosmetic(weaponName, kind)
                local valid = false
                if resolved then
                    if kind == "Skin" then
                        valid = resolvesskinObj(resolved)
                    else
                        valid = true
                    end
                end
                if valid then
                    local curEnum = data[enumKey]
                    local curStr = data[kind]
                    local alreadySame = sameCosmeticTable(curEnum, resolved)
                        and sameCosmeticTable(curStr, resolved)
                    if not alreadySame then
                        local nd = ensureClone()
                        nd[enumKey] = resolved
                        nd[kind] = resolved
                        if kind == "Skin" then
                            local nameKey = toEnum("Name") or "Name"
                            local vmName = resolveSkinViewModelName(weaponName, resolved)
                            nd[nameKey] = vmName
                            nd.Name = vmName
                        end
                    end
                    if kind == "Skin" then
                        haveSkin = true
                        targetName = resolveSkinViewModelName(weaponName, resolved)
                        if data[nameEnumKey] ~= targetName or data.Name ~= targetName then
                            local nd = ensureClone()
                            nd[nameEnumKey] = targetName
                            nd.Name = targetName
                        end
                    end
                end
            else
                if data[enumKey] ~= nil or data[kind] ~= nil then
                    local nd = ensureClone()
                    nd[enumKey] = nil
                    nd[kind] = nil
                end
            end
        end
    else
        local skinEnumKey = toEnum("Skin") or "Skin"
        local wrapEnumKey = toEnum("Wrap") or "Wrap"
        local charmEnumKey = toEnum("Charm") or "Charm"
        if data[skinEnumKey] ~= nil or data.Skin ~= nil
            or data[wrapEnumKey] ~= nil or data.Wrap ~= nil
            or data[charmEnumKey] ~= nil or data.Charm ~= nil then
            local nd = ensureClone()
            nd[skinEnumKey] = nil
            nd.Skin = nil
            nd[wrapEnumKey] = nil
            nd.Wrap = nil
            nd[charmEnumKey] = nil
            nd.Charm = nil
        end
        targetName = weaponName
    end

    if not haveSkin or forceBaseOnly then
        if data[nameEnumKey] ~= weaponName or data.Name ~= weaponName then
            local nd = ensureClone()
            nd[nameEnumKey] = weaponName
            nd.Name = weaponName
        end
    end

    if not newData then return payload end
    local out = table.clone(payload)
    out[dataKey] = newData
    if out[toEnum("Data")] ~= nil or out.Data ~= nil then
        -- keep both keys in sync if the payload had both
        if out[toEnum("Data")] ~= nil then out[toEnum("Data")] = newData end
        if out.Data ~= nil then out.Data = newData end
    end
    return out
end

local function GetFighterController()
    local ok, fc = pcall(require, LocalPlayer.PlayerScripts.Controllers.FighterController)
    return ok and fc or nil
end

local function GetLocalFighter()
    local fc = GetFighterController()
    if not fc then return nil, nil end
    local fighter = fc.LocalFighter
    if not fighter then
        local ok, f = pcall(function()
            return fc:GetFighter(LocalPlayer)
        end)
        if ok then fighter = f end
    end
    return fc, fighter
end

local function replicate(key)
    pcall(function()
        local pdc = require(LocalPlayer.PlayerScripts.Controllers.PlayerDataController)
        local currentData = pdc and pdc.CurrentData
        if currentData and type(currentData.Replicate) == "function" then
            currentData:Replicate(key)
        end
    end)
end

local function getOrStoreOriginalPayload(item, replicated)
    local orig = getgenv()._vmOriginalPayload[item]
    if not orig and type(replicated) == "table" then
        orig = table.clone(replicated)
        local data, dataKey = getDataTable(replicated)
        if type(data) == "table" then
            orig[dataKey] = table.clone(data)
        end
        getgenv()._vmOriginalPayload[item] = orig
    end
    return orig
end

local function createViewModelForItem(item, payload)
    local method = item._CreateViewModel or item.CreateViewModel
    local ok, newVM = false, nil
    local prevIdentity = getthreadidentity and getthreadidentity() or nil
    if setthreadidentity then pcall(setthreadidentity, 2) end
    if type(method) == "function" then
        ok, newVM = pcall(method, item, payload)
        if not ok or not newVM then
            ok, newVM = pcall(method, payload, item)
        end
        if not ok or not newVM then
            ok, newVM = pcall(function()
                return method(item, payload, true)
            end)
        end
    end
    if not ok or not newVM then
        local okReq, ClientViewModel = pcall(require, LocalPlayer.PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel)
        if okReq and ClientViewModel and type(ClientViewModel.new) == "function" then
            ok, newVM = pcall(ClientViewModel.new, payload, item)
            if not ok or not newVM then
                ok, newVM = pcall(ClientViewModel.new, item, payload)
            end
        end
    end
    if prevIdentity and setthreadidentity then pcall(setthreadidentity, prevIdentity) end
    if ok and newVM then return newVM end
    return nil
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
    local attach = item._AttachUneqippedViewModel
    if type(attach) == "function" then
        pcall(attach, item)
    end
end

local function refreshViewModel(viewModel, kind)
    if not viewModel or viewModel._destroyed then return end
    local item = viewModel.ClientItem
    if not item then return end
    local fighter = item.ClientFighter
    if not fighter or fighter.Player ~= LocalPlayer then return end
    if getgenv()._refreshingItem[item] then return end
    local orig = getgenv()._vmOriginalPayload[item]
    if not orig then return end
    local newPayload = applyPayload(item.Name, orig)
    local newData = getDataTable(newPayload)
    if type(newData) ~= "table" then return end
    local newName = getField(newData, "Name")
    local newWrap = getField(newData, "Wrap")
    local newCharm = getField(newData, "Charm")
    local curData = viewModel.Data
    local curName = curData and getField(curData, "Name")
    local curWrap = curData and getField(curData, "Wrap")
    local curCharm = curData and getField(curData, "Charm")
    local sameSkin = (curName == newName)
    local sameCharm = sameCosmeticTable(curCharm, newCharm)
    local sameWrap = sameCosmeticTable(curWrap, newWrap)
    if (kind == "Wrap") or (sameSkin and sameCharm) then
        if not sameWrap and curData and type(viewModel._UpdateWrap) == "function" then
            local cloned = table.clone(curData)
            local wrapKey = toEnum("Wrap") or "Wrap"
            cloned[wrapKey] = newWrap
            viewModel.Data = cloned
            local prevId = getthreadidentity and getthreadidentity() or nil
            if setthreadidentity then pcall(setthreadidentity, 2) end
            pcall(function()
                viewModel:_UpdateWrap()
            end)
            if prevId and setthreadidentity then pcall(setthreadidentity, prevId) end
        end
        return
    end
    getgenv()._refreshingItem[item] = true
    local newVM = createViewModelForItem(item, newPayload)
    if not newVM then
        local basePayload = applyPayload(item.Name, orig, true)
        newVM = createViewModelForItem(item, basePayload)
    end
    getgenv()._refreshingItem[item] = nil
    if not newVM then return end
    if type(viewModel.Destroy) == "function" then
        pcall(function()
            viewModel:Destroy()
        end)
    end
    item.ViewModel = newVM
    local fc, lf = GetLocalFighter()
    if lf then
        if type(lf.GetArmsData) == "function" and type(newVM.SetArmsData) == "function" then
            pcall(function()
                newVM:SetArmsData(lf:GetArmsData())
            end)
        end
        if lf.EquippedItem == item and type(newVM.Equip) == "function" then
            pcall(function()
                newVM:Equip(true)
            end)
        end
    end
    rebuildstowed(item)
end

local function refreshViewModels(weaponFilter, kind)
    local fc, fighter = GetLocalFighter()
    if not fighter or type(fighter.Items) ~= "table" then return end
    local vms = {}
    for _, item in pairs(fighter.Items) do
        if item and item.ViewModel and (not weaponFilter or item.Name == weaponFilter) then
            table.insert(vms, item.ViewModel)
        end
    end
    for _, vm in ipairs(vms) do
        pcall(refreshViewModel, vm, kind)
    end
end

local function SetWeaponCosmetic(weaponName, kind, pick)
    if not CosmeticState.Equipped[weaponName] then
        CosmeticState.Equipped[weaponName] = {}
    end
    CosmeticState.Resolved[weaponName] = nil
    local cloned = cloneCosmetic(pick, kind)
    if cloned then
        CosmeticState.Equipped[weaponName][kind] = cloned
    end
    SaveConfig()
    refreshViewModels(weaponName, kind)
    replicate("WeaponInventory")
end

local function ApplyAllWeapons(kind, pick)
    for _, weaponName in ipairs(GetWeaponList()) do
        if not CosmeticState.Equipped[weaponName] then
            CosmeticState.Equipped[weaponName] = {}
        end
        CosmeticState.Resolved[weaponName] = nil
        local cloned = cloneCosmetic(pick, kind)
        if cloned then
            CosmeticState.Equipped[weaponName][kind] = cloned
        end
    end
    SaveConfig()
    refreshViewModels(nil, kind)
    replicate("WeaponInventory")
end

pcall(function()
    local pdc = require(LocalPlayer.PlayerScripts.Controllers.PlayerDataController)
    local oldGet = pdc.Get
    pdc.Get = function(self, key, ...)
        local val = oldGet(self, key, ...)
        if key == "CosmeticInventory" and next(CosmeticState.FakeOwned) then
            local out = table.clone(val or {})
            for k, v in pairs(CosmeticState.FakeOwned) do
                if v then out[k] = true end
            end
            return out
        end
        if (key == "WeaponInventory" or key == "FreeWeaponUnlockCheck") and type(val) == "table" then
            if next(CosmeticState.FakeWeapons) or next(CosmeticState.Equipped) then
                local out = table.clone(val)
                local changed = false
                for wName, isFake in pairs(CosmeticState.FakeWeapons) do
                    if isFake then
                        local found = false
                        for _, w in ipairs(out) do
                            if type(w) == "table" and w.Name == wName then found = true break end
                        end
                        if not found then
                            table.insert(out, mergeEquippedWeapon({ Name = wName, Level = 1, XP = 0, IsFavorited = false }))
                            changed = true
                        end
                    end
                end
                for i, w in ipairs(out) do
                    if type(w) == "table" and w.Name then
                        local nw = mergeEquippedWeapon(w)
                        if nw ~= w then
                            out[i] = nw
                            changed = true
                        end
                    end
                end
                if changed then return out end
            end
        end
        return val
    end
    if type(pdc.GetWeaponData) == "function" then
        local oldGWD = pdc.GetWeaponData
        pdc.GetWeaponData = function(self, weaponName, ...)
            local res = oldGWD(self, weaponName, ...)
            if not res and CosmeticState.FakeWeapons[weaponName] then
                res = { Name = weaponName, Level = 1, XP = 0, IsFavorited = false }
            end
            if res then return mergeEquippedWeapon(res) end
            return res
        end
    end
end)

pcall(function()
    local ClientViewModel = require(LocalPlayer.PlayerScripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel)
    if type(ClientViewModel.new) == "function" and not ClientViewModel._rivalsScNewHook then
        ClientViewModel._rivalsScNewHook = true
        local oldNew = ClientViewModel.new
        ClientViewModel.new = function(a, b)
            local replicated, item = a, b
            if a and type(a) == "table" and a.ClientFighter then
                replicated, item = b, a
            end
            local owner = item and item.ClientFighter and item.ClientFighter.Player
            local orig
            if owner == LocalPlayer and type(replicated) == "table" then
                if not getgenv()._refreshingItem[item] then
                    orig = getOrStoreOriginalPayload(item, replicated)
                else
                    orig = getgenv()._vmOriginalPayload[item]
                end
                replicated = applyPayload(item.Name, replicated)
            end
            local ok, vm = pcall(oldNew, replicated, item)
            if (not ok or not vm) and owner == LocalPlayer and orig then
                local base = applyPayload(item.Name, orig, true)
                ok, vm = pcall(oldNew, base, item)
            end
            if ok and vm and owner == LocalPlayer then
                local cfg = CosmeticState.Equipped[item.Name]
                if cfg and cfg.Skin then
                    local res = resolveCosmetic(item.Name, "Skin")
                    if res and res.Name and resolvesskinObj(res) then
                        pcall(function()
                            vm.Name = res.Name
                        end)
                    end
                end
                task.spawn(function()
                    if vm._destroyed then return end
                    local prevId = getthreadidentity and getthreadidentity() or nil
                    if setthreadidentity then pcall(setthreadidentity, 2) end
                    if type(vm._UpdateWrap) == "function" then
                        pcall(function() vm:_UpdateWrap() end)
                    end
                    if type(vm._UpdateCharm) == "function" then
                        pcall(function() vm:_UpdateCharm() end)
                    end
                    if prevId and setthreadidentity then pcall(setthreadidentity, prevId) end
                end)
            end
            if ok then return vm end
            return nil
        end
    end
    if type(ClientViewModel.GetWrap) == "function" and not ClientViewModel._rivalsScWrapHook then
        ClientViewModel._rivalsScWrapHook = true
        local oldWrap = ClientViewModel.GetWrap
        ClientViewModel.GetWrap = function(self, ...)
            local item = self and self.ClientItem
            local name = item and item.Name
            local owner = item and item.ClientFighter and item.ClientFighter.Player
            if owner == LocalPlayer and name then
                local resolved = resolveCosmetic(name, "Wrap")
                if resolved then return resolved end
            end
            return oldWrap(self, ...)
        end
    end
end)

pcall(function()
    local StaticViewModel = require(LocalPlayer.PlayerScripts.Modules.StaticModel.StaticViewModel)
    if StaticViewModel and type(StaticViewModel.GetWrap) == "function" and not StaticViewModel._rivalsScWrapHook then
        StaticViewModel._rivalsScWrapHook = true
        local oldWrap = StaticViewModel.GetWrap
        StaticViewModel.GetWrap = function(self, ...)
            local item = self and self.ClientItem
            local name = item and item.Name
            local owner = item and item.ClientFighter and item.ClientFighter.Player
            if owner == LocalPlayer and name then
                local resolved = resolveCosmetic(name, "Wrap")
                if resolved then return resolved end
            end
            return oldWrap(self, ...)
        end
    end
end)

pcall(function()
    if type(CosmeticLibrary.OwnsCosmetic) == "function" and not CosmeticLibrary._rivalsScOwnsHook then
        CosmeticLibrary._rivalsScOwnsHook = true
        local oldOwns = CosmeticLibrary.OwnsCosmetic
        CosmeticLibrary.OwnsCosmetic = function(self, inventory, name, weapon)
            if CosmeticState.FakeOwned[name] then return true end
            return oldOwns(self, inventory, name, weapon)
        end
    end
end)

pcall(function()
    local fc = GetFighterController()
    if fc and type(fc.EquipItem) == "function" and not fc._rivalsScEquipHook then
        fc._rivalsScEquipHook = true
        local oldEquip = fc.EquipItem
        fc.EquipItem = function(self, slot, ...)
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
                    local cfg = CosmeticState.Equipped[item.Name]
                    if cfg then
                        pcall(refreshViewModel, item.ViewModel, "Skin")
                    end
                end
            end)
            return res
        end
    end
end)

local CosmeticViewportFrame
do
    local ok, mod = pcall(require, LocalPlayer.PlayerScripts.Modules.CosmeticViewportFrame)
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
Title.Text = "Sleepless Skinchanger (some skins may not work)"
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
            CosmeticState.FakeWeapons[name] = true
        end
    end
    for name in pairs(CosmeticLibrary.Cosmetics) do
        if not isNone(name) and not isRandom(name) then
            CosmeticState.FakeOwned[name] = true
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
    CosmeticState.FakeOwned = {}
    CosmeticState.FakeWeapons = {}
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
    for weapon in pairs(CosmeticState.Equipped) do
        CosmeticState.Equipped[weapon] = nil
    end
    CosmeticState.Resolved = {}
    SaveConfig()
    refreshViewModels()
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
            local isEquipped = CosmeticState.Equipped[currentWeapon]
                and CosmeticState.Equipped[currentWeapon][currentCategory]
                and CosmeticState.Equipped[currentWeapon][currentCategory].Name == name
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
