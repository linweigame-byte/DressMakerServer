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

skynet.server.npcSystem = NPCSystem
return NPCSystem
