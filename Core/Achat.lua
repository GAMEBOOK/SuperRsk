-- Achat en quantité chez un marchand : Maj + clic sur un objet, tu tapes
-- 200, il achète pile par pile jusqu'au compte (la fenêtre du jeu s'arrête
-- à une pile). Calculs purs ici (aucun appel au jeu), testés hors jeu ;
-- fenêtre et achats dans UI/Achat.lua.

local ADDON, ns = ...

local Achat = {}
ns.Achat = Achat

-- Combien on peut vraiment acheter. i = { prix (pour un lot), lot (objets
-- par achat, 1 en général), stock (lots en vente, -1 sans limite), argent,
-- place (objets qui tiennent dans les sacs, nil = sans compter) }.
-- La demande est arrondie au lot supérieur, puis bornée. Rend le nombre
-- d'objets (multiple du lot) et ce qui a borné : "argent", "place",
-- "stock" ou nil.
function Achat.possible(demande, i)
    local lot = math.max(1, math.floor(i.lot or 1))
    local n = math.max(0, math.floor(tonumber(demande) or 0))
    n = math.ceil(n / lot) * lot
    local raison
    local function borner(max, r)
        max = math.floor(max / lot) * lot
        if max < n then n, raison = math.max(0, max), r end
    end
    if i.stock and i.stock >= 0 then borner(i.stock * lot, "stock") end
    if (i.prix or 0) > 0 then borner(math.floor((i.argent or 0) / i.prix) * lot, "argent") end
    if i.place then borner(i.place, "place") end
    return n, raison
end

-- Les achats à faire : des piles pleines (multiples du lot), puis le reste.
function Achat.lots(n, pile, lot)
    lot = math.max(1, math.floor(lot or 1))
    local taille = math.max(lot, math.floor(math.max(1, pile or 1) / lot) * lot)
    local l = {}
    while n > 0 do
        local q = math.min(taille, n)
        l[#l + 1] = q
        n = n - q
    end
    return l
end

-- Prix de n objets (prix donné pour un lot), en cuivre.
function Achat.cout(n, prix, lot)
    return math.floor((prix or 0) * n / math.max(1, lot or 1) + 0.5)
end
