-- Villager_Fast_Travel: villagers in player settlements use fast travel signposts on long walks.
-- Runs on the server only; players install nothing. Needs UE4SS v4.0.0 on a Windows dedicated server.
--
-- A villager still pays for the walk to the nearest signpost: after covering that distance towards the goal, they
-- continue from the signpost nearest the goal. The game then finds them a new route by itself.
-- Only villagers with no player nearby are moved (the game runs those in a simple "background" mode).
-- Edits no game files. Results are written to ue4ss\UE4SS.log.

local TAG = "[Villager_Fast_Travel] "
local TICK_MS = 3000
local MIN_SAVING = 75       -- metres a trip must get shorter by
local PLAYER_DISTANCE = 150 -- metres; never arrive at a signpost with a player this close
local ROLES = { [0] = true, [6] = true, [10] = true } -- worker, villager, transporter

local function log(msg) print(TAG .. msg .. "\n") end
local function valid(o) return o ~= nil and o:IsValid() end

-- Game values that UE4SS cannot see by name, placed relative to a neighbour it can see.
-- Everything read through these is checked before use (see usableSigns and follow).
local MOVE, SIGN = "/Script/Mist.MistNpcBackgroundMovementComponent", "/Script/Mist.MistFastTravelData"
local function hidden(class, name, kind, neighbour, offset)
    RegisterCustomProperty({ Name = name, Type = kind, BelongsToClass = class,
        OffsetInternal = { Property = neighbour, RelativeOffset = offset } })
end
hidden(MOVE, "VS_TargetX", PropertyTypes.Int64Property, "PathResetDistanceThreshold", 0x30)
hidden(MOVE, "VS_TargetY", PropertyTypes.Int64Property, "PathResetDistanceThreshold", 0x38)
hidden(MOVE, "VS_TargetZ", PropertyTypes.Int64Property, "PathResetDistanceThreshold", 0x40)
hidden(MOVE, "VS_Speed", PropertyTypes.FloatProperty, "PathResetDistanceThreshold", 0xA0)
hidden(SIGN, "VS_ArriveX", PropertyTypes.Int64Property, "FastTravelComponent", 0x20)
hidden(SIGN, "VS_ArriveY", PropertyTypes.Int64Property, "FastTravelComponent", 0x28)
hidden(SIGN, "VS_ArriveZ", PropertyTypes.Int64Property, "FastTravelComponent", 0x30)
hidden(SIGN, "VS_Available", PropertyTypes.Int8Property, "FastTravelComponent", 0x38)

local function double(bits) return (string.unpack("d", string.pack("i8", bits))) end
local function location(actor)
    local l = actor:K2_GetActorLocation()
    return { X = l.X, Y = l.Y, Z = l.Z }
end
local function metres(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2 + (a.Z - b.Z) ^ 2) / 100 end

-- Signposts players can use now. Returns nil if the values make no sense, which means the game has changed.
local function usableSigns()
    local signs = {}
    for _, component in ipairs(FindAllOf("MistFastTravelComponent") or {}) do
        local data = valid(component) and component.Data or nil
        local actor = valid(data) and component:GetOwner() or nil
        if valid(actor) then
            local arrive = { X = double(data.VS_ArriveX), Y = double(data.VS_ArriveY), Z = double(data.VS_ArriveZ) }
            local available = data.VS_Available
            if not (metres(arrive, location(actor)) < 50) or (available ~= 0 and available ~= 1) then return nil end
            if available == 1 then signs[#signs + 1] = arrive end
        end
    end
    return signs
end

local function nearest(signs, place)
    local best, bestD = nil, math.huge
    for _, sign in ipairs(signs) do
        local d = metres(sign, place)
        if d < bestD then best, bestD = sign, d end
    end
    return best, bestD
end

local function playerNear(place)
    for _, player in ipairs(FindAllOf("MistPlayer") or {}) do
        if valid(player) and metres(location(player), place) < PLAYER_DISTANCE then return true end
    end
    return false
end

-- Ordinary villagers on foot and on their own: no squads, fighters, prisoners, riders, carts or led animals.
local function mayTravel(npc, actor)
    return ROLES[npc.Role] and npc.Health > 0 and actor.State == 0
        and not valid(npc.CombatGroup) and not valid(npc.AssignedParty)
        and not valid(actor.AssignedHorse) and not valid(actor.AssignedCart)
        and not valid(actor.LeadingCharacter) and #actor.FollowingCharacters == 0
        and not actor.LogicLayerComponent:IsForeground()
end

local trips = {} -- villager -> { target, place, walked, need }
local lastTime, disabled = nil, false

local function follow(npc, signs, seconds)
    local key, actor = npc:GetAddress(), npc.NpcActor
    if not valid(actor) or not valid(actor.BackgroundMovement) or not mayTravel(npc, actor) then trips[key] = nil return end

    local move, here = actor.BackgroundMovement, location(actor)
    local target = { X = double(move.VS_TargetX), Y = double(move.VS_TargetY), Z = double(move.VS_TargetZ) }
    local left = metres(here, target)
    if not (left < 20000) then trips[key] = nil return end -- no goal, or not a number

    local trip = trips[key]
    if not trip or metres(trip.target, target) > 5 then
        local from, toSign = nearest(signs, here)
        local to, fromSign = nearest(signs, target)
        local worth = from ~= nil and from ~= to and toSign + fromSign + MIN_SAVING < left
        trips[key] = { target = target, place = here, walked = 0, need = worth and toSign or nil }
        return
    end

    local step = metres(trip.place, here)
    trip.place = here
    if not trip.need or step < 0.1 then return end
    -- The stored speed must agree with how far they really went, or we are not reading what we think we are.
    local expected = move.VS_Speed / 100 * seconds
    if not (step < expected * 1.5 + 1) then trip.need = nil return end
    trip.walked = trip.walked + step
    if trip.walked < trip.need then return end

    local to, fromSign = nearest(signs, target)
    if not to or fromSign + MIN_SAVING / 2 > left then trip.need = nil return end
    if playerNear(to) then return end -- keep walking, try again next time
    trip.need = nil
    if actor:K2_SetActorLocation(to, false, {}, true) then
        trip.place = location(actor)
        log(string.format("%s %s took the signposts: %.0f m left to walk is now %.0f m",
            npc.FirstName:ToString(), npc.LastName:ToString(), left, metres(trip.place, target)))
    end
end

local function tick()
    local state = FindFirstOf("GameStateBase")
    if not valid(state) then return end
    local now = state:GetServerWorldTimeSeconds()
    if not lastTime or now < lastTime then trips, lastTime = {}, now return end -- new world
    local seconds = now - lastTime
    if now < 15 or seconds < 1 then return end -- still loading, or paused because nobody is on
    lastTime = now

    local signs = usableSigns()
    if not signs then
        disabled = true
        log("SWITCHED OFF: the signpost data looks different, so the game has probably been updated. Nothing was moved.")
        return
    end
    if #signs < 2 then return end
    local mine = {}
    for _, npc in ipairs(FindAllOf("MistNpcData") or {}) do
        local settlement = valid(npc) and npc.Settlement or nil
        if valid(settlement) then
            local id = settlement:GetAddress()
            if mine[id] == nil then mine[id] = settlement:BelongsToPlayer() end
            if mine[id] then follow(npc, signs, seconds) end
        end
    end
end

local failures = 0
LoopInGameThreadWithDelay(TICK_MS, function()
    if disabled then return end
    local ok, err = pcall(tick)
    if ok then failures = 0 return end
    failures = failures + 1
    if failures == 5 then
        disabled = true
        log("SWITCHED OFF after repeated errors; villagers walk as normal: " .. tostring(err))
    end
end)

log("Loaded")
