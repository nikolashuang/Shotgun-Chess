local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BoardConfig = require(ReplicatedStorage.Shared.Board.BoardConfig)
local BoardRules = require(ReplicatedStorage.Shared.Board.BoardRules)
local SiegeConfig = require(ReplicatedStorage.Shared.Siege.SiegeConfig)

-- A King walking by himself during the intermission: the shortest way to a tile in king steps, through Light Barriers
local SiegeWalk = {}

local function GetKey(column, row)
    return column * 100 + row
end

-- Tiles from the King (not included) to the nearest tile isGoal(column, row) accepts, or nil if there's no way.
-- An empty list means he's already there
function SiegeWalk.FindPath(rules, match, king, isGoal)
    if isGoal(king.Column, king.Row) then return {} end

    local from = {[GetKey(king.Column, king.Row)] = false}
    local queue = {{Column = king.Column, Row = king.Row}}
    local index = 1

    while queue[index] do
        local tile = queue[index]
        index += 1

        -- Straight steps first, so he doesn't zigzag
        for _, step in ipairs({{0, 1}, {0, -1}, {1, 0}, {-1, 0}, {1, 1}, {1, -1}, {-1, 1}, {-1, -1}}) do
            for reach = 1, SiegeConfig.PASS_GATES + 1 do
                local column, row = tile.Column + step[1] * reach, tile.Row + step[2] * reach
                local key = GetKey(column, row)

                if not BoardRules.IsOnBoard(column, row) or from[key] ~= nil or match:IsOccupied(column, row) then continue end
                -- Further than one tile only through Light Barriers
                if reach >= 2 and not rules:CanPassThrough(match, tile, column, row) then continue end

                from[key] = tile

                if isGoal(column, row) then
                    local path = {{Column = column, Row = row}}
                    local previous = tile

                    while from[GetKey(previous.Column, previous.Row)] do
                        table.insert(path, 1, previous)
                        previous = from[GetKey(previous.Column, previous.Row)]
                    end

                    return path
                end

                table.insert(queue, {Column = column, Row = row})
            end
        end
    end

    return nil
end

-- Walks him there a tile at a time, then calls onArrive. A newer walk, or the intermission ending, stops this one
function SiegeWalk.Start(rules, match, side, isGoal, onArrive)
    local state = rules:GetKing(side)
    local path = SiegeWalk.FindPath(rules, match, side.King, isGoal)

    if not path then
        side:Send("SiegeCall", "No way through")
        return
    end

    local walk = {}
    state.Walk = walk

    task.spawn(function()
        for _, tile in ipairs(path) do
            match:UseBoard()
            -- Someone got in the way since he set off
            if match:IsOccupied(tile.Column, tile.Row) then break end

            side.King:SetTile(tile.Column, tile.Row)
            match:SendKingMoved(side, "KingMoved")
            task.wait(SiegeConfig.CAMP_STEP_TIME)

            if state.Walk ~= walk or not match.isActive or not rules.isIntermission then return end
        end

        state.Walk = nil
        match:UseBoard()
        match:SendTurnState()

        if onArrive and isGoal(side.King.Column, side.King.Row) then
            onArrive()
        end
    end)
end

return SiegeWalk
