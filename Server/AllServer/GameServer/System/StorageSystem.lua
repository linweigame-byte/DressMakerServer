local skynet = require "skynet"
local oo = require "Class"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
require "TableUtility"
local StorageSystem = oo.class()

-- 与客户端一致，允许 0.1 毫米的浮点尾差，单位为米。
local cutLengthTolerance = 0.0001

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
    local fabrics = player.gameData.storageSave.allFabrics
    -- 续购沿用原卷的起点和孔洞。没有库存时是新卷，不继承同款旧卷的消耗记录。
    if not fabrics[id] then
        skynet.server.cuttingSystem:RemoveFabricCutouts(player, id)
    end
    return addFabric(fabrics, id, length)
end

function StorageSystem:GetFabricStock(player, id)
    local roll = self:GetFabric(player, id)
    return {
        fabricId = id,
        length = roll.length,
        startOffset = roll.startOffset
    }
end

function StorageSystem:DiscardFabricFront(player, c2sData, s2cData)
    local request = pb.decode("C2SDiscardFabricFront", c2sData.data)
    local id = request.fabricId
    local length = request.length or 0
    if not id or id == "" or not (length > 0 and length < math.huge) then
        s2cData.code = errorInfo.ErrorCode.ErrRequestParam
        return
    end

    local roll = self:GetFabric(player, id)
    if not roll or length > roll.length + cutLengthTolerance then
        s2cData.code = errorInfo.ErrorCode.FabricNotEnough
        return
    end

    local fabric, removedCutoutIds
    if length >= roll.length - cutLengthTolerance then
        -- 整卷耗尽时一并移除该卷的永久孔洞，已裁衣片仍保留原花纹坐标和孔洞 ID。
        skynet.server.cuttingSystem:RemoveFabricCutouts(player, id)
        player.gameData.storageSave.allFabrics[id] = nil
        fabric = {fabricId = id, length = 0, startOffset = 0}
    else
        -- 部分丢弃只移动布卷起点，孔洞和衣片使用的绝对坐标保持不变。
        roll.length = roll.length - length
        roll.startOffset = roll.startOffset + length
        -- 清理孔洞不撤销衣片，客户端按同一批 ID 回收遮罩和碰撞。
        removedCutoutIds = skynet.server.cuttingSystem:RemoveDiscardedCutouts(player, id, roll.startOffset)
        fabric = self:GetFabricStock(player, id)
    end

    s2cData.code = errorInfo.Suc
    s2cData.data = pb.encode("S2CDiscardFabricFront", {
        fabric = fabric,
        removedCutoutIds = removedCutoutIds
    })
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
