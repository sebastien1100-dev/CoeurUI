-- Module « Cadres d'unité », page « Points de combo » (maquette « Cadres d'unité · points de combo du voleur »,
-- façon C choisie le 28/11/2026) :
--   - une barre à part, au milieu de l'écran sous le personnage, placée au cadenas ;
--   - une case du style par point possible (5 en général, plus avec certains talents) ; cases pleines rouge
--     cœur, vides visibles ; au maximum, toutes s'éclairent ;
--   - « 3 / 5 » sous la barre (réglable) ; peut se cacher hors combat quand il n'y a aucun point.
-- Voleur, et druide en forme de félin (ressource « énergie »). Les points de combo du jeu partent avec ses
-- cadres du joueur et de la cible (déjà cachés par le module).
-- Cadre simple (pas protégé) : il peut changer en combat. Valeur possiblement « secrète » : chaque case est
-- une barre de min i-1 à max i qui reçoit le nombre de points tel quel (le jeu la remplit sans calcul en Lua) ;
-- l'éclairage du maximum et le texte seulement quand la valeur est connue.
local _, CUI = ...
local L = CUI.L
local C = CUI.Colors

local M = CUI:GetModule("CadresUnite")
if not M then return end

local issecret = _G.issecretvalue or function() return false end
local function known(v) return v ~= nil and not issecret(v) end

-- Réglages : M.db.combo (sous-module « combo »).
M.defaults.combo = {
    actif = true, segment = 32, hauteur = 14, espacement = 4, texte = true, horsCombat = false,
}

local function on(read) return read("actif") end

M.subs[#M.subs + 1] = {
    key = "combo", name = "CU_COMBO", intro = false,
    settings = {
        { type = "section", text = "CU_ELEMENTS" },
        { type = "toggle", key = "actif", label = "CU_CO_AFFICHER", description = "CU_CO_AFFICHER_NOTE" },
        { type = "toggle", key = "texte", label = "CU_CO_TEXTE", enabledIf = on },
        { type = "toggle", key = "horsCombat", label = "CU_CO_HORS_COMBAT", description = "CU_CO_HORS_COMBAT_NOTE",
          enabledIf = on },
        { type = "column" },
        { type = "section", text = "CU_CO_SEGMENTS" },
        { type = "slider", key = "segment", label = "CU_CO_SEGMENT", min = 8, max = 80, step = 1, format = "%d",
          enabledIf = on },
        { type = "slider", key = "hauteur", label = "CU_HAUTEUR", min = 6, max = 30, step = 1, format = "%d",
          enabledIf = on },
        { type = "slider", key = "espacement", label = "CU_GR_ESPACEMENT", min = 0, max = 12, step = 1, format = "%d",
          enabledIf = on },
    },
}

local CO = {}       -- propriétaire de nos inscriptions aux évènements
M.combo = CO

local COMBO = (_G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.ComboPoints) or 4
local ENERGIE = (_G.Enum and _G.Enum.PowerType and _G.Enum.PowerType.Energy) or 3
local MAX_CASES = 10
local EXEMPLE = 3

local frame, cases, example
local inCombat = false
local laidOut -- nombre de cases dessinées (nil : à redessiner)

local function db() return M.db.combo end

-- La classe a-t-elle des points de combo en ce moment ?
local function usesCombo()
    local _, classFile = _G.UnitClass("player")
    if classFile == "ROGUE" then return true end
    if classFile == "DRUID" then
        local ptype = _G.UnitPowerType("player")
        return known(ptype) and ptype == ENERGIE
    end
    return false
end

-- Points et maximum : sur le joueur (client moderne), sinon sur la cible (ancienne règle).
local function readPoints()
    local max = _G.UnitPowerMax and _G.UnitPowerMax("player", COMBO)
    if known(max) and max and max > 0 then
        return _G.UnitPower("player", COMBO), math.min(max, MAX_CASES)
    end
    if _G.GetComboPoints then
        return _G.GetComboPoints("player", "target"), 5
    end
    return 0, 5
end

local function createCase(parent)
    local c = _G.CreateFrame("Frame", nil, parent)
    c.panel = CUI:CreatePanel(c, { radius = 3 })
    c.bar = _G.CreateFrame("StatusBar", nil, c)
    c.bar:SetPoint("TOPLEFT", 2, -2)
    c.bar:SetPoint("BOTTOMRIGHT", -2, 2)
    return c
end

local function build()
    if frame then return end
    frame = _G.CreateFrame("Frame", "CoeurUIPointsCombo", _G.UIParent)
    frame:SetFrameStrata("LOW")
    frame:Hide()
    cases = {}
    for i = 1, MAX_CASES do
        local c = createCase(frame)
        c.bar:SetMinMaxValues(i - 1, i)
        cases[i] = c
    end
    frame.text = frame:CreateFontString(nil, "OVERLAY")
    frame.text:SetShadowColor(0, 0, 0, 0.9)
    frame.text:SetShadowOffset(1, -1)
    frame.text:SetPoint("TOP", frame, "BOTTOM", 0, -3)
    CUI:RegisterMover({
        key = "cadre_combo", frame = frame, label = "CU_COMBO",
        default = { "CENTER", "CENTER", 0, -170 },
        onUnlock = function() example = true; CO.Update() end,
        onLock = function() example = false; CO.Update() end,
    })
end

-- Taille et place des cases pour n points possibles (largeur d'une case réglée, la barre suit).
local function layout(n)
    local s = db()
    local gap = s.espacement
    local w = s.segment
    frame:SetSize(n * w + gap * (n - 1), s.hauteur)
    local texture = M.db.general.texture
    for i, c in ipairs(cases) do
        if i <= n then
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", frame, "TOPLEFT", (i - 1) * (w + gap), 0)
            c:SetSize(w, s.hauteur)
            CUI:SetBarTexture(c.bar, texture)
            c:Show()
        else
            c:Hide()
        end
    end
    frame.text:SetFont(CUI:GetFont(), math.max(9, M.db.general.tailleVie - 1), "")
    frame.text:SetShown(s.texte)
end

function CO.Update()
    if not frame then return end
    local s = db()
    if not (M.enabled and s.actif) then frame:Hide() return end
    local points, max
    if example then
        points, max = EXEMPLE, 5
    elseif usesCombo() then
        points, max = readPoints()
    else
        frame:Hide()
        return
    end
    if laidOut ~= max then
        layout(max)
        laidOut = max
    end
    local full = known(points) and points >= max
    local color = full and C.erreur or C.coeur -- au maximum : rouge plus clair
    for i = 1, max do
        local bar = cases[i].bar
        bar:SetStatusBarColor(color[1], color[2], color[3])
        bar:SetValue(points) -- valeur cachée comprise : le jeu remplit la case sans calcul
    end
    if known(points) then
        frame.text:SetText(points .. " / " .. max)
    else
        frame.text:SetText("")
    end
    local show = true
    if s.horsCombat and not example and not inCombat then
        show = not known(points) or points > 0
    end
    frame:SetShown(show)
end

local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT" } -- seulement les points de combo
local EVENTS = { "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local ALL_EVENTS = { "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_ENABLED",
                     "PLAYER_REGEN_DISABLED", "UPDATE_SHAPESHIFT_FORM" }
local OPTIONAL = { "UNIT_POWER_POINT_CHARGE", "PLAYER_COMBO_POINTS" } -- pas sur tous les clients

function CO.Enable()
    if not db().actif then return end
    build()
    inCombat = _G.InCombatLockdown() and true or false
    for _, event in ipairs(POWER_EVENTS) do
        pcall(CUI.On, CUI, event, CO, function(_, unit, ptype)
            if unit == "player" and (ptype == nil or ptype == "COMBO_POINTS") then CO.Update() end
        end)
    end
    for _, event in ipairs(EVENTS) do
        pcall(CUI.On, CUI, event, CO, function(_, unit)
            if unit == "player" then CO.Update() end
        end)
    end
    for _, event in ipairs(ALL_EVENTS) do
        pcall(CUI.On, CUI, event, CO, function(e)
            -- Suivi du combat par les évènements (le jeu ne dit pas encore « en combat » à leur arrivée).
            if e == "PLAYER_REGEN_DISABLED" then inCombat = true
            elseif e == "PLAYER_REGEN_ENABLED" then inCombat = false end
            CO.Update()
        end)
    end
    for _, event in ipairs(OPTIONAL) do
        pcall(CUI.On, CUI, event, CO, function() CO.Update() end)
    end
    CO.Update()
end

-- Réglage changé (ou police) : redessinée ; activée après coup si besoin.
function CO.Apply()
    laidOut = nil
    if not frame and db().actif and M.enabled then
        CO.Enable()
        return
    end
    CO.Update()
end
