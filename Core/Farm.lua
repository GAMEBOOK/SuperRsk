-- Session de farm : tu la démarres, elle note tout ce qui est ramassé (par
-- toi, ou par le groupe) et l'or, puis fait le compte : objets, valeur chez
-- le marchand et à l'hôtel des ventes, gain à l'heure.
-- Calculs purs ici (aucun appel au jeu), testés hors jeu ; écoute du jeu et
-- fenêtre dans UI/Farm.lua.
--
-- SuperGuideCharDB.farm = { enCours, debut, cumul, reprendre,
--   objets = { [lien] = { lien, n, par = { [qui] = n } } }, orMoi, orGroupe }
-- qui = "" pour toi, sinon le nom du joueur du groupe.

local ADDON, ns = ...

local Farm = {}
ns.Farm = Farm

---------------------------------------------------------------------------
-- Messages du jeu, toutes langues : motif Lua tiré du texte du jeu
-- (LOOT_ITEM_SELF...). « %s », « %d » et les positions « %1$s » (certaines
-- langues inversent l'ordre) ; rend le motif et l'ordre des captures.
---------------------------------------------------------------------------

function Farm.motif(fmt)
    local morceaux, ordre, n, i = {}, {}, 0, 1
    while i <= #fmt do
        local pos, t, fin = fmt:match("^%%(%d)%$([sd])()", i)
        if not t then t, fin = fmt:match("^%%([sd])()", i) end
        if t then
            n = n + 1
            ordre[n] = tonumber(pos) or n
            morceaux[#morceaux + 1] = t == "d" and "(%d+)" or "(.-)"
            i = fin
        else
            morceaux[#morceaux + 1] = (fmt:sub(i, i):gsub("[%(%)%.%+%-%*%?%[%]%^%$%%]", "%%%0"))
            i = i + 1
        end
    end
    return "^" .. table.concat(morceaux) .. "$", ordre
end

-- Captures du message selon le texte du jeu, remises dans l'ordre du texte
-- d'origine ; nil si le message ne lui correspond pas.
function Farm.lire(msg, fmt)
    if type(msg) ~= "string" or type(fmt) ~= "string" then return nil end
    local motif, ordre = Farm.motif(fmt)
    local c = { msg:match(motif) }
    if #c == 0 then return nil end
    local r = {}
    for k, v in ipairs(c) do r[ordre[k] or k] = v end
    return r
end

-- Message de butin : qui ("" = toi), lien, nombre ; nil sinon (objet reçu
-- d'une quête, acheté, fabriqué, dé lancé... : ce n'est pas du butin).
-- textes = { LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM, LOOT_ITEM_MULTIPLE }.
function Farm.lireButin(msg, textes)
    local r = Farm.lire(msg, textes.LOOT_ITEM_SELF_MULTIPLE)
    if r then return "", r[1], tonumber(r[2]) or 1 end
    r = Farm.lire(msg, textes.LOOT_ITEM_SELF)
    if r then return "", r[1], 1 end
    r = Farm.lire(msg, textes.LOOT_ITEM_MULTIPLE)
    if r then return r[1], r[2], tonumber(r[3]) or 1 end
    r = Farm.lire(msg, textes.LOOT_ITEM)
    if r then return r[1], r[2], 1 end
    return nil
end

---------------------------------------------------------------------------
-- La session
---------------------------------------------------------------------------

function Farm.vide()
    return { enCours = false, debut = nil, cumul = 0, objets = {}, orMoi = 0, orGroupe = 0 }
end

function Farm.session()
    SuperGuideCharDB = SuperGuideCharDB or {}
    local s = SuperGuideCharDB.farm
    if type(s) ~= "table" or type(s.objets) ~= "table" then
        s = Farm.vide()
        SuperGuideCharDB.farm = s
    end
    return s
end

function Farm.nouvelle()
    SuperGuideCharDB.farm = Farm.vide()
    return SuperGuideCharDB.farm
end

-- Démarrer, ou reprendre après une pause.
function Farm.demarrer(t)
    local s = Farm.session()
    if s.enCours then return end
    s.enCours, s.debut = true, t
end

function Farm.pause(t)
    local s = Farm.session()
    if not s.enCours then return end
    s.cumul = (s.cumul or 0) + math.max(0, t - (s.debut or t))
    s.enCours, s.debut = false, nil
end

-- Temps de farm (les pauses ne comptent pas), en secondes.
function Farm.duree(t)
    local s = Farm.session()
    local d = s.cumul or 0
    if s.enCours and s.debut then d = d + math.max(0, t - s.debut) end
    return d
end

function Farm.butin(qui, lien, n)
    local s = Farm.session()
    if not (s.enCours and lien) then return false end
    local o = s.objets[lien]
    if not o then
        o = { lien = lien, n = 0, par = {} }
        s.objets[lien] = o
    end
    n = n or 1
    o.n = o.n + n
    o.par[qui or ""] = (o.par[qui or ""] or 0) + n
    return true
end

-- Or ramassé (ta part). En groupe, l'or est partagé à parts égales et le
-- jeu ne dit que ta part : le groupe a gagné à peu près ta part x joueurs.
function Farm.argent(cuivre, joueurs)
    local s = Farm.session()
    if not s.enCours or (cuivre or 0) <= 0 then return false end
    s.orMoi = (s.orMoi or 0) + cuivre
    s.orGroupe = (s.orGroupe or 0) + cuivre * math.max(1, joueurs or 1)
    return true
end

---------------------------------------------------------------------------
-- Le compte
---------------------------------------------------------------------------

-- prix(lien) -> marchand (à l'unité, cuivre), hv (à l'unité ou nil).
-- groupe : tout le groupe, sinon toi seulement. Rend les lignes (valeur la
-- plus haute d'abord) et les totaux. Valeur d'un objet : l'hôtel des ventes
-- s'il a un prix, sinon le marchand.
function Farm.bilan(prix, groupe, t)
    local s = Farm.session()
    local lignes = {}
    local tot = { objets = 0, marchand = 0, hv = 0, valeur = 0, aHV = false }
    for lien, o in pairs(s.objets) do
        local n = groupe and o.n or (o.par[""] or 0)
        if n > 0 then
            local m, h = prix(lien)
            m = m or 0
            local unite = h or m
            local l = { lien = lien, n = n, marchand = m * n, hv = h and h * n or nil, valeur = unite * n, par = {} }
            if groupe then
                for qui, k in pairs(o.par) do l.par[#l.par + 1] = { qui = qui, n = k } end
                table.sort(l.par, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.qui < b.qui end)
            end
            lignes[#lignes + 1] = l
            tot.objets = tot.objets + n
            tot.marchand = tot.marchand + l.marchand
            tot.valeur = tot.valeur + l.valeur
            if h then tot.hv = tot.hv + l.hv; tot.aHV = true end
        end
    end
    table.sort(lignes, function(a, b)
        if a.valeur ~= b.valeur then return a.valeur > b.valeur end
        if a.n ~= b.n then return a.n > b.n end
        return a.lien < b.lien
    end)
    tot.argent = groupe and (s.orGroupe or 0) or (s.orMoi or 0)
    tot.total = tot.argent + tot.valeur
    local d = Farm.duree(t or 0)
    tot.duree = d
    -- À l'heure seulement après une minute (sinon le chiffre s'affole).
    tot.parHeure = d >= 60 and math.floor(tot.total * 3600 / d) or nil
    return lignes, tot
end
