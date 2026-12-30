local skynet = require "skynet"
local oo = require "Class"
require "TableUtility"
local NPCSystem = oo.class()

function NPCSystem:InitPlayer(player)
    -- NPCSave 已创建空的量体记录，玩家确认三围后才写入对应顾客的数据。
end

-- 当前委托可沿用历史三围，后续调整读数时不能改动历史记录。
function NPCSystem:GetMeasurements(player, npcId)
    local measurements = player.gameData.npcSave.allMeasurements[npcId]
    return measurements and table.deeoCopy(measurements)
end

-- 仅在确认量体后调用，按厘米保存原始读数。
function NPCSystem:SetMeasurements(player, npcId, measurements)
    player.gameData.npcSave.allMeasurements[npcId] = table.deeoCopy(measurements)
end

function NPCSystem:GetLoginData(player)
    -- 存档按顾客 ID 索引，登录时只展开已确认的量体记录。
    local records = {}
    for npcId, measurements in pairs(player.gameData.npcSave.allMeasurements) do
        records[#records + 1] = {
            npcId = npcId,
            measurements = table.deeoCopy(measurements)
        }
    end
    return {measurements = records}
end

skynet.server.npcSystem = NPCSystem
return NPCSystem
