local skynet = require "skynet"
local oo = require "Class"
require "TableUtility"
local StorageSystem = oo.class()

function StorageSystem:InitPlayer(player)
    local save = player.gameData.storageSave
    if save.isEverInit then
        return
    end

    local initial = skynet.server.gameConfig:GetPlayerAllCfg(player, "SValue")

    -- 在副本中合并初始物资，避免配置异常后重试时重复发放。
    local fabrics = table.deeoCopy(save.allFabrics)
    local accessories = table.deeoCopy(save.allAccessories)
    for i, id in ipairs(initial.initFabricIds) do
        local roll = fabrics[id]
        if not roll then
            roll = {
                length = 0,
                startOffset = 0
            }
            fabrics[id] = roll
        end
        roll.length = roll.length + initial.initFabricLengths[i]
    end
    for i, id in ipairs(initial.initAccessoryIds) do
        accessories[id] = (accessories[id] or 0) + initial.initAccessoryAmounts[i]
    end
    save.allFabrics = fabrics
    save.allAccessories = accessories
    save.isEverInit = true
end

function StorageSystem:GetAccessory(player, id)
    return player.gameData.storageSave.allAccessories[id] or 0
end

-- 入库成功返回最新持有量，失败返回 nil。
function StorageSystem:AddAccessory(player, id, amount)
    if type(id) ~= "string" or id == "" then
        return nil
    end

    local owned = self:GetAccessory(player, id)
    amount = math.tointeger(amount)
    if not amount or amount <= 0 then
        return nil
    end

    local total = owned + amount
    player.gameData.storageSave.allAccessories[id] = total
    return total
end

function StorageSystem:GetLoginData(player)
    local save = player.gameData.storageSave
    local fabrics, accessories = {}, {}
    for id, roll in pairs(save.allFabrics) do
        fabrics[#fabrics + 1] = {
            fabricId = id,
            length = roll.length,
            startOffset = roll.startOffset
        }
    end
    for id, amount in pairs(save.allAccessories) do
        accessories[#accessories + 1] = {
            key = id,
            value = amount
        }
    end
    return {
        fabrics = fabrics,
        accessories = accessories
    }
end

skynet.server.storageSystem = StorageSystem
return StorageSystem
