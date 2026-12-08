-- Agenda : le widget. En haut, « Agenda » et le temps avant le reset de la
-- semaine (survol : le reset du jour et tes autres persos ; clic : replier ;
-- + : nouvelle tâche). Dessous, une ligne par chose à suivre, le nom à
-- gauche, l'état à droite (vert = prêt, gris = fait). Clic sur une tâche :
-- cochée ou +1 ; clic droit : -1 ou supprimer. Données dans Core/Agenda.lua.
-- Aperçu : une copie (même construction) remplie d'un exemple.

local ADDON, ns = ...

local Agenda = ns.Agenda
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
local function R(cle) return ns.Reglages.get(cle) end
local function T() return ns.Theme end
local function C() return ns.Controles end

local widget, copie, fenetreTache, menu
local apercu = false
local H_LIGNE, PAD, ENTETE = 18, 10, 24
local L_MIN, L_MAX = 210, 330

-- Une couleur par état, pour la pastille et la valeur : ce qui t'attend
-- ressort (orange), ce qui est prêt brille (vert), ce qui est fait s'efface.
local COULEURS = { fait = "textePale", pret = "vert", attente = "repos", afaire = "orange", alerte = "rouge", info = "violet" }

---------------------------------------------------------------------------
-- Infobulle du titre : resets et autres persos
---------------------------------------------------------------------------

local COULEUR_CLASSE = function(classe)
    local c = classe and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classe]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function infobulleTitre(self)
    local t = ns.Jeu.maintenant()
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Agenda", 1, 0.82, 0)
    local s, j = ns.Jeu.secondesResetSemaine(), ns.Jeu.secondesResetJour()
    if s then GameTooltip:AddDoubleLine(L["Reset de la semaine"], Agenda.duree(s), 0.8, 0.8, 0.8, 1, 1, 1) end
    if j then GameTooltip:AddDoubleLine(L["Reset du jour"], Agenda.duree(j), 0.8, 0.8, 0.8, 1, 1, 1) end
    local c = Agenda.compteInstances(t)
    if c.jour > 0 then
        GameTooltip:AddDoubleLine(L["Instances aujourd'hui"], c.jour .. "/" .. Agenda.LIMITE_JOUR, 0.8, 0.8, 0.8, 1, 1, 1)
    end
    if R("agendaAlts") ~= false and self ~= copie then
        local alts = Agenda.resumeAlts(t)
        if #alts > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L["Tes autres persos"], 1, 0.82, 0)
            for _, a in ipairs(alts) do
                local r, g, b = COULEUR_CLASSE(a.classe)
                GameTooltip:AddLine(("%s |cff9aa3b2(%d)|r"):format(a.nom, a.niveau or 0), r, g, b)
                if a.texte ~= "" then
                    GameTooltip:AddLine("   " .. a.texte, a.pret and 0.25 or 0.7, a.pret and 0.88 or 0.75, a.pret and 0.48 or 0.8, true)
                end
            end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Clic : replier. Le + ajoute une tâche."], 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- Menu d'une tâche (clic droit)
---------------------------------------------------------------------------

local function fermerMenu() if menu then menu:Hide() end end

local function ouvrirMenu(ligne, id)
    local tache = Agenda.tache(id)
    if not tache then return end
    if not menu then
        menu = CreateFrame("Frame", "SuperGuideAgendaMenu", UIParent)
        menu:SetFrameStrata("DIALOG")
        menu:SetSize(130, 64)
        T().fond(menu, "panneau", 0.98, "bordFort")
        menu.moins = C().bouton(menu, "-1", "texte", function() Agenda.avancer(menu.id, -1); fermerMenu(); Agenda.afficher() end, 110)
        menu.moins:SetPoint("TOP", 0, -6)
        menu.suppr = C().bouton(menu, L["Supprimer"], "rouge", function()
            Agenda.supprimerTache(menu.id); fermerMenu(); Agenda.afficher()
        end, 110)
        -- Se ferme dès que la souris s'en éloigne un moment.
        local loin = 0
        menu:SetScript("OnUpdate", function(self, dt)
            if self:IsMouseOver(8, -8, -8, 8) then loin = 0 return end
            loin = loin + (dt or 0)
            if loin > 1 then self:Hide() end
        end)
        if UISpecialFrames then table.insert(UISpecialFrames, "SuperGuideAgendaMenu") end
    end
    menu.id = id
    local compteur = tache.total > 1
    menu.moins:SetShown(compteur)
    menu.suppr:ClearAllPoints()
    if compteur then menu.suppr:SetPoint("TOP", menu.moins, "BOTTOM", 0, -4) else menu.suppr:SetPoint("TOP", 0, -6) end
    menu:SetHeight(compteur and 64 or 36)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", ligne, "TOPRIGHT", 4, 0)
    menu:Show()
end

---------------------------------------------------------------------------
-- Fenêtre « nouvelle tâche » : nom, fréquence, nombre, pour qui
---------------------------------------------------------------------------

local NOMS_FREQ = { jour = L["Chaque jour"], semaine = L["Chaque semaine"], une = L["Une fois"] }

local function creerFenetreTache()
    local f = CreateFrame("Frame", "SuperGuideAgendaTache", UIParent)
    f:SetSize(360, 200)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    T().fond(f, "panneau", 0.98, "bordFort")
    local titre = C().texte(f, "titre", "texte")
    titre:SetPoint("TOPLEFT", 14, -12)
    titre:SetText(L["Nouvelle tâche"])
    f.nom = C().champ(f, 332, L["Nom de la tâche, puis Entrée"], nil, nil, function() f.valider() end)
    f.nom:SetPoint("TOPLEFT", 14, -36)
    f.nom:SetMaxLetters(40)
    f.nom:SetScript("OnEscapePressed", function() f:Hide() end)
    -- Fréquence : trois boutons, celui choisi en bleu.
    f.freqs = {}
    local x = 14
    for _, cle in ipairs(Agenda.FREQS) do
        local b = C().bouton(f, NOMS_FREQ[cle], "accent", function() f.freq = cle; f.maj() end, 108)
        b:SetPoint("TOPLEFT", x, -70)
        -- Le choix se voit au fond rempli, pas seulement à la couleur du texte.
        b.choisi = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        b.choisi:SetPoint("TOPLEFT", 1, -1)
        b.choisi:SetPoint("BOTTOMRIGHT", -1, 1)
        b.choisi:SetColorTexture(T().rgb("accent"))
        b.choisi:SetAlpha(0.28)
        x = x + 112
        f.freqs[cle] = b
    end
    local combien = C().texte(f, "petit", "texteDoux")
    combien:SetPoint("TOPLEFT", 14, -110)
    combien:SetText(L["Combien de fois"])
    f.total = C().champ(f, 60, "1", nil, nil, function() f.valider() end)
    f.total:SetPoint("LEFT", combien, "RIGHT", 10, 0)
    f.total:SetNumeric(true)
    f.total:SetMaxLetters(3)
    -- Case à cocher : la tâche vaut pour tous les persos, sauf si cochée.
    f.pour = CreateFrame("Button", nil, f)
    f.pour:SetSize(332, 22)
    f.pour:SetPoint("TOPLEFT", 14, -134)
    f.pour.boite = CreateFrame("Frame", nil, f.pour)
    f.pour.boite:SetSize(16, 16)
    f.pour.boite:SetPoint("LEFT")
    T().fond(f.pour.boite, "flot", 1, "bordFort")
    f.pour.coche = f.pour.boite:CreateTexture(nil, "OVERLAY")
    f.pour.coche:SetPoint("TOPLEFT", 3, -3)
    f.pour.coche:SetPoint("BOTTOMRIGHT", -3, 3)
    f.pour.coche:SetColorTexture(T().rgb("accent"))
    f.pour.texte = C().texte(f.pour, "petit", "texte")
    f.pour.texte:SetPoint("LEFT", f.pour.boite, "RIGHT", 8, 0)
    f.pour.texte:SetText(L["Pour ce perso seulement"])
    f.pour:SetScript("OnClick", function() f.seulMoi = not f.seulMoi; f.maj() end)
    local ajouter = C().bouton(f, L["Ajouter"], "vert", function() f.valider() end, 90)
    ajouter:SetPoint("BOTTOMRIGHT", -14, 12)
    local annuler = C().bouton(f, L["Annuler"], "texteDoux", function() f:Hide() end, 90)
    annuler:SetPoint("RIGHT", ajouter, "LEFT", -8, 0)
    function f.maj()
        for cle, b in pairs(f.freqs) do
            b.texte:SetTextColor(T().rgb(cle == f.freq and "texte" or "texteDoux"))
            b.choisi:SetShown(cle == f.freq)
        end
        f.pour.coche:SetShown(f.seulMoi == true)
    end
    function f.valider()
        local tache = Agenda.ajouterTache(f.nom:GetText(), f.freq, tonumber(f.total:GetText()) or 1, f.seulMoi)
        if not tache then f.nom:SetFocus() return end
        f:Hide()
        if R("agendaActif") ~= true then ns.Reglages.set("agendaActif", true) end
        Agenda.afficher()
    end
    if UISpecialFrames then table.insert(UISpecialFrames, "SuperGuideAgendaTache") end
    f:Hide()
    return f
end

function Agenda.nouvelleTache()
    if InCombatLockdown and InCombatLockdown() then return end
    fenetreTache = fenetreTache or creerFenetreTache()
    fenetreTache.freq, fenetreTache.seulMoi = "jour", false
    fenetreTache.nom:SetText("")
    fenetreTache.total:SetText("")
    fenetreTache.maj()
    fenetreTache:Show()
    fenetreTache.nom:SetFocus()
end

---------------------------------------------------------------------------
-- Le widget (le vrai et la copie de l'aperçu)
---------------------------------------------------------------------------

-- Les boutons du widget laissent glisser le widget (mode Déplacer et glisser direct).
local function relayerGlisser(b, w)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() local f = w:GetScript("OnDragStart"); if f then f(w) end end)
    b:SetScript("OnDragStop", function() local f = w:GetScript("OnDragStop"); if f then f(w) end end)
end

-- Le + n'apparaît qu'au survol du widget (titre, lignes ou bouton lui-même).
local function survolWidget(w)
    if not w.plus then return end
    local function maj() w.plus:SetAlpha((w:IsMouseOver() or w.plus:IsMouseOver()) and 1 or 0) end
    maj()
    C_Timer.After(0.05, maj)
end

local function ligne(w, i)
    if w.lignes[i] then return w.lignes[i] end
    local f = CreateFrame("Button", nil, w)
    f:SetHeight(H_LIGNE)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f.point = f:CreateTexture(nil, "ARTWORK")
    f.point:SetTexture(T().MEDIA .. "RondPlein")
    f.point:SetSize(7, 7)
    f.point:SetPoint("LEFT", 0, 0)
    -- Pulsation douce : seulement ce qui demande ton attention.
    f.pulse = f.point:CreateAnimationGroup()
    f.pulse:SetLooping("BOUNCE")
    local a = f.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.3)
    a:SetDuration(0.9)
    a:SetSmoothing("IN_OUT")
    f.texte = C().texte(f, "texte", "texte")
    f.texte:SetPoint("LEFT", f.point, "RIGHT", 7, 0)
    f.texte:SetWordWrap(false)
    f.valeur = C().texte(f, "texte", "texte")
    f.valeur:SetPoint("RIGHT")
    f.valeur:SetJustifyH("RIGHT")
    f.trait = T().separateur(f)
    f.trait:SetPoint("TOPLEFT", 0, 3)
    f.trait:SetPoint("TOPRIGHT", 0, 3)
    f.survol = f:CreateTexture(nil, "BACKGROUND")
    f.survol:SetPoint("TOPLEFT", -4, 0)
    f.survol:SetPoint("BOTTOMRIGHT", 4, 0)
    f.survol:SetColorTexture(1, 1, 1, 0.06)
    f.survol:Hide()
    f:SetScript("OnEnter", function(self)
        survolWidget(w)
        if w == copie then return end
        if self.detail then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.texte:GetText(), 1, 1, 1)
            for _, o in ipairs(self.detail) do
                local r, g, b = T().rgb(o.fini and "vert" or "texteDoux")
                GameTooltip:AddDoubleLine(o.texte, o.valeur, r, g, b, r, g, b)
            end
            GameTooltip:Show()
            return
        end
        if not self.tache then return end
        self.survol:Show()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.texte:GetText(), 1, 1, 1)
        GameTooltip:AddLine(L["Clic : fait (ou +1). Clic droit : -1, supprimer."], 0.7, 0.75, 0.8, true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function(self) self.survol:Hide(); GameTooltip:Hide(); survolWidget(w) end)
    f:SetScript("OnClick", function(self, bouton)
        if not self.tache or w == copie then return end
        if bouton == "RightButton" then ouvrirMenu(self, self.tache) return end
        Agenda.avancer(self.tache, 1)
        Agenda.afficher()
    end)
    relayerGlisser(f, w)
    w.lignes[i] = f
    return f
end

local function rendre(w, exemple)
    local t = ns.Jeu.maintenant()
    local reduit = not exemple and R("agendaReduit") == true
    local toutes = exemple and Agenda.exemple() or Agenda.lignes(t)
    local donnees = reduit and {} or toutes
    if w == widget then w:SetScale(tonumber(R("agendaTaille")) or 1) end
    local a = tonumber(R("agendaFond")) or 0.92
    w.fondTex:SetAlpha(a)
    w.bordTex:SetAlpha(a)
    local s = exemple and (2 * 86400 + 5 * 3600) or ns.Jeu.secondesResetSemaine()
    w.reset:SetText(s and L["reset dans %s"]:format(Agenda.duree(s)) or "")
    w.titre:SetText("Agenda" .. (reduit and (" |cff9aa3b2(" .. #toutes .. ")|r") or ""))
    w.plus:SetShown(not exemple)
    -- Largeur : la plus longue ligne, bornée. Replié, la même qu'ouvert
    -- (vu en jeu : le bloc changeait de largeur en se repliant).
    local largeur = (w.titre:GetStringWidth() or 60) + (w.reset:GetStringWidth() or 40) + 40
    for i, d in ipairs(toutes) do
        local f = ligne(w, i)
        f.texte:SetText(d.texte)
        f.valeur:SetText(d.valeur or "")
        largeur = math.max(largeur, (f.texte:GetStringWidth() or 0) + (f.valeur:GetStringWidth() or 0) + 34)
    end
    largeur = math.min(L_MAX, math.max(L_MIN, largeur + 2 * PAD))
    local y, section = -(PAD + ENTETE), nil
    for i, d in ipairs(donnees) do
        local f = ligne(w, i)
        local nouvelle = section ~= nil and d.section ~= section
        if nouvelle then y = y - 6 end
        section = d.section
        f.trait:SetShown(nouvelle)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", PAD, y)
        f:SetWidth(largeur - 2 * PAD)
        f.texte:SetWidth(largeur - 2 * PAD - (f.valeur:GetStringWidth() or 30) - 24)
        local couleur = COULEURS[d.etat] or "texte"
        f.texte:SetTextColor(T().rgb(d.etat == "fait" and "textePale" or "texte"))
        f.valeur:SetTextColor(T().rgb(couleur))
        f.point:SetVertexColor(T().rgb(couleur))
        local pulser = d.etat == "pret" or d.etat == "alerte"
        if pulser then
            if not f.pulse:IsPlaying() then f.pulse:Play() end
        else
            f.pulse:Stop()
            f.point:SetAlpha(d.etat == "fait" and 0.5 or 1)
        end
        f.tache = d.tache
        f.detail = d.detail
        f:Show()
        y = y - H_LIGNE
    end
    for i = #donnees + 1, #w.lignes do w.lignes[i]:Hide(); w.lignes[i].tache = nil end
    w.vide:SetShown(not reduit and #donnees == 0)
    if not reduit and #donnees == 0 then y = y - H_LIGNE end
    -- Replié : 32 de haut, comme les autres blocs.
    local h = reduit and 32 or (-y + PAD - 2)
    if w == widget and ns.Deplacement and ns.Deplacement.redimensionner then
        ns.Deplacement.redimensionner(w, "agenda", largeur, h)
    else
        w:SetSize(largeur, h)
    end
    w:Show()
end

function Agenda.afficher()
    if widget then
        if R("agendaActif") == true then
            rendre(widget, false)
        else
            widget:Hide()
            fermerMenu()
        end
    end
    if copie then
        if apercu then rendre(copie, true) else copie:Hide() end
    end
end

local function construire(nom)
    local w = CreateFrame("Frame", nom, UIParent)
    w.lignes = {}
    w:SetSize(L_MIN, 60)
    w:SetFrameStrata("MEDIUM")
    w:SetClampedToScreen(true)
    w.fondTex, w.bordTex = T().fond(w, "panneau", 0.92, "bordFort")
    -- Titre : zone cliquable (replier) avec son infobulle.
    local entete = CreateFrame("Button", nil, w)
    entete:SetPoint("TOPLEFT", PAD - 2, -PAD + 4)
    entete:SetPoint("TOPRIGHT", -PAD - 20, -PAD + 4)
    entete:SetHeight(ENTETE - 2)
    entete:RegisterForClicks("LeftButtonUp")
    w.titre = C().texte(entete, "titre", "accent")
    w.titre:SetPoint("LEFT", 2, 0)
    w.reset = C().texte(entete, "petit", "texteDoux")
    w.reset:SetPoint("RIGHT", 0, 0)
    w.reset:SetJustifyH("RIGHT")
    entete:SetScript("OnEnter", function(self) survolWidget(w); infobulleTitre(self) end)
    entete:SetScript("OnLeave", function() GameTooltip:Hide(); survolWidget(w) end)
    entete:SetScript("OnClick", function()
        if w == copie or (ns.Deplacement and ns.Deplacement.ouvert and ns.Deplacement.ouvert()) then return end
        ns.Reglages.set("agendaReduit", R("agendaReduit") ~= true)
    end)
    relayerGlisser(entete, w)
    w.entete = entete
    w.plus = CreateFrame("Button", nil, w)
    w.plus:SetSize(18, 18)
    w.plus:SetPoint("TOPRIGHT", -PAD + 4, -PAD + 3)
    w.plus.texte = C().texte(w.plus, "titre", "texteDoux")
    w.plus.texte:SetPoint("CENTER")
    w.plus.texte:SetText("+")
    w.plus:SetScript("OnClick", function() Agenda.nouvelleTache() end)
    w.plus:SetScript("OnEnter", function(self)
        survolWidget(w)
        self.texte:SetTextColor(T().rgb("accent"))
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Ajouter une tâche"], 1, 1, 1)
        GameTooltip:Show()
    end)
    w.plus:SetScript("OnLeave", function(self) self.texte:SetTextColor(T().rgb("texteDoux")); GameTooltip:Hide(); survolWidget(w) end)
    w.plus:SetAlpha(0)
    w:SetScript("OnEnter", function() survolWidget(w) end)
    w:SetScript("OnLeave", function() survolWidget(w) end)
    w.vide = C().texte(w, "petit", "texteDoux")
    w.vide:SetPoint("TOPLEFT", PAD, -(PAD + ENTETE))
    w.vide:SetText(L["Rien à suivre pour l'instant. Le + ajoute une tâche."])
    w:Hide()
    return w
end

function Agenda.vitrine()
    if not copie then
        copie = construire(nil)
        if apercu then Agenda.afficher() end
    end
    return copie, "agenda", true
end

function Agenda.apercu(oui)
    apercu = oui and true or false
    Agenda.afficher()
end

function Agenda.recentrer()
    if widget and ns.Deplacement then ns.Deplacement.remettre("agenda"); Agenda.afficher() end
end

function Agenda.basculer() ns.Reglages.set("agendaActif", R("agendaActif") ~= true) end

---------------------------------------------------------------------------
-- Événements du jeu
---------------------------------------------------------------------------

local ecoute

---------------------------------------------------------------------------
-- Partage avec tes autres comptes (voir Core/Agenda.lua) : un message
-- quand tes recharges changent, un à la connexion. Groupe et guilde.
---------------------------------------------------------------------------

local function secret(v) return issecretvalue and issecretvalue(v) end

local function jeton()
    if not BNGetInfo then return "" end
    local ok, _, tag = pcall(BNGetInfo)
    if ok and type(tag) == "string" and not secret(tag) then return Agenda.empreinte(tag) end
    return ""
end

local function deMoi(j, envoyeur)
    local mien = jeton()
    if mien ~= "" and j == mien then return true end
    return ns.SwapGroupe and ns.SwapGroupe.connu and ns.SwapGroupe.connu(envoyeur) and true or false
end

local function canaux()
    local l = {}
    if IsInRaid and IsInRaid() then l[#l + 1] = "RAID" elseif IsInGroup and IsInGroup() then l[#l + 1] = "PARTY" end
    if IsInGuild and IsInGuild() then l[#l + 1] = "GUILD" end
    return l
end

local function envoyer(msg)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    for _, c in ipairs(canaux()) do pcall(C_ChatInfo.SendAddonMessage, Agenda.PREFIXE, msg, c) end
end

-- Envoie ma fiche seulement si elle a changé depuis le dernier envoi
-- (ou si un de mes persos la demande).
local dernierEnvoi
local function partager(force)
    local ok, p, cle = pcall(Agenda.moi)
    if not ok or not p then return end
    local msg = Agenda.coder(cle, p, jeton())
    local sansMaj = msg:gsub("^(E1;[^;]*;[^;]*;[^;]*;[^;]*;[^;]*;)%d+", "%1")
    if not force and sansMaj == dernierEnvoi then return end
    dernierEnvoi = sansMaj
    envoyer(msg)
end

local partageDemande = false
local function partagerBientot(force)
    if partageDemande then return end
    partageDemande = true
    C_Timer.After(5, function() partageDemande = false; partager(force) end)
end

local function surMessage(prefixe, msg, canal, envoyeur)
    if prefixe ~= Agenda.PREFIXE or secret(msg) or secret(envoyeur) or type(msg) ~= "string" then return end
    local j = msg:match("^Q;(.*)$")
    if j then
        if deMoi(j, envoyeur) then partagerBientot(true) end
        return
    end
    if Agenda.recevoir(msg, function(jj) return deMoi(jj, envoyeur) end) then Agenda.afficher() end
end

local demande = false
local function plusTard()
    if demande then return end
    demande = true
    C_Timer.After(1, function()
        demande = false
        pcall(Agenda.relever)
        Agenda.afficher()
        partagerBientot()
    end)
end


local function surEvenement(_, e, ...)
    if R("agendaActif") ~= true then return end
    local t = ns.Jeu.maintenant()
    if e == "CHAT_MSG_ADDON" then
        surMessage(...)
        return
    elseif e == "GROUP_ROSTER_UPDATE" then
        -- Groupé avec d'autres persos (multibox) : on s'échange les fiches.
        if not partageDemande and IsInGroup and IsInGroup() then
            partageDemande = true
            C_Timer.After(5, function() partageDemande = false; envoyer("Q;" .. jeton()); partager(true) end)
        end
        return
    elseif e == "PLAYER_ENTERING_WORLD" then
        -- À la connexion : je demande les fiches de mes autres persos.
        if (...) then C_Timer.After(10, function() envoyer("Q;" .. jeton()); partager(true) end) end
        Agenda.entrer(ns.Jeu.instanceCarte(), t)
        ns.Jeu.demanderVerrous()
        plusTard()
    elseif e == "CHAT_MSG_SYSTEM" then
        if ns.Jeu.estMessageReset((...)) then Agenda.reinitialise() end
    elseif e == "UPDATE_INSTANCE_INFO" then
        pcall(Agenda.releverVerrous, t)
        Agenda.afficher()
    elseif e == "UPDATE_MOUSEOVER_UNIT" or e == "PLAYER_TARGET_CHANGED" or e == "NAME_PLATE_UNIT_ADDED" or e == "UNIT_HEALTH" then
        local unite = e == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or (e == "PLAYER_TARGET_CHANGED" and "target" or (...))
        if type(unite) ~= "string" then return end
        if R("agendaBoss") == true and (unite == "target" or unite == "mouseover" or unite:find("^nameplate")) then
            local pnj, nom = ns.Jeu.creatureMorte(unite)
            if pnj and Agenda.mort(pnj, nom, t) then Agenda.afficher() end
        end
        if e == "UNIT_HEALTH" or not Agenda.db().dedans then return end
        local ex = ns.Jeu.guidCreature(unite)
        if ex then Agenda.voirExemplaire(ex, t) end
    elseif e == "UNIT_SPELLCAST_SUCCEEDED" then
        local unite, _, sort = ...
        if unite == "player" and Agenda.suivi(sort) then plusTard() end
    elseif e == "SPELL_UPDATE_COOLDOWN" then
        -- Ce client donne le sort : on ne relève que pour ceux qu'on suit.
        if Agenda.suivi((...)) then plusTard() end
    elseif e == "BAG_UPDATE_COOLDOWN" then
        if not (InCombatLockdown and InCombatLockdown()) then plusTard() end
    elseif e == "QUEST_TURNED_IN" then
        ns.Jeu.plusTard(2, plusTard)
    else
        plusTard()
    end
end

-- Toutes les 30 s : comptes à rebours, et le rappel avant le reset.
local function tic()
    if R("agendaActif") ~= true then return end
    local t = ns.Jeu.maintenant()
    local ok, reste, s = pcall(Agenda.aRappeler, t)
    if ok and reste then
        ns.Jeu.message(L["Reset de la semaine dans %s. Encore à faire : %s."]:format(Agenda.duree(s), table.concat(reste, ", ")))
    end
    Agenda.afficher()
end

function Agenda.appliquer(cle)
    if type(cle) ~= "string" or not cle:match("^agenda") then return end
    if cle == "agendaActif" and R("agendaActif") == true then
        ns.Jeu.demanderVerrous()
        pcall(Agenda.relever)
    end
    Agenda.afficher()
end

function Agenda.creer()
    widget = construire("SuperGuideAgenda")
    widget:EnableMouse(true)
    if ns.Deplacement then
        ns.Deplacement.inscrire(widget, "Agenda", "agenda", { "TOPRIGHT", -260, -230 })
    end
    ecoute = CreateFrame("Frame")
    for _, e in ipairs(Agenda.EVENEMENTS) do ecoute:RegisterEvent(e) end
    for _, e in ipairs({ "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "UNIT_HEALTH", "SPELL_UPDATE_COOLDOWN", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE" }) do ecoute:RegisterEvent(e) end
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, Agenda.PREFIXE) end
    ecoute:SetScript("OnEvent", surEvenement)
    C_Timer.NewTicker(30, tic)
    if R("agendaActif") == true then pcall(Agenda.relever) end
    Agenda.afficher()
end
