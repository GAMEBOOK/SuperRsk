-- Cinématique UI : toute l'interface cachée d'un coup (comme Alt + Z), sauf
-- ce que tu gardes (ta barre de vie, ta cible, SuperKili) et un petit bouton
-- pour revenir. Une fenêtre du jeu ouverte (Échap, sacs, carte, marchand,
-- invitation, discussion) ramène l'interface le temps de t'en servir.
-- Ici, la logique pure ; l'affichage est dans UI/Cinema.lua.

local ADDON, ns = ...

local Cinema = {}
ns.Cinema = Cinema

-- Ce qui reste à l'écran, par réglage : des noms de cadres du jeu ou d'add-ons.
Cinema.GARDES = {
    { cle = "cinemaVie", cadres = { "PlayerFrame" } },
    { cle = "cinemaCible", cadres = { "TargetFrame" } },
    { cle = "cinemaSuperKili", cadres = { "SuperKiliStrip", "SuperKiliBarre" } },
}

-- Noms des cadres à garder selon les réglages (get = Reglages.get).
function Cinema.aGarder(get)
    local noms = {}
    for _, g in ipairs(Cinema.GARDES) do
        if get(g.cle) ~= false then
            for _, n in ipairs(g.cadres) do noms[#noms + 1] = n end
        end
    end
    return noms
end

-- Fenêtres qui ramènent l'interface : celles-ci, plus toutes celles que le
-- jeu ferme avec Échap (UISpecialFrames) et ses grands panneaux
-- (UIPanelWindows). Ainsi les fenêtres des autres add-ons comptent aussi.
Cinema.FENETRES = {
    "GameMenuFrame", "StaticPopup1", "StaticPopup2", "StaticPopup3", "StaticPopup4",
    "WorldMapFrame", "ContainerFrameCombinedBags", "LootFrame", "ReadyCheckFrame",
    "LFDRoleCheckPopup", "SuperGuideMenu", "SuperGuideTenues", "SuperGuideBienvenue",
    "SuperGuideNouveautes",
    -- Fenêtres des PNJ et du jeu (le client moderne ne les range pas toutes
    -- dans UIPanelWindows).
    "GossipFrame", "QuestFrame", "MerchantFrame", "BankFrame", "MailFrame",
    "OpenMailFrame", "ClassTrainerFrame", "TaxiFrame", "FlightMapFrame",
    "AuctionHouseFrame", "AuctionFrame", "TradeFrame", "TradeSkillFrame",
    "ProfessionsFrame", "CraftFrame", "ItemTextFrame", "TabardFrame",
    "GuildRegistrarFrame", "PetitionFrame", "PetStableFrame", "StableFrame",
    "CharacterFrame", "SpellBookFrame", "PlayerSpellsFrame", "PlayerTalentFrame",
    "TalentFrame", "ClassTalentFrame", "FriendsFrame", "QuestLogFrame",
    "CommunitiesFrame", "GuildFrame", "PVEFrame", "LFGParentFrame", "HelpFrame",
    "SettingsPanel", "InterfaceOptionsFrame", "VideoOptionsFrame",
    "KeyBindingFrame", "MacroFrame", "AddonList", "InspectFrame", "DressUpFrame",
}
for i = 1, 13 do Cinema.FENETRES[#Cinema.FENETRES + 1] = "ContainerFrame" .. i end

function Cinema.fenetres(speciales, panneaux)
    local vus, noms = {}, {}
    local function ajouter(n)
        if type(n) == "string" and not vus[n] then vus[n] = true; noms[#noms + 1] = n end
    end
    for _, n in ipairs(Cinema.FENETRES) do ajouter(n) end
    for _, n in ipairs(speciales or {}) do ajouter(n) end
    for n in pairs(panneaux or {}) do ajouter(n) end
    return noms
end

-- Une fenêtre ouverte ? Celles déjà ouvertes en entrant (ignorees) ne
-- comptent qu'une fois refermées puis rouvertes.
function Cinema.uneOuverte(noms, estAffiche, ignorees)
    ignorees = ignorees or {}
    local ouverte = false
    for _, n in ipairs(noms) do
        if estAffiche(n) then
            if not ignorees[n] then ouverte = true end
        else
            ignorees[n] = nil
        end
    end
    return ouverte
end

-- Discussion avec un PNJ (et autres échanges) : l'interface revient dès
-- l'ouverture, avant que le jeu affiche sa fenêtre, et reste jusqu'à la fin.
Cinema.OUVERTURES = {
    PLAYER_INTERACTION_MANAGER_FRAME_SHOW = true, GOSSIP_SHOW = true, MERCHANT_SHOW = true,
    QUEST_DETAIL = true, QUEST_GREETING = true, QUEST_PROGRESS = true, QUEST_COMPLETE = true,
    BANKFRAME_OPENED = true, MAIL_SHOW = true, TRAINER_SHOW = true, TAXIMAP_OPENED = true,
    AUCTION_HOUSE_SHOW = true, TRADE_SHOW = true, TRADE_SKILL_SHOW = true, CRAFT_SHOW = true,
}
Cinema.FERMETURES = {
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = true, GOSSIP_CLOSED = true, MERCHANT_CLOSED = true,
    QUEST_FINISHED = true, BANKFRAME_CLOSED = true, MAIL_CLOSED = true, TRAINER_CLOSED = true,
    TAXIMAP_CLOSED = true, AUCTION_HOUSE_CLOSED = true, TRADE_CLOSED = true, TRADE_SKILL_CLOSE = true,
    CRAFT_CLOSE = true,
}

-- Celles ouvertes au moment d'entrer.
function Cinema.dejaOuvertes(noms, estAffiche)
    local t = {}
    for _, n in ipairs(noms) do if estAffiche(n) then t[n] = true end end
    return t
end
