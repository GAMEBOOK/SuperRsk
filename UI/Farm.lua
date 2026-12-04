-- Session de farm : la fenêtre (déplaçable, compacte, jamais imposée :
-- /sg farm ou le bouton du module) et l'écoute du jeu. Démarrer, Suspendre,
-- Nouvelle ; Moi ou Groupe ; le compte (total, à l'heure, or, objets),
-- dessous chaque objet ramassé, le plus précieux d'abord.
-- Calculs dans Core/Farm.lua.

local ADDON, ns = ...

local Farm = ns.Farm
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
local function R(cle) return ns.Reglages.get(cle) end
local function T() return ns.Theme end

local cadre
-- Taille réglable (poignée en bas à droite, ou les curseurs du module) :
-- largeur en pixels, nombre de lignes visibles.
local LIGNE, MAX_LIGNES, BAS, HAUT = 20, 14, 18, 100
local MIN_L, MAX_L = 220, 600
local LARGEUR, VISIBLES = 280, 8
local decalage, lignes = 0, {}

---------------------------------------------------------------------------
-- Prix et textes
---------------------------------------------------------------------------

local function prix(lien)
    local m = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(lien))
    return m or 0, ns.Jeu.prixHV(lien)
end

-- Montant court avec les pièces du jeu : « 12 po 34 pa » en icônes.
local PIECES = { "Interface\\MoneyFrame\\UI-GoldIcon", "Interface\\MoneyFrame\\UI-SilverIcon",
                 "Interface\\MoneyFrame\\UI-CopperIcon" }
local function piece(n, i) return ("%d|T%s:0:0:1:0|t"):format(n, PIECES[i]) end
function Farm.texteOr(c)
    c = math.floor(c or 0)
    local o, a, cu = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if o > 0 then return a > 0 and (piece(o, 1) .. " " .. piece(a, 2)) or piece(o, 1) end
    if a > 0 then return cu > 0 and (piece(a, 2) .. " " .. piece(cu, 3)) or piece(a, 2) end
    return piece(cu, 3)
end

local function duree(s)
    s = math.floor(s or 0)
    local h, m = math.floor(s / 3600), math.floor(s / 60) % 60
    if h > 0 then return ("%d h %02d"):format(h, m) end
    return ("%d min"):format(m)
end

-- Nom d'un joueur du groupe dans la couleur de sa classe.
local function nomColore(qui)
    if qui == "" then qui = UnitName("player") or "?" end
    local ok, _, classe = pcall(UnitClass, qui)
    local c = ok and classe and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classe]
    if c and c.colorStr then return "|c" .. c.colorStr .. qui .. "|r" end
    return qui
end

local function source()
    if Auctionator and Auctionator.API and Auctionator.API.v1 then return L["Prix : hôtel des ventes (Auctionator), sinon marchand."] end
    if TSM_API and TSM_API.GetCustomPriceValue then return L["Prix : hôtel des ventes (TSM), sinon marchand."] end
    return L["Prix du marchand. Avec Auctionator ou TSM, ceux de l'hôtel des ventes."]
end

---------------------------------------------------------------------------
-- Fenêtre
---------------------------------------------------------------------------

-- Compacte : une ligne de titre, une ligne de boutons, le résumé sur deux
-- lignes, puis une ligne fine par objet. Le détail (qui a eu quoi, prix
-- marchand et hôtel des ventes) est au survol.
local function groupe() return R("farmVue") == "groupe" end

local function dessiner()
    if not cadre or not cadre:IsShown() then return end
    local C = T()
    local s = Farm.session()
    local liste, tot = Farm.bilan(prix, groupe(), time())
    lignes = liste
    decalage = math.max(0, math.min(decalage, #lignes - VISIBLES))
    cadre.tot = tot

    local d = duree(tot.duree)
    if s.enCours then
        cadre.statut:SetText(d); cadre.statut:SetTextColor(C.rgb("vert"))
        cadre.principal.texte:SetText(L["Suspendre"]); cadre.principal.texte:SetTextColor(C.rgb("orange"))
        cadre.point:SetVertexColor(C.rgb("vert")); cadre.pulse:Play()
    elseif (s.cumul or 0) > 0 then
        cadre.statut:SetText(d); cadre.statut:SetTextColor(C.rgb("orange"))
        cadre.principal.texte:SetText(L["Reprendre"]); cadre.principal.texte:SetTextColor(C.rgb("vert"))
        cadre.point:SetVertexColor(C.rgb("orange")); cadre.pulse:Stop(); cadre.point:SetAlpha(1)
    else
        cadre.statut:SetText("")
        cadre.principal.texte:SetText(L["Démarrer"]); cadre.principal.texte:SetTextColor(C.rgb("vert"))
        cadre.point:SetVertexColor(C.rgb("textePale")); cadre.pulse:Stop(); cadre.point:SetAlpha(1)
    end
    cadre.vue.texte:SetText(groupe() and L["Groupe"] or L["Moi"])

    -- Résumé : total et rythme, puis or et objets.
    -- Rien à zéro : un montant ou un compte nul n'est pas écrit.
    cadre.total:SetText(tot.total > 0 and Farm.texteOr(tot.total) or "")
    cadre.heure:SetText((tot.parHeure or 0) > 0 and (Farm.texteOr(tot.parHeure) .. L["/h"]) or "")
    local morceaux = {}
    if tot.argent > 0 then
        morceaux[#morceaux + 1] = L["Or %s"]:format((groupe() and "~" or "") .. Farm.texteOr(tot.argent))
    end
    if tot.objets > 0 then
        morceaux[#morceaux + 1] = tot.objets == 1 and L["1 objet"] or L["%d objets"]:format(tot.objets)
    end
    cadre.detail:SetText(table.concat(morceaux, " · "))

    for i, l in ipairs(cadre.lignes) do
        local x = i <= VISIBLES and lignes[i + decalage] or nil
        l.donnee = x
        l:SetShown(x ~= nil)
        if x then
            local id = tonumber(x.lien:match("item:(%d+)"))
            local icone = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
            l.icone:SetTexture(icone or "Interface\\Icons\\INV_Misc_QuestionMark")
            l.nom:SetText(x.lien .. (x.n > 1 and (" |cffffffffx" .. x.n .. "|r") or ""))
            l.prix:SetText(x.valeur > 0 and Farm.texteOr(x.valeur) or "")
        end
    end
    local vide = #lignes == 0
    cadre.vide:SetShown(vide)
    if vide then
        cadre.vide:SetText(s.enCours and L["Farme : tout ce qui est ramassé s'affiche ici."]
            or L["Clique sur Démarrer, puis farme : tout ce qui est ramassé s'affiche ici."])
    end
    cadre.plus:SetText(#lignes > VISIBLES and ("+" .. (#lignes - VISIBLES - decalage)) or "")
end
Farm.dessiner = dessiner

local function creerLigne()
    local C = ns.Controles
    local l = CreateFrame("Button", nil, cadre)
    local survol = l:CreateTexture(nil, "BACKGROUND")
    survol:SetAllPoints()
    survol:SetColorTexture(T().rgb("flot"))
    survol:Hide()
    l.icone = l:CreateTexture(nil, "ARTWORK")
    l.icone:SetSize(16, 16)
    l.icone:SetPoint("LEFT", 2, 0)
    l.icone:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    l.prix = C.texte(l, "petit", "texte")
    l.prix:SetPoint("RIGHT", -4, 0)
    l.prix:SetJustifyH("RIGHT")
    l.nom = C.texte(l, "petit", "texte")
    l.nom:SetPoint("LEFT", l.icone, "RIGHT", 6, 0)
    l.nom:SetPoint("RIGHT", l.prix, "LEFT", -6, 0)
    l.nom:SetWordWrap(false)
    l:SetScript("OnEnter", function(self)
        survol:Show()
        local x = self.donnee
        if not x then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetHyperlink(x.lien)
        GameTooltip:AddLine(" ")
        if x.marchand > 0 then GameTooltip:AddDoubleLine(L["Chez le marchand"], Farm.texteOr(x.marchand), 0.7, 0.75, 0.8, 1, 1, 1) end
        if x.hv and x.hv > 0 then GameTooltip:AddDoubleLine(L["À l'hôtel des ventes"], Farm.texteOr(x.hv), 0.7, 0.75, 0.8, 1, 1, 1) end
        for _, p in ipairs(x.par or {}) do
            GameTooltip:AddDoubleLine(nomColore(p.qui), "x" .. p.n, 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() survol:Hide(); GameTooltip:Hide() end)
    -- Maj-clic : le lien dans la saisie du chat.
    l:SetScript("OnClick", function(self)
        local x = self.donnee
        if x and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(x.lien) end
    end)
    return l
end

-- Accrochée par son coin haut gauche : quand elle change de taille, elle
-- grandit ou rétrécit vers le bas et la droite, le haut ne bouge pas.
local function ancrerHaut()
    local g, h = cadre:GetLeft(), cadre:GetTop()
    if not (g and h) then return end
    cadre:ClearAllPoints()
    cadre:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", g, h)
end

-- Position retenue (centre, comme tous les cadres déplaçables) d'après la
-- place réelle de la fenêtre.
local function retenir()
    local cx, cy = cadre:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and cy and ux and uy) then return end
    SuperGuideDB.positions = SuperGuideDB.positions or {}
    SuperGuideDB.positions.farm = { cx - ux, cy - uy }
end

-- Met tout en place pour la largeur et le nombre de lignes voulus.
local function disposer(largeur, visibles)
    LARGEUR = math.floor(largeur or R("farmLargeur") or 280)
    VISIBLES = math.max(3, math.min(MAX_LIGNES, math.floor(visibles or R("farmLignes") or 8)))
    for i, l in ipairs(cadre.lignes) do
        l:SetSize(LARGEUR - 16, LIGNE - 1)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 8, -HAUT - (i - 1) * LIGNE)
        if i > VISIBLES then l:Hide() end
    end
    cadre.vide:SetWidth(LARGEUR - 24)
    if not cadre.sgRedim then
        ancrerHaut()
        cadre:SetSize(LARGEUR, HAUT + VISIBLES * LIGNE + BAS)
        retenir()
    end
end

-- Poignée : on tire, la largeur suit la souris et la hauteur se cale sur
-- des lignes entières ; lâchée, la taille est retenue.
local function lignesPour(h) return math.floor((h - HAUT - BAS) / LIGNE + 0.5) end

local function poignee()
    local g = CreateFrame("Button", nil, cadre)
    g:SetSize(12, 12)
    g:SetPoint("BOTTOMRIGHT", -2, 2)
    g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    cadre:SetResizable(true)
    if cadre.SetResizeBounds then
        cadre:SetResizeBounds(MIN_L, HAUT + 3 * LIGNE + BAS, MAX_L, HAUT + MAX_LIGNES * LIGNE + BAS)
    elseif cadre.SetMinResize then
        cadre:SetMinResize(MIN_L, HAUT + 3 * LIGNE + BAS); cadre:SetMaxResize(MAX_L, HAUT + MAX_LIGNES * LIGNE + BAS)
    end
    g:SetScript("OnMouseDown", function()
        cadre.sgRedim = true
        cadre:StartSizing("BOTTOMRIGHT")
    end)
    g:SetScript("OnMouseUp", function()
        if not cadre.sgRedim then return end
        cadre:StopMovingOrSizing()
        local l = math.floor((cadre:GetWidth() or LARGEUR) / 10 + 0.5) * 10
        local n = math.max(3, math.min(MAX_LIGNES, lignesPour(cadre:GetHeight() or 0)))
        cadre.sgRedim = nil
        ns.Reglages.set("farmLargeur", l)
        ns.Reglages.set("farmLignes", n)
        disposer(l, n)
        dessiner()
    end)
    cadre:SetScript("OnSizeChanged", function(self, w, h)
        if not self.sgRedim then return end
        disposer(w, lignesPour(h))
        dessiner()
    end)
    ns.Controles.infobulle(g, L["Taille"], L["Tire pour changer la largeur et le nombre de lignes."])
end

local function principal()
    local s = Farm.session()
    if s.enCours then Farm.pause(time()) else Farm.demarrer(time()) end
    dessiner()
end

local function nouvelle()
    local s = Farm.session()
    local vide = next(s.objets) == nil and (s.orMoi or 0) == 0
    local faire = function()
        local avant = s.enCours
        Farm.nouvelle()
        if avant then Farm.demarrer(time()) end
        decalage = 0
        dessiner()
    end
    if vide or not (ns.Menu and ns.Menu.confirmer) then return faire() end
    ns.Menu.confirmer(L["Effacer cette session de farm et en commencer une nouvelle ?"], faire)
end

local function petitBouton(texte, couleur, rappel, largeur)
    local b = ns.Controles.bouton(cadre, texte, couleur, rappel, largeur)
    b:SetHeight(20)
    return b
end

function Farm.creer()
    local C = ns.Controles
    cadre = CreateFrame("Frame", "SuperGuideFarm", UIParent)
    cadre:SetFrameStrata("DIALOG")
    cadre:SetClampedToScreen(true)
    T().fond(cadre, "panneau", 0.95, "bordFort")

    -- Ligne 1 : pastille, titre, durée, croix.
    cadre.point = cadre:CreateTexture(nil, "ARTWORK")
    cadre.point:SetTexture(T().MEDIA .. "RondPlein")
    cadre.point:SetSize(7, 7)
    cadre.point:SetPoint("TOPLEFT", 10, -14)
    cadre.pulse = cadre.point:CreateAnimationGroup()
    cadre.pulse:SetLooping("BOUNCE")
    local a = cadre.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1); a:SetToAlpha(0.3); a:SetDuration(0.9)
    cadre.titre = C.texte(cadre, "titre", "texte")
    cadre.titre:SetPoint("LEFT", cadre.point, "RIGHT", 6, 0)
    cadre.titre:SetText(L["Session de farm"])
    local fermer = petitBouton("X", "texteDoux", function() cadre:Hide() end, 20)
    fermer:SetPoint("TOPRIGHT", -6, -6)
    cadre.statut = C.texte(cadre, "petit", "texteDoux")
    cadre.statut:SetPoint("RIGHT", fermer, "LEFT", -6, 0)

    -- Ligne 2 : Démarrer / Suspendre, Nouvelle, Moi ou Groupe.
    cadre.principal = petitBouton(L["Démarrer"], "vert", principal, 74)
    cadre.principal:SetPoint("TOPLEFT", 8, -30)
    local nv = petitBouton(L["Nouvelle"], "texteDoux", nouvelle, 62)
    nv:SetPoint("LEFT", cadre.principal, "RIGHT", 4, 0)
    C.infobulle(nv, L["Nouvelle session"], L["Efface le compte et repart de zéro."])
    cadre.vue = petitBouton(L["Moi"], "accent", function()
        ns.Reglages.set("farmVue", groupe() and "moi" or "groupe")
        decalage = 0
        dessiner()
    end, 56)
    cadre.vue:SetPoint("TOPRIGHT", -8, -30)
    C.infobulle(cadre.vue, L["Moi ou Groupe"], L["Clic : passer de ce que tu ramasses (Moi) à tout ce que ton groupe ramasse (Groupe). L'or du groupe est estimé : ta part multipliée par le nombre de joueurs."])

    -- Résumé : total à gauche, à l'heure à droite ; or et objets dessous.
    local resume = CreateFrame("Frame", nil, cadre)
    resume:SetPoint("TOPLEFT", 8, -56)
    resume:SetPoint("TOPRIGHT", -8, -56)
    resume:SetHeight(34)
    cadre.total = C.texte(resume, "titre", "texte")
    cadre.total:SetPoint("TOPLEFT", 2, 0)
    cadre.heure = C.texte(resume, "titre", "accent")
    cadre.heure:SetPoint("TOPRIGHT", -2, 0)
    cadre.heure:SetJustifyH("RIGHT")
    cadre.detail = C.texte(resume, "petit", "texteDoux")
    cadre.detail:SetPoint("TOPLEFT", cadre.total, "BOTTOMLEFT", 0, -3)
    cadre.detail:SetPoint("RIGHT", resume, "RIGHT", -2, 0)
    cadre.detail:SetWordWrap(false)
    resume:EnableMouse(true)
    resume:SetScript("OnEnter", function(self)
        local tot = cadre.tot
        if not tot then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(L["Session de farm"], 1, 1, 1)
        local function ligne(nom, v)
            if (v or 0) > 0 then GameTooltip:AddDoubleLine(nom, Farm.texteOr(v), 0.7, 0.75, 0.8, 1, 1, 1) end
        end
        ligne(L["Total (or + objets)"], tot.total)
        ligne(L["Or"], tot.argent)
        ligne(L["Objets chez le marchand"], tot.marchand)
        if tot.aHV then ligne(L["Objets à l'hôtel des ventes"], tot.hv) end
        ligne(L["Par heure"], tot.parHeure)
        GameTooltip:AddLine(source(), 0.45, 0.48, 0.54, true)
        GameTooltip:Show()
    end)
    resume:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local trait = T().separateur(cadre)
    trait:SetPoint("TOPLEFT", 8, -HAUT + 4)
    trait:SetPoint("TOPRIGHT", -8, -HAUT + 4)

    cadre.lignes = {}
    for i = 1, MAX_LIGNES do cadre.lignes[i] = creerLigne() end
    cadre.vide = C.texte(cadre, "petit", "texteDoux")
    cadre.vide:SetPoint("TOP", 0, -HAUT - 14)
    cadre.vide:SetJustifyH("CENTER")
    cadre.plus = C.texte(cadre, "petit", "accent")
    cadre.plus:SetPoint("BOTTOMLEFT", 10, 4)

    cadre:EnableMouseWheel(true)
    cadre:SetScript("OnMouseWheel", function(_, delta)
        decalage = math.max(0, math.min(#lignes - VISIBLES, decalage - delta))
        dessiner()
    end)
    -- La durée et l'heure avancent : une fois par seconde, fenêtre ouverte.
    local ecoule = 0
    cadre:SetScript("OnUpdate", function(_, dt)
        ecoule = ecoule + (dt or 0)
        if ecoule >= 1 then ecoule = 0; dessiner() end
    end)
    cadre:SetScript("OnShow", function() ancrerHaut(); dessiner() end)

    poignee()
    disposer()
    ns.Reglages.ecouter(function(cle)
        if (cle == "farmLargeur" or cle == "farmLignes") and not cadre.sgRedim then
            disposer(); dessiner()
        end
    end)

    cadre:Hide()
    if ns.Deplacement then
        ns.Deplacement.inscrire(cadre, L["Session de farm"], "farm", { "CENTER", 0, 40 }, true)
        -- Après un déplacement, on la raccroche par le haut.
        cadre:HookScript("OnDragStop", function() ancrerHaut() end)
    end
    -- Pas dans UISpecialFrames : Échap (cible, sort annulé…) la fermait
    -- sans qu'on le veuille. Elle reste jusqu'à la croix ou /sg farm.
end

function Farm.ouvrir()
    if not cadre then return end
    if R("farmActif") ~= true then
        if ns.Menu and ns.Menu.ouvrir then ns.Menu.ouvrir("module:farm") end
        return
    end
    cadre:Show()
end

function Farm.basculer()
    if cadre and cadre:IsShown() then cadre:Hide() else Farm.ouvrir() end
end

---------------------------------------------------------------------------
-- Écoute du jeu (module allumé, session en cours)
---------------------------------------------------------------------------

local function textes()
    return { LOOT_ITEM_SELF = LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE = LOOT_ITEM_SELF_MULTIPLE,
             LOOT_ITEM = LOOT_ITEM, LOOT_ITEM_MULTIPLE = LOOT_ITEM_MULTIPLE }
end

local function joueurs()
    if IsInGroup and IsInGroup() and GetNumGroupMembers then return math.max(1, GetNumGroupMembers() or 1) end
    return 1
end

local function secret(v) return issecretvalue and issecretvalue(v) end

-- L'or : l'écart d'argent pendant un ramassage (fenêtre de butin ouverte,
-- ou un message de partage du groupe). Le courrier, la vente, les quêtes
-- n'en font pas partie.
local argent, ouvert, jusqua, suspens = nil, false, 0, nil

local function compterOr(gain)
    if Farm.argent(gain, joueurs()) then dessiner() end
end

local REACTIONS = {}
function REACTIONS.CHAT_MSG_LOOT(msg)
    if secret(msg) then return end
    local qui, lien, n = Farm.lireButin(msg, textes())
    if not lien then return end
    if qui ~= "" then
        if ns.ListeButin and ns.ListeButin.estMoi and ns.ListeButin.estMoi(qui) then qui = ""
        else qui = qui:gsub("%-.*$", "") end
    end
    if Farm.butin(qui, lien, n) then dessiner() end
end
function REACTIONS.LOOT_READY() ouvert = true end
REACTIONS.LOOT_OPENED = REACTIONS.LOOT_READY
function REACTIONS.LOOT_CLOSED() ouvert = false; jusqua = GetTime() + 3 end
function REACTIONS.CHAT_MSG_MONEY()
    jusqua = GetTime() + 2
    -- L'argent est peut-être arrivé juste avant le message.
    if suspens and GetTime() - suspens.t < 2 then compterOr(suspens.gain) end
    suspens = nil
end
function REACTIONS.PLAYER_MONEY()
    local m = GetMoney()
    local gain = m - (argent or m)
    argent = m
    if gain <= 0 then return end
    if ouvert or GetTime() < jusqua then compterOr(gain) else suspens = { gain = gain, t = GetTime() } end
end
function REACTIONS.GET_ITEM_INFO_RECEIVED() if cadre and cadre:IsShown() then dessiner() end end

function Farm.surEvenement(e, ...)
    if e == "PLAYER_LOGOUT" then
        -- Déconnexion ou /reload : le temps hors ligne ne compte pas.
        -- La fenêtre ouverte le reste au retour.
        local s = Farm.session()
        if s.enCours then Farm.pause(time()); s.reprendre = true end
        s.fenetre = cadre and cadre:IsShown() or nil
        return
    elseif e == "PLAYER_ENTERING_WORLD" then
        argent = GetMoney()
        local s = Farm.session()
        if s.reprendre then s.reprendre = nil; Farm.demarrer(time()) end
        if s.fenetre then s.fenetre = nil; Farm.ouvrir() end
        return
    end
    if R("farmActif") ~= true or not Farm.session().enCours then
        if e == "PLAYER_MONEY" then argent = GetMoney() end
        return
    end
    if REACTIONS[e] then REACTIONS[e](...) end
end

local ecoute = CreateFrame("Frame")
ecoute:SetScript("OnEvent", function(_, e, ...) Farm.surEvenement(e, ...) end)
for _, e in ipairs({ "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "PLAYER_MONEY", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED",
                     "GET_ITEM_INFO_RECEIVED", "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD" }) do
    ecoute:RegisterEvent(e)
end
