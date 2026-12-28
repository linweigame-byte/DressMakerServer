local skynet = require "skynet"
local oo = require "Class"
local StorageSystem = oo.class()

function StorageSystem:InitPlayer(player)
    local save = player.gameData.storageSave
    if save.isEverInit then
        return
    end

    local initial = skynet.server.gameConfig:GetPlayerAllCfg(player, "SValue")

    for i, id in ipairs(initial.initFabricIds) do
        local roll = save.allFabrics[id]
        if not roll then
            roll = {
                rollId = string.format("%d:init:%s", player.basicInfo.userID, id),
                length = 0,
                startOffset = 0
            }
            save.allFabrics[id] = roll
        end
        roll.length = roll.length + initial.initFabricLengths[i]
    end
    for i, id in ipairs(initial.initAccessoryIds) do
        save.allAccessories[id] = (save.allAccessories[id] or 0) + initial.initAccessoryAmounts[i]
    end
    save.isEverInit = true
end

function StorageSystem:GetLoginData(player)
    local save = player.gameData.storageSave
    local fabrics, accessories = {}, {}
    for id, roll in pairs(save.allFabrics) do
        fabrics[#fabrics + 1] = {
            fabricId = id,
            rollId = roll.rollId,
            length = roll.length,
            startOffset = roll.startOffset
        }
    end
    for id, amount in pairs(save.allAccessories) do
        accessories[#accessories + 1] = {key = id, value = amount}
    end
    return {fabrics = fabrics, accessories = accessories}
end

skynet.server.storageSystem = StorageSystem
return StorageSystem
