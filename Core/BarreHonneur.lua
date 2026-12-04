-- Barre d'honneur : calculs purs (aucun appel au jeu), testés hors jeu.
-- Le relevé vient de Jeu.honneur() : { niveau, valeur, max }.
local ADDON, ns = ...

local BarreHonneur = {}
ns.BarreHonneur = BarreHonneur

-- Avancée dans le niveau d'honneur : (fait, total, auMax). Sans palier
-- suivant (max à 0), la barre est pleine.
function BarreHonneur.progression(h)
    local total = h.max or 0
    -- Client classique sans avancée lisible : barre pleine, textes gardés.
    if total <= 0 and h.classique then return 1, 1, false end
    if total <= 0 then return 1, 1, true end
    local fait = math.max(0, math.min(h.valeur or 0, total))
    return fait, total, false
end

-- Honneur gagné entre deux relevés. Un niveau passé : la fin de l'ancien
-- plus le début du nouveau. nil si le niveau baisse (ou relevé manquant).
function BarreHonneur.gain(avant, apres)
    if not avant or not apres then return nil end
    -- Client classique : points d'honneur (sinon honneur du jour) gagnés.
    -- Points dépensés ou jour passé : nil.
    if avant.classique or apres.classique then
        local a, b = avant.points, apres.points
        if a == nil or b == nil then a, b = avant.jour, apres.jour end
        if a == nil or b == nil then return nil end
        local g = b - a
        return g >= 0 and g or nil
    end
    local na, np = avant.niveau or 0, apres.niveau or 0
    if np == na then
        local g = (apres.valeur or 0) - (avant.valeur or 0)
        return g >= 0 and g or nil
    end
    if np == na + 1 then
        return math.max(0, (avant.max or 0) - (avant.valeur or 0)) + (apres.valeur or 0)
    end
    return nil
end

-- Lignes de texte selon le réglage « Textes » (0 aucun, 1 essentiel,
-- 2 tout) : bas1 = gagné pendant la session, bas2 = niveau suivant et
-- rythme. Sans palier suivant, rien sous la barre.
function BarreHonneur.lignesVisibles(textes, auMax)
    return { haut = false, bas1 = textes >= 2 and not auMax, bas2 = textes >= 1 and not auMax }
end
