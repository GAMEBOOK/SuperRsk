-- Copie des barres : relève les barres d'action de la page de talents
-- active, et un bouton discret dans la fenêtre de talents recopie celles
-- de l'autre page ici, après confirmation. Hors combat seulement.
-- Calculs dans Core/Barres.lua.

local ADDON, ns = ...

local Barres = ns.Barres
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

local function R(cle) return ns.Reglages.get(cle) end
local function secret(v) return issecretvalue and issecretvalue(v) end

local pauseJusqua = 0   -- pas de relevé pendant un changement de page
local bouton

local function nomPage(g) return g == 1 and L["principale"] or L["secondaire"] end

-- Deux pages de talents (si le jeu ne sait pas le dire, on montre le bouton).
local function doublePage()
    if not GetNumTalentGroups then return true end
    local ok, n = pcall(GetNumTalentGroups)
    return not ok or type(n) ~= "number" or n >= 2
end

-- Contenu d'une case, sous la forme de Core/Barres.lua.
local function lire(c)
    if not (HasAction and HasAction(c)) then return nil end
    local t, id = GetActionInfo(c)
    if secret(t) or secret(id) then return { t = "autre" } end
    if t == "spell" and id then return { t = "sort", id = id } end
    if t == "item" and id then return { t = "objet", id = id } end
    if t == "macro" then
        local nom = GetActionText and GetActionText(c)
        if (not nom or secret(nom)) and id and GetMacroInfo then nom = GetMacroInfo(id) end
        if type(nom) == "string" and nom ~= "" and not secret(nom) then return { t = "macro", nom = nom } end
    end
    return { t = "autre" }
end

local function connu(e)
    if e.t == "sort" then
        return (IsPlayerSpell and IsPlayerSpell(e.id)) or (IsSpellKnown and (IsSpellKnown(e.id) or IsSpellKnown(e.id, true))) or false
    elseif e.t == "macro" then
        return GetMacroIndexByName and (GetMacroIndexByName(e.nom) or 0) > 0 or false
    end
    return true
end

local function releverMaintenant()
    if GetTime() < pauseJusqua then return end
    local g = ns.Jeu.groupeSpe()
    if not g then return end
    local ok, cases = pcall(Barres.relever, lire)
    if ok then Barres.garder(g, cases, ns.Jeu.maintenant()) end
end

local demande = false
local function releverBientot(delai)
    if demande then return end
    demande = true
    C_Timer.After(delai or 2, function() demande = false; releverMaintenant() end)
end

local function poser(c, e)
    ClearCursor()
    if e.t == "sort" then
        if C_Spell and C_Spell.PickupSpell then C_Spell.PickupSpell(e.id) else PickupSpell(e.id) end
    elseif e.t == "macro" then
        PickupMacro(GetMacroIndexByName(e.nom))
    elseif e.t == "objet" then
        if C_Item and C_Item.PickupItem then C_Item.PickupItem(e.id) else PickupItem(e.id) end
    end
    if GetCursorInfo() then PlaceAction(c) end
    ClearCursor()
end

local function vider(c)
    ClearCursor()
    PickupAction(c)
    ClearCursor()
end

local function copier(depuis)
    if InCombatLockdown and InCombatLockdown() then
        ns.Jeu.message(L["Impossible en combat : réessaie après le combat."])
        return
    end
    local page = Barres.page(depuis)
    if not page then return end
    pauseJusqua = GetTime() + 600
    local ops, compte = Barres.plan(page.cases, lire, connu)
    for _, o in ipairs(ops) do
        pcall(function() if o.op == "poser" then poser(o.case, o.e) else vider(o.case) end end)
    end
    ClearCursor()
    pauseJusqua = 0
    releverBientot(1)
    if compte.inconnus > 0 then
        ns.Jeu.message(L["Barres copiées depuis ta page %s : %d cases. %d sorts inconnus sur cette page, laissés vides."]
            :format(nomPage(depuis), compte.poses, compte.inconnus))
    else
        ns.Jeu.message(L["Barres copiées depuis ta page %s : %d cases."]:format(nomPage(depuis), compte.poses))
    end
end

local function surClic()
    local g = ns.Jeu.groupeSpe()
    if not g then return end
    local autre = g == 1 and 2 or 1
    if not Barres.page(autre) then
        ns.Jeu.message(L["Passe une fois sur ta page %s : SuperRsk y relève tes barres, puis tu pourras les copier ici."]:format(nomPage(autre)))
        return
    end
    local question = L["Remplacer toutes les barres d'action de cette page par celles de ta page %s ?"]:format(nomPage(autre))
        .. "\n\n" .. L["Les sorts que tu ne connais pas ici laisseront leur case vide."]
    if ns.Menu and ns.Menu.confirmer then ns.Menu.confirmer(question, function() copier(autre) end) else copier(autre) end
end

local function fenetreTalents()
    local ps = _G.PlayerSpellsFrame
    if ps and ps.TalentsFrame then return ps.TalentsFrame end
    local ct = _G.ClassTalentFrame
    if ct and ct.TalentsTab then return ct.TalentsTab end
end

-- Style des boutons sombres des add-ons d'interface (FojjiCore, EllesmereUI) :
-- fond plat, bord d'un pixel, texte clair, bord bleu au survol.
local FOND, FOND_SURVOL = { 0.052, 0.058, 0.068 }, { 0.075, 0.088, 0.105 }
local BORD, BORD_SURVOL = { 0.16, 0.18, 0.22 }, { 0.40, 0.70, 1.00 }
local TEXTE, TEXTE_SURVOL = { 0.88, 0.89, 0.91 }, { 1, 1, 1 }

local function peindre(b, survol)
    local f, d, t = survol and FOND_SURVOL or FOND, survol and BORD_SURVOL or BORD, survol and TEXTE_SURVOL or TEXTE
    b.fond:SetColorTexture(f[1], f[2], f[3], 0.95)
    for _, l in ipairs(b.bords) do l:SetColorTexture(d[1], d[2], d[3], 1) end
    b.texte:SetTextColor(t[1], t[2], t[3])
end

local function libelle()
    local g = ns.Jeu.groupeSpe()
    return L["Copier les barres de ta page %s"]:format(nomPage(g == 1 and 2 or 1))
end

local function majBouton()
    if not bouton then return end
    local voir = R("barresSpeActif") and doublePage() and ns.Jeu.groupeSpe() ~= nil
    if voir then
        bouton.texte:SetText(libelle())
        bouton:SetWidth(math.ceil(bouton.texte:GetStringWidth()) + 28)
    end
    bouton:SetShown(voir)
end

local function creerBouton()
    local tf = fenetreTalents()
    if bouton or not tf then return end
    bouton = CreateFrame("Button", nil, tf)
    bouton:SetHeight(26)
    bouton.fond = bouton:CreateTexture(nil, "BACKGROUND")
    bouton.fond:SetAllPoints()
    bouton.bords = {}
    for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local l = bouton:CreateTexture(nil, "BORDER")
        l:SetPoint(p[1]); l:SetPoint(p[2])
        if i <= 2 then l:SetHeight(1) else l:SetWidth(1) end
        bouton.bords[i] = l
    end
    bouton.texte = bouton:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bouton.texte:SetPoint("CENTER")
    bouton.texte:SetShadowColor(0, 0, 0, 0.9)
    bouton.texte:SetShadowOffset(1, -1)
    peindre(bouton, false)
    local applique = tf.ApplyButton
    if applique then
        bouton:SetPoint("LEFT", applique, "RIGHT", 8, 0)
    elseif tf.SearchBox then
        bouton:SetPoint("LEFT", tf.SearchBox, "RIGHT", 10, 0)
    else
        bouton:SetPoint("BOTTOMRIGHT", tf, "BOTTOMRIGHT", -12, 12)
    end
    bouton:SetScript("OnClick", surClic)
    bouton:SetScript("OnEnter", function(b)
        local g = ns.Jeu.groupeSpe()
        local autre = g == 1 and 2 or 1
        GameTooltip:SetOwner(b, "ANCHOR_TOP")
        GameTooltip:AddLine(L["Copier les barres"], 1, 1, 1)
        GameTooltip:AddLine(L["Remplace tes barres d'action de cette page par celles de ta page %s : sorts, macros et objets."]:format(nomPage(autre)), nil, nil, nil, true)
        GameTooltip:Show()
        peindre(b, true)
    end)
    bouton:SetScript("OnLeave", function(b) GameTooltip:Hide(); peindre(b, false) end)
    tf:HookScript("OnShow", majBouton)
    majBouton()
end

function Barres.creer()
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "ADDON_LOADED" }) do
        f:RegisterEvent(e)
    end
    f:SetScript("OnEvent", function(_, e, arg)
        if e == "ADDON_LOADED" then
            if arg == "Blizzard_PlayerSpells" or arg == "Blizzard_ClassTalentUI" then C_Timer.After(0.2, creerBouton) end
            return
        end
        if not R("barresSpeActif") then return end
        if e == "ACTIVE_TALENT_GROUP_CHANGED" then
            -- Le jeu échange les barres : on attend qu'il ait fini, puis on relève la nouvelle page.
            pauseJusqua = GetTime() + 4
            C_Timer.After(4.5, releverMaintenant)
            C_Timer.After(0.5, majBouton)
        elseif e == "PLAYER_ENTERING_WORLD" then
            releverBientot(3)
            creerBouton()
        else
            releverBientot(2)
        end
    end)
    creerBouton()
    ns.Reglages.ecouter(function(cle)
        if cle == "barresSpeActif" then
            majBouton()
            if R("barresSpeActif") then releverBientot(1) end
        end
    end)
end
