local skynet = require "skynet"
local oo = require "Class"
local pb = require "pb"
local errorInfo = require "ErrorInfo"
local ItemTypeConst = require "ItemTypeConst"
local tableUtility = require "TableUtility"
local ShopSystem = oo.class()

local function updateUnlockedProducts(catalog, unlocked, firstInit)
    for id in pairs(unlocked) do
        if not catalog[id] then
            unlocked[id] = nil
        end
    end
    if firstInit then
        for id, item in pairs(catalog) do
            if item.prestigeUnlockLevel == 0 then
                unlocked[id] = true
            end
        end
    end
end

function ShopSystem:InitPlayer(player)
    local save = player.gameData.shopSave
    local config = skynet.server.gameConfig
    -- 商品只在首次建档时按声望门槛解锁。
    updateUnlockedProducts(config:GetPlayerAllCfg(player, "Fabric"), save.allUnlockedFabrics, not save.isEverInit)
    updateUnlockedProducts(config:GetPlayerAllCfg(player, "Accessory"), save.allUnlockedAccessories, not save.isEverInit)
    save.isEverInit = true
end

function ShopSystem:GetLoginData(player)
    local save = player.gameData.shopSave
    return {
        unlockedFabricIds = tableUtility:TableKeys(save.allUnlockedFabrics),
        unlockedAccessoryIds = tableUtility:TableKeys(save.allUnlockedAccessories)
    }
end

-- 配饰和布料单次均可购买 1～10 个单位，按玩家对应的配表计价。
local function chargePurchase(player, catalogName, unlocked, id, amount)
    if not id or id == "" or not amount or amount < 1 or amount > 10 then
        return errorInfo.ErrorCode.ErrRequestParam
    end

    local product = skynet.server.gameConfig:GetPlayerAllCfg(player, catalogName)[id]
    local unitCost = product and math.tointeger(product.cost)
    if not unitCost or unitCost < 0 then
        return errorInfo.ErrorCode.NoExistCfg
    end
    if not unlocked[id] then
        return errorInfo.ErrorCode.ProductLocked
    end

    local resource = skynet.server.resourceSystem
    if unitCost == 0 then
        return errorInfo.Suc, resource:GetCoin(player)
    end

    -- 两类商品共用资源字典扣款，购买回包只取本次扣款后的金币余额。
    local costs = {[ItemTypeConst.Coin] = unitCost * amount}
    local balances = resource:ReduceItems(player, costs)
    if not balances then
        return errorInfo.ErrorCode.CoinNotEnough
    end
    return errorInfo.Suc, balances[ItemTypeConst.Coin]
end

function ShopSystem:PurchaseAccessory(player, c2sData, s2cData)
    local request = pb.decode("C2SPurchaseAccessory", c2sData.data)
    local id = request.accessoryId
    local amount = math.tointeger(request.amount)
    local code, coin = chargePurchase(player, "Accessory", player.gameData.shopSave.allUnlockedAccessories, id, amount)
    s2cData.code = code
    if code ~= errorInfo.Suc then
        return
    end

    local ownedAmount = skynet.server.storageSystem:AddAccessory(player, id, amount)
    s2cData.data = pb.encode("S2CPurchaseAccessory", {
        accessoryId = id,
        ownedAmount = ownedAmount,
        coin = coin
    })
end

function ShopSystem:PurchaseFabric(player, c2sData, s2cData)
    local request = pb.decode("C2SPurchaseFabric", c2sData.data)
    local id = request.fabricId
    local amount = math.tointeger(request.amount)
    local code, coin = chargePurchase(player, "Fabric", player.gameData.shopSave.allUnlockedFabrics, id, amount)
    s2cData.code = code
    if code ~= errorInfo.Suc then
        return
    end

    local storage = skynet.server.storageSystem
    storage:AddFabric(player, id, amount)
    s2cData.data = pb.encode("S2CPurchaseFabric", {
        fabric = storage:GetFabricStock(player, id),
        coin = coin
    })
end

skynet.server.shopSystem = ShopSystem
return ShopSystem
