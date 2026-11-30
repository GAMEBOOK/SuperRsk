-- Ménage des objets de quête : la fenêtre (déplaçable). Une ligne par objet,
-- comme une liste sur un site : au survol, « Jeter » et « Garder » (ne plus
-- proposer). Le jeu ne laisse détruire qu'un objet à la fois, et seulement
-- par le joueur : « Jeter » le met dans la main, la ligne guide la suite
-- (clic dans le vide, puis Oui) et disparaît dès que l'objet est détruit.
-- Les objets sûrs d'abord, puis ceux à vérifier. Onglets : à trier, écartés.
-- Décisions dans Core/Menage.lua.

local ADDON, ns = ...

local Menage = ns.Menage
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

local cadre
local LARGEUR, LIGNE, VISIBLES, HAUT = 560, 38, 9, 52
-- surs, incertains : les objets proposés ; ecartes : ceux mis de côté (vue
-- « écartés ») ; lignes : ce qui est affiché (titres de groupe et objets).
local surs, incertains, ecartes, lignes = {}, {}, {}, {}
local decalage, voirIncertains, vueEcartes = 0, true, false
local enMain          -- entrée dont l'objet est dans la main du joueur
local enExemple = false

local function T() return ns.Theme end

local function texteObjet(o)
    return o.lien .. (o.nombre and o.nombre > 1 and (" |cffffffffx" .. o.nombre .. "|r") or "")
end

local function composer()
    lignes = {}
    if vueEcartes then
        for _, e in ipairs(ecartes) do lignes[#lignes + 1] = { entree = e, ecarte = true } end
    else
        -- Les sûrs d'abord, puis ceux à vérifier : la raison sous le nom
        -- suffit à les distinguer (pas de titre de groupe).
        for _, e in ipairs(surs) do lignes[#lignes + 1] = { entree = e } end
        for _, e in ipairs(incertains) do lignes[#lignes + 1] = { entree = e } end
    end
    decalage = math.max(0, math.min(decalage, #lignes - VISIBLES))
end

-- Toast sous le titre : « Jeté : [Patte de loup] x8 ».
local function annoncer(texte, couleur)
    if not cadre then return end
    cadre.toast:SetText(texte)
    cadre.toast:SetTextColor(T().rgb(couleur or "vert"))
    cadre.toast:SetAlpha(1)
    cadre.toastFin = GetTime() + 3
    cadre.source:Hide()   -- même ligne, en bas : le message passe devant
end

local function dessiner()
    if not cadre then return end
    local C = T()
    if cadre.saisie then cadre.saisie:Hide() end
    if vueEcartes then
        cadre.titre:SetText(L["Objets que tu as écartés"])
        cadre.sousTitre:SetText(L["Ils ne sont plus proposés. « Proposer à nouveau » les remet dans la liste."])
    else
        cadre.titre:SetText(L["Ménage des objets de quête"])
        local t
        if #surs > 0 then t = L["%d objets ne servent plus : jette-les un par un, ou garde-les."]:format(#surs)
        elseif #incertains > 0 then t = L["Rien de sûr à jeter. %d objets à vérifier toi-même avant de les jeter."]:format(#incertains)
        else t = L["Tes sacs sont propres : aucun objet de quête terminée."] end
        cadre.sousTitre:SetText(t)
    end
    for i, l in ipairs(cadre.lignes) do
        local d = lignes[i + decalage]
        l.donnee = d
        l:SetShown(d ~= nil)
        if d then
            local titre = d.titre ~= nil
            l.groupe:SetShown(titre)
            l.icone:SetShown(not titre)
            l.nom:SetShown(not titre)
            l.raison:SetShown(not titre)
            l.fondMain:Hide()
            l.voir = nil   -- boutons : discrets, pleins au survol (OnUpdate du cadre)
            if titre then
                local fleche = d.repli and (voirIncertains and "  -" or "  +") or ""
                l.groupe:SetText(("%s (%d)%s"):format(d.titre, d.nombre, fleche))
                l.groupe:SetTextColor(C.rgb(d.couleur))
            else
                local e, o = d.entree, d.entree.objet
                l.icone:SetTexture(o.icone or "Interface\\Icons\\INV_Misc_QuestionMark")
                l.nom:SetText(texteObjet(o))
                if d.ecarte then
                    local note = Menage.note(o.id)
                    l.raison:SetText(note or L["Écarté : jamais proposé"])
                    l.raison:SetTextColor(C.rgb(note and "texte" or "textePale"))
                    l.jeter.texte:SetText("Note")
                    l.jeter.texte:SetTextColor(C.rgb("accent"))
                    l.garder.texte:SetText(L["Reproposer"])
                elseif enMain == e then
                    l.fondMain:Show()
                    l.raison:SetText(L["Dans ta main : clique dans le vide, puis sur Oui"])
                    l.raison:SetTextColor(C.rgb("orange"))
                    l.jeter.texte:SetText(L["Annuler"])
                    l.jeter.texte:SetTextColor(C.rgb("rouge"))
                    l.garder.texte:SetText(L["Garder"])
                else
                    l.raison:SetText(e.sur and e.raison or L["à vérifier : aucune quête connue ne l'utilise"])
                    l.raison:SetTextColor(C.rgb(e.sur and "vert" or "textePale"))
                    l.jeter.texte:SetText(L["Jeter"])
                    l.jeter.texte:SetTextColor(C.rgb("rouge"))
                    l.garder.texte:SetText(L["Garder"])
                end
            end
        end
    end
    cadre.vide:SetShown(#lignes == 0)
    cadre.vide:SetText(vueEcartes and L["Aucun objet écarté dans tes sacs."] or L["Rien à jeter. Bon jeu !"])
    local n = Menage.nbEcartes and Menage.nbEcartes() or 0
    -- Onglets : l'actif en couleur d'accent.
    cadre.ongletListe.texte:SetText(L["À trier (%d)"]:format(#surs + #incertains))
    cadre.ongletEcartes.texte:SetText(L["Écartés (%d)"]:format(n))
    cadre.ongletListe.texte:SetTextColor(C.rgb(vueEcartes and "texteDoux" or "accent"))
    cadre.ongletEcartes.texte:SetTextColor(C.rgb(vueEcartes and "accent" or "texteDoux"))
    cadre.plus:SetText(#lignes > VISIBLES and L["Molette pour voir la suite"] or "")
    cadre.source:SetText(ns.Jeu.questieCharge() and L["Garder : l'objet ne sera plus proposé."]
        or L["Sans Questie, seuls les objets sûrs sont proposés. Installe Questie pour en trouver plus."])
end

-- Relit les sacs et les quêtes, sans bouger la liste (pas de retour en haut).
local function relire()
    if enExemple then return end
    surs, incertains = {}, {}
    for _, e in ipairs(Menage.liste()) do
        if e.sur then surs[#surs + 1] = e else incertains[#incertains + 1] = e end
    end
    ecartes = Menage.ecartesDansSacs()
    -- L'objet en main garde sa ligne (même entrée) tant qu'il est là.
    if enMain then
        local garde = false
        for _, liste in ipairs({ surs, incertains }) do
            for i, e in ipairs(liste) do
                if e.objet.lien == enMain.objet.lien and e.objet.sac == enMain.objet.sac
                    and e.objet.case == enMain.objet.case then
                    liste[i] = enMain
                    garde = true
                end
            end
        end
        if not garde then enMain = nil end
    end
    composer()
    dessiner()
    if boutonSacs then aTrier, surs_ = #surs + #incertains, #surs; majBouton() end
end

local rouvrir = false
function Menage.ouvrir()
    if not cadre then return end
    if InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) then
        rouvrir = true
        ns.Jeu.message(L["Pas pendant un combat : le ménage s'ouvrira à la fin du combat."])
        return
    end
    if not cadre:IsShown() then
        voirIncertains, vueEcartes, decalage, enMain = true, false, 0, nil
    end
    enExemple = false
    cadre:Show()
    relire()
end

function Menage.basculer()
    if cadre and cadre:IsShown() then cadre:Hide() else Menage.ouvrir() end
end

-- Mode photo : la vraie fenêtre, remplie d'objets d'exemple (rien ne se
-- jette). Rend le cadre ; oui = false remet la fenêtre comme avant.
local function exemple(nom, icone, nombre, sur, raison)
    return { objet = { lien = "|cffffffff[" .. nom .. "]|r", icone = "Interface\\Icons\\" .. icone, nombre = nombre },
             sur = sur, raison = raison }
end
function Menage.exemple(oui)
    if not cadre then return nil end
    if not oui then
        enExemple = false
        surs, incertains, ecartes, lignes = {}, {}, {}, {}
        cadre:Hide()
        return cadre
    end
    enExemple, voirIncertains, vueEcartes, decalage = true, true, false, 0
    surs = {
        exemple("Sealed Letter", "INV_Letter_15", 1, true, L["sa quête est terminée"]),
        exemple("Wolf Paw", "INV_Misc_MonsterClaw_04", 8, true, L["sa quête est terminée"]),
        exemple("Murloc Fin", "INV_Misc_Fish_14", 6, true, L["toutes ses quêtes sont terminées"]),
    }
    incertains = { exemple("Old Map Fragment", "INV_Misc_Map_01", 1, false, L["aucune quête en cours n'en parle"]) }
    enMain = surs[2]
    composer()
    cadre:Show()
    dessiner()
    return cadre
end

-- « Jeter » : l'objet dans la main ; la ligne guide. Recliquer : annuler.
local function surJeter(e)
    if enExemple or not e then return end
    if enMain == e then
        if CursorHasItem and CursorHasItem() then ClearCursor() end
        enMain = nil
        dessiner()
        return
    end
    if not Menage.jeter(e) then
        annoncer(L["%s a bougé dans tes sacs : liste relue."]:format(texteObjet(e.objet)), "orange")
        relire()
        return
    end
    enMain = e
    dessiner()
    ns.Controles.aideJeter(function() return Menage.parti(e) end, function() end)
end

local function surGarder(d)
    if enExemple or not d then return end
    local o = d.entree.objet
    if d.ecarte then
        Menage.reproposer(o.id)
        annoncer(L["%s sera de nouveau proposé."]:format(texteObjet(o)), "accent")
    else
        if enMain == d.entree then
            if CursorHasItem and CursorHasItem() then ClearCursor() end
            enMain = nil
        end
        Menage.ecarter(o.id)
        annoncer(L["%s ne sera plus proposé. Note possible dans « Objets écartés »."]:format(texteObjet(o)), "texteDoux")
    end
    relire()
end

-- Note sur un objet écarté : un champ posé sur la ligne ; Entrée garde,
-- Échap annule. La note s'affiche ensuite dans l'infobulle de l'objet.
local noteDe
local function ouvrirNote(l, d)
    local s = cadre.saisie
    noteDe = d.entree.objet
    s:ClearAllPoints()
    s:SetPoint("LEFT", l.icone, "RIGHT", 10, 0)
    s:SetText(Menage.note(noteDe.id) or "")
    s:Show()
    s:SetFocus()
end

local function garderNote()
    local s = cadre.saisie
    if not noteDe then s:Hide(); return end
    Menage.noter(noteDe.id, s:GetText())
    annoncer(Menage.note(noteDe.id) and L["Note gardée : elle s'affiche dans l'infobulle de l'objet."]
        or L["Note effacée."], "accent")
    noteDe = nil
    s:ClearFocus()
    s:Hide()
    dessiner()
end

local function creerLigne(i)
    local C = ns.Controles
    local l = CreateFrame("Button", nil, cadre)
    l:SetSize(LARGEUR - 24, LIGNE - 4)
    l:SetPoint("TOPLEFT", 12, -HAUT - (i - 1) * LIGNE)
    local survol = l:CreateTexture(nil, "BACKGROUND")
    survol:SetAllPoints()
    survol:SetColorTexture(T().rgb("flot"))
    survol:Hide()
    l.fondMain = l:CreateTexture(nil, "BACKGROUND", nil, 1)
    l.fondMain:SetAllPoints()
    l.fondMain:SetColorTexture(1, 0.72, 0.29, 0.12)
    l.fondMain:Hide()
    l.groupe = C.texte(l, "titre", "vert")
    l.groupe:SetPoint("BOTTOMLEFT", 4, 6)
    l.icone = l:CreateTexture(nil, "ARTWORK")
    l.icone:SetSize(26, 26)
    l.icone:SetPoint("LEFT", 6, 0)
    l.icone:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    l.nom = C.texte(l, "texte", "texte")
    l.nom:SetPoint("TOPLEFT", l.icone, "TOPRIGHT", 10, 1)
    l.nom:SetWidth(330)
    l.nom:SetJustifyH("LEFT")
    l.nom:SetWordWrap(false)
    l.raison = C.texte(l, "petit", "texteDoux")
    l.raison:SetPoint("BOTTOMLEFT", l.icone, "BOTTOMRIGHT", 10, -1)
    l.raison:SetWidth(330)
    l.raison:SetJustifyH("LEFT")
    l.raison:SetWordWrap(false)
    l.garder = C.bouton(l, L["Garder"], "texteDoux", function(b) surGarder(b:GetParent().donnee) end, 90)
    l.garder:SetPoint("RIGHT", -4, 0)
    C.infobulle(l.garder, L["Garder : ne plus proposer"], L["Cet objet ne te sera plus jamais proposé (accès de raid, souvenir...). Tu peux le reproposer en bas de la fenêtre."])
    l.jeter = C.bouton(l, L["Jeter"], "rouge", function(b)
        local d = b:GetParent().donnee
        if d and d.ecarte then ouvrirNote(b:GetParent(), d); return end
        surJeter(d and d.entree)
    end, 80)
    l.jeter:SetPoint("RIGHT", l.garder, "LEFT", -6, 0)
    l.jeter.texte:SetTextColor(T().rgb("rouge"))
    C.infobulle(l.jeter, L["Jeter"], L["L'objet va dans ta main : clique dans le vide (hors des fenêtres), puis sur Oui. Le jeu ne permet de détruire qu'un objet à la fois."])
    -- Clic sur un titre « À vérifier » : déplier ou replier.
    l:SetScript("OnClick", function(self)
        local d = self.donnee
        if d and d.repli then
            voirIncertains = not voirIncertains
            composer()
            dessiner()
        end
    end)
    l:SetScript("OnEnter", function(self)
        local d = self.donnee
        if not d then return end
        if d.repli then survol:Show() end
        local o = d.entree and d.entree.objet
        if not (o and o.sac) then return end
        survol:Show()
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetBagItem(o.sac, o.case)
        GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() survol:Hide(); GameTooltip:Hide() end)
    return l
end

-- Infobulle de tout objet (sacs, banque, chat...) : ta note, « gardé », ou
-- le motif de notre liste (« à garder · accès à Onyxia »).
local function surObjet(tt)
    if not (tt and tt.GetItem and tt.AddLine) then return end
    local ok, _, lien = pcall(tt.GetItem, tt)
    local id = ok and lien and tonumber(lien:match("item:(%d+)"))
    local texte, couleur = Menage.ligneInfobulle(id)
    if not texte then return end
    tt:AddLine("|cff" .. T().hex.accent .. "SuperRsk|r : " .. texte, T().rgb(couleur))
    tt:Show()
end

function Menage.brancherInfobulle()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, surObjet)
    else
        for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
            if tt and tt.HookScript then tt:HookScript("OnTooltipSetItem", surObjet) end
        end
    end
end

function Menage.creer()
    local C = ns.Controles
    cadre = CreateFrame("Frame", "SuperGuideMenage", UIParent)
    cadre:SetSize(LARGEUR, HAUT + VISIBLES * LIGNE + 40)
    cadre:SetFrameStrata("DIALOG")
    cadre:SetClampedToScreen(true)
    T().fond(cadre, "panneau", 0.97, "bordFort")
    cadre.titre = C.texte(cadre, "titre", "texte")
    cadre.titre:SetPoint("TOPLEFT", 14, -12)
    cadre.sousTitre = C.texte(cadre, "petit", "texteDoux")
    cadre.sousTitre:SetPoint("TOPLEFT", cadre.titre, "BOTTOMLEFT", 0, -4)
    local fermer = C.bouton(cadre, "X", "texteDoux", function() cadre:Hide() end, 24)
    fermer:SetPoint("TOPRIGHT", -10, -10)
    cadre.toast = C.texte(cadre, "petit", "vert")
    cadre.toast:SetPoint("BOTTOMRIGHT", -14, 14)
    cadre.toast:SetJustifyH("RIGHT")
    cadre.toast:SetWidth(LARGEUR * 0.55)
    cadre.toast:SetWordWrap(false)

    cadre.lignes = {}
    for i = 1, VISIBLES do cadre.lignes[i] = creerLigne(i) end
    cadre.vide = C.texte(cadre, "texte", "texteDoux")
    cadre.vide:SetPoint("TOP", 0, -HAUT - 30)

    cadre:EnableMouseWheel(true)
    cadre:SetScript("OnMouseWheel", function(_, delta)
        decalage = math.max(0, math.min(#lignes - VISIBLES, decalage - delta))
        dessiner()
    end)

    cadre.saisie = C.champ(cadre, 250, L["Ta note, puis Entrée"], nil, nil, garderNote)
    cadre.saisie:SetFrameLevel(cadre:GetFrameLevel() + 20)
    cadre.saisie:SetMaxLetters(80)
    cadre.saisie:SetScript("OnEscapePressed", function(self) noteDe = nil; self:ClearFocus(); self:Hide() end)
    cadre.saisie:Hide()

    cadre.source = C.texte(cadre, "petit", "textePale")
    cadre.source:SetPoint("BOTTOMLEFT", 14, 14)
    cadre.plus = C.texte(cadre, "petit", "accent")
    cadre.plus:SetPoint("BOTTOMRIGHT", -14, 30)
    -- Onglets en haut, à gauche de la croix : la liste, les objets écartés.
    local function onglet(ecartes)
        return function()
            if vueEcartes == ecartes then return end
            vueEcartes, decalage = ecartes, 0
            relire()
        end
    end
    cadre.ongletEcartes = C.bouton(cadre, L["Écartés (%d)"]:format(0), "accent", onglet(true), 110)
    cadre.ongletEcartes:SetPoint("RIGHT", fermer, "LEFT", -10, 0)
    cadre.ongletListe = C.bouton(cadre, L["À trier (%d)"]:format(0), "accent", onglet(false), 110)
    cadre.ongletListe:SetPoint("RIGHT", cadre.ongletEcartes, "LEFT", -6, 0)

    -- Toast qui s'efface ; objet en main lâché (Échap, clic droit) : la
    -- ligne revient à la normale.
    cadre:SetScript("OnUpdate", function(self)
        for _, l in ipairs(self.lignes) do
            -- Boutons toujours là (on les trouve), discrets ; pleins sur la
            -- ligne survolée et sur celle de l'objet en main.
            local d = l:IsShown() and l.donnee
            local voir = d and d.entree and (l:IsMouseOver() or enMain == d.entree) and true or false
            if voir ~= l.voir then
                l.voir = voir
                l.jeter:SetShown(d and d.entree and true or false)
                l.garder:SetShown(d and d.entree and true or false)
                l.jeter:SetAlpha(voir and 1 or 0.45)
                l.garder:SetAlpha(voir and 1 or 0.45)
            end
        end
        if self.toastFin then
            local reste = self.toastFin - GetTime()
            if reste <= 0 then self.toast:SetText(""); self.toastFin = nil; self.source:Show()
            elseif reste < 1 then self.toast:SetAlpha(reste) end
        end
        if enMain and not enExemple and not (CursorHasItem and CursorHasItem())
            and not (StaticPopup_FindVisible and (StaticPopup_FindVisible("DELETE_ITEM")
                or StaticPopup_FindVisible("DELETE_QUEST_ITEM") or StaticPopup_FindVisible("DELETE_GOOD_ITEM")
                or StaticPopup_FindVisible("DELETE_GOOD_QUEST_ITEM"))) then
            local e = enMain
            enMain = nil
            if Menage.parti(e) then annoncer(L["Jeté : %s."]:format(texteObjet(e.objet))) end
            relire()
        end
    end)

    cadre:Hide()
    if ns.Deplacement then
        ns.Deplacement.inscrire(cadre, L["Ménage des objets de quête"], "menage", { "CENTER", 0, 40 }, true)
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "SuperGuideMenage") end   -- Échap la ferme
    Menage.brancherInfobulle()
    Menage.creerBoutonSacs()
    -- Index des quêtes de Questie, construit doucement après la connexion.
    ns.Jeu.plusTard(20, function() pcall(ns.Jeu.lancerIndexQuestie) end)
end

---------------------------------------------------------------------------
-- Bouton « Ménage (n) » sur la fenêtre des sacs : posé en haut à droite de
-- celle qui est ouverte (EllesmereUI Bags, Baganator, sacs du jeu), visible
-- seulement s'il y a des objets à trier. Le compte est refait à l'ouverture
-- des sacs et quand ils changent, pas à chaque image.
---------------------------------------------------------------------------

local boutonSacs, hote
local hotes, derniereRecherche, aChercher = {}, -10, true
local aTrier, surs_ = 0, 0
local FIXES = { "EUI_BagsWindowFrame", "ContainerFrameCombinedBags", "ContainerFrame1" }
local PREFIXES = { "^Baganator_SingleViewBackpackViewFrame", "^Baganator_CategoryViewBackpackViewFrame" }

-- Fenêtres de sacs connues (celles de Baganator portent un suffixe : on les
-- cherche par leur nom, seulement quand des sacs s'ouvrent sans fenêtre
-- connue, au plus toutes les 3 s).
local function chercherHotes()
    hotes = {}
    for _, n in ipairs(FIXES) do if _G[n] then hotes[#hotes + 1] = _G[n] end end
    if _G.Baganator then
        for k, v in pairs(_G) do
            if type(k) == "string" and type(v) == "table" and k:sub(1, 10) == "Baganator_" then
                for _, p in ipairs(PREFIXES) do
                    -- La fenêtre elle-même (posée sur l'écran), pas ses
                    -- textes ou boutons qui portent le même début de nom.
                    if k:find(p) and type(v.GetObjectType) == "function" and v.GetParent
                        and v:GetParent() == UIParent and v.GetFrameStrata then
                        table.insert(hotes, 1, v)
                    end
                end
            end
        end
    end
    derniereRecherche = GetTime()
    aChercher = false
end

local function hoteVisible()
    for _, h in ipairs(hotes) do if h:IsShown() and h:IsVisible() then return h end end
    if aChercher and GetTime() - derniereRecherche > 3 then
        chercherHotes()
        for _, h in ipairs(hotes) do if h:IsShown() and h:IsVisible() then return h end end
    end
end

local function compter()
    aTrier, surs_ = 0, 0
    if ns.Reglages.get("menageBoutonSacs") == false then return end
    local ok, l = pcall(Menage.liste)
    if not ok then return end
    for _, e in ipairs(l) do
        aTrier = aTrier + 1
        if e.sur then surs_ = surs_ + 1 end
    end
end

local function majBouton()
    local b = boutonSacs
    if not b then return end
    local h = ns.Reglages.get("menageBoutonSacs") ~= false and aTrier > 0 and hoteVisible()
    if not h then
        if b:IsShown() then b:Hide() end
        hote = nil
        return
    end
    if h ~= hote then
        hote = h
        b:ClearAllPoints()
        b:SetPoint("BOTTOMRIGHT", h, "TOPRIGHT", -4, 2)
        b:SetFrameStrata(h:GetFrameStrata())
        b:SetFrameLevel(h:GetFrameLevel() + 20)
    end
    b.texte:SetText(L["Ménage (%d)"]:format(aTrier))
    b.texte:SetTextColor(T().rgb(surs_ > 0 and "vert" or "texteDoux"))
    b:SetWidth((b.texte:GetStringWidth() or 60) + 24)
    if not b:IsShown() then b:Show() end
end

function Menage.creerBoutonSacs()
    local C = ns.Controles
    boutonSacs = C.bouton(UIParent, L["Ménage (%d)"]:format(0), "accent", function() Menage.ouvrir() end)
    boutonSacs:Hide()
    C.infobulle(boutonSacs, L["Ménage des objets de quête"],
        L["Les objets de quête de tes sacs à trier : jette ceux qui ne servent plus, garde les autres. En vert : certains ne servent sûrement plus."])
    -- Sacs ouverts ou non : vérifié 4 fois par seconde (léger), compte refait
    -- quand une fenêtre de sacs apparaît.
    -- Des sacs s'ouvrent : une fenêtre encore inconnue peut être apparue.
    for _, f in ipairs({ "ToggleAllBags", "OpenAllBags", "ToggleBackpack", "OpenBackpack", "ToggleBag" }) do
        if type(_G[f]) == "function" then hooksecurefunc(f, function() aChercher = true end) end
    end
    local veille, ecoule, ouverts = CreateFrame("Frame"), 0, false
    veille:SetScript("OnUpdate", function(_, dt)
        ecoule = ecoule + (dt or 0)
        if ecoule < 0.25 then return end
        ecoule = 0
        local h = hoteVisible()
        if h and not ouverts then compter() end
        ouverts = h ~= nil
        majBouton()
    end)
end

function Menage.majBoutonSacs() compter(); majBouton() end

-- Une quête rendue : un peu après (sacs et journal à jour), on signale.
-- Sacs changés, fenêtre ouverte : la liste suit tout de suite.
local f = CreateFrame("Frame")
f:RegisterEvent("QUEST_TURNED_IN")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("BAG_UPDATE_DELAYED")
f:SetScript("OnEvent", function(_, e)
    if e == "QUEST_TURNED_IN" then
        ns.Jeu.plusTard(2, function() pcall(Menage.verifier); if boutonSacs and hote then Menage.majBoutonSacs() end end)
    elseif e == "BAG_UPDATE_DELAYED" then
        if boutonSacs and hote then Menage.majBoutonSacs() end
        if cadre and cadre:IsShown() and not enExemple then
            if enMain and Menage.parti(enMain) then
                annoncer(L["Jeté : %s."]:format(texteObjet(enMain.objet)))
                enMain = nil
            end
            relire()
        end
    elseif e == "PLAYER_REGEN_DISABLED" then
        if cadre and cadre:IsShown() then cadre:Hide(); rouvrir = true end
    elseif e == "PLAYER_REGEN_ENABLED" then
        if rouvrir then rouvrir = false; Menage.ouvrir() end
        if Menage.enAttente then ns.Jeu.plusTard(1, function() pcall(Menage.verifier) end) end
    end
end)
