-- Cinématique UI : l'affichage. L'interface du jeu (UIParent) est cachée ;
-- ce que tu gardes passe sur un support sans parent, à la
-- même échelle et à la même place. Hors combat seulement : le jeu interdit
-- de déplacer ta barre de vie et ta cible pendant un combat.

local ADDON, ns = ...
local Cinema = ns.Cinema
local L = ns.L
local function R(cle) return ns.Reglages.get(cle) end

local CinemaUI = {}
ns.CinemaUI = CinemaUI

local support, bouton
local actif = false        -- mode cinéma en cours
local montre = false       -- interface remise pour une fenêtre ouverte
local enAttente = nil      -- true / false : à faire dès la fin du combat
local deplaces = {}        -- [cadre] = { parent, strate, niveau }
local ignorees = {}

local function combat() return InCombatLockdown and InCombatLockdown() end

-- Certains cadres du jeu sont interdits aux add-ons : y toucher est une
-- erreur. On les tient pour fermés.
local function estAffiche(n)
    local f = _G[n]
    if type(f) ~= "table" then return false end
    local ok, v = pcall(function()
        if f.IsForbidden and f:IsForbidden() then return false end
        return f.IsShown and f:IsShown() or false
    end)
    return ok and v == true
end

local function nomsFenetres()
    return Cinema.fenetres(UISpecialFrames, UIPanelWindows)
end

-- Même échelle que l'interface : ce qui est gardé ne bouge pas d'un pixel.
local function majEchelle()
    if not support then return end
    support:SetScale(UIParent:GetEffectiveScale())
end

---------------------------------------------------------------------------
-- Le petit bouton (sur le support : visible dans les deux modes)
---------------------------------------------------------------------------

local FOND, FOND_SURVOL = { 0.052, 0.058, 0.068 }, { 0.075, 0.088, 0.105 }
local BORD, BORD_SURVOL = { 0.16, 0.18, 0.22 }, { 0.40, 0.70, 1.00 }
local TEXTE, TEXTE_SURVOL = { 0.88, 0.89, 0.91 }, { 1, 1, 1 }

local function peindre(b, survol)
    local f, d, t = survol and FOND_SURVOL or FOND, survol and BORD_SURVOL or BORD, survol and TEXTE_SURVOL or TEXTE
    b.fond:SetColorTexture(f[1], f[2], f[3], 0.9)
    for _, l in ipairs(b.bords) do l:SetColorTexture(d[1], d[2], d[3], 1) end
    b.texte:SetTextColor(t[1], t[2], t[3])
    b:SetAlpha(survol and 1 or 0.55)
end

local function majBouton()
    if not bouton then return end
    bouton.texte:SetText(actif and L["Interface"] or L["Cinéma"])
    bouton:SetWidth(math.max(54, math.ceil(bouton.texte:GetStringWidth()) + 18))
    local voir = R("cinemaActif") and (actif or R("cinemaBouton") ~= false)
    bouton:SetShown(voir and true or false)
end

local function placerBouton()
    local p = SuperGuideDB and SuperGuideDB.cinemaPos
    bouton:ClearAllPoints()
    if p then
        bouton:SetPoint(p[1], support, p[1], p[2], p[3])
    else
        bouton:SetPoint("BOTTOMRIGHT", support, "BOTTOMRIGHT", -8, 8)
    end
end

local function creerSupport()
    if support then return end
    -- Sans parent : visible quand l'interface est cachée, et la souris y
    -- arrive (les cadres posés sur le monde ne reçoivent pas les clics).
    support = CreateFrame("Frame", "SuperRskCinema", nil)
    support:SetAllPoints(UIParent)
    majEchelle()

    bouton = CreateFrame("Button", "SuperRskCinemaBouton", support)
    bouton:SetSize(64, 22)
    -- Tout devant (même devant les autres add-ons), sous la bande de SuperKili.
    bouton:SetFrameStrata("TOOLTIP")
    bouton:SetFrameLevel(500)
    bouton:SetToplevel(true)
    bouton:SetClampedToScreen(true)
    bouton:SetMovable(true)
    bouton:RegisterForDrag("LeftButton")
    bouton.fond = bouton:CreateTexture(nil, "BACKGROUND")
    bouton.fond:SetAllPoints()
    bouton.bords = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local l = bouton:CreateTexture(nil, "BORDER")
        l:SetPoint(p[1]); l:SetPoint(p[2])
        if i <= 2 then l:SetHeight(1) else l:SetWidth(1) end
        bouton.bords[i] = l
    end
    bouton.texte = bouton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bouton.texte:SetPoint("CENTER")
    bouton.texte:SetShadowColor(0, 0, 0, 0.9)
    bouton.texte:SetShadowOffset(1, -1)
    peindre(bouton, false)
    bouton:SetScript("OnClick", function() CinemaUI.basculer() end)
    bouton:SetScript("OnEnter", function(b) peindre(b, true) end)
    bouton:SetScript("OnLeave", function(b) peindre(b, false) end)
    bouton:SetScript("OnDragStart", function(b) b:StartMoving() end)
    bouton:SetScript("OnDragStop", function(b)
        b:StopMovingOrSizing()
        -- Position gardée par rapport au support (coin bas droit).
        local s = support:GetEffectiveScale() / b:GetEffectiveScale()
        local x = b:GetRight() - support:GetRight() * s
        local y = b:GetBottom() - support:GetBottom() * s
        SuperGuideDB = SuperGuideDB or {}
        SuperGuideDB.cinemaPos = { "BOTTOMRIGHT", math.floor(x + 0.5), math.floor(y + 0.5) }
        placerBouton()
    end)
    placerBouton()
end

---------------------------------------------------------------------------
-- Le fondu : l'interface s'efface ou revient en douceur. Ce qui est gardé
-- est sur le support, il ne bouge pas.
---------------------------------------------------------------------------

local LENT, VITE = 0.4, 0.2
local fondeur, fondu
local cacherApresCombat = false

local function creerFondeur()
    if fondeur then return end
    fondeur = CreateFrame("Frame", nil, nil)
    fondeur:Hide()
    fondeur:SetScript("OnUpdate", function(self, ecoule)
        local d = fondu
        if not d then self:Hide(); return end
        d.t = d.t + (ecoule or 0)
        local k = d.duree > 0 and math.min(1, d.t / d.duree) or 1
        UIParent:SetAlpha(d.de + (d.vers - d.de) * k)
        if k >= 1 then
            fondu = nil
            self:Hide()
            if d.fin then d.fin() end
        end
    end)
end

-- vers : 1 (l'interface revient) ou 0 (elle s'efface). fin : appelée au bout.
local function fondre(vers, duree, fin)
    creerFondeur()
    if vers > 0 and not UIParent:IsShown() then
        UIParent:SetAlpha(0)
        UIParent:Show()
    end
    local de = UIParent:GetAlpha() or 1
    fondu = { de = de, vers = vers, t = 0, duree = duree * math.abs(vers - de), fin = fin }
    fondeur:Show()
end

-- Au bout du fondu sortant : vraiment cachée (en combat, ça attend la fin ;
-- d'ici là elle reste invisible).
local function cacher()
    if combat() then cacherApresCombat = true; return end
    cacherApresCombat = false
    UIParent:Hide()
    UIParent:SetAlpha(1)
end

---------------------------------------------------------------------------
-- Entrer, sortir
---------------------------------------------------------------------------

local function garder()
    for _, nom in ipairs(Cinema.aGarder(R)) do
        local f = _G[nom]
        if type(f) == "table" and f.SetParent and not deplaces[f] then
            deplaces[f] = { f:GetParent(), f:GetFrameStrata(), f:GetFrameLevel() }
            f:SetParent(support)
            f:SetFrameStrata(deplaces[f][2])
            f:SetFrameLevel(deplaces[f][3])
        end
    end
end

local function rendre()
    for f, d in pairs(deplaces) do
        f:SetParent(d[1] or UIParent)
        f:SetFrameStrata(d[2])
        f:SetFrameLevel(d[3])
    end
    deplaces = {}
end

local function entrer()
    if actif then return end
    if combat() then
        enAttente = true
        ns.Jeu.message(L["Cinématique UI : ça se fera à la fin du combat."])
        return
    end
    enAttente = nil
    creerSupport()
    majEchelle()
    ignorees = Cinema.dejaOuvertes(nomsFenetres(), estAffiche)
    local ok, err = pcall(function()
        garder()
        actif, montre = true, false
        fondre(0, LENT, cacher)
    end)
    if not ok then
        -- Rien à moitié : tout est rendu, et on dit pourquoi.
        actif, montre = false, false
        fondu = nil
        pcall(rendre)
        pcall(UIParent.Show, UIParent)
        pcall(UIParent.SetAlpha, UIParent, 1)
        ns.Jeu.message(L["Cinématique UI : impossible (%s)."]:format(tostring(err)))
    end
    majBouton()
end

local function sortir()
    if not actif then return end
    if combat() then
        enAttente = false
        ns.Jeu.message(L["Cinématique UI : ça se fera à la fin du combat."])
        return
    end
    enAttente = nil
    actif, montre = false, false
    cacherApresCombat = false
    -- Ce qui était gardé retrouve sa place une fois l'interface revenue
    -- (sinon il clignoterait).
    fondre(1, LENT, function()
        if combat() then enAttente = false else rendre() end
    end)
    majBouton()
end

function CinemaUI.basculer()
    if not R("cinemaActif") then
        ns.Jeu.message(L["Cinématique UI est éteinte : allume-la dans /rsk (Affichage)."])
        return
    end
    if enAttente ~= nil then
        enAttente = nil   -- second appui pendant le combat : on annule
        return
    end
    if actif then sortir() else entrer() end
end

function CinemaUI.actif() return actif end

-- Une fenêtre ouverte (ou la discussion en cours de frappe) : l'interface
-- revient ; refermée, elle repart. Rien en combat.
-- Un PNJ qui te parle la fait revenir tout de suite (sa fenêtre n'est pas
-- encore là) ; ensuite c'est la fenêtre affichée qui la garde. Pas d'état
-- qui pourrait rester bloqué.
local gardeJusqua = 0      -- l'interface remise reste au moins jusque-là
local vuOuverte = 0        -- dernière fois qu'une fenêtre était ouverte
local CALME = 0.6          -- fenêtres fermées depuis ce temps : elle repart

local function maintenant() return GetTime and GetTime() or 0 end

local function remettre()
    if montre or combat() then return end
    montre = true
    cacherApresCombat = false
    gardeJusqua = math.max(gardeJusqua, maintenant() + 1)
    fondre(1, VITE)
end

local function surveiller()
    if not actif or combat() then return end
    -- Interface remise par autre chose (Alt + Z, le jeu) : on sort pour de bon,
    -- le bouton suit.
    if not montre and not fondu and not cacherApresCombat and UIParent:IsShown() then sortir(); return end
    local ouverte = Cinema.uneOuverte(nomsFenetres(), estAffiche, ignorees)
    if not ouverte and ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then ouverte = true end
    local t = maintenant()
    if ouverte then
        vuOuverte = t
        remettre()
    elseif montre and t >= gardeJusqua and t - vuOuverte >= CALME then
        montre = false
        fondre(0, LENT, cacher)
    end
end

---------------------------------------------------------------------------
-- Branchement
---------------------------------------------------------------------------

function CinemaUI.appliquer(cle)
    if cle and not tostring(cle):find("^cinema") then return end
    if R("cinemaActif") then creerSupport() end
    if actif and not R("cinemaActif") then sortir() end
    -- Ce qui est gardé a changé : on reprend avec la nouvelle liste.
    if actif and cle and cle ~= "cinemaActif" and cle ~= "cinemaBouton" and not combat() then
        sortir(); entrer()
    end
    majBouton()
end

function CinemaUI.creer()
    BINDING_NAME_SUPERRSK_CINEMA = L["Cinématique UI (basculer)"]
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("UI_SCALE_CHANGED")
    f:RegisterEvent("DISPLAY_SIZE_CHANGED")
    for e in pairs(Cinema.OUVERTURES) do pcall(f.RegisterEvent, f, e) end
    for e in pairs(Cinema.FERMETURES) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, e)
        if Cinema.OUVERTURES[e] then
            -- Le temps que la fenêtre du PNJ s'affiche.
            gardeJusqua = math.max(gardeJusqua, maintenant() + 1.5)
            if actif then remettre() end
        elseif Cinema.FERMETURES[e] then
            gardeJusqua = math.max(gardeJusqua, maintenant() + 0.5)
        elseif e == "PLAYER_REGEN_ENABLED" then
            if cacherApresCombat and actif and not montre and not fondu then cacher() end
            if enAttente == true then entrer()
            elseif enAttente == false then
                if actif then sortir() else enAttente = nil; rendre() end
            end
        else
            majEchelle()
        end
    end)
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.25, surveiller) end
    ns.Reglages.ecouter(CinemaUI.appliquer)
    CinemaUI.appliquer()
end

-- Raccourci (Échap > Raccourcis > SuperRsk).
function SuperRsk_Cinema() CinemaUI.basculer() end
