local skynet = require "skynet"
local oo = require "Class"
local DressMakeSystem = oo.class()

local function updateUnlockedStyles(definitions, unlocked)
    for id in pairs(unlocked) do
        if not definitions[id] then
            unlocked[id] = nil
        end
    end
    for id, item in pairs(definitions) do
        if item.initialUnlocked then
            unlocked[id] = true
        end
    end
end

function DressMakeSystem:InitPlayer(player)
    local save = player.gameData.dressMakeSave
    local config = skynet.server.gameConfig
    -- 每次登录补齐配置中默认解锁的款式。
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "BodiceDefinition"), save.allUnlockedBodices)
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "CollarDefinition"), save.allUnlockedCollars)
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "SkirtDefinition"), save.allUnlockedSkirts)
    updateUnlockedStyles(config:GetPlayerAllCfg(player, "SleeveDefinition"), save.allUnlockedSleeves)
    save.isEverInit = true
end

skynet.server.dressMakeSystem = DressMakeSystem
return DressMakeSystem
