-- IlanStream • Arrivée dans l'Eifel • OBS Studio
-- Déclenche les deux pages locales et, si demandé, la scène principale de jeu.
local obs = obslua
local large, vertical, jeu = "", "", ""
local attente = nil
local touches = {}
local function avertir(message)
    obs.script_log(obs.LOG_WARNING, "IlanStream / " .. message)
end

local function navigateur(s)
    return s and obs.obs_source_get_id(s) == "browser_source"
end

local function afficher_nom()
    local s = obs.obs_frontend_get_current_scene()
    if not s then return "" end
    local nom = obs.obs_source_get_name(s)
    obs.obs_source_release(s)
    return nom
end

local function action(nom, evt)
    if nom == "" then return false end
    local source = obs.obs_get_source_by_name(nom)
    if not source then return false end
    local ok = false
    if navigateur(source) and obs.obs_source_active(source) then
        if evt then
            local ph = obs.obs_source_get_proc_handler(source)
            if ph then
                local d = obs.calldata_create()
                obs.calldata_set_string(d, "eventName", evt)
                obs.calldata_set_string(d, "jsonString", "{}")
                ok = obs.proc_handler_call(ph, "javascript_event", d)
                obs.calldata_destroy(d)
            end
        else
            ok = true
        end
    end
    obs.obs_source_release(source)
    return ok
end

local function emettre(evt)
    local a = action(large, evt)
    local b = vertical ~= large and action(vertical, evt)
    if not (a or b) then
        avertir("Vérifie les sources Navigateur et affiche la scène d’attente dans le programme.")
    end
    return a or b
end

local fin
local function annuler()
    if attente then
        obs.timer_remove(fin)
        attente = nil
    end
end
fin = function()
    local a = attente
    annuler()
    if not a or a.cible == "" or a.depart == "" or a.cible == a.depart then return end
    if afficher_nom() ~= a.depart or not (action(large) or action(vertical)) then return end
    local s = obs.obs_get_source_by_name(a.cible)
    if s and obs.obs_scene_from_source(s) then
        obs.obs_frontend_set_current_scene(s)
    else
        avertir("La scène de jeu sélectionnée est introuvable.")
    end
    if s then obs.obs_source_release(s) end
end
local function lancer(pressed)
    if not pressed or attente then return end
    local depart = afficher_nom()
    if not emettre("ilan-contact") then return end
    attente = { depart = depart, cible = jeu }
    obs.timer_add(fin, 10000)
end
local function reprendre(pressed)
    if not pressed then return end
    annuler()
    emettre("ilan-reset")
end
local function changement(event)
    if not attente then return end
    if event == obs.OBS_FRONTEND_EVENT_SCENE_CHANGED or
       event == obs.OBS_FRONTEND_EVENT_SCENE_COLLECTION_CHANGING or
       event == obs.OBS_FRONTEND_EVENT_EXIT then
        annuler()
    end
end

function script_description()
    return "<b>IlanStream · Arrivée dans l’Eifel</b><br>Choisis les sources Navigateur utilisées, puis la scène de jeu si tu souhaites une bascule automatique au bout de 10 secondes.<br><br>Dans les raccourcis OBS, cherche « IlanStream ». La commande de reprise annule un départ en cours."
end
local function liste(p, cle, label, vide, noms)
    local champ = obs.obs_properties_add_list(p, cle, label, obs.OBS_COMBO_TYPE_LIST, obs.OBS_COMBO_FORMAT_STRING)
    obs.obs_property_list_add_string(champ, vide, "")
    for _, nom in ipairs(noms) do obs.obs_property_list_add_string(champ, nom, nom) end
end
function script_properties()
    local p = obs.obs_properties_create()
    local noms, destinations = {}, {}
    local sources = obs.obs_enum_sources()
    if sources then
        for _, s in ipairs(sources) do
            if navigateur(s) then table.insert(noms, obs.obs_source_get_name(s)) end
        end
        obs.source_list_release(sources)
    end
    table.sort(noms)
    local scenes = obs.obs_frontend_get_scenes()
    if scenes then
        for _, s in ipairs(scenes) do table.insert(destinations, obs.obs_source_get_name(s)) end
        obs.source_list_release(scenes)
    end
    liste(p,"large","Source Twitch","Aucune",noms)
    liste(p,"vertical","Source TikTok","Aucune",noms)
    liste(p,"jeu","Scène de jeu","Bascule manuelle",destinations)
    obs.obs_properties_add_button(p,"contact","Démarrer la R34",function() lancer(true) return false end)
    obs.obs_properties_add_button(p,"reprise","Annuler et rejouer l’intro",function() reprendre(true) return false end)
    return p
end
function script_update(settings)
    local w = obs.obs_data_get_string(settings,"large")
    local h = obs.obs_data_get_string(settings,"vertical")
    local j = obs.obs_data_get_string(settings,"jeu")
    if w ~= large or h ~= vertical or j ~= jeu then annuler() end
    large, vertical, jeu = w, h, j
end
local function touche(settings, cle, libelle, fn)
    local id = obs.obs_hotkey_register_frontend("ilanstream.eifel." .. cle, "IlanStream – " .. libelle, fn)
    touches[cle] = { id = id, fn = fn }
    local config = obs.obs_data_get_array(settings,cle)
    if config then
        obs.obs_hotkey_load(id,config)
        obs.obs_data_array_release(config)
    end
end
function script_load(settings)
    script_update(settings)
    touche(settings,"depart","Démarrer la R34",lancer)
    touche(settings,"retour","Annuler et rejouer l’intro",reprendre)
    obs.obs_frontend_add_event_callback(changement)
end
function script_save(settings)
    for cle, t in pairs(touches) do
        local arr = obs.obs_hotkey_save(t.id)
        if arr then
            obs.obs_data_set_array(settings,cle,arr)
            obs.obs_data_array_release(arr)
        end
    end
end
function script_unload()
    annuler()
    obs.obs_frontend_remove_event_callback(changement)
    for _, t in pairs(touches) do obs.obs_hotkey_unregister(t.fn) end
    touches = {}
end
