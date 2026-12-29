local skynet = require "skynet"
local oo = require "Class"
require "TableUtility"
local StorageSystem = oo.class()

-- 同款布料从末端追加，保留已丢弃布头产生的起点偏移。
local function addFabric(fabrics, id, length)
    local roll = fabrics[id]
    if not roll then
        roll = {length = 0, startOffset = 0}
        fabrics[id] = roll
    end
    roll.length = roll.length + length
    return roll
end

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
        addFabric(fabrics, id, initial.initFabricLengths[i])
    end
    for i, id in ipairs(initial.initAccessoryIds) do
        accessories[id] = (accessories[id] or 0) + initial.initAccessoryAmounts[i]
    end
    save.allFabrics = fabrics
    save.allAccessories = accessories
    save.isEverInit = true
end

function StorageSystem:GetFabric(player, id)
    return player.gameData.storageSave.allFabrics[id]
end

function StorageSystem:AddFabric(player, id, length)
    return addFabric(player.gameData.storageSave.allFabrics, id, length)
end

function StorageSystem:GetFabricStock(player, id)
    local roll = self:GetFabric(player, id)
    return {
        fabricId = id,
        length = roll.length,
        startOffset = roll.startOffset
    }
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
    for id in pairs(save.allFabrics) do
        fabrics[#fabrics + 1] = self:GetFabricStock(player, id)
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
