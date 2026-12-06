-- Builds an Act's branching map from a seed, bottom (layer 1) to top (the Boss)
-- Seeded so the server and every client build the same map, and a restored checkpoint gets it back unchanged
local ExpeditionConfig = require(script.Parent.ExpeditionConfig)

local MapConfig = ExpeditionConfig.Map

local ExpeditionMap = {}

ExpeditionMap.BOSS = "Boss"

function ExpeditionMap.GetNodeId(layer, column)
    return layer .. "-" .. column
end

-- True when the node in the target lane already branches back into this lane on the same layer, so the two links
-- would cross in an X
local function WouldCross(links, layer, column, target)
    if target == column then return false end

    return table.find(links[layer][target], column) ~= nil
end

-- Edge lanes only branch inward, so left alone the two middle lanes rarely trade routes. Adds links between them
-- on random layers that have none until there are MIN_CENTER_LINKS (one direction per layer, so they never cross)
local function AddCenterLinks(links, random)
    local left = MapConfig.WIDTH // 2
    local right = left + 1
    local count = 0
    local open = {}

    for layer = 1, MapConfig.LAYERS - 1 do
        local crosses = table.find(links[layer][left], right) or table.find(links[layer][right], left)

        if crosses then
            count += 1
        else
            table.insert(open, layer)
        end
    end

    while count < MapConfig.MIN_CENTER_LINKS and #open > 0 do
        local layer = table.remove(open, random:NextInteger(1, #open))

        if random:NextInteger(0, 1) == 0 then
            table.insert(links[layer][left], right)
        else
            table.insert(links[layer][right], left)
        end

        count += 1
    end
end

-- Every lane has a node on every layer, like the old Campaign map: each node links straight up, sometimes also into
-- a neighboring lane, and a branch can replace the straight link as long as no node is left without a way in
-- Routes never cross: two neighboring lanes can't branch into each other on the same layer
local function BuildLinks(random)
    local links = {}
    local parents = {}

    for layer = 1, MapConfig.LAYERS do
        links[layer] = {}
        parents[layer] = {}

        for column = 1, MapConfig.WIDTH do
            links[layer][column] = {}
            parents[layer][column] = 0
        end
    end

    for layer = 1, MapConfig.LAYERS - 1 do
        for column = 1, MapConfig.WIDTH do
            local targets = links[layer][column]
            table.insert(targets, column)
            parents[layer + 1][column] += 1

            if random:NextNumber() < MapConfig.BRANCH_CHANCE then
                local side = random:NextInteger(0, 1) == 0 and -1 or 1

                local function IsOpen(target)
                    return target >= 1 and target <= MapConfig.WIDTH and not WouldCross(links, layer, column, target)
                end

                if not IsOpen(column + side) then
                    side = -side
                end

                if IsOpen(column + side) then
                    table.insert(targets, column + side)
                    parents[layer + 1][column + side] += 1
                end
            end
        end

        for column = 1, MapConfig.WIDTH do
            local targets = links[layer][column]

            if #targets > 1 and parents[layer + 1][column] > 1 and random:NextNumber() < MapConfig.MERGE_CHANCE then
                table.remove(targets, table.find(targets, column))
                parents[layer + 1][column] -= 1
            end
        end
    end

    AddCenterLinks(links, random)

    return links
end

local function PickWeighted(random, weights)
    local total = 0

    for _, weight in pairs(weights) do
        total += weight
    end

    local roll = random:NextNumber() * total

    -- Fixed order so the same seed always picks the same type
    for _, nodeType in ipairs({"Battle", "Mystery", "Elite", "Shop", "Rest"}) do
        local weight = weights[nodeType]

        if weight then
            roll -= weight
            if roll <= 0 then return nodeType end
        end
    end

    return "Battle"
end

local function HasNeighborOfType(nodes, nodeId, nodeType)
    local node = nodes[nodeId]

    for _, link in ipairs(node.Links) do
        if nodes[link] and nodes[link].Type == nodeType then return true end
    end

    for _, parentId in ipairs(node.Parents) do
        if nodes[parentId].Type == nodeType then return true end
    end

    return false
end

local function AssignTypes(nodes, order, random)
    local weights = MapConfig.Weights

    -- The layer under the Boss is all Rest Sites, set first so the layer below never rolls one back to back with it
    for column = 1, MapConfig.WIDTH do
        nodes[ExpeditionMap.GetNodeId(MapConfig.LAYERS, column)].Type = "Rest"
    end

    for _, nodeId in ipairs(order) do
        local node = nodes[nodeId]

        if node.Layer == 1 then
            node.Type = "Battle"
            continue
        end

        if node.Layer == MapConfig.LAYERS then continue end

        local nodeType = PickWeighted(random, weights)

        -- Rest Sites and Elites never follow one of their own kind
        for _ = 1, 10 do
            if not MapConfig.NO_REPEAT[nodeType] or not HasNeighborOfType(nodes, nodeId, nodeType) then break end
            nodeType = PickWeighted(random, weights)
        end

        if MapConfig.NO_REPEAT[nodeType] and HasNeighborOfType(nodes, nodeId, nodeType) then
            nodeType = "Battle"
        end

        node.Type = nodeType
    end

    -- Every Act has at least one Rest Site and Shop, placed on a node that keeps the no-repeat rule
    local counts = {}

    for _, nodeId in ipairs(order) do
        local nodeType = nodes[nodeId].Type
        counts[nodeType] = (counts[nodeType] or 0) + 1
    end

    for _, required in ipairs(MapConfig.REQUIRED) do
        if (counts[required] or 0) > 0 then continue end

        local candidates = {}

        for _, nodeId in ipairs(order) do
            local node = nodes[nodeId]
            local isLast = table.find(MapConfig.REQUIRED, node.Type) and counts[node.Type] == 1

            if node.Layer > 1 and node.Layer < MapConfig.LAYERS and not isLast and not HasNeighborOfType(nodes, nodeId, required) then
                table.insert(candidates, nodeId)
            end
        end

        if #candidates > 0 then
            local node = nodes[candidates[random:NextInteger(1, #candidates)]]
            counts[node.Type] -= 1
            node.Type = required
            counts[required] = 1
        end
    end
end

-- Fewest (or with isMost, most) Rest Sites on any route from the bottom up to each node, and the parent that route
-- came through
local function CountRouteRests(nodes, order, isMost)
    local counts = {}
    local via = {}

    for _, nodeId in ipairs(order) do
        local node = nodes[nodeId]
        local best, bestParent = 0, nil

        for _, parentId in ipairs(node.Parents) do
            local count = counts[parentId]
            if bestParent == nil or (isMost and count > best) or (not isMost and count < best) then
                best, bestParent = count, parentId
            end
        end

        counts[nodeId] = best + (node.Type == "Rest" and 1 or 0)
        via[nodeId] = bestParent
    end

    return counts, via
end

-- The worst route's Rest count up to the top layer, and that route bottom to top
local function GetExtremeRoute(nodes, order, isMost)
    local counts, via = CountRouteRests(nodes, order, isMost)

    local worstId = nil
    for column = 1, MapConfig.WIDTH do
        local nodeId = ExpeditionMap.GetNodeId(MapConfig.LAYERS, column)
        if not worstId or (isMost and counts[nodeId] > counts[worstId]) or (not isMost and counts[nodeId] < counts[worstId]) then
            worstId = nodeId
        end
    end

    local route = {}
    local nodeId = worstId
    while nodeId do
        table.insert(route, 1, nodeId)
        nodeId = via[nodeId]
    end

    return counts[worstId], route
end

-- Turns nodes on the route with the fewest Rest Sites into Rest Sites until every route has enough, picking the
-- node furthest from that route's other Rest Sites so they spread out (and never land back to back)
local function AddRouteRests(nodes, order, random)
    for _ = 1, 40 do
        local fewest, route = GetExtremeRoute(nodes, order, false)
        if fewest >= MapConfig.MIN_RESTS_PER_ROUTE then return true end

        -- The start of the Act counts as an edge too, so the first extra Rest lands mid-Act rather than at the bottom
        local restLayers = {0}
        for _, routeId in ipairs(route) do
            if nodes[routeId].Type == "Rest" then
                table.insert(restLayers, nodes[routeId].Layer)
            end
        end

        local shops = 0
        for _, otherId in ipairs(order) do
            if nodes[otherId].Type == "Shop" then
                shops += 1
            end
        end

        local best, bestGap = nil, -1
        for _, routeId in ipairs(route) do
            local node = nodes[routeId]
            -- The Act's only Shop stays
            local canPlace = node.Layer > 1 and node.Type ~= "Rest" and (node.Type ~= "Shop" or shops > 1)
                and not HasNeighborOfType(nodes, routeId, "Rest")

            if canPlace then
                local gap = math.huge
                for _, layer in ipairs(restLayers) do
                    gap = math.min(gap, math.abs(layer - node.Layer))
                end
                -- Ties are broken by the seed so the same seed always builds the same map
                gap += random:NextNumber() * 0.5

                if gap > bestGap then
                    best, bestGap = node, gap
                end
            end
        end

        if not best then return false end
        best.Type = "Rest"
    end

    return false
end

-- Turns Rest Sites on the route with the most back into Battles or Mysteries until no route has too many, skipping any
-- whose loss would leave another route short; the top row before the Boss always stays
local function TrimRouteRests(nodes, order, random)
    local weights = {Battle = MapConfig.Weights.Battle, Mystery = MapConfig.Weights.Mystery}

    for _ = 1, 40 do
        local most, route = GetExtremeRoute(nodes, order, true)
        if most <= MapConfig.MAX_RESTS_PER_ROUTE then return true end

        local trimmed = false
        for _, routeId in ipairs(route) do
            local node = nodes[routeId]

            if node.Type == "Rest" and node.Layer < MapConfig.LAYERS then
                node.Type = PickWeighted(random, weights)

                if GetExtremeRoute(nodes, order, false) >= MapConfig.MIN_RESTS_PER_ROUTE then
                    trimmed = true
                    break
                end

                node.Type = "Rest"
            end
        end

        if not trimmed then return false end
    end

    return false
end

-- When the spread-out Rests can't fit between the limits (rare), whole rows of Rest Sites are evenly spaced below the top one instead,
-- which every route has to pass through. Any other Rest Sites under the top row go back to Battles so none are back to back
local function AddRestRows(nodes, order)
    local extra = MapConfig.MIN_RESTS_PER_ROUTE - 1
    local rows = {}

    for i = 1, extra do
        rows[math.round(1 + i * (MapConfig.LAYERS - 1) / (extra + 1))] = true
    end

    for _, nodeId in ipairs(order) do
        local node = nodes[nodeId]

        if node.Layer < MapConfig.LAYERS then
            if rows[node.Layer] then
                node.Type = "Rest"
            elseif node.Type == "Rest" then
                node.Type = "Battle"
            end
        end
    end

    -- Keeps the Act's Shop if a row of Rests replaced it
    for _, nodeId in ipairs(order) do
        if nodes[nodeId].Type == "Shop" then return end
    end

    for _, nodeId in ipairs(order) do
        local node = nodes[nodeId]

        if node.Layer > 1 and node.Type == "Battle" then
            node.Type = "Shop"
            return
        end
    end
end

-- Returns {Nodes = id -> {Layer, Column, Type, Links, Parents}, Starts = layer 1 ids}
function ExpeditionMap.Build(seed)
    local random = Random.new(seed)
    local links = BuildLinks(random)

    local nodes = {}
    local order = {}

    for layer = 1, MapConfig.LAYERS do
        for column = 1, MapConfig.WIDTH do
            local nodeId = ExpeditionMap.GetNodeId(layer, column)
            nodes[nodeId] = {Layer = layer, Column = column, Type = nil, Links = {}, Parents = {}}
            table.insert(order, nodeId)
        end
    end

    for layer = 1, MapConfig.LAYERS - 1 do
        for column = 1, MapConfig.WIDTH do
            local fromId = ExpeditionMap.GetNodeId(layer, column)
            local targets = links[layer][column]
            table.sort(targets)

            for _, target in ipairs(targets) do
                local toId = ExpeditionMap.GetNodeId(layer + 1, target)

                table.insert(nodes[fromId].Links, toId)
                table.insert(nodes[toId].Parents, fromId)
            end
        end
    end

    -- Every lane ends at the Boss
    nodes[ExpeditionMap.BOSS] = {Layer = MapConfig.LAYERS + 1, Column = nil, Type = "Boss", Links = {}, Parents = {}}

    for column = 1, MapConfig.WIDTH do
        local nodeId = ExpeditionMap.GetNodeId(MapConfig.LAYERS, column)
        table.insert(nodes[nodeId].Links, ExpeditionMap.BOSS)
        table.insert(nodes[ExpeditionMap.BOSS].Parents, nodeId)
    end

    AssignTypes(nodes, order, random)
    if not AddRouteRests(nodes, order, random) or not TrimRouteRests(nodes, order, random) then
        AddRestRows(nodes, order)
    end

    local starts = {}

    for column = 1, MapConfig.WIDTH do
        table.insert(starts, ExpeditionMap.GetNodeId(1, column))
    end

    return {Nodes = nodes, Starts = starts}
end

return ExpeditionMap
