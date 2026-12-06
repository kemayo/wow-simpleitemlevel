local myname, ns = ...
local myfullname = C_AddOns.GetAddOnMetadata(myname, "Title")
local db
local isClassic = WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE
local isForever = WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
local isClassicNotForever = isClassic and not isForever
ns.DEBUG = C_AddOns.GetAddOnMetadata(myname, "Version") == "@".."project-version@"

local issecretvalue = _G.issecretvalue or function() return false end
-- the bare globals only survive behind the loadDeprecationFallbacks cvar
local GetInventorySlotInfo = C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo or _G.GetInventorySlotInfo
local GetInspectSpecialization = C_SpecializationInfo and C_SpecializationInfo.GetInspectSpecialization or _G.GetInspectSpecialization

_G.SimpleItemLevel = {}

local SLOT_MAINHAND = GetInventorySlotInfo("MainHandSlot")
local SLOT_OFFHAND = GetInventorySlotInfo("SecondaryHandSlot")

function ns.Print(...) print("|cFF33FF99".. myfullname.. "|r:", ...) end

-- events
local hooks = {}
local f = CreateFrame("Frame")
f:SetScript("OnEvent", function(self, event, ...) if ns[event] then return ns[event](ns, event, ...) end end)
function ns:RegisterEvent(...) for i=1,select("#", ...) do f:RegisterEvent((select(i, ...))) end end
function ns:UnregisterEvent(...) for i=1,select("#", ...) do f:UnregisterEvent((select(i, ...))) end end
function ns:RegisterAddonHook(addon, callback)
    if C_AddOns.IsAddOnLoaded(addon) then
        xpcall(callback, geterrorhandler())
    else
        hooks[addon] = callback
    end
end

local LAI = LibStub("LibAppropriateItems-1.0")

ns.soulboundAtlas = isClassicNotForever and "AzeriteReady" or "Soulbind-32x32" -- UF-SoulShard-Icon-2x
ns.upgradeAtlas = "poi-door-arrow-up" -- MiniMap-PositionArrowUp?
ns.upgradeString = CreateAtlasMarkup(ns.upgradeAtlas)
ns.gemString = CreateAtlasMarkup(isClassicNotForever and "worldquest-icon-jewelcrafting" or "jailerstower-score-gem-tooltipicon") -- Professions-ChatIcon-Quality-Tier5-Cap
function ns.UpdateEnchantString()
    ns.enchantString = WrapTextInColorCode("E", ns.db.colorenchant)
end
ns.Fonts = {
    HighlightSmall = GameFontHighlightSmall,
    Normal = GameFontNormalOutline,
    Large = GameFontNormalLargeOutline,
    Huge = GameFontNormalHugeOutline,
    NumberNormal = NumberFontNormal,
    NumberNormalSmall = NumberFontNormalSmall,
}
ns.PositionOffsets = {
    TOPLEFT = {2, -2},
    TOPRIGHT = {-2, -2},
    BOTTOMLEFT = {2, 2},
    BOTTOMRIGHT = {-2, 2},
    BOTTOM = {0, 2},
    TOP = {0, -2},
    LEFT = {2, 0},
    RIGHT = {-2, 0},
    CENTER = {0, 0},
}
if LE_EXPANSION_LEVEL_CURRENT >= LE_EXPANSION_WRATH_OF_THE_LICH_KING then
    -- A lot of space on the character sheet freed up here
    local ONRIGHT = {"LEFT", "RIGHT", 8, 0}
    local ONLEFT = {"RIGHT", "LEFT", -8, 0}
    ns.CharacterButtonInsetPositions = {
        CharacterMainHandSlot = {"TOPRIGHT", "TOPLEFT", -8, 0},
        InspectMainHandSlot = {"TOPRIGHT", "TOPLEFT", -8, 0},
        CharacterSecondaryHandSlot = {"TOPLEFT", "TOPRIGHT", 4, 0},
        InspectSecondaryHandSlot = {"TOPLEFT", "TOPRIGHT", 4, 0},
    }
    for _, slot in ipairs({"Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist"}) do
        ns.CharacterButtonInsetPositions["Character"..slot.."Slot"] = ONRIGHT
        ns.CharacterButtonInsetPositions["Inspect"..slot.."Slot"] = ONRIGHT
    end
    for _, slot in ipairs({"Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1"}) do
        ns.CharacterButtonInsetPositions["Character"..slot.."Slot"] = ONLEFT
        ns.CharacterButtonInsetPositions["Inspect"..slot.."Slot"] = ONLEFT
    end
else
    ns.CharacterButtonInsetPositions = {}
end

-- point, x, y, relativePoint, x, y: the bar runs between these
ns.DurabilityBarAnchors = {
    BOTTOM = {"BOTTOMLEFT", 2, 2, "BOTTOMRIGHT", -2, 2},
    TOP = {"TOPLEFT", 2, -2, "TOPRIGHT", -2, -2},
    LEFT = {"TOPLEFT", 2, -2, "BOTTOMLEFT", 2, 2},
    RIGHT = {"TOPRIGHT", -2, -2, "BOTTOMRIGHT", -2, 2},
}
ns.defaults = {
    -- places
    character = true,
    character_inset = false,
    inspect = true,
    inspect_inset = false,
    bags = true,
    loot = true,
    flyout = true,
    tooltip = isClassic,
    characteravg = isClassic,
    inspectavg = true,
    colorborders = isClassicNotForever,
    -- equipmentonly = true,
    equipment = true,
    battlepets = true,
    reagents = false,
    misc = false,
    -- data points
    itemlevel = true,
    upgrades = true,
    missinggems = true,
    missingenchants = true,
    missingcharacter = true, -- missing on character-frame only
    bound = true,
    -- display
    color = true,
    colorenchant = RED_FONT_COLOR:GenerateHexColor(),
    -- Retail has Uncommon, BCC/Classic has Good
    quality = Enum.ItemQuality.Common or Enum.ItemQuality.Standard,
    -- appearance config
    font = "NumberNormal",
    position = "TOPRIGHT",
    positionup = "TOPLEFT",
    positionmissing = "LEFT",
    positionbound = "BOTTOMLEFT",
    scaleup = 1,
    scalebound = 1,
    durability = false,
    durabilitybelow = 100, -- percent
    positiondurability = "BOTTOM",
}

function ns:ADDON_LOADED(event, addon)
    if hooks[addon] then
        xpcall(hooks[addon], geterrorhandler())
        hooks[addon] = nil
    end
    if addon == myname then
        _G[myname.."DB"] = setmetatable(_G[myname.."DB"] or {}, {
            __index = ns.defaults,
        })
        db = _G[myname.."DB"]
        ns.db = db

        ns.UpdateEnchantString()
        ns:SetupConfig()

        -- So our upgrade arrows can work reliably when opening inventories
        ns.CacheEquippedItems()
    end
end
ns:RegisterEvent("ADDON_LOADED")


local ItemLevelFromTooltip
do
    local empty = {lines={}}
    local lineType = Enum.TooltipDataLineType.ItemLevel or Enum.TooltipDataLineType.None
    local ITEM_LEVEL_PATTERN = ITEM_LEVEL:gsub("%%d", "(%%d+)")
    function ItemLevelFromTooltip(info)
        for _, line in ipairs((info or empty).lines) do
            if line.type == lineType then
                if line.itemLevel then
                    return line.itemLevel
                end
                local levelMatch = line.leftText:match(ITEM_LEVEL_PATTERN)
                if levelMatch then
                    return tonumber(levelMatch)
                end
            end
        end
    end
end

local function ItemFromUnitSlot(unit, slotID)
    if unit == "player" then
        return Item:CreateFromEquipmentSlot(slotID)
    else
        local itemLink = GetInventoryItemLink(unit, slotID)
        if itemLink then return Item:CreateFromItemLink(itemLink) end
        local itemID = GetInventoryItemID(unit, slotID)
        if itemID then return Item:CreateFromItemID(itemID) end
    end
end

-- Returns isUpgrade, and whether the player hasn't learned to wear it yet
local function ItemIsUpgrade(item, itemLevelOverride)
    if not item then return end
    local appropriate, unlockLevel = LAI:IsAppropriateForPlayer(item:GetItemID())
    if not (appropriate or unlockLevel) then
        return
    end
    -- Upgrade?
    if item:GetItemLocation() and item:GetItemLocation():IsEquipmentSlot() then
        -- This is meant to catch the character frame, to avoid rings/trinkets
        -- you've already got equipped showing as an upgrade since they're
        -- higher ilevel than your other ring/trinket
        return
    end
    local isUpgrade
    if itemLevelOverride == true and _G.C_TooltipInfo and item:GetItemLink() then
        itemLevelOverride = ItemLevelFromTooltip(C_TooltipInfo.GetHyperlink(item:GetItemLink()))
    end
    local itemLevel = type(itemLevelOverride) == "number" and itemLevelOverride or item:GetCurrentItemLevel() or 0
    local _, _, _, equipLoc, _, itemClass, itemSubClass = C_Item.GetItemInfoInstant(item:GetItemID())
    ns.ForEquippedItems(equipLoc, function(equippedItem, slot)
        -- This *isn't* async, for flow reasons, so if the equipped items
        -- aren't yet cached the item might get incorrectly flagged as an
        -- upgrade.
        if equippedItem:IsItemEmpty() and slot == SLOT_OFFHAND then
            local mainhand = GetInventoryItemID("player", SLOT_MAINHAND)
            if mainhand then
                local invtype = select(4, C_Item.GetItemInfoInstant(mainhand))
                if invtype == "INVTYPE_2HWEAPON" then
                    return
                end
            end
        end
        if not equippedItem:IsItemDataCached() then
            -- don't claim an upgrade if we don't know
            return
        end
        -- fallbacks for the item levels; saw complaints of this erroring during initial login for people using Bagnon and AdiBags
        local equippedItemLevel = equippedItem:GetCurrentItemLevel() or 0
        if equippedItem:IsItemEmpty() or equippedItemLevel < itemLevel then
            isUpgrade = true
            local minLevel = select(5, C_Item.GetItemInfo(item:GetItemLink() or item:GetItemID()))
            if minLevel and minLevel > UnitLevel("player") then
                -- not equipable yet
            end
        end
    end)
    return isUpgrade, isUpgrade and not appropriate
end
ns.ItemIsUpgrade = ItemIsUpgrade

local function UpgradeIsUsableNow(details)
    if details.upgradeLater then return false end
    local minLevel = details.link and select(5, C_Item.GetItemInfo(details.link))
    return not (minLevel and minLevel > UnitLevel("player"))
end

-- Only works for items the player holds
local function DurabilityFromLocation(location)
    if location:IsEquipmentSlot() then
        return GetInventoryItemDurability(location:GetEquipmentSlot())
    elseif location:IsBagAndSlot() then
        return C_Container.GetContainerItemDurability(location:GetBagAndSlot())
    end
end

-- TODO: this is a good candidate for caching results...
local function DetailsFromItemInstant(item, itemLevelOverride)
    if not item or item:IsItemEmpty() then return {} end
    -- print("DetailsFromItem", item:GetItemLink())
    if itemLevelOverride == true and _G.C_TooltipInfo and item:GetItemLink() then
        itemLevelOverride = ItemLevelFromTooltip(C_TooltipInfo.GetHyperlink(item:GetItemLink()))
    end
    local itemLevel = type(itemLevelOverride) == "number" and itemLevelOverride or item:GetCurrentItemLevel() or 0
    local quality = item:GetItemQuality()
    local itemLink = item:GetItemLink()
    if itemLink and itemLink:match("battlepet:") then
        -- special case for caged battle pets
        local _, speciesID, level, breedQuality = ns.GetLinkValues(itemLink)
        if speciesID and level and breedQuality then
            itemLevel = tonumber(level)
            quality = tonumber(breedQuality)
        end
    end
    return {
        level = itemLevel,
        quality = quality,
        link = itemLink,
    }
end
ns.DetailsFromItemInstant = DetailsFromItemInstant

local function DetailsFromItem(item, itemLevelOverride)
    if not item or item:IsItemEmpty() then return {} end
    local details = DetailsFromItemInstant(item, itemLevelOverride)
    details.missingGems = ns.ItemHasEmptySlots(details.link)
    details.missingEnchants = ns.ItemIsMissingEnchants(details.link)
    details.upgrade, details.upgradeLater = ItemIsUpgrade(item)

    if C_Item.IsItemBindToAccountUntilEquip and details.link then
        -- 11.0.2 adds this, which works on any item:
        details.warboundUntilEquip = C_Item.IsItemBindToAccountUntilEquip(details.link)
    end
    if item:IsItemInPlayersControl() then
        local itemLocation = item:GetItemLocation()
        details.location = itemLocation
        details.durability, details.maxDurability = DurabilityFromLocation(itemLocation)
        -- this only works on items in our control:
        details.warboundUntilEquip = C_Item.IsBoundToAccountUntilEquip and C_Item.IsBoundToAccountUntilEquip(itemLocation)
        details.bound = C_Item.IsBound(itemLocation)
        if details.bound then
            -- As of 11.0.0 blizzard has created Enum.ItemBind entries for
            -- warbound, but never uses them. Zepto worked out that we can
            -- use "can I put it in the warbank?" as a proxy to distinguish,
            -- even when we're not at the bank.
            -- TODO: occasionally check whether the bindTypes start getting
            -- returned via `select (14, C_Item.GetItemInfo(details.link)) == 7/8/9`
            details.warbound = C_Bank and C_Bank.IsItemAllowedInBankType and C_Bank.IsItemAllowedInBankType(Enum.BankType.Account, itemLocation)
        end
    end

    return details
end
ns.DetailsFromItem = DetailsFromItem

local function CreateDurabilityBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture([[Interface\Buttons\WHITE8X8]])
    bar:SetMinMaxValues(0, 1)
    bar.background = bar:CreateTexture(nil, "BACKGROUND")
    bar.background:SetAllPoints()
    bar.background:SetColorTexture(0, 0, 0, 0.6)
    bar:Hide()
    return bar
end
local function ShouldShowDurability(details)
    if not (details.durability and details.maxDurability and details.maxDurability > 0) then
        return false
    end
    return details.durability / details.maxDurability * 100 < db.durabilitybelow
end
local function SetDurabilityBarValue(bar, details)
    local fraction = details.durability / details.maxDurability
    bar:SetValue(fraction)
    -- green when full, yellow at half, red when broken
    if fraction > 0.5 then
        bar:SetStatusBarColor((1 - fraction) * 2, 1, 0)
    else
        bar:SetStatusBarColor(1, fraction * 2, 0)
    end
end

ns.frames = {} -- TODO: should I make this a FramePool now?
local function PrepareItemButton(button, variant)
    if not button.simpleilvl then
        local overlayFrame = CreateFrame("FRAME", nil, button)
        overlayFrame:SetAllPoints()
        button.simpleilvloverlay = overlayFrame

        button.simpleilvl = overlayFrame:CreateFontString(nil, "OVERLAY")
        button.simpleilvl:Hide()

        button.simpleilvlup = overlayFrame:CreateTexture(nil, "OVERLAY")
        button.simpleilvlup:SetSize(10, 10)
        button.simpleilvlup:SetAtlas(ns.upgradeAtlas)
        button.simpleilvlup:Hide()

        button.simpleilvlmissing = overlayFrame:CreateFontString(nil, "OVERLAY")
        button.simpleilvlmissing:Hide()

        button.simpleilvlbound = overlayFrame:CreateTexture(nil, "OVERLAY")
        button.simpleilvlbound:SetSize(10, 10)
        button.simpleilvlbound:SetAtlas(ns.soulboundAtlas) -- Soulbind-32x32
        button.simpleilvlbound:Hide()

        button.simpleilvldurability = CreateDurabilityBar(overlayFrame)

        ns.frames[button] = overlayFrame
    end
    button.simpleilvloverlay.variant = variant or button.simpleilvloverlay.variant
    variant = button.simpleilvloverlay.variant

    -- A child frame draws over its parent's regions, so drop the bar a level to keep the icons on top
    button.simpleilvloverlay:SetFrameLevel(button:GetFrameLevel() + 2)
    button.simpleilvldurability:SetFrameLevel(button:GetFrameLevel() + 1)

    -- Apply appearance config:
    button.simpleilvl:ClearAllPoints()
    local position, positionOffsets = db.position, ns.PositionOffsets[db.position]
    if ((variant == "character" and db.character_inset) or (variant == "inspect" and db.inspect_inset)) and ns.CharacterButtonInsetPositions[button:GetName()] then
        local point, relativePoint, x, y = unpack(ns.CharacterButtonInsetPositions[button:GetName()])
        button.simpleilvl:SetPoint(point, button.simpleilvloverlay, relativePoint, x, y)
    else
        button.simpleilvl:SetPoint(db.position, unpack(ns.PositionOffsets[db.position]))
    end
    button.simpleilvl:SetFontObject(ns.Fonts[db.font] or NumberFontNormal)
    -- button.simpleilvl:SetJustifyH('RIGHT')

    button.simpleilvlup:ClearAllPoints()
    button.simpleilvlup:SetPoint(db.positionup, unpack(ns.PositionOffsets[db.positionup]))
    button.simpleilvlup:SetScale(db.scaleup)

    button.simpleilvlmissing:ClearAllPoints()
    button.simpleilvlmissing:SetPoint(db.positionmissing, unpack(ns.PositionOffsets[db.positionmissing]))
    button.simpleilvlmissing:SetFont([[Fonts\ARIALN.TTF]], 11, "OUTLINE,MONOCHROME")

    button.simpleilvlbound:ClearAllPoints()
    button.simpleilvlbound:SetPoint(db.positionbound, unpack(ns.PositionOffsets[db.positionbound]))
    button.simpleilvlbound:SetScale(db.scalebound)

    local bar = button.simpleilvldurability
    local anchor = ns.DurabilityBarAnchors[db.positiondurability] or ns.DurabilityBarAnchors.BOTTOM
    bar:ClearAllPoints()
    bar:SetPoint(anchor[1], anchor[2], anchor[3])
    bar:SetPoint(anchor[4], anchor[5], anchor[6])
    if db.positiondurability == "LEFT" or db.positiondurability == "RIGHT" then
        bar:SetOrientation("VERTICAL")
        bar:SetWidth(3)
    else
        bar:SetOrientation("HORIZONTAL")
        bar:SetHeight(3)
    end
end
ns.PrepareItemButton = PrepareItemButton

local blank = {}
local function CleanButton(button, suppress)
    suppress = suppress or blank
    if button.simpleilvl and not suppress.level then button.simpleilvl:Hide() end
    if button.simpleilvlup and not suppress.upgrade then button.simpleilvlup:Hide() end
    if button.simpleilvlmissing and not suppress.missing then button.simpleilvlmissing:Hide() end
    if button.simpleilvlbound and not suppress.bound then button.simpleilvlbound:Hide() end
    if button.simpleilvldurability and not suppress.durability then
        button.simpleilvldurability:Hide()
        -- or a durability change could show the bar on a reused button
        button.simpleilvldurability.location = nil
    end
end
ns.CleanButton = CleanButton

function ns.RefreshOverlayFrames()
    for button in pairs(ns.frames) do
        PrepareItemButton(button)
    end
end

local function AddLevelToButton(button, details)
    if not (db.itemlevel and details.level) then
        return button.simpleilvl:Hide()
    end
    local r, g, b = C_Item.GetItemQualityColor(db.color and details.quality or 1)
    button.simpleilvl:SetText(details.level or '?')
    button.simpleilvl:SetTextColor(r, g, b)
    button.simpleilvl:Show()
end
local function AddUpgradeToButton(button, details)
    if not (db.upgrades and details.upgrade) then
        return button.simpleilvlup:Hide()
    end
    if UpgradeIsUsableNow(details) then
        button.simpleilvlup:SetVertexColor(1, 1, 1)
    else
        button.simpleilvlup:SetVertexColor(1, 0, 0)
    end
    button.simpleilvlup:Show()
end
local function AddMissingToButton(button, details)
    local missingGems = db.missinggems and details.missingGems
    local missingEnchants =  db.missingenchants and details.missingEnchants
    button.simpleilvlmissing:SetFormattedText("%s%s", missingGems and ns.gemString or "", missingEnchants and ns.enchantString or "")
    button.simpleilvlmissing:Show()
end

local function ColorFrameByBinding(frame, details)
    -- returns bool, whether is bound in some way
    if details.bound then
        if details.warbound then
            frame:SetVertexColor(0.5, 1, 0) -- green
        else
            frame:SetVertexColor(1, 1, 1) -- blue
        end
        return true
    elseif details.warboundUntilEquip then
        -- once you equip it the label changes to soulbound, but this property remains
        frame:SetVertexColor(1, 0.5, 1) -- pale purple
        return true
    end
    return false
end
local function AddBoundToButton(button, details)
    if not db.bound then
        return button.simpleilvlbound and button.simpleilvlbound:Hide()
    end
    if ColorFrameByBinding(button.simpleilvlbound, details) then
        button.simpleilvlbound:Show()
    end
end
local function AddDurabilityToButton(button, details)
    local bar = button.simpleilvldurability
    bar.location = details.maxDurability and details.location
    if not (db.durability and ShouldShowDurability(details)) then
        return bar:Hide()
    end
    SetDurabilityBarValue(bar, details)
    bar:Show()
end
local function ShouldShowOnItem(item)
    local quality = item:GetItemQuality() or -1
    if quality < db.quality then
        return false
    end
    local _, _, _, equipLoc, _, itemClass, itemSubClass = C_Item.GetItemInfoInstant(item:GetItemID())
    if (
        itemClass == Enum.ItemClass.Weapon or
        itemClass == Enum.ItemClass.Armor or
        itemClass == Enum.ItemClass.Profession or
        (itemClass == Enum.ItemClass.Gem and itemSubClass == Enum.ItemGemSubclass.Artifactrelic)
    ) then
        return db.equipment
    end
    if item:GetItemID() == 82800 then
        -- Pet Cage
        return db.battlepets
    end
    if select(17, C_Item.GetItemInfo(item:GetItemID())) then
        return db.reagents
    end
    return db.misc
end
local function UpdateButtonFromItem(button, item, variant, suppress, extradetails)
    if not item or item:IsItemEmpty() then
        return
    end
    suppress = suppress or blank
    item:ContinueOnItemLoad(function()
        if not ShouldShowOnItem(item) then return end
        PrepareItemButton(button, variant)
        local details = DetailsFromItem(item, extradetails and extradetails.level)
        if extradetails then
            MergeTable(details, extradetails)
            if extradetails.level then
                details.upgrade, details.upgradeLater = ItemIsUpgrade(item, extradetails.level)
            end
        end
        if not suppress.level then AddLevelToButton(button, details) end
        if not suppress.upgrade then AddUpgradeToButton(button, details) end
        if not suppress.bound then AddBoundToButton(button, details) end
        if not suppress.durability then AddDurabilityToButton(button, details) end
        if (variant == "character" or variant == "inspect" or not db.missingcharacter) then
            -- if item.itemID then print("Skipping missing on", item:GetItemLink()) end
            if not (suppress.missing or item.itemID) then
                -- If an item was built from just an itemID it cannot know this
                -- (And in the inspect case, it's going to get refreshed shortly)
                AddMissingToButton(button, details)
            end
        end
    end)
    return true
end
ns.UpdateButtonFromItem = UpdateButtonFromItem

-- Durability changes without an item change, so the hooks above do not see it
function ns:UPDATE_INVENTORY_DURABILITY()
    if not (db and db.durability) then return end
    for button in pairs(ns.frames) do
        local location = button.simpleilvldurability.location
        if location and location:IsValid() then
            local details = {location = location}
            details.durability, details.maxDurability = DurabilityFromLocation(location)
            AddDurabilityToButton(button, details)
        end
    end
end
ns:RegisterEvent("UPDATE_INVENTORY_DURABILITY")

-- One per frame: a container keeps only its latest callback, so sharing one
-- would drop the other frame's result
local continuableContainers = {}
local function AddAverageLevelToFontString(unit, fontstring)
    if not fontstring then return end
    fontstring:Hide()
    local key = unit == "player" and "character" or "inspect"
    local continuableContainer = continuableContainers[key]
    if continuableContainer then
        continuableContainer:Cancel()
    else
        continuableContainer = ContinuableContainer:Create()
        continuableContainers[key] = continuableContainer
    end
    if not db[key .. "avg"] then -- characteravg / inspectavg
        return
    end
    local mainhandEquipLoc, offhandEquipLoc
    local items = {}
    for slotID = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
        -- shirt and tabard don't count
        if slotID ~= INVSLOT_BODY and slotID ~= INVSLOT_TABARD then
            local item = ItemFromUnitSlot(unit, slotID)
            if item and not item:IsItemEmpty() then
                continuableContainer:AddContinuable(item)
                items[slotID] = item
                -- slot bookkeeping
                local equipLoc = select(4, C_Item.GetItemInfoInstant(item:GetItemLink() or item:GetItemID()))
                if slotID == INVSLOT_MAINHAND then mainhandEquipLoc = equipLoc end
                if slotID == INVSLOT_OFFHAND then offhandEquipLoc = equipLoc end
            end
        end
    end
    local numSlots
    if mainhandEquipLoc and offhandEquipLoc then
        numSlots = 16
    else
        -- comparing a secret errors, so treat an unknown class or spec as not fury
        local class = select(2, UnitClass(unit))
        local isFuryWarrior = not issecretvalue(class) and class == "WARRIOR"
        if unit == "player" then
            isFuryWarrior = isFuryWarrior and IsSpellKnown(46917) -- knows titan's grip
        else
            local spec = GetInspectSpecialization and GetInspectSpecialization(unit)
            isFuryWarrior = isFuryWarrior and not issecretvalue(spec) and spec == 72
        end
        -- unit is holding a one-handed weapon, a main-handed weapon, or a 2h weapon while Fury: 16 slots
        -- otherwise 15 slots
        local equippedLocation = mainhandEquipLoc or offhandEquipLoc
        numSlots = (
            equippedLocation == "INVTYPE_WEAPON" or
            equippedLocation == "INVTYPE_WEAPONMAINHAND" or
            (equippedLocation == "INVTYPE_2HWEAPON" and isFuryWarrior)
        ) and 16 or 15
    end
    -- ranged slot exists until Pandaria
    if C_PaperDollInfo.IsRangedSlotShown() then
        numSlots = numSlots + 1
    end
    -- if UnitHasRelicSlot("target") then
    --     numSlots = numSlots + 1
    -- end
    continuableContainer:ContinueOnLoad(function()
        local totalLevel = 0
        for slotID, item in pairs(items) do
            local level = unit ~= "player" and ItemLevelFromTooltip(_G.C_TooltipInfo and C_TooltipInfo.GetInventoryItem(unit, slotID)) or item:GetCurrentItemLevel()
            if not level then
                -- Inspect data is incomplete, and the slot buttons will queue a refresh. A partial average would be wrong.
                return
            end
            totalLevel = totalLevel + level
            -- print("item", item:GetItemLink(), item:GetCurrentItemLevel())
        end
        -- print("total", totalLevel, "/", numSlots, "=", totalLevel / numSlots)
        fontstring:SetFormattedText(ITEM_LEVEL, totalLevel / numSlots)
        fontstring:Show()
    end)
end

local function ApplyBorderColor(button, quality)
    if quality and BAG_ITEM_QUALITY_COLORS[quality] then
        button.IconBorder:Show()
        button.IconBorder:SetVertexColor(BAG_ITEM_QUALITY_COLORS[quality].r, BAG_ITEM_QUALITY_COLORS[quality].g, BAG_ITEM_QUALITY_COLORS[quality].b)
    else
        button.IconBorder:Hide()
    end
end

if isClassicNotForever then
    hooksecurefunc("SetItemButtonQuality", function(button, quality, itemIDOrLink, suppressOverlays)
        -- base SetItemButtonQuality will have hidden IconBorder
        if not db.colorborders then return end
        ApplyBorderColor(button, quality)
    end)
end

-- Character frame:

-- The professions frame's gear slots reuse the character slot buttons. Look
-- the IDs up by name, because on classic the same numbers are bag slots.
local professionSlots = {}
for _, name in ipairs({
    "Prof0ToolSlot", "Prof0Gear0Slot", "Prof0Gear1Slot",
    "Prof1ToolSlot", "Prof1Gear0Slot", "Prof1Gear1Slot",
    "CookingToolSlot", "CookingGear0Slot",
    "FishingToolSlot", "FishingGear0Slot", "FishingGear1Slot",
}) do
    local ok, slotID = pcall(GetInventorySlotInfo, name)
    if ok and slotID then
        professionSlots[slotID] = true
    end
end

local function UpdateItemSlotButton(button, unit)
    CleanButton(button)
    local key = unit == "player" and "character" or "inspect"
    if not db[key] then
        return
    end
    local slotID = button:GetID()

    if (slotID >= INVSLOT_FIRST_EQUIPPED and slotID <= INVSLOT_LAST_EQUIPPED) or professionSlots[slotID] then
        local item = ItemFromUnitSlot(unit, slotID)
        UpdateButtonFromItem(button, item, key, nil, {
            level = ItemLevelFromTooltip(_G.C_TooltipInfo and C_TooltipInfo.GetInventoryItem(unit, slotID))
        })
        if db.colorborders then
            ApplyBorderColor(button, item and item:GetItemQuality())
        end
        return item
    end
end

do
    local levelUpdater = CreateFrame("Frame")
    levelUpdater:SetScript("OnUpdate", function(self)
        if not self.avglevel then
            if _G.CharacterModelFrame then
                self.avglevel = CharacterModelFrame:CreateFontString(nil, "OVERLAY")
                self.avglevel:SetPoint("BOTTOMLEFT", 5, 35)
            elseif _G.CharacterModelScene then
                self.avglevel = CharacterModelScene:CreateFontString(nil, "OVERLAY")
                self.avglevel:SetPoint("BOTTOM", 0, isForever and 8 or 20)
            end
            if self.avglevel then
                self.avglevel:SetFontObject(NumberFontNormal) -- GameFontHighlightSmall isn't bad
            end
        end
        AddAverageLevelToFontString("player", self.avglevel)
        self:Hide()
    end)
    levelUpdater:Hide()

    hooksecurefunc("PaperDollItemSlotButton_Update", function(button)
        UpdateItemSlotButton(button, "player")
        levelUpdater:Show()
    end)
end

-- and the inspect frame
ns:RegisterAddonHook("Blizzard_InspectUI", function()
    -- Forever moved this onto InspectPaperDollFrameMixin
    local function UpdateButtons()
        if InspectPaperDollFrame.UpdateButtons then
            InspectPaperDollFrame:UpdateButtons()
        else
            InspectPaperDollFrame_UpdateButtons()
        end
    end
    local refresh = CreateFrame("Frame")
    refresh.elapsed = 0
    refresh:SetScript("OnUpdate", function(self, elapsed)
        self.elapsed = self.elapsed + elapsed
        if self.elapsed > 1.5 then
            self.elapsed = 0
            self:Hide()
            if InspectFrame.unit then
                -- Classic Era Anniversary specifically seems to trigger this with timings that cause an error here
                UpdateButtons()
            end
        end
    end)

    hooksecurefunc("InspectPaperDollItemSlotButton_Update", function(button)
        local item = UpdateItemSlotButton(button, InspectFrame.unit or "target")
        if item and item.itemID then
            -- the data was incompletely available, so queue a repeat
            refresh:Show()
        end
        -- print("updating button", button:GetName(), item and not item.itemLink and "incomplete" or item.itemLink or "X")
    end)
    local avglevel
    local function OnUpdateButtons()
        if not avglevel then
            avglevel = InspectModelFrame:CreateFontString(nil, "OVERLAY")
            avglevel:SetFontObject(NumberFontNormal)
            -- Classic used to have a different structure, but 1.15.9 unified it
            avglevel:SetPoint("BOTTOM", 0, isForever and 24 or 20)
        end
        AddAverageLevelToFontString(InspectFrame.unit or "target", avglevel)
    end
    if InspectPaperDollFrame.UpdateButtons then
        hooksecurefunc(InspectPaperDollFrame, "UpdateButtons", OnUpdateButtons)
    else
        hooksecurefunc("InspectPaperDollFrame_UpdateButtons", OnUpdateButtons)
    end
end)

-- Equipment flyout in character frame

if _G.EquipmentFlyout_DisplayButton then
    local function ItemFromEquipmentFlyoutDisplayButton(button)
        local flyoutSettings = EquipmentFlyoutFrame.button:GetParent().flyoutSettings
        if flyoutSettings.useItemLocation then
            local itemLocation = button:GetItemLocation()
            if itemLocation then
                return Item:CreateFromItemLocation(itemLocation)
            end
        else
            local location = button.location
            if not location then return end
            if location >= EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION then return end
            if EquipmentManager_GetLocationData then
                -- 11.2.0
                local locationData = EquipmentManager_GetLocationData(location)
                if locationData.isBags then
                    return Item:CreateFromBagAndSlot(locationData.bag, locationData.slot)
                end
                if locationData.isPlayer then
                    return Item:CreateFromEquipmentSlot(locationData.slot)
                end
            else
                local player, bank, bags, voidStorage, slot, bag = EquipmentManager_UnpackLocation(location)
                if type(voidStorage) ~= "boolean" then
                    -- classic compatibility: no voidStorage returns, so shuffle everything down by one
                    -- returns either `player, bank, bags (true), slot, bag` or `player, bank, bags (false), location`
                    slot, bag = voidStorage, slot
                end
                if bags then
                    return Item:CreateFromBagAndSlot(bag, slot)
                end
                if not voidStorage then -- player or bank
                    return Item:CreateFromEquipmentSlot(slot)
                end
            end
            local itemID = EquipmentManager_GetItemInfoByLocation(location)
            if itemID then
                -- print("fell back to itemid", location)
                return Item:CreateFromItemID(itemID)
            end
        end
    end
    hooksecurefunc("EquipmentFlyout_UpdateItems", function()
        local flyoutSettings = EquipmentFlyoutFrame.button:GetParent().flyoutSettings
        for i, button in ipairs(EquipmentFlyoutFrame.buttons) do
            CleanButton(button)
            if db.flyout and button:IsShown() then
                local item = ItemFromEquipmentFlyoutDisplayButton(button)
                if item then
                    UpdateButtonFromItem(button, item, "character")
                end
            end
        end
    end)
end

-- Bags:

local function UpdateContainerButton(button, bag, slot)
    CleanButton(button)
    if not db.bags then
        return
    end
    slot = slot or button:GetID()
    if not (bag and slot) then
        return
    end
    local item = Item:CreateFromBagAndSlot(bag, slot or button:GetID())
    UpdateButtonFromItem(button, item, "bags")
end

if _G.ContainerFrame_Update then
    hooksecurefunc("ContainerFrame_Update", function(container)
        local bag = container:GetID()
        local name = container:GetName()
        for i = 1, container.size, 1 do
            local button = _G[name .. "Item" .. i]
            UpdateContainerButton(button, bag)
        end
    end)
else
    local update = function(frame)
        for _, itemButton in frame:EnumerateValidItems() do
            UpdateContainerButton(itemButton, itemButton:GetBagID(), itemButton:GetID())
        end
    end
    -- can't use ContainerFrameUtil_EnumerateContainerFrames because it depends on the combined bags setting
    hooksecurefunc(ContainerFrameCombinedBags, "UpdateItems", update)
    for _, frame in ipairs((ContainerFrameContainer or UIParent).ContainerFrames) do
        hooksecurefunc(frame, "UpdateItems", update)
    end
end

-- Main bank frame, bankbags are covered by containerframe above
if _G.BankFrameItemButton_Update then
    -- pre-11.2.0 bank
    hooksecurefunc("BankFrameItemButton_Update", function(button)
        if not button.isBag then
            UpdateContainerButton(button, button:GetParent():GetID())
        end
    end)
end

do
    local function hookBankPanel(panel)
        if not panel then return end
        local update = function(frame)
            local canUseBank = C_Bank.CanUseBank(frame:GetActiveBankType())
            for itemButton in frame:EnumerateValidItems() do
                if canUseBank then
                    UpdateContainerButton(itemButton, itemButton:GetBankTabID(), itemButton:GetContainerSlotID())
                else
                    CleanButton(itemButton)
                end
            end
        end
        -- Initial load and switching tabs
        hooksecurefunc(panel, "GenerateItemSlotsForSelectedTab", update)
        -- Moving items
        hooksecurefunc(panel, "RefreshAllItemsForSelectedTab", update)
    end
    hookBankPanel(_G.BankPanel) -- added in 11.2.0
    hookBankPanel(_G.AccountBankPanel) -- removed in 11.2.0
end

-- Loot

if _G.LootFrame_UpdateButton then
    -- Classic
    hooksecurefunc("LootFrame_UpdateButton", function(index)
        local button = _G["LootButton"..index]
        if not button then return end
        CleanButton(button)
        if not db.loot then return end
        -- ns.Debug("LootFrame_UpdateButton", button:IsEnabled(), button.slot, button.slot and GetLootSlotLink(button.slot))
        if button:IsEnabled() and button.slot then
            local link = GetLootSlotLink(button.slot)
            if link then
                UpdateButtonFromItem(button, Item:CreateFromItemLink(link), "loot")
            end
        end
    end)
else
    -- Dragonflight
    local function handleSlot(frame)
        if not frame.Item then return end
        CleanButton(frame.Item)
        if not db.loot then return end
        local data = frame:GetElementData()
        if not (data and data.slotIndex) then return end
        local link = GetLootSlotLink(data.slotIndex)
        if link then
            UpdateButtonFromItem(frame.Item, Item:CreateFromItemLink(link), "loot", nil, {
            -- GetLootSlotLink doesn't give a link for the scaled item you'll
            -- actually loot. As such, we can fall back on tooltip scanning to
            -- extract the real level. This is only going to work on
            -- weapons/armor, but conveniently that's the things that get scaled!
                level = ItemLevelFromTooltip(_G.C_TooltipInfo and C_TooltipInfo.GetLootItem(data.slotIndex)),
            })
        end
    end
    LootFrame.ScrollBox:RegisterCallback("OnUpdate", function(...)
        LootFrame.ScrollBox:ForEachFrame(handleSlot)
    end)
end

-- Tooltip

local OnTooltipSetItem = function(self)
    if not db.tooltip then return end
    local item
    if self.GetItem then
        local _, itemLink =  self:GetItem()
        if not itemLink then return end
        item = Item:CreateFromItemLink(itemLink)
    elseif self.GetPrimaryTooltipData then
        local data = self:GetPrimaryTooltipData()
        if data and data.guid and data.type == Enum.TooltipDataType.Item then
            item = Item:CreateFromItemGUID(data.guid)
        end
    end
    if not item or item:IsItemEmpty() then return end
    item:ContinueOnItemLoad(function()
        self:AddLine(ITEM_LEVEL:format(item:GetCurrentItemLevel()))
    end)
end
if _G.C_TooltipInfo then
    -- Cata-classic has TooltipDataProcessor, but doesn't actually use the new tooltips
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnTooltipSetItem)
else
    GameTooltip:HookScript("OnTooltipSetItem", OnTooltipSetItem)
    ItemRefTooltip:HookScript("OnTooltipSetItem", OnTooltipSetItem)
    -- This is mostly world quest rewards:
    if GameTooltip.ItemTooltip then
        GameTooltip.ItemTooltip.Tooltip:HookScript("OnTooltipSetItem", OnTooltipSetItem)
    end
end

-- Void Storage

ns:RegisterAddonHook("Blizzard_VoidStorageUI", function()
    local VOID_STORAGE_MAX = 80
    hooksecurefunc("VoidStorage_ItemsUpdate", function(doStorage, doContents)
        if not doContents then return end
        for i = 1, VOID_STORAGE_MAX do
            local itemID, textureName, locked, recentDeposit, isFiltered, quality = GetVoidItemInfo(VoidStorageFrame.page, i)
            local button = _G["VoidStorageStorageButton"..i]
            CleanButton(button)
            if itemID and db.bags then
                local link = GetVoidItemHyperlinkString(((VoidStorageFrame.page - 1) * VOID_STORAGE_MAX) + i)
                if link then
                    local item = Item:CreateFromItemLink(link)
                    UpdateButtonFromItem(button, item, "bags")
                end
            end
        end
    end)
end)

-- Guild Bank

ns:RegisterAddonHook("Blizzard_GuildBankUI", function()
    hooksecurefunc(GuildBankFrame, "Update", function(self)
        if self.mode ~= "bank" then return end
        local tab = GetCurrentGuildBankTab()
        for _, column in ipairs(self.Columns) do
            for _, button in ipairs(column.Buttons) do
                CleanButton(button)
                local link = db.bags and GetGuildBankItemLink(tab, button:GetID())
                if link then
                    local item = Item:CreateFromItemLink(link)
                    UpdateButtonFromItem(button, item, "bags")
                end
            end
        end
    end)
end)

-- Inventorian
ns:RegisterAddonHook("Inventorian", function()
    local inv = LibStub("AceAddon-3.0", true):GetAddon("Inventorian", true)
    local function ToIndex(bag, slot) -- copied from inside Inventorian
        return (bag < 0 and bag * 100 - slot) or (bag * 100 + slot)
    end
    local function invContainerUpdateSlot(self, bag, slot)
        local button = self.items[ToIndex(bag, slot)]
        if not button then return end
        if button:IsCached() then
            CleanButton(button)
            if not db.bags then return end
            local item
            local icon, count, locked, quality, readable, lootable, link, noValue, itemID, isBound = button:GetInfo()
            if link then
                item = Item:CreateFromItemLink(link)
            elseif itemID then
                item = Item:CreateFromItemID(itemID)
            end
            UpdateButtonFromItem(button, item, "bags")
        else
            UpdateContainerButton(button, bag, slot)
        end
    end
    local function hookInventorian()
        hooksecurefunc(inv.bag.itemContainer, "UpdateSlot", invContainerUpdateSlot)
        hooksecurefunc(inv.bank.itemContainer, "UpdateSlot", invContainerUpdateSlot)
    end
    if inv.bag then
        hookInventorian()
    else
        hooksecurefunc(inv, "OnEnable", function()
            hookInventorian()
        end)
    end
end)

--Baggins:
ns:RegisterAddonHook("Baggins", function()
    hooksecurefunc(Baggins, "UpdateItemButton", function(baggins, bagframe, button, bag, slot)
        UpdateContainerButton(button, bag)
    end)
end)

--Bagnon:
do
    local function bagbrother_button(button)
        CleanButton(button)
        if not db.bags then
            return
        end
        local bag = button:GetBag()
        if type(bag) ~= "number" or button:GetClassName() ~= "BagnonContainerItem" then
            local info = button:GetInfo()
            if info and info.hyperlink then
                local item = Item:CreateFromItemLink(info.hyperlink)
                UpdateButtonFromItem(button, item, "bags")
            end
            return
        end
        UpdateContainerButton(button, bag)
    end
    ns:RegisterAddonHook("Bagnon", function()
        hooksecurefunc(Bagnon.Item, "Update", bagbrother_button)
    end)

    --Bagnonium (exactly same internals as Bagnon):
    ns:RegisterAddonHook("Bagnonium", function()
        hooksecurefunc(Bagnonium.Item, "Update", bagbrother_button)
    end)

    --Combuctor (exactly same internals as Bagnon):
    ns:RegisterAddonHook("Combuctor", function()
        hooksecurefunc(Combuctor.Item, "Update", bagbrother_button)
    end)
end

--LiteBag:
ns:RegisterAddonHook("LiteBag", function()
    _G.LiteBag_RegisterHook('LiteBagItemButton_Update', function(frame)
        local bag = frame:GetParent():GetID()
        UpdateContainerButton(frame, bag)
    end)
end)

-- Baganator
ns:RegisterAddonHook("Baganator", function()
    local function textInit(itemButton)
        local text = itemButton:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        text.sizeFont = true
        return text
    end
    -- Note to self: Baganator API update function returns are tri-state:
    -- true: something to show
    -- false: nothing to show
    -- nil: call this again soon (probably because of item-caching)
    -- Baganator shows only the first visible widget in a corner, so go last
    -- to not hide what the user already put there
    local LAST = math.huge
    local function onUpdate(callback)
        return function(cornerFrame, details)
            if not (db.bags and details.itemLink) then return false end
            local button = cornerFrame:GetParent():GetParent()
            local item
            -- If we have a container-item, we should use that because it's needed for soulbound detection
            local bag, slot = button:GetParent():GetID(), button:GetID()
            -- print("SetItemDetails", details.itemLink, bag, slot)
            local fromBagslot = bag and slot and slot ~= 0
            if fromBagslot then
                item = Item:CreateFromBagAndSlot(bag, slot)
            elseif details.itemLink then
                item = Item:CreateFromItemLink(details.itemLink)
            end
            if not item then return false end -- no item, go away
            if not item:IsItemDataCached() then return nil end -- item isn't cached, come back in a second
            if not ShouldShowOnItem(item) then return false end
            local data = DetailsFromItem(item, not fromBagslot) -- if not from bagslot, forcibly acquire the level from the tooltip
            return callback(cornerFrame, item, data, details)
        end
    end
    Baganator.API.RegisterCornerWidget("sIlvl: Item Level", "simpleitemlevel-ilvl",
        onUpdate(function(cornerFrame, item, data, details)
            cornerFrame:SetText(data.level)
            if db.color and data.quality then
                local r, g, b = C_Item.GetItemQualityColor(data.quality)
                cornerFrame:SetTextColor(r, g, b)
            else
                cornerFrame:SetTextColor(1, 1, 1)
            end
            return true
        end),
        textInit, {corner = "top_right", priority = LAST}
    )
    Baganator.API.RegisterCornerWidget("sIlvl: Upgrade", "simpleitemlevel-upgrade",
        onUpdate(function(cornerFrame, item, data, details)
            if data.upgrade then
                if UpgradeIsUsableNow(data) then
                    cornerFrame:SetVertexColor(1, 1, 1)
                else
                    cornerFrame:SetVertexColor(1, 0, 0)
                end
                return true
            end
            return false
        end),
        function (itemButton)
            local texture = itemButton:CreateTexture(nil, "ARTWORK")
            texture:SetAtlas(ns.upgradeAtlas)
            texture:SetSize(11, 11)
            return texture
        end,
        {corner = "top_left", priority = 1}
    )
    Baganator.API.RegisterCornerWidget("sIlvl: Soulbound", "simpleitemlevel-bound",
        onUpdate(function(cornerFrame, item, data, details)
            return ColorFrameByBinding(cornerFrame, data)
        end),
        function (itemButton)
            local texture = itemButton:CreateTexture(nil, "ARTWORK")
            texture:SetAtlas(ns.soulboundAtlas)
            texture:SetSize(12, 12)
            return texture
        end, {corner = "bottom_left", priority = LAST}
    )
    Baganator.API.RegisterCornerWidget("sIlvl: Missing", "simpleitemlevel-missing",
        onUpdate(function(cornerFrame, item, data, details)
            if db.missingcharacter then return false end
            local missingGems = db.missinggems and data.missingGems
            local missingEnchants = db.missingenchants and data.missingEnchants
            if missingGems or missingEnchants then
                cornerFrame:SetFormattedText("%s%s", missingGems and ns.gemString or "", missingEnchants and ns.enchantString or "")
                return true
            end
            return false
        end),
        textInit, {corner = "bottom_right", priority = LAST}
    )
    Baganator.API.RegisterCornerWidget("sIlvl: Durability", "simpleitemlevel-durability",
        onUpdate(function(cornerFrame, item, data, details)
            if not ShouldShowDurability(data) then return false end
            SetDurabilityBarValue(cornerFrame, data)
            return true
        end),
        function (itemButton)
            local bar = CreateDurabilityBar(itemButton)
            bar:SetOrientation("VERTICAL")
            bar:SetSize(3, 14)
            return bar
        end
    )
end)

-- helper

do
    local EquipLocToSlot1 = {
        INVTYPE_HEAD = 1,
        INVTYPE_NECK = 2,
        INVTYPE_SHOULDER = 3,
        INVTYPE_BODY = 4,
        INVTYPE_CHEST = 5,
        INVTYPE_ROBE = 5,
        INVTYPE_WAIST = 6,
        INVTYPE_LEGS = 7,
        INVTYPE_FEET = 8,
        INVTYPE_WRIST = 9,
        INVTYPE_HAND = 10,
        INVTYPE_FINGER = 11,
        INVTYPE_TRINKET = 13,
        INVTYPE_CLOAK = 15,
        INVTYPE_WEAPON = 16,
        INVTYPE_SHIELD = 17,
        INVTYPE_2HWEAPON = 16,
        INVTYPE_WEAPONMAINHAND = 16,
        INVTYPE_RANGED = 16,
        INVTYPE_RANGEDRIGHT = 16,
        INVTYPE_WEAPONOFFHAND = 17,
        INVTYPE_HOLDABLE = 17,
        INVTYPE_TABARD = 19,
    }
    local EquipLocToSlot2 = {
        INVTYPE_FINGER = 12,
        INVTYPE_TRINKET = 14,
        INVTYPE_WEAPON = 17,
    }
    if C_PaperDollInfo.IsRangedSlotShown() then
        -- ranged slot exists until Pandaria
        EquipLocToSlot1.INVTYPE_RANGED = INVSLOT_RANGED
        EquipLocToSlot1.INVTYPE_RANGEDRIGHT = INVSLOT_RANGED
        EquipLocToSlot1.INVTYPE_THROWN = INVSLOT_RANGED
        EquipLocToSlot1.INVTYPE_RELIC = INVSLOT_RANGED
    end
    local ForEquippedItem = function(slot, callback)
        if not slot then
            return
        end
        local item = Item:CreateFromEquipmentSlot(slot)
        return callback(item, slot)
    end
    ns.ForEquippedItems = function(equipLoc, callback)
        ForEquippedItem(EquipLocToSlot1[equipLoc], callback)
        if equipLoc == "INVTYPE_WEAPON" and not CanDualWield() then return end
        ForEquippedItem(EquipLocToSlot2[equipLoc], callback)
    end
end

ns.CacheEquippedItems = function()
    for slotID = INVSLOT_FIRST_EQUIPPED, INVSLOT_LAST_EQUIPPED do
        local itemID = GetInventoryItemID("player", slotID)
        if itemID then
            C_Item.RequestLoadItemDataByID(itemID)
        end
    end
end

do
    -- could arguably also do TooltipDataProcessor.AddLinePostCall(Enum.TooltipDataLineType.GemSocket, ...)
    local GetItemStats = C_Item and C_Item.GetItemStats or _G.GetItemStats
    function ns.ItemHasEmptySlots(itemLink)
        if not itemLink then return end
        local stats = GetItemStats(itemLink)
        if not stats then return false end -- caged battle pets, mostly
        local slots = 0
        for label, stat in pairs(stats) do
            if label:match("EMPTY_SOCKET_") then
                slots = slots + 1
            end
        end
        if slots == 0 then return false end
        local gem1, gem2, gem3, gem4 = select(4, ns.GetLinkValues(itemLink))
        local gems = (gem1 ~= "" and 1 or 0) + (gem2 ~= "" and 1 or 0) + (gem3 ~= "" and 1 or 0) + (gem4 ~= "" and 1 or 0)
        return slots > gems
    end
    -- Enchanting reports a skill line per expansion, and older clients report
    -- the base one, so accept any of them
    local ENCHANTING_SKILL_LINES = {
        [333] = true, -- base
        [2494] = true, -- Classic
        [2493] = true, -- Burning Crusade
        [2492] = true, -- Wrath
        [2491] = true, -- Cataclysm
        [2489] = true, -- Mists
    }
    local function IsEnchanting(index)
        return index and ENCHANTING_SKILL_LINES[select(7, GetProfessionInfo(index))] or false
    end
    local function PlayerIsEnchanter()
        local prof1, prof2 = GetProfessions()
        return IsEnchanting(prof1) or IsEnchanting(prof2)
    end
    -- Groups that have always moved together
    local WEAPONS = {
        "INVTYPE_WEAPON", "INVTYPE_2HWEAPON", "INVTYPE_WEAPONMAINHAND",
        "INVTYPE_WEAPONOFFHAND", "INVTYPE_RANGED", "INVTYPE_RANGEDRIGHT",
    }
    local BODY = {"INVTYPE_CHEST", "INVTYPE_ROBE", "INVTYPE_LEGS", "INVTYPE_FEET"}
    -- armor that took enchants throughout the classic expansions
    local OLD_ARMOR = {
        "INVTYPE_WRIST", "INVTYPE_HAND", "INVTYPE_CLOAK", "INVTYPE_SHIELD",
        "INVTYPE_HOLDABLE",
    }
    local function Slots(...)
        local set = {}
        local function add(item)
            if type(item) == "table" then
                for _, sub in ipairs(item) do add(sub) end
            else
                set[item] = true
            end
        end
        for i = 1, select("#", ...) do add((select(i, ...))) end
        return set
    end
    -- One row per expansion, because Classic keeps rolling forward through them
    -- and retail is simply the newest of them. A new expansion needs a row here,
    -- on either flavour. Head enchants ran until Mists and came back in Midnight,
    -- rings arrived in Burning Crusade and were enchanter-only until Cataclysm.
    local expansions = {
        [LE_EXPANSION_CLASSIC] = {
            slots = Slots(WEAPONS, BODY, OLD_ARMOR, "INVTYPE_HEAD", "INVTYPE_SHOULDER"),
        },
        [LE_EXPANSION_BURNING_CRUSADE] = {
            ringsNeedEnchanter = true,
            slots = Slots(WEAPONS, BODY, OLD_ARMOR, "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_FINGER"),
        },
        [LE_EXPANSION_WRATH_OF_THE_LICH_KING] = {
            ringsNeedEnchanter = true,
            slots = Slots(WEAPONS, BODY, OLD_ARMOR, "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_FINGER"),
        },
        [LE_EXPANSION_CATACLYSM] = {
            ringsNeedEnchanter = true,
            slots = Slots(WEAPONS, BODY, OLD_ARMOR, "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_FINGER"),
        },
        [LE_EXPANSION_MISTS_OF_PANDARIA] = {
            ringsNeedEnchanter = true,
            slots = Slots(WEAPONS, BODY, OLD_ARMOR, "INVTYPE_SHOULDER", "INVTYPE_FINGER"),
        },
        [LE_EXPANSION_MIDNIGHT or math.huge] = {
            slots = Slots(WEAPONS, BODY, "INVTYPE_HEAD", "INVTYPE_SHOULDER",
                "INVTYPE_FINGER", "INVTYPE_PROFESSION_TOOL"),
        },
    }
    local current = expansions[LE_EXPANSION_LEVEL_CURRENT]
    if not current then
        -- an expansion we have no row for yet: use the newest one below it
        local newest = -1
        for expansion in pairs(expansions) do
            if expansion <= LE_EXPANSION_LEVEL_CURRENT and expansion > newest then
                newest = expansion
            end
        end
        if ns.DEBUG then
            ns.Print("No slot data for current expansion, fell back to", newest)
        end
        current = expansions[newest]
    end
    local enchantable = current.slots
    function ns.ItemIsMissingEnchants(itemLink)
        if not itemLink then return false end
        local equipLoc = select(4, C_Item.GetItemInfoInstant(itemLink))
        if not enchantable[equipLoc] then return false end
        -- professions aren't known yet when this file loads, so ask at call time
        if current.ringsNeedEnchanter and equipLoc == "INVTYPE_FINGER" and not PlayerIsEnchanter() then
            return false
        end
        local enchantID = select(3, ns.GetLinkValues(itemLink))
        if enchantID == "" then return true end
        return false
    end
end

ns.GetLinkValues = function(link)
    local linkType, linkOptions, displayText = LinkUtil.ExtractLink(link)
    if linkOptions then
        -- If this was given a sparse link (`item:12345`) linkOptions will be nil
        return linkType, strsplit(":", linkOptions)
    end
    return linkType
end
