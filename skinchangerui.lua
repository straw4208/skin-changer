

local CosmeticsLeft  = Tabs.Cosmetics:AddLeftGroupbox("Weapon")
local CosmeticsRight = Tabs.Cosmetics:AddRightGroupbox("Cosmetic")
local CosmeticsBulk  = Tabs.Cosmetics:AddLeftGroupbox("Bulk")

CosmeticsLeft:AddToggle("CosmeticChangerEnabled", {
    Text = "Enable Cosmetics",
    Default = true,
    Tooltip = "Master switch for skin/wrap/charm/finisher overrides",
    Callback = function(v)
        local cfg = getgenv().Rivals_WEAPON_APPEARANCE_CONFIG
        if cfg then cfg.Enabled = v end
    end,
})

local weaponList = { "Assault Rifle" }
pcall(function()
    if getgenv().Rivals_getAllWeaponNames then
        weaponList = getgenv().Rivals_getAllWeaponNames()
    end
end)

local CurrentWeapon = "Assault Rifle"

local function equippedWeapon()
    local ok, wn = pcall(function()
        return getgenv().Rivals_getLocalEquippedWeaponName and getgenv().Rivals_getLocalEquippedWeaponName()
    end)
    return (ok and wn) or CurrentWeapon
end

local WeaponDropdown = CosmeticsLeft:AddDropdown("CosmeticWeaponPick", {
    Text = "Weapon",
    Values = weaponList,
    Default = equippedWeapon(),
    Searchable = true,
    Callback = function(v)
        CurrentWeapon = v
        if getgenv().Rivals_refreshCosmeticDropdowns then
            getgenv().Rivals_refreshCosmeticDropdowns(v)
        end
    end,
})
WeaponDropdown:SetValue(equippedWeapon())

local SkinDropdown = CosmeticsRight:AddDropdown("CosmeticSkinPick", {
    Text = "Skin",
    Values = { "None" },
    Default = "None",
    Searchable = true,
    Callback = function(v)
        local wn = CurrentWeapon
        if wn and getgenv().Rivals_setCosmeticPickForWeapon then
            getgenv().Rivals_setCosmeticPickForWeapon(wn, "skin", v)
        end
    end,
})

local WrapDropdown = CosmeticsRight:AddDropdown("CosmeticWrapPick", {
    Text = "Wrap",
    Values = { "None" },
    Default = "None",
    Searchable = true,
    Callback = function(v)
        local wn = CurrentWeapon
        if wn and getgenv().Rivals_setCosmeticPickForWeapon then
            getgenv().Rivals_setCosmeticPickForWeapon(wn, "wrap", v)
        end
    end,
})

local CharmDropdown = CosmeticsRight:AddDropdown("CosmeticCharmPick", {
    Text = "Charm",
    Values = { "None" },
    Default = "None",
    Searchable = true,
    Callback = function(v)
        local wn = CurrentWeapon
        if wn and getgenv().Rivals_setCosmeticPickForWeapon then
            getgenv().Rivals_setCosmeticPickForWeapon(wn, "charm", v)
        end
    end,
})

local FinisherDropdown = CosmeticsRight:AddDropdown("CosmeticFinisherPick", {
    Text = "Finisher",
    Values = { "None" },
    Default = "None",
    Searchable = true,
    Callback = function(v)
        local wn = CurrentWeapon
        if wn and getgenv().Rivals_setCosmeticPickForWeapon then
            getgenv().Rivals_setCosmeticPickForWeapon(wn, "finisher", v)
        end
    end,
})

local function withRandomNone(list)
    local out, seen = { "Random", "None" }, { Random = true, None = true }
    for _, n in ipairs(list or {}) do
        if n and n ~= "None" and n ~= "Random" and not seen[n] then
            seen[n] = true
            out[#out + 1] = n
        end
    end
    return out
end

local function getConfiguredPick(wn, kind)
    local cfg = getgenv().Rivals_WEAPON_APPEARANCE_CONFIG
    if not cfg or not wn then return "None" end
    local bucket = (kind == "skin" and cfg.Skins)
        or (kind == "wrap" and cfg.Wraps)
        or (kind == "charm" and cfg.Charms)
        or (kind == "finisher" and cfg.Finishers)
    return (bucket and bucket[wn]) or "None"
end

getgenv().Rivals_refreshCosmeticDropdowns = function(wn)
    wn = wn or CurrentWeapon
    if not wn then return end
    pcall(function()
        local skins = getgenv().Rivals_getSkinsForWeapon and getgenv().Rivals_getSkinsForWeapon(wn) or { "None" }
        SkinDropdown:SetValues(withRandomNone(skins))
        SkinDropdown:SetValue(getConfiguredPick(wn, "skin"))
    end)
    pcall(function()
        local wraps = getgenv().Rivals_getWrapsForWeapon and getgenv().Rivals_getWrapsForWeapon() or { "None" }
        WrapDropdown:SetValues(withRandomNone(wraps))
        WrapDropdown:SetValue(getConfiguredPick(wn, "wrap"))
    end)
    pcall(function()
        local charms = getgenv().Rivals_getCharmsForWeapon and getgenv().Rivals_getCharmsForWeapon() or { "None" }
        CharmDropdown:SetValues(withRandomNone(charms))
        CharmDropdown:SetValue(getConfiguredPick(wn, "charm"))
    end)
    pcall(function()
        local fin = getgenv().Rivals_getFinishersForWeapon and getgenv().Rivals_getFinishersForWeapon() or { "None" }
        FinisherDropdown:SetValues(withRandomNone(fin))
        FinisherDropdown:SetValue(getConfiguredPick(wn, "finisher"))
    end)
end

task.spawn(function()
    for _ = 1, 60 do
        local cache = getgenv().Rivals_weaponCosmeticCache
        if cache and cache.ready then break end
        task.wait(0.2)
    end
    pcall(getgenv().Rivals_refreshCosmeticDropdowns, CurrentWeapon)
end)

task.spawn(function()
    while task.wait(1) do
        local wn = equippedWeapon()
        if wn and wn ~= CurrentWeapon then
            CurrentWeapon = wn
            pcall(function() WeaponDropdown:SetValue(wn) end)
            pcall(getgenv().Rivals_refreshCosmeticDropdowns, wn)
        end
    end
end)

CosmeticsRight:AddDivider()

CosmeticsRight:AddButton("Randomize All", function()
    local wn = CurrentWeapon
    if not wn or not getgenv().Rivals_setCosmeticPickForWeapon then return end
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "skin", "Random")
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "wrap", "Random")
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "charm", "Random")
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "finisher", "Random")
    pcall(getgenv().Rivals_refreshCosmeticDropdowns, wn)
end)

CosmeticsRight:AddButton("Clear All", function()
    local wn = CurrentWeapon
    if not wn or not getgenv().Rivals_setCosmeticPickForWeapon then return end
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "skin", "None")
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "wrap", "None")
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "charm", "None")
    getgenv().Rivals_setCosmeticPickForWeapon(wn, "finisher", "None")
    pcall(getgenv().Rivals_refreshCosmeticDropdowns, wn)
end)

CosmeticsBulk:AddButton("Apply Current Cosmetic to All Weapons", function()
    local wn = CurrentWeapon
    local cfg = getgenv().Rivals_WEAPON_APPEARANCE_CONFIG
    if not wn or not cfg then return end
    for _, name in ipairs(weaponList) do
        if cfg.Skins[wn] and cfg.Skins[wn] ~= "None" then cfg.Skins[name] = cfg.Skins[wn] end
        if cfg.Wraps[wn] and cfg.Wraps[wn] ~= "None" then cfg.Wraps[name] = cfg.Wraps[wn] end
        if cfg.Charms[wn] and cfg.Charms[wn] ~= "None" then cfg.Charms[name] = cfg.Charms[wn] end
        if cfg.Finishers[wn] and cfg.Finishers[wn] ~= "None" then cfg.Finishers[name] = cfg.Finishers[wn] end
    end
    if getgenv().Rivals_applyFullLoadoutAppearance then
        pcall(getgenv().Rivals_applyFullLoadoutAppearance, true)
    end
end)

CosmeticsBulk:AddButton("Reset Everything", function()
    local cfg = getgenv().Rivals_WEAPON_APPEARANCE_CONFIG
    if cfg then
        cfg.Skins = {}
        cfg.Wraps = {}
        cfg.Charms = {}
        cfg.Finishers = {}
    end
    local state = getgenv().Rivals_weaponAppearanceState
    if state then state.resolvedRandom = {} end
    if getgenv().Rivals_applyFullLoadoutAppearance then
        pcall(getgenv().Rivals_applyFullLoadoutAppearance, true)
    end
    pcall(getgenv().Rivals_refreshCosmeticDropdowns, CurrentWeapon)
end)

do
    local PREFIX = "RivalsAppearance_"
    local cfg = getgenv().Rivals_WEAPON_APPEARANCE_CONFIG

    local function copy(t)
        local o = {}
        for k, v in pairs(t or {}) do o[k] = v end
        return o
    end

    local function push()
        if not (Library and Library.Flags and cfg) then return end
        Library.Flags[PREFIX .. "Skins"]     = copy(cfg.Skins)
        Library.Flags[PREFIX .. "Wraps"]     = copy(cfg.Wraps)
        Library.Flags[PREFIX .. "Charms"]    = copy(cfg.Charms)
        Library.Flags[PREFIX .. "Finishers"] = copy(cfg.Finishers)
    end

    local function pull()
        if not (Library and Library.Flags and cfg) then return end
        local function restore(bucket, key)
            local saved = Library.Flags[PREFIX .. key]
            if type(saved) == "table" then
                for k, v in pairs(saved) do
                    if type(k) == "string" and type(v) == "string" then
                        bucket[k] = v
                    end
                end
            end
        end
        restore(cfg.Skins,     "Skins")
        restore(cfg.Wraps,     "Wraps")
        restore(cfg.Charms,    "Charms")
        restore(cfg.Finishers, "Finishers")
    end

    local orig = getgenv().Rivals_setCosmeticPickForWeapon
    if type(orig) == "function" and not getgenv()._rivalsFlagsWrapped then
        getgenv().Rivals_setCosmeticPickForWeapon = function(...)
            local r = orig(...)
            push()
            return r
        end
        getgenv()._rivalsFlagsWrapped = true
    end

    local lastSnap = ""
    task.spawn(function()
        while task.wait(1) do
            if not cfg then break end
            local function snap(t)
                local ks = {}
                for k in pairs(t or {}) do ks[#ks + 1] = k end
                table.sort(ks)
                local s = {}
                for _, k in ipairs(ks) do s[#s + 1] = k .. "=" .. tostring(t[k]) end
                return table.concat(s, "|")
            end
            local cur = snap(cfg.Skins).."#"..snap(cfg.Wraps).."#"..snap(cfg.Charms).."#"..snap(cfg.Finishers)
            if cur ~= lastSnap then
                lastSnap = cur
                push()
            end
        end
    end)

    pull()
    getgenv().Rivals_saveAppearanceToFlags = push
    getgenv().Rivals_restoreAppearanceFromFlags = pull
end
