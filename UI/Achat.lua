-- Achat en quantité : Maj + clic sur un objet du marchand ouvre une petite
-- case « Combien ? » à la place de la fenêtre du jeu (limitée à une pile).
-- Entrée : achat pile par pile, borné par l'argent, la place et le stock.
-- Calculs dans Core/Achat.lua.

local ADDON, ns = ...

local Achat = ns.Achat
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })

local function R(cle) return ns.Reglages.get(cle) end
local function secret(v) return issecretvalue and issecretvalue(v) end

local cadre
local ouvert = false   -- marchand ouvert (événements du jeu : marche aussi avec la fenêtre de TSM)
local courant    -- { index, lien, prix, lot, pile, stock }
local enCours    -- achats restants { index, lots, fait, lien }

local function texteOr(c)
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then return C_CurrencyInfo.GetCoinTextureString(c) end
    if GetCoinTextureString then return GetCoinTextureString(c) end
    return tostring(c)
end

-- Objet du marchand : { lien, prix (pour un lot), lot, pile, stock } ou nil
-- (payé en jetons ou en honneur : on laisse la fenêtre du jeu).
local function infos(index)
    local nom, icone, prix, lot, stock, _, _, coutSpecial
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local t = C_MerchantFrame.GetItemInfo(index)
        if not t then return nil end
        nom, icone, prix, lot, stock, coutSpecial = t.name, t.texture, t.price, t.stackCount, t.numAvailable, t.hasExtendedCost
    elseif GetMerchantItemInfo then
        nom, icone, prix, lot, stock, _, _, coutSpecial = GetMerchantItemInfo(index)
    end
    if not nom or secret(prix) or coutSpecial then return nil end
    local pile = GetMerchantItemMaxStack and GetMerchantItemMaxStack(index) or 1
    return { index = index, lien = (GetMerchantItemLink and GetMerchantItemLink(index)) or nom, icone = icone,
             prix = tonumber(prix) or 0, lot = math.max(1, tonumber(lot) or 1), pile = math.max(1, tonumber(pile) or 1),
             stock = tonumber(stock) or -1 }
end

-- Objets qui tiennent dans les sacs : cases libres (sacs ordinaires) x pile.
local function place(pile)
    local f = C_Container and C_Container.GetContainerNumFreeSlots or GetContainerNumFreeSlots
    if not f then return nil end
    local libres = 0
    for sac = 0, NUM_BAG_SLOTS or 4 do
        local ok, n, genre = pcall(f, sac)
        if ok and tonumber(n) and (genre == nil or genre == 0) then libres = libres + n end
    end
    return libres * pile
end

local function calculer(texte)
    if not courant then return 0 end
    return Achat.possible(texte, { prix = courant.prix, lot = courant.lot, stock = courant.stock,
        argent = GetMoney and GetMoney() or 0, place = place(courant.pile) })
end

local RAISONS = {
    argent = L["pas assez d'or"], place = L["sacs pleins"], stock = L["stock du marchand"],
}

-- Ligne sous la case : ce qui sera acheté, pour combien.
local function majResume()
    local n, raison = calculer(cadre.champ:GetText())
    local demande = tonumber(cadre.champ:GetText()) or 0
    local max = calculer(999999)
    cadre.max:SetText(L["Max : %d"]:format(max))
    if demande <= 0 then
        cadre.resume:SetText(L["Prix : %s l'unité"]:format(texteOr(Achat.cout(1, courant.prix, courant.lot))))
    else
        local t = L["Total : %s"]:format(texteOr(Achat.cout(n, courant.prix, courant.lot)))
        if raison and n < demande then t = L["%d seulement (%s)"]:format(n, RAISONS[raison]) .. " · " .. t end
        cadre.resume:SetText(t)
    end
    cadre.acheter:SetAlpha(n > 0 and 1 or 0.5)
end

-- − et + : une pile de plus ou de moins.
local function pas(sens)
    if not courant then return end
    local n = math.max(0, (tonumber(cadre.champ:GetText()) or 0) + sens * courant.pile)
    cadre.champ:SetText(n > 0 and tostring(n) or "")
end

local function fermer() if cadre then cadre:Hide() end courant = nil end

-- Un achat toutes les 0,4 s (le serveur refuse les achats trop rapprochés).
local function suivant()
    if not enCours then return end
    if not ouvert then enCours = nil; return end
    local q = table.remove(enCours.lots, 1)
    if not q then
        ns.Jeu.message(L["Acheté : %d x %s."]:format(enCours.fait, enCours.lien))
        enCours = nil
        return
    end
    pcall(BuyMerchantItem, enCours.index, q)
    enCours.fait = enCours.fait + q
    C_Timer.After(0.4, suivant)
end

local function acheter()
    if not courant or enCours then return end
    local n = calculer(cadre.champ:GetText())
    if n <= 0 then return end
    enCours = { index = courant.index, lots = Achat.lots(n, courant.pile, courant.lot), fait = 0, lien = courant.lien }
    fermer()
    suivant()
end

-- Collée à droite de la fenêtre du marchand, comme la fenêtre « Achat »
-- du jeu : l'objet, la quantité (− et + d'une pile), le maximum, le prix.
local LARGEUR = 250

local function construire()
    local T, C = ns.Theme, ns.Controles
    local f = CreateFrame("Frame", "SuperGuideAchat", UIParent)
    f:SetSize(LARGEUR, 196)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    T.fond(f, "panneau", 0.97, "bordFort")
    f.entete = C.texte(f, "texte", "texte")
    f.entete:SetPoint("TOP", 0, -10)
    f.entete:SetText(L["Achat en quantité"])
    local trait = T.separateur(f)
    trait:SetPoint("TOPLEFT", 1, -30)
    trait:SetPoint("TOPRIGHT", -1, -30)

    f.icone = f:CreateTexture(nil, "ARTWORK")
    f.icone:SetSize(32, 32)
    f.icone:SetPoint("TOPLEFT", 12, -40)
    f.icone:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.titre = C.texte(f, "texte", "texte")
    f.titre:SetPoint("TOPLEFT", f.icone, "TOPRIGHT", 8, -1)
    f.titre:SetPoint("RIGHT", -12, 0)
    f.titre:SetJustifyH("LEFT")
    f.titre:SetWordWrap(false)
    f.pile = C.texte(f, "petit", "texteDoux")
    f.pile:SetPoint("TOPLEFT", f.titre, "BOTTOMLEFT", 0, -3)

    f.libelle = C.texte(f, "petit", "texteDoux")
    f.libelle:SetPoint("TOPLEFT", 12, -84)
    f.libelle:SetText(L["Quantité"])
    f.max = C.texte(f, "petit", "texteDoux")
    f.max:SetPoint("TOPRIGHT", -12, -84)

    f.moins = C.bouton(f, "-", "texte", function() pas(-1) end, 30)
    f.moins:SetHeight(28)
    f.moins:SetPoint("TOPLEFT", 12, -100)
    f.plus = C.bouton(f, "+", "texte", function() pas(1) end, 30)
    f.plus:SetHeight(28)
    f.plus:SetPoint("TOPRIGHT", -12, -100)
    f.champ = C.champ(f, LARGEUR - 24 - 2 * 30 - 12, L["Combien ?"], function() if courant then majResume() end end, nil, acheter)
    f.champ:SetHeight(28)
    f.champ:SetNumeric(true)
    f.champ:SetMaxLetters(5)
    f.champ:SetJustifyH("CENTER")
    f.champ:SetPoint("LEFT", f.moins, "RIGHT", 6, 0)
    f.champ:SetScript("OnEscapePressed", fermer)

    f.resume = C.texte(f, "petit", "texteDoux")
    f.resume:SetPoint("TOPLEFT", 12, -136)
    f.resume:SetPoint("TOPRIGHT", -12, -136)
    f.resume:SetJustifyH("CENTER")

    local demi = (LARGEUR - 24 - 8) / 2
    f.annuler = C.bouton(f, L["Annuler"], "texteDoux", fermer, demi)
    f.annuler:SetHeight(28)
    f.annuler:SetPoint("BOTTOMLEFT", 12, 12)
    f.acheter = C.bouton(f, L["Acheter"], "vert", acheter, demi)
    f.acheter:SetHeight(28)
    f.acheter:SetPoint("BOTTOMRIGHT", -12, 12)
    f:Hide()
    return f
end

function Achat.ouvrir(bouton, index)
    local i = infos(index)
    if not i then return false end
    cadre = cadre or construire()
    courant = i
    cadre.icone:SetTexture(i.icone)
    cadre.titre:SetText(i.lien)
    cadre.pile:SetText(L["%d par pile"]:format(i.pile))
    cadre.champ:SetText(tostring(i.pile))
    cadre:ClearAllPoints()
    if MerchantFrame and MerchantFrame:IsShown() then
        cadre:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 4, 0)
    else
        cadre:SetPoint("TOPLEFT", bouton, "TOPRIGHT", 6, 0)
    end
    cadre:Show()
    cadre.champ:SetFocus()
    cadre.champ:HighlightText()
    majResume()
    return true
end

-- Le bouton vient-il de la fenêtre du marchand ?
local function chezMarchand(b)
    local p = b
    for _ = 1, 8 do
        if not p then return false end
        if p == MerchantFrame then return true end
        p = p.GetParent and p:GetParent()
    end
    return false
end

-- La fenêtre « Achat » du jeu (StackSplitFrame, limitée à une pile) s'ouvre
-- pour un objet du marchand : la nôtre la remplace, quel que soit le clic
-- qui l'a ouverte (vu sur Forever : marchand redessiné, même fenêtre).
local function surFenetreJeu(f)
    if R("achatActif") ~= true or not ouvert then return end
    local b = f.owner
    if not (b and b.GetID and chezMarchand(b)) then return end
    if MerchantFrame.selectedTab and MerchantFrame.selectedTab ~= 1 then return end
    if Achat.ouvrir(b, b:GetID()) then f:Hide() end
end

function Achat.creer()
    if StackSplitFrame and StackSplitFrame.HookScript then
        StackSplitFrame:HookScript("OnShow", surFenetreJeu)
    end
    local f = CreateFrame("Frame")
    f:RegisterEvent("MERCHANT_SHOW")
    f:RegisterEvent("MERCHANT_CLOSED")
    f:SetScript("OnEvent", function(_, e)
        ouvert = e == "MERCHANT_SHOW"
        if not ouvert then fermer() end
    end)
end
