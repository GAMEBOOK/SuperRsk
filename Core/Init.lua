-- Démarrage : chaque module est lancé, puis les événements du jeu lui sont branchés.

local ADDON, ns = ...

local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

local evenements = CreateFrame("Frame")

-- Démarre un module sans que son erreur éventuelle arrête les suivants :
-- elle part dans le gestionnaire d'erreurs du jeu (BugSack…).
local function lancer(f, ...)
    local ok, err = pcall(f, ...)
    if not ok then (geterrorhandler and geterrorhandler() or print)(err) end
end

-- Inscrit un événement s'il existe sur ce client (un nom inconnu lèverait
-- une erreur et couperait toutes les inscriptions suivantes).
local function inscrire(e)
    if C_EventUtils and C_EventUtils.IsEventValid and not C_EventUtils.IsEventValid(e) then return end
    pcall(evenements.RegisterEvent, evenements, e)
end

-- Propositions d'équipement : une vérification par image au plus.
local VERIFIER = {
    BAG_UPDATE_DELAYED = true, PLAYER_LEVEL_UP = true, PLAYER_REGEN_ENABLED = true,
    PLAYER_EQUIPMENT_CHANGED = true,
}
local verifEnAttente = false
local function demanderVerif()
    if verifEnAttente then return end
    verifEnAttente = true
    C_Timer.After(0, function()
        verifEnAttente = false
        ns.Equipement.verifier()
    end)
end
local CLES_EQUIPEMENT = { proposerEquipement = true, equipBoE = true, choisirRecompense = true, equipFleches = true }

-- Barre d'XP : un redessin par image au plus.
local BARRE_XP = {}
for _, e in ipairs(ns.BarreXP.EVENEMENTS) do BARRE_XP[e] = true end
local barreEnAttente = false
local function demanderBarre()
    if barreEnAttente then return end
    barreEnAttente = true
    C_Timer.After(0, function()
        barreEnAttente = false
        ns.BarreXP.maj()
    end)
end

-- Barre de réputation : pareil.
local BARRE_REP = {}
for _, e in ipairs(ns.BarreRep.EVENEMENTS) do BARRE_REP[e] = true end
local repEnAttente = false
local function demanderRep()
    if repEnAttente then return end
    repEnAttente = true
    C_Timer.After(0, function()
        repEnAttente = false
        ns.BarreRep.maj()
    end)
end

-- Barre d'honneur : pareil.
local BARRE_HON = {}
for _, e in ipairs(ns.BarreHonneur.EVENEMENTS) do BARRE_HON[e] = true end
local honEnAttente = false
local function demanderHonneur()
    if honEnAttente then return end
    honEnAttente = true
    C_Timer.After(0, function()
        honEnAttente = false
        ns.BarreHonneur.maj()
    end)
end

-- Données de l'ancien module Guide (retiré) : effacées une fois pour toutes.
local ANCIENS_COMPTE = { "echelle", "opacite", "texte", "nbApercu", "apercu", "verrou", "muet",
    "flecheCachee", "flecheEchelle", "carteEtapes", "carteNbEtapes", "autoAccepter", "autoRendre",
    "sauterAbsentes", "autoDialogues", "styleSSF", "quetesGroupe", "guideActif", "volsAuto",
    "fenetre", "fleche" }
local ANCIENS_PERSO = { "guide", "termines", "recents", "etape", "coches", "passees", "sautes",
    "absentes", "parallele", "signaux", "swapAlts", "swapConnus" }

function ns.purgerAnciennes(compte, perso)
    for _, k in ipairs(ANCIENS_COMPTE) do compte[k] = nil end
    for _, k in ipairs(ANCIENS_PERSO) do perso[k] = nil end
end

-- Au lancement : addons à installer pour profiter de tous les modules.
-- Dit une fois ; redit seulement si un nouvel addon vient à manquer.
function ns.signalerDependances(db)
    local manque = ns.Reglages.dependancesManquantes()
    local deja = type(db.depsSignales) == "table" and db.depsSignales or {}
    local suivants, nouveau, morceaux = {}, false, {}
    for _, d in ipairs(manque) do
        suivants[d.addon] = true
        if not deja[d.addon] then nouveau = true end
        morceaux[#morceaux + 1] = L["%s (module %s)"]:format(d.addon, table.concat(d.modules, ", "))
    end
    db.depsSignales = suivants
    if not nouveau then return false end
    ns.Jeu.message(L["Pour profiter de tous les modules, installe aussi : %s. Disponibles sur CurseForge."]:format(table.concat(morceaux, ", ")))
    return true
end

-- Un module allumé sans l'addon dont il a besoin : on le dit tout de suite.
function ns.rappelerDependance(cle, v)
    if v ~= true then return end
    for _, m in ipairs(ns.Reglages.MODULES) do
        local a = m.interrupteur == cle and ns.Reglages.manquant(m)
        if a then
            ns.Jeu.message(L["%s a besoin de l'addon %s : installe-le et active-le, sinon ce module ne fait rien."]:format(m.titre, a))
        end
    end
end

local function demarrer()
    SuperGuideDB = SuperGuideDB or {}
    SuperGuideCharDB = SuperGuideCharDB or {}
    ns.purgerAnciennes(SuperGuideDB, SuperGuideCharDB)

    for _, e in ipairs(ns.Quetes.evenements) do inscrire(e) end
    inscrire("ITEM_DATA_LOAD_RESULT")
    inscrire("TAXIMAP_OPENED")

    if ns.Minimap then lancer(ns.Minimap.creer) end

    lancer(ns.Proposition.creer)
    lancer(ns.Proposition.brancherInfobulle)
    lancer(ns.FlechesSacs.creer)
    ns.Equipement.surProposition = ns.Proposition.montrer
    -- Tous les déclencheurs de la vérification, dont l'objet ramassé (sacs).
    for e in pairs(VERIFIER) do inscrire(e) end
    ns.Reglages.ecouter(function(cle) if CLES_EQUIPEMENT[cle] then demanderVerif() end end)
    demanderVerif()

    lancer(ns.BarreXP.creer)
    for _, e in ipairs(ns.BarreXP.EVENEMENTS) do inscrire(e) end
    ns.Reglages.ecouter(ns.BarreXP.appliquer)
    C_Timer.NewTicker(1, ns.BarreXP.tic)

    lancer(ns.BarreRep.creer)
    for _, e in ipairs(ns.BarreRep.EVENEMENTS) do inscrire(e) end
    ns.Reglages.ecouter(ns.BarreRep.appliquer)
    C_Timer.NewTicker(5, ns.BarreRep.tic)

    lancer(ns.BarreHonneur.creer)
    for _, e in ipairs(ns.BarreHonneur.EVENEMENTS) do inscrire(e) end
    ns.Reglages.ecouter(ns.BarreHonneur.appliquer)
    C_Timer.NewTicker(5, ns.BarreHonneur.tic)
    inscrire("PLAYER_REGEN_DISABLED")

    lancer(ns.Butin.creer)
    lancer(ns.ListeButin.creer)
    ns.Reglages.ecouter(ns.Butin.appliquer)
    ns.Reglages.ecouter(ns.ListeButin.appliquer)

    lancer(ns.Rangs.creer)
    ns.Reglages.ecouter(ns.Rangs.appliquer)

    lancer(ns.Marqueurs.creer)
    ns.Reglages.ecouter(ns.Marqueurs.appliquer)

    lancer(ns.Tir.creer)
    ns.Reglages.ecouter(ns.Tir.appliquer)

    lancer(ns.SwapGroupe.creer)
    ns.Reglages.ecouter(ns.SwapGroupe.appliquer)
    for _, e in ipairs({ "CHAT_MSG_ADDON", "PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE", "GROUP_LEFT" }) do inscrire(e) end

    lancer(ns.PingSpy.creer)
    lancer(ns.VH.creer)
    lancer(ns.Tsquid.creer)
    ns.Reglages.ecouter(ns.VH.appliquer)
    for _, e in ipairs({ "PLAYER_PVP_KILLS_CHANGED", "PLAYER_GUILD_UPDATE", "INSPECT_READY", "INSPECT_HONOR_UPDATE",
                     "UPDATE_MOUSEOVER_UNIT", "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED" }) do inscrire(e) end
    ns.Reglages.ecouter(ns.PingSpy.appliquer)

    lancer(ns.Graphismes.rendreBrume)
    lancer(ns.Graphismes.synchroniser)
    ns.Reglages.ecouter(ns.Graphismes.appliquer)
    inscrire("CVAR_UPDATE")
    inscrire("WEATHER_CHANGED")
    -- À la connexion, la météo arrive après le chargement.
    for _, d in ipairs({ 5, 15 }) do ns.Jeu.plusTard(d, ns.Graphismes.surMeteo) end

    lancer(ns.Vols.creer)
    ns.Reglages.ecouter(ns.Vols.appliquer)

    for e in pairs(ns.Marchand.evenements) do inscrire(e) end

    lancer(ns.Peche.creer)
    lancer(ns.Menage.creer)
    lancer(ns.TenuesUI.creer)
    ns.Reglages.ecouter(function(cle)
        if cle == "tenuesActif" then ns.Tenues.evaluer(); ns.TenuesUI.actualiser() end
    end)
    ns.Reglages.ecouter(ns.Peche.appliquerInterface)

    lancer(ns.Bienvenue.demarrer)
    lancer(ns.Nouveautes.demarrer)
    lancer(ns.Usure.creer)
    lancer(ns.Poubelle.creer)
    for _, e in ipairs(ns.Usure.EVENEMENTS) do inscrire(e) end
    ns.Reglages.ecouter(ns.Usure.appliquer)
    lancer(ns.Monnaies.creer)
    for _, e in ipairs(ns.Monnaies.EVENEMENTS) do inscrire(e) end
    ns.Reglages.ecouter(ns.Monnaies.appliquer)
    lancer(ns.Fabrication.creer)
    ns.Reglages.ecouter(ns.Fabrication.appliquer)
    lancer(ns.Agenda.creer)
    lancer(ns.Farm.creer)
    lancer(ns.Achat.creer)
    lancer(ns.Barres.creer)
    lancer(ns.CinemaUI.creer)
    ns.Reglages.ecouter(ns.Agenda.appliquer)

    ns.Reglages.ecouter(ns.rappelerDependance)
    lancer(function() ns.signalerDependances(SuperGuideDB) end)

    -- Section des raccourcis clavier (Échap > Raccourcis > SuperRsk).
    BINDING_HEADER_SUPERGUIDE = "SuperRsk"
end

local USURE = {}
for _, e in ipairs(ns.Usure.EVENEMENTS) do USURE[e] = true end
local MONNAIES = {}
for _, e in ipairs(ns.Monnaies.EVENEMENTS) do MONNAIES[e] = true end

evenements:SetScript("OnEvent", function(_, e, ...)
    if VERIFIER[e] then demanderVerif() end
    -- Le niveau n'est pas toujours à jour pendant l'événement : on revérifie.
    if e == "PLAYER_LEVEL_UP" then C_Timer.After(1, demanderVerif) end
    if USURE[e] then ns.Usure.verifier() end
    if MONNAIES[e] then ns.Monnaies.surEvenement() end
    if ns.Marchand.evenements[e] then ns.Marchand.evenements[e](...); return end
    if BARRE_REP[e] and ns.BarreRep.maj then
        ns.BarreRep.surEvenement(e, ...)
        demanderRep()
    end
    if BARRE_HON[e] and ns.BarreHonneur.maj then
        ns.BarreHonneur.surEvenement(e, ...)
        demanderHonneur()
    end
    if BARRE_XP[e] and ns.BarreXP.maj then
        ns.BarreXP.surEvenement(e, ...)
        demanderBarre()
    end
    -- Seulement nos chargements réussis : un échec redemandé à chaque
    -- vérification tournerait en boucle à chaque image.
    if e == "ITEM_DATA_LOAD_RESULT" then
        local id, ok = ...
        if ok and ns.Jeu.chargementAttendu(id) then demanderVerif() end
    end
    if e == "WEATHER_CHANGED" then
        -- Relu un peu après : le jeu peut prévenir avant d'avoir mis à jour la météo.
        ns.Graphismes.surMeteo()
        ns.Jeu.plusTard(2, ns.Graphismes.surMeteo)
        return
    end
    if e == "CVAR_UPDATE" then
        ns.Graphismes.surCvar((...))
        return
    end
    if e == "CHAT_MSG_ADDON" then
        ns.SwapGroupe.surMessage(...)
        ns.VH.surMessage(...)
        return
    elseif e == "PLAYER_PVP_KILLS_CHANGED" then
        ns.VH.surVictoire()
        return
    elseif e == "PLAYER_GUILD_UPDATE" then
        ns.VH.rafraichir()
        return
    elseif e == "INSPECT_READY" or e == "INSPECT_HONOR_UPDATE" then
        ns.VH.surInspection(e == "INSPECT_READY" and (...) or nil)
        return
    elseif e == "UPDATE_MOUSEOVER_UNIT" then
        ns.VH.croiser("mouseover")
        return
    elseif e == "PLAYER_TARGET_CHANGED" then
        ns.VH.croiser("target")
        return
    elseif e == "NAME_PLATE_UNIT_ADDED" then
        if type((...)) == "string" then ns.VH.croiser((...)) end
        return
    elseif e == "PARTY_INVITE_REQUEST" then
        ns.SwapGroupe.surInvitation((...))
        return
    elseif e == "GROUP_LEFT" then
        ns.SwapGroupe.surGroupeQuitte()
        return
    elseif e == "GROUP_ROSTER_UPDATE" then
        ns.SwapGroupe.noterGroupe()
        ns.SwapGroupe.reglerButin()
        ns.VH.surGroupe()
        if ns.SwapGroupe.rafraichir then ns.SwapGroupe.rafraichir() end
        return
    end
    if e == "PLAYER_LOGIN" then
        demarrer()
    elseif e == "TAXIMAP_OPENED" then
        ns.Vols.surCarteVol()
    elseif e == "PLAYER_REGEN_DISABLED" then
        -- Pas de fenêtre de réglages en combat.
        if ns.Menu and ns.Menu.ouvert() then ns.Menu.fermer() end
        -- Les cadres protégés ne bougent plus en combat : on quitte le mode Déplacement
        -- (après le menu : chaque cadre revient bien à sa place).
        if ns.Deplacement.ouvert() then ns.Deplacement.annuler() end
    elseif e == "PLAYER_REGEN_ENABLED" then
        ns.Graphismes.sortieCombat()
    else
        ns.Quetes.surEvenement(e, ...)
    end
end)
evenements:RegisterEvent("PLAYER_LOGIN")

---------------------------------------------------------------------------
-- /rsk (ou /rsk menu) : le menu · /rsk move : mode Déplacement
-- /rsk tir : armement mesuré du tir auto / de la baguette
-- /rsk spe : arbre retenu par Auto Equip et d'où il vient (diagnostic)
-- /rsk sacs : objets des sacs qu'Auto Equip marque d'une flèche
-- /rsk dr : effets néfastes de la cible lus par un addon (test d'un suivi des DR)
---------------------------------------------------------------------------

-- Touche d'une tenue Auto Sets (Bindings.xml).
function SuperRsk_Tenue(i) if ns.TenuesUI then ns.TenuesUI.touche(i) end end

-- /rsk (nom propre à SuperRsk : ne se mélange pas avec la commande d'un
-- autre add-on).
SLASH_SUPERRSK1 = "/rsk"
SLASH_SUPERRSK2 = "/srsk"
SlashCmdList.SUPERRSK = function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    if arg == "" or arg == "menu" or arg == "options" or arg == "config" then
        ns.Menu.basculer()
    elseif arg == "spe" or arg == "spé" or arg == "spec" or arg == "arbre" then
        for _, ligne in ipairs(ns.Equipement.diagnostic()) do ns.Jeu.message(ligne) end
    elseif arg == "sacs" or arg == "bags" then
        local n = 0
        for lien, e in pairs(ns.Equipement.etats) do
            n = n + 1
            ns.Jeu.message(("%s  +%.1f %%%s"):format(lien, e.gain * 100,
                e.niveau and (" · " .. L["au niveau %d"]:format(e.niveau)) or ""))
        end
        if n == 0 then ns.Jeu.message(L["Aucune amélioration dans tes sacs."]) end
    elseif arg == "peche" or arg == "pêche" or arg == "fish" then
        for _, ligne in ipairs(ns.Peche.diagnostic()) do ns.Jeu.message(ligne) end
    elseif arg == "menage" or arg == "ménage" or arg == "quetes" or arg == "quêtes" then
        ns.Menage.basculer()
    elseif arg == "menage ?" or arg == "ménage ?" then
        for _, ligne in ipairs(ns.Menage.expliquer()) do ns.Jeu.message(ligne) end
    elseif arg == "agenda" or arg == "todo" then
        ns.Agenda.basculer()
    elseif arg == "agenda +" or arg == "todo +" then
        ns.Agenda.nouvelleTache()
    elseif arg == "cinema" or arg == "cinéma" or arg == "cine" or arg == "ciné" then
        ns.CinemaUI.basculer()
    elseif arg == "farm" or arg == "session" then
        ns.Farm.basculer()
    elseif arg == "tenues" or arg == "tenue" or arg == "sets" or arg == "set" then
        ns.TenuesUI.basculer()
    elseif arg:match("^tenue ") or arg:match("^set ") then
        ns.TenuesUI.parNom(arg:match("^%S+%s+(.+)$"))
    elseif arg == "bienvenue" or arg == "welcome" then
        ns.Bienvenue.ouvrir()
    elseif arg == "nouveautes" or arg == "nouveautés" or arg == "news" then
        ns.Nouveautes.ouvrir()
    elseif arg == "fog" or arg == "brume" or arg == "brouillard" then
        ns.Graphismes.basculerBrume()
    elseif arg == "photo" then
        ns.Photo.basculer()
    elseif arg == "dr" then
        for _, ligne in ipairs(ns.Jeu.releveAuras("target")) do ns.Jeu.message(ligne) end
    elseif arg == "move" then
        ns.Deplacement.ouvrir()
    elseif arg == "tir" then
        if ns.Tir and ns.Tir.rapport then ns.Tir.rapport() end
    else
        ns.Jeu.message(L["Commande inconnue : %s (/rsk, /rsk move, agenda, farm, tir, spe, sacs, peche, menage, dr)."]:format(arg))
        ns.Menu.basculer()
    end
end
