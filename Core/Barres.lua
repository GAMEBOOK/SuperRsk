-- Copie des barres : chaque page de talents (principale, secondaire) a ses
-- propres barres d'action. On relève celles de la page active à chaque
-- changement, et un bouton de la fenêtre de talents recopie celles de
-- l'autre page ici (sorts, macros, objets). Calculs purs ici (aucun appel
-- au jeu), testés hors jeu ; relevé, bouton et pose dans UI/Barres.lua.

local ADDON, ns = ...

local Barres = {}
ns.Barres = Barres

-- 1 à 120 : barres classiques ; 121 à 180 : barres 6 à 8 du client moderne.
Barres.CASES = 180

-- Relevé des barres. lire(case) rend { t = "sort", id }, { t = "macro",
-- nom }, { t = "objet", id }, { t = "autre" } (on n'y touche pas) ou nil
-- (case vide).
function Barres.relever(lire, n)
    local cases = {}
    for c = 1, n or Barres.CASES do
        local e = lire(c)
        if e then cases[c] = e end
    end
    return cases
end

local function pareil(a, b)
    if a == nil or b == nil then return a == b end
    return a.t == b.t and a.id == b.id and a.nom == b.nom
end

-- Ce qu'il faut faire pour que la page active devienne une copie de la
-- source. actuel(case) rend le contenu actuel (même forme que lire),
-- connu(e) dit si ce perso peut le poser ici (sort appris, macro qui
-- existe). Rend la liste { case, op = "poser" | "vider", e } et le compte
-- { poses, inconnus }.
function Barres.plan(source, actuel, connu, n)
    local ops, compte = {}, { poses = 0, inconnus = 0 }
    for c = 1, n or Barres.CASES do
        local e, ici = source[c], actuel(c)
        if e and e.t == "autre" then
            -- Monture, ensemble d'équipement... : on laisse la case telle quelle.
        elseif e and not connu(e) then
            compte.inconnus = compte.inconnus + 1
            if ici and ici.t ~= "autre" then ops[#ops + 1] = { case = c, op = "vider" } end
        elseif e then
            compte.poses = compte.poses + 1
            if not pareil(e, ici) then ops[#ops + 1] = { case = c, op = "poser", e = e } end
        elseif ici and ici.t ~= "autre" then
            ops[#ops + 1] = { case = c, op = "vider" }
        end
    end
    return ops, compte
end

-- Relevés par page, propres à chaque perso.
function Barres.db()
    SuperGuideCharDB = SuperGuideCharDB or {}
    SuperGuideCharDB.barres = SuperGuideCharDB.barres or {}
    return SuperGuideCharDB.barres
end

function Barres.garder(groupe, cases, t)
    if not groupe then return end
    Barres.db()[groupe] = { maj = t, cases = cases }
end

function Barres.page(groupe) return Barres.db()[groupe] end
