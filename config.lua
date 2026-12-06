local myname, ns = ...
local myfullname = C_AddOns.GetAddOnMetadata(myname, "Title")

local L = ns.L

local isClassic = WOW_PROJECT_ID ~= WOW_PROJECT_MAINLINE

local function makeFontString(frame, label, indented)
    local text = frame:CreateFontString(nil, "OVERLAY", indented and "GameFontNormalSmall" or "GameFontNormal")
    text:SetJustifyH("LEFT")
    text:SetText(label)
    if indented then
        text:SetPoint("LEFT", frame, (15 + 37), 0) -- indent variant
    else
        text:SetPoint("LEFT", frame, 37, 0)
    end
    text:SetPoint("RIGHT", frame, "CENTER", -85, 0)

    return text
end

local function makeTitle(parent, text)
    local title = CreateFrame("Frame", nil, parent)
    title.Text = makeFontString(title, text)
    title:SetSize(280, 26)
    title:SetPoint("RIGHT", parent)
    return title
end

local function makeSlider(parent, key, label, minValue, maxValue, step, formatter, callback, indented)
    local frame = CreateFrame("Frame", nil, parent)
    -- frame:EnableMouse(true)
    frame.Slider = CreateFrame("Slider", nil, frame)
    frame.Slider:SetObeyStepOnDrag(true)
    frame.Slider:SetOrientation("HORIZONTAL")
    frame.Slider.Left = frame.Slider:CreateTexture()
    frame.Slider.Left:SetPoint("LEFT")
    frame.Slider.Right = frame.Slider:CreateTexture()
    frame.Slider.Right:SetPoint("RIGHT")
    frame.Slider.Middle = frame.Slider:CreateTexture()
    frame.Slider.Middle:SetPoint("TOPLEFT", frame.Slider.Left, "TOPRIGHT")
    frame.Slider.Middle:SetPoint("TOPRIGHT", frame.Slider.Right, "TOPLEFT")
    frame.Slider.Thumb = frame.Slider:CreateTexture()
    frame.Slider:SetThumbTexture(frame.Slider.Thumb)
    frame.Slider:SetSize(200, 19)

    frame.Slider.Left:SetAtlas("Minimal_SliderBar_Left", true)
    frame.Slider.Right:SetAtlas("Minimal_SliderBar_Right", true)
    frame.Slider.Middle:SetAtlas("_Minimal_SliderBar_Middle", true)
    frame.Slider.Thumb:SetAtlas("Minimal_SliderBar_Button", true)

    -- frame.Slider:SetPoint("TOPLEFT", frame, 19)
    -- frame.Slider:SetPoint("BOTTOMRIGHT", frame, -19)
    formatter = formatter or function(value) return string.format("%.1f", value) end
    frame.FormatValue = function(self, value)
        frame.RightText:SetText(formatter(value))
        frame.RightText:Show()
    end
    frame.Slider:SetScript("OnValueChanged", function(slider, value)
        frame:FormatValue(value)
        ns.db[key] = value
        if callback then callback(key, value) end
    end)
    frame.Slider:SetScript("OnMouseDown", function(slider)
        if slider:IsEnabled() then
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
    end)
    frame.OnStepperClicked = function(self, forward)
        local value = self.Slider:GetValue()
        if forward then
            self.Slider:SetValue(value + self.Slider:GetValueStep())
        else
            self.Slider:SetValue(value - self.Slider:GetValueStep())
        end

        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end

    frame.Back = CreateFrame("Button", nil, frame)
    frame.Back:SetSize(11, 19)
    frame.Back:SetPoint("RIGHT", frame.Slider, "LEFT", -4, 0)
    frame.Back.Background = frame.Back:CreateTexture(nil, "BACKGROUND")
    frame.Back.Background:SetPoint("CENTER")
    frame.Back:SetScript("OnClick", function() frame:OnStepperClicked(false) end)
    frame.Forward = CreateFrame("Button", nil, frame)
    frame.Forward:SetSize(11, 19)
    frame.Forward:SetPoint("LEFT", frame.Slider, "RIGHT", 4, 0)
    frame.Forward.Background = frame.Forward:CreateTexture(nil, "BACKGROUND")
    frame.Forward.Background:SetPoint("CENTER")
    frame.Forward:SetScript("OnClick", function() frame:OnStepperClicked(true) end)

    frame.Back.Background:SetAtlas("Minimal_SliderBar_Button_Left", true)
    frame.Forward.Background:SetAtlas("Minimal_SliderBar_Button_Right", true)

    frame.RightText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.RightText:SetPoint("LEFT", frame.Slider, "RIGHT", 25, 0)

    frame.Slider:SetWidth(250)
    frame.Slider:SetPoint("LEFT", frame, "CENTER", -80, 3)
    frame.Text = makeFontString(frame, label, indented)
    frame:SetSize(280, 26)

    frame:SetScript("OnShow", function(self)
        if self.initialized then return end
        local value = ns.db[key]
        local steps = (step and (maxValue - minValue) / step) or 100
        self.Slider:SetMinMaxValues(minValue, maxValue)
        self.Slider:SetValueStep((maxValue - minValue) / steps)
        self.Slider:SetValue(value)
        self:FormatValue(value)
        self.initialized = true
    end)

    frame:SetPoint("RIGHT", parent)

    return frame
end

local function makeDropdown(parent, key, label, values, callback)
    local frame = CreateFrame("Frame", nil, parent)
    frame.Dropdown = CreateFrame("Frame", myname .. "Options" .. key .. "Dropdown", frame, "UIDropDownMenuTemplate")
    frame.Dropdown:SetPoint("LEFT", frame, "CENTER", -110, 3)
    -- Initialize on every show so the selection matches db after slash command changes
    frame.Dropdown:HookScript("OnShow", function()
        UIDropDownMenu_Initialize(frame.Dropdown, function()
            for _, value in pairs(values) do
                local info = UIDropDownMenu_CreateInfo()
                info.text = value[2]
                info.value = value[1]
                info.func = function(self)
                    ns.db[key] = self.value
                    UIDropDownMenu_SetSelectedValue(frame.Dropdown, self.value)
                    if callback then callback(key, self.value) end
                end
                UIDropDownMenu_AddButton(info)
            end
            UIDropDownMenu_SetSelectedValue(frame.Dropdown, ns.db[key])
        end)
    end)
    UIDropDownMenu_SetWidth(frame.Dropdown, 280)

    frame.Text = makeFontString(frame, label, true)

    frame:SetPoint("RIGHT", parent)

    frame:SetSize(280, 26)

    return frame
end

local makeCheckbox
do
    local function checkboxGetValue(self) return ns.db[self.key] end
    local function checkboxSetChecked(self) self:SetChecked(self:GetValue()) end
    local function checkboxSetValue(self, checked)
        ns.db[self.key] = checked
        if self.callback then self.callback(self.key, checked) end
    end
    local function checkboxOnClick(self)
        local checked = self:GetChecked()
        PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
        self:SetValue(checked)
    end
    local function checkboxOnEnter(self)
        if self.tooltipText then
            GameTooltip:SetOwner(self, self.tooltipOwnerPoint or "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tooltipText, nil, nil, nil, nil, true)
        end
        if self.tooltipRequirement then
            GameTooltip:AddLine(self.tooltipRequirement, 1.0, 1.0, 1.0, true)
            GameTooltip:Show()
        end
    end
    function makeCheckbox(parent, key, label, description, indented, callback)
        local frame = CreateFrame("Frame", nil, parent)
        local check = CreateFrame("CheckButton", nil, frame, "InterfaceOptionsCheckButtonTemplate")
        check.key = key
        check.callback = callback
        check.GetValue = checkboxGetValue
        check.SetValue = checkboxSetValue
        check:SetScript('OnShow', checkboxSetChecked)
        check:SetScript("OnClick", checkboxOnClick)
        check:SetScript("OnEnter", checkboxOnEnter)
        check:SetScript("OnLeave", GameTooltip_Hide)
        check.tooltipText = label
        check.tooltipRequirement = description and description
        check:SetPoint("LEFT", frame, "CENTER", -90, 0)
        frame.Check = check

        frame.Text = makeFontString(frame, label, true)
        if indented then
            frame.Text:SetPoint("LEFT", frame, (15 + 37 + 15), 0)
        end

        frame:SetPoint("RIGHT", parent)

        frame:SetSize(280, 26)

        return frame
    end
end
local function makeCheckboxList(parent, checkboxes, previous, callback)
    local controls = {}
    for _, data in ipairs(checkboxes) do
        if data then
            local control
            if data[1] then
                control = makeCheckbox(parent, data[1], data[2], data[3], data[4], callback)
                controls[data[1]] = control
            else
                control = makeTitle(parent, data[2])
            end
            control:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -4)
            previous = control
        end
    end
    return previous, controls
end

-- Sits to the right of a checkbox control; stores the color as a hex string, and right-click resets to the default
local function attachColorSwatch(control, key, label, callback)
    local swatch = CreateFrame("Button", nil, control, "ColorSwatchTemplate")
    swatch:SetPoint("LEFT", control.Check, "RIGHT", 4, 0)
    swatch:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    control.Swatch = swatch

    -- nil falls back to the default through the db metatable
    local function setValue(value)
        ns.db[key] = value
        swatch:SetColor(CreateColorFromHexString(ns.db[key]))
        if callback then callback(key, ns.db[key]) end
    end
    swatch:SetScript("OnShow", function(self)
        ColorSwatchMixin.OnShow(self)
        self:SetColor(CreateColorFromHexString(ns.db[key]))
    end)
    swatch:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            return setValue(nil)
        end
        local previous = rawget(ns.db, key)
        local r, g, b = CreateColorFromHexString(ns.db[key]):GetRGB()
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b,
            swatchFunc = function()
                local nr, ng, nb = ColorPickerFrame:GetColorRGB()
                setValue(CreateColor(nr, ng, nb, 1):GenerateHexColor())
            end,
            cancelFunc = function()
                setValue(previous)
            end,
        })
    end)
    swatch:SetScript("OnEnter", function(self)
        ColorSwatchMixin.OnEnter(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(label)
        GameTooltip:AddLine(L["Right-click to reset to default"], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    swatch:SetScript("OnLeave", function(self)
        ColorSwatchMixin.OnLeave(self)
        GameTooltip:Hide()
    end)

    return swatch
end

local function button_onenter(self)
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    ContainerFrameItemButton_CalculateItemTooltipAnchors(self, GameTooltip)

    local link = self:GetItemLink()
    if link then
        GameTooltip:SetHyperlink(self:GetItemLink())
    else
        GameTooltip:AddLine(RETRIEVING_ITEM_INFO, 1, 0, 0)
    end

    GameTooltip:Show()
end
-- Forever has no ItemButtonTemplate
local hasItemButtonTemplate = C_XMLUtil.GetTemplateInfo("ItemButtonTemplate") ~= nil
local function makeItemButton(parent)
    local button = CreateFrame(hasItemButtonTemplate and "BUTTON" or "ItemButton", nil, parent, hasItemButtonTemplate and "ItemButtonTemplate" or nil)
    -- classic
    if not button.SetItem then
        function button:SetItem(item)
            local itemID, itemType, itemSubType, itemEquipLoc, icon, classID, subclassID = C_Item.GetItemInfoInstant(item)
            if itemID then
                self.itemID = itemID
                SetItemButtonTexture(button, icon)
                SetItemButtonQuality(button, select(3, C_Item.GetItemInfo(item)))
            end
        end
        function button:GetItemID()
            return self.itemID
        end
        function button:GetItemLink()
            return select(2, C_Item.GetItemInfo(self.itemID))
        end
    end
    button:SetScript("OnEnter", button_onenter)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

local function makeConfigPanel(id, name, parent, parentname)
    local frame

    frame = CreateFrame("Frame")
    frame.OnCommit = function() end
    frame.OnDefault = function() end
    frame.OnRefresh = function() end

    local category, layout
    if parent then
        local parentcategory = Settings.GetCategory(parent)
        category, layout = Settings.RegisterCanvasLayoutSubcategory(parentcategory, frame, name)
    else
        category, layout = Settings.RegisterCanvasLayoutCategory(frame, name)
        Settings.RegisterAddOnCategory(category)
    end
    layout:AddAnchorPoint("TOPLEFT", 10, -10)
    layout:AddAnchorPoint("BOTTOMRIGHT", -10, 10)

    frame:Hide()
    return frame, category
end

-- actual config panel:
local categoryID
function ns:SetupConfig()
    local demoButtons = {}
    local function refresh(_, value)
        ns.RefreshOverlayFrames()
        for itemID, button in pairs(demoButtons) do
            ns.CleanButton(button)
            button:SetItem(itemID)
            ns.UpdateButtonFromItem(button, Item:CreateFromItemID(itemID), "character")
        end
    end

    local function GetQualityFilterString(itemQuality)
        local hex = select(4, C_Item.GetItemQualityColor(itemQuality))
        local text = _G["ITEM_QUALITY"..itemQuality.."_DESC"]
        if hex and text then
            return "|c"..hex..text.."|r"
        end
    end

    do
        local frame, category = makeConfigPanel(myname, myfullname)
        categoryID = category:GetID()
        local title = makeTitle(frame, SHOW_ITEM_LEVEL)
        title:SetPoint("TOPLEFT", frame)

        local biggerCharacterSheet = LE_EXPANSION_LEVEL_CURRENT >= LE_EXPANSION_WRATH_OF_THE_LICH_KING
        local checkboxes = {
            {"bags", BAGSLOTTEXT},
            {"character", ORDER_HALL_EQUIPMENT_SLOTS},
            biggerCharacterSheet and {"character_inset", L["show levels inside the frame"], L["Instead of being overlaid on the item"], true},
            {"flyout", L["Equipment flyouts"]},
            {"inspect", INSPECT},
            biggerCharacterSheet and {"inspect_inset", L["show levels inside the frame"], L["Instead of being overlaid on the item"], true},
            {"loot", LOOT},
            {"characteravg", L["Character average item level"]},
            {"inspectavg", L["Inspect average item level"]},
        }
        if isClassic or ns.db.tooltip then
            table.insert(checkboxes, {"tooltip", L["Item tooltips"], L["Add the item level to tooltips"]})
        end

        local last = makeCheckboxList(frame, checkboxes, title, refresh)

        last = makeCheckboxList(frame, {
            {false, L["Selectiveness"]},
            {"equipment", L["Show on equippable items"]},
            {"battlepets", L["Show on battle pets"]},
            {"reagents", L["Show on crafting reagents"]},
            {"misc", L["Show on anything else"]},
        }, last, refresh)

        local values = {}
        for label, value in pairs(Enum.ItemQuality) do
            -- {"Poor": 0} etc
            table.insert(values, {value, GetQualityFilterString(value) or label})
        end
        table.sort(values, function(a, b) return a[1] < b[1] end)
        local quality = makeDropdown(frame, "quality", L["Minimum item quality to show"], values, refresh)
        quality:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -4)

        last = makeCheckboxList(frame, {
            {false, L["Durability"]},
            {"durability", L["Show a durability bar"], L["Only on items you control; bags and character"]},
        }, quality, refresh)
        local durabilitybelow = makeSlider(frame, "durabilitybelow", L["Show when durability is below"], 5, 100, 5, function(value) return ("%d%%"):format(value) end, refresh, true)
        durabilitybelow:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -4)
        local edges = {}
        for k in pairs(ns.DurabilityBarAnchors) do
            table.insert(edges, {k, L[k]})
        end
        table.sort(edges, function(a, b) return a[1] < b[1] end)
        local positiondurability = makeDropdown(frame, "positiondurability", L["Position of durability bar"], edges, refresh)
        positiondurability:SetPoint("TOPLEFT", durabilitybelow, "BOTTOMLEFT", 0, -4)

        -- Settings.OpenToCategory(myname)
    end

    do
        local frame = makeConfigPanel(myname.."_appearance", APPEARANCE_LABEL, categoryID, myfullname)
        local demo = CreateFrame("Frame", nil, frame)

        demo:SetPoint("TOPLEFT", frame)
        demo:SetPoint("RIGHT", frame)
        demo:SetHeight(43)

        demo:SetScript("OnShow", function()
            local previousButton
            for _, itemID in ipairs(isClassic and {19019, 19364, 10328, 11122, 23192, 7997, 14047} or {120978, 186414, 195527, 194065, 197957, 77256, 86079, 44168}) do
                local button = makeItemButton(demo)
                if not previousButton then
                    button:SetPoint("TOPLEFT", 112, -2)
                else
                    button:SetPoint("TOPLEFT", previousButton, "TOPRIGHT", 2, 0)
                end
                button:SetItem(itemID)
                ns.UpdateButtonFromItem(button, Item:CreateFromItemID(itemID), "character")
                demoButtons[itemID] = button
                previousButton = button
            end
            demo:SetScript("OnShow", nil)
        end)

        local title = makeTitle(frame, APPEARANCE_LABEL)
        -- title:SetPoint("TOPLEFT", frame)
        title:SetPoint("TOPLEFT", demo, "BOTTOMLEFT", 0, -4)

        local fonts = {}
        -- L[k] below is keyed off ns.Fonts; list the keys so the locale scraper sees them:
        -- L["HighlightSmall"] L["Normal"] L["Large"] L["Huge"] L["NumberNormal"] L["NumberNormalSmall"]
        for k,v in pairs(ns.Fonts) do
            table.insert(fonts, {k, L[k]})
        end
        table.sort(fonts, function(a, b) return a[1] < b[1] end)
        local font = makeDropdown(frame, "font", L["Font"], fonts, refresh)
        font:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

        local positions = {}
        -- L[k] below is keyed off ns.PositionOffsets; list the keys so the locale scraper sees them:
        -- L["TOPLEFT"] L["TOPRIGHT"] L["BOTTOMLEFT"] L["BOTTOMRIGHT"] L["BOTTOM"] L["TOP"] L["LEFT"] L["RIGHT"] L["CENTER"]
        for k,v in pairs(ns.PositionOffsets) do
            table.insert(positions, {k, L[k]})
        end
        table.sort(positions, function(a, b) return a[1] < b[1] end)
        local position = makeDropdown(frame, "position", L["Position of item level"], positions, refresh)
        position:SetPoint("TOPLEFT", font, "BOTTOMLEFT", 0, -4)
        local positionup = makeDropdown(frame, "positionup", L["Position of upgrade indicator"], positions, refresh)
        positionup:SetPoint("TOPLEFT", position, "BOTTOMLEFT", 0, -4)

        local positionmissing = makeDropdown(frame, "positionmissing", L["Position of missing indicator"], positions, refresh)
        positionmissing:SetPoint("TOPLEFT", positionup, "BOTTOMLEFT", 0, -4)
        local scaleup = makeSlider(frame, "scaleup", L["Size of upgrade indicator"], 0.5, 3, 0.1, nil, refresh, true)
        scaleup:SetPoint("TOPLEFT", positionmissing, "BOTTOMLEFT", 0, -4)

        local positionbound = makeDropdown(frame, "positionbound", L["Position of soulbound indicator"], positions, refresh)
        positionbound:SetPoint("TOPLEFT", scaleup, "BOTTOMLEFT", 0, -4)
        local scalebound = makeSlider(frame, "scalebound", L["Size of soulbound indicator"], 0.5, 3, 0.1, nil, refresh, true)
        scalebound:SetPoint("TOPLEFT", positionbound, "BOTTOMLEFT", 0, -4)

        local _, checkboxes = makeCheckboxList(frame, {
            {false, DISPLAY_HEADER},
            {"itemlevel", SHOW_ITEM_LEVEL, L["Do you want to disable the core feature of this addon? Maybe."]},
            {"upgrades", (L["Flag upgrade items (%s)"]):format(ns.upgradeString)},
            {"missinggems", (L["Flag items missing gems (%s)"]):format(ns.gemString)},
            {"missingenchants", (L["Flag items missing enchants (%s)"]):format(ns.enchantString)},
            {"missingcharacter", L["on the character frame only?"], nil, true},
            {"bound", (L["Flag items that are %s (%s)"]):format(ITEM_SOULBOUND, CreateAtlasMarkup(ns.soulboundAtlas)), L["Only on items you control; bags and character"]},
            {"color", L["Color item level by item quality"]},
            isClassic and {"colorborders", L["Color item border by item quality"]},
        }, scalebound, refresh)

        local missingenchants = checkboxes.missingenchants
        attachColorSwatch(missingenchants, "colorenchant", L["Color of missing enchants indicator"], function(...)
            ns.UpdateEnchantString()
            missingenchants.Text:SetText((L["Flag items missing enchants (%s)"]):format(ns.enchantString))
            refresh(...)
        end)
    end
end

-- Quick config:

_G["SLASH_".. myname:upper().."1"] = "/simpleilvl"
SlashCmdList[myname:upper()] = function(msg)
    msg = msg:trim()
    if msg:match("^quality") then
        local quality = msg:match("quality (.+)") or ""
        if quality:match("^%d+$") then
            quality = tonumber(quality)
        else
            quality = quality:lower()
            for label, value in pairs(Enum.ItemQuality) do
                if label:lower() == quality then
                    quality = value
                end
            end
        end
        if type(quality) ~= "number" then
            return ns.Print(L["Invalid item quality provided, should be a name or a number 0-8"])
        end
        ns.db.quality = quality
        return ns.Print("quality = ", _G["ITEM_QUALITY" .. ns.db.quality .. "_DESC"])
    end
    if type(ns.defaults[msg]) == "boolean" then
        ns.db[msg] = not ns.db[msg]
        return ns.Print(msg, '=', ns.db[msg] and YES or NO)
    end
    if msg == "" and categoryID then
        Settings.OpenToCategory(categoryID)
    end
end
