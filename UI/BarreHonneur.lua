-- Barre d'honneur à part, comme les barres d'XP et de réputation : ton
-- niveau d'honneur, où tu en es, ce que tu as gagné pendant la session et le
-- temps jusqu'au niveau suivant. Calculs dans Core/BarreHonneur.lua ; mise en
-- forme (textures, contours, nombres) reprise de ns.BarreXP.

local ADDON, ns = ...

local BarreHonneur = ns.BarreHonneur
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

local BLANC = "Interface\\Buttons\\WHITE8x8"
local H_BARRE = 22

-- session : { debut, gagne } ; dernier : dernier relevé.
BarreHonneur.etat = {}
local etat = BarreHonneur.etat

-- cadre : la vraie barre ; copie : la même, montrée dans la bannière
-- d'aperçu du menu (construite à la demande).
local cadre, copie
local blizzardEnAttente = false
local apercu = false

local function R(cle) return ns.Reglages.get(cle) end
local function X() return ns.BarreXP end

local function nouvelleSession()
    etat.session = X().nouvelleSession(time())
    SuperGuideCharDB.sessionHonneur = etat.session
end

-- Ajoute à la session ce qui a été gagné depuis le dernier relevé.
local function compter(h)
    if not h then return end
    if not etat.session then
        nouvelleSession()
        etat.dernier = h
        return
    end
    local g = BarreHonneur.gain(etat.dernier, h)
    if g then etat.session.gagne = (etat.session.gagne or 0) + g end
    etat.dernier = h
end

-- Client sans vrais niveaux d'honneur (WoW Forever) : la barre d'honneur du
-- jeu affiche un faux « 0 / 5500 » (niveau 1), cachée même sans notre barre.
local fauxNiveau = false

local function masquerBlizzard()
    local oui = (R("barreHonneur") == true or fauxNiveau) and R("honMasquerBlizzard") ~= false
    blizzardEnAttente = ns.Jeu.barreJeuCachee(oui, "honneur") == false
end

local function habiller(w)
    local contour = w.contour
    w.remplissage:SetTexture(X().chemin(R("honTexture")))
    local c = R("honContour")
    if c == "aucun" then contour:Hide(); return end
    local r, g, b = X().couleurContour(c)
    for _, t in ipairs(contour.bords) do t:SetColorTexture(r, g, b, 1) end
    contour:Show()
end

local function contourTexte(w)
    local nom = R("honContourTexte")
    local d = X().drapeauPolice(nom)
    for _, fs in pairs(w.txt) do
        local police, taille = fs:GetFont()
        if police and taille then fs:SetFont(police, taille, d) end
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(X().ombrePolice(nom))
    end
end

local function teinter(w)
    local remplissage = w.remplissage
    -- Rouge du thème (JcJ), sauf couleur choisie.
    local r, g, b = ns.Theme.rgb("rouge")
    local c = R("honCouleur")
    if c then r, g, b = c[1], c[2], c[3] end
    local r1, g1, b1, r2, g2, b2 = X().degradeDe(r, g, b)
    if remplissage.SetGradient and CreateColor then
        remplissage:SetGradient("HORIZONTAL", CreateColor(r1, g1, b1, 1), CreateColor(r2, g2, b2, 1))
    elseif remplissage.SetGradientAlpha then
        remplissage:SetGradientAlpha("HORIZONTAL", r1, g1, b1, 1, r2, g2, b2, 1)
    else
        remplissage:SetVertexColor(r, g, b)
    end
end

-- Fabrique une barre (la vraie avec son nom, la copie de l'aperçu sans nom).
local function construire(nom)
    local T, C = ns.Theme, ns.Controles
    local w = CreateFrame("Frame", nom, UIParent)
    w:SetFrameStrata("LOW")   -- sous les fenêtres du jeu (marchand, carte...)
    w.txt = {}
    w:SetClampedToScreen(true)
    w:SetSize(R("barreHonneurLargeur"), H_BARRE)

    local barre = CreateFrame("Frame", nil, w)
    w.barre = barre
    barre:SetHeight(H_BARRE)
    local fond = barre:CreateTexture(nil, "BACKGROUND")
    fond:SetAllPoints()
    fond:SetColorTexture(T.rgb("panneau"))
    fond:SetAlpha(0.9)

    local remplissage = barre:CreateTexture(nil, "BORDER")
    w.remplissage = remplissage
    remplissage:SetTexture(BLANC)
    remplissage:SetPoint("TOPLEFT")
    remplissage:SetPoint("BOTTOMLEFT")
    local etincelle = barre:CreateTexture(nil, "ARTWORK", nil, 2)
    w.etincelle = etincelle
    etincelle:SetColorTexture(1, 1, 1, 0.85)
    etincelle:SetWidth(2)
    etincelle:SetPoint("TOP", remplissage, "TOPRIGHT")
    etincelle:SetPoint("BOTTOM", remplissage, "BOTTOMRIGHT")

    local contour = CreateFrame("Frame", nom and (nom .. "Contour") or nil, w)
    w.contour = contour
    contour:SetPoint("TOPLEFT", barre, "TOPLEFT", -1, 1)
    contour:SetPoint("BOTTOMRIGHT", barre, "BOTTOMRIGHT", 1, -1)
    contour.bords = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                         { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local t = contour:CreateTexture(nil, "OVERLAY")
        t:SetPoint(p[1]); t:SetPoint(p[2])
        if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
        contour.bords[i] = t
    end

    local txt = w.txt
    txt.nom = C.texte(barre, "texte", "texte")
    txt.nom:SetPoint("LEFT", 6, 0)
    txt.centre = C.texte(barre, "texte", "texte")
    txt.centre:SetPoint("CENTER")
    txt.rang = C.texte(barre, "texte", "texte")
    txt.rang:SetPoint("RIGHT", -6, 0)
    txt.bas1 = C.texte(w, "texte", "texte")
    txt.bas2 = C.texte(w, "texte", "texte")
    for _, f in pairs(txt) do f:SetWordWrap(false) end

    habiller(w)
    contourTexte(w)
    w:Hide()
    return w
end

function BarreHonneur.creer()
    etat.session = SuperGuideCharDB.sessionHonneur
    cadre = construire("SuperGuideBarreHonneur")
    ns.Deplacement.inscrire(cadre, L["Barre d'honneur"], "barreHonneur", { "TOP", 0, -140 })
    masquerBlizzard()
    BarreHonneur.maj()
end

-- Copie montrée dans la bannière d'aperçu du menu (la vraie reste en place).
function BarreHonneur.vitrine()
    if not copie then copie = construire(nil) end
    BarreHonneur.maj()
    return copie, "barreHonneur", true
end

function BarreHonneur.apercu(oui)
    apercu = oui and true or false
    BarreHonneur.maj()
end

local function montrer(o, oui) if oui then o:Show() else o:Hide() end end

-- Met le cadre w en forme pour le relevé h.
local function rendre(w, h)
    local barre, remplissage, txt = w.barre, w.remplissage, w.txt
    local fr = GetLocale() == "frFR"
    local sep = fr and " " or ","
    local largeur = R("barreHonneurLargeur")
    local fait, total, auMax = BarreHonneur.progression(h)

    local vis = BarreHonneur.lignesVisibles(R("honTextes"), auMax)
    local y, hauteur = X().disposition(vis)
    w:SetSize(largeur, hauteur)
    barre:ClearAllPoints()
    barre:SetPoint("TOPLEFT", w, "TOPLEFT", 0, y.barre)
    barre:SetWidth(largeur)

    teinter(w)
    local frac = fait / total
    if frac > 0 then remplissage:SetWidth(frac * largeur); remplissage:Show() else remplissage:Hide() end
    w.etincelle:SetShown(frac > 0 and frac < 1)
    local niveau = L["Niveau %d"]:format(h.niveau or 0)
    if h.classique then
        -- Rangs JcJ : rang et avancée vers le suivant ; honneur et VH du jour.
        txt.nom:SetText(h.nomRang or L["Honneur"])
        txt.centre:SetText(L["Aujourd'hui : %s honneur (%d VH)"]:format(X().nombre(h.jour or 0, sep), h.jourVH or 0))
        -- À droite : rang (s'il existe), points d'honneur, pourcentage s'il a un sens.
        local morceaux = {}
        if (h.niveau or 0) > 0 then morceaux[#morceaux + 1] = L["Rang %d"]:format(h.niveau) end
        if h.plafond then
            morceaux[#morceaux + 1] = L["%s / %s honneur"]:format(X().nombre(h.points, sep), X().nombre(h.plafond, sep))
        elseif h.points then
            morceaux[#morceaux + 1] = L["%s honneur"]:format(X().nombre(h.points, sep))
        end
        if h.avance or h.plafond then morceaux[#morceaux + 1] = X().pct(X().pourcent(fait, total), fr) end
        txt.rang:SetText(table.concat(morceaux, "  "))
    elseif auMax then
        txt.nom:SetText(L["Honneur"])
        txt.centre:SetText("")
        txt.rang:SetText(niveau)
    else
        txt.nom:SetText(L["Honneur"])
        txt.centre:SetText(("%s / %s (%s)"):format(X().nombre(fait, sep), X().nombre(total, sep),
            X().nombre(total - fait, sep)))
        txt.rang:SetText(niveau .. "  " .. X().pct(X().pourcent(fait, total), fr))
    end

    montrer(txt.bas1, vis.bas1)
    montrer(txt.bas2, vis.bas2)
    local maintenant = time()
    local session = etat.session or X().nouvelleSession(maintenant)
    if vis.bas1 then
        txt.bas1:ClearAllPoints()
        txt.bas1:SetPoint("TOPLEFT", w, "TOPLEFT", 4, y.bas)
        txt.bas1:SetText(L["Session : +%s (%s)"]:format(X().nombre(session.gagne or 0, sep),
            X().duree(maintenant - (session.debut or maintenant))))
    end
    if vis.bas2 and h.classique then
        txt.bas2:ClearAllPoints()
        txt.bas2:SetPoint("TOPRIGHT", w, "TOPRIGHT", -4, y.bas)
        txt.bas2:SetText(L["Semaine : %s honneur (%d VH)"]:format(X().nombre(h.semaine or 0, sep), h.semaineVH or 0))
    elseif vis.bas2 then
        txt.bas2:ClearAllPoints()
        txt.bas2:SetPoint("TOPRIGHT", w, "TOPRIGHT", -4, y.bas)
        local parHeure, secondes = X().rythme(session, maintenant, total - fait)
        txt.bas2:SetText(L["Niveau suivant dans : %s (%s honneur/h)"]:format(secondes and X().duree(secondes) or "--",
            X().nombre(parHeure, sep)))
    end
    w:Show()
end

-- La vraie barre (module allumé, honneur lisible) et la copie de l'aperçu,
-- pâlie quand le module est coupé.
function BarreHonneur.maj()
    if not cadre then return end
    local h = ns.Jeu.honneur()
    local faux = h ~= nil and h.classique == true
    if faux ~= fauxNiveau then fauxNiveau = faux; masquerBlizzard() end
    compter(h)
    if R("barreHonneur") and h then
        rendre(cadre, h)
        cadre:SetAlpha(1)
    else
        cadre:Hide()
    end
    if not copie then return end
    if not apercu then copie:Hide(); return end
    -- Client sans honneur lisible (ou mode photo) : un exemple, copie seulement.
    local exemple = h or { classique = true, niveau = 0, points = 3399, plafond = 25000, valeur = 3399, max = 25000,
                           jour = 1240, jourVH = 31, semaine = 8650, semaineVH = 212 }
    rendre(copie, exemple)
    copie:SetAlpha(not R("barreHonneur") and 0.6 or 1)
end

-- Minuteur : la durée de session et le rythme avancent.
function BarreHonneur.tic()
    -- Filet : la barre du jeu revient parfois sans prévenir (vu en jeu).
    if ns.Jeu.reglerBarresJeu then ns.Jeu.reglerBarresJeu() end
    if (cadre and cadre:IsShown()) or (copie and apercu) then BarreHonneur.maj() end
end

BarreHonneur.EVENEMENTS = { "HONOR_XP_UPDATE", "HONOR_LEVEL_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
    "PLAYER_PVP_KILLS_CHANGED", "PLAYER_PVP_RANK_CHANGED", "CHAT_MSG_COMBAT_HONOR_GAIN", "HONOR_CURRENCY_UPDATE",
    "CURRENCY_DISPLAY_UPDATE" }

function BarreHonneur.surEvenement(e, ...)
    if e == "PLAYER_ENTERING_WORLD" then
        local connexion = ...
        -- Nouvelle session à la connexion ; au /reload, on garde.
        if connexion then
            etat.session = nil
            etat.dernier = nil
        end
    elseif e == "PLAYER_REGEN_ENABLED" then
        if blizzardEnAttente then masquerBlizzard() end
    end
end

local CLES = { barreHonneur = true, barreHonneurLargeur = true, honTextes = true, honMasquerBlizzard = true, honCouleur = true }

function BarreHonneur.appliquer(cle)
    if not cadre then return end
    if cle == "honMasquerBlizzard" or cle == "barreHonneur" then masquerBlizzard() end
    for _, w in ipairs({ cadre, copie }) do
        if cle == "honTexture" or cle == "honContour" then habiller(w) end
        if cle == "honContourTexte" then contourTexte(w) end
    end
    if CLES[cle] or cle == "positions" then BarreHonneur.maj() end
end
