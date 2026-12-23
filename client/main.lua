-- The desk and the page. The server decides everything; the page only asks.
local isOpen, opening, zone = false, false, nil
local GENERIC = { ok = false, err = 'err_generic' }

local function notify(key, kind) exports['rsg-core']:Notify({ description = L(key), type = kind, icon = 'briefcase' }) end

local function close()
    if not isOpen then return end
    isOpen = false
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function open()
    if isOpen or opening or IsPauseMenuActive() or IsNuiFocused() or IsEntityDead(PlayerPedId()) then return end
    opening = true
    local data = Callback.await('open')
    opening = false
    if not data or not data.ok then return notify('err_generic', 'error') end
    if IsNuiFocused() then return end
    isOpen = true
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    SendNUIMessage({ action = 'open', labels = LocaleTable(), data = data, lang = GetConvar('rsg_locale', 'en') })
    CreateThread(function()
        while isOpen do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true) -- push to talk
            if IsEntityDead(PlayerPedId()) then close() end
            Wait(0)
        end
    end)
end

RegisterNUICallback('close', function(_, cb) close() cb({ ok = true }) end)
-- While a text box has the cursor the game gets no keys.
RegisterNUICallback('typing', function(data, cb)
    cb({})
    if isOpen then SetNuiFocusKeepInput(not (type(data) == 'table' and data.on == true)) end
end)

local ASKS = { open = {}, report = {}, apply = { 'job' }, withdraw = { 'job' }, book = { 'ahead', 'days' }, cancel = { 'id' }, review = { 'id', 'stars', 'text' },
    funding = { 'job', 'percent' }, toggle = { 'job' }, runReport = {} }
for name, fields in pairs(ASKS) do
    RegisterNUICallback(name, function(data, cb)
        if not isOpen or type(data) ~= 'table' then return cb(GENERIC) end
        cb(Callback.await(name, data[fields[1]], data[fields[2]], data[fields[3]]) or GENERIC)
    end)
end

if Config.Command then RegisterCommand(Config.Command, function() if isOpen then close() else open() end end, false) end

---------------------------------------------------------------- the desk
local function useTarget() return Config.UseTarget and GetResourceState('rsg-target') == 'started' end

local function removeZone()
    if zone and GetResourceState('rsg-target') == 'started' then exports['rsg-target']:removeZone(zone) end
    zone = nil
end

local function registerTarget()
    if not useTarget() then return end
    removeZone()
    zone = exports['rsg-target']:addSphereZone({ coords = Config.Desk.coords, radius = 1.5, name = 'rsg-jobcentre:desk', options = {
        { name = 'jobcentre_open', label = L('target_open'), icon = 'fa-solid fa-briefcase', distance = Config.Desk.distance, onSelect = open },
    } })
end
AddEventHandler('onClientResourceStart', function(res) if res == 'rsg-target' then zone = nil registerTarget() end end)

CreateThread(function()
    local d = Config.Desk.coords
    if Config.Blip then
        local b = AddBlipForCoord(d.x, d.y, d.z)
        SetBlipSprite(b, Config.Blip.sprite)
        SetBlipColour(b, Config.Blip.colour)
        SetBlipScale(b, Config.Blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(L('title'))
        EndTextCommandSetBlipName(b)
    end
    local tries = 0
    while Config.UseTarget and GetResourceState('rsg-target') ~= 'started' and tries < 100 do Wait(100) tries = tries + 1 end
    if not zone then registerTarget() end
    while true do
        local wait, ped = 1000, PlayerPedId()
        local gap = #(GetEntityCoords(ped) - d)
        if gap < 20.0 then
            wait = 0
            -- The marker also shows with rsg-target, because there is nobody behind the desk to look for.
            DrawMarker(1, d.x, d.y, d.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 0.6, 96, 165, 250, 140, false, false, 2, false, nil, nil, false)
            if not useTarget() and gap < Config.Desk.distance and not isOpen and not IsPedInAnyVehicle(ped, false) then
                BeginTextCommandDisplayHelp('STRING')
                AddTextComponentSubstringPlayerName(L('prompt_open'))
                EndTextCommandDisplayHelp(0, false, true, -1)
                if IsControlJustPressed(0, 38) then CreateThread(open) end
            end
        end
        Wait(wait)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    close()
    removeZone()
end)
