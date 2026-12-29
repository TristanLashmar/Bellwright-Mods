-- Companion_Fast_Travel: companions come along when a player fast travels from a normal signpost.
-- Runs on the server only; players install nothing. Needs UE4SS v4.0.0 on a Windows dedicated server.
--
-- Signposts are left exactly as they are. Players' games send an ordinary "take me to this sign" request;
-- this script then asks the game's own group travel code to bring the companions standing next to that player.
-- Other players are never moved. Edits no game files. Results are written to ue4ss\UE4SS.log.

local TAG = "[Companion_Fast_Travel] "
local BROKER = "/Script/Mist.MistDataBrokerPlayerComponent:"
local DEFAULT_RADIUS = 1500.0 -- 15 m, the game's own signpost range

local function log(msg) print(TAG .. msg .. "\n") end
local function valid(o) return o ~= nil and o:IsValid() end
local function copyGuid(g) return { A = g.A, B = g.B, C = g.C, D = g.D } end

local function distance2(a, b)
    local p, q = a:K2_GetActorLocation(), b:K2_GetActorLocation()
    return (p.X - q.X) ^ 2 + (p.Y - q.Y) ^ 2 + (p.Z - q.Z) ^ 2
end

-- The player character behind the request (the component may sit on the character, its controller or its state).
local function playerPawn(broker)
    local owner = broker:GetOwner()
    if not valid(owner) then return nil end
    if owner:IsA("/Script/Mist.MistPlayer") then return owner end
    local pawn = nil
    if owner:IsA("/Script/Engine.Controller") then pawn = owner.Pawn
    elseif owner:IsA("/Script/Engine.PlayerState") then pawn = owner.PawnPrivate end
    return valid(pawn) and pawn or nil
end

local function nearestSign(pawn)
    local best, bestD
    for _, sign in ipairs(FindAllOf("MistFastTravelComponent") or {}) do
        local actor = valid(sign) and sign:GetOwner() or nil
        if valid(actor) then
            local d = distance2(actor, pawn)
            if not bestD or d < bestD then best, bestD = sign, d end
        end
    end
    return best
end

-- Player squads only, so patrols and bandits are never picked up.
local function playerSquads()
    local squads = {}
    for _, world in ipairs(FindAllOf("MistWorldData") or {}) do
        world.PlayerCombatGroups:ForEach(function(_, e)
            local g = e:get()
            if valid(g) then squads[g:GetAddress()] = true end
        end)
    end
    return squads
end

local function companionsNear(pawn, radius)
    local squads, found = playerSquads(), {}
    for _, npc in ipairs(FindAllOf("MistNpcData") or {}) do
        if valid(npc) and valid(npc.CombatGroup) and squads[npc.CombatGroup:GetAddress()] then
            local actor = npc.NpcActor
            if valid(actor) and npc.Health > 0 and distance2(actor, pawn) <= radius * radius then
                found[#found + 1] = copyGuid(actor.PersistentGuid)
            end
        end
    end
    return found
end

-- The game travels in two steps: first (instant = false) the player moves and sees the loading screen, then, once
-- the area has loaded, the player's game repeats the request with instant = true. Companions only move in step two,
-- so remember who was standing there in step one.
local trips = {}   -- player's broker address -> { target, source, companions }
local busy = false -- our own call below triggers the same hook; ignore it

local function sameGuid(a, b) return a.A == b.A and a.B == b.B and a.C == b.C and a.D == b.D end

local function startTrip(broker, target)
    trips[broker:GetAddress()] = nil
    local pawn = playerPawn(broker)
    if not pawn then log("no player character for this request") return end
    local sign = nearestSign(pawn)
    if not sign then log("no signpost near the player") return end
    local companions = companionsNear(pawn, sign.TeleportRadius > 0 and sign.TeleportRadius or DEFAULT_RADIUS)
    log(string.format("player travelling, %d companion(s) close enough", #companions))
    if #companions > 0 then
        trips[broker:GetAddress()] = { target = target, source = copyGuid(sign:GetOwner().PersistentGuid), companions = companions }
    end
end

-- Sent on every step-two request, as the game itself does, until the player's loading screen closes.
local function bringCompanions(broker, target)
    local trip = trips[broker:GetAddress()]
    if not trip or not sameGuid(trip.target, target) then return end
    broker:ServerExecuteGroupTeleport(trip.target, trip.source, trip.companions, {}, {}, true)
    if not trip.sent then trip.sent = true; log(#trip.companions .. " companion(s) sent to the player") end
end

local function onRequest(broker, target, instant)
    if busy then return end
    busy = true
    local ok, err = pcall(instant and bringCompanions or startTrip, broker, target)
    busy = false
    if not ok then log("FAILED, companions stay behind: " .. tostring(err)) end
end

-- Normal trip.
RegisterHook(BROKER .. "ServerExecuteTeleportToSign", function(self, target, instant)
    if not busy then onRequest(self:get(), copyGuid(target:get()), instant:get()) end
end)

-- Trip where the player's game already sends farm animals along but no companions.
RegisterHook(BROKER .. "ServerExecuteGroupTeleport", function(self, target, _, npcs, _, _, instant)
    if not busy and #npcs:get() == 0 then onRequest(self:get(), copyGuid(target:get()), instant:get()) end
end)

log("Loaded")
