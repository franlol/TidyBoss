-------------------------------------------------------------------------------
-- TidyBoss - Look of one icon: its parts, their place and style
--
-- The same parts are built on the game's icons (which the game fills in) and
-- on the preview icons (filled with samples), so the preview is the real look.
-- What the game keeps secret on its icons is never changed here: the timer's
-- color, and the shown state of each part (each sits in its own frame, and
-- that frame is shown or hidden instead).
-------------------------------------------------------------------------------

local _, ns = ...
local UI = ns.UI

ns.LOOK_DEFAULTS = {
    zoom = 8,                 -- % cut from each edge of the icon
    borderSize = 1,           -- dark frame around the icon, px
    timer = true, timerSize = 0, timerPoint = "BOTTOM", timerX = 0, timerY = 2,
    stacks = true, stacksSize = 0, stacksPoint = "TOPRIGHT", stacksX = -2, stacksY = -2,
    stacksColor = { r = 1, g = 1, b = 1 },
    swipe = true, swipeAlpha = 60, swipeReverse = true,
    border = true,            -- dispel type border
    bar = false, barSide = "BOTTOM", barHeight = 4, barTexture = "", barColor = { r = 1, g = 0.78, b = 0.3 },
    spellName = false, nameSize = 0, nameWidth = 90, nameColor = { r = 1, g = 1, b = 1 },
    caster = false, casterSize = 0, casterPoint = "BELOW", casterX = 0, casterY = 0,
}

-- Places for texts: inside the icon, or just above / below it
ns.TEXT_POINTS = {
    { "TOPLEFT", "Top left" }, { "TOP", "Top" }, { "TOPRIGHT", "Top right" },
    { "LEFT", "Left" }, { "CENTER", "Center" }, { "RIGHT", "Right" },
    { "BOTTOMLEFT", "Bottom left" }, { "BOTTOM", "Bottom" }, { "BOTTOMRIGHT", "Bottom right" },
    { "ABOVE", "Above the icon" }, { "BELOW", "Below the icon" },
}

-- Room one icon takes in the layout: the icon, its bar and its name
function ns.ElementSize(d)
    local w, h = d.size, d.size
    if d.bar then h = h + d.barHeight + 1 end
    if d.spellName then w = w + 4 + d.nameWidth end
    return w, h
end

local function AutoSize(d, size)
    if size and size > 0 then return size end
    return math.max(8, math.floor(d.size * 0.32 + 0.5))
end

local function SetFont(fs, size)
    UI.SetFontFile(fs, UI.ResolveMedia(ns.P.font) or STANDARD_TEXT_FONT, size, ns.P.outline)
end

local function Wrap(owner, level)
    local f = CreateFrame("Frame", nil, owner)
    f:SetAllPoints(owner)
    f:SetFrameLevel(owner:GetFrameLevel() + level)
    return f
end

-- Every part on a frame (a game icon or a preview icon)
function ns.BuildParts(frame)
    local p = {}
    p.bg = frame:CreateTexture(nil, "BACKGROUND")
    p.bg:SetColorTexture(0, 0, 0, 1)
    p.icon = frame:CreateTexture(nil, "ARTWORK")

    p.swipeFrame = Wrap(frame, 1)
    p.cooldown = CreateFrame("Cooldown", nil, p.swipeFrame, "CooldownFrameTemplate")
    p.cooldown:SetAllPoints(p.icon)
    p.cooldown:SetDrawBling(false)
    p.cooldown:SetDrawEdge(false)
    p.cooldown:SetHideCountdownNumbers(true)

    p.borderFrame = Wrap(frame, 2)
    p.border = p.borderFrame:CreateTexture(nil, "OVERLAY")

    p.barFrame = Wrap(frame, 1)
    p.barBg = p.barFrame:CreateTexture(nil, "BACKGROUND")
    p.barBg:SetColorTexture(0, 0, 0, 0.8)
    p.bar = CreateFrame("StatusBar", nil, p.barFrame)
    p.bar:SetMinMaxValues(0, 1)

    p.timeFrame = Wrap(frame, 3)
    p.time = p.timeFrame:CreateFontString(nil, "OVERLAY")
    p.countFrame = Wrap(frame, 3)
    p.count = p.countFrame:CreateFontString(nil, "OVERLAY")
    p.nameFrame = Wrap(frame, 3)
    p.name = p.nameFrame:CreateFontString(nil, "OVERLAY")
    p.name:SetJustifyH("LEFT")
    p.name:SetWordWrap(false)
    p.casterFrame = Wrap(frame, 3)
    p.caster = p.casterFrame:CreateFontString(nil, "OVERLAY")
    p.caster:SetWordWrap(false)
    for _, fs in ipairs({ p.time, p.count, p.name, p.caster }) do SetFont(fs, 12) end
    return p
end

local function PlaceText(fs, icon, point, x, y)
    fs:ClearAllPoints()
    if point == "ABOVE" then
        fs:SetPoint("BOTTOM", icon, "TOP", x, y + 1)
    elseif point == "BELOW" then
        fs:SetPoint("TOP", icon, "BOTTOM", x, y - 1)
    else
        fs:SetPoint(point, icon, point, x, y)
    end
end

-- Place and style of every part, from the display's settings
function ns.StyleParts(d, p, frame)
    local w, h = ns.ElementSize(d)
    frame:SetSize(w, h)
    local s, b = d.size, d.borderSize

    -- the icon square sits on the side away from the bar
    p.bg:ClearAllPoints()
    p.bg:SetSize(s, s)
    if d.bar and d.barSide == "TOP" then
        p.bg:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
    else
        p.bg:SetPoint("TOPLEFT", frame, "TOPLEFT")
    end
    p.bg:SetShown(b > 0)
    p.icon:ClearAllPoints()
    p.icon:SetPoint("TOPLEFT", p.bg, "TOPLEFT", b, -b)
    p.icon:SetPoint("BOTTOMRIGHT", p.bg, "BOTTOMRIGHT", -b, b)
    local z = d.zoom / 100
    p.icon:SetTexCoord(z, 1 - z, z, 1 - z)
    p.border:ClearAllPoints()
    p.border:SetAllPoints(p.bg)

    p.swipeFrame:SetShown(d.swipe)
    p.cooldown:SetReverse(d.swipeReverse)
    p.cooldown:SetSwipeColor(0, 0, 0, d.swipeAlpha / 100)
    p.borderFrame:SetShown(d.border)

    p.barFrame:SetShown(d.bar)
    p.barBg:ClearAllPoints()
    p.barBg:SetSize(s, d.barHeight)
    if d.barSide == "TOP" then
        p.barBg:SetPoint("BOTTOMLEFT", p.bg, "TOPLEFT", 0, 1)
    else
        p.barBg:SetPoint("TOPLEFT", p.bg, "BOTTOMLEFT", 0, -1)
    end
    p.bar:ClearAllPoints()
    p.bar:SetPoint("TOPLEFT", p.barBg, "TOPLEFT", 1, -1)
    p.bar:SetPoint("BOTTOMRIGHT", p.barBg, "BOTTOMRIGHT", -1, 1)
    UI.SetBarTexture(p.bar, d.barTexture ~= "" and d.barTexture or "Interface\\Buttons\\WHITE8X8")
    p.bar:SetStatusBarColor(d.barColor.r, d.barColor.g, d.barColor.b)

    p.timeFrame:SetShown(d.timer)
    SetFont(p.time, AutoSize(d, d.timerSize))
    PlaceText(p.time, p.bg, d.timerPoint, d.timerX, d.timerY)

    p.countFrame:SetShown(d.stacks)
    SetFont(p.count, AutoSize(d, d.stacksSize))
    PlaceText(p.count, p.bg, d.stacksPoint, d.stacksX, d.stacksY)
    p.count:SetTextColor(d.stacksColor.r, d.stacksColor.g, d.stacksColor.b)

    p.nameFrame:SetShown(d.spellName)
    SetFont(p.name, AutoSize(d, d.nameSize))
    p.name:ClearAllPoints()
    p.name:SetPoint("LEFT", p.bg, "RIGHT", 4, 0)
    p.name:SetWidth(d.nameWidth)
    p.name:SetTextColor(d.nameColor.r, d.nameColor.g, d.nameColor.b)

    p.casterFrame:SetShown(d.caster)
    SetFont(p.caster, AutoSize(d, d.casterSize))
    PlaceText(p.caster, p.bg, d.casterPoint, d.casterX, d.casterY)
end

-- The game fills the parts of its icons
function ns.BindParts(button, p)
    button:SetIcon(p.icon)
    button:SetDurationCooldown(p.cooldown)
    button:SetDurationText(p.time)
    button:SetApplicationCount(p.count)
    button:SetDurationBar(p.bar)
    button:SetSpellName(p.name)
    button:SetCasterName(p.caster)
    button:AddDispelTypeTexture(p.border, {
        showWhenHarmful = true,
        style = Enum.CustomAuraButtonDispelTypeTextureStyle.Border,
    })
end

-------------------------------------------------------------------------------
-- Preview: sample icons in a display's box while the options are open
-------------------------------------------------------------------------------
local SAMPLE_ICONS = { 136197, 135808, 136116, 135940, 136048, 132316, 135848, 136222 }
local SAMPLE_NAMES = { "Heaven's Wrath", "Lunar Mark", "Elune's Grace", "Fixate", "Malady", "Barkskin",
    "Mycosis", "Shadow Vent" }
local DISPEL = { { 0.2, 0.6, 1 }, { 0.6, 0, 1 }, { 0.6, 0.4, 0 }, { 0, 0.6, 0 } }

function ns.FillSample(p, i)
    p.icon:SetTexture(SAMPLE_ICONS[(i - 1) % #SAMPLE_ICONS + 1])
    p.time:SetText(({ "8", "21", "3", "1:05", "14", "6" })[(i - 1) % 6 + 1])
    p.count:SetText(i % 3 == 1 and tostring(i % 5 + 2) or "")
    p.name:SetText(SAMPLE_NAMES[(i - 1) % #SAMPLE_NAMES + 1])
    p.caster:SetText("Boss")
    -- the game draws its own dispel border; here a plain colored edge
    if not p.edges then
        p.edges = {}
        for k = 1, 4 do p.edges[k] = p.borderFrame:CreateTexture(nil, "OVERLAY") end
    end
    local e, d = p.edges, DISPEL[(i - 1) % #DISPEL + 1]
    for k = 1, 4 do e[k]:ClearAllPoints() e[k]:SetColorTexture(d[1], d[2], d[3], 1) end
    e[1]:SetPoint("TOPLEFT", p.bg) e[1]:SetPoint("TOPRIGHT", p.bg) e[1]:SetHeight(2)
    e[2]:SetPoint("BOTTOMLEFT", p.bg) e[2]:SetPoint("BOTTOMRIGHT", p.bg) e[2]:SetHeight(2)
    e[3]:SetPoint("TOPLEFT", p.bg) e[3]:SetPoint("BOTTOMLEFT", p.bg) e[3]:SetWidth(2)
    e[4]:SetPoint("TOPRIGHT", p.bg) e[4]:SetPoint("BOTTOMRIGHT", p.bg) e[4]:SetWidth(2)
    local duration = 10 + i * 4
    local left = duration * (0.25 + (i % 4) * 0.2)
    p.cooldown:SetCooldown(GetTime() - (duration - left), duration)
    p.bar:SetValue(left / duration)
end
