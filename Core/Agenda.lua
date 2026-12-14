-- Agenda : ce qui revient chaque jour et chaque semaine, d'un coup d'œil.
-- Hebdos de Forever (Baie-du-Butin JcE, Gadgetzan JcJ), honneur gagné
-- cette semaine, raids verrouillés, recharges de métier (transmutation,
-- étoffe lunaire...), tes propres tâches, la limite d'instances par heure
-- et les boss du monde vus tomber.
-- Chaque perso enregistre son état à sa connexion : le survol du titre
-- résume tes autres persos. Tout est repéré par ID (quêtes, sorts, objets,
-- monnaies, PNJ) : rien ne dépend de la langue du client.
-- Ici : données et calculs ; le widget est dans UI/Agenda.lua.

local ADDON, ns = ...

local Agenda = {}
ns.Agenda = Agenda

local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
local function R(cle) return ns.Reglages.get(cle) end
local function J() return ns.Jeu end

-- Hebdos de Forever (niveau 60) : une seule quête de la liste suffit.
Agenda.HEBDO = {
    { cle = "baie", libelle = L["Baie-du-Butin (hebdo JcE)"], quetes = { 96075, 96076, 96087, 96088 }, niveau = 60 },
    { cle = "gadgetzan", libelle = L["Gadgetzan (hebdo JcJ)"], quetes = { 96912, 96913, 96914, 96915 }, niveau = 60 },
}
-- Gestes quotidiens repérés par leur sort (recharge d'un jour).
-- Étude assidue (métiers à 300, points d'héritage) : à cliquer chaque jour.
-- Talent d'héritage (arbre Métiers), recharge de 23 h après le clic.
Agenda.QUOTIDIEN = {
    { cle = "etude", sort = 1225469, libelle = L["Étude assidue"] },
}

Agenda.HONNEUR, Agenda.RENOM = 1792, 3473

-- Recharges de métier : sorts qui partagent la même recharge, ou un objet.
Agenda.METIERS = {
    { cle = "transmutation", libelle = L["Transmutation"], icone = 17187,
      sorts = { 17187, 11479, 11480, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 25146 } },
    { cle = "etoffe", sort = 18560, sorts = { 18560 }, libelle = L["Étoffe lunaire"] },
    { cle = "sel", objet = 15846, libelle = L["Salière"] },
}

-- Sorts dont la réussite relance un relevé (le reste des sorts est ignoré).
function Agenda.suivi(sort)
    if not sort then return false end
    for _, m in ipairs(Agenda.METIERS) do
        for _, s in ipairs(m.sorts or {}) do if s == sort then return true end end
    end
    for _, q in ipairs(Agenda.QUOTIDIEN) do if q.sort == sort then return true end end
    return false
end

-- Limite d'instances de Classic (par compte) : 5 par heure, 30 par jour.
Agenda.LIMITE_HEURE, Agenda.LIMITE_JOUR = 5, 30
Agenda.HEURE, Agenda.JOUR = 3600, 86400

-- Boss du monde : Azuregos, Kazzak, les quatre dragons du Rêve.
Agenda.BOSS = { [6109] = true, [12397] = true, [14887] = true, [14888] = true, [14889] = true, [14890] = true }
Agenda.BOSS_GARDE = 14 * 86400

Agenda.EVENEMENTS = { "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "CURRENCY_DISPLAY_UPDATE", "UPDATE_INSTANCE_INFO",
                      "UNIT_SPELLCAST_SUCCEEDED", "BAG_UPDATE_COOLDOWN", "PLAYER_ENTERING_WORLD", "CHAT_MSG_SYSTEM",
                      "PLAYER_LEVEL_UP", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE" }

---------------------------------------------------------------------------
-- Temps
---------------------------------------------------------------------------

-- Fin de la période (reset), arrondie à la minute : la même pour tous les persos.
local function arrondi(t) return math.floor((t + 30) / 60) * 60 end
function Agenda.finSemaine(t)
    local s = J().secondesResetSemaine()
    return s and arrondi(t + s) or nil
end
function Agenda.finJour(t)
    local s = J().secondesResetJour()
    return s and arrondi(t + s) or nil
end

-- « 2 j 4 h », « 14 h », « 35 min », « 40 s ».
function Agenda.duree(s)
    s = math.max(0, math.floor(tonumber(s) or 0))
    if s >= 86400 then return L["%d j %d h"]:format(math.floor(s / 86400), math.floor(s % 86400 / 3600)) end
    if s >= 3600 then return ("%d h"):format(math.floor(s / 3600)) end
    if s >= 60 then return ("%d min"):format(math.ceil(s / 60)) end
    return ("%d s"):format(s)
end

---------------------------------------------------------------------------
-- Données (SuperGuideDB.agenda : par compte, un état par perso)
---------------------------------------------------------------------------

function Agenda.db()
    SuperGuideDB = SuperGuideDB or {}
    local d = type(SuperGuideDB.agenda) == "table" and SuperGuideDB.agenda or {}
    SuperGuideDB.agenda = d
    for _, k in ipairs({ "persos", "taches", "instances", "boss" }) do
        if type(d[k]) ~= "table" then d[k] = {} end
    end
    d.prochainId = tonumber(d.prochainId) or 1
    return d
end

local function table_(p, k) if type(p[k]) ~= "table" then p[k] = {} end; return p[k] end

-- État du perso connecté (créé au besoin), et sa clé « Nom-Royaume ».
function Agenda.moi()
    local cle, nom, classe, niveau = J().perso()
    if not cle then return nil end
    local d = Agenda.db()
    local p = type(d.persos[cle]) == "table" and d.persos[cle] or {}
    d.persos[cle] = p
    p.nom, p.classe, p.niveau = nom, classe or p.classe, tonumber(niveau) or p.niveau or 1
    for _, k in ipairs({ "cds", "connus", "verrous", "hebdo", "taches" }) do table_(p, k) end
    return p, cle
end

---------------------------------------------------------------------------
-- Relevés (appelés sur les événements du jeu)
---------------------------------------------------------------------------

-- Hebdos : faite cette semaine ? en cours ?
function Agenda.etatHebdo(h)
    local fait, enCours = false, false
    for _, q in ipairs(h.quetes) do
        if J().queteFaite(q) then fait = true end
        if J().queteEnCours(q) then enCours = true end
    end
    return fait, enCours
end

-- Gain de la semaine d'une monnaie : on additionne les hausses vues.
local function suivreMonnaie(p, champ, id, t, fin)
    local q = J().monnaie(id)
    if not q then return end
    local s = p[champ]
    if type(s) ~= "table" or not fin or (s.fin or 0) ~= fin then
        p[champ] = { fin = fin, gagne = 0, dernier = q }
        return
    end
    local ecart = q - (tonumber(s.dernier) or q)
    if ecart > 0 then s.gagne = (s.gagne or 0) + ecart end
    s.dernier = q
end

function Agenda.relever(t)
    local p = Agenda.moi()
    if not p then return end
    t = t or J().maintenant()
    p.maj = t
    local fin = Agenda.finSemaine(t)
    for _, h in ipairs(Agenda.HEBDO) do
        local fait = Agenda.etatHebdo(h)
        if fait and fin then p.hebdo[h.cle] = fin end
    end
    suivreMonnaie(p, "honneur", Agenda.HONNEUR, t, fin)
    suivreMonnaie(p, "renom", Agenda.RENOM, t, fin)
    -- Recharges de métier : connue dès qu'on la voit (sort connu, recharge
    -- en cours, objet dans les sacs).
    for _, m in ipairs(Agenda.METIERS) do
        local reste, connu = 0, false
        for _, s in ipairs(m.sorts or {}) do
            if J().sortConnu(s) then connu = true end
            reste = math.max(reste, J().rechargeSort(s), J().rechargeRecette and J().rechargeRecette(s) or 0)
        end
        if m.objet then
            if J().compteObjet(m.objet) > 0 then connu = true; reste = math.max(reste, J().rechargeObjet(m.objet))
            else connu = false end
            p.connus[m.cle] = connu or nil
        elseif connu or reste > 0 then
            p.connus[m.cle] = true
        end
        if p.connus[m.cle] then
            -- Une recharge ne finit jamais plus tôt que prévu : si le jeu ne la
            -- donne plus (fenêtre de métier fermée), on garde la fin connue.
            local fin, avant = t + reste, p.cds[m.cle]
            if avant and avant > fin and avant - t <= 7 * 86400 then fin = avant end
            p.cds[m.cle] = fin
        end
    end
    for _, q in ipairs(Agenda.QUOTIDIEN) do
        local reste = J().rechargeSort(q.sort)
        if reste > 0 or J().sortConnu(q.sort) then
            p.connus[q.cle] = true
            p.cds[q.cle] = t + reste
        end
    end
end

-- Raids et donjons verrouillés (après UPDATE_INSTANCE_INFO).
function Agenda.releverVerrous(t)
    local p = Agenda.moi()
    if not p then return end
    t = t or J().maintenant()
    local l = {}
    for _, v in ipairs(J().verrous()) do l[#l + 1] = { nom = v.nom, fin = t + v.reste, raid = v.raid } end
    table.sort(l, function(a, b) return a.fin < b.fin end)
    p.verrous = l
end

---------------------------------------------------------------------------
-- Tâches personnelles : { id, nom, freq = "jour" | "semaine" | "une",
-- total (1 = case à cocher), perso (clé, nil = tous mes persos) }.
-- L'avancement est par perso : p.taches[id] = { n, fin } (fin = -1 : une fois).
---------------------------------------------------------------------------

Agenda.FREQS = { "jour", "semaine", "une" }

function Agenda.ajouterTache(nom, freq, total, seulMoi)
    nom = type(nom) == "string" and nom:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if nom == "" then return nil end
    local d = Agenda.db()
    local _, cle = Agenda.moi()
    local ok = false
    for _, f in ipairs(Agenda.FREQS) do if f == freq then ok = true end end
    local tache = { id = d.prochainId, nom = nom:sub(1, 40), freq = ok and freq or "jour",
                    total = math.max(1, math.min(999, math.floor(tonumber(total) or 1))),
                    perso = seulMoi and cle or nil }
    d.prochainId = d.prochainId + 1
    d.taches[#d.taches + 1] = tache
    return tache
end

function Agenda.supprimerTache(id)
    local d = Agenda.db()
    for _, p in pairs(d.persos) do if type(p) == "table" and type(p.taches) == "table" then p.taches[id] = nil end end
    for i, t in ipairs(d.taches) do
        if t.id == id then table.remove(d.taches, i) return true end
    end
    return false
end

function Agenda.tache(id)
    for _, t in ipairs(Agenda.db().taches) do if t.id == id then return t end end
end

-- Tâches visibles par un perso.
function Agenda.tachesDe(cle)
    local l = {}
    for _, t in ipairs(Agenda.db().taches) do
        if not t.perso or t.perso == cle then l[#l + 1] = t end
    end
    return l
end

-- Avancement valable pour la période en cours, sinon 0.
function Agenda.avancement(p, tache, t)
    local e = p and type(p.taches) == "table" and p.taches[tache.id]
    if type(e) ~= "table" then return 0 end
    if e.fin == -1 or (tonumber(e.fin) or 0) > t then return tonumber(e.n) or 0 end
    return 0
end

local function finTache(tache, t)
    if tache.freq == "une" then return -1 end
    if tache.freq == "semaine" then return Agenda.finSemaine(t) or (t + 7 * 86400) end
    return Agenda.finJour(t) or (t + 86400)
end

-- +1 (ou -1) ; une case cochée se décoche au clic suivant.
function Agenda.avancer(id, pas, t)
    local tache = Agenda.tache(id)
    local p = Agenda.moi()
    if not (tache and p) then return nil end
    t = t or J().maintenant()
    local n = Agenda.avancement(p, tache, t)
    if tache.total == 1 and (pas or 1) > 0 then n = n >= 1 and 0 or 1
    else n = math.max(0, math.min(tache.total, n + (pas or 1))) end
    p.taches[id] = { n = n, fin = finTache(tache, t) }
    return n
end

---------------------------------------------------------------------------
-- Instances : entrées des dernières 24 h (par compte). Revenir dans la
-- même instance (mort, sortie pour réparer) ne compte pas : même carte,
-- pas de réinitialisation, moins d'une heure dehors. Le numéro
-- d'exemplaire lu sur la première créature croisée corrige ensuite.
---------------------------------------------------------------------------

local function purger(d, t)
    local garde = {}
    for _, e in ipairs(d.instances) do
        if type(e) == "table" and t - (e.t or 0) < Agenda.JOUR then garde[#garde + 1] = e end
    end
    d.instances = garde
    if d.dedans and not garde[d.dedans] then d.dedans = nil end
end

function Agenda.entrer(carte, t)
    local d = Agenda.db()
    purger(d, t)
    if not carte then
        if d.dedans then d.sortie = t end
        d.dedans = nil
        return false
    end
    if d.dedans and d.instances[d.dedans] and d.instances[d.dedans].carte == carte then return false end
    local der = d.instances[#d.instances]
    if der and der.carte == carte and not d.reset and t - (d.sortie or der.t) < Agenda.HEURE then
        d.dedans = #d.instances
        return false
    end
    d.instances[#d.instances + 1] = { t = t, carte = carte }
    d.dedans, d.reset = #d.instances, false
    return true
end

function Agenda.reinitialise() Agenda.db().reset = true end

-- Exemplaire de l'instance lu sur une créature.
function Agenda.voirExemplaire(ex, t)
    local d = Agenda.db()
    local e = d.dedans and d.instances[d.dedans]
    if not (e and ex) or e.ex == ex then return end
    if not e.ex then
        -- Déjà vue dans l'heure : c'est un retour, pas une nouvelle instance.
        for i = #d.instances - 1, 1, -1 do
            local a = d.instances[i]
            if a ~= e and a.carte == e.carte and a.ex == ex and t - a.t < Agenda.HEURE then
                if d.dedans == #d.instances then table.remove(d.instances) end
                d.dedans = i
                return
            end
        end
        e.ex = ex
    else
        -- Autre exemplaire que celui qu'on croyait : nouvelle instance.
        d.instances[#d.instances + 1] = { t = t, carte = e.carte, ex = ex }
        d.dedans = #d.instances
    end
end

-- { heure, jour, attente (s avant une nouvelle instance, 0 = libre), fin }
function Agenda.compteInstances(t)
    local d = Agenda.db()
    purger(d, t)
    local heure, jour, vieille = {}, 0, nil
    for _, e in ipairs(d.instances) do
        jour = jour + 1
        if t - e.t < Agenda.HEURE then heure[#heure + 1] = e.t end
    end
    table.sort(heure)
    local r = { heure = #heure, jour = jour, attente = 0 }
    if #heure > 0 then r.fin = heure[1] + Agenda.HEURE - t end
    if #heure >= Agenda.LIMITE_HEURE then
        r.attente = heure[#heure - Agenda.LIMITE_HEURE + 1] + Agenda.HEURE - t
    end
    if jour >= Agenda.LIMITE_JOUR then
        vieille = d.instances[jour - Agenda.LIMITE_JOUR + 1].t
        r.attente = math.max(r.attente, vieille + Agenda.JOUR - t)
    end
    return r
end

---------------------------------------------------------------------------
-- Boss du monde vus tomber (par compte) : { [pnj] = { t, nom } }.
---------------------------------------------------------------------------

function Agenda.mort(pnj, nom, t)
    if not (pnj and Agenda.BOSS[pnj]) then return false end
    -- Le cadavre reste visible un moment : on garde la première fois qu'on le voit.
    local avant = Agenda.db().boss[pnj]
    if avant and avant.t and t - avant.t >= 0 and t - avant.t < 3600 then return false end
    Agenda.db().boss[pnj] = { t = t, nom = nom }
    return true
end

---------------------------------------------------------------------------
-- Lignes du widget
---------------------------------------------------------------------------

local function nomMetier(m)
    if m.sort then return J().nomSort(m.sort) or m.libelle end
    if m.objet then return J().nomObjet(m.objet) or m.libelle end
    return m.libelle
end

-- { texte, valeur, etat = "fait" | "pret" | "attente" | "afaire" | "alerte",
--   tache (id), section, repli (ligne qu'on peut cacher une fois faite) }
function Agenda.lignes(t, cle, p)
    t = t or J().maintenant()
    local moiMeme = not p
    if not p then p, cle = Agenda.moi() end
    local l = {}
    if not p then return l end
    local function ajout(section, texte, valeur, etat, tache)
        l[#l + 1] = { section = section, texte = texte, valeur = valeur, etat = etat, tache = tache }
        return l[#l]
    end
    if R("agendaHebdo") ~= false then
        for _, h in ipairs(Agenda.HEBDO) do
            local fait, enCours = Agenda.etatHebdo(h)
            if fait or enCours or (p.niveau or 0) >= h.niveau then
                -- En cours (ce perso) : à rendre, ou le détail de chaque objectif.
                local objs, aRendre
                if enCours and not fait and moiMeme then
                    for _, q in ipairs(h.quetes) do
                        if J().queteEnCours(q) then
                            aRendre = J().estComplete and J().estComplete(q)
                            objs = J().objectifsQuete and J().objectifsQuete(q)
                            break
                        end
                    end
                end
                if aRendre then
                    ajout("semaine", h.libelle, L["à rendre"], "pret")
                else
                    -- En cours : objectifs remplis sur le total, le détail au survol.
                    local valeur = fait and L["fait"] or (enCours and L["en cours"] or L["à faire"])
                    local detail
                    if objs and #objs > 0 then
                        local finis = 0
                        detail = {}
                        for _, o in ipairs(objs) do
                            if o.fini then finis = finis + 1 end
                            local v = o.total and o.total > 0 and ((o.n or 0) .. "/" .. o.total) or (o.fini and L["fait"] or "")
                            detail[#detail + 1] = { texte = o.texte, valeur = v, fini = o.fini }
                        end
                        valeur = finis .. "/" .. #objs
                    end
                    ajout("semaine", h.libelle, valeur, fait and "fait" or (enCours and "attente" or "afaire")).detail = detail
                end
            end
        end
    end
    if R("agendaHonneur") ~= false and type(p.honneur) == "table" then
        local _, nom = J().monnaie(Agenda.HONNEUR)
        if nom then ajout("semaine", nom, "+" .. (ns.Monnaies and ns.Monnaies.nombre(p.honneur.gagne or 0) or tostring(p.honneur.gagne or 0)), "info") end
        local r = p.renom
        local _, nomR = J().monnaie(Agenda.RENOM)
        if nomR and type(r) == "table" and (r.gagne or 0) > 0 then ajout("semaine", nomR, "+" .. r.gagne, "info") end
    end
    if R("agendaRaids") ~= false then
        for _, v in ipairs(p.verrous or {}) do
            if v.fin > t then ajout("semaine", v.nom, Agenda.duree(v.fin - t), "attente") end
        end
    end
    if R("agendaMetiers") ~= false then
        for _, q in ipairs(Agenda.QUOTIDIEN) do
            if p.connus[q.cle] then
                local fin = p.cds[q.cle] or 0
                ajout("metiers", J().nomSort(q.sort) or q.libelle, fin > t and L["fait"] .. " (" .. Agenda.duree(fin - t) .. ")" or L["à faire"], fin > t and "fait" or "afaire")
            end
        end
        for _, m in ipairs(Agenda.METIERS) do
            if moiMeme then
                -- Tous tes persos : le prochain prêt, la liste au survol.
                local qui = Agenda.recharges(m.cle, t)
                if #qui > 0 then
                    local premier = qui[1]
                    local detail
                    if #qui > 1 or not premier.moi then
                        detail = {}
                        for _, x in ipairs(qui) do
                            detail[#detail + 1] = { texte = x.nom, valeur = x.fin > t and Agenda.duree(x.fin - t) or L["prête"], fini = x.fin <= t }
                        end
                    end
                    local valeur = premier.fin > t and Agenda.duree(premier.fin - t) or L["prête"]
                    if not premier.moi then valeur = premier.nom .. " · " .. valeur end
                    ajout("metiers", nomMetier(m), valeur, premier.fin > t and "attente" or "pret").detail = detail
                end
            elseif p.connus[m.cle] then
                local fin = p.cds[m.cle] or 0
                ajout("metiers", nomMetier(m), fin > t and Agenda.duree(fin - t) or L["prête"], fin > t and "attente" or "pret")
            end
        end
    end
    if R("agendaTaches") ~= false then
        for _, tache in ipairs(Agenda.tachesDe(cle)) do
            local n = Agenda.avancement(p, tache, t)
            local fait = n >= tache.total
            local valeur = tache.total > 1 and (n .. "/" .. tache.total) or (fait and L["fait"] or L["à faire"])
            ajout("taches", tache.nom, valeur, fait and "fait" or "afaire", tache.id)
        end
    end
    if R("agendaInstances") ~= false then
        local c = Agenda.compteInstances(t)
        if c.heure > 0 or c.attente > 0 then
            local valeur = c.heure .. "/" .. Agenda.LIMITE_HEURE
            local etat = "info"
            if c.attente > 0 then valeur, etat = valeur .. "  " .. Agenda.duree(c.attente), "alerte"
            elseif c.heure >= Agenda.LIMITE_HEURE - 1 then etat = "attente" end
            ajout("jeu", L["Instances cette heure"], valeur, etat)
        end
    end
    if R("agendaBoss") == true then
        local tues = {}
        for pnj, b in pairs(Agenda.db().boss) do
            if type(b) == "table" and t - (b.t or 0) < Agenda.BOSS_GARDE then tues[#tues + 1] = b end
        end
        table.sort(tues, function(a, b) return a.t > b.t end)
        for _, b in ipairs(tues) do
            ajout("jeu", b.nom or "?", L["tué il y a %s"]:format(Agenda.duree(t - b.t)), "info")
        end
    end
    if R("agendaCacherFait") == true then
        local garde = {}
        for _, x in ipairs(l) do if x.etat ~= "fait" then garde[#garde + 1] = x end end
        l = garde
    end
    return l
end

-- Exemple de l'aperçu et du mode photo.
function Agenda.exemple()
    return {
        { section = "semaine", texte = L["Baie-du-Butin (hebdo JcE)"], valeur = L["à faire"], etat = "afaire" },
        { section = "semaine", texte = L["Gadgetzan (hebdo JcJ)"], valeur = L["fait"], etat = "fait" },
        { section = "semaine", texte = L["Honneur"], valeur = "+12 450", etat = "info" },
        { section = "semaine", texte = "Molten Core", valeur = Agenda.duree(2 * 86400 + 4 * 3600), etat = "attente" },
        { section = "metiers", texte = L["Transmutation"], valeur = L["prête"], etat = "pret" },
        { section = "metiers", texte = L["Étoffe lunaire"], valeur = Agenda.duree(14 * 3600), etat = "attente" },
        { section = "taches", texte = L["Farmer 20 Cœurs ardents"], valeur = "12/20", etat = "afaire", tache = 0 },
        { section = "jeu", texte = L["Instances cette heure"], valeur = "3/5", etat = "info" },
    }
end

---------------------------------------------------------------------------
-- Tes autres persos (survol du titre) : ce qui les attend.
---------------------------------------------------------------------------

function Agenda.resumeAlts(t)
    t = t or J().maintenant()
    local _, moi = Agenda.moi()
    local fin = Agenda.finSemaine(t)
    local l = {}
    for cle, p in pairs(Agenda.db().persos) do
        if cle ~= moi and type(p) == "table" and p.nom then
            local morceaux, pret = {}, false
            for _, m in ipairs(Agenda.METIERS) do
                if type(p.connus) == "table" and p.connus[m.cle] then
                    local cd = type(p.cds) == "table" and p.cds[m.cle] or 0
                    if cd <= t then
                        morceaux[#morceaux + 1] = L["%s prête"]:format(nomMetier(m)); pret = true
                    else
                        -- En cours : le temps qui reste (vu en jeu, manquait).
                        morceaux[#morceaux + 1] = L["%s dans %s"]:format(nomMetier(m), Agenda.duree(cd - t))
                    end
                end
            end
            for _, h in ipairs(Agenda.HEBDO) do
                if (p.niveau or 0) >= h.niveau and not (fin and type(p.hebdo) == "table" and p.hebdo[h.cle] == fin) then
                    morceaux[#morceaux + 1] = L["%s à faire"]:format(h.libelle)
                end
            end
            local n = 0
            for _, v in ipairs(p.verrous or {}) do if v.fin > t then n = n + 1 end end
            if n > 0 then morceaux[#morceaux + 1] = L["%d verrouillé(s)"]:format(n) end
            l[#l + 1] = { nom = p.nom, cle = cle, classe = p.classe, niveau = p.niveau, texte = table.concat(morceaux, " · "),
                          pret = pret, maj = p.maj }
        end
    end
    table.sort(l, function(a, b)
        if (a.niveau or 0) ~= (b.niveau or 0) then return (a.niveau or 0) > (b.niveau or 0) end
        return a.nom < b.nom
    end)
    return l
end

function Agenda.oublierPerso(cle) Agenda.db().persos[cle] = nil end

-- Une recharge de métier chez tous tes persos qui la connaissent :
-- { { nom, fin, moi } }, la plus proche d'abord (toi d'abord à égalité).
function Agenda.recharges(cleMetier, t)
    local _, moi = Agenda.moi()
    local l = {}
    for cle, p in pairs(Agenda.db().persos) do
        if type(p) == "table" and type(p.connus) == "table" and p.connus[cleMetier] then
            local fin = type(p.cds) == "table" and tonumber(p.cds[cleMetier]) or 0
            l[#l + 1] = { nom = p.nom or cle, fin = math.max(fin, 0), moi = cle == moi }
        end
    end
    table.sort(l, function(a, b)
        local fa, fb = math.max(a.fin, t), math.max(b.fin, t)
        if fa ~= fb then return fa < fb end
        if a.moi ~= b.moi then return a.moi end
        return a.nom < b.nom
    end)
    return l
end

---------------------------------------------------------------------------
-- Partage entre tes comptes WoW : chaque compte garde ses propres données
-- et le jeu n'en lit pas d'autres. Tes persos connectés en même temps (même
-- groupe ou même guilde) s'envoient leurs recharges par message d'addon :
-- un message quand elles changent, un à la connexion, jamais plus.
-- Accepté seulement de toi : même compte Battle.net (empreinte du BattleTag,
-- jamais le BattleTag lui-même) ou un perso de ta liste des Marqueurs.
---------------------------------------------------------------------------

Agenda.PREFIXE = "SGAgenda"

function Agenda.empreinte(s)
    if type(s) ~= "string" or s == "" then return "" end
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return ("%08x"):format(h)
end

local function couper(s, sep)
    local l = {}
    for x in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do l[#l + 1] = x end
    return l
end

-- « E1;jeton;clé;nom;classe;niveau;maj;cle=fin,cle=fin;cle=fin,... » :
-- recharges connues puis hebdos faites.
function Agenda.coder(cle, p, jeton)
    local cds, hebdo = {}, {}
    for k in pairs(type(p.connus) == "table" and p.connus or {}) do
        -- À la minute : une recharge relue à la seconde près ne renvoie rien.
        local fin = tonumber(type(p.cds) == "table" and p.cds[k]) or 0
        cds[#cds + 1] = k .. "=" .. math.floor((fin + 30) / 60) * 60
    end
    for k, fin in pairs(type(p.hebdo) == "table" and p.hebdo or {}) do hebdo[#hebdo + 1] = k .. "=" .. math.floor(tonumber(fin) or 0) end
    table.sort(cds); table.sort(hebdo)
    local nom = tostring(p.nom or ""):gsub("[;,=]", "")
    return table.concat({ "E1", jeton or "", (tostring(cle):gsub(";", "")), nom, tostring(p.classe or ""),
        tostring(p.niveau or 1), tostring(math.floor(p.maj or 0)), table.concat(cds, ","), table.concat(hebdo, ",") }, ";")
end

function Agenda.decoder(msg)
    if type(msg) ~= "string" then return nil end
    local c = couper(msg, ";")
    if c[1] ~= "E1" or #c < 9 or c[3] == "" then return nil end
    local function paires(s)
        local t = {}
        for _, x in ipairs(couper(s, ",")) do
            local k, v = x:match("^([%w_]+)=(%d+)$")
            if k then t[k] = tonumber(v) end
        end
        return t
    end
    return { jeton = c[2], cle = c[3], nom = c[4] ~= "" and c[4] or nil, classe = c[5] ~= "" and c[5] or nil,
             niveau = tonumber(c[6]) or 1, maj = tonumber(c[7]) or 0, cds = paires(c[8]), hebdo = paires(c[9]) }
end

-- Message d'un de tes persos : sa fiche mise à jour (plus récente seulement).
-- deMoi(jeton) dit si le message vient de toi. Rend true si quelque chose a changé.
function Agenda.recevoir(msg, deMoi)
    local e = Agenda.decoder(msg)
    if not e or not deMoi(e.jeton) then return false end
    local _, moi = Agenda.moi()
    if e.cle == moi then return false end
    local d = Agenda.db()
    local p = type(d.persos[e.cle]) == "table" and d.persos[e.cle] or {}
    if (tonumber(p.maj) or 0) > e.maj then return false end
    d.persos[e.cle] = p
    p.nom, p.classe, p.niveau, p.maj = e.nom or p.nom, e.classe or p.classe, e.niveau, e.maj
    p.connus, p.cds, p.hebdo = {}, {}, e.hebdo
    for k, fin in pairs(e.cds) do p.connus[k] = true; p.cds[k] = fin end
    return true
end

---------------------------------------------------------------------------
-- Rappel avant le reset de la semaine : une fois par semaine et par perso,
-- seulement s'il reste des hebdos ou des tâches de la semaine à faire.
---------------------------------------------------------------------------

function Agenda.aRappeler(t)
    if R("agendaRappel") == false then return nil end
    local p, cle = Agenda.moi()
    local s = J().secondesResetSemaine()
    local fin = Agenda.finSemaine(t)
    if not (p and s and fin) or s > (tonumber(R("agendaRappelHeures")) or 6) * 3600 then return nil end
    if p.rappel == fin then return nil end
    local reste = {}
    for _, h in ipairs(Agenda.HEBDO) do
        local fait, enCours = Agenda.etatHebdo(h)
        if not fait and (enCours or (p.niveau or 0) >= h.niveau) then reste[#reste + 1] = h.libelle end
    end
    for _, tache in ipairs(Agenda.tachesDe(cle)) do
        if tache.freq == "semaine" and Agenda.avancement(p, tache, t) < tache.total then reste[#reste + 1] = tache.nom end
    end
    p.rappel = fin
    if #reste == 0 then return nil end
    return reste, s
end
